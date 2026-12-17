#include "CampMovement.h"
#include "CampRules.h"
#include "Engine/NetConnection.h"
#include "GameFramework/Character.h"

namespace
{
class FCampMove final : public FSavedMove_Character
{
public:
    bool bRun=false;
    virtual void Clear() override { Super::Clear(); bRun=false; }
    virtual void SetMoveFor(ACharacter* Player,float Dt,const FVector& Accel,
        FNetworkPredictionData_Client_Character& Data) override
    {
        Super::SetMoveFor(Player,Dt,Accel,Data);
        bRun=CastChecked<UCampMovement>(Player->GetCharacterMovement())->bSprint;
    }
    virtual uint8 GetCompressedFlags() const override
    {
        return Super::GetCompressedFlags() | (bRun ? FLAG_Custom_0 : 0);
    }
    virtual bool CanCombineWith(const FSavedMovePtr& Other,ACharacter* Player,float MaxDt) const override
    {
        return bRun==bool(Other->GetCompressedFlags() & FLAG_Custom_0) &&
            Super::CanCombineWith(Other,Player,MaxDt);
    }
    virtual void PrepMoveFor(ACharacter* Player) override
    {
        Super::PrepMoveFor(Player);
        CastChecked<UCampMovement>(Player->GetCharacterMovement())->bSprint=bRun;
    }
private:
    using Super=FSavedMove_Character;
};

struct FCampPrediction final : FNetworkPredictionData_Client_Character
{
    explicit FCampPrediction(const UCharacterMovementComponent& Movement)
        : FNetworkPredictionData_Client_Character(Movement) {}
    virtual FSavedMovePtr AllocateNewMove() override { return FSavedMovePtr(new FCampMove()); }
};
}

FNetworkPredictionData_Client* UCampMovement::GetPredictionData_Client() const
{
    if (!ClientPredictionData)
        const_cast<UCampMovement*>(this)->ClientPredictionData=new FCampPrediction(*this);
    return ClientPredictionData;
}

float UCampMovement::GetMaxSpeed() const
{
    if (bSprint && (IsMovingOnGround() || IsFalling()) && !IsCrouching()) return CampRules::SprintCm;
    return Super::GetMaxSpeed();
}

void UCampMovement::UpdateFromCompressedFlags(uint8 Flags)
{
    Super::UpdateFromCompressedFlags(Flags);
    bSprint=(Flags & FSavedMove_Character::FLAG_Custom_0)!=0;
}

void UCampMovement::OnClientCorrectionReceived(FNetworkPredictionData_Client_Character& Data,float TimeStamp,
    FVector Location,FVector VelocityIn,FMovementBaseInterfaceData* Base,FName Bone,bool bHasBase,
    bool bRelative,uint8 Mode,FVector Gravity)
{
    ++Corrections;
    Super::OnClientCorrectionReceived(Data,TimeStamp,Location,VelocityIn,Base,Bone,bHasBase,bRelative,Mode,Gravity);
}

bool UCampMovement::ServerCheckClientError(float TimeStamp,float Dt,const FVector& Accel,
    const FVector& WorldPos,const FVector& RelativePos,FMovementBaseInterfaceData* Base,FName Bone,uint8 Mode)
{
    const bool NeedsCorrection=Super::ServerCheckClientError(TimeStamp,Dt,Accel,WorldPos,RelativePos,Base,Bone,Mode);
    if (NeedsCorrection) ++Corrections;
    return NeedsCorrection;
}

void UCampMovement::SampleLink(int32 OwnerSlot,int32 PeerSlot,UNetConnection* Link,float Ping)
{
    if (!Link) return;
    const int32 In=Link->InTotalPackets-PreviousIn, Out=Link->OutTotalPackets-PreviousOut;
    const int32 LostIn=Link->InTotalPacketsLost-PreviousLostIn, LostOut=Link->OutTotalPacketsLost-PreviousLostOut;
    UE_LOG(LogTemp,Display,TEXT("CAMP_LINK owner=%d peer=%d ping_ms=%.1f jitter_ms=%.1f rx=%d tx=%d lost_in=%d lost_out=%d loss_in_pct=%.2f loss_out_pct=%.2f corrections=%d"),
        OwnerSlot,PeerSlot,Ping,Link->GetAverageJitterInMS(),In,Out,LostIn,LostOut,
        100.*LostIn/FMath::Max(1,In+LostIn),100.*LostOut/FMath::Max(1,Out),Corrections);
    PreviousIn=Link->InTotalPackets;
    PreviousOut=Link->OutTotalPackets;
    PreviousLostIn=Link->InTotalPacketsLost;
    PreviousLostOut=Link->OutTotalPacketsLost;
    Corrections=0;
}
