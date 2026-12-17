#include "Camp.h"
#include "Components/InstancedStaticMeshComponent.h"
#include "Components/PointLightComponent.h"
#include "Engine/StaticMesh.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "Engine/World.h"

using namespace Timber;
namespace
{
enum EFinish {Solid,Oak,Honey,Pine,Bark,Iron,Teal,Shingle,Tile,Lit,Plaster,Beam,Rock,LightRock,DarkRock,Slate,BlueTile,Brass,LogA,LogB,End,Cap,Finishes};
const TCHAR* Tints[]={TEXT("ffffff"),TEXT("985731"),TEXT("cd9050"),TEXT("edbb73"),TEXT("593127"),
    TEXT("303442"),TEXT("296965"),TEXT("883b2f"),TEXT("bc5840"),TEXT("ffcd62"),TEXT("f5dfab"),TEXT("633822"),TEXT("929394"),TEXT("b7b3a5"),
    TEXT("626b72"),TEXT("30485b"),TEXT("476780"),TEXT("e5ab55"),TEXT("a25930"),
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
        const bool Stone=P.Tier==Masonry, Timbered=P.Tier==Beams;
        auto Draw=[&](int Mat,FVector Center,FVector Dims,FRotator Rotation=FRotator::ZeroRotator)
        {
            if (Stone)
            {
                if (Mat==Shingle || Mat==Tile) Mat=Mat==Tile?BlueTile:Slate;
                if (Mat==Oak && P.Kind!=Door) Mat=Rock;
                if (Mat==Bark && P.Kind!=Door) Mat=DarkRock;
                if (Mat==Honey && P.Kind!=Door) Mat=LightRock;
                if (Mat==Teal) Mat=Slate;
            }
            else if (Timbered)
            {
                if (Mat==Iron) Mat=Brass;
                if (Mat==Oak) Mat=Beam;
                if (Mat==Shingle || Mat==Tile) Mat=Mat==Tile?Honey:Bark;
            }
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
            if (Stone)
            {
                Draw(DarkRock,{0,0,-10},{200,200,16});
                for (int I=0;I<4;++I) for (int J=0;J<3;++J)
                    Draw((I+2*J)%3?Rock:LightRock,{-75.+50*I,-66.+66*J,-4},{48,64,8});
                break;
            }
            if (Timbered)
            {
                Draw(Beam,{0,0,-10},{200,200,16});
                for (int I=0;I<6;++I) for (double Side:{-1.,1.})
                    Draw(I%2?Pine:Honey,{Side*48,-80.+32*I,-3},{94,30,6});
                break;
            }
            for (int N=0;N<8;++N) Draw(N%3?Honey:Oak,{0,-87.5+25*N,-5},{199,24.4,10});
            for (double X:{-89.,89.})
            {
                Draw(Bark,{X,0,-13},{16,199,9});
                for (double Y:{-89.,89.}) Draw(Oak,{X,Y,-15},{17,17,6});
            }
            break;
        case Wall: case Frame: case Window:
            if (Stone)
            {
                // Staggered courses, dressed corner blocks and a segmented arch.
                Draw(DarkRock,{0,0,224},{15,200,32});
                if (P.Kind==Wall) Draw(DarkRock,{0,0,105},{15,200,210});
                if (P.Kind==Window) Draw(DarkRock,{0,0,45},{15,200,90});
                for (int N=0;N<8;++N)
                {
                    const double Z=15+30*N;
                    if (P.Kind!=Wall && N<7 && !(P.Kind==Window && N<3))
                    {
                        for (double S:{-1.,1.})
                            Draw(N%3?Rock:LightRock,{0,S*82,Z},{22,36,29.3});
                        continue;
                    }
                    for (int J=0;J<5;++J)
                    {
                        const double L=-100.+50*J-(N%2)*25;
                        const double A=FMath::Max(-100.,L),B=FMath::Min(100.,L+50);
                        if (B>A) Draw((J+N)%3?Rock:LightRock,{0,(A+B)/2,Z},{19,B-A-1.4,28.9});
                    }
                }
                if (P.Kind==Frame)
                {
                    for (int J=-5;J<=5;++J)
                    {
                        const double Angle=J*PI/11.;
                        Draw(J?LightRock:Pine,{0,70*FMath::Sin(Angle),157+70*FMath::Cos(Angle)},
                            {29,19,J?19.:26.},FRotator(0,0,Angle*180/PI));
                    }
                    for (double S:{-1.,1.})
                    {
                        Draw(LightRock,{0,S*72,78},{25,20,157});
                        Draw(DarkRock,{0,S*77,12},{29,31,24});
                    }
                }
            }
            else if (Timbered)
            {
                if (P.Kind==Wall) Draw(Plaster,{0,0,120},{13,200,240});
                if (P.Kind==Window) Draw(Plaster,{0,0,45},{13,200,90});
                for (double S:{-1.,1.})
                {
                    if (P.Kind!=Wall) Draw(Plaster,{0,S*82,105},{13,36,210});
                    Draw(Beam,{0,S*92,120},{23,16,240});
                    for (double Z:{22.,201.}) Draw(Brass,{0,S*92,Z},{24,17,5});
                    if (P.Kind==Wall)
                    {
                        Draw(Beam,{0,S*46,113},{18,12,211},FRotator(0,0,S*24));
                        Draw(Beam,{0,S*45,172},{18,12,112},FRotator(0,0,-S*48));
                    }
                }
                Draw(Beam,{0,0,224},{22,200,32});
                if (P.Kind!=Frame) Draw(Beam,{0,0,9},{22,200,18});
                if (P.Kind==Wall) Draw(Beam,{0,0,120},{20,14,240});
            }
            else for (int N=0;N<12;++N)
            {
                if (P.Kind==Wall || N>=10 || (P.Kind==Window && N<4)) Log(N,0,208);
                else { Log(N,-84,40); Log(N,84,40); }
            }
            if (P.Kind!=Wall && !(Stone && P.Kind==Frame))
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
            if (Stone || Timbered)
            {
                Panel(Stone?Slate:Beam,{0,0,101},{10,122,202});
                for (double H:{54.,144.}) for (double S:{-1.,1.})
                    Panel(Stone?BlueTile:Honey,{0,S*27,H},{12,45,77});
                for (double S:{-1.,1.}) Panel(Brass,{S*8,-40,104},{6,9,24});
            }
            else for (int N=0;N<6;++N) Panel(N%2?Honey:Oak,{0,-50.+20*N,101},{10,19,202});
            for (double Side:{-1.,1.})
            {
                for (double H:{30.,165.}) Panel(Iron,{Side*6,0,H},{3,120,10});
                Panel(Pine,{Side*9,42,96},{9,9,12});
            }
            break;
        }
        case Fence:
            if (Stone)
            {
                for (int I=0;I<4;++I) for (int J=0;J<4;++J)
                    Draw((I+J)%3?Rock:LightRock,{0,-75.+50*I,12.+24*J},{17,49,23});
                Draw(DarkRock,{0,0,99},{21,200,10});
                break;
            }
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
            if (Stone) { Draw(Slate,{0,0,7},{28,204,15}); break; }
            if (Timbered) { Draw(Brass,{0,0,7},{22,204,13}); break; }
            Draw(Cap,{0,0,8},{29,29,218},FRotator(0,0,90)); break;
        case Pillar:
            if (Stone)
            {
                for (int J=0;J<8;++J) Draw(J%2?LightRock:Rock,{0,0,15.+30*J},{26,26,29});
                for (double Z:{10.,230.}) Draw(DarkRock,{0,0,Z},{34,34,20});
                break;
            }
            if (Timbered) for (double Z:{34.,206.}) Draw(Brass,{0,0,Z},{25,25,7});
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
    // Resolve each meeting of a wall and the end of a slope once, in either
    // placement order. Trim belongs to that pair, with no extra save records.
    void Gables(int Index)
    {
        const auto& Part=State->Parts[Index];
        if (Part.Kind!=Roof && !Part.Side()) return;
        for (int J=0;J<Index;++J)
        {
            const auto& Other=State->Parts[J];
            const auto& Slope=Part.Kind==Roof?Part:Other;
            const auto& EndWall=Part.Kind==Roof?Other:Part;
            if (Slope.Kind!=Roof || !EndWall.Side() || EndWall.Level!=Slope.Level ||
                (Slope.Turn%2)==(EndWall.Turn%2)) continue;
            const int DX=EndWall.X-Slope.X,DY=EndWall.Y-Slope.Y;
            if (Slope.Turn%2 ? (FMath::Abs(DX)!=2 || DY!=0) : (FMath::Abs(DY)!=2 || DX!=0)) continue;
            const auto Rotation=Slope.Rotation().Quaternion();
            const FVector Origin=EndWall.At()+FVector(0,0,Story);
            auto Board=[&](int Mat,double X,double Z,double W,double D,double H,double Angle=0.)
            {
                Batch[Mat].Add(FTransform(Rotation*FRotator(Angle,0,0).Quaternion(),
                    Origin+Rotation.RotateVector(FVector(X,0,Z)),FVector(W,D,H)/100.));
            };
            for (int I=0;I<10;++I)
            {
                const int Finish=EndWall.Tier==Masonry?(I%3?Rock:LightRock):
                    EndWall.Tier==Beams?Plaster:(I%2?Oak:Honey);
                Board(Finish,5.+10*I,5.+10*I,190.-20*I,14,10.2);
            }
            const int Trim=EndWall.Tier==Masonry?DarkRock:Beam;
            Board(Trim,0,2,200,22,10);
            Board(Trim,95,47,10,22,96);
            Board(Trim,0,47,228,22,11,26.565);
            if (EndWall.Tier==Beams) Board(Trim,44,23,104,19,9,-26.565);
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
        for (int I=Start;I<State->Parts.Num();++I) { Add(State->Parts[I]); Gables(I); }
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
