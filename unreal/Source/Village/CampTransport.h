#pragma once
#include "CoreMinimal.h"

class APlayerController;
namespace CampTransport
{
    bool SteamReady();
    bool Select(bool bSteam);
    bool IsSteamWorld(UWorld* World);
    FString Peer(APlayerController* Controller);
}

