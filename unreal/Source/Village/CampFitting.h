#pragma once

#include "CoreMinimal.h"
#include "BonePose.h"

namespace CampFitting
{
    // Grip shape centres in the two original bind poses, in centimetres.
    inline FVector ClosedPalm(bool Portrait,double Side)
    {
        return Portrait?FVector(31.7089*Side,1.4691,82.514):FVector(46.2901*Side,4.8166,87.5495);
    }
    void FinishPose(FCompactPose& Pose,bool Portrait,bool Blending);
}
