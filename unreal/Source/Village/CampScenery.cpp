#include "CampScenery.h"
#include "ValleyPaths.h"
#include "Components/AudioComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/StaticMesh.h"
#include "Engine/Texture2D.h"
#include "Engine/World.h"
#include "GameFramework/Actor.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "Misc/PackageName.h"
#include "Sound/SoundWave.h"

namespace CampScenery
{
template<class T>
T* Find(const FString& Name)
{
    const FString Path=TEXT("/Game/Firelight/Land/")+Name;
    if (!FPackageName::DoesPackageExist(Path)) return nullptr;
    return LoadObject<T>(nullptr,*(Path+TEXT(".")+Name));
}

bool Visible(const AActor& Owner)
{
    return FApp::CanEverRender() && Owner.GetNetMode()!=NM_DedicatedServer;
}
UStaticMesh* Model(const FString& Name)
{
    // Both versions share the shield face, atlas and material.
    if (Name==TEXT("RoundGuard"))
        if (auto* Fitted=Find<UStaticMesh>(TEXT("OakBar"))) return Fitted;
    return Find<UStaticMesh>(Name);
}
UMaterialInterface* Shader(const FString& Name) { return Find<UMaterialInterface>(Name); }
USoundWave* Sound(const FString& Name) { return Find<USoundWave>(Name); }

static UStaticMesh* Primitive(const TCHAR* Type)
{
    return LoadObject<UStaticMesh>(nullptr,*FString::Printf(TEXT("/Engine/BasicShapes/%s.%s"),Type,Type));
}

static void Paint(UStaticMeshComponent& Mesh,const TCHAR* Color)
{
    auto* Base=LoadObject<UMaterialInterface>(nullptr,TEXT("/Engine/BasicShapes/BasicShapeMaterial.BasicShapeMaterial"));
    if (auto* Ink=Mesh.CreateDynamicMaterialInstance(0,Base))
        Ink->SetVectorParameterValue(TEXT("Color"),FLinearColor::FromSRGBColor(FColor::FromHex(Color)));
}

void GroundShape(UStaticMeshComponent& Mesh,const TCHAR* Hue)
{
    Mesh.SetStaticMesh(Primitive(TEXT("Cube")));
    Paint(Mesh,Hue);
}

bool Dress(UStaticMeshComponent& Part,const FString& Name,UMaterialInterface* Parent)
{
    UStaticMesh* Asset=Model(Name);
    if (!Asset) return false;
    Part.SetStaticMesh(Asset);
    // The building kit carries its colours and its glow in its own material.
    if (Name.StartsWith(TEXT("BK_"))) return true;
    FString Surface=Name;
    if(Name.Len()==6 && (Name.StartsWith(TEXT("Roots")) || Name.StartsWith(TEXT("Crown"))) &&
        Name[5]>='3' && Name[5]<='7')
    {
        // The new cuts use the original atlas on both sides of the saw line.
        static const TCHAR* Trees[]={TEXT("oak"),TEXT("BirchSilver"),TEXT("BirchRiver"),TEXT("BirchGold"),TEXT("BirchCoppice")};
        Surface=Trees[Name[5]-'3'];
    }
    if (auto* Albedo=Find<UTexture2D>(TEXT("T_")+Surface))
    {
        const bool Stone=Name.StartsWith(TEXT("rock_")) || Name==TEXT("boulder") ||
            Name==TEXT("IronVein") || Name==TEXT("HewnStone");
        const bool Tree=Name.StartsWith(TEXT("Roots")) || Name.StartsWith(TEXT("Crown"));
        const bool Steel=Name==TEXT("IronOne") || Name==TEXT("RoundGuard") || Name==TEXT("SmithHammer");
        if (!Parent) Parent=Shader(Steel?TEXT("M_Forged"):Name.StartsWith(TEXT("Thorn"))?TEXT("M_Thorn"):
            Stone?TEXT("M_Stone"):Tree?TEXT("M_Woodcut"):TEXT("M_Bark"));
        if (Parent)
        {
            auto* Bark=UMaterialInstanceDynamic::Create(Parent,&Part);
            Bark->SetTextureParameterValue(TEXT("Albedo"),Albedo);
            Part.SetMaterial(0,Bark);
        }
    }
    else
    {
        const bool Sprig=Name==TEXT("Grass") || Name==TEXT("Bents") || Name==TEXT("Sorrel");
        const bool Journey=Name==TEXT("TiedBack") || Name==TEXT("Harness") || Name==TEXT("Bunting") || Name==TEXT("LedgerPen") ||
            Name==TEXT("TownBook") || Name==TEXT("Picket") || Name==TEXT("VegRows") ||
            Name==TEXT("BasketTop") || Name==TEXT("BackRail");
        if (auto* Material=Shader(Sprig?TEXT("M_Sprigs"):Journey?TEXT("M_Journey"):TEXT("M_Field"))) Part.SetMaterial(0,Material);
    }
    return true;
}

UStaticMeshComponent* Piece(AActor& Owner,const FString& Name,const FTransform& Pose,
    const TCHAR* Fallback,const TCHAR* Color)
{
    auto* M=NewObject<UStaticMeshComponent>(&Owner);
    M->SetCollisionProfileName(TEXT("NoCollision"));
    M->SetGenerateOverlapEvents(false);
    M->SetWorldTransform(Pose);
    if (Name.IsEmpty() || !Dress(*M,Name))
    {
        M->SetStaticMesh(Primitive(Fallback));
        Paint(*M,Color);
    }
    M->RegisterComponent();
    return M;
}

UStaticMeshComponent* Shape(AActor& Owner,const TCHAR* Type,FVector P,FVector Scale,
    const TCHAR* Color,FRotator Angle,bool Shadow)
{
    auto* M=Piece(Owner,FString(),FTransform(Angle,P,Scale),Type,Color);
    if (!Shadow) M->SetCastShadow(false);
    return M;
}

UStaticMeshComponent* Block(AActor& Owner,FName Name,const TCHAR* Type,FVector P,FVector Scale)
{
    auto* M=NewObject<UStaticMeshComponent>(&Owner,Name);
    M->SetNetAddressable();
    M->SetStaticMesh(Primitive(Type));
    M->SetWorldLocation(P);
    M->SetWorldScale3D(Scale);
    M->SetCollisionProfileName(TEXT("BlockAll"));
    M->SetGenerateOverlapEvents(false);
    M->SetCollisionResponseToChannel(ECC_Camera,ECR_Ignore);
    M->SetHiddenInGame(true);
    M->RegisterComponent();
    return M;
}

static UAudioComponent* At(AActor& Owner,const FString& Name,FVector P,float Gain,float Inner,float Outer)
{
    if (!Owner.GetWorld()->AllowAudioPlayback()) return nullptr;
    auto* Wave=Sound(Name);
    if (!Wave) return nullptr;
    auto* Voice=NewObject<UAudioComponent>(&Owner);
    Voice->bAutoActivate=false;
    Voice->SetSound(Wave);
    Voice->SetWorldLocation(P);
    Voice->SetVolumeMultiplier(Gain);
    Voice->bOverrideAttenuation=true;
    auto& Att=Voice->AttenuationOverrides;
    Att.bSpatialize=true;
    Att.bAttenuate=true;
    Att.AttenuationShapeExtents=FVector(Inner,0,0);
    Att.FalloffDistance=Outer-Inner;
    Att.NonSpatializedRadiusStart=230;
    Att.NonSpatializedRadiusEnd=85;
    Voice->RegisterComponent();
    return Voice;
}

UAudioComponent* Loop(AActor& Owner,const FString& Name,FVector P,float Gain,float Inner,float Outer)
{
    auto* Voice=At(Owner,Name,P,Gain,Inner,Outer);
    if (Voice) Voice->Play();
    return Voice;
}

void Step(AActor& Owner,FVector P,float Speed,int32 Number,bool Landing)
{
    if (!Owner.GetWorld()->AllowAudioPlayback()) return;
    const double Trail=FMath::Abs(P.X-50*FMath::Sin(P.Y*.0038));
    const bool Packed=(P.Y>=100. && Trail<166.) || FVector2D(P.X*.98,P.Y*1.10).Size()<520.;
    FString SoundName=FString(Packed ? TEXT("earth_") : TEXT("grass_"))+FString::FromInt(1+(Number%4));
    const Vale::XY Position{P.X*.01,P.Y*.01};
    if (Position.Box()>111. && Position.Box()<Vale::Extent && !Vale::InsideGlen(Position,1.))
    {
        const TCHAR* Surface=nullptr;
        if ((Vale::OnBridge(Position) || Vale::OnPier(Position) || Vale::InMill(Position)) &&
            FMath::Abs(P.Z*.01-Vale::FloorHeight(Position))<.69)
            Surface=(Position-Vale::Crossings[Vale::Stone].Center).Box()<24.?TEXT("ValeStone"):TEXT("ValeDeck");
        else if (Vale::Land().Sample(Position,&Vale::Vertex::Bank)<0. &&
            P.Z*.01<Vale::Land().Sample(Position,&Vale::Vertex::WaterZ)+.28)
            Surface=TEXT("ValeWade");
        if (Surface)
        {
            const FString Cue=FString(Surface)+(Number%2?TEXT("A"):TEXT("B"));
            if (Sound(Cue)) SoundName=Cue;
        }
    }
    const float Weight=Landing ? .64f : FMath::GetMappedRangeValueClamped(FVector2f(130,660),FVector2f(.22f,.41f),Speed);
    if (auto* Voice=At(Owner,SoundName,P,Weight,365,1030))
    {
        Voice->bAutoDestroy=true;
        const float Pitch[]={.985f,1.061f,.94f,1.027f};
        Voice->SetPitchMultiplier(Pitch[Number%4]*(Landing ? .84f : 1.f));
        Voice->Play();
    }
}

void Play(AActor& Owner,const FString& Name,FVector P,float Gain,float Speed)
{
    if (auto* Voice=At(Owner,Name,P,Gain,590,2900))
    {
        Voice->bAutoDestroy=true;
        Voice->SetPitchMultiplier(Speed);
        Voice->Play();
    }
}
}
