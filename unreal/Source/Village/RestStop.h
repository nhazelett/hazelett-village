#pragma once
#include "CoreMinimal.h"

class ACampState;
class ACamper;
class UActorComponent;
struct FFamilyStory;
struct FPotItem;

// A fire you can settle down at, away from the village. It has a cooking pot
// and a whetstone. The Deep Wood fire is the first. Add other places to
// Hearth() and the cooking, sharpening and prompts all follow.
namespace RestStop
{
    // The pot hangs beside the flames, so cooking and resting share a spot.
    // The stone is far enough round the fire that F never means both.
    constexpr double PotReach=190.,StoneReach=130.;

    // The lit fire nearest this point, or false when there isn't one.
    bool Hearth(const ACampState& State,const FVector& Here,FVector& At);
    FVector Pot(const FVector& Hearth);
    FVector Stone(const FVector& Hearth);
    bool AtPot(const ACamper& Player);
    bool AtStone(const ACamper& Player);
    // Tobin has to have shown you how first.
    bool CanSharpen(const ACamper& Player,const FFamilyStory& Story);

    // Only what you carried here. Mags' basket and the village stock are home.
    TArray<FPotItem> Carried(const FFamilyStory& Story,int32 Seat);
    bool Packed(const TArray<FPotItem>& Order);

    // Adds the pot and the whetstone to a fire. The caller owns the parts.
    void Furnish(ACampState& State,const FVector& Hearth,TArray<UActorComponent*>& Props);
}
