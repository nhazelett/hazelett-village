#pragma once

#include "CoreMinimal.h"

struct FBladePose;

// Centimetres in the bind mesh, looking along +Y with the sword on -X.
// A keyed point is a goal for a joint chain, never a bone translation.
struct FSwordLine
{
    FVector Hilt;   // right palm, before lowering the hips
    FVector Edge;   // yaw from forward, elevation, roll of the flat in degrees
    FVector Spine;  // pelvis yaw, chest yaw, forward bend
    FVector Load;   // cross, drive, compression
    FVector Base;   // right step, left step, half width
    FVector Guard;  // left palm
    double Face;    // shield normal from forward
};

struct FSwordMotion
{
    FSwordLine Source{},Last{};
    double Started=-10,Evaluated=-10,Stand=1,SwitchAt=-10;
    int Action=-1;
    double Turn=0,Height=0,Bank=0,InAir=0,Tuck=0;
    FVector Lift=FVector::ZeroVector;
    FTransform Takeoff=FTransform::Identity;
    FVector Feet[2]{},Planted[2]{};
    bool First=true;

    FSwordLine Sample(const FBladePose& Frame);
    FQuat Orientation(const FBladePose& Frame) const;
    FVector Foot(const FBladePose& Frame,const FSwordLine& Line,int Side,double Sole,double& Pitch);
};
