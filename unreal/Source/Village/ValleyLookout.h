#pragma once
#include "ValleyScene.h"

// The ring stair and the primary world share one coordinate system. The
// village save's existing height records both the upper and lower landings.
namespace ValeView::Lookout
{
constexpr int Steps=44;
constexpr double Outer=414.,Inner=196.;
inline FVector Tread(int I,double Radius=305.)
{
    const FVector Center=Land(Vale::Beacon);
    return Center+FRotator(0,218.-7.*I,0).Vector()*Radius+FVector(0,0,-41.+I*15.);
}
inline FVector Landing()
{
    return Tread(Steps)-FVector(133,0,0);
}
inline const auto& Approach() {return Vale::Paths()[Vale::BeaconStair].Knots;}
}
