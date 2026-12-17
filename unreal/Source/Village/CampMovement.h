#pragma once
#include "CoreMinimal.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "CampMovement.generated.h"

// Sprint is part of a predicted move, including when UE replays unacknowledged moves.
UCLASS()
class UCampMovement : public UCharacterMovementComponent
{
    GENERATED_BODY()
public:
    bool bSprint=false;
    virtual float GetMaxSpeed() const override;
    virtual void UpdateFromCompressedFlags(uint8 Flags) override;
    virtual FNetworkPredictionData_Client* GetPredictionData_Client() const override;
    virtual void OnClientCorrectionReceived(FNetworkPredictionData_Client_Character& Data, float TimeStamp,
        FVector Location, FVector VelocityIn, FMovementBaseInterfaceData* Base, FName Bone,
        bool bHasBase, bool bRelative, uint8 Mode, FVector Gravity) override;
    virtual bool ServerCheckClientError(float TimeStamp, float Dt, const FVector& Accel,
        const FVector& WorldPos, const FVector& RelativePos, FMovementBaseInterfaceData* Base,
        FName Bone, uint8 Mode) override;
    void SampleLink(int32 OwnerSlot, int32 PeerSlot, class UNetConnection* Link, float Ping);
private:
    int32 Corrections=0;
    int32 PreviousIn=0, PreviousOut=0, PreviousLostIn=0, PreviousLostOut=0;
};
