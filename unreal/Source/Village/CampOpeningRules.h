#pragma once

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <limits>

// Opening v1 uses seconds, a positive replay number, and one bit per local seat.
namespace CampOpening
{
    constexpr double Duration=129.;
    constexpr double DuetAt=29.;
    constexpr double Dawn=50.;
    constexpr uint8_t Seat(int Slot)
    {
        return Slot>=1 && Slot<=8 ? uint8_t(1u<<(Slot-1)) : 0;
    }
    constexpr double Time(double Now,double Epoch,bool Finished)
    {
        return Finished ? Duration : std::clamp(Now-Epoch,0.,Duration);
    }
    inline bool Bookmark(double Version,double Run,double Mask,double Elapsed)
    {
        return Version==1. && std::isfinite(Run) && Run>=1. &&
            Run<=double(std::numeric_limits<int32_t>::max()) && std::trunc(Run)==Run &&
            std::isfinite(Mask) && Mask>=0 && Mask<=255 && std::trunc(Mask)==Mask &&
            std::isfinite(Elapsed) && Elapsed>=0 && Elapsed<=Duration;
    }
    constexpr bool Watching(int Slot,int Run,bool Finished,uint8_t Mask)
    {
        return Run>0 && !Finished && Seat(Slot) && !(Mask&Seat(Slot));
    }
    constexpr bool Accept(int Run,int Request,bool Finished,int Slot,uint8_t Mask,bool Replay,bool Local)
    {
        if (Run<=0 || Run!=Request || !Seat(Slot)) return false;
        if (Replay) return Finished && Local && Run<std::numeric_limits<int32_t>::max();
        return Watching(Slot,Run,Finished,Mask);
    }
}
