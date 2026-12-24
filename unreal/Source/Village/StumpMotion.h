#pragma once

#include "BladeRules.h"

// The gesture, the travelling edge and the weapon all use the same
// clock as Repel. No accumulated montage time and no new hit test.
namespace StumpMotion
{
    constexpr double Ease(double A,double B,double T)
    {
        const double U=std::clamp((T-A)/(B-A),0.,1.);
        return U*U*(3.-2.*U);
    }

    // The first sample may already be mid-fight. A returning
    // camper sees the scars but never replays the blows that made them.
    struct Bark
    {
        int Lost=-1;
        constexpr int Observe(int Life,int Maximum)
        {
            const int Next=Life*4<=Maximum?3:Life*2<=Maximum?2:Life*4<=Maximum*3?1:0;
            const int Before=Lost;
            Lost=Next;
            return Before<0?0:std::max(0,Next-Before);
        }
    };

    constexpr double FallTime=2.36;
    constexpr double Splinter=.236;
    constexpr double Collapse(double Finish) { return Ease(.224,.684,Finish); }
    constexpr double Bloom(double Finish)
    {
        return Ease(.029,Splinter,Finish)*(1.-Ease(Splinter,.552,Finish));
    }

    struct Stroke
    {
        double Reach=0,Pull=0,Drop=0,Pass=0,Land=0,Glow=0;
    };

    constexpr Stroke Swing(bool Sweep,double Age)
    {
        const auto& Move=Sweep?BladeRules::StumpSweep:BladeRules::StumpStomp;
        const double Hit=Move.Contact(),Step=Age-Hit;
        // Lead with the shoulder. The club hesitates at the top and
        // accelerates down, the long root whips through level instead.
        const double Cock=Ease(0.,Move.Warning*.86,Age);
        const double LetGo=Ease(-.31,-.03,Step);
        const double Fall=Ease(-.246,.0,Step);
        const double Follow=Ease(0.,.203,Step);
        const double Back=1.-Ease(.19,Move.Length()-Hit-.08,Step);
        const double Angle=2.*Ease(-.275,.275,Step)-1.;
        return {Cock*Back,Cock*(1.-LetGo),Fall*Back,Angle*Cock*Back,
            Ease(-.048,.02,Step)*(1.-Ease(.072,.39,Step)),
            (.16+.84*Ease(0.,.98*Move.Warning,Age))*(1.-Follow)};
    }
}
