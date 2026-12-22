#pragma once
#include "CampRules.h"
#include "DeepWood.h"
#include "ValleyPaths.h"

// Two play spaces in the same listen server. The saved position is
// always local to the named area, in the original game's metres and axes.
namespace TrailRules
{
    using CampRules::Point;
    constexpr double Offset = 327680.;
    constexpr double Cover = .26;
    constexpr double Crossing = 1.22;
    constexpr double Reveal = .34;
    constexpr Point WoodGate{Offset-5520.,-118.,0.};
    constexpr Point Local(Point P,bool Wood) { return {P.X-(Wood?Offset:0.),P.Y,P.Z}; }
    constexpr Point World(Point P,bool Wood) { return {P.X+(Wood?Offset:0.),P.Y,P.Z}; }
    inline bool Safe(Point P,bool Wood,double West=-2900.)
    {
        if (Wood && P.Z>=88 && P.Z<450 && DeepWood::Inside(P.X,P.Y)) return true;
        const double Extent=Wood?6000.:2980.;
        return P.X>(Wood?-Extent:West) && P.X<Extent && P.Y>-Extent && P.Y<Extent && P.Z>=88 && P.Z<450;
    }
    inline bool Playable(Point P,bool Wood,double West,bool Open)
    {
        if(!Open || Wood)return Safe(P,Wood,West);
        if(!(std::abs(P.X)<100*Vale::Extent && std::abs(P.Y)<100*Vale::Extent))return false;
        const Vale::XY Here{P.X*.01,P.Y*.01};
        // The glen remains flat. A swimmer, a hiker and a camper on a
        // bridge can all save over the same stretch of river bed.
        const double Above=P.Z-(Vale::InsideGlen(Here)?0.:100.*Vale::Ground(Here));
        return Above>=82. && Above<4000.;
    }
    struct Route
    {
        Point Village;
        double Radius;
        constexpr Point Gate(bool Wood) const { return Wood ? WoodGate : Village; }
        constexpr bool Near(Point P,bool Wood) const
        {
            const Point G=Gate(Wood);
            const double DX=P.X-G.X,DY=P.Y-G.Y;
            return P.Z>=88 && P.Z<=145 && DX*DX+DY*DY<=Radius*Radius;
        }
        constexpr bool MayTravel(Point P,bool Wood,bool FromWood,bool Busy,bool Watching,bool Grounded) const
        {
            return FromWood==Wood && !Busy && !Watching && Grounded && Near(P,Wood);
        }
        // An occupied landing never moves the player who was there first.
        constexpr Point Landing(bool Wood,int N) const
        {
            const int Col=N%5;
            const double Across=((Col+1)/2)*(Col%2==1?1.:-1.)*102.;
            // The camera reaches 435 cm behind the player. Leave the full arm
            // in front of both signs, facing along the path away from the gate.
            return Wood ? Point{Offset-4940.+(N/5)*106.,Across,93.}
                        : Point{Village.X+100.+Across,Village.Y-570.-(N/5)*106.,93.};
        }
    };
    constexpr double Step(double A,double B,double X)
    {
        double U=(X-A)/(B-A);
        return U<=0 ? 0 : U>=1 ? 1 : U*U*(3-2*U);
    }
    constexpr double Path(double X)
    {
        double D=X+5200;
        return -860*Step(1250,3000,D)+1820*Step(3270,5740,D)-2150*Step(6280,8940,D);
    }
}
