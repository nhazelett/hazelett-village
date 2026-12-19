#include "SwordMotion.h"
#include "Thorns.h"

namespace
{
using namespace BladeRules;

// Guard leads with the left foot. The point clears the outside of the
// right knee when lowered. The elbow lifts before the weight goes forward.
const FSwordLine TrailLine={{-36,8,90},{-137,-29,-9},{11,15,3},{-2,-1,3},{-13,9,16},{34,24,105},69};
const FSwordLine ReadyLine={{-34,18,108},{-23,59,6},{24,32,12},{-3,2,10},{-32,23,18},{22,46,123},27};
const FSwordLine GatherLine={{-50,-12,106},{-111,-37,-20},{32,59,28},{-7,-8,22},{-28,22,24},{19,50,135},26};
const FSwordLine Wall={{-37,10,119},{-141,59,-16},{30,45,23},{4,6,20},{-43,30,20},{13,59,132},8,-9};
const FSwordLine Armed={{-39,1,144},{5,-18,-4},{31,50,15},{-3,-7,19},{-43,30,20},{50,29,120},81,12};

struct FMark
{
    double At;
    FSwordLine Line;
};

FSwordLine Mix(const FSwordLine& A,const FSwordLine& B,double U)
{
    return {FMath::Lerp(A.Hilt,B.Hilt,U),FMath::Lerp(A.Edge,B.Edge,U),FMath::Lerp(A.Spine,B.Spine,U),
            FMath::Lerp(A.Load,B.Load,U),FMath::Lerp(A.Base,B.Base,U),FMath::Lerp(A.Guard,B.Guard,U),
            FMath::Lerp(A.Face,B.Face,U),FMath::Lerp(A.Pitch,B.Pitch,U)};
}

// Shape-preserving cubic. Match velocity on either side of a key and stop
// only at a reversal. A cut passes through its contact without easing to rest.
template<int N>
FSwordLine Trace(const FMark (&Keys)[N],double T)
{
    if (T<=Keys[0].At) return Keys[0].Line;
    int J=1;
    while (J<N && Keys[J].At<T) ++J;
    if (J==N) return Keys[N-1].Line;
    const FMark& A=Keys[FMath::Max(J-2,0)];
    const FMark& B=Keys[J-1];
    const FMark& C=Keys[J];
    const FMark& D=Keys[FMath::Min(J+1,N-1)];
    const double Span=C.At-B.At,U=(T-B.At)/Span;
    const auto Speed=[](double X,double Y) { return X*Y>0.?2.*X*Y/(X+Y):0.; };
    const auto Spline=[&](double W,double X,double Y,double Z)
    {
        const double S=Y-X;
        const double P=Speed(S,(X-W)*Span/FMath::Max(.001,B.At-A.At));
        const double Q=Speed(S,(Z-Y)*Span/FMath::Max(.001,D.At-C.At));
        return FMath::CubicInterp(X,P,Y,Q,U);
    };
    const auto Curve=[&](FVector FSwordLine::* Field)
    {
        const auto P=A.Line.*Field,Q=B.Line.*Field,R=C.Line.*Field,S=D.Line.*Field;
        return FVector(Spline(P.X,Q.X,R.X,S.X),Spline(P.Y,Q.Y,R.Y,S.Y),Spline(P.Z,Q.Z,R.Z,S.Z));
    };
    return {Curve(&FSwordLine::Hilt),Curve(&FSwordLine::Edge),Curve(&FSwordLine::Spine),
            Curve(&FSwordLine::Load),Curve(&FSwordLine::Base),Curve(&FSwordLine::Guard),
            Spline(A.Line.Face,B.Line.Face,C.Line.Face,D.Line.Face),
            Spline(A.Line.Pitch,B.Line.Pitch,C.Line.Pitch,D.Line.Pitch)};
}

// The shield clears the follow-through on the first cut. Coil on that
// same shoulder, cut back up, then use the high exit to power the chop.
const FMark SlashRight[]={
    {0,ReadyLine},
    {.021,{{-52,15,119},{-85,4,0},{-8,25,14},{-5,-4,12},{-20,13,22},{26,34,117},59}},
    {.043,{{-46,47,117},{-55,-1,18},{-26,-6,16},{-6,3,13},{4,10,23},{35,11,119},82}},
    {OpeningContact,{{-4,79,107},{1,-8,74},{-37,-42,19},{-4,8,14},{20,-10,23},{39,-13,110},114}},
    {.102,{{37,54,103},{68,-19,85},{-39,-74,25},{2,8,17},{26,-25,23},{31,-36,107},136}},
    {.156,{{40,36,98},{112,-28,69},{-36,-82,24},{5,6,16},{26,-25,23},{15,-46,101},151}},
    {.252,{{32,42,97},{79,-34,69},{-32,-58,17},{3,3,12},{24,-22,22},{30,-27,112},124}},
    {.329,{{15,49,104},{42,-23,42},{-19,-38,13},{0,1,10},{19,-19,22},{42,0,111},82}},
    {.425,{{23,41,97},{68,-36,40},{-30,-52,16},{5,-3,13},{24,-18,23},{31,-17,115},117}}
};
const FMark Backhand[]={
    {0,{{26,40,95},{78,-35,46},{-33,-60,18},{5,-3,15},{25,-21,24},{32,-27,110},127}},
    {.043,{{28,49,91},{79,-42,44},{-4,-46,25},{6,5,22},{19,0,25},{36,-25,117},123}},
    {.092,{{-7,78,103},{3,-8,41},{21,-14,19},{2,8,16},{-4,23,24},{42,4,109},84}},
    {.134,{{-48,47,142},{-61,25,60},{39,29,8},{-4,6,9},{-24,25,23},{29,40,110},43}},
    {.205,{{-47,1,166},{-112,46,27},{40,69,-6},{-7,-1,11},{-27,23,23},{16,48,123},22}},
    {.303,{{-42,-5,155},{-95,36,12},{31,55,-3},{-5,-3,10},{-24,20,22},{21,43,121},25}},
    {.405,{{-39,6,149},{-76,57,6},{31,48,0},{-5,-3,12},{-23,18,23},{21,42,119},35}}
};
const FMark Chop[]={
    {0,{{-39,6,149},{-76,57,6},{31,48,0},{-5,-3,12},{-23,18,23},{21,42,119},35}},
    {.058,{{-17,9,191},{-6,139,7},{7,25,-16},{-3,0,7},{1,13,24},{38,26,124},58}},
    {.105,{{-11,52,174},{-3,70,8},{-25,-16,9},{-2,8,15},{26,-7,23},{44,1,123},91}},
    {.138,{{-6,80,125},{-1,-18,3},{-38,-41,33},{-4,10,24},{35,-30,22},{34,-23,114},120}},
    {.184,{{-2,75,104},{8,-54,-4},{-42,-62,46},{-5,12,30},{37,-35,22},{31,-41,123},139}},
    {.251,{{1,70,104},{14,-47,-6},{-39,-56,40},{-6,7,27},{35,-33,23},{36,-33,122},123}},
    {.334,{{-19,54,107},{-9,-29,-6},{-21,-19,20},{-3,3,14},{25,-24,22},{44,5,117},76}},
    {.43,ReadyLine}
};
const FMark Wheel[]={
    {0,{{-5,64,102},{6,-42,-6},{-35,-49,36},{-4,5,24},{33,-29,24},{36,-28,122},123}},
    {.075,{{-26,31,114},{-14,-16,14},{-15,-13,26},{-4,-8,26},{7,-19,23},{30,22,117},62}},
    {.156,{{-45,7,134},{-45,6,41},{9,38,10},{3,1,12},{-17,7,19},{10,44,131},21}},
    {.22,{{-59,11,124},{-89,6,73},{-8,15,15},{-5,2,17},{-10,21,22},{22,36,120},47}},
    {.28,{{-17,79,111},{-3,-9,91},{-42,-37,22},{-5,10,22},{27,-18,24},{41,-14,118},116}},
    {.337,{{46,45,99},{81,-16,107},{-61,-96,33},{0,10,32},{34,-31,26},{13,-42,112},157}},
    {.419,{{39,29,91},{117,-30,68},{-42,-75,29},{4,5,28},{34,-31,26},{19,-36,112},144}},
    {.493,{{1,49,103},{29,-25,35},{-25,-28,17},{2,2,16},{22,-25,24},{44,-3,119},98}},
    {.60,ReadyLine}
};

const FMark Skewer[]={
    {0,ReadyLine},
    {.094,{{-41,8,105},{-4,18,-5},{37,56,15},{-6,-12,22},{-30,33,24},{23,48,130},24}},
    {.149,{{-29,41,108},{-1,7,0},{-11,12,22},{-3,1,20},{2,14,25},{34,27,115},62}},
    {.20,{{-2,108,109},{2,-7,11},{-47,-62,37},{-6,17,30},{46,-40,18},{30,-31,117},135}},
    {.246,{{-1,111,107},{2,-8,10},{-52,-69,41},{-6,20,33},{47,-41,18},{23,-44,125},152}},
    {.36,{{-6,85,115},{4,-11,7},{-43,-54,26},{-4,10,21},{39,-32,22},{34,-28,119},127}},
    {.51,{{-40,19,105},{-9,14,9},{8,20,12},{0,-1,13},{2,-15,23},{31,32,111},52}},
    {.597,{{-41,10,109},{-18,32,4},{18,28,10},{-3,0,11},{-19,15,21},{27,44,117},34}},
    {.68,ReadyLine}
};

// Lift from the back heel, draw a high arc, accelerate into the landing.
// The rising part and the leap are anticipation, there is only one hit.
const FMark Breaker[]={
    {0,GatherLine},
    {.055,{{-41,15,98},{-62,-54,33},{23,42,34},{-7,-5,27},{-28,23,24},{30,36,137},54}},
    {.133,{{-5,68,150},{-9,2,10},{-32,-27,4},{-4,7,6},{28,-18,21},{45,-2,123},85}},
    {.21,{{-8,30,186},{0,96,13},{-27,-51,-17},{-3,4,5},{31,-28,19},{36,-32,111},120}},
    {.288,{{-30,-10,187},{-24,126,0},{15,23,-22},{-6,-3,6},{17,-21,25},{23,34,111},49}},
    {.349,{{-33,-13,183},{-34,151,-19},{24,51,-24},{-7,-6,10},{3,16,27},{12,40,132},20}},
    {.393,{{-23,49,175},{-19,73,-22},{-14,4,9},{-4,5,13},{20,-20,30},{44,11,125},59}},
    {.42,{{-4,89,122},{4,-29,-28},{-41,-46,38},{-6,11,30},{36,-33,29},{36,-26,127},119}},
    {.472,{{12,74,106},{29,-56,-35},{-48,-68,54},{-6,15,35},{40,-35,29},{33,-41,134},137}},
    {.595,{{17,68,105},{36,-54,-29},{-45,-64,52},{-6,14,33},{40,-35,29},{31,-38,135},138}},
    {.765,{{13,57,100},{43,-39,-26},{-34,-47,31},{-2,7,24},{35,-31,27},{41,-17,118},115}},
    {.91,{{-23,44,104},{-16,-28,5},{-7,-8,16},{-2,2,13},{18,-11,24},{39,16,111},74}},
    {1.07,ReadyLine}
};
const FMark Rush[]={
    {0,ReadyLine},
    {.049,{{-52,-22,108},{-127,-10,32},{-3,31,38},{-8,0,25},{-33,34,22},{23,51,124},47}},
    {.09,{{-58,28,100},{-66,-10,53},{-31,-4,38},{-6,8,22},{-3,15,24},{40,17,115},80}},
    {.12,{{-8,88,106},{8,-7,74},{-51,-57,33},{-6,12,27},{37,-33,24},{29,-34,113},133}},
    {.176,{{42,47,96},{93,-17,99},{-63,-108,41},{-2,15,32},{43,-42,26},{-2,-47,123},171}},
    {.285,{{37,40,96},{108,-29,77},{-41,-79,28},{2,6,22},{37,-34,24},{19,-40,119},142}},
    {.412,{{-8,47,109},{17,-16,37},{-15,-18,16},{0,0,11},{18,-10,23},{42,14,118},78}},
    {.55,ReadyLine}
};

const FMark Butterfly[]={
    {0,GatherLine},
    {.108,{{-55,-6,100},{-108,-33,-8},{12,39,37},{-5,-5,28},{-32,26,24},{22,52,131},41}},
    {.186,{{-45,28,109},{-37,-28,18},{-35,-12,31},{-8,7,19},{19,-34,23},{34,5,129},83}},
    {.267,{{-21,56,103},{-19,-18,25},{-43,-54,22},{-4,7,8},{38,-38,20},{35,-21,115},113}},
    {.337,{{-18,58,122},{-37,6,35},{-21,-30,13},{0,2,6},{19,-35,15},{35,15,111},76}},
    {.429,{{-10,67,136},{-17,13,51},{-11,-19,8},{0,2,5},{14,-15,11},{30,23,116},76}},
    {.68,{{-10,67,136},{-17,13,51},{-11,-19,8},{0,2,5},{-9,14,11},{30,23,116},76}},
    {.785,{{-12,65,132},{-19,8,39},{-14,-20,11},{0,2,6},{-17,27,14},{32,24,114},71}},
    {.869,{{-35,46,114},{-45,-13,24},{-25,-31,27},{-6,7,14},{24,-28,21},{36,10,119},85}},
    {.924,{{-50,25,100},{-83,-29,10},{-29,-33,44},{-7,11,33},{39,-38,24},{38,-28,139},112}},
    {1.001,{{-55,11,92},{-112,-30,9},{-22,-21,47},{-7,10,36},{39,-38,24},{38,-21,134},108}},
    {1.151,{{-49,13,98},{-95,-21,-3},{-6,1,24},{-3,3,20},{33,-31,24},{39,16,124},68}},
    {1.42,ReadyLine}
};
const FMark Reprise[]={
    {0,Armed},
    {.048,{{-36,1,144},{6,-14,4},{37,62,14},{1,-5,18},{-28,25,24},{29,45,133},35}},
    {.10,{{-40,-9,146},{13,-21,-6},{32,54,31},{5,11,22},{-32,39,22},{-1,88,122},-7}},
    {.143,{{-36,-6,143},{15,-19,1},{24,47,22},{3,7,21},{-29,38,22},{2,76,127},-2}},
    {.197,{{-28,8,131},{11,-19,-6},{-6,23,16},{-3,-5,18},{10,20,23},{27,42,124},45}},
    {.26,{{-3,108,113},{1,-8,1},{-53,-65,32},{-5,15,28},{45,-39,19},{27,-33,123},142}},
    {.321,{{-2,109,107},{2,-11,0},{-51,-69,39},{-6,18,30},{45,-39,19},{21,-41,126},150}},
    {.46,{{-15,74,121},{2,-7,6},{-38,-44,23},{-2,8,17},{39,-29,21},{38,-18,118},116}},
    {.59,{{-26,22,126},{5,-14,6},{13,24,10},{2,0,11},{2,-10,23},{27,33,116},54}},
    {.72,ReadyLine}
};
const FMark Slider[]={
    {0,ReadyLine},
    {.057,{{-53,-19,97},{-121,-37,-9},{19,49,39},{-7,1,32},{-21,33,25},{16,51,132},29}},
    {.096,{{-49,34,84},{-64,-36,25},{-24,3,41},{-7,9,34},{18,3,27},{41,14,117},78}},
    {.14,{{-11,89,101},{-5,-12,32},{-49,-49,32},{-6,18,29},{42,-36,20},{32,-27,120},126}},
    {.201,{{30,57,153},{56,33,33},{-44,-72,10},{-2,5,13},{35,-29,20},{19,-42,104},148}},
    {.288,{{17,35,168},{74,49,28},{-32,-55,-5},{3,2,12},{30,-28,21},{22,-28,107},139}},
    {.42,{{-9,50,124},{12,11,14},{-15,-11,12},{0,3,11},{15,-11,22},{39,19,105},71}},
    {.58,ReadyLine}
};

// Catch on the bottom third, dip the shoulder and drive diagonally up
// through the lunge. Open the left side for a quick or delayed counter.
const FMark Deflect[]={
    {0,Wall},
    {.034,{{-39,-1,116},{-111,41,-12},{34,59,27},{-4,1,29},{-43,30,20},{-7,49,128},-16,-21}},
    {.068,{{-42,-9,124},{-64,26,0},{25,55,30},{-6,7,29},{-43,30,20},{5,80,143},8,11}},
    {.115,{{-40,-8,136},{-23,9,11},{4,17,16},{2,9,16},{-43,30,20},{52,64,158},47,31}},
    {.166,{{-32,14,144},{2,-11,8},{-11,-17,4},{9,0,13},{-43,30,20},{76,7,149},96,22}},
    {.228,{{-29,22,141},{15,-25,-2},{-7,-14,6},{9,-5,17},{-43,30,20},{59,-28,119},131,3}},
    {.326,{{-35,9,142},{10,-20,-11},{14,23,11},{2,-8,22},{-43,30,20},{55,2,107},109,5}},
    {.432,Armed},
    {.557,Armed},
    {.83,Wall}
};
// Let the blow fold the elbow first. Weight travels back into both bent
// legs, then the hips bring the rim back up. Neither foot slides on impact.
const FMark Brace[]={
    {0,Wall},
    {.037,{{-42,1,118},{-132,50,-21},{27,35,15},{-2,1,23},{-43,30,20},{8,42,139},5,-20}},
    {.087,{{-51,-12,108},{-103,21,-26},{12,17,3},{-9,-12,29},{-43,30,20},{6,31,137},18,-22}},
    {.155,{{-52,-19,103},{-94,6,-21},{9,15,19},{-10,-15,37},{-43,30,20},{8,33,126},16,-10}},
    {.23,{{-48,-12,109},{-113,22,-8},{19,31,28},{-5,-7,32},{-43,30,20},{11,46,130},10,-6}},
    {.349,{{-39,4,117},{-150,52,-8},{31,48,25},{3,7,23},{-43,30,20},{12,64,134},5,-10}},
    {.53,Wall}
};

double Ease(double A,double B,double T) { return FMath::SmoothStep(A,B,T); }
double Window(double A,double B,double C,double D,double T)
{
    return Ease(A,B,T)*(1.-Ease(C,D,T));
}
}

FSwordLine FSwordMotion::Sample(const FBladePose& Frame)
{
    using namespace BladeRules;
    const int Play=Frame.Move;
    const double T=Frame.Time;
    const double Dt=Frame.Now-Evaluated;
    Delta=FMath::Clamp(Dt,0.,.1);
    const bool Changed=Action!=Play || Started!=Frame.Start;
    First=Action<0 || Dt<0. || Dt>.28 || FVector::DistSquared(Frame.World.GetLocation(),Takeoff.GetLocation())>900.*900.;
    if (Changed || First)
    {
        Action=Play;
        Started=Frame.Start;
        Source=Last;
        Takeoff=Frame.World;
        Planted[0]=Feet[0]; Planted[1]=Feet[1];
    }
    Turn=Height=Bank=InAir=Tuck=0.;
    Lift=FVector::ZeroVector;
    if (First) AlertUntil=-10.;
    const bool Alert=Play!=Ready || Frame.Threat || Frame.Charging>.02;
    if (Alert) AlertUntil=Frame.Now+(Play!=Ready?2.45:1.18);
    const double Desired=Frame.Now<AlertUntil?1.:0.;
    Intent=First?Desired:FMath::FInterpConstantTo(Intent,Desired,Dt,Desired>0.?4.6:1.37);
    const double Set=Ease(0.,1.,Intent);
    const bool Braced=(Play==Ready || Play==Guard) && !Frame.Down && !Frame.Aid &&
        Frame.Charging<.08 && !(Frame.CatchAge<.64 && (Frame.Reaction==Ring || Frame.Reaction==Catch));
    Resting=First?double(Braced):FMath::FInterpConstantTo(Resting,double(Braced),Dt,Braced?5.6:10.);
    if (First) BreathPhase=FMath::Fmod(Frame.Now*1.76,4.*UE_DOUBLE_PI);
    else BreathPhase+=Dt*FMath::Lerp(1.76,2.34,Set);
    const double Beat=BreathPhase;
    const double Breath=FMath::Sin(Beat);
    FSwordLine Current=Mix(TrailLine,ReadyLine,Set);
    Current.Spine.Z-=Breath*1.15;
    Current.Spine.Y+=1.37*FMath::Sin(Beat*.5);
    Current.Load.X+=FMath::Sin(Beat*.5-1.)*(1.28+.6*Set);
    Current.Load.Z-=.71*Breath;
    Current.Hilt.Y+=1.2*FMath::Sin(Beat-.64);
    Current.Hilt.Z+=.9*FMath::Sin(Beat-.82);
    Current.Edge.Y+=FMath::Sin(Beat-.94)*(1.7+Set);
    Current.Guard.Z+=1.02*FMath::Sin(Beat-.47);
    Current.Face+=1.35*FMath::Sin(Beat+.39);

    // Follow the locomotion clip while walking. During a committed movement
    // the authoritative root step instead carries the keyed ground contacts.
    const double Weight=(Play==Ready || Play==Guard) && !Frame.Aid && !Frame.Down ?
        1.-Ease(25.,190.,Frame.Speed)*(1.-Frame.Charging):1.;
    Stand=First?Weight:FMath::FInterpConstantTo(Stand,Weight,Dt,Play==Ready?7.:15.);
    if (Play==Ready)
    {
        const double Sprint=Ease(188.,520.,Frame.Speed);
        const FSwordLine Low={{-36,10,94},{-138,-29,-5},{7,18,9},{-1,1,5},{-16,10,19},{36,24,108},64};
        const FSwordLine Run={{-42,-13,103},{-137,-32,-6},{8,27,19},{-1,1,7},{-22,14,22},{28,37,125},42};
        auto StepLine=Mix(Mix(Low,ReadyLine,Set*.86),Run,Sprint);
        Current=Mix(StepLine,Current,Stand);
        Current=Mix(Current,GatherLine,Ease(.08,1.,Frame.Charging));
    }
    if (Play==Guard)
    {
        Current=Wall;
        Current.Load.Z+=Breath*.86;
        Current.Hilt.Y+=1.35*FMath::Sin(Beat-.55);
        Current.Guard.Z+=.7*Breath;
        const double Out=Window(0.,.068,.083,.168,Frame.GuardAge);
        Current.Guard+=FVector(-9*Out,14*Out,6*Out);
        Current.Hilt+=FVector(-2*Out,-9*Out,3*Out);
        Current.Face-=15*Out;
        Current.Pitch-=6*Out;
        Current.Spine.Y+=10*Out;
        Current.Load.Z+=4*Out;
    }
    if (Play==Ready || Play==Guard)
    {
        if (Frame.Reaction==Ring && Frame.CatchAge<.83)
        {
            const double Age=Frame.CatchAge;
            const double W=1.-Ease(.65,.83,Age);
            Current=Mix(Current,Trace(Deflect,Age),W);
        }
        else if (Frame.Reaction==Catch && Frame.CatchAge<.53)
            Current=Mix(Current,Trace(Brace,Frame.CatchAge),1.-Ease(.34,.53,Frame.CatchAge));
    }
    switch (Play)
    {
    case Light1: Current=Trace(SlashRight,T); break;
    case Light2: Current=Trace(Backhand,T); break;
    case Light3: Current=Trace(Chop,T); break;
    case Light4:
        Current=Trace(Wheel,T);
        Turn=-360.*Ease(.018,.285,T);
        Lift.X=25.*Window(.015,.087,.164,.263,T);
        Lift.Y=16.*Window(.127,.215,.242,.325,T);
        Height=8.*Window(.092,.173,.19,.274,T);
        break;
    case Thrust: Current=Trace(Skewer,T); break;
    case Heavy:
    {
        Current=Trace(Breaker,T);
        Height=Elevation(Play,T);
        InAir=Window(.064,.165,.321,.42,T);
        Lift.X=InAir*(27.+22.*Ease(.125,.237,T));
        Lift.Y=InAir*(14.+11.*Ease(.18,.303,T));
        break;
    }
    case Dash: Current=Trace(Rush,T); break;
    case Leap:
    {
        Current=Trace(Butterfly,T);
        Height=Elevation(Play,T);
        InAir=Window(.155,.254,.834,.924,T);
        Bank=Window(.188,.352,.804,.925,T);
        const double Closed=Window(.281,.399,.708,.846,T);
        const double Lead=1.-2.*Ease(.49,.69,T);
        Lift.X=InAir*FMath::Lerp(34.+14.*Lead,8.,Closed);
        Lift.Y=InAir*FMath::Lerp(34.-14.*Lead,6.,Closed);
        // Three long-axis twists. Accelerate through each downstroke and
        // open the legs again before the ground comes back underneath.
        const double Count=FMath::Clamp(.5+(T-Moves[Leap].First)/AirBeat,0.,3.);
        Turn=360.*(Count-.025*FMath::Sin(2.*UE_DOUBLE_PI*Count));
        const double Pulse=FMath::Cos(FMath::DegreesToRadians(Turn));
        Current.Spine.X+=7.*Bank*FMath::Sin(FMath::DegreesToRadians(Turn));
        Current.Spine.Y+=9.*Bank*Pulse;
        Current.Hilt.Y-=8.*Bank*(Pulse+1.);
        break;
    }
    case Riposte: Current=Trace(Reprise,T); break;
    case ReturnCut: Current=Trace(Slider,T); break;
    case Dodge:
        Tuck=Window(0.,.128,.398,.57,T);
        // Roll over the shoulder. Keep both wrists wide of the ribs and
        // sweep the tip from behind to the outside as the boots come down.
        Current=Mix(ReadyLine,{{-43,21,112},{-128.+69.*Ease(.194,.395,T),-7,27},
            {-15,0,57},{0,10,21},{-7,7,18},{37,23,108},89},Tuck);
        Bank=Window(.095,.205,.237,.344,T);
        Current.Hilt+=FVector(19,-14,-2)*Bank;
        Current.Hilt.Z-=20.*Window(.226,.276,.318,.368,T);
        Current.Guard.X+=12.*Tuck;
        Current.Guard+=FVector(0,19,-8)*Window(.261,.309,.347,.414,T);
        Turn=-360.*Ease(.045,.519,T);
        Lift.X=31.*Tuck;
        Lift.Y=26.*Tuck;
        break;
    default: break;
    }
    if (Frame.Down) Current={{-43,7,93},{0,0,0},{0,0,1},{0,0,4},{-7,4,20},{41,8,101},74};
    if (Frame.Aid) Current={{-18,52,86},{0,0,0},{13,8,41},{-2,4,29},{-38,25,21},{18,52,86},34};
    if (!Frame.Down)
    {
        Current.Spine.Z-=15.*Frame.Recoil;
        Current.Spine.Y-=12.*Frame.Recoil;
        Current.Load.Y-=6.*Frame.Recoil;
    }
    if (!First)
    {
        // Sample the outgoing pose once, including interrupted recoveries.
        // A return to the neutral state keeps the previous attack timestamp.
        if (Changed) SwitchAt=Frame.Now;
        const double Blend=Play==Ready?.204:Play==Guard?.084:
            Play==Light1?.026:Play==Light2?.062:Play==Light3?.059:Play==Riposte?.066:.081;
        const bool Answer=(Frame.Reaction==Ring && Frame.CatchAge<.68) ||
            (Frame.Reaction==Catch && Frame.CatchAge<.48);
        const double Since=Play==Ready?(Answer?1.:Frame.Now-SwitchAt):T;
        if (Since<Blend) Current=Mix(Source,Current,Ease(0.,Blend,Since));
    }
    Settle(Frame,Current);
    Last=Current;
    Evaluated=Frame.Now;
    return Current;
}

// The block happens as soon as the input is accepted. The feet can finish
// their weight transfer afterwards. Keep one sole fixed in the world while
// the other takes a small step, including on the way back to a low carry.
void FSwordMotion::Settle(const FBladePose& Frame,FSwordLine& Line)
{
    if ((Action!=BladeRules::Ready && Action!=BladeRules::Guard) || Frame.Down || Frame.Aid ||
        Frame.Speed>14 || Stand<.985 || Frame.Charging>.09)
    {
        Fixed=false;
        Stepping=-1;
        return;
    }
    const bool Guarding=Action==BladeRules::Guard ||
        (Frame.Reaction==BladeRules::Ring && Frame.CatchAge<.54) ||
        (Frame.Reaction==BladeRules::Catch && Frame.CatchAge<.36);
    const auto& Target=Guarding?Wall:Intent>.45?ReadyLine:TrailLine;
    const auto Base=Target.Base;
    const FVector Spot[]={
        Frame.World.TransformPosition({-Base.Z,Base.X,0}),
        Frame.World.TransformPosition({ Base.Z,Base.Y,0})};
    if (!Fixed || First)
    {
        for (int I=0;I<2;++I)
        {
            Hold[I]=First || FVector::Dist2D(Feet[I],Spot[I])>58.?Spot[I]:Feet[I];
            Hold[I].Z=Spot[I].Z;
        }
        Fixed=true;
        Stepping=-1;
    }
    if (Stepping>=0 && Frame.Now>=StepAt+StepLength)
    {
        Hold[Stepping]=Landing;
        Stepping=-1;
    }
    // Replant after a teleport or a large change of facing. Never turn
    // around a locked ankle or keep a foot across the other leg.
    bool Replant=false;
    for (int I=0;I<2;++I)
    {
        const auto Local=Frame.World.InverseTransformPosition(Hold[I]);
        Replant|=FVector::Dist2D(Hold[I],Spot[I])>61. || (I?Local.X<-3.:Local.X>3.);
    }
    if (Replant)
    {
        Hold[0]=Spot[0]; Hold[1]=Spot[1];
        Stepping=-1;
    }
    if (Stepping<0)
    {
        const int Lead=Guarding || Intent>.45?1:0;
        for (int I:{Lead,1-Lead})
        {
            const double Gap=FVector::Dist2D(Hold[I],Spot[I]);
            if (Gap<3.7) continue;
            Stepping=I;
            StepAt=Frame.Now;
            StepLength=FMath::Clamp((Guarding?.084:.123)+Gap*.0025,.105,.219);
            Leaving=Hold[I];
            Landing=Spot[I];
            break;
        }
    }
    if (Stepping<0) return;
    const double U=Ease(0.,StepLength,Frame.Now-StepAt);
    const double Bell=4.*U*(1.-U);
    Hold[Stepping]=FMath::Lerp(Leaving,Landing,U);
    Lift[Stepping]=Bell*FMath::Clamp(2.3+FVector::Dist2D(Leaving,Landing)*.23,3.,10.);
    Line.Load.X+=(Stepping?-1.:1.)*2.65*Bell;
    Line.Load.Z+=1.2*Bell;
}

FQuat FSwordMotion::Orientation(const FBladePose& Frame) const
{
    using namespace BladeRules;
    const auto Rotate=[](FVector Axis,double Angle){ return FQuat(Axis,FMath::DegreesToRadians(Angle)); };
    if (Frame.Down) return Rotate(FVector::XAxisVector,86.);
    if (Action==Dodge)
        return Rotate(FVector::ZAxisVector,8.*Tuck)*Rotate(FVector::XAxisVector,Turn)*
               Rotate(FVector::ZAxisVector,-10.*Tuck);
    if (Action==Leap)
    {
        const double Drift=-11.+19.*Ease(.195,.908,Frame.Time);
        return Rotate(FVector::ZAxisVector,Drift*Bank)*Rotate(FVector::YAxisVector,-89.*Bank)*
               Rotate(FVector::ZAxisVector,Turn-145.*Bank);
    }
    return Rotate(FVector::ZAxisVector,Turn);
}

FVector FSwordMotion::Foot(const FBladePose& Frame,const FSwordLine& Line,int Side,double Sole,double& Pitch)
{
    using namespace BladeRules;
    const bool Right=Side<0;
    const int Id=Right?0:1;
    const double T=Frame.Time;
    const auto Step=[&](const FSwordLine& Form)
    {
        return FVector(Side*Form.Base.Z,Right?Form.Base.X:Form.Base.Y,Sole);
    };
    FVector Goal=Step(Line);
    double Raise=Right?Lift.X:Lift.Y;
    Pitch=0.;
    if (Fixed)
    {
        Goal=Frame.World.InverseTransformPosition(Hold[Id]);
        Goal.Z=Sole;
        Pitch=Raise*1.1;
    }
    else if (Action==Dodge)
    {
        // Fold the shins underneath the thighs with a small stagger.
        // Pulling the heels back past the hips splays the knees sideways.
        Goal.X-=Side*Tuck*5.;
        Goal.Y+=Tuck*8.;
        Pitch=23.*Tuck;
    }
    else if ((Action==Leap || Action==Heavy) && InAir>0.)
    {
        Pitch=InAir*(Action==Leap?40.:28.);
        if (Action==Heavy) Goal.Y+=InAir*(Right?11.:-25.);
    }
    else if ((Action==Light1 || Action==Light2 || Action==Light3 || Action==Thrust ||
              Action==Riposte || Action==ReturnCut || Action==Dash) && !First)
    {
        // Interpolate a lift in world space so the stance foot doesn't skate
        // with the capsule. Never request movement or bypass collision here.
        const bool Lead=(Action==Light2)!=Right;
        const double Stop=ReleaseStep(Action);
        const double Duration=FMath::Max(.05,Stop);
        const bool Far=Frame.Travel>76.;
        const double Begin=Lead?0.:Duration*(Far?.04:.45);
        const double End=Duration*(Lead?.95:1.31);
        const double Progress=Ease(Begin,End,T);
        if (T<End && FVector::DistSquared(Planted[Id],Takeoff.GetLocation())<FMath::Square(215.))
        {
            FVector Origin=Frame.World.InverseTransformPosition(Planted[Id]);
            const double Left=Frame.Travel*FMath::Max(0.,1.-T/Duration);
            const FVector Dest=Goal+FVector(0,Left,0);
            Goal=FMath::Lerp(Origin,Dest,Progress);
            Goal.Z=Sole;
            Raise=4.*Progress*(1.-Progress)*(Far?27.:Lead?12.:8.);
            Pitch=Raise*(Lead?.65:1.22);
        }
    }
    Goal.Z+=Raise;
    return Goal;
}
