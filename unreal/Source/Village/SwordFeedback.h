#pragma once

#include "BladeRules.h"

// Presentation only. All decisions and timers still belong to the host.
namespace SwordFeedback
{
    // Only the owning guest prepares a gesture while waiting for the host.
    // Receiving an action consumes the gesture. No reply means easing back
    // to rest, without ever entering an attack, guard or dodge.
    struct Preparation
    {
        int Button=0;
        double At=0.;

        constexpr void Request(int Key,double Energy,bool CanStart,double Now)
        {
            using namespace BladeRules;
            if (Key==Cancel || Key==Help) Button=0;
            if (Key!=Press && Key!=Raise && Key!=Roll) return;
            const int Cost=Key==Roll?Moves[Dodge].Cost:Key==Press?Moves[Light1].Cost:0;
            Button=CanStart && Energy>=Cost?Key:0;
            At=Now;
        }

        constexpr double Sample(double Now,double Delta,bool Waiting)
        {
            const double Age=Now-At;
            if (!Waiting || Age<0. || Age>=.24) Button=0;
            if (!Button) return 0.;
            const auto Ease=[](double X)
            {
                X=std::clamp(X,0.,1.);
                return X*X*(3.-2.*X);
            };
            return Ease((Age+std::clamp(Delta,0.,1./60.))/.068)*(1.-Ease((Age-.13)/.11));
        }
    };

    // A late confirmation can arrive after part of the follow-through.
    // Hold what was shown, then recover on the original schedule.
    struct ContactPose
    {
        double Stamp=-1., Floor=0.;

        constexpr float Sample(int Action,float Elapsed,float Previous,double Start,double Confirmed,double Now)
        {
            using namespace BladeRules;
            const double Age=Now-Confirmed;
            if (!Swing(Action) || Confirmed<Start || Age<0. || Age>=.245) return Elapsed;
            const auto& Cut=Moves[Action];
            double Beat=Cut.First;
            for (double Next:{Cut.Second,Cut.Third})
                if (Next>0. && Confirmed-Start>(Beat+Next)*.5)
                    Beat=Next;
            const double Pause=ContactHold(Action);
            const double End=std::min(Cut.Duration-Beat,Pause*2.1+.043);
            const double T=Elapsed-Beat;
            if (Pause<=0. || T<0. || T>=End) return Elapsed;
            if (Action<=Light4)
            {
                const double Tail=1.-T/End;
                return Elapsed-float(.9*std::min(T,Age)*Tail*Tail);
            }
            if (Stamp!=Confirmed)
            {
                Stamp=Confirmed;
                Floor=std::clamp(double(Previous),Beat,double(Elapsed));
            }
            const double U=std::clamp((T-Pause)/(End-Pause),0.,1.);
            return float(Floor+(Elapsed-Floor)*(U*U*(3.-2.*U)));
        }
    };

    // Slash and Contact arrive in order on the same reliable channel.
    // A heavy miss has no Contact. A single swing can hit two enemies.
    // Spells also send a heavy-styled Contact but have no sword Slash.
    struct HeavySwing
    {
        double Released=-1.;
        constexpr bool Observe(int Kind,int Style,double Now)
        {
            using namespace BladeRules;
            if (Kind==Slash) Released=Style==Heavy?Now:-1.;
            if (Kind!=Contact) return false;
            const bool Land=Style==Heavy && Released>=0. && Now>=Released && Now-Released<.14;
            Released=-1.;
            return Land;
        }
    };
}
