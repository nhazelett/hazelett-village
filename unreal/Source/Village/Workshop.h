#pragma once

#include "CoreMinimal.h"
#include "BonePose.h"

class ACamper;
class UStaticMeshComponent;
class UPoseableMeshComponent;
struct FSmithBag;

// Mesh-space snapshot for the animation worker. No component or world
// references cross the evaluation boundary.
struct FBenchPose
{
    enum EJob : uint8 { Idle, Hammer, Hone };
    EJob Job=Idle;
    FVector Right=FVector::ZeroVector, Left=FVector::ZeroVector;
    FVector Edge=FVector::ZeroVector, Contact=FVector::ZeroVector;
    FQuat Tool=FQuat::Identity;
    double Cycle=0, Pressure=0;
    bool Portable=false;

    void Apply(FCompactPose& Pose,bool Portrait,float Weight) const;
};

struct FWorkshopHands
{
    FBenchPose Pose;
    int32 Recipe=0, Work=-1, Station=0;
    double Received=0, Played=0, LastStroke=-1;
    TArray<UStaticMeshComponent*> Pieces;

    double Strike(const FSmithBag& Bag,double Time,double Top,bool Portable);
    double Sharpen(double Time);
    void Present(ACamper& Owner,const FBenchPose& Frame,float Weight);
    void Clear();
};

namespace Workshop
{
    double Top();
    double Stroke(double Time);
    FVector Pin(double Time);
    void Crank(UPoseableMeshComponent& Body,double Time);
    void Rest(UPoseableMeshComponent& Body,double Time,double Weight=1.);
    FVector Write(UPoseableMeshComponent& Body,FVector Tip,FVector Axis,const FTransform& Ledger);
}
