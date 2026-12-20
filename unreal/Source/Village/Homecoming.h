#pragma once
#include "CoreMinimal.h"

namespace Homecoming
{
// Identify the retired 41-caption template independently of labels, spacing,
// BOM or line endings. Also used by development peers to compare every word
// without printing the family's text. Keep in sync with prepare_package.py.
constexpr uint32 Retired=0x73db5bc3u;
inline uint32 Fingerprint(const TArray<FString>& Rows)
{
    uint32 Value=2166136261u;
    for (const FString& Row:Rows)
    {
        const FTCHARToUTF8 Bytes(*Row);
        for (int32 I=0;I<Bytes.Length();++I) Value=(Value^uint8(Bytes.Get()[I]))*16777619u;
        Value=(Value^10u)*16777619u;
    }
    return Value;
}
}
