#pragma once

#include "CoreMinimal.h"

struct FBladePose;

// Centimetres in the bind mesh, looking along +Y with the sword on -X.
// A keyed point is a goal for a joint chain, never a bone translation.
struct FSwordLine
{
    FVector Hilt;   // right palm, before lowering the hips
    FVector Edge;   // yaw, elevation and the original roll guide in degrees
    FVector Spine;  // pelvis yaw, chest yaw, forward bend
    FVector Load;   // cross, drive, compression
    FVector Base;   // right step, left step, half width
    FVector Guard;  // left palm
    double Face;    // shield normal from forward
    double Pitch=5; // tilt the rim about the handle
};

struct FSwordMotion
{
    FSwordLine Source{},Last{};
    double Started=-10,Stand=1,StrideWeight=0;
    FVector TravelAxis=FVector::YAxisVector,FootAxis=FVector::YAxisVector;
    // Uncorrected world time for stance, step placement and breathing only.
    double LocalNow=0,Evaluated=-10,SwitchAt=-10;
    double AlertUntil=-10,Intent=0,BreathPhase=0,Delta=0,Resting=0;
    FVector Knuckles[2]{},Shafts[2]{},UpperArm[2]{};
    double Swivel[2]{};
    int Action=-1,Request=0;
    double Prepare=0.;
    double Turn=0,Height=0,Bank=0,InAir=0,Tuck=0,WristTurn=0;
    double PreviousYaw=0,CounterYaw=0;
    double DropAt=-10.,DropFrom=0.,Drop=0.,DropYaw=0.;
    FVector DropLift=FVector::ZeroVector;
    FVector Lift=FVector::ZeroVector;
    FTransform Takeoff=FTransform::Identity;
    FVector Feet[2]{},Planted[2]{};
    bool First=true,Linked=false;
    bool Kicked=false,GuardFromKick=false;
    FVector Hold[2]{},Landing=FVector::ZeroVector,Leaving=FVector::ZeroVector;
    double StepAt=0,StepLength=0;
    int Stepping=-1;
    bool Fixed=false;

    FSwordLine Sample(const FBladePose& Frame);
    void Settle(const FBladePose& Frame,FSwordLine& Line);
    FQuat Orientation(const FBladePose& Frame) const;
    FVector Foot(const FBladePose& Frame,const FSwordLine& Line,int Side,double Sole,double& Pitch,double& Roll);
};
