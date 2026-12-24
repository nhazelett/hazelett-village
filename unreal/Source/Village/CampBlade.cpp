#include "Camp.h"
#include "LotWork.h"
#include "CampAnimation.h"
#include "SwordFeedback.h"
#include "StumpRoots.h"
#include "CampJournal.h"
#include "Components/SkeletalMeshComponent.h"
#include "CampRules.h"
#include "TrailRules.h"
#include "Camera/CameraComponent.h"
#include "Curves/CurveFloat.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "GameFramework/PlayerController.h"
#include "GameFramework/PlayerState.h"
#include "GameFramework/RootMotionSource.h"
#include "GameFramework/SpringArmComponent.h"
#include "HAL/FileManager.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"
#include "TimerManager.h"

namespace
{
using namespace BladeRules;
FString FriendId(int Seat) { return FString::Printf(TEXT("local-%d"),Seat); }

// Multiple local windows share a machine. Keep comfort choices per seat,
// outside the host world and its backup. A test gets its own directory.
FString CameraFile(int32 Seat)
{
    auto Root=FPaths::ProjectSavedDir();
    FString Test;
    if (ACampMode::TestWorld(Test)) Root=Root/TEXT("Tests")/Test;
    return Root/TEXT("Preferences")/FString::Printf(TEXT("SwordCamera-%d.txt"),Seat);
}

// A sideways dodge keeps a straight swept path. Only the visible
// bearing changes, first off the outside foot and then back to lock.
// Unwrap the target continuously when crossing directly underneath.
double Bearing(ACamper& Fighter,const ACampState& State,double Now)
{
    const auto& Blade=Fighter.Blade;
    if (Blade.Action!=Dodge) return Blade.Facing;
    auto& Clock=Fighter.BladeClock;
    if (Blade.Start!=Clock.RollStart)
    {
        Clock.RollStart=Blade.Start;
        Clock.RollTo=Blade.RollFrom;
    }
    const int I=int(Blade.Focus)-1;
    if (State.Pack.IsValidIndex(I))
    {
        const FVector To=State.Pack[I].Point-Fighter.GetActorLocation();
        if (To.SizeSquared2D()>16.)
            Clock.RollTo+=FMath::UnwindDegrees(To.Rotation().Yaw-Blade.Facing-Clock.RollTo);
    }
    else Clock.RollTo=0.;
    const auto Phase=SwordFeedback::Shoulder(Now-Blade.Start);
    return Blade.Facing+Blade.RollFrom*Phase.Enter+Clock.RollTo*Phase.Exit;
}

struct FImpactView
{
    double Distance=0.,Side=0.,Up=0.,Lens=0.;
};

// A confirmed block pushes back into the shoulder. Deflection pulls
// in toward the catch and lifts with the shield. Offsets are absolute,
// so a second impact or a frame hitch cannot accumulate drift in the aim.
FImpactView Impact(double T,bool Sword,uint8 Kind,uint8 Action)
{
    if (T<0. || (Sword && Action==Leap)) return {};
    if (Sword && Action==Heavy && T<.70)
    {
        // The camera travels across the cut while the two figures hold.
        // Recoil once on impact and release on the way back to the trail.
        const double Press=1.-FMath::SmoothStep(0.,.193,T);
        const double Drift=FMath::SmoothStep(.007,.288,T);
        const double EaseOut=1.-FMath::SmoothStep(SlamHold,.70,T);
        const double Kick=FMath::SmoothStep(.024,.12,T)*(1.-FMath::SmoothStep(.12,.268,T));
        return {(-42.*Press-18.*Drift+24.*Kick)*EaseOut,(6.6-27.*Drift-8.*Kick)*EaseOut,
            (-7.*Press+14.*Drift)*EaseOut,(-3.85*Press+1.93*Kick-1.3*Drift)*EaseOut};
    }
    if (T>=.32) return {};
    if (!Sword && (Kind==Ring || Kind==Catch))
    {
        const bool Turned=Kind==Ring;
        const double Pulse=1.-FMath::SmoothStep(.037,Turned?.31:.25,T);
        const double Kick=(1.-FMath::SmoothStep(0.,.11,T))*Pulse;
        const double Lift=Pulse-Kick;
        if (Turned) return {-23.*Pulse,-10.*Kick-4.*Lift,7.*Lift-5.*Kick,-3.15*Pulse};
        return {14.*Pulse,6.4*Kick,-5.*Lift-4.*Kick,.85*Pulse};
    }
    if (Sword && (Action==Light4 || Action==Riposte))
    {
        // One follow-through along the line of the cut, then settle.
        const double Force=Action==Light4?.79:.62;
        const double Duration=.273;
        const double Fade=Force*(1.-FMath::SmoothStep(.057,Duration,T));
        const double CatchUp=1.-FMath::SmoothStep(.042,.188,T);
        const double LensReturn=FMath::SmoothStep(.04,.106,T)*(1.-FMath::SmoothStep(.106,.247,T));
        const double Turn=FMath::SmoothStep(.013,.104,T);
        const double Across=FMath::Lerp(-12.,4.,Turn);
        return {(-29.*CatchUp+13.*LensReturn)*Fade,Across*Fade,
            -3.5*(1.-Turn)*Fade,(-3.85*CatchUp+1.86*LensReturn)*Fade};
    }
    const double Pulse=(!Sword && Kind==Skip?1.:.41)*(1.-FMath::SmoothStep(.018,.27,T));
    const double Sign=Sword && (Action==Light2 || Action==ReturnCut)?-1.:1.;
    return {-14.*Pulse,5.2*Sign*Pulse*(1.-FMath::SmoothStep(0.,.12,T)),-1.1*Pulse,-2.25*Pulse};
}

int GetTarget(const ACampState& State,const ACamper& Camper,bool Cycle,double Radius,bool Assist=false)
{
    const FVector P=Camper.GetActorLocation();
    const int Current=int(Camper.Blade.Focus)-1;
    int Choice=0;
    double Best=Radius;
    for (int I=0;I<State.Pack.Num();++I)
    {
        const auto& T=State.Pack[I];
        const FVector Diff=T.Point-P;
        const double D=Diff.Size2D();
        if (!T.Life || D>Radius || !FThorn::Clear(*State.GetWorld(),P,T.Point)) continue;
        if (I==Current && !Cycle) return I+1;
        if (Assist && FMath::Abs(FMath::UnwindDegrees(Diff.Rotation().Yaw-Camper.BladeClock.Aim))>47.) continue;
        if (Cycle && I!=Current) return I+1;
        if (D<Best) { Best=D; Choice=I+1; }
    }
    return Choice;
}
}

void ACamper::AttackPress()
{
    if (Building()) BuildClick();
    else if (HasBowOut()) SendHunt(HuntAction::Fire);
    else if (WithBlade()) BladeInput(BladeRules::Press);
    else GatherPress();
}
void ACamper::AttackRelease() { if (WithBlade()) BladeInput(BladeRules::Release); }
void ACamper::RaiseShield() { if (WithBlade()) BladeInput(BladeRules::Raise); }
void ACamper::LowerShield() { if (WithBlade()) BladeInput(BladeRules::Lower); }
void ACamper::ReleaseHelp() { if (bInWood) BladeInput(BladeRules::StopHelp); }
void ACamper::ReleaseRise() { if (bInWood) BladeInput(BladeRules::CancelUp); }

void ACamper::CancelBladeInput()
{
    ShiftAt=-1;
    if (WithBlade()) BladeInput(BladeRules::Cancel);
}

void ACamper::BladeInput(uint8 Button)
{
    const auto* PC=Cast<APlayerController>(GetController());
    if ((!WithBlade() && !Blade.Down()) || bJournal || !PC || PC->bShowMouseCursor || Crossing() || FitView || InOpening()) return;
    if (Rising() && Button!=BladeRules::Cancel) return;
    const FVector Direction=GetLastMovementInputVector();
    const float Heading=Button==BladeRules::Roll && !Direction.IsNearlyZero() ?
        Direction.Rotation().Yaw : MoveHeading();
    if (!HasAuthority() && IsLocallyControlled() && GetMesh())
        if (auto* Anim=Cast<UCampAnimation>(GetMesh()->GetAnimInstance()))
        {
            const bool Free=bInWood && Blade.Action==BladeRules::Ready && !Blade.Down() &&
                !Blade.Helping && Blade.Charge<0. && GetCharacterMovement()->IsMovingOnGround();
            Anim->PendingBlade.Request(Button,Blade.Energy,Free,GetWorld()->GetTimeSeconds());
        }
    ServerBlade(Button,Heading);
}

float ACamper::MoveHeading() const
{
    if (bInWood && Blade.Focus)
        if (const auto* State=GetWorld()->GetGameState<ACampState>(); State && State->Pack.IsValidIndex(Blade.Focus-1))
            return float((State->Pack[Blade.Focus-1].Point-GetActorLocation()).Rotation().Yaw);
    return float(GetControlRotation().Yaw);
}

double ACamper::WarningLeft(const FThorn& Thorn,double Now) const
{
    const auto* Peer=!HasAuthority() && Thorn.Target==Slot?GetPlayerState():nullptr;
    const double Lead=Peer?BladeRules::ResponseLead(Peer->GetPingInMilliseconds()):0.;
    return Thorn.At+Thorn.Strike().Contact()-Now-Lead;
}

void ACamper::BladeImpact(uint8 Effect,uint8 Move,double Now)
{
    if (Effect==BladeRules::Contact)
    {
        ContactAt=Now;
        ContactMove=Move;
    }
    else
    {
        CatchAt=Now;
        CatchKind=Effect;
    }
}

// Follow the boom in camera space. The pawn and manual aim still move
// immediately. A new hit changes the target without teleporting the eye.
void ACamper::EaseBladeCamera(float Dt,FMinimalViewInfo& View)
{
    const auto* Arm=bInWood && WithBlade() && !Crossing() && !FitView?
        FindComponentByClass<USpringArmComponent>():nullptr;
    if (!Arm)
    {
        BladeFov=0;
        if (!bInWood && !FitView && !Crossing())
            if (auto* State=GetWorld()->GetGameState<ACampState>(); State && State->StoryScene.Village.Raising)
                LotWork::Frame(*State,*this,View);
        return;
    }
    const FVector Pivot=Arm->GetComponentLocation();
    // The canopy material hides nearby pine branches and trunks in the
    // middle of this view. Let the long Stump boom use those last metres
    // instead of jumping forward when it grazes a trunk. A second sweep
    // still stops the camera at rocks, walls and any other obstruction.
    if (StumpFrame>.001f && Arm->IsCollisionFixApplied())
    {
        const FVector Start=Pivot+Arm->TargetOffset;
        const FVector Full=Arm->GetUnfixedCameraPosition();
        FCollisionQueryParams Query(TEXT("GroveCamera"),false,this);
        const auto Probe=FCollisionShape::MakeSphere(Arm->ProbeSize);
        FHitResult Hit;
        if (GetWorld()->SweepSingleByChannel(Hit,Start,Full,FQuat::Identity,Arm->ProbeChannel,Probe,Query)
            && !Hit.bStartPenetrating && Hit.GetComponent() && Hit.GetComponent()->ComponentHasTag(TEXT("FadingPine")))
        {
            const FVector From=Hit.Location;
            const FVector End=From+(Full-From).GetClampedToMaxSize(299.*StumpFrame);
            Query.AddIgnoredComponent(Hit.GetComponent());
            View.Location=GetWorld()->SweepSingleByChannel(Hit,Start,End,FQuat::Identity,Arm->ProbeChannel,Probe,Query)?
                FVector(Hit.Location):End;
        }
    }
    if (bSteadyBlade) { BladeFov=0; return; }
    const FVector Target=View.Rotation.UnrotateVector(View.Location-Pivot);
    const float Weight=BladeFov>0.f && Dt<.12f?1.f-FMath::Exp(-21.f*Dt):1.f;
    BladeFov=FMath::Lerp(BladeFov,View.FOV,Weight);
    View.FOV=BladeFov;
    BladeOrbit=FMath::Lerp(BladeOrbit,Target,double(Weight));
    const FVector Eye=Pivot+View.Rotation.RotateVector(BladeOrbit);
    // Never ease through a wall or lag behind a collision correction.
    if (Arm->IsCollisionFixApplied() || (Arm->bDoCollisionTest && !Eye.Equals(View.Location,.5) &&
        GetWorld()->SweepTestByChannel(Pivot+Arm->TargetOffset,Eye,FQuat::Identity,Arm->ProbeChannel,
            FCollisionShape::MakeSphere(Arm->ProbeSize),FCollisionQueryParams(TEXT("BladeCamera"),false,this))))
        BladeOrbit=Target;
    else View.Location=Eye;
}

void ACamper::AimAtTarget(float Dt)
{
    if (!Blade.Focus) LockRate=FRotator::ZeroRotator;
    auto* PC=Cast<APlayerController>(GetController());
    auto* State=GetWorld()->GetGameState<ACampState>();
    if (!State || !PC || PC->bShowMouseCursor || FitView) return;
    if (CameraSeat!=Slot && CampRules::ValidSlot(Slot))
    {
        CameraSeat=Slot;
        const FString Path=CameraFile(Slot);
        FString Choice;
        const int64 Size=IFileManager::Get().FileSize(*Path);
        bSteadyBlade=Size>0 && Size<=32 &&
            FFileHelper::LoadFileToString(Choice,*Path) && Choice==TEXT("Steady");
#if !UE_BUILD_SHIPPING
        if (FParse::Param(FCommandLine::Get(),TEXT("BladeWeight")))
            UE_LOG(LogTemp,Display,TEXT("SWORD_PREF %d %d"),Slot,int(bSteadyBlade));
#endif
    }
    if (bInWood && CameraSeat && PC->WasInputKeyJustPressed(EKeys::F7))
    {
        bSteadyBlade=!bSteadyBlade;
        CameraChanged=State->StageTime();
        const FString Path=CameraFile(CameraSeat);
        IFileManager::Get().MakeDirectory(*FPaths::GetPath(Path),true);
        if (!FFileHelper::SaveStringToFile(bSteadyBlade?TEXT("Steady"):TEXT("Impact"),
            *Path,FFileHelper::EEncodingOptions::ForceUTF8WithoutBOM))
            CAMP_LOG(Warning,TEXT("Could not save sword camera choice for player %d."),CameraSeat);
    }
    double Near=2200.,Elder=2200.;
    const bool AimBow=HasBowOut();
    const auto& Story=State->Story;
    const auto& Hunter=Story.Hunt.For(Slot);
    const auto* Prey=Hunter.Prey.IsEmpty()?nullptr:Story.Hunt.Animals.FindByPredicate(
        [&](const auto& Animal){ return Animal.Id==Hunter.Prey; });
    const bool Watching=Prey && !AimBow;
    StudyFrame=FMath::FInterpTo(StudyFrame,Watching?1.f:0.f,Dt,5.f);
    if (StudyFrame<.001f) StudyFrame=0;
    BowFrame=FMath::FInterpTo(BowFrame,AimBow?1.f:0.f,Dt,13.f);
    if (BowFrame<.001f) BowFrame=0;
    if (bInWood && !Crossing() && !AimBow)
        for (const auto& T:State->Pack)
            if (T.Life)
            {
                const double Gap=FVector::Dist2D(T.Point,GetActorLocation());
                Near=FMath::Min(Near,Gap);
                if (T.Boss && T.Met) Elder=FMath::Min(Elder,Gap);
            }
    if (bInWood && !Crossing() && !AimBow)
    {
        // Keep room for the last shower of leaves. Hand aim and
        // movement straight back to the player on the killing blow.
        const double Gap=OldStump::ClosingDistance(*State,GetActorLocation(),State->StageTime());
        Near=FMath::Min(Near,Gap);
        Elder=FMath::Min(Elder,Gap);
    }
    StumpFrame=FMath::FInterpTo(StumpFrame,float(1.-FMath::SmoothStep(780.,1520.,Elder)),Dt,4.f);
    if (StumpFrame<.001f) StumpFrame=0;
    const float Frame=float(1.-FMath::SmoothStep(500.,1150.,Near));
    BattleFraming=FMath::FInterpTo(BattleFraming,Frame,Dt,5.f);
    if (BattleFraming<.001f) BattleFraming=0;
    // Tab belongs to the nearest foe first, then to the wildlife.
    if (Story.HasHunt() && !AimBow && Near>1900. && !UsingPost() && !Crossing() && PC->WasInputKeyJustPressed(EKeys::Tab))
        SendHunt(HuntAction::Lock);
    if (Watching && !Crossing())
    {
        const FVector Look=Prey->At(State->StageTime())-GetActorLocation();
        const FRotator Held(-9.,Look.Rotation().Yaw+5.,0);
        PC->SetControlRotation(FMath::RInterpTo(PC->GetControlRotation(),Held,Dt,5.5f));
    }
    const bool FollowHit=SwordFeedback::FollowBlade(ContactMove,ContactAt,CatchKind,CatchAt);
    const double Age=State->StageTime()-(FollowHit?ContactAt:CatchAt);
    const auto Hit=bInWood && !bSteadyBlade && !Crossing()?
        Impact(Age,FollowHit,CatchKind,ContactMove):FImpactView{};
    const double T=State->StageTime()-Blade.Start;
    // Lead the upward slash a little, linger through the plunge. Only
    // the local fighter steers this view, including with F7 enabled.
    const double Follow=bInWood?SwordFeedback::AirView(Blade.Action,T,Blade.LinkedFrom):0.;
    FlightFrame=FMath::FInterpTo(FlightFrame,float(Follow),Dt,19.f);
    if (FlightFrame<.0001f || !bInWood) FlightFrame=0;
    // Keep the same side of the clearing when a roll passes under
    // the stump. Let the two fighters trade places in the frame.
    const auto* Focused=State->Pack.IsValidIndex(int(Blade.Focus)-1)?&State->Pack[Blade.Focus-1]:nullptr;
    const bool Duel=Focused && Focused->Boss && bInWood && !Crossing();
    const FVector ToStump=Duel?Focused->Point-GetActorLocation():FVector::ZeroVector;
    const double Turn=Duel?FMath::UnwindDegrees(ToStump.Rotation().Yaw-PC->GetControlRotation().Yaw):0.;
    const bool Reverse=Duel?(StumpSide<0.?Turn<36.:Turn<-80.):StumpSide<0. && StumpFrame>.003f;
    StumpSide=FMath::FInterpTo(StumpSide,Reverse?-1.f:1.f,Dt,7.8f);
    const bool Under=Duel && Blade.Action==BladeRules::Dodge && ToStump.SizeSquared2D()<FMath::Square(374.);
    StumpDuck=FMath::FInterpTo(StumpDuck,Under?1.f:0.f,Dt,Under?17.f:7.f);
    if (StumpDuck<.0001f) StumpDuck=0;
    const auto FrameView=SwordFeedback::Lens(BattleFraming,StumpFrame,FlightFrame,StumpSide,StumpDuck);
    if (auto* Arm=FindComponentByClass<USpringArmComponent>())
    {
        Arm->TargetArmLength=FrameView.Length+Hit.Distance-146*BowFrame;
        Arm->SocketOffset.Y=FrameView.Side+Hit.Side+FHuntRules::Get().Shoulder*BowFrame+124*StudyFrame;
        Arm->TargetOffset.Z=FrameView.Up+Hit.Up+(bInWood?16.*BowFrame:16.);
    }
    if (auto* Camera=FindComponentByClass<UCameraComponent>())
        Camera->SetFieldOfView(float(74.+Hit.Lens-15.*BowFrame));
#if !UE_BUILD_SHIPPING
    if (FParse::Param(FCommandLine::Get(),TEXT("BladeWeight")))
        UE_LOG(LogTemp,Display,TEXT("SWORD_LOCAL %d %.3f %.3f %.3f %.3f"),
            Slot,Hit.Distance,Hit.Side,Hit.Up,Hit.Lens);
#endif
    if (AimBow && !Crossing() && !Blade.Down())
    {
        SetActorRotation(FRotator(0,PC->GetControlRotation().Yaw,0));
        return;
    }
    if (!WithBlade() || Crossing() || Blade.Down()) return;
    if (Blade.Attacking() || Blade.Action==BladeRules::Dodge || Blade.Focus)
        SetActorRotation(FRotator(0,Bearing(*this,*State,State->StageTime()),0));
    if (PC->WasInputKeyJustPressed(EKeys::Tab)) BladeInput(BladeRules::Next);
    if (State->Pack.IsValidIndex(int(Blade.Focus)-1))
    {
        const FVector Delta=State->Pack[Blade.Focus-1].Point-GetActorLocation();
        const FRotator Aim=PC->GetControlRotation();
        // Keep both silhouettes clear. Movement still aims at the foe, not
        // the offset camera. Bias the view more as the attacker crowds in.
        const double Close=1.-FMath::SmoothStep(88.,345.,Delta.Size2D());
        // Hold a three-quarter view through the short back-and-forth
        // of a duel. Shift behind the shoulder only on a long approach.
        const double Profile=FMath::Lerp(65.,31.,FMath::SmoothStep(203.,664.,Delta.Size2D()));
        const double Offset=FMath::Lerp(BattleFraming*(29.+26.*Close),Profile,double(StumpFrame));
        const double AimYaw=Under && Delta.Size2D()<42.?Aim.Yaw:
            Delta.Rotation().Yaw-(Reverse?-Offset:Offset);
        const FRotator Desired(-12.-BattleFraming*5.+StumpFrame*1.6-FlightFrame*(5.-2.8*StumpFrame),AimYaw,0);
        // Ease into lock instead of jumping to full speed. At a half
        // turn keep the orbit direction, favouring the open side of the
        // shoulder camera when rolling through the target.
        const double Step=FMath::Min(double(Dt),.05);
        auto Gap=(Desired-Aim).GetNormalized();
        const double Side=Blade.Action==BladeRules::Dodge?1.:FMath::Sign(LockRate.Yaw);
        if (FMath::Abs(Gap.Yaw)>155. && Gap.Yaw*Side<0.) Gap.Yaw+=Side*360.;
        const double Limit=Duel?168.:360.;
        const double Speed=FMath::Clamp(Gap.Yaw*(Duel?5.7:7.),-Limit,Limit);
        LockRate.Yaw=FMath::FInterpConstantTo(LockRate.Yaw,Speed,Step,Duel?1420.:3900.);
        LockRate.Pitch=FMath::FInterpConstantTo(LockRate.Pitch,FMath::Clamp(Gap.Pitch*6.5,-120.,120.),Step,1500.);
        PC->SetControlRotation((Aim+LockRate*Step).GetNormalized());
    }
}

void ACamper::BattleStep(float Yaw,double Length,double Duration)
{
    if (Length<=.5 || Duration<=0.) return;
    const FVector Direction=FRotator(0,Yaw,0).Vector();
    TSharedPtr<FRootMotionSource> Motion;
    const bool Kicking=Blade.Action==BladeRules::Light4 && Blade.KickAt>=Blade.Start;
    if (Blade.Action==BladeRules::Dodge || Kicking)
    {
        // Keep the roll collision swept. If a wall blocks it, never
        // accelerate to make up the lost distance on the other side.
        const bool Moving=GetCharacterMovement()->GetCurrentAcceleration().Dot(Direction)>0.;
        auto Roll=MakeShared<FRootMotionSource_MoveToDynamicForce>();
        Roll->StartLocation=GetActorLocation();
        Roll->InitialTargetLocation=Roll->TargetLocation=Roll->StartLocation+Direction*Length;
        Roll->bRestrictSpeedToExpected=true;
        const auto* Defaults=GetDefault<ACamper>();
        Roll->TimeMappingCurve=Kicking?Defaults->KickOff:Moving?Defaults->RollThrough:Defaults->RollStop;
        Roll->FinishVelocityParams.Mode=ERootMotionFinishVelocityMode::ClampVelocity;
        Roll->FinishVelocityParams.ClampVelocity=Moving && !Kicking?float(CampRules::WalkCm):0.f;
        Motion=Roll;
    }
    else
    {
        auto Step=MakeShared<FRootMotionSource_ConstantForce>();
        Step->Force=Direction*(Length/Duration);
        Step->FinishVelocityParams.Mode=ERootMotionFinishVelocityMode::SetVelocity;
        Motion=Step;
    }
    Motion->InstanceName=Kicking?TEXT("ForestKick"):TEXT("ForestStep");
    Motion->Priority=900;
    Motion->Duration=float(Duration);
    Motion->AccumulateMode=ERootMotionAccumulateMode::Override;
    Motion->Settings.SetFlag(ERootMotionSourceSettingsFlags::IgnoreZAccumulate);
    GetCharacterMovement()->ApplyRootMotionSource(Motion);
}

bool ACamper::Spend(double Now,float Cost)
{
    if (Blade.Energy<Cost)
    {
        Blade.Denied=Now;
        ForceNetUpdate();
        return false;
    }
    Blade.Energy-=Cost;
    BladeClock.Regen=Now+BladeRules::RefillDelay;
    return true;
}

void ACamper::AdvanceBlade(ACampState& State,ACampMode& Host,double Now,bool Held,bool Sprint)
{
    using namespace BladeRules;
    auto& C=BladeClock;
    if (Held && RequestedPace==2) Sprint=true;
    const double Open=Blade.Attacking()?Blade.Start+NextStrike(Blade.Action,C.SlamHit,Held):C.Ready;
    if (Now<Open || (Blade.Attacking() && Moves[Blade.Action].Contact(C.Beat)>=0))
    {
        const bool CounterReady=Blade.Response && Now<=Blade.CounterUntil;
        // A tap during the descent survives a confirmed hit pause.
        // The host shortens the link on a miss, even without rendering.
        // A subsequent guard or roll still wins over this queued input.
        const double Window=QueueWindow(Blade.Action,C.SlamHit);
        const double Grace=Blade.Action==Heavy && !C.Beat?SlamHold:0.;
        if (!C.Queued && !C.Defense && (Open-Now<=Window || CounterReady))
        {
            C.Queued=true;
            C.QueuedUntil=Now+(CounterReady?Counter:Window+Grace)+.045;
            C.QueuedHeavy=Held;
            C.QueuedSprint=Sprint;
            C.QueuedYaw=C.Aim;
        }
        return;
    }
    if (!GetCharacterMovement()->IsMovingOnGround()) return;
    const int Active=Blade.Attacking()?int(Blade.Action):int(Ready);
    // Remember a hold started during recovery even if it finishes
    // after returning to ready. Blend from the actual pose below.
    const int Source=Held && Blade.Action==Ready && C.Pressed>=0 && C.Pressed>=Blade.Start?
        HoldSource(Active,C.Previous,C.Pressed-C.ChainEnd):Active;
    auto Action=Follow(Source,C.Previous,Now-C.ChainEnd,Held,Sprint,Now<=Blade.CounterUntil?Blade.Response:0);
    if (State.Story.Campaign())
    {
        if (Action==Light4 && !Skills.Gate(TEXT("fourth_cut")).IsEmpty()) Action=Light1;
        if (Action==Leap && !Skills.Gate(TEXT("leap")).IsEmpty()) Action=Heavy;
    }
    const auto& Cut=Moves[Action];
    if (!Spend(Now,Cut.Cost)) return;
    if (Blade.Action==Light4 && Blade.KickAt>=Blade.Start)
        GetCharacterMovement()->RemoveRootMotionSource(TEXT("ForestKick"));
    // The whole remaining sweep or counter can launch a jump.
    // The flip and rising step need the immediate link, before
    // both feet settle. Replicate the source for distant viewers.
    const bool Launch=Action==Leap && Launcher(Active);
    Blade.LinkedFrom=Launch || Now<=Open+.068?uint8(Active):0;
    Blade.Action=Action;
    Blade.Start=Now;
    Blade.LastCut=Action;
    Blade.LastCutAt=Now;
    Blade.Charge=-1;
    Blade.Response=0;
    Blade.CounterUntil=-1;
    Blade.Facing=C.Aim;
    C.Ready=Now+Cut.Duration;
    C.ChainEnd=C.Ready;
    C.SlamHit=false;
    C.Previous=Action;
    C.Beat=0;
    C.Queued=false;
    C.Defense=0;
    C.ParryUntil=-1;
    // With a direction held the movement component already has the
    // player's stride, including steering and collision. A planted cut
    // still takes its own step. Never replace a live jog with a lunge
    // whose finish velocity is zero.
    const bool Driving=!GetCharacterMovement()->GetCurrentAcceleration().IsNearlyZero() ||
        !GetPendingMovementInputVector().IsNearlyZero();
    double Distance=Driving && Action>=Light1 && Action<=Light4 ? 0. : Cut.Step;
    const FVector P=GetActorLocation();
    const int Index=GetTarget(State,*this,false,Blade.Focus?1950.:Cut.Range+Cut.Step,true)-1;
    FString Target=TEXT("whisperwood");
    if (!bInWood)
    {
        const FVector To=FHuntRules::Post()-P;
        Target=TEXT("post");
        if (FMath::Abs(FMath::UnwindDegrees(To.Rotation().Yaw-Blade.Facing))<48.)
        {
            Blade.Facing=To.Rotation().Yaw;
            Distance=FMath::Clamp(To.Size2D()-148.,0.,Distance);
        }
    }
    else if (State.Pack.IsValidIndex(Index))
    {
        const auto& T=State.Pack[Index];
        const FVector To=T.Point-P;
        Blade.Facing=To.Rotation().Yaw;
        Target=T.Id(Index);
        Distance=FMath::Clamp(To.Size2D()-114.,0.,Distance);
    }
    SetActorRotation(FRotator(0,Blade.Facing,0));
    C.RunningCut=Action==Light4 && Driving;
    C.BootTarget=0;
    Blade.Travel=float(Distance);
    BattleStep(Blade.Facing,Distance,ReleaseStep(Action));
    Host.BattleEvent(TEXT("sword_attack"),this,Target,P,Cut.Cost,FString(UTF8_TO_TCHAR(Cut.Id)));
    ForceNetUpdate();
}

void ACamper::FinishGuard(ACampMode& Host,double Now)
{
    if (!BladeClock.HoldingGuard) return;
    BladeClock.HoldingGuard=false;
    if (Blade.Action==BladeRules::Guard && Now>BladeClock.ParryUntil) Blade.Action=BladeRules::Ready;
    Host.BattleEvent(TEXT("guard_lowered"),this,FriendId(Slot),GetActorLocation());
    ForceNetUpdate();
}

void ACamper::Defend(ACampMode& Host,double Now,uint8 Button,float Heading,bool Tap)
{
    using namespace BladeRules;
    auto& C=BladeClock;
    if (!GetCharacterMovement()->IsMovingOnGround()) return;
    const FVector P=GetActorLocation();
    if (Button==Raise && !C.HoldingGuard)
    {
        C.HoldingGuard=true;
        Blade.Action=Guard;
        Blade.Facing=Heading;
        Blade.Start=Now;
        C.Ready=Now;
        if (Now>=C.NextParry)
        {
            Blade.ParryStart=Now;
            C.ParryUntil=Now+Parry;
            C.NextParry=Now+.45;
        }
        Host.BattleEvent(TEXT("guard_raised"),this,FriendId(Slot),P);
        if (Tap) FinishGuard(Host,Now);
    }
    else if (Button==Roll && Now>=C.NextRoll && Spend(Now,Moves[Dodge].Cost))
    {
        const auto& MoveData=Moves[Dodge];
        Blade.Action=Dodge;
        Blade.RollFrom=float(FMath::UnwindDegrees(GetActorRotation().Yaw-Heading));
        Blade.Facing=Heading;
        Blade.Start=Now;
        C.Ready=Now+MoveData.Duration;
        C.NextRoll=Now+RollCooldown;
        C.RollOrigin=P;
        C.ParryUntil=-1;
        BattleStep(Blade.Facing,MoveData.Step,RollTravelTime);
        Host.BattleEvent(TEXT("player_dodged"),this,FriendId(Slot),P,MoveData.Cost,TEXT("roll"));
    }
    else return;
    if (Now-Blade.KickAt<=KickTime) GetCharacterMovement()->RemoveRootMotionSource(TEXT("ForestKick"));
    C.Previous=Ready;
    C.Queued=false;
    C.Pressed=-1;
    Blade.Charge=-1;
    Blade.LastCut=0;
    ForceNetUpdate();
}

void ACamper::ServerBlade_Implementation(uint8 Button,float Yaw)
{
    using namespace BladeRules;
    auto* Host=GetWorld()->GetAuthGameMode<ACampMode>();
    auto* State=GetWorld()->GetGameState<ACampState>();
    if (!Host || !State || !GetController() || GetController()->GetPawn()!=this || !Slot ||
        (!WithBlade() && !(bInWood && Blade.Down())) || Crossing() || InOpening() || !FMath::IsFinite(Yaw) ||
        (!bInWood && Button>Roll && Button!=Cancel) || (Button!=Cancel && Rising()) ||
        Button<Press || Button>Cancel) return;
    const double Now=State->StageTime();
    const FVector P=GetActorLocation();
    auto& C=BladeClock;
    if (Button==Cancel || (Button==StopHelp && !Blade.Down()) || (Button==CancelUp && Blade.Down()))
    {
        if (Button==Cancel)
        {
            C.Pressed=-1;
            C.HoldingGuard=false;
            C.Queued=false;
            C.Defense=0;
            Blade.Charge=-1;
            if (Blade.Action==Guard) Blade.Action=Ready;
        }
        if (Blade.Helping)
        {
            Host->BattleEvent(TEXT("help_cancelled"),this,FriendId(Blade.Helping),P);
            Blade.Helping=0;
            ForceNetUpdate();
        }
        return;
    }
    if (Blade.Down())
    {
        if (Button==GetUp && !Blade.Helping)
        {
            Blade.Helping=uint8(Slot);
            Blade.HelpAt=Now;
            Host->BattleEvent(TEXT("respawn_started"),this,FriendId(Slot),P);
            ForceNetUpdate();
        }
        return;
    }
    if (Button==Lower)
    {
        if (C.Defense==Raise) C.ReleaseGuard=true;
        FinishGuard(*Host,Now);
        return;
    }
    if (Blade.Helping) return;
    if (Button==Focus || Button==Next || Button==Press || Button==Raise || Button==Roll || Button==Help)
        Blade.Waiting=false;
    C.Aim=FRotator::NormalizeAxis(Yaw);
    if (Button==Focus || Button==Next)
    {
        const int New=Button==Focus && Blade.Focus?0:GetTarget(*State,*this,Button==Next && Blade.Focus,1900.);
        if (New==Blade.Focus) return;
        Blade.Focus=uint8(New);
        Host->BattleEvent(New?TEXT("target_locked"):TEXT("target_released"),this,
            New?State->Pack[New-1].Id(New-1):FString(TEXT("whisperwood")),P);
        ForceNetUpdate();
        return;
    }
    if (Button==Press && C.Pressed<0)
    {
        C.Pressed=Now;
        Blade.Charge=Now;
        ForceNetUpdate();
        // A simultaneous run and sword press precedes the first physics
        // step. Recheck at the hold threshold as well, using host input.
        C.FromSprint=RequestedPace==2 && GetVelocity().Size2D()>70.;
        C.Charged=false;
        return;
    }
    if (Button==Release && C.Pressed>=0)
    {
        Blade.Charge=-1;
        if (!C.Charged) AdvanceBlade(*State,*Host,Now,Now-C.Pressed>=Hold,C.FromSprint);
        C.Pressed=-1;
        return;
    }
    if (Button==Raise || Button==Roll)
    {
        if (Button==Raise && C.HoldingGuard) return;
        if (Blade.Attacking())
        {
            const double Open=Blade.Start+Defense(Blade.Action);
            // A tap in the last frames of a strike survives player input
            // running before the host has processed that frame's contact.
            if (Open-Now>DefenseBuffer) return;
            if (Now<Open || Moves[Blade.Action].Contact(C.Beat)>=0)
            {
                C.Defense=Button;
                C.DefenseYaw=C.Aim;
                C.DefenseUntil=FMath::Max(Now,Open)+DefenseBuffer;
                C.ReleaseGuard=false;
                C.Queued=false;
                return;
            }
        }
        else if (Now<C.Ready) return;
        C.Defense=0;
        Defend(*Host,Now,Button,C.Aim,false);
        return;
    }
    if (Now<C.Ready || !GetCharacterMovement()->IsMovingOnGround()) return;
    if (Button==Help)
    {
        auto* Other=FindFriend();
        if (!Other) return;
        C.Pressed=-1;
        Blade.Charge=-1;
        C.HoldingGuard=false;
        Blade.Action=Ready;
        Blade.Helping=uint8(Other->Slot);
        Blade.HelpAt=Now;
        Host->BattleEvent(TEXT("help_started"),this,FriendId(Other->Slot),P);
    }
    ForceNetUpdate();
}

void ACamper::BattleTick(ACampMode& Host,ACampState& State,double Now,float Dt)
{
    using namespace BladeRules;
    if (Crossing()) return;
    auto& C=BladeClock;
    const auto& Cook=State.Story.Kitchen.For(Slot);
    const float Maximum=Cook.MaxStamina();
    const float RecoverRate=Refill*(1.f+(Cook.FedUntil>State.Story.Kitchen.Time?Cook.Bonus:0.f));
    // A roll away from the post can cross the practice boundary before
    // the sack returns. Finish it without erasing the host's roll clock.
    if (!WithBlade() && !Blade.Down() && Blade.Action!=Dodge)
    {
        if (Blade.Action!=Ready || C.Pressed>=0 || C.HoldingGuard) LeaveFight();
        if (Blade.Energy<Maximum && Now>C.Regen)
            Blade.Energy=FMath::Min(Maximum,Blade.Energy+Dt*RecoverRate);
        return;
    }
    if (Blade.Down())
    {
        if (GetCharacterMovement()->MovementMode!=MOVE_None) GetCharacterMovement()->DisableMovement();
        if (Blade.Helping==Slot && Now-Blade.HelpAt>=RespawnTime) Recover(Host,nullptr);
        return;
    }
    // A group of eight clients may take much longer than a lunge
    // to assemble. A passive rejoin cannot damage, help, or draw aggro.
    if (Blade.Waiting && (!GetCharacterMovement()->GetCurrentAcceleration().IsNearlyZero() ||
                          GetVelocity().Size2D()>10 || GetVelocity().Z>100))
    {
        Blade.Waiting=false;
        ForceNetUpdate();
    }
    if (Blade.Energy<Maximum && Now>C.Regen)
        Blade.Energy=FMath::Min(Maximum,Blade.Energy+Dt*RecoverRate);
    if (Blade.Helping)
    {
        auto* Other=FindFriend(Blade.Helping);
        if (!Other || GetVelocity().Size2D()>110.)
        {
            Host.BattleEvent(TEXT("help_cancelled"),this,FriendId(Blade.Helping),GetActorLocation());
            Blade.Helping=0;
        }
        else
        {
            SetActorRotation(FRotator(0,(Other->GetActorLocation()-GetActorLocation()).Rotation().Yaw,0));
            if (Now-Blade.HelpAt>=HelpTime)
            {
                Blade.Helping=0;
                Other->Recover(Host,this);
            }
        }
        return;
    }
    if (Blade.Response && Now>Blade.CounterUntil) Blade.Response=0;
    if (Blade.Focus && (!State.Pack.IsValidIndex(Blade.Focus-1) || !State.Pack[Blade.Focus-1].Life ||
        FVector::DistSquared2D(GetActorLocation(),State.Pack[Blade.Focus-1].Point)>FMath::Square(2130.)))
        Blade.Focus=uint8(GetTarget(State,*this,false,1400.));
    if (Blade.Attacking())
    {
        const auto& Cut=Moves[Blade.Action];
        for (double Beat=Cut.Contact(C.Beat);Beat>=0 && Now-Blade.Start>=Beat;Beat=Cut.Contact(++C.Beat))
        {
            if (Blade.Action==Leap && C.Beat && State.Story.Campaign() && !Skills.Gate(TEXT("flourish")).IsEmpty())
                continue;
            if (bInWood) State.Thorns.Swing(State,Host,*this,Now);
            else Host.PostHit(*this,Now);
        }
        // Harm chooses among the foes actually cut. A missed sweep,
        // a last-second defense or leaving the ground cannot launch us.
        if (C.BootTarget)
        {
            const int I=int(C.BootTarget)-1;
            C.BootTarget=0;
            if (Blade.Action==Light4 && !C.Defense && State.Pack.IsValidIndex(I) &&
                Now-Blade.Start<Moves[Light4].Duration-.15 && GetCharacterMovement()->IsMovingOnGround())
            {
                const FVector To=State.Pack[I].Point-GetActorLocation();
                const double Aim=To.SizeSquared2D()>16.?To.Rotation().Yaw:Blade.Facing;
                Blade.KickAt=Now;
                Blade.KickTurn=float(FMath::UnwindDegrees(Aim-Blade.Facing));
                BattleStep(float(Aim+180.),KickDistance,KickTime);
                ForceNetUpdate();
#if !UE_BUILD_SHIPPING
                if (FParse::Param(FCommandLine::Get(),TEXT("SwordTrace")))
                    UE_LOG(LogTemp,Display,TEXT("SWORD_KICK %d %d %.6f %.4f %.4f %.4f %.4f"),
                        Slot,I+1,Now,To.Size2D(),Aim,GetActorLocation().X,GetActorLocation().Y);
#endif
            }
        }
    }
    if (C.Defense && Blade.Attacking() && Now>=Blade.Start+Defense(Blade.Action))
    {
        const uint8 Button=C.Defense;
        C.Defense=0;
        if (Now<=C.DefenseUntil) Defend(Host,Now,Button,C.DefenseYaw,C.ReleaseGuard);
    }
    const double Next=Blade.Attacking()?Blade.Start+NextStrike(Blade.Action,C.SlamHit,C.QueuedHeavy):C.Ready;
    if (C.Queued && Now>=Next)
    {
        C.Queued=false;
        if (Now<=C.QueuedUntil)
        {
            C.Aim=C.QueuedYaw;
            // Consume at the scheduled link within this tick. Reset after a
            // hitch instead of fast-forwarding a whole series of attacks.
            AdvanceBlade(State,Host,FMath::Max(Next,Now-.04),C.QueuedHeavy,C.QueuedSprint);
        }
    }
    if (Now>=C.Ready)
        Blade.Action=C.HoldingGuard || Now<=C.ParryUntil?Guard:Ready;
    if (C.Pressed>=0 && !C.Charged && Now-C.Pressed>=Hold)
    {
        C.Charged=true;
        Blade.Charge=-1;
        AdvanceBlade(State,Host,Now,true,C.FromSprint);
    }
    if (!Blade.Attacking() && Blade.Action!=Dodge)
    {
        if (Blade.Focus) Blade.Facing=(State.Pack[Blade.Focus-1].Point-GetActorLocation()).Rotation().Yaw;
        else if (Blade.Action==Guard) Blade.Facing=GetControlRotation().Yaw;
    }
    if (Blade.Focus || Blade.Action!=Ready) SetActorRotation(FRotator(0,Bearing(*this,State,Now),0));
}

void ACamper::LeaveFight()
{
    BladeClock=FBladeClock();
    Blade.Waiting=false;
    Blade.Action=BladeRules::Ready;
    Blade.Response=Blade.Helping=Blade.Focus=0;
    Blade.LastCut=0;
    Blade.Charge=Blade.ParryStart=Blade.LastCutAt=-10;
    ContactAt=CatchAt=Blade.KickAt=-10;
    GetCharacterMovement()->RemoveRootMotionSource(TEXT("ForestKick"));
    Blade.CounterUntil=-1;
    ShiftAt=-1;
    GetCharacterMovement()->RemoveRootMotionSource(TEXT("ForestStep"));
    ForceNetUpdate();
}

void ACamper::Fell(ACampMode& Host,double Now)
{
    LeaveFight();
    Blade.Hurt=Now;
    StopJumping();
    GetCharacterMovement()->StopMovementImmediately();
    GetCharacterMovement()->DisableMovement();
    Host.BattleEvent(TEXT("player_downed"),this,FriendId(Slot),GetActorLocation());
}

ACamper* ACamper::FindFriend(int32 Seat) const
{
    if (!bInWood || Blade.Down() || Crossing()) return nullptr;
    ACamper* Choice=nullptr;
    double Best=BladeRules::HelpReach;
    for (TActorIterator<ACamper> It(GetWorld());It;++It)
    {
        if (!It->Slot || !It->bInWood || !It->Blade.Down() || (Seat && Seat!=It->Slot)) continue;
        const double D=FVector::Dist2D(GetActorLocation(),It->GetActorLocation());
        if (D<=Best && FThorn::Clear(*GetWorld(),It->GetActorLocation(),GetActorLocation()))
        {
            Choice=*It;
            Best=D;
        }
    }
    return Choice;
}

void ACamper::Recover(ACampMode& Host,ACamper* Helper)
{
    if (!Blade.Down() || !bInWood || !GetController()) return;
    auto* State=GetWorld()->GetGameState<ACampState>();
    if (!State) return;
    if (Helper)
    {
        Blade.Life=BladeRules::HelpHealth;
        Blade.Helping=0;
        BladeClock.Invulnerable=State->StageTime()+2.5;
        GetCharacterMovement()->SetMovementMode(MOVE_Walking);
        State->Clash(GetActorLocation(),BladeRules::Mend,Slot,0);
        Host.BattleEvent(TEXT("player_helped_up"),Helper,FriendId(Slot),GetActorLocation(),Blade.Life);
    }
    else if (InDeep() && State->Deep.Level)
    {
        // The trip goes on. Get up at the campfire, or where the trail began.
        Blade.Helping=0;
        FreshBlade();
        BeginCrossing(State->Deep.Lit?DeepWay::Fire:DeepWay::Deep);
        BladeClock.Invulnerable=State->StageTime()+3.5;
        Host.BattleEvent(TEXT("player_respawned"),this,FriendId(Slot),GetActorLocation(),Blade.Life);
    }
    else
    {
        double Yaw=0.;
        bool Free=false;
        for (int N=0;N<16 && !Free;++N)
        {
            Yaw=-CampRules::SpawnAngle(Slot)-N*22.5;
            FVector P=FRotator(0,Yaw,0).Vector()*-CampRules::RadiusCm;
            P.Z=93;
            Free=TeleportTo(P,FRotator(0,Yaw,0));
        }
        if (!Free) { Blade.Helping=0; return; }
        bCrossing=true;
        ClientTrailStart(DeepWay::Village);
        bInWood=false;
        FreshBlade();
        GetController()->SetControlRotation(FRotator(-9,Yaw,0));
        ClientTrailEnd(false,GetActorLocation(),float(Yaw));
        GetWorldTimerManager().SetTimer(TrailTimer,FTimerDelegate::CreateWeakLambda(this,[this](){
            bCrossing=false;
            GetCharacterMovement()->SetMovementMode(MOVE_Walking);
            ForceNetUpdate();
        }),float(TrailRules::Crossing),false);
        Host.BattleEvent(TEXT("area_left"),this,TEXT("whisperwood"),GetActorLocation(),0,TEXT("respawn"));
        Host.BattleEvent(TEXT("player_respawned"),this,FriendId(Slot),GetActorLocation(),Blade.Life);
    }
    ForceNetUpdate();
    Host.Save(Helper?TEXT("help"):TEXT("respawn"));
}
