#pragma once
#include <algorithm>
#include <array>
#include <cmath>
#include "DeepWood.h"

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
    constexpr Move OriginalCuts[]={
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
    // The original move sheet fixes costs, arcs, reach and damage. The
    // performance clock also drives the hit, so a flourish never generates
    // a second, invisible strike at the old time.
    constexpr double GroundBPM=146., AirBPM=353., OpeningContact=.066;
    constexpr double GroundBeat=60./GroundBPM, AirBeat=60./AirBPM;
    constexpr auto Moves=[]()
    {
        std::array<Move,Dodge+1> Sheet{};
        for (int I=Ready;I<=Dodge;++I) Sheet[I]=OriginalCuts[I];
        Sheet[Light1].First=OpeningContact;
        Sheet[Light1].Duration=.425;
        Sheet[Light2].First=.092;
        Sheet[Light2].Duration=.405;
        Sheet[Light3].First=.138;
        Sheet[Leap].Second=Sheet[Leap].First+AirBeat;
        Sheet[Leap].Third=Sheet[Leap].First+2.*AirBeat;
        return Sheet;
    }();
    constexpr bool Swing(int Act) { return Act>=Light1 && Act<=ReturnCut; }
    // The full animation still plays when the player makes no follow-up.
    // Keep each last strike and its follow-through before linking to the next.
    constexpr double LastContact(int Act)
    {
        const auto& M=Moves[Act];
        return M.Third>0?M.Third:M.Second>0?M.Second:M.First;
    }
    constexpr double Link(int Act)
    {
        switch (Act)
        {
        case Light1: case Light2: case Light3:
            return GroundBeat+Moves[Act].First-Moves[Act+1].First;
        case Light4: return .402;
        case Thrust: return .331;
        case Heavy: return .568;
        case Dash: return .238;
        case Leap: return 1.005;
        case Riposte: return .392;
        case ReturnCut: return .266;
        default: return Moves[Act].Duration;
        }
    }
    constexpr double LightCancel=0.,HeavyCancel=.067,DefenseBuffer=.14;
    constexpr double LightStop=.033,HeavyStop=.10,ParryStop=.14;
    constexpr double Defense(int Act)
    {
        if (Act==Leap) return .927; // Plant both feet after the third revolution.
        if (!Swing(Act)) return Moves[Act].Duration;
        return LastContact(Act)+((Act==Heavy || Act==Riposte)?HeavyCancel:LightCancel);
    }
    constexpr double ContactHold(int Act)
    {
        // A long hold in the middle of a B-twist changes its apparent speed.
        return Act==Leap ? 0. : Act==Heavy ? HeavyStop*.5 : Act==Light4 ? .067 : LightStop;
    }
    constexpr double ReleaseStep(int Act)
    {
        return Act==Leap?.82:Act==Heavy?.23:Moves[Act].First;
    }
    // Shared visual trajectory. An already committed lunge can meet an
    // airborne swordsman at the right height without changing damage rules.
    inline double Elevation(int Act,double Elapsed)
    {
        if (Act==Heavy)
        {
            const double Up=std::clamp((Elapsed-.084)/.193,0.,1.);
            const double Drop=std::clamp((Elapsed-.287)/.133,0.,1.);
            return 112.*(Up*(2.-Up)-std::pow(Drop,2.45));
        }
        if (Act!=Leap) return 0.;
        const double U=std::clamp((Elapsed-.176)/.748,0.,1.);
        return 107.*4.*U*(1.-U);
    }
    constexpr double Hold=.25, Buffer=.35, Parry=.20, Stagger=1.40, Counter=.8;
    // Protect the tuck, travel and landing. The final recovery frames are exposed.
    constexpr double RefillDelay=.8, Refill=30., RollSafe=.55, RollCooldown=.56;
    constexpr double PerfectRoll=.4;
    constexpr double HelpTime=2., RespawnTime=1.5, HelpReach=250.;
    constexpr int Health=100, Strength=100, BlockCost=6, HelpHealth=50;
    // The glade by the path holds two nests. The rest belong to the deep wood.
    constexpr int GladeSize=2, PackSize=GladeSize+DeepWood::Crowd, ThornHealth=35;
    constexpr double Reset=70., Regrow=190., Notice=1700., Leash=2010., SafeEnd=-4370.;
    constexpr bool Vitals(double Life,double Energy,bool Wood,int MaxEnergy=Strength,int MaxLife=Health)
    {
        return Life>=0 && Life<=MaxLife && static_cast<int>(Life)==Life &&
            (Wood || Life>0) && Energy>=0 && Energy<=MaxEnergy;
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
    constexpr bool InRoll(double Impact,double NextRoll,double Window=RollSafe)
    {
        const double Start=NextRoll-RollCooldown;
        return NextRoll>0 && Impact>=Start && Impact<=Start+Window;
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
    // The Old Stump is slower than a Thornling and hits much harder. The
    // colours mean the same thing: gold is blocked, red is rolled through.
    constexpr Strike StumpStomp{.80,.34,.60,.90,200,150,14};
    constexpr Strike StumpSweep{1.05,.36,.55,1.10,270,0,22};
    constexpr int StumpHealth=200, StumpFinish=60, StumpHeart=5;
    constexpr double StumpNotice=900., StumpReach=760.;
    // Its entrance: the ground stirs, it climbs out, it stands and is named.
    constexpr double RiseUp=1.5, RiseStand=3.3, RiseTime=5.3, RiseNear=2100.;
    // A Mossback gores up close and charges from across a clearing. A Wisp
    // hangs back, darts in, and flares when someone crowds it.
    constexpr Strike MossGore{.62,.30,.58,.80,215,150,16};
    constexpr Strike MossCharge{.95,.75,.75,1.05,165,1150,24};
    constexpr Strike WispDart{.46,.34,.60,.42,135,430,8};
    constexpr Strike WispFlare{.80,.30,.50,.70,225,0,15};
    constexpr int MossHealth=140, WispHealth=22;
    constexpr double DeepNotice=1080., DeepLeash=1750.;
    constexpr double KeenGain=1.2, KeenSeconds=1200.;
    // Local display only. The replicated clock trails the host and the
    // answer must travel back. Never accept a timestamp from the guest.
    constexpr double ResponseLead(double PingMs)
    {
        return std::clamp(PingMs*.001,0.,.140);
    }
    constexpr double Accent(bool Red) { return Red?.24:.146; }
    constexpr bool Accented(bool Red,double Remaining)
    {
        return Remaining>0 && Remaining<=Accent(Red);
    }
    enum Step : unsigned char { Nest, Chase, Tell, Attack, Hop, Stunned, Retreat, Gone, Rise };
    enum Effect : unsigned char { Slash, Contact, Warn, Scratch, Catch, Ring, Scatter, Bruise, Mend, Skip, Turn };
}
