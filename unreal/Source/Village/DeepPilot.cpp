#include "Camp.h"
#include "CampJournal.h"
#include "TrailRules.h"
#include "Engine/World.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "GameFramework/PlayerController.h"
#include "Misc/ScopeExit.h"

#if !UE_BUILD_SHIPPING
// Plays one whole trip with the same buttons a player has. It walks, blocks,
// rolls and swings in game time, so a slow recording still shows a fair fight.
// It never sets health, positions, hits or progress.
struct FDeepPilot
{
    double Began=-1,Until=0,Swing=0,Guard=-1,Report=0,Stuck=0,Asked=-10,Done=-1;
    FVector Last=FVector::ZeroVector;
    int32 Dodge=0,Falls=0;
    bool Held=false,Was=false,Berries=false;
    uint8 Seen=0;
};

void ACamper::DeepPilot(float Dt)
{
    static const bool Wanted=FParse::Param(FCommandLine::Get(),TEXT("DeepPilot"));
    FString Test;
    if (!Wanted || !ACampMode::TestWorld(Test)) return;
    using namespace BladeRules;
    auto* PC=Cast<APlayerController>(GetController());
    auto* State=GetWorld()->GetGameState<ACampState>();
    if (!PC || !State || Crossing() || InOpening()) return;
    if (!Pilot) Pilot=MakeShared<FDeepPilot>();
    auto& A=*Pilot;
    const double Now=State->StageTime();
    if (A.Began<0) A.Began=Now;
    const FVector P=GetActorLocation();
    const auto& Run=State->Deep;
    if (Now>A.Report)
    {
        A.Report=Now+1.;
        int32 Alive=0;
        for (const auto& T:State->Pack) Alive+=T.Wild() && T.Life;
        UE_LOG(LogTemp,Display,TEXT("DEEP_SAMPLE %.2f in=%d level=%d best=%d won=%d fire=%d picked=%d foes=%d life=%d falls=%d x=%.0f y=%.0f margin=%.0f"),
            Now-A.Began,int(InDeep()),Run.Level,Run.Best,int(Run.Cleared),int(Run.Lit),int(Run.Picked),Alive,int(Blade.Life),A.Falls,
            P.X-TrailRules::Offset,P.Y,InDeep() && Run.Level?Run.Map().Margin({P.X-TrailRules::Offset,P.Y}):0.);
    }
    static const int32 Pick=[]{ int32 N=0; FParse::Value(FCommandLine::Get(),TEXT("DeepLevel="),N); return N; }();
    if (Pick && !Run.Level && DeepLevel()!=Pick) DeepChoose(Pick<DeepLevel()?-1:1);
    // Give the world a moment on screen before the first step.
    if (Now-A.Began<2.5) return;
    auto Look=[&](FVector To)
    {
        const FRotator Want(-9.,(To-P).Rotation().Yaw,0);
        PC->SetControlRotation(FMath::RInterpTo(PC->GetControlRotation(),Want,Dt,3.2f));
    };
    auto Walk=[&](FVector To,bool Aim)
    {
        FVector Way=(To-P).GetSafeNormal2D();
        if (FVector::Dist2D(P,A.Last)<55.*Dt) A.Stuck+=Dt; else A.Stuck=FMath::Max(0.,A.Stuck-Dt);
        if (A.Stuck>.35) { A.Until=Now+.7; A.Dodge=-A.Dodge; if (!A.Dodge) A.Dodge=1; A.Stuck=0; }
        if (Now<A.Until) Way=Way.RotateAngleAxis(72.*A.Dodge,FVector::UpVector);
        AddMovementInput(Way);
        if (Aim) Look(P+Way*500.);
    };
    if (Rising()) return;
    const FVector Before=A.Last;
    ON_SCOPE_EXIT { A.Last=P; };
    if (Before.IsZero()) return;

    if (Blade.Down())
    {
        if (!A.Was) { ++A.Falls; UE_LOG(LogTemp,Display,TEXT("DEEP_STEP fell %d"),A.Falls); }
        A.Was=true;
        if (Now-A.Asked>2.) { A.Asked=Now; BladeInput(GetUp); }
        return;
    }
    A.Was=false;

    if (!bInWood)
    {
        if (A.Done>=0 && Now-A.Done>3.5) FPlatformMisc::RequestExit(false);
        if (A.Done<0 && A.Seen)
        {
            A.Done=Now;
            UE_LOG(LogTemp,Display,TEXT("DEEP_STEP home %.1f falls=%d best=%d"),Now-A.Began,A.Falls,Run.Best);
        }
        return;
    }
    auto Tap=[&](uint8 Want)
    {
        if (DeepUse()!=Want || Now-A.Asked<1.2) return false;
        A.Asked=Now;
        Interact();
        return true;
    };
    if (!InDeep())
    {
        const FVector Gate(TrailRules::Offset+DeepWood::GateX,DeepWood::GateY,93);
        // One press of the picker a frame. Go in once it shows the right level.
        if (Pick && !Run.Level && DeepLevel()!=Pick && DeepUse()==DeepWay::Enter) return;
        if (!Tap(DeepWay::Enter)) Walk(Gate,true);
        return;
    }
    if (!Run.Level) return;
    A.Seen|=1;
    const auto& M=Run.Map();

    // Nearest living foe that has noticed us, or one close enough to start on.
    const FThorn* Foe=nullptr;
    int32 Index=INDEX_NONE;
    double Gap=1150.;
    bool Threat=false;
    for (int32 I=GladeSize;I<State->Pack.Num();++I)
    {
        const auto& T=State->Pack[I];
        if (!T.Wild() || !T.Life || (T.Stop>1 && DeepWood::Fight(M.Glades[T.Stop-2].Kind) && !Run.Won(T.Stop-2))) continue;
        const double D=FVector::Dist2D(T.Point,P);
        if (T.Target==Slot && (T.Phase==Tell || T.Phase==Attack))
        {
            const double Left=WarningLeft(T,Now);
            if (Accented(T.Spin,Left))
            {
                Threat=true;
                if (A.Held) { AttackRelease(); A.Held=false; }
                if (T.Spin)
                {
                    // Roll across the blow, toward whichever side is open.
                    const FVector Way=(T.Point-P).GetSafeNormal2D(),Side(-Way.Y,Way.X,0);
                    const double Room=M.Margin({P.X+Side.X*330.-TrailRules::Offset,P.Y+Side.Y*330.});
                    AddMovementInput(Room<-60.?Side:-Side);
                    if (Now-A.Asked>.3) { A.Asked=Now; BeginRun(); EndRun(); }
                }
                else if (A.Guard<0) { RaiseShield(); A.Guard=Now+.42; }
            }
        }
        if (D<Gap) { Gap=D; Foe=&T; Index=I; }
    }
    if (A.Guard>=0 && Now>A.Guard) { LowerShield(); A.Guard=-1; }
    if (Foe)
    {
        if (Threat || A.Guard>=0) return;
        if (!Blade.Focus && Gap<900. && Now-A.Asked>.5) { A.Asked=Now; BladeInput(Focus); }
        if (!Blade.Focus) Look(Foe->Point);
        if (A.Held)
        {
            if (Now>A.Swing) { AttackRelease(); A.Held=false; A.Swing=Now+.2; }
            return;
        }
        const double Reach=Foe->Girth()+105.;
        if (Gap>Reach) { Walk(Foe->Point,false); if (Gap>Reach+90.) return; }
        // Hold the blade for someone who is staggered. Keep breath for a roll.
        const bool Open=Foe->Phase==Stunned && Now-Foe->At<.8;
        if (Now>A.Swing && !Blade.Attacking() && Blade.Energy>(Open?14:30))
        {
            AttackPress();
            if (Open) { A.Held=true; A.Swing=Now+.31; }
            else { AttackRelease(); A.Swing=Now+.16; }
        }
        return;
    }
    if (A.Held) { AttackRelease(); A.Held=false; }

    // One look down a side path on the way, like anyone would.
    const DeepWood::Spot Here{P.X-TrailRules::Offset,P.Y};
    for (int32 I=0;I<int32(M.Pockets.size());++I)
    {
        const auto& K=M.Pockets[I];
        if ((Run.Picked & (1<<I)) || !Run.Won(K.From)) continue;
        const auto& From=M.Glades[K.From].At;
        const bool On=FMath::Abs(Here.X-From.X)<70.;
        if (Tap(DeepWay::Pick)) return;
        Walk(FDeepRun::Point(On || DeepWood::Far(Here,K.At)<K.Radius?K.At:From),true);
        return;
    }
    for (int32 I=0;I<DeepWood::Stops;++I)
    {
        const auto& G=M.Glades[I];
        const bool Fire=G.Kind==DeepWood::Fire;
        if (Fire?Run.Lit:!DeepWood::Fight(G.Kind) || Run.Won(I)) continue;
        if (Fire && Tap(DeepWay::Rest)) return;
        const double X=FMath::Min(G.At.X,Here.X+240.);
        // Walk around a fire, not through it.
        const DeepWood::Glade* Hearth=nullptr;
        for (const auto& Camp:M.Glades) if (Camp.Kind==DeepWood::Fire) Hearth=&Camp;
        if (Hearth && !Fire && FMath::Abs(Here.X-Hearth->At.X)<230. && Here.X<Hearth->At.X+90.)
        {
            Walk(FDeepRun::Point({Here.X+150.,Hearth->At.Y+175.}),true);
            return;
        }
        // Come back to the middle of a clearing before taking the trail out.
        Walk(Here.X>G.At.X-300.?FDeepRun::Point(G.At):FDeepRun::Point({X,M.Path(X)}),true);
        return;
    }
    if (!Tap(DeepWay::Home)) Walk(FDeepRun::Point({M.Glades.back().At.X+DeepWay::Out,M.Glades.back().At.Y}),true);
}
#endif
