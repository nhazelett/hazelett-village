#pragma once

#include "CoreMinimal.h"
#include "UObject/StrongObjectPtr.h"

class ACampState;
class UAudioComponent;
class USoundWave;

// The title screen shuffles the game's songs (Nick, 2026-12-27: "they're all
// bangers"). The first launch ever opens with Hearth of Hazelett when the
// pack has it. Story pieces and short moments never play here, so nothing is
// spoiled. While it runs, the fireside duet preview stays silent.
struct FTitleMusic
{
    static constexpr float Volume=.6f;
    UAudioComponent* Voice=nullptr;
    TArray<TStrongObjectPtr<USoundWave>> Songs;
    TStrongObjectPtr<USoundWave> Theme;
    TArray<int32> Bag;
    int32 Last=-1;
    double Rest=1.5;
    bool bFirst=false;

    explicit FTitleMusic(ACampState& Owner);
    bool Active() const { return Voice!=nullptr; }
    void Update(float Dt);
};
