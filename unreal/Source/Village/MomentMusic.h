#pragma once

#include "CoreMinimal.h"
#include "UObject/StrongObjectPtr.h"

class ACampState;
class UAudioComponent;
class USoundWave;

// Short music moments over the place music (music map, 2026-12-27).
// Every machine watches the replicated story and plays a moment when it sees
// a mark close or the day turn to dusk. A mark already closed when first
// seen (a load, a late join) plays nothing. Moments never overlap; the
// village day songs dip underneath while one plays.
struct FMomentMusic
{
    UAudioComponent* Voice=nullptr;
    TMap<FString,TStrongObjectPtr<USoundWave>> Waves;
    TSet<FString> Seen, Shut;
    int32 Day=-1;
    uint8 Phase=255;
    double Hold=0;

    explicit FMomentMusic(ACampState& Owner);
    void Update(ACampState& Owner,float Dt);
    bool Playing() const;

    // Whether a day ending gets the evening sting. Nick: quiet, and not
    // every night. Days 1 and 2, then every fourth day.
    static bool EveningSting(int32 StoryDay) { return StoryDay<=2 || StoryDay%4==0; }

private:
    void Play(const TCHAR* Name,const FString& Why);
};
