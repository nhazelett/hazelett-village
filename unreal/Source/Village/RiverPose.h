#pragma once

#include "CoreMinimal.h"
#include "BonePose.h"

class ACamper;

// Only the game thread samples movement and the slope under each boot.
struct FRiverPose
{
    FVector2D BedSlope=FVector2D::ZeroVector;
    double Clock=0,Waterline=0,WaterDepth=0,Stroke=0,Tread=1,Wade=0;
    double SampleDt=0,Change=0,Span=.15;
    TArray<FTransform> Prior,From;
    bool Active=false,Smaller=false,Was=false,Swimming=false;
    void Read(const ACamper& Player,const FTransform& World,float Dt,float Labor);
    void Apply(FCompactPose& Pose,bool Small);
};
