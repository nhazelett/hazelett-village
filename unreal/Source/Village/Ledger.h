#pragma once
#include "CoreMinimal.h"

class ACampState;
class UPoseableMeshComponent;
class UStaticMeshComponent;

namespace MayorLedger
{
    void Stage(ACampState& State,TArray<UStaticMeshComponent*>& Pages,
        TArray<UStaticMeshComponent*>& Set);
    void Sign(UPoseableMeshComponent& Body,UStaticMeshComponent* Pen,
        UStaticMeshComponent& Book,TArray<UStaticMeshComponent*>& Pages,
        const FTransform& Base,const FTransform& Gesture,double T);
}
