#pragma once

#include "Lots.h"

// Build out behind the original doorstep and keep the public entrance
// where villagers meet. Lot state, path targets and save IDs do not move.
namespace VillageSquare
{
    constexpr float HallScale=1.64f,HallDepth=1.46f;
    inline void SetBack(FPlot& Plot)
    {
        if (Plot.Id==TEXT("cottage"))
        {
            // Turn the porch into the square, hinging on the same gate.
            const auto Gate=FVector::Dist2D(Plot.Door,Plot.Centre);
            Plot.Facing=0;
            Plot.Centre=Plot.Door-FVector(Gate,0,0);
        }
        else if (Plot.Id==TEXT("town_hall"))
        {
            Plot.Centre=Plot.Local(-85,260,0);
            Plot.Depth*=HallDepth;
            Plot.Width*=HallScale;
        }
    }

    // The ceremony and both lanterns stay on the forecourt. A broad
    // wooden walk joins its back edge to the covered part of the stage.
    bool ClearRear(const ACampState& State);
    constexpr double Front=45,Radius=370,Run=160,StepX=460;
    constexpr double Rear=-1220,Side=-70,Along=1.72,Across=2.,High=2.;
    constexpr double WalkStart=-190,WalkEnd=-880,WalkWidth=404;
    inline FVector Orchestra(const FPlot& Plot)
    {
        return Plot.Local(Rear,Side,0);
    }
    inline FVector Local(const FPlot& Plot,double X,double Y,double Z)
    {
        return Plot.Local(Rear+Along*(X-Front),Side+Across*Y,114+High*(Z-114));
    }
}
