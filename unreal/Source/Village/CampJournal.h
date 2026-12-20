#pragma once

#include "CoreMinimal.h"

// The family build has no development trace server or engine file logger.
// Keep local session evidence available to Open Logs in either configuration.
namespace CampJournal
{
    void Write(const TCHAR* Level, const FString& Message);
    FString Tail();
}
#if UE_BUILD_SHIPPING
#define CAMP_LOG(Level, ...) CampJournal::Write(TEXT(#Level), FString::Printf(__VA_ARGS__))
#else
#define CAMP_LOG(Level, ...) do { \
    const FString CampLogMessage=FString::Printf(__VA_ARGS__); \
    UE_LOG(LogTemp, Level, TEXT("%s"), *CampLogMessage); \
    CampJournal::Write(TEXT(#Level), CampLogMessage); \
} while(false)
#endif
