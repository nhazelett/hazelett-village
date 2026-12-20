#pragma once

#include "CoreMinimal.h"
#include "CampRules.h"

struct FCampSession
{
    struct FNotice
    {
        int32 Slot;
        bool bReturned;
        double Until;
    };
    struct FNews
    {
        FString Line;
        double Until;
        bool Personal;
    };
    TArray<FNews> Feed;
    CampRules::Roster Roster;
    TArray<FNotice> Notices;
    double SampleStart = 0;
    double NextScan = 0;
    int32 Frames = 0;
#if !UE_BUILD_SHIPPING
    int32 Expected = 0;
    float Elapsed = 0;
    bool bChecked = false;
#endif
};
