#pragma once

#include "CoreMinimal.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "ValleyMovement.generated.h"

namespace ValleyTravel
{
    constexpr uint8 Swim=1;
    struct FWater
    {
        double Surface=0,Depth=0;
        bool Wet=false;
        explicit FWater(const FVector& Position);
    };
}

// CharacterMovement replicates the mode and the usual movement input.
// Each machine samples the same river bed. A client supplies no water level.
UCLASS()
class UValleyMovement : public UCharacterMovementComponent
{
    GENERATED_BODY()
public:
    virtual float GetMaxSpeed() const override;
    virtual void UpdateCharacterStateBeforeMovement(float Seconds) override;
    virtual void PhysCustom(float Seconds,int32 Iterations) override;
    virtual void OnMovementModeChanged(EMovementMode Previous,uint8 Custom) override;
    bool Paddling() const {return MovementMode==MOVE_Custom && CustomMovementMode==ValleyTravel::Swim;}
private:
    bool InValley() const;
    void Shore(float Seconds,int32 Iterations);
    void Paddle(float Seconds,int32 Iterations);
};
