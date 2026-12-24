#pragma once

#include "CampRules.h"

// The host signals one downbeat for a performance. Seats work out the
// tune, the rest between tunes and the pose time from the same clock,
// including after joining late. These are the lengths of the two recordings.
namespace CampBand
{
    enum class Show { Quiet, Solo, Porch, Friends, Fireside, Festival, Session, Film };
    enum class Tune { Break, Embers, Together };
    constexpr double SoloLength=7813352./44100.;
    constexpr double Pause=2.4;
    constexpr double Lead=.34;

    struct Position
    {
        Tune Song=Tune::Break;
        double Time=0.;
    };

    inline Show Evening(int Day)
    {
        if (Day==10) return Show::Festival;
        return Day==5 || Day==7 || Day==9 ? Show::Fireside : Show::Friends;
    }

    inline Position At(Show Set,double Age)
    {
        using namespace CampRules;
        if (Set==Show::Quiet) return {};
        Age=std::fmax(0.,Age);
        if (Set==Show::Session || Set==Show::Film)
            return {Tune::Together,std::fmod(Age,SongLength)};
        const bool Solo=Set==Show::Solo || Set==Show::Fireside;
        const bool Both=Set==Show::Friends || Set==Show::Fireside;
        const double First=Solo?SoloLength:SongLength;
        const double Lap=Both?SoloLength+SongLength+2.*Pause:First+Pause;
        double Time=std::fmod(Age,Lap);
        if (Time<First) return {Solo?Tune::Embers:Tune::Together,Time};
        Time-=First+Pause;
        if (Both && Time>=0. && Time<(Solo?SongLength:SoloLength))
            return {Solo?Tune::Together:Tune::Embers,Time};
        return {};
    }

    inline double Ease(double T)
    {
        T=std::fmin(1.,std::fmax(0.,T));
        return T*T*(3.-2.*T);
    }

    // Long rests from the existing performance map. Leave the instrument
    // up for a breath, lower it for a whole rest, lift before the pickup.
    inline double Fiddle(double T)
    {
        constexpr double Rest[][2]={{0.,14.28},{35.57,41.63},{49.12,51.75},{57.89,79.67},
            {89.05,102.43},{133.72,142.595},{146.78,CampRules::SongLength}};
        for (const auto& Gap:Rest)
            if (T>=Gap[0] && T<=Gap[1])
            {
                const double Down=Gap[0]==0.?0.:1.-Ease((T-Gap[0]-.12)/.65);
                const double Up=Gap[1]==CampRules::SongLength?0.:Ease((T-Gap[1]+1.32)/.93);
                return std::fmax(Down,Up);
            }
        return 1.;
    }
}
