#pragma once

#include "CoreMinimal.h"
#include "Animation/AnimInstance.h"
#include "SwordFeedback.h"
#include "CampAnimation.generated.h"

// Gameplay owns the capsule. The wardrobe takes its timing from observed
// velocity on each machine, with no animation RPCs or movement root motion.
UCLASS(Transient)
class UCampAnimation : public UAnimInstance
{
    GENERATED_BODY()
public:
    UPROPERTY(Transient) TObjectPtr<class UAnimSequence> Motion;
    bool bPortraitRig = false;
    int32 LastStep=0;
    SwordFeedback::Preparation PendingBlade;
    virtual void NativePostEvaluateAnimation() override;
    virtual FAnimInstanceProxy* CreateAnimInstanceProxy() override;
    virtual void DestroyAnimInstanceProxy(FAnimInstanceProxy* Proxy) override;
};
