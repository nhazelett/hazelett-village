#pragma once
#include "CoreMinimal.h"

class ACampState;

// Four schools, one first spell each. The player only ever sees the object
// they picked up. The numbers live here so the host and the tests agree.
struct FSpell
{
    const TCHAR *Id, *School, *Event;
    double Reach, Cone;
    int32 Damage;
};

namespace Spells
{
    // Seconds between casts at level 1. Magic levels shorten it.
    constexpr double Rest=4., Blink=500., Unseen=.7;
    const FSpell* Find(const FString& Id);
    int32 Index(const FString& Id);
    const FSpell& Get(int32 Index);
    double Cooldown(int64 Level);
}

// A cast is drawn from a short local list. Nothing here decides a hit.
struct FCastMark
{
    int32 School=0, Slot=0;
    double Start=-10;
    FVector From=FVector::ZeroVector, To=FVector::ZeroVector;
};
