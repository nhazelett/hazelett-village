#pragma once
#include "CoreMinimal.h"

namespace SwordGrip
{
    // Direction through the CraftGrip finger curl toward the index finger,
    // measured on each of the two bind meshes. ClosedPalm is its centre.
    inline FVector Axis(bool Portrait,int Side)
    {
        const FVector V=Portrait ? FVector(-.128024*Side,.986285,.104174) :
            FVector(.799233*Side,.434926,.414808);
        return V.GetSafeNormal();
    }

    // The iron bar on the back is offset from the boss in all three axes.
    inline FVector Bar() { return {7.43,-8.19,.24}; }
}
