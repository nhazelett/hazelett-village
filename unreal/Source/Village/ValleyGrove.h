#pragma once

#include "Gather.h"

// Once per process, identical in the renderer and on a headless host.
// A compact index is fine on the wire, but only named sites go in a save.
struct FValleyGrove
{
    static const FValleyGrove& Get();
    TArray<FGatherSite> Sites;
    TArray<FTransform> Brush;
    TArray<FVector> Berries;
    TMap<FString,int32> Keys;
    TMultiMap<FIntPoint,int32> Grid;
    int32 FirstLoose=0;

    static FIntPoint Cell(const FVector& P)
    {
        return {FMath::FloorToInt32(P.X/800.),FMath::FloorToInt32(P.Y/800.)};
    }
    template<class Fn>
    void Around(const FVector& P,double Radius,Fn Visit) const
    {
        const auto Min=Cell(P-FVector(Radius)),Max=Cell(P+FVector(Radius));
        for(int32 X=Min.X;X<=Max.X;++X) for(int32 Y=Min.Y;Y<=Max.Y;++Y)
            for(auto It=Grid.CreateConstKeyIterator({X,Y});It;++It) Visit(It.Value());
    }
private:
    FValleyGrove();
};
