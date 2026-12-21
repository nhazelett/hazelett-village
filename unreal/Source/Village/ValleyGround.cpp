#include "ValleyScene.h"
#include "Camp.h"
#include "CampJournal.h"
#include "CampScenery.h"
#include "Engine/World.h"
#include "Materials/MaterialInstanceDynamic.h"

namespace ValeView
{
int32 Mesh::Add(FVector P,FVector N,FColor Tint,FVector2D Texture,FVector2D Other)
{
    const int32 I=Points.Add(P);
    Normals.Add(N);
    Color.Add(Tint);
    UV.Add(Texture);
    Detail.Add(Other);
    FVector Tangent=FVector::CrossProduct(FVector::RightVector,N);
    if (!Tangent.Normalize()) Tangent=FVector::ForwardVector;
    Tangents.Emplace(Tangent,false);
    return I;
}

void Mesh::Quad(FVector A,FVector B,FVector C,FVector D,FColor Ink)
{
    const FVector Normal=FVector::CrossProduct(B-A,D-A).GetSafeNormal();
    const int32 I=Add(A,Normal,Ink,{0,0});
    Add(B,Normal,Ink,{1,0});
    Add(C,Normal,Ink,{1,1});
    Add(D,Normal,Ink,{0,1});
    Indices.Append({I,I+2,I+1,I,I+3,I+2});
}

void Mesh::Box(FVector Center,FVector Size,FColor Ink,FRotator Tilt)
{
    const FRotationMatrix R(Tilt);
    const FVector A=R.GetUnitAxis(EAxis::X)*Size.X*.5;
    const FVector B=R.GetUnitAxis(EAxis::Y)*Size.Y*.5;
    const FVector C=R.GetUnitAxis(EAxis::Z)*Size.Z*.5;
    auto Face=[&](FVector N,FVector X,FVector Y)
    {
        const FVector O=Center+N;
        Quad(O-X-Y,O+X-Y,O+X+Y,O-X+Y,Ink);
    };
    Face(C,A,B);Face(-C,B,A);Face(A,B,C);Face(-A,C,B);Face(B,C,A);Face(-B,A,C);
}

void Mesh::Beam(FVector From,FVector To,double Width,double Height,FColor Ink)
{
    Box((From+To)*.5,{(To-From).Size()+.4,Width,Height},Ink,(To-From).Rotation());
}

UProceduralMeshComponent* Mesh::Build(ACampState& State,FName Name,Surface Type,bool Solid,bool Shadows)
{
    if(Indices.IsEmpty() || (!Solid && !CampScenery::Visible(State))) return nullptr;
    auto* M=NewObject<UProceduralMeshComponent>(&State,Name);
    M->SetCanEverAffectNavigation(false);
    M->SetGenerateOverlapEvents(false);
    M->SetCastShadow(Shadows && Type!=Surface::Hidden);
    M->SetCollisionProfileName(Solid?TEXT("BlockAll"):TEXT("NoCollision"));
    M->SetHiddenInGame(Type==Surface::Hidden);
    if(Solid)
    {
        if (Type!=Surface::Meadow) M->ComponentTags.Add(TEXT("ValleySolid"));
        M->SetNetAddressable();
        M->bUseComplexAsSimpleCollision=true;
        M->bUseAsyncCooking=false;
        M->SetCollisionEnabled(ECollisionEnabled::QueryOnly);
        M->CanCharacterStepUpOn=ECB_Yes;
    }
    if(Type!=Surface::Hidden && CampScenery::Visible(State))
    {
        const TCHAR* Key=Type==Surface::Meadow?TEXT("M_Vale"):Type==Surface::Water?
            TEXT("M_Current"):TEXT("M_ValePigment");
        if(Type==Surface::Water && State.Valley && State.Valley->Reflect)
            M->SetMaterial(0,State.Valley->Reflect);
        else if(auto* Mat=CampScenery::Shader(Key))
        {
            if(Type==Surface::Water && State.Valley)
                State.Valley->Reflect=M->CreateDynamicMaterialInstance(0,Mat);
            else M->SetMaterial(0,Mat);
        }
        else
        {
            auto* Parent=LoadObject<UMaterialInterface>(nullptr,TEXT("/Engine/BasicShapes/BasicShapeMaterial.BasicShapeMaterial"));
            if(auto* Base=M->CreateDynamicMaterialInstance(0,Parent))
                Base->SetVectorParameterValue(TEXT("Color"),Type==Surface::Meadow?
                    FLinearColor(.16f,.27f,.07f):Type==Surface::Water?FLinearColor(.05f,.27f,.36f):FLinearColor(.31f,.21f,.138f));
        }
    }
    M->CreateMeshSection(0,Points,Indices,Normals,UV,Detail,Trail,{},Color,Tangents,Solid);
    M->RegisterComponent();
    return M;
}

static FVector Slope(const Vale::Atlas& Grid,int I,int J)
{
    const int L=FMath::Max(0,I-1),R=FMath::Min(Vale::Count,I+1);
    const int B=FMath::Max(0,J-1),T=FMath::Min(Vale::Count,J+1);
    return FVector((Grid.At(L,J).Z-Grid.At(R,J).Z)/(Vale::Axis(R)-Vale::Axis(L)),
        (Grid.At(I,B).Z-Grid.At(I,T).Z)/(Vale::Axis(T)-Vale::Axis(B)),1.);
}

void Terrain(ACampState& State)
{
    const bool Show=CampScenery::Visible(State);
    const auto& Grid=Vale::Land();
    constexpr int N=64;
    for(int X=0;X<Vale::Count;X+=N)for(int Y=0;Y<Vale::Count;Y+=N)
    {
        Mesh Bed,Water;
        Bed.Points.Reserve((N+1)*(N+1));
        Bed.Indices.Reserve(N*N*6);
        TArray<int32> Wet;
        Wet.Init(INDEX_NONE,(N+1)*(N+1));
        auto PoolPoint=[&](int I,int J)
        {
            int32& Id=Wet[(I-X)*(N+1)+J-Y];
            if(Id<0)
            {
                const auto& V=Grid.At(I,J);
                const XY P{Vale::Axis(I),Vale::Axis(J)};
                Id=Water.Add(At(P,V.WaterZ),FVector::UpVector,FColor::White,
                    {V.Bank,V.WaterZ-V.Z},{V.FlowX,V.FlowY});
            }
            return Id;
        };
        auto Below=[&](int I,int J)
        {
            const auto& V=Grid.At(I,J);
            return V.Z<V.WaterZ;
        };
        for(int I=X;I<=X+N;++I) for(int J=Y;J<=Y+N;++J)
        {
            const auto& V=Grid.At(I,J);
            const XY P{Vale::Axis(I),Vale::Axis(J)};
            const FVector Point=At(P,V.Z);
            const FVector Grade=Slope(Grid,I,J);
            if(Show)
            {
                // Interpolate the offset from the centreline, not its length.
                // This keeps tracks continuous on the coarser outer slopes.
                XY Side{9.,9.};
                if (V.Path<8.) Vale::PathEdge(P,&Side);
                Bed.Add(Point,Grade.GetSafeNormal(),FColor(uint8(V.Conifer*255),uint8(V.Orchard*255),uint8(V.Gold*255)),
                    {V.Path,FMath::Clamp(V.Bank,-16.f,16.f)},{Grade.Size2D(),0});
                Bed.Trail.Emplace(Side.X,Side.Y);
            }
            else Bed.Points.Add(Point);
            if(I==X+N || J==Y+N) continue;
            // The original, level GlenFloor still owns the opening and fire.
            if(Vale::InsideGlen(P)) continue;
            const int A=(I-X)*(N+1)+J-Y,B=A+N+1;
            Bed.Indices.Append({A,A+1,B+1,A,B+1,B});
            if(!Show || !(Below(I,J) || Below(I,J+1) || Below(I+1,J) || Below(I+1,J+1))) continue;
            const int A0=PoolPoint(I,J),A1=PoolPoint(I,J+1),B0=PoolPoint(I+1,J),B1=PoolPoint(I+1,J+1);
            Water.Indices.Append({A0,A1,B1,A0,B1,B0});
        }
        Bed.Build(State,*FString::Printf(TEXT("Valley_%d_%d"),X,Y),Surface::Meadow,true,false);
        Water.Build(State,*FString::Printf(TEXT("Stream_%d_%d"),X,Y),Surface::Water,false,false);
    }
}
}
