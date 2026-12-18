#include "Camp.h"
#include "CampScenery.h"
#include "Components/PointLightComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/World.h"
#include "Materials/MaterialInstanceDynamic.h"

namespace
{
struct Briar
{
    TWeakObjectPtr<UStaticMeshComponent> Body;
    TWeakObjectPtr<UPointLightComponent> Glow;
    FVector Last=FVector::ZeroVector;
    double Yaw=180,Step=0;
    bool Sculpt=false;
};

struct Leaf
{
    TWeakObjectPtr<UStaticMeshComponent> Model;
    FVector Origin=FVector::ZeroVector,Velocity=FVector::ZeroVector;
    double Start=-10,Time=.51;
    bool Burst=false;
};
}

struct FThornView
{
    Briar Cast[BladeRules::PackSize];
    TArray<Leaf> Leaves;
    int Next=0;

    void Scatter(ACampState& State,FVector P,int Number,double Now)
    {
        FRandomStream R(int32(Now*1000.));
        for (int I=0;I<Number;++I)
        {
            if (Next==Leaves.Num()) Leaves.AddDefaulted();
            auto& Part=Leaves[Next];
            if (!Part.Model.IsValid())
            {
                const TCHAR* Shades[]={TEXT("ffd475"),TEXT("b4d667"),TEXT("f8ebc8"),TEXT("92b549")};
                Part.Model=CampScenery::Shape(State,TEXT("Sphere"),P,{.01,.01,.01},Shades[Next%4],FRotator::ZeroRotator,false);
            }
            Part.Model->SetVisibility(true);
            Part.Burst=Number>10;
            Part.Start=Now;
            Part.Time=Part.Burst?R.FRandRange(.55,.9):R.FRandRange(.19,.34);
            Part.Origin=P;
            Part.Velocity=FRotator(R.FRandRange(9.,72.),R.FRandRange(-180.,180.),0).Vector()*R.FRandRange(153.,411.);
            Next=(Next+1)%56;
        }
    }
};

void ACampState::Clash_Implementation(FVector Point,uint8 Kind,int32 Slot,int32 Damage)
{
    using namespace BladeRules;
    if (!bWoodView || !CampScenery::Visible(*this)) return;
    const TCHAR* Sound=nullptr;
    float Volume=.85f,Pitch=1.f;
    int Count=0;
    switch (Kind)
    {
    case Slash: Sound=TEXT("BladeWind"); Pitch=Damage==Heavy?.71f:1.f+.038f*(Damage%4); break;
    case Contact: Sound=TEXT("BriarHit"); Count=7; Pitch=Damage>=20?.85f:1.1f; break;
    case Warn: Sound=TEXT("BriarWarn"); Pitch=Damage==2?.71f:1.f; Volume=.7f; break;
    case Scratch: Sound=TEXT("BriarClaw"); Volume=.64f; break;
    case Catch: Sound=TEXT("OakGuard"); Count=4; break;
    case Ring: Sound=TEXT("IronBell"); Count=10; break;
    case Scatter: Sound=TEXT("LeafScatter"); Count=23; break;
    case Bruise: Sound=TEXT("BriarHit"); Volume=.54f; Pitch=.65f; break;
    case Mend: Sound=TEXT("IronBell"); Pitch=1.54f; Volume=.44f; Count=8; break;
    case Skip: Sound=TEXT("BladeWind"); Pitch=.65f; break;
    case Turn: Sound=TEXT("LeafScatter"); Pitch=.66f; Volume=.42f; break;
    }
    if (Sound) CampScenery::Play(*this,Sound,Point,Volume,Pitch);
    if (Count && Glade) Glade->Scatter(*this,Point,Count,StageTime());
}

void ACampState::ShowThorns(float Dt)
{
    using namespace BladeRules;
    if (!CampScenery::Visible(*this) || Pack.Num()!=PackSize) return;
    if (!Glade) Glade=MakeShared<FThornView>();
    const double Now=StageTime();
    for (int I=0;I<Pack.Num();++I)
    {
        const auto& T=Pack[I];
        auto& Art=Glade->Cast[I];
        if (!Art.Body.IsValid())
        {
            const TCHAR* Name=I?TEXT("ThornDry"):TEXT("ThornGreen");
            Art.Sculpt=CampScenery::Model(Name)!=nullptr;
            Art.Body=CampScenery::Piece(*this,Name,FTransform(T.Point),TEXT("Sphere"),I?TEXT("aa6c2f"):TEXT("70962f"));
            Art.Last=T.Point;
            auto* Light=NewObject<UPointLightComponent>(this);
            Light->SetMobility(EComponentMobility::Movable);
            Light->SetCastShadows(false);
            Light->SetAttenuationRadius(262);
            Light->SetIntensity(0);
            Light->RegisterComponent();
            Art.Glow=Light;
        }
        auto* Model=Art.Body.Get();
        auto* Glow=Art.Glow.Get();
        const bool Visible=bWoodView && T.Life;
        Model->SetVisibility(Visible);
        Glow->SetVisibility(Visible);
        if (!Visible) { Art.Last=T.Point; continue; }
        const double Time=FMath::Max(0.,Now-T.At);
        const auto& Move=T.Strike();
        const bool Lunging=T.Phase==Attack,Wind=T.Phase==Tell,Stun=T.Phase==Stunned;
        const double Windup=Wind?FMath::Clamp(Time/Move.Warning,0.,1.):0.;
        const double Impact=Lunging?FMath::Clamp((Time-Move.Warning)/Move.Active,0.,1.):0.;
        const double Post=T.Phase==Hop?FMath::Clamp((Time-Move.Warning-Move.Active)/.35,0.,1.):0.;
        const double Leap=FMath::Sin(UE_DOUBLE_PI*Post);
        const double Hurt=1.-FMath::SmoothStep(.012,.205,Now-T.Hurt);
        const double Flash=Lunging?1.-FMath::SmoothStep(.014,.135,FMath::Abs(Time-Move.Contact())):0.;
        const double Frac=FMath::Clamp(double(Dt)*(Lunging?36.:19.),.0,1.);
        const FVector RawDelta=T.Point-Art.Last;
        Art.Last+=RawDelta*Frac;
        const double Speed=(T.Phase==Chase || T.Phase==Retreat)?FMath::Clamp(RawDelta.Size2D()/27.,0.,1.):0.;
        Art.Step+=Speed*Dt*25.;
        const double Stride=FMath::Sin(Art.Step)*Speed;
        const double Bob=(1.-FMath::Abs(FMath::Cos(Art.Step)))*8*Speed;
        Art.Yaw+=FMath::UnwindDegrees(T.Yaw-Art.Yaw)*FMath::Min(1.,14.*Dt);
        const double Twirl=T.Spin?360.*Impact-36.*Windup:0.;
        const double Tilt=3.*FMath::Sin(4*Now+I)+Windup*17+Hurt*18-(Lunging?23.:0.);
        const double Roll=Stun?29+9*FMath::Sin(17*Time):Stride*3;
        const FVector Dir=FRotator(0,Art.Yaw,0).Vector();
        const FVector P=Art.Last-Dir*(21.*Windup+17.*Hurt)+FVector(0,0,Bob+Leap*40+17*FMath::Sin(UE_DOUBLE_PI*Impact));
        const FRotator R(Roll,Art.Yaw-90.+Twirl,Tilt);
        const FVector Scale=Art.Sculpt?FVector(1.,1.,1.-Windup*.12):FVector(.94,.76,.86);
        Model->SetWorldTransform(FTransform(R,P+FVector(0,0,Art.Sculpt?0:41),Scale));
        const FLinearColor GlowColor=T.Spin?FLinearColor(1,.032f,.011f):FLinearColor(1,.55f,.067f);
        const float Intensity=Wind?float(.48+1.59*Windup):Lunging?float(1.35+Flash*1.91):0.f;
        Glow->SetWorldLocation(P+FVector(0,0,82));
        Glow->SetLightColor(GlowColor);
        Glow->SetIntensity(Intensity*1200.f);
        if (auto* Mat=Cast<UMaterialInstanceDynamic>(Model->GetMaterial(0)))
        {
            const auto Color=GlowColor*Intensity+FLinearColor(.71f,1.f,1.45f)*float(Hurt+(Stun?.29:0.));
            Mat->SetVectorParameterValue(TEXT("Edge"),Color);
            for (int J:{1,-1})
            {
                const FVector Lift=Dir*(Stride*11.*J)+FVector(0,0,Speed*FMath::Max(0.,FMath::Cos(Art.Step)*J)*13.);
                Mat->SetVectorParameterValue(J>0?TEXT("StepA"):TEXT("StepB"),FLinearColor(Lift.X,Lift.Y,Lift.Z));
            }
        }
    }
    for (auto& Part:Glade->Leaves)
    {
        if (!Part.Model.IsValid() || !Part.Model->IsVisible()) continue;
        const double T=Now-Part.Start,A=T/Part.Time;
        if (A>=1 || !bWoodView) { Part.Model->SetVisibility(false); continue; }
        const FVector P=Part.Origin+Part.Velocity*T-FVector(0,0,T*T*470.);
        const FVector Size=FVector(.16,.057,.012)*(1.-A)*(Part.Burst?.92:.71);
        Part.Model->SetWorldTransform(FTransform(FRotator(A*314.,Part.Velocity.Rotation().Yaw+T*447.,A*180),P,Size));
    }
}
