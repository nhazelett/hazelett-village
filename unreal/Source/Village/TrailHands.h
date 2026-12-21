#pragma once
#include "CoreMinimal.h"

// The open hands have different bind orientations on the two approved
// bodies. These unit directions were measured along the fingers and across
// the palm with the existing tool grip relaxed to its travel value. They
// describe a frame only. A held tool still owns its original grip.
namespace ValleyRig
{
struct FOpenHand
{
    FVector Fingers,Normal;
    double Pad;
    FOpenHand(bool Small,double Sign)
    {
        Fingers=(Small?FVector(.150*Sign,.263,-.953):FVector(.388*Sign,.302,-.871)).GetSafeNormal();
        const auto Palm=Small?FVector(-.882*Sign,-.400,-.249):FVector(-.748*Sign,.656,-.105);
        Normal=FVector::VectorPlaneProject(Palm,Fingers).GetSafeNormal();
        Pad=Small?2.76:3.56;
    }
    FQuat Face(FVector Along,FVector Into) const
    {
        return FRotationMatrix::MakeFromXZ(Along,Into).ToQuat()*
            FRotationMatrix::MakeFromXZ(Fingers,Normal).ToQuat().Inverse();
    }
    FQuat Vertical(double Side) const { return Face({Side*.18,0.,1.},{0.,1.,0.}); }
};
}
