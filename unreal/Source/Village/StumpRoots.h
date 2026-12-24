#pragma once

#include "CoreMinimal.h"

class ACampState;
class UPointLightComponent;
class UStaticMeshComponent;
struct FThorn;
struct FStumpRoots;

namespace OldStump
{
    // One copy per visible occupant. Nothing here enters a save,
    // claims a target or moves the server's point of contact.
    struct Frame
    {
        FVector Base;
        double Now,Yaw,Stride,Speed,Rise,Strain,Roar;
        double Struck,Pause,Finish;
        int Blow;
    };

    FVector Draw(TSharedPtr<FStumpRoots>& Rig,ACampState& State,const FThorn& Enemy,
        UStaticMeshComponent& Body,UPointLightComponent& Glow,const Frame& F);
    double ClosingDistance(const ACampState& State,FVector Here,double Now);
    void Hide(TSharedPtr<FStumpRoots>& Rig);
}
