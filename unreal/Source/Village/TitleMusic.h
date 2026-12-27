#pragma once

#include "CoreMinimal.h"
#include "UObject/StrongObjectPtr.h"

class ACampState;
class UAudioComponent;
class USoundWave;

// The title screen shuffles the game's songs (Nick, 2026-12-27: "they're all
// bangers"). A song joins the shuffle only once this machine has heard it in
// play, unannounced, so nothing is spoiled (Nick, same day). Hearth of
// Hazelett is always there and opens the first launch ever. Story pieces and
// short moments never play here. While it runs, the duet preview is silent.
struct FTitleMusic
{
    static constexpr float Volume=.6f;
    UAudioComponent* Voice=nullptr;
    TArray<TStrongObjectPtr<USoundWave>> Songs;
    TArray<TStrongObjectPtr<USoundWave>> Themes;
    TArray<int32> Bag;
    int32 Last=-1;
    double Rest=1.5;
    bool bFirst=false;

    explicit FTitleMusic(ACampState& Owner);
    // Call when a song starts in play; remembered on this machine.
    static void Heard(const FString& Song);
    bool Active() const { return Voice!=nullptr; }
    void Update(float Dt);
};
