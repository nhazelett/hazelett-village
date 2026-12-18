#include "CampAnimation.h"
#include "CampFitting.h"
#include "CampWardrobe.h"
#include "CampRules.h"
#include "Animation/AnimationPoseData.h"
#include "Animation/AnimInstanceProxy.h"
#include "Animation/AnimSequence.h"
#include "AnimationRuntime.h"
#include "GameFramework/Character.h"
#include "GameFramework/CharacterMovementComponent.h"

namespace
{
using namespace CampWardrobe;

struct FCampPose final : FAnimInstanceProxy
{
    explicit FCampPose(UAnimInstance* Instance) : FAnimInstanceProxy(Instance) {}

    UAnimSequence* Sequence = nullptr;
    Gait State = Gait::Rest;
    float Frame = 0;
    float LastFrame = 0;
    float Blend = 1;
    float Blink = 0;
    float BlendRate = 9;
    bool Airborne = false;
    bool PortraitRig = false;

    void Advance(float Dt, float Speed, float Vertical, bool Falling)
    {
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
            if (Landing) LastFrame = Old.First+43.f;
            else if (Blend>=.5f || Falling) LastFrame = Frame;
            Blend = 0;
            BlendRate = Landing ? 19.f : Falling ? 14.f : 10.f;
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
        Blend = FMath::Min(1.f,Blend+Dt*BlendRate);
        Airborne = Falling;
    }

    virtual void PreUpdate(UAnimInstance* Instance,float DeltaSeconds) override
    {
        FAnimInstanceProxy::PreUpdate(Instance,DeltaSeconds);
        const auto* Anim = CastChecked<UCampAnimation>(Instance);
        Sequence = Anim->Motion;
        PortraitRig = Anim->bPortraitRig;
        if (const auto* Owner = Cast<ACharacter>(Instance->GetOwningActor()))
        {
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
        CampFitting::FinishPose(Output.Pose,PortraitRig,Blend<1.f);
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

FAnimInstanceProxy* UCampAnimation::CreateAnimInstanceProxy()
{
    return new FCampPose(this);
}

void UCampAnimation::DestroyAnimInstanceProxy(FAnimInstanceProxy* Proxy)
{
    delete static_cast<FCampPose*>(Proxy);
}
