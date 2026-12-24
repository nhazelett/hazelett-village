#include "CampAnimation.h"
#include "SwordMotion.h"
#include "RiverPose.h"
#include "Camp.h"
#include "CampFitting.h"
#include "Workshop.h"
#include "CampWardrobe.h"
#include "CampRules.h"
#include "CampScenery.h"
#include "Components/SkeletalMeshComponent.h"
#include "Animation/AnimationPoseData.h"
#include "Animation/AnimInstanceProxy.h"
#include "Animation/AnimSequence.h"
#include "AnimationRuntime.h"
#include "Engine/World.h"
#include "GameFramework/Character.h"
#include "GameFramework/CharacterMovementComponent.h"

namespace
{
using namespace CampWardrobe;

struct FCampPose final : FAnimInstanceProxy
{
    explicit FCampPose(UAnimInstance* Instance) : FAnimInstanceProxy(Instance) {}

    TSharedPtr<const FCampTake> Work;
    double StrokeTime=0;
    float StrokeWeight=0;
    bool Pouring=false;
    FRiverPose River;
    FTransform Handle=FTransform::Identity;
    FBladePose Battle;
    FBenchPose Bench;
#if !UE_BUILD_SHIPPING
    double LeftMiss=0, RightMiss=0;
    void Measure(const FCompactPose& Pose)
    {
        if (Bench.Job==FBenchPose::Idle || StrokeWeight<.999f ||
            !FParse::Param(FCommandLine::Get(),TEXT("WorkshopProof"))) return;
        const auto& Bones=Pose.GetBoneContainer();
        const FCompactPoseBoneIndex Root(0);
        auto Distance=[&](int32 Side,FVector Goal)
        {
            const int32 J=Bones.GetPoseBoneIndexForBoneName(Side>0?TEXT("HandL"):TEXT("HandR"));
            if (J<=0) return -1.;
            const auto Joint=Bones.MakeCompactPoseIndex(FMeshPoseBoneIndex(J));
            if (!Joint.IsValid()) return -1.;
            const auto Bind=Bones.GetRefPoseTransform(Joint)*Bones.GetRefPoseTransform(Root);
            const auto Local=Bind.InverseTransformPosition(CampFitting::ClosedPalm(PortraitRig,Side));
            return ((Pose[Joint]*Pose[Root]).TransformPosition(Local)-Goal).Size();
        };
        RightMiss=Distance(-1,Bench.Right);
        LeftMiss=Distance(1,Bench.Left);
    }
#endif

    SwordFeedback::ContactPose ContactPose;

    void SeatHandle(const FCompactPose& Pose)
    {
        if (!Work || StrokeWeight<=0.f) return;
        const int32 Instrument=Work->Find(TEXT("Instrument"));
        if (Instrument==INDEX_NONE) return;
        Handle=Work->At(Instrument,StrokeTime);
        if (StrokeWeight<.55f) return;
        const auto& Bones=Pose.GetBoneContainer();
        const FCompactPoseBoneIndex Root(0);
        const auto Hand=[&](FName Name,double Side,FVector& Centre)
        {
            const int32 Index=Bones.GetPoseBoneIndexForBoneName(Name);
            if (Index<=0) return false;
            const auto Joint=Bones.MakeCompactPoseIndex(FMeshPoseBoneIndex(Index));
            if (!Joint.IsValid()) return false;
            const auto Ref=Bones.GetRefPoseTransform(Joint)*Bones.GetRefPoseTransform(Root);
            const auto Closed=CampFitting::ClosedPalm(PortraitRig,Side);
            Centre=(Pose[Joint]*Pose[Root]).TransformPosition(Ref.InverseTransformPosition(Closed));
            return true;
        };
        FVector Left,Right;
        if (!Hand(TEXT("HandL"),1,Left) || !Hand(TEXT("HandR"),-1,Right)) return;
        // During the pickup crossfade, use the evaluated knuckles to seat the
        // shaft. Preserve the authored roll so the cutting edge stays square.
        const FVector Shaft=(Right-Left).GetSafeNormal();
        if (Pouring)
        {
            const FVector Axis=Handle.TransformVectorNoScale((Garden::RearGrip-Garden::Strap).GetSafeNormal());
            if (FVector::DotProduct(Axis,Shaft)<.48) return;
            Handle.SetRotation(FQuat::FindBetweenNormals(Axis,Shaft)*Handle.GetRotation());
            Handle.SetTranslation(.5*(Left+Right-Handle.TransformVectorNoScale(Garden::Strap+Garden::RearGrip)));
            return;
        }
        const FVector Forward=Handle.GetUnitAxis(EAxis::X);
        if (FVector::DotProduct(Forward,Shaft)<.48) return;
        Handle.SetRotation(FQuat::FindBetweenNormals(Forward,Shaft)*Handle.GetRotation());
        Handle.SetTranslation(Left-Shaft*10.6);
    }

    void Labor(FCompactPose& Pose) const
    {
        if (!Work || StrokeWeight<=0.f) return;
        const auto& Bones=Pose.GetBoneContainer();
        const FCompactPoseBoneIndex Root(0);
        const auto Base=Bones.GetRefPoseTransform(Root);
        const auto Inverse=Base.Inverse();
        for (int32 I=0;I<Work->Count();++I)
        {
            const int32 MeshIndex=Bones.GetPoseBoneIndexForBoneName(Work->NameOf(I));
            if (MeshIndex<=0) continue;
            const auto Bone=Bones.MakeCompactPoseIndex(FMeshPoseBoneIndex(MeshIndex));
            if (!Bone.IsValid() || Bones.GetParentBoneIndex(Bone)!=Root) continue;
            const auto Key=Bones.GetRefPoseTransform(Bone)*Base*Work->At(I,StrokeTime)*Inverse;
            Pose[Bone].BlendWith(Key,StrokeWeight);
        }
    }
    UAnimSequence* Sequence = nullptr;
    Gait State = Gait::Rest;
    float Frame = 0;
    Gait PreviousState = Gait::Rest;
    float LastFrame = 0;
    float Blend = 1;
    float Blink = 0;
    float BlendRate = 9;
    CampFitting::FSole Feet[2];
    FTransform World=FTransform::Identity;
    float Transition=0, Elapsed=0;
    int32 Footfall=0;
    bool LeftFoot=false, Touchdown=false;
    float SinceStep=1;
    bool Airborne = false;
    bool PortraitRig = false;

    void Advance(float Dt, float Speed, float Vertical, bool Falling)
    {
        Elapsed=Dt;
        Transition=FMath::Max(0.f,Transition-Dt);
        const float Before=Frame;
        const Gait StartedIn=State;
        const bool Jumping = State == Gait::Jump || State == Gait::RunningJump;
        Gait Next = Ground(Speed);
        if (Falling)
            Next = Airborne ? State : (Speed > 180 ? Gait::RunningJump : Gait::Jump);
        else if (Jumping && Frame < Clip(State,PortraitRig).First + Clip(State,PortraitRig).Frames && Speed < 180)
            Next = State; // Follow the knees through the first part of landing.
        if (Next != State)
        {
            const auto Old = Clip(State,PortraitRig);
            const auto Current = Clip(Next,PortraitRig);
            const bool Landing = Jumping && Airborne && !Falling;
            const float Phase = Old.Speed ? (Frame-Old.First-MidStance(State))/Old.Frames : 0;
            // When stopping sharply, a one-tick intermediate gait must not
            // replace the dominant pose before the previous blend finishes.
            if (Landing || Blend>=.5f || Falling)
            {
                PreviousState=State;
                LastFrame=Landing ? Old.First+43.f : Frame;
            }
            Blend = 0;
            BlendRate = Landing ? 14.f : Falling ? 12.f : Next==Gait::Rest ? 5.1f : 7.5f;
            Transition=.235f;
            State = Next;
            Frame = float(Current.First);
            if (Current.Speed)
            {
                const float Start = Landing ? HeelStrike(State) : MidStance(State)+Phase*Current.Frames;
                Frame += FMath::Fmod(Start+Current.Frames,float(Current.Frames));
            }
        }
        const auto Range = Clip(State,PortraitRig);
        if (Falling)
        {
            // The flight spans frames 80-123 of the original 60 Hz jump.
            // Derive phase from vertical speed so late joiners also see descent.
            Frame = Range.First + 43.f * FMath::Clamp(float(.5 - Vertical/(2*CampRules::JumpCm)),0.f,1.f);
        }
        else if (Next == Gait::Jump || Next == Gait::RunningJump)
            Frame = FMath::Min(Frame + 60*Dt,float(Range.First+Range.Frames));
        else
        {
            const float Rate = Range.Speed ? FMath::Clamp(Speed/Range.Speed,.25f,1.45f) : 1.f;
            Frame = Range.First + FMath::Fmod(Frame-Range.First+60*Dt*Rate,float(Range.Frames));
        }
        // Keep both clips moving through the crossfade. For two moving
        // gaits line up the stance feet even when the loops differ in length.
        if (Blend<1.f)
        {
            const auto Outgoing=Clip(PreviousState,PortraitRig);
            if (PreviousState==Gait::Jump || PreviousState==Gait::RunningJump)
                LastFrame=FMath::Min(LastFrame+60*Dt,float(Outgoing.First+Outgoing.Frames));
            else if (Outgoing.Speed && Range.Speed)
            {
                const float Phase=(Frame-Range.First-MidStance(State))/Range.Frames;
                const float Offset=MidStance(PreviousState)+Phase*Outgoing.Frames;
                LastFrame=Outgoing.First+FMath::Fmod(Offset+Outgoing.Frames,float(Outgoing.Frames));
            }
            else
            {
                const float Rate=Outgoing.Speed ? FMath::Clamp(Speed/Outgoing.Speed,.16f,1.25f) : 1.f;
                LastFrame=Outgoing.First+FMath::Fmod(LastFrame-Outgoing.First+60*Dt*Rate,float(Outgoing.Frames));
            }
        }
        Blend = FMath::Min(1.f,Blend+Dt*BlendRate);
        // The two heel strikes were measured on the skinned soles. Only
        // notify across an actual interval, never across a clip change.
        SinceStep+=Dt;
        const bool Landed=Airborne && !Falling;
        if (Landed || (!Falling && Range.Speed>0 && Speed>58 && State==StartedIn && SinceStep>.135f))
        {
            const auto Passed=[&](float At)
            {
                At+=Range.First;
                return Before>Frame ? (Before<At || Frame>=At) : (Before<At && Frame>=At);
            };
            const bool Left=Passed(State==Gait::Walk ? 30.f : State==Gait::Jog ? 29.f : 9.f);
            if (Landed || Left || Passed(HeelStrike(State)))
            {
                SinceStep=0;
                ++Footfall;
                Touchdown=Landed;
                LeftFoot=Left;
            }
        }
        Airborne = Falling;
    }

    virtual void PreUpdate(UAnimInstance* Instance,float DeltaSeconds) override
    {
        FAnimInstanceProxy::PreUpdate(Instance,DeltaSeconds);
        auto* Anim = CastChecked<UCampAnimation>(Instance);
        Sequence = Anim->Motion;
        Bench=FBenchPose{};
        PortraitRig = Anim->bPortraitRig;
        if (const auto* Owner = Cast<ACamper>(Instance->GetOwningActor()))
        {
            World=Owner->GetMesh()->GetComponentTransform();
            Battle.Equipped=Owner->WithBlade();
            Battle.Archery=Owner->HasBowOut();
            if (Battle.Archery)
            {
                const auto* Map=Owner->GetWorld()->GetGameState<ACampState>();
                Battle.Pitch=FRotator::NormalizeAxis(Owner->GetBaseAimRotation().Pitch);
                Battle.ReleaseAge=Map->StageTime()-Map->Story.Hunt.For(Owner->Slot).LastArrow;
            }
            if (const auto* Stage=Owner->GetWorld()->GetGameState<ACampState>(); Battle.Equipped && Stage)
            {
                const double Now=Stage->StageTime();
                const float Previous=Battle.Move==Owner->Blade.Action && Battle.Start==Owner->Blade.Start
                    ? Battle.Time : 0.f;
                // Do not add a revolution halfway round if the hit itself
                // earns a new rank. Keep the count for the whole takeoff.
                if (Owner->Blade.Action==BladeRules::Leap &&
                    (Battle.Move!=Owner->Blade.Action || Battle.Start!=Owner->Blade.Start))
                {
                    const int Rank=Owner->Skills.Level(TEXT("sword"));
                    Battle.ExtraTurns=Rank>=15?2:Rank>=5?1:0;
                }
                Battle.Move=Owner->Blade.Action;
                Battle.RollFrom=Owner->Blade.RollFrom;
                Battle.LinkedFrom=Owner->Blade.Attacking()?Owner->Blade.LinkedFrom:0;
                Battle.Twists=!Stage->Story.Campaign() || Owner->Skills.Gate(TEXT("flourish")).IsEmpty();
                Battle.Down=Owner->Blade.Down();
                Battle.Now=Now;
                Battle.World=World;
                // Use the same replicated foe positions for the wearer and
                // everyone looking at them. The animation thread gets values.
                Battle.Threat=Owner->Blade.Focus!=0 || Now-Owner->Blade.Hurt<2.6;
                for (const auto& Foe:Stage->Pack)
                    if (Foe.Life && FVector::DistSquared2D(Owner->GetActorLocation(),Foe.Point)<FMath::Square(865.))
                        Battle.Threat=true;
                Battle.Start=Owner->Blade.Start;
                Battle.Travel=Owner->Blade.Travel;
                Battle.Kick=Battle.Move==BladeRules::Light4 && Owner->Blade.KickAt>=Battle.Start?
                    float(Now-Owner->Blade.KickAt):-1.f;
                Battle.KickTurn=Owner->Blade.KickTurn;
                Battle.Speed=float(Owner->GetVelocity().Size2D());
                Battle.Time=float(FMath::Max(0.,Now-Owner->Blade.Start));
                Battle.Charging=Owner->Blade.Charge<0?0.f:float(FMath::Clamp((Now-Owner->Blade.Charge)/BladeRules::Hold,0.,1.));
                Battle.GuardAge=float(FMath::Max(0.,Now-Owner->Blade.ParryStart));
                Battle.CatchAge=float(FMath::Max(0.,Now-Owner->CatchAt));
                Battle.Reaction=Owner->CatchKind;
                if (Owner->ContactMove==Battle.Move)
                    Battle.Time=ContactPose.Sample(Battle.Move,Battle.Time,Previous,Battle.Start,Owner->ContactAt,Now);
                Battle.Recoil=float(1.-FMath::SmoothStep(.02,.25,Now-Owner->Blade.Hurt));
                Battle.Aid=Owner->Blade.Helping!=0;
            }
            Work=Owner->WorkPose;
            Pouring=Owner->bWatering && Owner->HelpBlend<=0;
            StrokeTime=Owner->StrokeTime+Owner->StrokeOffset;
            StrokeWeight=Owner->StrokeAlpha;
            if (Owner->HelpBlend>0)
            {
                Work=Owner->HelpPose;
                if (Owner->Workshop) Bench=Owner->Workshop->Pose;
                StrokeTime=Owner->HelpFrame;
                StrokeWeight=FMath::SmoothStep(0.f,1.f,Owner->HelpBlend);
                Battle.Equipped=Battle.Archery=false;
            }
            // Copy only the local wind-up into the animation proxy. A
            // confirmed transition blends from its last evaluated pose.
            if (Battle.Equipped && !Battle.Motion) Battle.Motion=MakeShared<FSwordMotion>();
            if (Battle.Motion)
            {
                Battle.Motion->LocalNow=Owner->GetWorld()->GetTimeSeconds();
                Battle.Motion->TravelAxis=World.InverseTransformVectorNoScale(Owner->GetVelocity()).GetSafeNormal2D();
                const bool Waiting=Battle.Equipped && Owner->bInWood && !Owner->HasAuthority() &&
                    Owner->IsLocallyControlled() && Battle.Move==BladeRules::Ready &&
                    !Battle.Aid && !Battle.Down && Battle.Recoil==0.f &&
                    (Owner->Blade.Charge<0. || Anim->PendingBlade.Button==BladeRules::Press);
                Battle.Motion->Prepare=Anim->PendingBlade.Sample(Battle.Motion->LocalNow,DeltaSeconds,Waiting);
                Battle.Motion->Request=Anim->PendingBlade.Button;
#if !UE_BUILD_SHIPPING
                if (Battle.Motion->Prepare>0. && FParse::Param(FCommandLine::Get(),TEXT("BladeWeight")))
                    UE_LOG(LogTemp,Display,TEXT("SWORD_LEAD %d %d %.5f %.5f %.5f"),
                        Owner->Slot,int(Battle.Motion->Request),Battle.Motion->LocalNow-Anim->PendingBlade.At,
                        double(DeltaSeconds),Battle.Motion->Prepare);
#endif
            }
            River.Read(*Owner,World,DeltaSeconds,StrokeWeight);
            const float Phase = FMath::Fmod(Owner->GetGameTimeSinceCreation()+.13f*(Owner->GetUniqueID()%23),3.57f);
            Blink = 1.f-FMath::SmoothStep(.013f,.091f,FMath::Abs(Phase-2.95f));
            const FVector Velocity = Owner->GetVelocity();
            Advance(DeltaSeconds,Velocity.Size2D(),Velocity.Z,Owner->GetCharacterMovement()->IsFalling());
        }
    }

    virtual bool Evaluate(FPoseContext& Output) override
    {
        if (!Sequence)
        {
            Output.ResetToRefPose();
            return true;
        }
        FAnimationPoseData Current(Output);
        Sequence->GetAnimationPose(Current,FAnimExtractContext(Frame/60.0));
        if (Blend < 1)
        {
            FPoseContext Previous(Output);
            FAnimationPoseData From(Previous);
            Sequence->GetAnimationPose(From,FAnimExtractContext(LastFrame/60.0));
            FAnimationRuntime::BlendTwoPosesTogetherInPlace(Current,From,Blend*Blend*(3-2*Blend));
        }
        Labor(Output.Pose);
        Bench.Apply(Output.Pose,PortraitRig,StrokeWeight);
        const bool Moving=Clip(State,PortraitRig).Speed>0;
        // The forward gait's contact solver would anchor a step in
        // the wrong direction before the combat rig can steer it.
        const bool Redirect=Battle.Equipped && Battle.Motion && Battle.Speed>25.f &&
            Battle.Motion->TravelAxis.Y<.91;
        const bool Grounded=!Airborne && StrokeWeight==0 && !River.Swimming && !Redirect;
        CampFitting::KeepContact(Output.Pose,PortraitRig,Feet,World,Elapsed,
            Grounded && Transition>0,Grounded && Moving);
        CampFitting::FinishPose(Output.Pose,PortraitRig,Blend<1.f || StrokeWeight>0.f);
#if !UE_BUILD_SHIPPING
        Measure(Output.Pose);
#endif
        SeatHandle(Output.Pose);
        if (Battle.Equipped) Battle.Apply(Output.Pose,PortraitRig);
        if (Battle.Archery) Battle.DrawBow(Output.Pose,PortraitRig);
        River.Apply(Output.Pose,PortraitRig);
        // The four eyelid bones are children of Head. Each bind offset is
        // one full closure vector, weighted by the original eyelid shape.
        // No morph buffers need to follow a player through a mesh swap.
        static const FName Lids[]={TEXT("LidLowering"),TEXT("LidLifting"),TEXT("LidForward"),TEXT("LidRecess")};
        const FBoneContainer& Bones=Output.Pose.GetBoneContainer();
        bool HasLids=false;
        for (const FName& Name:Lids)
        {
            const int32 MeshIndex=Bones.GetPoseBoneIndexForBoneName(Name);
            if (MeshIndex==INDEX_NONE) continue;
            const auto Index=Bones.MakeCompactPoseIndex(FMeshPoseBoneIndex(MeshIndex));
            if (!Index.IsValid()) continue;
            HasLids=true;
            Output.Pose[Index].SetTranslation(Bones.GetRefPoseTransform(Index).GetTranslation()*(1.f+Blink));
        }
        if (!HasLids) Output.Curve.Set(TEXT("Blink"),Blink); // Earlier local packs.
        return true;
    }
};
}

void UCampAnimation::NativePostEvaluateAnimation()
{
    Super::NativePostEvaluateAnimation();
    // The world can already be on the next tick when the worker finishes.
    // Always move the implement with the pose that actually reached the mesh.
    const auto& Proxy=GetProxyOnGameThread<FCampPose>();
    if (Proxy.Battle.Equipped || Proxy.Battle.Archery)
        if (auto* Camper=Cast<ACamper>(GetOwningActor()))
            Camper->WeaponFrame(Proxy.Battle);
    if (Proxy.Footfall!=LastStep)
    {
        LastStep=Proxy.Footfall;
        auto* Visual=GetSkelMeshComponent();
        if (auto* Player=Cast<ACamper>(GetOwningActor()); Player && Visual && !Proxy.River.Swimming)
        {
            const FVector Contact=Visual->GetSocketLocation(Proxy.LeftFoot ? TEXT("FootL") : TEXT("FootR"));
            CampScenery::Step(*Player,Contact,float(Player->GetVelocity().Size2D()),LastStep,Proxy.Touchdown);
        }
    }
    if (Proxy.Bench.Job!=FBenchPose::Idle)
        if (auto* Player=Cast<ACamper>(GetOwningActor()); Player && Player->Workshop)
        {
            const auto& P=Proxy.Bench;
            Player->Workshop->Present(*Player,P,Proxy.StrokeWeight);
#if !UE_BUILD_SHIPPING
            if (Proxy.StrokeWeight>.999f && FParse::Param(FCommandLine::Get(),TEXT("WorkshopProof")))
                UE_LOG(LogTemp,Display,TEXT("BENCH %d %d %d %.5f %.3f %.3f %.3f %.3f %.3f"),
                    Player->Slot,int(P.Job),int(Proxy.PortraitRig),P.Cycle,P.Pressure,
                    Proxy.RightMiss,Proxy.LeftMiss,P.Contact.Z,Player->GetMesh()->GetMorphTarget(TEXT("CraftGrip")));
#endif
        }
    if (Proxy.Work && Proxy.StrokeWeight>0)
        if (auto* Camper=Cast<ACamper>(GetOwningActor()))
            Camper->ToolFrame(*Proxy.Work,Proxy.Handle,Proxy.StrokeWeight);
}

FAnimInstanceProxy* UCampAnimation::CreateAnimInstanceProxy()
{
    return new FCampPose(this);
}

void UCampAnimation::DestroyAnimInstanceProxy(FAnimInstanceProxy* Proxy)
{
    delete static_cast<FCampPose*>(Proxy);
}
