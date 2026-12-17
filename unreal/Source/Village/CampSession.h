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
    CampRules::Roster Roster;
    TArray<FNotice> Notices;
    double SampleStart = 0;
    double NextScan = 0;
    int32 Frames = 0;
#if !UE_BUILD_SHIPPING
    int32 Expected = 0;
    float Elapsed = 0;
    bool bImpaired=false;
    FString StartSignal;
    FVector LastVisual=FVector::ZeroVector;
    double MaxStep=0, PeakRadius=0;
    int32 Samples=0;
    bool bChecked = false;
#endif
};
