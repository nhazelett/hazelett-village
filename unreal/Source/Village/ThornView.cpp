#include "Camp.h"
#include "CampScenery.h"
#include "StumpRoots.h"
#include "StumpMotion.h"
#include "Components/PointLightComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Materials/MaterialInstanceDynamic.h"

namespace
{
struct Briar
{
    TWeakObjectPtr<UStaticMeshComponent> Body;
    TWeakObjectPtr<UPointLightComponent> Glow;
    FVector Last=FVector::ZeroVector;
    FVector Crown=FVector::ZeroVector;
    TSharedPtr<FStumpRoots> Stump;
    FTransform Caught=FTransform::Identity;
    FVector CaughtCrown=FVector::ZeroVector;
    double Struck=-10,Pause=0.;
    int Strike=0;
    double Yaw=180,Step=0,Defeat=-10,Parried=-10;
    bool Alive=false;
    bool Sculpt=false;
    bool Elder=false;
    FString Look;
    double Risen=-1,Missed=-10.,Overhead=-10.;
};

FString Dressed(const FThorn& T,int32 I)
{
    const TCHAR* Name=T.Kind==DeepWood::Mossback?(I%2?TEXT("ThornMossback"):TEXT("ThornMossbare")):
        T.Kind==DeepWood::Wisp?TEXT("ThornWisp"):I%2?TEXT("ThornDry"):TEXT("ThornGreen");
    return T.Boss && CampScenery::Model(TEXT("ThornElder"))?FString(TEXT("ThornElder")):FString(Name);
}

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

    void Hold(ACampState& State,FVector Point,int Style)
    {
        // Match an arriving cosmetic cue to the visible Thornling. A
        // later join or a stale position must never create a new body.
        int Best=INDEX_NONE;
        double Distance=FMath::Square(78.);
        for (int I=0;I<State.Pack.Num() && I<BladeRules::PackSize;++I)
        {
            const auto& Art=Cast[I];
            const double D=FVector::DistSquared2D(State.Pack[I].Point,Point);
            if (D<Distance && Art.Alive && Art.Body.IsValid())
            {
                Best=I;
                Distance=D;
            }
        }
        if (Best==INDEX_NONE) return;
        auto& Art=Cast[Best];
        Art.Struck=State.StageTime();
        Art.Strike=Style;
        Art.Pause=BladeRules::ContactHold(Style);
        const auto& Foe=State.Pack[Best];
        // A boss can finish an attack through a heavy blow. Give the
        // tell back in time to read and defend the scheduled strike.
        if (Foe.Boss && (Foe.Phase==BladeRules::Tell || Foe.Phase==BladeRules::Attack))
            Art.Pause=FMath::Clamp(Foe.At+Foe.Strike().Contact()-Art.Struck-.255,0.,Art.Pause);
        Art.Caught=Art.Body->GetComponentTransform();
        Art.CaughtCrown=Art.Crown;
#if !UE_BUILD_SHIPPING
        if (Style==BladeRules::Riposte && FParse::Param(FCommandLine::Get(),TEXT("SwordTrace")))
        {
            const FVector P=Art.Caught.TransformPosition({0.,0.,Art.Sculpt?50.:0.});
            UE_LOG(LogTemp,Display,TEXT("SWORD_SHELL %.3f %.3f %.3f"),P.X,P.Y,P.Z);
        }
#endif
    }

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

double OldStump::ClosingDistance(const ACampState& State,FVector Here,double Now)
{
    if (!State.Glade || !State.bWoodView) return 2200.;
    double Result=2200.;
    for (const auto& Art:State.Glade->Cast)
    {
        if (!Art.Elder || Art.Alive || !Art.Body.IsValid()) continue;
        const double Age=Now-Art.Defeat;
        if (Age>=StumpMotion::FallTime) continue;
        const double Out=StumpMotion::Ease(1.32,StumpMotion::FallTime,Age);
        Result=FMath::Min(Result,FVector::Dist2D(Here,Art.Last)+Out*1510.);
    }
    return Result;
}

void ACampState::Clash_Implementation(FVector Point,uint8 Kind,int32 Slot,int32 Damage)
{
    using namespace BladeRules;
    if (!bWoodView || !CampScenery::Visible(*this)) return;
    const TCHAR* Sound=nullptr;
    float Volume=.85f,Pitch=1.f;
    int Count=0;
    switch (Kind)
    {
    case Slash: Sound=TEXT("BladeWind"); Volume=.34f; Pitch=Damage==Heavy?.71f:1.f+.038f*(Damage%4); break;
    case Contact: Sound=TEXT("BriarHit"); Count=7; Pitch=Damage==Heavy || Damage==Riposte?.85f:1.1f; break;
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
    // An enemy can still tag a sword jump. The trace uses the
    // capsule, but the impact belongs on the visible body.
    if (Kind==Bruise)
        for (TActorIterator<ACamper> It(GetWorld());It;++It)
            if (It->Slot==Slot && It->bInWood)
            {
                const auto& Blade=It->Blade;
                Point.Z+=Elevation(Blade.Action,StageTime()-Blade.Start,Blade.LinkedFrom);
                break;
            }
    // A close roll can take both silhouettes across the exact same
    // patch of ground. Let the missed blow carry the Thornling over
    // the tucked shoulder. The cue identifies the attacker, even in
    // a crowd. This has no effect on either collision capsule.
    if (Kind==Skip && Glade && Damage>0 && Damage<=PackSize && Pack.IsValidIndex(Damage-1))
    {
        auto& Art=Glade->Cast[Damage-1];
        const auto& Foe=Pack[Damage-1];
        if (Art.Alive && Foe.Life && !Foe.Boss && Foe.Kind!=DeepWood::Wisp &&
            Foe.Kind!=DeepWood::Mossback && FVector::DistSquared2D(Foe.Point,Point)<FMath::Square(268.))
        {
            const double Now=StageTime();
            if (Now-Art.Missed>.56) Art.Missed=Now;
            // Extend the same ascent if the roll met the attack.
            // Never replay a jump that has already started to land.
            if (Now-Art.Missed<.16) Art.Overhead=Now;
        }
    }
    if (Sound) CampScenery::Play(*this,Sound,Point,Volume,Pitch);
    if (Glade && Kind==Contact && (Damage==Heavy || Damage==Light4 || Damage==Riposte))
        Glade->Hold(*this,Point,Damage);
    Burst(Point,Kind,Slot,Damage);
    if (Count && Glade) Glade->Scatter(*this,Point,Count,StageTime());
}

FVector ACampState::ThornLabel(int32 Index) const
{
    if (Glade && Index>=0 && Index<BladeRules::PackSize)
    {
        const auto& Art=Glade->Cast[Index];
        if (Art.Alive && Art.Body.IsValid()) return Art.Crown;
    }
    return Pack[Index].Point+FVector(0,0,133);
}

void ACampState::ShowThorns(float Dt)
{
    using namespace BladeRules;
    if (!CampScenery::Visible(*this) || Pack.Num()!=PackSize) return;
    if (!Glade) Glade=MakeShared<FThornView>();
    const double Now=StageTime();
    UpdateSparks(GetWorld()->GetTimeSeconds());
    FVector Watcher=FVector::ZeroVector;
    TArray<const ACamper*,TInlineAllocator<8>> Rolling;
    for (TActorIterator<ACamper> It(GetWorld());It;++It)
    {
        if (It->IsLocallyControlled()) Watcher=It->GetActorLocation();
        if (It->bInWood && It->Blade.Action==Dodge) Rolling.Add(*It);
    }
    for (int I=0;I<Pack.Num();++I)
    {
        const auto& T=Pack[I];
        auto& Art=Glade->Cast[I];
        // The deep wood fills these places only while someone is out there.
        if (T.Wild() ? !T.Life && !Art.Body.IsValid() : I>=GladeSize && !Art.Body.IsValid()) continue;
        const bool Boar=T.Kind==DeepWood::Mossback,Wisp=T.Kind==DeepWood::Wisp;
        const bool Fresh=!Art.Body.IsValid();
        if (Fresh)
        {
            Art.Look=Dressed(T,I);
            Art.Elder=Art.Look==TEXT("ThornElder");
            Art.Sculpt=CampScenery::Model(Art.Look)!=nullptr;
            Art.Body=CampScenery::Piece(*this,Art.Look,FTransform(T.Point),TEXT("Sphere"),
                Boar?TEXT("5d5a3c"):Wisp?TEXT("7fe6d8"):I%2?TEXT("aa6c2f"):TEXT("70962f"));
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
        // A place takes its tenant's own body: the Old Stump in the first
        // nest, or whoever this trip put in a deep clearing.
        if (const FString Look=Dressed(T,I); T.Life && Art.Look!=Look && Art.Sculpt && CampScenery::Model(Look))
        {
            Art.Look=Look;
            Art.Elder=Look==TEXT("ThornElder");
            CampScenery::Dress(*Model,Look);
            Glow->SetAttenuationRadius(262);
        }
        // Only play this transition for a defeat the viewer actually saw.
        // A save joined in the middle of regrowth must stay empty.
        if (Art.Alive && !T.Life && bWoodView) Art.Defeat=FMath::Max(Now,Art.Struck+Art.Pause);
        Art.Alive=bWoodView && T.Life;
        if (Art.Alive || !bWoodView) Art.Defeat=-10.;
        const double Duration=T.Boss && Art.Elder?StumpMotion::FallTime:.36;
        const double Finish=FMath::Clamp((Now-Art.Defeat)/Duration,0.,1.);
        const bool Visible=bWoodView && (T.Life || Finish<1.);
        Model->SetVisibility(Visible);
        Glow->SetVisibility(Visible);
        if ((!Visible || !T.Boss || !Art.Elder) && Art.Stump) OldStump::Hide(Art.Stump);
        if (!Visible) { Art.Last=T.Point; Art.Overhead=Art.Missed=Art.Parried=Art.Struck=-10; continue; }
        const double Time=FMath::Max(0.,Now-T.At);
        const auto& Move=T.Strike();
        const bool Lunging=T.Phase==Attack,Wind=T.Phase==Tell,Stun=T.Phase==Stunned;
        const double Windup=Wind?FMath::Clamp(Time/Move.Warning,0.,1.):0.;
        const double Impact=Lunging?FMath::Clamp((Time-Move.Warning)/Move.Active,0.,1.):0.;
        const double Post=T.Phase==Hop?FMath::Clamp((Time-Move.Warning-Move.Active)/.35,0.,1.):0.;
        const double Leap=FMath::Sin(UE_DOUBLE_PI*Post);
        const double Hurt=1.-FMath::SmoothStep(.018,.226,Now-T.Hurt);
        const double Flash=Lunging?1.-FMath::SmoothStep(.014,.135,FMath::Abs(Time-Move.Contact())):0.;
        const double Frac=FMath::Clamp(double(Dt)*(Lunging?36.:19.),.0,1.);
        // A nest that changes tenant moves across the wood. Never slide there.
        if (FVector::DistSquared2D(T.Point,Art.Last)>360.*360.) Art.Last=T.Point;
        const double Big=T.Boss?2.15:1.;
        const FVector RawDelta=T.Point-Art.Last;
        Art.Last+=RawDelta*Frac;
        const double Speed=(T.Phase==Chase || T.Phase==Retreat || (Boar && Lunging))?FMath::Clamp(RawDelta.Size2D()/27.,0.,1.):0.;
        Art.Step+=Speed*Dt*25.;
        const double Stride=FMath::Sin(Art.Step)*Speed;
        const double Bob=(1.-FMath::Abs(FMath::Cos(Art.Step)))*8*Speed;
        // Asleep it shows its back to whoever walks up, so its face is the surprise.
        if (T.Buried() && (Fresh || FVector::Dist2D(T.Point,Watcher)>1400.)) Art.Yaw=(T.Point-Watcher).Rotation().Yaw;
        // Half buried until it is met, then up out of the ground in two heaves.
        const bool Climbing=T.Phase==Rise && T.Boss;
        const double Out=T.Buried()?0.:!Climbing || Time>=RiseStand+.4?1.:
            .42*FMath::SmoothStep(RiseUp,RiseUp+.55,Time)+.58*FMath::SmoothStep(RiseUp+.8,RiseStand,Time);
        const double Strain=Climbing?FMath::SmoothStep(.35,RiseUp,Time)*(1.-FMath::SmoothStep(RiseStand,RiseStand+.4,Time)):0.;
        const double Roar=Climbing?FMath::SmoothStep(RiseStand+.05,RiseStand+.3,Time)*(1.-FMath::SmoothStep(RiseTime-.7,RiseTime,Time)):0.;
        if (Climbing)
        {
            for (double Beat:{.35,RiseUp,RiseUp+.8,RiseStand+.05})
            {
                if (!(Art.Risen<Beat && Time>=Beat) || Time>Beat+.4) continue;
                const bool Cry=Beat>RiseStand;
                CampScenery::Play(*this,Cry?TEXT("BriarWarn"):Beat<1.?TEXT("LeafScatter"):TEXT("BoughCrack"),T.Point,1.f,Cry?.5f:.6f);
                for (int J=0;J<(Cry?1:2);++J)
                    Glade->Scatter(*this,T.Point+FRotator(0,J*180+40,0).Vector()*78.+FVector(0,0,14),Beat<1.?9:20,Now+J*.01);
            }
            Art.Risen=Time;
        }
        else
        {
            if (T.Boss && Art.Risen>=0. && Art.Risen<RiseUp) Art.Yaw=T.Yaw;
            Art.Risen=-1;
        }
        Art.Yaw+=FMath::UnwindDegrees(T.Yaw-Art.Yaw)*FMath::Min(1.,(T.Buried()?0.:Climbing?(Time<RiseUp?0.:3.2):14.)*Dt);
        if (T.Boss && Art.Elder)
        {
            const auto Base=FMath::Lerp(Art.Last,T.Point,Flash);
            Art.Crown=OldStump::Draw(Art.Stump,*this,T,*Model,*Glow,
                {Base,Now,Art.Yaw,Art.Step,Speed,Out,Strain,Roar,Art.Struck,Art.Pause,T.Life?0.:Finish,Art.Strike});
            continue;
        }
        const double Twirl=T.Spin && !Boar?360.*Impact-36.*Windup:0.;
        // A sword interruption also stuns, but it sets Hurt on the very
        // same tick. Only a deflected lunge carries through the shield.
        if (Stun && T.Hurt<T.At) Art.Parried=T.At;
        const double Since=Now-Art.Parried;
        const double Fly=Stun && Since>=0.?FMath::Clamp(Since/.298,0.,1.):1.;
        const double Throw=FMath::Sin(UE_DOUBLE_PI*FMath::SmoothStep(.07,1.,Fly));
        const double Land=1.-FMath::SmoothStep(.45,1.,Fly);
        const double Heft=Boar?.38:1.;
        const double Tilt=Out*Heft*3.*FMath::Sin(4*Now+I)+9.*Strain*FMath::Sin(2.6*Time)-15.*Roar+Heft*Windup*17+Hurt*18-
            Heft*(Lunging?23.:23.*Land)+53.*Heft*Throw;
        const double Roll=Stun?(29+9*FMath::Sin(17*Time))*FMath::SmoothStep(.0,.37,Fly)-55.*Throw:Stride*3;
        const FVector Dir=FRotator(0,Art.Yaw,0).Vector();
        double Pounce=Boar?12.:T.Spin?17.:48.;
        if (Lunging && T.Target && !T.Spin)
            for (TActorIterator<ACamper> It(GetWorld());It;++It)
                if (It->Slot==T.Target && It->bInWood)
                {
                    const double At=T.At+Move.Contact()-It->Blade.Start;
                    const double ReachUp=T.Boss || Boar?.68:.93;
                    Pounce+=Elevation(It->Blade.Action,At,It->Blade.LinkedFrom)*ReachUp;
                    break;
                }
        const double Bounce=T.Life?FMath::Sin(Hurt*UE_DOUBLE_PI)*9.:4.*Finish*(1.-Finish)*57.;
        const double Back=T.Life?0.:89.*(1.-FMath::Square(1.-Finish));
        // Swing the model around its centre during the catch. Its original
        // pivot is at the ground. The server keeps the actual target in reach.
        const double Jump=Lunging && !T.Spin?FMath::Sin(UE_DOUBLE_PI*Impact):0.;
        const double FlyHeight=48.*FMath::Sin(UE_DOUBLE_PI*Lunge.Impact)*Land+27.*Throw;
        // If the roll crosses the wind-up, start the jump before the
        // blow lands. The attempted roll alone cannot light a counter.
        if ((Wind || Lunging) && T.Target && !T.Boss && !Wisp && !Boar && Now-Art.Missed>.56)
            for (const auto* It:Rolling)
                if (It->Slot==T.Target)
                {
                    const FVector To=Art.Last-It->GetActorLocation();
                    const FVector Way=FRotator(0,It->Blade.Facing,0).Vector();
                    const double Forward=To.Dot(Way);
                    const double Side=FMath::Abs(To.Dot(FVector::UpVector.Cross(Way)));
                    if (Forward>12. && Forward<184. && Side<93. && Now-It->Blade.Start<.36)
                        Art.Missed=Now+FMath::Clamp(Forward/940.-.139,-.068,.066);
                    break;
                }
        const double Over=Now-Art.Missed;
        const double Fall=FMath::Max(Art.Missed+.151,Art.Overhead+.126);
        const double Bank=T.Life && !Stun?FMath::SmoothStep(.0,.116,Over)*(1.-FMath::SmoothStep(Fall,Fall+.193,Now)):0.;
        const double Tip=Bank*(36.-53.*FMath::SmoothStep(.131,.347,Over));
        const FRotator R(Roll+Hurt*(I?-14:14)+Tip,Art.Yaw-90.+Twirl+Back*.7+74.*Throw,Tilt+Back*.89+Bank*26.);
        const FVector Pivot=FVector::UpVector*(Art.Sculpt?46.*Big*(Jump+Land):0.);
        const FVector P=Art.Last-Dir*(21.*Windup+17.*Hurt+Back+32.*Throw)+
            FVector::UpVector.Cross(Dir)*(33.*Throw)+Pivot-R.RotateVector(Pivot)+
            FVector(0,0,(Wisp?58.+13.*FMath::Sin(2.3*Now+I*1.7):0.)+Heft*Bob+Heft*Leap*40+Pounce*FMath::Sin(UE_DOUBLE_PI*Impact)+Bounce+FlyHeight+126.*Bank);
        const double Fade=T.Life?1.:1.-FMath::SmoothStep(.13,1.,Finish);
        const FVector Scale=(Art.Sculpt?FVector(1.,1.,1.-Windup*.12):FVector(.94,.76,.86))*Fade*Big;
        FTransform Body(R,P+FVector(0,0,Art.Sculpt?0:41*Big),Scale);
        // Follow the visible body through the jump and catch. Keep the
        // health bar clear of the crown even during the tumble.
        Art.Crown=P-Pivot+R.RotateVector(Pivot)+FVector(0,0,(Art.Elder?104.:Boar?186.:Wisp?152.:133.)*Big+18.*Throw);
        // Keep both sides of the hit still for the same beat, then let
        // the target tumble away. No AI clock or hit volume moves here.
        const double Release=Now-Art.Struck-Art.Pause;
        if (Now>=Art.Struck && Release<.26)
        {
            const double Kick=FMath::SmoothStep(0.,.072,Release)*(1.-FMath::SmoothStep(.072,.26,Release));
            const bool Slam=Art.Strike==Heavy;
            const double Side=Art.Strike==Light4?26.:0.;
            const FVector Shift=(-Dir*(Slam?21.:11.)+FVector::UpVector.Cross(Dir)*Side+
                FVector::UpVector*(Slam?7.:14.))*Kick;
            Body.AddToTranslation(Shift);
            Art.Crown+=Shift;
            const float Weight=float(1.-FMath::SmoothStep(0.,.092,Release));
            Body.BlendWith(Art.Caught,Weight);
            Art.Crown=FMath::Lerp(Art.Crown,Art.CaughtCrown,double(Weight));
#if !UE_BUILD_SHIPPING
            if (FParse::Param(FCommandLine::Get(),TEXT("BladeWeight")))
                UE_LOG(LogTemp,Display,TEXT("SWORD_STOP %d %.5f %.3f %.3f"),
                    Art.Strike,Release,FVector::Dist(Body.GetLocation(),Art.Caught.GetLocation()),
                    FVector::Dist(Art.Crown,Art.CaughtCrown));
#endif
        }
        if (Out<1. || Strain>0.)
        {
            const FVector Shift(3.8*Strain*FMath::Sin(43.*Now),3.8*Strain*FMath::Sin(37.*Now+1.),-74.*(1.-Out));
            Body.AddToTranslation(Shift);
            Art.Crown+=Shift;
        }
        Model->SetWorldTransform(Body);
        const FLinearColor GlowColor=T.Spin?FLinearColor(1,.032f,.011f):FLinearColor(1,.55f,.067f);
        const float Intensity=Wind?float(.48+1.59*Windup):Lunging?float(1.35+Flash*1.91):0.f;
        Glow->SetWorldLocation(Body.GetLocation()+FVector(0,0,(Art.Sculpt?82.:41.)*Big));
        // A Wisp carries its own light between warnings.
        const bool Calm=Wisp && T.Life && Intensity<=0;
        const FLinearColor Flame(.12f,.86f,.78f);
        const FLinearColor Sap(.42f,.95f,.2f);
        Glow->SetLightColor(Calm?Flame:Climbing?Sap:GlowColor);
        Glow->SetIntensity((Intensity+float(Hurt)*1.28f)*1200.f+(Calm?1500.f+240.f*float(FMath::Sin(7.*Now+I)):0.f)+float(Roar)*700.f);
        if (auto* Mat=Cast<UMaterialInstanceDynamic>(Model->GetMaterial(0)))
        {
            const auto Color=GlowColor*Intensity+FLinearColor(.71f,1.f,1.45f)*float(Hurt+(Stun?.29:0.))+(Calm?Flame*.62f:FLinearColor(0,0,0,0))+Sap*float(.16*Roar);
            Mat->SetVectorParameterValue(TEXT("Edge"),Color);
            for (int J:{1,-1})
            {
                // The stump has no painted legs to swing.
                const FVector Lift=Art.Elder || Wisp?FVector::ZeroVector:Dir*(Stride*11.*J)+FVector(0,0,Speed*FMath::Max(0.,FMath::Cos(Art.Step)*J)*13.);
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
        const FVector Size=FVector(.16,.062,.017)*(1.-A)*(Part.Burst?1.36:.83);
        Part.Model->SetWorldTransform(FTransform(FRotator(A*314.,Part.Velocity.Rotation().Yaw+T*447.,A*180),P,Size));
    }
}
