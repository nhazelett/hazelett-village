#include "LaneLights.h"
#include "Camp.h"
#include "CampScenery.h"
#include "ProceduralMeshComponent.h"
#include "Components/PointLightComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "Camera/PlayerCameraManager.h"
#include "GameFramework/PlayerController.h"
#include "Engine/World.h"

namespace LaneLights
{
constexpr int Count=9, Sides=10, Rings=4, PerFly=1+Sides*Rings;

UProceduralMeshComponent* Make(ACampState& State,FVector Centre)
{
    auto* Mat=CampScenery::Shader(TEXT("M_SwordWake"));
    if (!Mat) return nullptr;
    auto* Air=NewObject<UProceduralMeshComponent>(&State);
    Air->SetCanEverAffectNavigation(false);
    Air->SetCollisionEnabled(ECollisionEnabled::NoCollision);
    Air->SetGenerateOverlapEvents(false);
    Air->SetCastShadow(false);
    Air->SetWorldLocation(Centre);
    Air->SetMaterial(0,Mat);
    Air->RegisterComponent();
    return Air;
}
}

void FFireflyFlight::Show(ACampState& State,FVector Centre,double T,float Dt,bool Festival,double Brightness)
{
    using namespace LaneLights;
    auto* PC=State.GetWorld()->GetFirstPlayerController();
    const auto* Lens=PC?PC->PlayerCameraManager.Get():nullptr;
    auto* Group=Light.Get();
    const double Range=Lens?FVector::Distance(Lens->GetCameraLocation(),Centre):0.;
    Brightness*=FMath::SmoothStep(78.,175.,Range)*(1.-FMath::SmoothStep(1700.,2650.,Range));
    if (!Lens || Brightness<=.001)
    {
        if (Group && Group->IsVisible()) Group->SetVisibility(false);
        Behind=Centre;
        return;
    }
    if (!Started)
    {
        Started=true;
        Light=Group=Make(State,Centre);
        Behind=Centre;
        Points.SetNumZeroed(PerFly*Count);
        Colours.SetNumZeroed(PerFly*Count);
    }
    if (!Group) return;

    // A long step leaves a couple of lights behind. A warp or a new
    // camera must never drag a streak across the whole map.
    if (FVector::DistSquared(Behind,Centre)>FMath::Square(375.)) Behind=Centre;
    Behind=FMath::Lerp(Behind,Centre,1.-FMath::Exp(-4.6*Dt));
    if (Festival) Group->SetWorldLocation(Centre);
    const auto Axis=Lens->GetCameraRotation().Quaternion();
    const FVector Right=Axis.GetAxisY(),Up=Axis.GetAxisZ();
    const double Seed=Festival?1.17:.005*Centre.X+.023*Centre.Y;
    const bool Create=Group->GetNumSections()==0;
    TArray<int32> Faces;
    if (Create) Faces.Reserve(Count*Sides*(Rings*6-3));
    for (int I=0;I<Count;++I)
    {
        const double Beat=T*(1.87+.23*(I%5))+I*2.86+Seed;
        const double Blink=FMath::SmoothStep(-.63,.98,FMath::Sin(Beat+.84*FMath::Sin(Beat*.41)));
        const double Phase=T*(.54+.057*I)+.61*FMath::Sin(.62*T+1.16*I)+2.4*I+Seed;
        const double Reach=63.+13.*(I%5)+16.*FMath::Sin(.79*T-I);
        const double Height=(Festival?-44.:-116.)+14.*I+23.*FMath::Sin(1.41*Phase+I*.41);
        const FVector Offset(FMath::Cos(Phase)*Reach,FMath::Sin(Phase*1.15)*Reach,Height);
        const FVector P=Offset+(Behind-Centre)*(.19+.095*I);
        const double Size=(Festival?.79:.70)*(.75+.32*Blink);
        // Keep their light off the back of the player as the view orbits.
        const double Clear=Festival?FMath::SmoothStep(19.,44.,FMath::Abs(FVector::DotProduct(P,Right))):1.;
        const double Power=Brightness*Clear*(.013+.72*Blink*Blink);
        const auto Lime=I%3?FLinearColor(.82f,1.f,.205f):FLinearColor(.24f,1.f,.56f);
        const int Base=I*PerFly;
        auto Put=[&](int J,FVector Point,FLinearColor Dye,double Strength)
        {
            Points[J]=Point;
            Dye.A=float(FMath::Clamp(Power*Strength,0.,1.));
            Colours[J]=Dye.ToFColor(false);
        };
        Put(Base,P,{1.f,1.f,.72f},1.);
        constexpr double Radius[Rings]={.81,1.53,4.6,10.3};
        constexpr double Opacity[Rings]={.91,.195,.037,0.};
        for (int J=0;J<Sides;++J)
        {
            const double A=J*(2.*UE_DOUBLE_PI/Sides);
            const auto Out=(Right*FMath::Cos(A)+Up*FMath::Sin(A))*Size;
            for (int K=0;K<Rings;++K)
            {
                const int A0=Base+1+Sides*K+J;
                Put(A0,P+Out*Radius[K],Lime,Opacity[K]);
                if (!Create) continue;
                const int B0=Base+1+Sides*K+(J+1)%Sides;
                if (K==0) Faces.Append({Base,A0,B0});
                else Faces.Append({A0-Sides,A0,B0,A0-Sides,B0,B0-Sides});
            }
        }
    }
    if (Create) Group->CreateMeshSection(0,Points,Faces,{}, {},Colours,{},false);
    else Group->UpdateMeshSection(0,Points,{}, {},Colours,{});
    Group->SetVisibility(true);
}

void FRoadLamp::Show(ACampState& State,double Clock,float Dt,bool Quiet)
{
    // A join or cold load should show the finished road at once. Only
    // animate a change from a loose post we have actually seen today.
    const bool Done=State.Story.Day!=1 || State.Story.Done(*Step);
    const bool Place=Done && Watching && State.Story.Day==1 && !Quiet;
    Watching=!Done;
    const auto Lantern=Glow->GetComponentLocation();
    const auto Ground=Upright.GetLocation();
    if (Place)
    {
        Placed=Clock;
        CampScenery::Play(State,TEXT("earth_2"),Ground,.75f,.86f);
        if (auto* Haze=CampScenery::Shader(TEXT("M_HearthWisp")))
            for (int I=0;I<17;++I)
            {
                auto* Puff=CampScenery::Shape(State,TEXT("Sphere"),Ground,FVector(.001),
                    TEXT("ffdf95"),FRotator::ZeroRotator,false);
                Puff->SetMobility(EComponentMobility::Movable);
                if (auto* Dye=Puff->CreateDynamicMaterialInstance(0,Haze))
                    Dye->SetVectorParameterValue(TEXT("Tint"),I<8?FLinearColor(.63f,.43f,.235f):
                        FLinearColor(1.23f,.89f,.49f));
                Puffs.Add(Puff);
            }
#if !UE_BUILD_SHIPPING
        if (FParse::Param(FCommandLine::Get(),TEXT("LaneProof")))
            UE_LOG(LogTemp,Display,TEXT("LANE raise %s vapour=%d"),*Step,Puffs.Num());
#endif
    }
    const double Age=Placed>=0.?Clock-Placed:2.;
    const bool Reveal=Done && Age>=.225;
    if (Placed>=0. && Reveal && !Lit->IsVisible())
        CampScenery::Play(State,TEXT("ValeChime"),Lantern,.34f,1.22f);
    Lit->SetVisibility(Reveal);
    Glow->SetVisibility(Reveal);
    for (auto* M:Dark) M->SetVisibility(!Reveal || Bare);
    for (auto* M:Footing) M->SetVisibility(Done);
    if (Placed>=0.)
    {
        const double Settle=FMath::SmoothStep(.015,.245,Age);
        const auto Frame=FTransform(FQuat::Slerp(Lean,Upright.GetRotation(),Settle),Ground);
        for (int I=0;I<Dark.Num();++I) Dark[I]->SetWorldTransform(Timbers[I]*Frame);
        for (int I=0;I<Footing.Num();++I)
        {
            const double U=FMath::Clamp((Age-.019*I)/.31,0.,1.);
            const double Lift=17.*FMath::Sin(UE_DOUBLE_PI*U)-31.*FMath::Square(1.-U);
            Footing[I]->SetWorldLocation(Stones[I]+FVector(0,0,Lift));
        }
        const double On=FMath::SmoothStep(.21,.44,Age);
        Glow->SetIntensity(float(960.*On*(1.+.56*(1.-FMath::SmoothStep(.4,1.04,Age)))));
        for (int I=0;I<Puffs.Num();++I)
        {
            const auto High=I>=8;
            const double T=Age-(High?.084:0.)-.031*(I%4);
            const double U=FMath::Clamp(T/(.63+.054*(I%5)),0.,1.);
            const double Out=FMath::SmoothStep(0.,.28,U);
            const double Fade=1.-FMath::SmoothStep(.24,.98,U);
            const double Phase=I*2.4+.78*U;
            auto* Smoke=Puffs[I];
            const FVector Offset=FVector(FMath::Cos(Phase),FMath::Sin(Phase),0)*
                ((High?18.:35.)*(.24+1.4*U))+FVector(14.*U,0.,6.+U*(44.+I%4*11.));
            Smoke->SetWorldLocation((High?Lantern:Ground)+Offset);
            Smoke->SetWorldScale3D(FVector(.58,.57,.46)*(.01+Out*(.86+.91*U)));
            Smoke->SetVisibility(!Lit->bHiddenInGame && U>0. && U<1.);
            if (auto* Ink=Cast<UMaterialInstanceDynamic>(Smoke->GetMaterial(0)))
                Ink->SetScalarParameterValue(TEXT("Density"),float(.73*Out*Fade));
        }
        if (Age>1.16)
        {
            for (auto* M:Puffs) M->DestroyComponent();
            Puffs.Reset();
            Placed=-1.;
        }
    }
    const bool Dance=Reveal && !Lit->bHiddenInGame && !State.bWoodView && !Quiet && State.Story.Campaign();
    Flight.Show(State,Lantern,Clock,Dt,false,Dance?FMath::SmoothStep(.23,.68,Age):0.);
}
