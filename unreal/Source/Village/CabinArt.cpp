#include "Camp.h"
#include "Components/InstancedStaticMeshComponent.h"
#include "Components/PointLightComponent.h"
#include "Engine/StaticMesh.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "Engine/World.h"

using namespace Timber;
namespace
{
enum EFinish {Solid,Oak,Honey,Pine,Bark,Iron,Teal,Shingle,Tile,Lit,LogA,LogB,End,Cap,Finishes};
const TCHAR* Tints[]={TEXT("ffffff"),TEXT("985731"),TEXT("cd9050"),TEXT("edbb73"),TEXT("593127"),
    TEXT("303442"),TEXT("296965"),TEXT("883b2f"),TEXT("bc5840"),TEXT("ffcd62"),TEXT("a25930"),
    TEXT("bf7641"),TEXT("dfab63"),TEXT("643327")};
}
struct FCabinArt
{
    UInstancedStaticMeshComponent* Meshes[Finishes]={};
    TArray<FTransform> Batch[Finishes];
    TArray<int32> Ids;
    TArray<UPointLightComponent*> Lights;
    ACampState* State;
    explicit FCabinArt(ACampState* In):State(In)
    {
        auto* Box=LoadObject<UStaticMesh>(nullptr,TEXT("/Engine/BasicShapes/Cube.Cube"));
        auto* Cylinder=LoadObject<UStaticMesh>(nullptr,TEXT("/Engine/BasicShapes/Cylinder.Cylinder"));
        auto* Base=LoadObject<UMaterialInterface>(nullptr,TEXT("/Engine/BasicShapes/BasicShapeMaterial.BasicShapeMaterial"));
        for (int I=0;I<Finishes;++I)
        {
            auto* M=Meshes[I]=NewObject<UInstancedStaticMeshComponent>(State,
                FName(*FString::Printf(TEXT("TimberBatch_%02d"),I)));
            M->SetMobility(EComponentMobility::Movable);
            M->SetStaticMesh(I>=LogA?Cylinder:Box);
            M->SetCanEverAffectNavigation(false);
            M->SetCollisionProfileName(I==Solid?TEXT("BlockAll"):TEXT("NoCollision"));
            if (I==Solid)
            {
                M->SetNetAddressable();
                M->SetHiddenInGame(true);
                M->SetCastShadow(false);
                M->CanCharacterStepUpOn=ECB_Yes;
            }
            else
            {
                auto* Mat=UMaterialInstanceDynamic::Create(Base,State);
                Mat->SetVectorParameterValue(TEXT("Color"),FLinearColor::FromSRGBColor(FColor::FromHex(Tints[I])));
                M->SetMaterial(0,Mat);
                M->SetCullDistances(12500,14500);
            }
            M->RegisterComponent();
        }
    }
    void Add(const FPart& P)
    {
        for (const auto& Shape:Boxes(P))
        {
            Batch[Solid].Add(Shape.Transform());
            Ids.Add(P.Id);
        }
        auto Draw=[&](int Mat,FVector Center,FVector Dims,FRotator Rotation=FRotator::ZeroRotator)
        {
            const FQuat Turn=P.Rotation().Quaternion();
            Batch[Mat].Add(FTransform(Turn*Rotation.Quaternion(),P.At()+Turn.RotateVector(Center),Dims/100.));
        };
        auto Log=[&](int N,double Y,double Width)
        {
            const double Z=10+20*N;
            Draw(N%2?LogA:LogB,{0,Y,Z},{21,21,Width},FRotator(0,0,90));
            for (double Sign:{-1.,1.})
                Draw(End,{0,Y+Sign*Width*.5,Z},{17.5,17.5,1.2},FRotator(0,0,90));
        };
        switch (P.Kind)
        {
        case Floor:
            for (int N=0;N<8;++N) Draw(N%3?Honey:Oak,{0,-87.5+25*N,-5},{199,24.4,10});
            for (double X:{-89.,89.})
            {
                Draw(Bark,{X,0,-13},{16,199,9});
                for (double Y:{-89.,89.}) Draw(Oak,{X,Y,-15},{17,17,6});
            }
            break;
        case Wall: case Frame: case Window:
            for (int N=0;N<12;++N)
            {
                if (P.Kind==Wall || N>=10 || (P.Kind==Window && N<4)) Log(N,0,208);
                else { Log(N,-84,40); Log(N,84,40); }
            }
            if (P.Kind!=Wall)
            {
                for (double Y:{-64.,64.}) Draw(Bark,{0,Y,P.Kind==Frame?103.:141.},{25,9,P.Kind==Frame?206.:126.});
                Draw(Bark,{0,0,207},{26,145,13});
                if (P.Kind==Window)
                {
                    Draw(Pine,{0,0,85},{30,144,12});
                    Draw(Honey,{0,0,144},{8,6,113});
                    Draw(Honey,{0,0,146},{8,120,6});
                    for (double Y:{-84.,84.})
                    {
                        Draw(Teal,{13,Y,144},{6,30,106});
                        for (double Z:{103.,184.}) Draw(Iron,{17,Y,Z},{3,32,6});
                    }
                }
            }
            break;
        case Door:
        {
            auto Panel=[&](int Mat,FVector V,FVector D)
            {
                if (P.Open) Draw(Mat,{V.Y+62,-59-V.X,V.Z},D,FRotator(0,-90,0));
                else Draw(Mat,V,D);
            };
            for (int N=0;N<6;++N) Panel(N%2?Honey:Oak,{0,-50.+20*N,101},{10,19,202});
            for (double Side:{-1.,1.})
            {
                for (double H:{30.,165.}) Panel(Iron,{Side*6,0,H},{3,120,10});
                Panel(Pine,{Side*9,42,96},{9,9,12});
            }
            break;
        }
        case Fence:
            for (double Y:{-91.,91.})
            {
                Draw(Oak,{0,Y,48},{18,18,125});
                Draw(Pine,{0,Y,110},{21,21,6});
            }
            for (double H:{29.,83.}) Draw(Honey,{0,0,H},{12,182,15});
            break;
        case Stairs:
            for (int N=0;N<14;++N)
                Draw(N%2?Honey:Oak,{-200+(N+.5)*400/14,0,(N+1)*240./14-6},{29,192,12});
            for (double Y:{-82.,82.}) Draw(Bark,{0,Y,101},{467,14,18},FRotator(30.964,0,0));
            break;
        case FlatRoof:
            Draw(Bark,{0,0,4},{200,200,8});
            for (int N=0;N<8;++N)
                Draw(N%3?Shingle:Tile,{0,-87.5+25*N,11},{198,24,7});
            for (double S:{-96.,96.})
            {
                Draw(Oak,{S,0,8},{8,200,16});
                Draw(Honey,{0,S,8},{184,8,16});
                for (double T:{-84.,84.}) Draw(Iron,{S,T,16},{6,8,2});
            }
            break;
        case Roof:
            Draw(Bark,{0,0,46},{231,214,10},FRotator(26.565,0,0));
            for (int N=0;N<7;++N) for (int K=0;K<5;++K)
            {
                double X=-93+N*30;
                Draw((N+K*2)%4?Shingle:Tile,{X,-86.+43*K,55+X*.5},{39,42,6},FRotator(22,0,0));
            }
            for (double Y:{-106.,106.}) Draw(Oak,{0,Y,43},{236,11,16},FRotator(26.565,0,0));
            break;
        case Ridge:
            Draw(Cap,{0,0,8},{29,29,218},FRotator(0,0,90)); break;
        case Pillar:
            Draw(Oak,{0,0,120},{21,21,240});
            for (double H:{15.,225.}) Draw(Bark,{0,0,H},{30,30,18});
            break;
        case Lantern:
        {
            Draw(Bark,{0,0,47},{11,11,130});
            Draw(Iron,{0,0,109},{37,37,9});
            Draw(Lit,{0,0,131},{24,24,38});
            for (double X:{-14.,14.}) for (double Y:{-14.,14.}) Draw(Iron,{X,Y,131},{4,4,38});
            Draw(Iron,{0,0,154},{38,38,9});
            Draw(Honey,{0,0,162},{16,16,8});
            auto* Light=NewObject<UPointLightComponent>(State);
            Light->SetMobility(EComponentMobility::Movable);
            Light->SetWorldLocation(P.At()+FVector(0,0,132));
            Light->SetLightColor(FLinearColor(1,.46f,.13f));
            Light->SetIntensity(3200);
            Light->SetAttenuationRadius(480);
            Light->SetCastShadows(false);
            Light->RegisterComponent();
            Lights.Add(Light);
            break;
        }
        }
    }
    void Sync(int Start)
    {
        if (!Start)
        {
            for (auto* L:Lights) L->DestroyComponent();
            Lights.Reset();
            Ids.Reset();
            for (auto* M:Meshes) M->ClearInstances();
        }
        for (int I=Start;I<State->Parts.Num();++I) Add(State->Parts[I]);
        for (int I=0;I<Finishes;++I)
        {
            if (Batch[I].Num()) Meshes[I]->AddInstances(Batch[I],false,true,false);
            Batch[I].Reset();
        }
    }
};

void ACampState::RefreshCabins()
{
    if (!HasActorBegunPlay() && !IsActorBeginningPlay()) return;
    if (!Cabins && Buildings.IsEmpty()) return;
    if (!Cabins) Cabins=MakeShared<FCabinArt>(this);
    int Start=Parts.Num()<=Buildings.Num()?Parts.Num():0;
    for (int I=0;I<Start;++I) if (Parts[I].Pack()!=Buildings[I]) {Start=0;break;}
    Parts.SetNum(Start);
    for (int I=Start;I<Buildings.Num();++I) Parts.Add(FPart::Unpack(Buildings[I]));
    Cabins->Sync(Start);
}
int32 ACampState::HitPiece(const FHitResult& Hit) const
{
    return Cabins && Hit.GetComponent()==Cabins->Meshes[Solid] && Cabins->Ids.IsValidIndex(Hit.Item)?
        Cabins->Ids[Hit.Item]:0;
}
