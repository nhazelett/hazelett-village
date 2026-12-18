#pragma once

#include <algorithm>
#include <cmath>

namespace CampStride
{
    constexpr double StrollCm = 156.;
    constexpr double Ease(double T)
    {
        const double U=std::clamp(T,0.,1.);
        return U*U*(3.-2.*U);
    }

    // Computed from the evaluated pose, including a crossfade or a swing.
    // All distances are in cm. A planted boot is never displaced.
    struct Lift
    {
        double Relax, Drop, Front;
    };

    inline Lift Profile(double Degrees,double AnkleHeight,bool Portrait)
    {
        const double A=std::clamp(Degrees,0.,105.);
        const double Extra=std::max(A-34.,0.);
        const double Free=Ease((AnkleHeight-15.6)/27.);
        const double Relax=.66*Extra*Extra/(Extra+16.)*Free;
        const double Drop=Relax*.26;
        const double Relief=(Portrait?4.1:5.)*std::pow((A-Relax)/36.,2.09)-Drop+.125*Relax;
        return {Relax,Drop,std::clamp(Relief,0.,19.8)};
    }
}
