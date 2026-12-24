#pragma once

#include "CoreMinimal.h"
#include "Lots.h"

class ACampState;
class ACamper;
class UMeshComponent;
class USceneComponent;
struct FMinimalViewInfo;

namespace LotWork
{
    // Local art only. The host's lot stage still determines access and collision.
    bool Draw(ACampState& State,FLotScene& Scene,const FLotState& Lot,const FPlot& Plot,const FHouseLook* Design);
    void Stage(ACampState& State,FLotScene& Scene,const FPlot& Plot);
    void Sill(ACampState& State,USceneComponent& Pivot,bool Nailing,TArray<TWeakObjectPtr<USceneComponent>>& Parts);
    void Frame(ACampState& State,ACamper& Viewer,FMinimalViewInfo& View);
    inline bool Finished(const FLotState& Lot)
    {
        return Lot.Stage>=(Lot.Id==TEXT("pavilion")?2:3);
    }
    bool Retain(FLotScene& Scene,const FString& Id,UMeshComponent& Part);
    void Update(ACampState& State,FLotScene& Scene);
}
