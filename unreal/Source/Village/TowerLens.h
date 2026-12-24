#pragma once
#include "CoreMinimal.h"
#include "Camera/CameraModifier.h"
#include "TowerLens.generated.h"

// Keep the tower in frame on the two shots of the animal itself.
UCLASS()
class UTowerLens final : public UCameraModifier
{
    GENERATED_BODY()
public:
    virtual bool ModifyCamera(float DeltaTime,FMinimalViewInfo& View) override;
};
