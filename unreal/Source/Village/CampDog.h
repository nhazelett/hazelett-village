#pragma once
#include "CoreMinimal.h"
#include "CampDogRules.h"
#include "CampConcert.h"
#include "CampDog.generated.h"

class FJsonObject;

USTRUCT()
struct FCampDog
{
    GENERATED_BODY()

    // The route runs on the same clock as the duet. It pauses during a greeting.
    UPROPERTY() double Start=0;
    UPROPERTY() double Resume=-1;
    UPROPERTY() double Facing=0;
    UPROPERTY() double Approach=0;
    UPROPERTY() uint8 Petter=0;

    bool WithButtons=false;
    double Phase(double Now) const;
    double Greeting(double Now) const;
    CampDog::Frame At(double Now) const;
    bool CanPet(double Now,const FVector& Camper) const;
    void Greet(double Now,const FVector& Camper,int32 Slot);
    TSharedPtr<FJsonObject> Snapshot(double Now) const;
    bool Restore(const TSharedPtr<FJsonObject>& Data,double Now);
};

struct FCampDogView
{
    FCampPerformer Model;
    FCampTake Motion[CampDog::Count];
    bool Make(ACampState& State);
    void Pose(CampDog::Frame Frame,float Dt,double Up=0,bool Cut=false);
    void Update(ACampState& State,float Dt);
    double Time(CampDog::Frame Frame) const;
private:
    TArray<FTransform> From;
    int Previous=INDEX_NONE;
    double Blend=0;
    double PreviousTime=-1.;
#if !UE_BUILD_SHIPPING
    class ACameraActor* Camera=nullptr;
    int32 FrameId=0;
    bool Inspect(ACampState& State,float Dt);
#endif
};
