#pragma once
#include <algorithm>
#include <cmath>

// The host runs these rules. Timings and centimetres correspond to moveset,
// combos, feel and critters in the original project. No magic or other species.
namespace BladeRules
{
    enum Input : unsigned char { Press=1,Release,Raise,Lower,Roll,Focus,Next,Help,StopHelp,GetUp,CancelUp,Cancel };
    enum Action : unsigned char {
        Ready,Light1,Light2,Light3,Light4,Thrust,Heavy,Dash,Leap,Riposte,ReturnCut,Guard,Dodge
    };
    struct Move
    {
        const char* Id;
        int Damage,Range,Arc,Cost,Targets;
        double Duration,Step,First,Second=-1,Third=-1;
        constexpr double Contact(int N) const { return N==0?First:N==1?Second:N==2?Third:-1.; }
    };
    constexpr Move Moves[]={
        {"ready",0,0,0,0,0,0,0,-1},
        {"light_1",10,220,110,5,1,.38,38,.16},
        {"light_2",10,220,110,5,1,.37,43,.14},
        {"light_3",12,240,70,5,1,.43,56,.18},
        {"light_4",14,260,360,5,2,.60,52,.28},
        {"pause_thrust",16,320,40,5,1,.68,155,.20},
        {"heavy",24,280,150,12,2,1.07,55,.42},
        {"dash_cut",12,260,90,5,1,.55,250,.12},
        {"spinning_leap",10,260,360,12,2,1.42,380,.42,.60,.78},
        {"riposte",20,240,60,0,1,.72,115,.10,.26},
        {"dodge_counter",16,260,100,0,1,.58,150,.14},
        {"guard",0,0,0,0,0,0,0,-1},
        {"roll",0,0,0,18,0,.60,360,-1},
    };
    constexpr bool Swing(int Act) { return Act>=Light1 && Act<=ReturnCut; }
    constexpr double Hold=.25, Buffer=.35, Parry=.20, Stagger=1.40, Counter=.8;
    constexpr double RefillDelay=.8, Refill=30., RollSafe=.4, RollCooldown=.56;
    constexpr double HelpTime=2., RespawnTime=1.5, HelpReach=250.;
    constexpr int Health=100, Strength=100, BlockCost=6, HelpHealth=50;
    constexpr int PackSize=2, ThornHealth=35;
    constexpr double Reset=70., Regrow=190., Notice=1700., Leash=2010., SafeEnd=-4370.;
    constexpr bool Vitals(double Life,double Energy,bool Wood)
    {
        return Life>=0 && Life<=Health && static_cast<int>(Life)==Life &&
            (Wood || Life>0) && Energy>=0 && Energy<=Strength;
    }
    constexpr Action Select(int Last,double Pause,bool Holding,bool Sprint,int Response)
    {
        if (Response==Riposte || Response==ReturnCut) return Action(Response);
        if (Sprint) return Holding?Leap:Dash;
        if (Holding) return Heavy;
        if (Last==Light2 && Pause>=.25 && Pause<=.9) return Thrust;
        return Last>=Light1 && Last<Light4 && Pause<=.35 ? Action(Last+1) : Light1;
    }
    constexpr bool Within(const Move& Attack,double Distance,double Angle)
    {
        return Attack.Damage && Distance>=0 && Distance<=Attack.Range &&
            Angle>=-Attack.Arc*.5 && Angle<=Attack.Arc*.5;
    }
    enum Outcome : unsigned char { Miss, Hit, Deflected, Blocked, Evaded };
    // Judge against the scheduled impact. A long server frame can include
    // the whole end of a parry without changing when either action started.
    constexpr bool OnBeat(double Impact,double Until,double Length)
    {
        return Until>0 && Impact<=Until && Impact>=Until-Length;
    }
    constexpr Outcome Resolve(bool InRange,bool Spin,bool Safe,bool Timed,bool Held,double Energy)
    {
        if (!InRange) return Miss;
        if (Safe) return Evaded;
        if (!Spin && Timed) return Deflected;
        if (!Spin && Held && Energy>=BlockCost) return Blocked;
        return Hit;
    }
    struct Strike
    {
        double Warning,Active,Impact,Rest,Reach,Lunge;
        int Damage;
        constexpr double Contact() const { return Warning+Active*Impact; }
        constexpr double Length() const { return Warning+Active+Rest; }
    };
    constexpr Strike Lunge{.48,.28,.58,.56,140,135,10};
    constexpr Strike Spin{.72,.31,.55,.76,205,0,19};
    enum Step : unsigned char { Nest, Chase, Tell, Attack, Hop, Stunned, Retreat, Gone };
    enum Effect : unsigned char { Slash, Contact, Warn, Scratch, Catch, Ring, Scatter, Bruise, Mend, Skip, Turn };
}
