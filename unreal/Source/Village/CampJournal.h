#pragma once

#include "CoreMinimal.h"

// The family build has no development trace server or engine file logger.
// Keep local session evidence available to Open Logs in either configuration.
#if UE_BUILD_SHIPPING
namespace CampJournal
{
    void Write(const TCHAR* Level, const FString& Message);
}
#define CAMP_LOG(Level, ...) CampJournal::Write(TEXT(#Level), FString::Printf(__VA_ARGS__))
#else
#define CAMP_LOG(Level, ...) UE_LOG(LogTemp, Level, __VA_ARGS__)
#endif
