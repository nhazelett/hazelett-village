#pragma once

#include "BladeRules.h"

// Presentation only. All decisions and timers still belong to the host.
namespace SwordFeedback
{
    // A lunge can hit on the very same host tick as a slam. Both
    // effects still play, but give the camera a single direction.
    constexpr bool FollowBlade(int Move,double Hit,int Response,double Answer)
    {
        return Hit>Answer || (Move==BladeRules::Heavy && Response==BladeRules::Bruise &&
            Hit>=0. && Answer-Hit<BladeRules::SlamHold);
    }

    // Presentation beats measured from the host's roll start. The
    // travel curve, protection and counter window have their own clocks.
    struct RollPose
    {
        double Push,Brace,Fold,Plant,Turn,Enter,Exit;
    };
    constexpr RollPose Shoulder(double Time)
    {
        const auto Ease=[Time](double A,double B)
        {
            const double T=std::clamp((Time-A)/(B-A),0.,1.);
            return T*T*(3.-2.*T);
        };
        return {
            Ease(.0,.066)*(1.-Ease(.087,.169)),
            Ease(.095,.205)*(1.-Ease(.237,.344)),
            Ease(.0,.117)*(1.-Ease(.382,.556)),
            Ease(.293,.417)*(1.-Ease(.441,.572)),
            Ease(.030,.521),
            1.-Ease(.0,.164),Ease(.283,.544)
        };
    }

    struct Framing
    {
        double Length,Side,Up;
    };

    constexpr Framing Lens(double Near,double Elder,double Air,double Shoulder=1.,double Duck=0.)
    {
        return {435.+247.*Near+281.*Elder+105.*Duck+(354.-175.*Near-118.*Elder)*Air,
            94.*Near+(134.*Shoulder-94.)*Elder,52.-6.*Near+102.*Elder+59.*Duck+(215.-30.*Near-114.*Elder)*Air};
    }

    constexpr double AirView(int Act,double T,int From=BladeRules::Ready)
    {
        auto Phase=[](double X)
        {
            X=std::clamp(X,0.,1.);
            return X*X*(3.-2.*X);
        };
        if (Act==BladeRules::Heavy && From==BladeRules::Leap)
            return (.11+1.28*Phase((T+.029)/.334))*(1.-Phase((T-.391)/.30));
        if (Act==BladeRules::Light1 && From==BladeRules::Heavy)
            return .19*Phase((T-.048)/.14)*(1.-Phase((T-.232)/.167));
        if (Act==BladeRules::Heavy)
            return Phase((T+.01)/.361)*(1.-Phase((T-.401)/.381));
        if (Act==BladeRules::Leap)
            return Phase((T-.097)/.469)*(1.-Phase((T-.755)/.423));
        return 0.;
    }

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
            if (!Swing(Action) || Confirmed<Start || Age<0. || Age>=(Action==Heavy?1.:.245)) return Elapsed;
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
            if (Action==Heavy)
            {
                // A confirmed blow can be held when already in contact,
                // never by rewinding a delayed guest. Keep the first few
                // frames out of the hold at full speed for a rising link.
                if (T<=Pause) return float(Floor);
                const double Back=std::max(0.,Beat+Pause-Floor);
                const double U=std::clamp((T-Pause-.12)/(End-Pause-.12),0.,1.);
                return float(Elapsed-Back*(1.-U*U*(3.-2.*U)));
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
