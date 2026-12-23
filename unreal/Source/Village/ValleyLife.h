#pragma once
#include "ValleyPaths.h"

// Wildlife is scenery. The saved host clock and immutable habitats determine
// the same positions on each machine, including late arrivals. No AI pawns,
// collision, damage, loot, claim, streaming trigger or new save requirement.
namespace ValeLife
{
using Vale::XY;
constexpr double Pi=3.14159265358979323846;
enum Group { Deer, Stag, Hare, Sheep, Cow, Hen, Ducks };
enum class Kind { Doe, Hart, Hare, Ewe, Lamb, Cow, Calf, Duck, Hen, Chick, Count };
enum Pose { Idle, Walk, Feed, Look, Motions };

struct Home
{
    XY Center;
    Group Type;
    constexpr int Count() const
    {
        return Type==Sheep || Type==Hen?4:Type==Ducks?3:2;
    }
    constexpr Kind Animal(int Member) const
    {
        switch(Type)
        {
        case Stag: return Member?Kind::Doe:Kind::Hart;
        case Hare: return Kind::Hare;
        case Sheep: return Member<2?Kind::Ewe:Kind::Lamb;
        case Cow: return Member?Kind::Calf:Kind::Cow;
        case Hen: return Member?Kind::Chick:Kind::Hen;
        case Ducks: return Kind::Duck;
        default: return Kind::Doe;
        }
    }
    constexpr double Reach() const
    {
        return Type==Hen?2.7:Type==Hare?2.55:Type==Ducks?3.16:5.36;
    }
    double Seed() const
    {
        return std::abs(Center.X*7.7+Center.Y*3.17);
    }
};

constexpr Home Homes[]={
    {{23,78},Sheep}, {{20,127},Hare}, {{23,164},Cow}, {{73,283},Deer}, {{83,375},Hare},
    {{169,408},Deer}, {{282,477},Stag}, {{328,313},Hen}, {{313,216},Cow}, {{278,106},Stag},
    {{246,24},Hare}, {{169,-3},Deer}, {{-34,254},Hare}, {{-127,274},Deer}, {{-138,93},Cow},
    {{-89,60},Hare}, {{-75,-35},Sheep}, {{0,-136},Stag}, {{18,-238},Hen}, {{-2,-334},Deer},
    {{-112,-242},Hare}, {{-240,-135},Stag}, {{-362,-303},Cow}, {{-378,-468},Hare}, {{-304,-575},Deer},
    {{-131,-689},Stag}, {{146,-618},Sheep}, {{75,-438},Hare}, {{276,-466},Stag}, {{254,-359},Hare},
    {{334,-253},Deer}, {{463,-278},Sheep}, {{512,-222},Hare}, {{624,12},Deer}, {{580,181},Stag},
    {{511,656},Deer}, {{265,718},Sheep}, {{88,682},Cow}, {{-75,686},Stag}, {{-254,670},Hare},
    {{-396,564},Deer}, {{-364,387},Hare}, {{-496,401},Stag}, {{-566,182},Cow}, {{-597,-35},Sheep},
    {{-541,-220},Hare}, {{-466,-345},Deer}, {{-505,-611},Stag}, {{-667,-370},Hare}, {{-737,-96},Cow},
    {{-732,62},Deer}, {{-721,254},Stag}, {{-614,527},Hare}, {{-653,702},Sheep}, {{96,-17},Hen},
    {{-127,-448},Deer}, {{296,-389},Ducks}, {{581,-134},Ducks}, {{-446,564},Ducks}, {{-302,-390},Ducks},
    {{-569,-211},Ducks}, {{32,196},Ducks}, {{310,285},Ducks}, {{-176,260},Ducks}, {{-707,180},Ducks},
    {{653,207},Deer}, {{754,252},Hare}, {{742,27},Sheep}, {{733,115},Stag}, {{569,-638},Hare},
    {{537,-352},Stag}, {{347,-622},Deer}, {{508,-665},Hare}, {{-446,-702},Stag}, {{-523,-733},Deer},
    {{-564,756},Hare}, {{-777,88},Deer}, {{673,-388},Hare},
};

inline bool Clearing(XY P,bool Small=false)
{
    for(const auto& H:Homes)
    {
        if(H.Type==Ducks || (Small && H.Type!=Hare && H.Type!=Hen))continue;
        if((P-H.Center).Sq()<Vale::Square(H.Reach()+(Small?.55:2.85)))return true;
    }
    return false;
}

struct Frame
{
    XY Point;
    double Z;
    double Facing;
    Kind Skin;
    double Scale;
    Pose Action;
    double Rest,Phase,Amount;
};

struct Stride { double Speed,Length; };
// Ground speeds measured from the source foot contacts. Birds are animated
// locally and a paddling duck glides continuously between feeding pauses.
constexpr Stride Gaits[]={{.531,1.333},{.64,1.333},{.821,.667},{.916,.667},{.599,.667},
    {1.81,.667},{1.086,.667},{.478,1.21},{.558,.667},{.24,.667}};

inline Frame At(const Home& H,int Member,double Seconds)
{
    const double Seed=H.Seed()+Member*113.7;
    const auto Animal=H.Animal(Member);
    const auto& G=Gaits[static_cast<int>(Animal)];
    const bool Pond=H.Type==Ducks, Bird=H.Type==Hen, Rabbit=H.Type==Hare;
    const double Scale=(Pond && Member?(.76-.16*Member):1.)+.067*std::sin(37.03*Seed);
    const double Lane=H.Reach()*(1.-.794*Member/H.Count());
    const double Radius=Lane*.926;
    const double Length=Radius*Pi*.5;
    const double Pace=G.Speed*Scale*(.94+.065*std::sin(Seed));
    const double Ramp=Pond?.81:Rabbit?.17:.365;
    const int Strides=std::max(1,int(Length/(G.Length*Pace)+.5));
    const double Travel=Length/Pace+Ramp;
    const double Resting=Pond?3.9:Bird?5.1:Rabbit?6.8:9.4;
    const double Period=Travel+Resting+1.65*(1.+std::sin(Seed));
    const double Time=Seconds+Seed*2.82;
    const double Key=std::floor(Time/Period);
    const double T=Time-Period*Key;
    // Integrate a trapezoidal speed curve. At each stop both position and
    // velocity are continuous. No one slides during the grazing interval.
    const double S=T<Ramp?.5*T*T/Ramp:T<Travel-Ramp?T-Ramp*.5:
        Travel-Ramp-.5*Vale::Square(std::max(Travel-T,0.))/Ramp;
    const double U=Vale::Sat(S/(Travel-Ramp));
    const double V=Seed+Pi*.5*(std::fmod(Key,4.)+U);
    const double Wave=3.*V+.01*H.Seed();
    const double R=Radius*(1.+.054*std::sin(Wave));
    const double Twist=.162*Radius*std::cos(Wave);
    const XY N={std::cos(V),std::sin(V)};
    const XY P=H.Center+XY{N.X*R,N.Y*R*.87};
    const XY Tangent=N*Twist+N.Turn()*R;
    const double Yaw=std::atan2(Tangent.Y*.87,Tangent.X);
    const double Bed=Pond?Vale::Land().Sample(P,&Vale::Vertex::WaterZ):Vale::Ground(P);
    const double Height=Bed+(Pond?-.156*Scale+.012*std::sin(3.*Time):-.012*Scale);
    const double Idling=Time*(1.+.125*std::cos(Seed));
    if (T<Travel)
        return {P,Height,Yaw,Animal,Scale,Walk,Idling,std::fmod(U*Strides,1.),
            Vale::Smooth(0.,Ramp,T)*Vale::Smooth(0.,Ramp,Travel-T)};
    const bool Raise=std::fmod(Key+Member,3.)<1.;
    const double Stop=T-Travel,Pause=Period-Travel;
    const double Blend=Vale::Smooth(.24,1.21,Stop)*Vale::Smooth(.31,1.16,Pause-Stop);
    const double Phase=Vale::Sat((Stop-.29)/(Pause-.61));
    const double Turn=(Pond?.19:Bird?.59:.34)*Blend*std::sin(Stop*.92+Seed);
    return {P,Height,Yaw+Turn,Animal,Scale,Raise?Look:Feed,Idling,Phase,Blend};
}

constexpr double Day=600.;
struct Light
{
    double Phase,Night,Dusk;
};
constexpr double Dawn=46.;
// Goes up by one at every sunrise.
inline int Morning(double Seconds) { return int(std::floor((Seconds+Dawn)/Day)); }
inline Light Sky(double Seconds)
{
    // Like Hazelett's first sky, five minutes apiece with soft dawn and
    // dusk. Leave the opening's own timed light cues completely independent.
    const double Phase=std::fmod(Seconds+Dawn,Day)/Day;
    const double Sun=std::sin(2.*Pi*Phase);
    return {Phase,Vale::Smooth(.34,-.34,Sun),1.-Vale::Smooth(.035,.61,std::abs(Sun))};
}
}
