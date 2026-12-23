#pragma once

#include "CoreMinimal.h"
#include "Components/PoseableMeshComponent.h"
#include "CampDrape.generated.h"

// Artist-baked cloth uses the same time and pose as the garment's wearer.
// A different or missing take leaves the original skinning in place.
UCLASS(Transient)
class UCampDrape : public UPoseableMeshComponent
{
    GENERATED_BODY()

public:
    void Fit(const FString& Path);
    void Sample(uint32 Take, float Frame);

    virtual void RefreshBoneTransforms(FActorComponentTickFunction* TickFunction = nullptr) override;
    virtual void CreateRenderState_Concurrent(FRegisterComponentContext* Context) override;
    virtual void SendRenderDynamicData_Concurrent() override;

private:
    void MergeGarmentWeights();

    struct FInterval
    {
        uint32 Take = 0;
        int32 Start = 0;
        int32 Count = 0;
        TArray<float> Weights;
    };

    TArray<FInterval> Intervals;
    TArray<int32> Shapes;
    TArray<float> Pending;
    TArray<float> Visible;
};
