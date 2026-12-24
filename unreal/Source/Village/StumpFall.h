#pragma once

#include "CoreMinimal.h"
#include "StumpMotion.h"

class ACampState;
class UMaterialInterface;
class UProceduralMeshComponent;
struct FThorn;
class AActor;

namespace OldStump
{
    struct FRootSurface
    {
        TWeakObjectPtr<UProceduralMeshComponent> Mesh;
        TArray<FVector> Vertices,Normals;
        TArray<FColor> Colors;
        TArray<FVector2D> UV;
        TArray<int32> Indices;
        FVector Center=FVector::ZeroVector;
        int At=0;
        bool Ready=false,Checked=false;

        bool Begin(AActor& Owner,FVector Base,UMaterialInterface* Bark=nullptr);
        void Put(FVector Position,FVector Normal,FLinearColor Tint,double Alpha=1.);
        void Wood(FVector Position,FVector Normal,double U,double V);
        void Quad(int A,int B,int C,int D);
        void End();
        void Hide();
    };

    FVector OnFloor(FVector Start,FVector Speed,double Floor,double Age);
    void Leaf(FRootSurface& Bark,FVector P,FVector D,FVector Across,double Length);
    void Spark(FRootSurface& Sap,FVector Center,FVector X,FVector Z,FLinearColor Color,double Opacity);

    // A break only needs the transform it left behind. From there
    // the piece flies on its own, even if the tree changes direction.
    struct FChip
    {
        FTransform From=FTransform::Identity;
        double At=-10.;
    };

    struct FStumpFall
    {
        StumpMotion::Bark Skin;
        FChip Chip[3];
        FRootSurface Dust,Sun;
        bool Fallen=false;

        void Observe(ACampState& State,const FThorn& T,const FTransform& Trunk,double Now,double Finish);
        void Draw(FRootSurface& Bark,FRootSurface& Sap,const FTransform& Trunk,
            FVector Base,double Spread,double Now) const;
        void Shower(ACampState& State,FVector Base,UMaterialInterface* Material,double Finish);
        void Hide();
    };
}
