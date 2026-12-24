#include "Camp.h"
#include "Thorns.h"
#include "TrailRules.h"
#include "CollisionQueryParams.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "GameFramework/PlayerController.h"

// The Old Stump sits half buried until somebody walks up to it. Then the
// ground gives way, it pulls itself out, and only after that does it fight.
// The host owns the moment. Nobody near it can be hurt, and neither can it.

void FThornScene::Rouse(ACampState& State,ACampMode& Host,FThorn& T,FThornClock& C,ACamper& First,int32 Index,double Now)
{
    using namespace BladeRules;
    T.Met=true;
    T.Target=0;
    T.Yaw=(First.GetActorLocation()-T.Point).GetSafeNormal2D().Rotation().Yaw;
    T.PhaseAt(Rise,Now);
    C.Next=0;
    for (TActorIterator<ACamper> It(State.GetWorld());It;++It)
        if (It->Rising()==&T)
            It->BladeClock.Invulnerable=FMath::Max(It->BladeClock.Invulnerable,Now+RiseTime);
    Host.BattleEvent(TEXT("boss_rose"),&First,T.Id(Index),T.Point);
    State.ForceNetUpdate();
}

const FThorn* ACamper::Rising() const
{
    const auto* State=GetWorld()->GetGameState<ACampState>();
    if (!State || !bInWood || Blade.Down() || Crossing()) return nullptr;
    const double Now=State->StageTime();
    for (const auto& T:State->Pack)
        if (T.Boss && T.Life && T.Phase==BladeRules::Rise && Now-T.At<BladeRules::RiseTime &&
            FVector::Dist2D(T.Point,GetActorLocation())<BladeRules::RiseNear) return &T;
    return nullptr;
}

void ACamper::ServerRiseSkip_Implementation()
{
    auto* State=GetWorld()->GetGameState<ACampState>();
    const auto* Seen=Rising();
    if (!State || !Seen) return;
    // One player's hurry never cuts the scene short for somebody else.
    for (TActorIterator<ACamper> It(GetWorld());It;++It)
        if (*It!=this && It->Slot && It->Rising()==Seen) return;
    for (auto& T:State->Pack)
        if (&T==Seen) T.At=State->StageTime()-BladeRules::RiseTime;
    BladeClock.Invulnerable=State->StageTime();
    State->ForceNetUpdate();
}

void ACamper::RiseTick()
{
    auto* PC=Cast<APlayerController>(GetController());
    if (!PC) return;
    const auto* T=Rising();
    const bool Hold=T!=nullptr;
    if (Hold!=bRiseHold)
    {
        if (Hold)
        {
            StopJumping();
            EndRun();
            EndWalk();
            CancelBladeInput();
            GetCharacterMovement()->StopMovementImmediately();
        }
        bRiseHold=Hold;
        PC->SetIgnoreMoveInput(Hold);
        PC->SetIgnoreLookInput(Hold);
        // Come back to the fight already facing it.
        if (!Hold)
            if (const auto* State=GetWorld()->GetGameState<ACampState>())
                for (const auto& Foe:State->Pack)
                    if (Foe.Boss && Foe.Life && Foe.Met && FVector::Dist2D(Foe.Point,GetActorLocation())<BladeRules::RiseNear)
                        PC->SetControlRotation(FRotator(-9,(Foe.Point-GetActorLocation()).Rotation().Yaw,0));
    }
    if (!T || PC->bShowMouseCursor) return;
    const double Age=GetWorld()->GetGameState<ACampState>()->StageTime()-T->At;
    if (Age>.6 && PC->WasInputKeyJustPressed(EKeys::F)) ServerRiseSkip();
}

bool ACamper::RiseCamera(const ACampState& State,FMinimalViewInfo& View)
{
    using namespace BladeRules;
    const auto* T=Rising();
    if (!T) return false;
    const double Now=State.StageTime(),Age=FMath::Max(0.,Now-T->At);
    const FVector Front=FRotator(0,T->Yaw,0).Vector(),Side(-Front.Y,Front.X,0);
    const FVector Mine=GetActorLocation()*FVector(1,1,0);
    FVector Eye,Target;
    if (Age<RiseUp)
    {
        // Over the shoulder: a quiet clearing with a stump in the middle.
        const FVector Way=(T->Point-Mine).GetSafeNormal2D(),Off(-Way.Y,Way.X,0);
        // A companion still on the trail can have a whole grove
        // between their shoulder and the Stump. Start that view
        // at the edge of the clearing, on their own line of sight.
        const double Excess=FMath::Max(0.,FVector::Dist2D(T->Point,Mine)-740.);
        Eye=Mine+Way*(Excess-238.+34.*Age)+Off*84.+FVector(0,0,176);
        Target=T->Point+FVector(0,0,62);
        View.FOV=float(56.-4.*Age);
    }
    else if (Age<RiseStand)
    {
        // Down in the leaves while it comes up.
        const double U=FMath::SmoothStep(RiseUp,RiseStand,Age);
        Eye=T->Point+Front*(527.+388.*U)+Side*(187.-127.*U)+FVector(0,0,44.+43.*U);
        Target=T->Point+FVector(0,0,FMath::Lerp(79.,217.,U));
        View.FOV=64;
    }
    else
    {
        const double U=FMath::SmoothStep(RiseStand,RiseTime,Age);
        Eye=T->Point+Front*(1060.-61.*U)-Side*(116.+96.*U)+FVector(0,0,78.+16.*U);
        // Low enough to stand it above its own name.
        Target=T->Point+FVector(0,0,221.+8.*U);
        View.FOV=62;
    }
    if (Age>=RiseUp)
    {
        // Stay on this side of any rock or tree.
        const FVector From=T->Point+FVector(0,0,140);
        FHitResult Hit;
        if (GetWorld()->LineTraceSingleByObjectType(Hit,From,Eye,FCollisionObjectQueryParams(ECC_WorldStatic)))
            Eye=Hit.ImpactPoint+(From-Eye).GetSafeNormal()*28.;
        HideForShot();
    }
    // The ground moves under everyone, hardest as it breaks free.
    const double Quake=bSteadyBlade?0.:4.3*FMath::SmoothStep(.35,RiseUp+.35,Age)*(1.-FMath::SmoothStep(RiseStand-.2,RiseStand+.75,Age));
    Eye+=FVector(FMath::Sin(Now*47.),FMath::Sin(Now*39.+1.),FMath::Sin(Now*53.+2.))*Quake;
    View.Location=Eye;
    View.Rotation=(Target-Eye).Rotation();
    View.Rotation.Roll=float(.12*Quake*FMath::Sin(Now*31.));
    return true;
}
