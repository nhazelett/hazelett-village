#pragma once

#include "CoreMinimal.h"
#include "UObject/StrongObjectPtr.h"

class ACampState;
class ACamper;
class UAudioComponent;
class USoundWave;

// Daytime songs in the village (Nick, 2026-12-27: put in the music we own).
// Each listener hears their own mix. Nothing here is replicated: the story
// phase, the wood flag and the listener's position already are.
//
// Near the fire it plays the calm set (with both Barley Wind takes); out on the homestead the livelier set.
// One song, then a quiet rest of birds and wind. It never starts while the
// band can be heard, fades out when the day ends or the player enters the
// wood, and dips while someone talks. At night, away from the band, it plays
// Under the Ringed Moon (Nick's pick, 2026-12-27) with longer rests.
struct FDayMusic
{
    static constexpr float Volume=.5f;
    static constexpr float NightVolume=.42f;
    static constexpr float TalkDip=.3f;
    // The band falls silent about 42 m from its seats (CampConcert.cpp).
    static constexpr double BandQuiet=4400, BandFar=5400;
    // Past this distance from the fire the homestead songs take over.
    static constexpr double Homestead=9000;

    UAudioComponent* Voice=nullptr;
    TArray<TStrongObjectPtr<USoundWave>> Calm, Wide;
    TStrongObjectPtr<USoundWave> Moon;
    TArray<int32> CalmBag, WideBag;
    int32 LastCalm=-1, LastWide=-1;
    double Rest=4;
    float Level=0;
    bool Allowed=false, Starry=false;
    // Set while a short moment plays over the place music.
    bool Ducked=false;
    // Set while the walking song after a won trip is still playing.
    bool Held=false;

    explicit FDayMusic(ACampState& Owner);
    void Update(ACampState& Owner,const ACamper* Local,float Dt);

private:
    bool Permitted(const ACampState& Owner,const ACamper& Local,float& Distance) const;
    bool Stargazing(const ACampState& Owner,const ACamper& Local,float& Distance) const;
    USoundWave* Pick(bool Homestead);
};
