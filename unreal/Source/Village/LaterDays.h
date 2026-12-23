#pragma once
#include "CoreMinimal.h"
#include "Spells.h"
#include "CampConcert.h"

class ACampState;
struct FFamilyStory;
class UStaticMeshComponent;

namespace LaterDays
{
    constexpr double PathPace=1.08;
    FVector Grindstone();
    bool AtStone(const FVector& P);
    // From the night of day 8 she has a place at the fire like everyone else.
    FVector WrenSeat();
    // Ezgi, the Balloonist and Ambrose keep to one spot each.
    bool Visitor(const FString& Name);
    FVector Spot(const FString& Name,const FFamilyStory& Story);
    // Where the tortoise lies down, and his bench beside him.
    FVector Tower();
    // The pavilion's floor and front steps, solid enough for everybody.
    void Floor(ACampState& State);
    // How high the pavilion's floor stands.
    constexpr double Stage=114;
    // The side of the basket the Balloonist climbs out of, toward the village.
    constexpr float BasketYaw=-112;
    // Ezgi is small: 152 cm, against the standard 172. Nick asked for it.
    constexpr double EzgiScale=152./172.;
    // How far her step down carries her, and the stone that meets her foot.
    constexpr double StepOut=67.5*EzgiScale,StoneTop=38.-38.*EzgiScale;
}

// Days 7 to 11. Everything here is stand-in art made from plain shapes, on
// the real marks, so the finished models can replace it one at a time.
struct FLaterScene
{
    TMap<FString,UStaticMeshComponent*> Models;
    TArray<FCastMark> Casts;
    // Whoever is being spoken to turns to the player while they talk.
    FString Facing;
    float Turned=0;
    double FacedAt=-10, RangAt=-1;
    struct FPet { FVector At=FVector::ZeroVector; float Yaw=0; };
    TMap<int32,FPet> Pets;
    TArray<TWeakObjectPtr<class UPointLightComponent>> Lamps;
    // The newcomers with bodies that move, and Ezgi's ox.
    TMap<FString,FCampPerformer> Guests;
    FCampPerformer Ox;
    FCampTake OxWalk;
    TSet<FString> Here;
    // One careful toe, then the other foot, once the last stones are down.
    FCampTake StepDown;
    double StepAt=-10;
    bool Waiting=false;
    bool Stepping(double Now) const { return Now>=StepAt && Now-StepAt<StepDown.Length(); }
    // How far the balloon sways, and when the tortoise last fell asleep.
    float Sway=1;
    double Asleep=0;
    bool Tried=false;
    void Leave();
    void Arrive(ACampState& State);
    void Show(ACampState& State,float Dt);
    void Face(const FString& Who,float Yaw,double Now) { Facing=Who; Turned=Yaw; FacedAt=Now; }
};
