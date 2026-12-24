#pragma once

#include "CoreMinimal.h"

class ACampState;
class UPointLightComponent;
class UStaticMeshComponent;
class UProceduralMeshComponent;

// One unlit section per group. The same lights live at the roadside
// and follow just the local player on the festival walk home.
struct FFireflyFlight
{
    TWeakObjectPtr<UProceduralMeshComponent> Light;
    TArray<FVector> Points;
    TArray<FColor> Colours;
    FVector Behind=FVector::ZeroVector;
    bool Started=false;

    void Show(ACampState& State,FVector Centre,double T,float Dt,bool Festival,double Brightness);
};

struct FRoadLamp
{
    FString Step;
    TArray<UStaticMeshComponent*> Dark,Footing;
    FQuat Lean=FQuat::Identity;
    TArray<FTransform> Timbers;
    TArray<FVector> Stones;
    UStaticMeshComponent* Lit=nullptr;
    bool Bare=false,Watching=false;
    FTransform Upright=FTransform::Identity;
    UPointLightComponent* Glow=nullptr;
    TArray<UStaticMeshComponent*> Puffs;
    FFireflyFlight Flight;
    double Placed=-1.;

    void Show(ACampState& State,double Clock,float Dt,bool Quiet);
};
