#include "SwordMotion.h"
#include "SwordFeedback.h"
#include "Thorns.h"

namespace
{
using namespace BladeRules;

// Keep the point above the hand even on a quiet trail. On approach
// widen the stance and turn the shield into the line of attack.
const FSwordLine TrailLine={{-36,22,114},{-31,53,4},{16,23,7},{-2,1,6},{-20,14,17},{29,38,117},42};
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
    {.107,{{41,54,105},{69,-18,89},{-43,-79,27},{0,12,19},{26,-25,23},{28,-39,108},142}},
    {.159,{{50,28,100},{118,-24,97},{-45,-94,29},{5,10,21},{26,-25,23},{8,-47,108},163}},
    {.207,{{44,21,98},{136,-29,87},{-41,-92,27},{7,7,21},{26,-25,23},{6,-43,109},165}},
    {.282,{{34,32,99},{111,-35,74},{-35,-77,21},{7,1,16},{26,-25,23},{15,-39,111},150}},
    {.37,{{26,43,94},{77,-37,52},{-29,-57,19},{5,-3,15},{26,-25,23},{32,-27,111},127}},
    {.425,{{22,45,96},{59,-29,33},{-24,-46,15},{3,-3,13},{24,-18,23},{36,-10,119},102}}
};
// After a low finish on the shield side, pick the point up into a rising
// cut. Carry the turn above the shoulder to join the ordinary backhand.
const FMark Rising[]={
    {OpeningContact,Trace(SlashRight,OpeningContact)},
    {.134,{{-38,58,151},{-58,35,41},{4,13,4},{-5,9,10},{26,-25,23},{39,29,122},57}},
    {.194,{{-15,41,173},{-12,75,13},{6,2,-7},{-4,7,9},{26,-25,23},{42,22,116},72}},
    {.258,{{30,49,143},{81,36,34},{-27,-54,8},{4,4,13},{26,-25,23},{39,-15,115},117}},
    {.322,{{39,37,106},{101,-23,71},{-32,-72,16},{6,0,16},{26,-25,23},{20,-36,114},146}},
    {.37,Trace(SlashRight,.37)},
    {.425,Trace(SlashRight,.425)}
};
const FMark Backhand[]={
    {0,{{26,40,95},{78,-35,46},{-33,-60,18},{5,-3,15},{25,-21,24},{32,-27,110},127}},
    {.043,{{28,49,91},{79,-42,44},{-4,-46,25},{6,5,22},{19,0,25},{36,-25,117},123}},
    {.092,{{-7,78,103},{3,-8,41},{21,-14,19},{2,8,16},{-4,23,24},{42,4,109},84}},
    {.139,{{-51,42,144},{-66,25,60},{41,37,6},{-2,9,10},{-24,25,23},{29,40,110},43}},
    {.201,{{-52,-3,168},{-117,42,36},{44,82,-8},{-6,3,12},{-27,23,23},{12,51,119},18}},
    {.254,{{-43,-19,174},{-143,46,21},{39,84,-11},{-8,-3,11},{-26,23,23},{9,52,121},16}},
    {.326,{{-39,-10,162},{-113,52,10},{33,63,-5},{-6,-6,12},{-24,20,22},{16,49,124},21}},
    {.405,{{-39,6,149},{-76,57,6},{31,48,0},{-5,-3,12},{-23,18,23},{21,42,119},35}}
};
// Carry the outgoing curve through each scheduled link. The sample
// before zero supplies the incoming tangent for the first segment.
const FMark Chop[]={
    {-.035,Trace(Backhand,Link(Light2)-.035)},
    {0,Trace(Backhand,Link(Light2))},
    {.058,{{-17,9,191},{-6,139,7},{7,25,-16},{-3,0,7},{1,13,24},{38,26,124},58}},
    {.098,{{-11,52,174},{-3,65,8},{-25,-16,9},{-2,8,15},{26,-7,23},{44,1,123},91}},
    {.138,{{-6,80,125},{-1,-18,3},{-38,-41,33},{-4,10,24},{35,-30,22},{34,-23,114},120}},
    {.187,{{5,79,106},{14,-55,-5},{-46,-67,49},{-6,14,32},{37,-35,22},{27,-42,127},147}},
    {.246,{{19,62,105},{43,-54,-19},{-44,-76,47},{-4,12,31},{35,-33,23},{23,-39,126},149}},
    {.317,{{20,50,104},{56,-44,-28},{-37,-66,34},{0,6,26},{35,-33,23},{29,-32,121},133}},
    {.379,{{-6,53,109},{17,-16,-14},{-16,-23,16},{-1,1,16},{28,-26,22},{42,10,113},71}},
    {.43,ReadyLine}
};
const FMark Wheel[]={
    {-.035,Trace(Chop,Link(Light3)-.035)},
    {0,Trace(Chop,Link(Light3))},
    {.075,{{-26,31,114},{-14,-16,14},{-15,-13,26},{-4,-8,26},{7,-19,23},{30,22,117},62}},
    {.156,{{-45,7,134},{-45,6,41},{9,38,10},{3,1,12},{-17,7,19},{10,44,131},21}},
    {.22,{{-59,11,124},{-89,6,73},{-8,15,15},{-5,2,17},{-10,21,22},{22,36,120},47}},
    {.28,{{-17,79,111},{-3,-9,91},{-42,-37,22},{-5,10,22},{27,-18,24},{41,-14,118},116}},
    {.343,{{48,42,101},{84,-17,109},{-62,-99,34},{-2,13,33},{34,-31,26},{10,-47,116},163}},
    {.416,{{49,12,98},{145,-26,113},{-56,-108,36},{5,9,34},{34,-31,26},{-5,-44,115},175}},
    {.469,{{41,20,96},{138,-35,80},{-41,-87,25},{7,3,26},{34,-31,26},{10,-39,111},152}},
    // Keep the hand outside the chest as the point comes back across.
    // The ready blend completes the lift after the hips have unwound.
    {.535,{{14,53,105},{60,-33,48},{-25,-41,19},{3,6,19},{22,-25,24},{44,-16,117},113}},
    {.60,{{-39,54,109},{-17,-9,16},{7,12,14},{-3,4,13},{-3,6,21},{38,32,119},48}}
};

const FMark Skewer[]={
    {0,ReadyLine},
    {.094,{{-47,4,117},{-4,18,-5},{37,56,15},{-6,-12,22},{-30,33,24},{23,48,130},24}},
    {.149,{{-29,41,108},{-1,7,0},{-11,12,22},{-3,1,20},{2,14,25},{34,27,115},62}},
    {.20,{{-2,108,109},{2,-7,11},{-47,-62,37},{-6,17,30},{46,-40,18},{30,-31,117},135}},
    {.262,{{0,115,107},{4,-10,38},{-54,-73,45},{-7,22,35},{43,-38,19},{20,-47,132},160}},
    {.328,{{4,99,109},{8,-15,68},{-48,-69,40},{-6,18,32},{43,-38,19},{23,-43,127},148}},
    {.413,{{-21,67,112},{-13,-12,47},{-31,-39,23},{-5,11,21},{39,-32,22},{38,-13,112},104}},
    {.524,{{-40,19,105},{-9,14,9},{8,20,12},{0,-1,13},{2,-15,23},{31,32,111},52}},
    {.597,{{-41,10,109},{-18,32,4},{18,28,10},{-3,0,11},{-19,15,21},{27,44,117},34}},
    {.68,ReadyLine}
};

// Lift from the back heel, draw a high arc, accelerate into the landing.
// The rising part and the leap are anticipation, there is only one hit.
// Start unwinding just after the apex. Lead with the shoulder and
// give the blade room to descend through the last four frames at 60 Hz.
// PoseTime maps the entry and the planted stance to the host contact.
const FMark Breaker[]={
    {0,GatherLine},
    {.055,{{-52,16,109},{-62,-54,33},{23,42,34},{-7,-5,27},{-28,23,24},{30,36,137},54}},
    {.133,{{-5,68,150},{-9,2,10},{-32,-27,4},{-4,7,6},{28,-18,21},{45,-2,123},85}},
    {.21,{{-8,30,186},{0,96,13},{-27,-51,-17},{-3,4,5},{31,-28,19},{36,-32,111},120}},
    {.271,{{-30,-10,187},{-24,126,0},{15,23,-22},{-6,-3,6},{17,-21,25},{23,34,111},49}},
    {.309,{{-33,-15,187},{-34,151,-19},{24,51,-24},{-7,-6,10},{3,16,27},{12,40,132},20}},
    {.346,{{-28,28,184},{-23,106,-26},{-7,19,-7},{-6,3,12},{13,-11,28},{36,26,128},54}},
    {.383,{{-15,69,167},{-12,47,-26},{-27,-15,18},{-6,8,19},{27,-25,29},{42,1,121},93}},
    {.42,{{-4,89,122},{4,-29,-28},{-41,-46,38},{-6,11,30},{36,-33,29},{36,-26,127},119}},
    {.475,{{16,74,110},{29,-58,-35},{-49,-72,55},{-7,16,38},{38,-34,26},{29,-44,138},147}},
    {.563,{{29,61,107},{55,-58,-54},{-48,-84,54},{-4,14,36},{38,-34,26},{19,-45,140},153}},
    {.676,{{43,41,99},{86,-49,-68},{-44,-81,42},{3,10,31},{38,-34,26},{20,-43,131},149}},
    {.786,{{42,31,96},{103,-38,-39},{-36,-65,29},{5,6,23},{35,-31,27},{28,-25,118},112}},
    {.927,{{-19,49,107},{-7,-18,-6},{-8,-12,15},{-2,4,13},{18,-11,24},{41,16,111},74}},
    {1.07,ReadyLine}
};
const FMark Rush[]={
    {0,ReadyLine},
    {.049,{{-52,-22,108},{-127,-10,32},{-3,31,38},{-8,0,25},{-33,34,22},{23,51,124},47}},
    {.09,{{-58,28,100},{-66,-10,53},{-31,-4,38},{-6,8,22},{-3,15,24},{40,17,115},80}},
    {.12,{{-8,88,106},{8,-7,74},{-51,-57,33},{-6,12,27},{37,-33,24},{29,-34,113},133}},
    {.176,{{42,47,96},{93,-17,99},{-63,-108,41},{-2,15,32},{43,-42,26},{-2,-47,123},171}},
    {.247,{{47,13,101},{141,-25,103},{-57,-111,39},{3,14,34},{40,-37,24},{-8,-43,121},176}},
    {.317,{{38,21,95},{124,-35,78},{-46,-91,30},{7,7,28},{37,-34,24},{13,-42,117},158}},
    {.434,{{-6,49,110},{22,-19,36},{-16,-18,16},{2,5,15},{18,-10,23},{42,14,118},78}},
    {.55,ReadyLine}
};

const FMark Butterfly[]={
    {0,GatherLine},
    {.108,{{-55,-6,100},{-108,-33,-8},{12,39,37},{-5,-5,28},{-32,26,24},{22,52,131},41}},
    {.186,{{-55,31,121},{-37,-28,18},{-35,-12,31},{-8,7,19},{19,-34,23},{34,5,129},83}},
    {.267,{{-35,59,119},{-19,-18,25},{-43,-54,22},{-4,7,8},{38,-38,20},{35,-21,115},113}},
    {.337,{{-18,58,122},{-37,6,35},{-21,-30,13},{0,2,6},{19,-35,15},{35,15,111},76}},
    {.429,{{-10,67,136},{-17,13,51},{-11,-19,8},{0,2,5},{14,-15,11},{30,23,116},76}},
    {.68,{{-10,67,136},{-17,13,51},{-11,-19,8},{0,2,5},{-9,14,11},{30,23,116},76}},
    {.785,{{-12,65,132},{-19,8,39},{-14,-20,11},{0,2,6},{-17,27,14},{32,24,114},71}},
    {.869,{{-35,46,114},{-45,-13,24},{-25,-31,27},{-6,7,14},{24,-28,21},{36,10,119},85}},
    {.924,{{-50,25,100},{-83,-29,10},{-29,-33,44},{-7,11,33},{39,-38,24},{38,-28,139},112}},
    {1.031,{{-54,-5,97},{-137,-36,21},{-13,-3,49},{-10,10,38},{39,-38,24},{43,-10,139},102}},
    {1.174,{{-52,11,102},{-107,-27,-5},{-3,13,26},{-6,6,23},{33,-31,24},{37,23,129},66}},
    {1.42,ReadyLine}
};
const FMark Reprise[]={
    {0,Armed},
    // Drop the near rim onto the recoiling Thornling. Its body is
    // lower after landing. Let the point clear the raised far rim.
    {.048,{{-36,1,144},{4,-13,4},{37,62,16},{1,-5,18},{-28,25,24},{29,43,124},35,-5}},
    {.10,{{-40,-9,146},{5,-14,-6},{32,54,35},{5,11,26},{-32,39,22},{15,68,97},2,-28}},
    {.143,{{-36,-6,143},{2,-10,1},{24,47,25},{3,7,23},{-29,38,22},{15,66,103},3,-24}},
    {.197,{{-28,8,131},{7,-17,-6},{-6,23,16},{-3,-5,18},{10,20,23},{27,42,122},45,-4}},
    {.26,{{-3,108,113},{1,-8,1},{-53,-65,32},{-5,15,28},{45,-39,19},{27,-33,123},142}},
    {.332,{{0,115,106},{3,-12,31},{-54,-74,45},{-7,21,34},{42,-37,20},{19,-46,133},161}},
    {.412,{{4,98,110},{10,-14,55},{-49,-65,38},{-5,17,29},{42,-37,20},{23,-41,125},148}},
    {.498,{{-21,66,116},{-9,-9,29},{-31,-37,22},{-2,9,19},{39,-29,21},{41,-11,113},99}},
    {.572,{{-35,42,108},{-35,0,31},{-6,-4,13},{-3,6,14},{16,-10,23},{39,21,112},74}},
    {.633,{{-43,24,106},{-46,28,21},{17,23,12},{0,3,13},{-6,6,20},{28,39,119},41}},
    {.72,ReadyLine}
};
const FMark Slider[]={
    {0,ReadyLine},
    {.057,{{-53,-19,97},{-121,-37,-9},{19,49,39},{-7,1,32},{-21,33,25},{16,51,132},29}},
    {.096,{{-56,35,102},{-64,-36,25},{-24,3,41},{-7,9,34},{18,3,27},{41,14,117},78}},
    {.14,{{-11,89,101},{-5,-12,32},{-49,-49,32},{-6,18,29},{42,-36,20},{32,-27,120},126}},
    {.201,{{30,57,153},{56,33,33},{-44,-72,10},{-2,5,13},{35,-29,20},{19,-42,104},148}},
    {.289,{{36,19,174},{117,43,32},{-41,-79,-7},{5,4,15},{38,-34,22},{9,-39,104},161}},
    {.362,{{28,24,158},{91,41,19},{-31,-59,-1},{6,6,17},{32,-27,21},{22,-28,112},132}},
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

// Plant on the strike, retain the footprint as the torso follows through
// and only then bring the trailing foot up. Returning to Ready continues
// the same step, even if it straddles the end of an attack.
struct FFootwork
{
    double Plant,Recover;
    FVector Base;
};
FFootwork Steps(int Action)
{
    switch (Action)
    {
    case Light1:    return {.096,.414,{26,-25,23}};
    case Light2:    return {.138,.337,{-25,24,22}};
    case Light3:    return {.189,.305,{35,-33,22}};
    case Light4:    return {.311,.479,{33,-29,24}};
    case Thrust:    return {.26,.387,{43,-38,19}};
    case Heavy:     return {.42,.664,{38,-34,26}};
    case Dash:      return {.16,.327,{40,-37,24}};
    case Leap:      return {.927,1.098,{39,-38,24}};
    case Riposte:   return {.314,.452,{42,-37,20}};
    case ReturnCut: return {.182,.32,{38,-34,22}};
    default:        return {0.,0.,{}};
    }
}
}

FSwordLine FSwordMotion::Sample(const FBladePose& Frame)
{
    using namespace BladeRules;
    const int Play=Frame.Move;
    const double T=PoseTime(Frame.Move,Frame.Time);
    const double Dt=LocalNow-Evaluated;
    Delta=FMath::Clamp(Dt,0.,.1);
    const bool Changed=Action!=Play || Started!=Frame.Start;
    const bool ResetStance=Action<0 || Dt<0. || FVector::DistSquared(Frame.World.GetLocation(),Takeoff.GetLocation())>900.*900.;
    First=ResetStance || Dt>.28;
    const double Yaw=Frame.World.Rotator().Yaw;
    if (Changed || First)
    {
        // The roll can carry us right past the attacker. The capsule faces
        // the target immediately. Unwind that step in the visible pose,
        // turning shield first when the attacker is directly behind us.
        GuardFromKick=!First && Action==Light4 && Kicked && InAir>.05 && Play==Guard;
        const bool Turning=Play==ReturnCut || (Action==Light4 && (Play==Guard || Play==Ready)) ||
            (Frame.LinkedFrom &&
            (Play==Leap || Play==Heavy || (Play==Light1 && Frame.LinkedFrom==Heavy)));
        CounterYaw=Turning && !First?FMath::UnwindDegrees(PreviousYaw-Yaw):0.;
        if (Play==ReturnCut && CounterYaw<-150.) CounterYaw+=360.;
        // The chop and spin share curves only on an uninterrupted chain.
        // Keep the backhand's wrist preparation and blend late taps as usual.
        Linked=!First && (Action==Light2 || Action==Light3) && Play==Action+1 &&
            FMath::Abs(Frame.Start-Started-Link(Action))<.001;
        // Guard and evade are live immediately, even at the peak
        // of a rising step. Bring the last bit of height and yaw
        // with us, then catch the weight on the new stance.
        if (!First && Height>1. && !Frame.Down &&
            ((Action==Light1 && (Play==Guard || Play==Dodge)) || (Changed && Action==Light4 && InAir>.05)))
        {
            DropAt=LocalNow;
            DropFrom=Height;
            DropYaw=FMath::UnwindDegrees(Turn);
            DropLift=Lift;
        }
        if (First || Frame.Down) DropAt=-10.;
        Action=Play;
        Started=Frame.Start;
        Source=Last;
        Takeoff=Frame.World;
        Planted[0]=Feet[0]; Planted[1]=Feet[1];
        if (CounterYaw!=0. && Play!=ReturnCut)
        {
            // The host can acquire the second attacker on the exact
            // link frame. Let the visible torso and boots finish the
            // change of heading before the new strike arrives.
            const FQuat Align(FVector::ZAxisVector,FMath::DegreesToRadians(-CounterYaw));
            const FVector At=Takeoff.GetLocation();
            for (auto& P:Planted) P=At+Align.RotateVector(P-At);
        }
    }
    else if (GuardFromKick && LocalNow-DropAt<.18)
    {
        // The other target may still be running past the planted leg.
        // Blend from the original kick bearing as the lock follows it.
        CounterYaw+=FMath::UnwindDegrees(PreviousYaw-Yaw);
    }
    Kicked=Frame.Kick>=0.;
    PreviousYaw=Yaw;
    Turn=Height=Bank=InAir=Tuck=WristTurn=0.;
    Lift=FVector::ZeroVector;
    // A long frame can invalidate foot anchors without ending the ready
    // stance. Keep the stage clock for the actual action and its contacts.
    if (ResetStance) AlertUntil=-10.;
    const bool Alert=Play!=Ready || Frame.Threat || Frame.Charging>.02;
    if (Alert) AlertUntil=LocalNow+(Play!=Ready?2.45:1.18);
    const double Desired=LocalNow<AlertUntil?1.:0.;
    Intent=First?Desired:FMath::FInterpConstantTo(Intent,Desired,Dt,Desired>0.?4.6:1.37);
    const double Set=Ease(0.,1.,Intent);
    const bool Braced=(Play==Ready || Play==Guard) && !Frame.Down && !Frame.Aid &&
        Frame.Charging<.08 && !(Frame.CatchAge<.64 && (Frame.Reaction==Ring || Frame.Reaction==Catch));
    Resting=First?double(Braced):FMath::FInterpConstantTo(Resting,double(Braced),Dt,Braced?5.6:10.);
    if (First) BreathPhase=FMath::Fmod(LocalNow*1.76,4.*UE_DOUBLE_PI);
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

    // Preserve the phase of the actual gait through all the ground cuts.
    // A committed root step, roll or airborne turn has its own contacts.
    const double Jog=Ease(25.,190.,Frame.Speed);
    const bool Free=(Play==Ready || Play==Guard) && !Frame.Aid && !Frame.Down;
    const double Weight=Free?1.-Jog:1.;
    // While the front boot is off the ground, bring the walking gait
    // back with the retraction. The shield is already live.
    const double Transfer=GuardFromKick && LocalNow-DropAt<.13?6.:Play==Ready?7.:15.;
    Stand=First?Weight:FMath::FInterpConstantTo(Stand,Weight,Dt,Transfer);
    const bool Cutting=Play>=Light1 && Play<=Light4;
    const bool OwnStep=Cutting && Frame.Travel>.5 && T<ReleaseStep(Play)+.04;
    const bool OnLanding=(Play==Heavy && Frame.Time>=SlamContact) || (Play==Leap && Frame.Time>=AirPlant);
    // The movement component also reports a backwards speed when
    // springing off a foe. Let the landing place both feet first.
    const double Travel=(Free || OnLanding || (Cutting && !OwnStep && Frame.Kick<0.)) ? Jog : 0.;
    StrideWeight=First?Travel:FMath::FInterpConstantTo(StrideWeight,Travel,Dt,12.);
    // Follow the surface velocity, including a blocked step or a
    // reversal while guarding. Keep the gait on its original beat.
    if (First || Jog<.012 || (!Free && !Cutting && !OnLanding))
        FootAxis=FVector::YAxisVector;
    else FootAxis=FMath::Lerp(FootAxis,TravelAxis,1.-FMath::Exp(-26.*Delta));
    if (Play==Ready)
    {
        const double Sprint=Ease(188.,520.,Frame.Speed);
        const FSwordLine Run={{-42,19,115},{-44,51,4},{8,27,19},{-1,1,7},{-22,14,22},{28,37,125},42};
        auto StepLine=Mix(Mix(TrailLine,ReadyLine,Set*.86),Run,Sprint);
        Current=Mix(StepLine,Current,Stand);
        Current=Mix(Current,GatherLine,Ease(.08,1.,Frame.Charging));
    }
    if (Play==Guard)
    {
        Current=Wall;
        Current.Load.Z+=Breath*.86;
        Current.Hilt.Y+=1.35*FMath::Sin(Beat-.55);
        Current.Guard.Z+=.7*Breath;
        const double Out=Window(0.,.052,.07,.15,Frame.GuardAge);
        Current.Guard+=FVector(-9*Out,14*Out,11*Out);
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
    case Light1:
        Current=Frame.LinkedFrom==Heavy?Trace(Rising,T):Trace(SlashRight,T);
        WristTurn=9.*Window(0.,.055,.1,.245,T);
        if (Frame.LinkedFrom==Heavy)
        {
            // Uncoil out of the landing. Keep the first strike low
            // and scoop the point up as the rear boot clears.
            Height=Elevation(Play,Frame.Time,Frame.LinkedFrom);
            InAir=Window(.078,.17,.232,.352,T);
            Lift.X=21.*InAir;
            Lift.Y=43.*InAir;
            Turn=34.*InAir;
        }
        break;
    case Light2:
        Current=Trace(Backhand,T);
        WristTurn=6.*Window(0.,.06,.082,.22,T);
        break;
    case Light3:
        Current=Trace(Chop,T);
        WristTurn=-43.*Window(.101,.139,.147,.225,T);
        break;
    case Light4:
        Current=Trace(Wheel,T);
        Turn=-360.*Ease(.018,.285,T);
        Lift.X=25.*Window(.015,.087,.164,.282,T);
        Lift.Y=16.*Window(.061,.162,.237,.325,T);
        Height=13.*Window(.074,.164,.19,.275,T);
        if (Frame.Kick>=0.)
        {
            // A confirmed moving sweep carries into a boot plant.
            // Counterbalance with the shoulders, then tuck on the way back.
            const double K=Frame.Kick;
            const double Extend=Window(.006,.088,.119,.229,K);
            const double Curl=Window(.087,.18,.19,.279,K);
            const double U=FMath::Clamp((K-.049)/.218,0.,1.);
            Height=38.*4.*U*(1.-U);
            InAir=Window(.006,.063,.20,.284,K);
            Current.Spine.X=FMath::Lerp(Current.Spine.X,-27.,Extend);
            Current.Spine.Y=FMath::Lerp(Current.Spine.Y,-47.,Extend);
            Current.Spine.Z=FMath::Lerp(Current.Spine.Z,-19.,Extend);
            Current.Load.Z=FMath::Lerp(Current.Load.Z,9.,Extend);
            Current.Load.Z+=9.*Window(.215,.266,.277,.31,K);
            Current.Hilt=FMath::Lerp(Current.Hilt,FVector(57,39,122),Extend);
            Current.Guard=FMath::Lerp(Current.Guard,FVector(26,-37,135),Extend);
            Current.Edge.Y+=29.*Extend+14.*Curl;
            Turn+=(Frame.KickTurn-10.)*Window(0.,.114,.148,.295,K);
            Lift.X+=52.*Extend+11.*Curl;
            Lift.Y+=32.*Window(.042,.143,.158,.24,K);
        }
        break;
    case Thrust: Current=Trace(Skewer,T); break;
    case Heavy:
    {
        Current=Trace(Breaker,T);
        // The leg is still tucked when the descending twist links into this gather.
        const double ClearKnee=Window(.032,.063,.083,.119,T);
        Current.Hilt.X-=12.*ClearKnee;
        Current.Edge.X-=9.*ClearKnee;
        WristTurn=-43.*Window(.362,.421,.427,.486,T);
        Height=Elevation(Play,Frame.Time,Frame.LinkedFrom);
        InAir=Window(.064,.165,.321,.42,T);
        Lift.X=InAir*(27.+22.*Ease(.125,.237,T));
        Lift.Y=InAir*(14.+11.*Ease(.18,.303,T));
        if (Frame.LinkedFrom==Leap)
        {
            const double U=Frame.Time;
            const double Fold=Window(.128,.225,.386,.527,U);
            // Continue the last part of the bank, then tuck into
            // the forward roll. Open early for the downward chop.
            InAir=FMath::Max(InAir,1.-Ease(.06,.21,U));
            Turn=-360.*Ease(.136,.556,U);
            Bank=Fold;
            Current.Load.Z+=12.*Fold;
            Current.Spine.Z+=21.*Fold;
            Lift.X+=14.*Fold;
            Lift.Y+=18.*Fold;
        }
        break;
    }
    case Dash: Current=Trace(Rush,T); break;
    case Leap:
    {
        Current=Trace(Butterfly,T);
        Height=Elevation(Play,Frame.Time);
        InAir=Window(.155,.254,.834,.924,T);
        Bank=Window(.188,.352,.804,.925,T);
        const double Closed=Window(.281,.399,.708,.846,T);
        const double Lead=1.-2.*Ease(.49,.69,T);
        Lift.X=InAir*FMath::Lerp(34.+14.*Lead,8.,Closed);
        Lift.Y=InAir*FMath::Lerp(34.-14.*Lead,6.,Closed);
        // Pass the hilt outside the knee before folding up for the twist.
        Lift.X*=.6+.4*Ease(.236,.333,T);
        // Accelerate through the long-axis twists on each downstroke and
        // open the legs again before the ground comes back underneath.
        const double Count=AirTurns(Frame.Time,Frame.ExtraTurns);
        const double Revolutions=Frame.Twists?Count:FMath::Min(1.,Count);
        Turn=360.*(Revolutions-.025*FMath::Sin(2.*UE_DOUBLE_PI*Revolutions));
        const double Pulse=FMath::Cos(FMath::DegreesToRadians(Turn));
        Current.Spine.X+=7.*Bank*FMath::Sin(FMath::DegreesToRadians(Turn));
        Current.Spine.Y+=9.*Bank*Pulse;
        Current.Hilt.Y-=8.*Bank*(Pulse+1.);
        break;
    }
    case Riposte:
    {
        Current=Trace(Reprise,T);
        // A quick reply meets the Thornling on the way down. Reach
        // higher than a delayed reply without changing either hit time.
        const double Delay=Frame.CatchAge-(Frame.Now-Frame.Start);
        const double Early=Frame.Reaction==Ring?1.-Ease(.147,.204,Delay):0.;
        const double Up=Early*Window(.016,.088,.115,.187,T);
        Current.Guard+=FVector(0,-4,16)*Up;
        Current.Pitch+=11.*Up;
        break;
    }
    case ReturnCut:
    {
        Current=Trace(Slider,T);
        // The hips lead, then ease off as the shoulders accelerate. Finish
        // facing the attacker on contact, even after a near half-turn.
        const double U=FMath::Clamp(T/Moves[ReturnCut].First,0.,1.);
        const double Lead=U*(1.+1.2*FMath::Square(1.-U));
        Turn=CounterYaw*(1.-Ease(0.,1.,Lead));
        break;
    }
    case Dodge:
    {
        const auto Roll=SwordFeedback::Shoulder(T);
        // The stride picks the leading knee. Keep the sword clear of
        // the ribs and cross the back with the shield held edge out.
        const double Lead=Frame.RollFrom>32.?1.:-1.;
        Tuck=Roll.Fold;
        Bank=Roll.Brace;
        Current=Mix(ReadyLine,{{-43,21,112},{-128.+69.*Ease(.194,.395,T),-7,27},
            {-15,0,57},{0,10,21},{-7,7,18},{37,23,108},89},Tuck);
        Current.Spine.Y+=Lead*(11.*Roll.Push-8.*Roll.Plant);
        Current.Spine.Z+=6.*Roll.Push+7.*Roll.Plant;
        Current.Load.Z+=4.*Roll.Push+7.*Window(.398,.452,.487,.569,T);
        Current.Load.Y+=6.*Roll.Push;
        Current.Hilt+=FVector(19,-14,-2)*Bank;
        Current.Hilt.Z-=20.*Window(.226,.276,.318,.368,T);
        Current.Hilt+=FVector(-14,5,8)*Window(.417,.486,.508,.581,T);
        Current.Guard.X+=12.*Tuck-5.*Bank;
        Current.Guard+=FVector(0,19,-8)*Window(.261,.309,.347,.414,T);
        Current.Pitch-=22.*Window(.088,.169,.207,.267,T);
        Turn=-360.*Roll.Turn;
        // Push with the trailing toe, scissor the boots over the
        // shoulder, then bring the leading heel under the pelvis.
        const auto Boot=[&](bool Leading)
        {
            if (Leading) return 34.*Window(.028,.133,.264,.419,T);
            return 21.*Window(.098,.209,.312,.486,T)+12.*Window(.211,.261,.29,.383,T);
        };
        Lift.X=Boot(Lead<0.);
        Lift.Y=Boot(Lead>0.);
        break;
    }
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
        if (Changed) SwitchAt=LocalNow;
        const bool Cross=Play==Leap && Source.Hilt.X>10.;
        const bool Jab=Play==Leap && Frame.LinkedFrom==Riposte;
        const double Blend=Cross?.144:Jab?.122:GuardFromKick?.162:Play==Ready?.204:Play==Guard?.084:Play==Dodge?.055:
            Play==Light1?.026:Play==Light2?.062:Play==Light3?.059:Play==Riposte?.066:.081;
        const bool Answer=(Frame.Reaction==Ring && Frame.CatchAge<.68) ||
            (Frame.Reaction==Catch && Frame.CatchAge<.48);
        const double Since=Play==Ready?(Answer?1.:LocalNow-SwitchAt):T;
        if (Play==Light1 && (Frame.LinkedFrom==Heavy || (Source.Hilt.X>19. && Source.Edge.X>41.)))
        {
            Current=Trace(Rising,T);
            if (T<OpeningContact) Current=Mix(Source,Current,Ease(0.,OpeningContact,T));
        }
        else if (!Linked && Since<Blend)
        {
            // Lead with the shield. The sword and weight transfer can
            // finish settling after the rim is already in front.
            const FSwordLine Target=Current;
            const double U=Ease(0.,Blend,Since);
            Current=Mix(Source,Target,U);
            // Fold the extended arm back above the lead thigh.
            if (Jab)
                Current.Hilt+=FVector(-14.,3.,14.)*(4.*U*(1.-U));
            if (Play==Ready && Source.Hilt.X>10. && Source.Edge.X>45.)
                Current.Hilt+=FVector(-3.,22.,5.)*(4.*U*(1.-U));
            if (Cross)
            {
                // After a full sweep the right hand is on the far
                // hip. Wind the point back in front of both knees
                // instead of pulling the hilt straight through us.
                const double Arc=4.*U*(1.-U);
                Current.Hilt.Y+=63.*Arc;
                Current.Hilt.Z+=24.*Arc;
                Current.Guard.X+=24.*Arc;
            }
            if (Play==Guard)
            {
                const double Lead=GuardFromKick?1.-FMath::Square(1.-Ease(.016,.122,Since)):
                    1.-FMath::Square(1.-FMath::Clamp(Since/.072,0.,1.));
                Current.Guard=FMath::Lerp(Source.Guard,Target.Guard,Lead);
                Current.Face=FMath::Lerp(Source.Face,Target.Face,Lead);
                Current.Pitch=FMath::Lerp(Source.Pitch,Target.Pitch,Lead);
                // The low third cut ends across the body. Bring
                // the hilt around the rim as the shield comes up.
                if (GuardFromKick)
                {
                    // Carry the blade over the rim before meeting the guard.
                    const double Arc=4.*U*(1.-U);
                    Current.Hilt+=FVector(-35.,29.,19.)*Arc;
                    Current.Edge.Z+=115.*Arc;
                    Current.Guard.X+=17.*Arc;
                }
                else if (Source.Hilt.X>12. && Source.Edge.X>30.)
                    Current.Hilt+=FVector(-14.,12.,-3.)*(4.*U*(1.-U));
            }
        }
    }
    // Lead with the weapon hand, the rim, or the knees. Keep both boot
    // targets, the action clock and the actual cut in the confirmed pose.
    if (Play==Ready && Prepare>0. && !First && Frame.CatchAge>.64f)
    {
        if (Request==Press && Current.Hilt.X<0.)
        {
            // Charge is replicated before the host starts a heavy. Let
            // that gather take over without dropping the hand to idle.
            const double Lead=Prepare*(1.-Ease(.04,.63,Frame.Charging));
            const auto& Draw=SlashRight[1].Line;
            Current.Hilt=FMath::Lerp(Current.Hilt,Draw.Hilt,.51*Lead);
            Current.Edge=FMath::Lerp(Current.Edge,Draw.Edge,.29*Lead);
            Current.Spine.Y+=5.*Lead;
            Current.Load.Z+=3.*Lead;
        }
        else if (Request==Raise)
        {
            Current.Guard=FMath::Lerp(Current.Guard,Wall.Guard,.61*Prepare);
            Current.Face=FMath::Lerp(Current.Face,Wall.Face,.61*Prepare);
            Current.Pitch=FMath::Lerp(Current.Pitch,Wall.Pitch,.61*Prepare);
            Current.Spine.Z+=4.*Prepare;
            Current.Load.Z+=3.*Prepare;
        }
        else if (Request==Roll)
        {
            Current.Spine.Z+=8.*Prepare;
            Current.Load.Z+=4.5*Prepare;
            Current.Guard+=FVector(6.,0.,3.)*Prepare;
            Current.Hilt+=FVector(-5.,0.,3.)*Prepare;
        }
    }
    // Bring the knees up through the pivot. Delay the deep crouch until
    // the front boot is coming down to catch the weight.
    if (Play==ReturnCut)
        Current.Load.Z-=18.*Ease(38.,112.,FMath::Abs(CounterYaw))*Window(.012,.068,.081,.139,T);
    const double CatchUp=1.-Ease(.0,.116,LocalNow-DropAt);
    Drop=DropFrom*CatchUp;
    if (Drop>0.)
    {
        InAir=FMath::Max(InAir,CatchUp);
        if (Play==Guard || Play==Ready) Turn+=DropYaw*CatchUp;
    }
    Settle(Frame,Current);
    // A stance change can start a separate planting step on the
    // shield side. Keep the airborne heel above that new step.
    if (Drop>0.) Lift+=DropLift*CatchUp;
    Last=Current;
    Evaluated=LocalNow;
    return Current;
}

// The block happens as soon as the input is accepted. The feet can finish
// their weight transfer afterwards. Keep one sole fixed in the world while
// the other takes a small step, including on the way back to ready.
void FSwordMotion::Settle(const FBladePose& Frame,FSwordLine& Line)
{
    const auto Step=Steps(Action);
    const bool Recover=Frame.Kick<0. && BladeRules::Swing(Action) && BladeRules::PoseTime(Action,Frame.Time)>=Step.Recover;
    if ((!Recover && Action!=BladeRules::Ready && Action!=BladeRules::Guard) || Frame.Down || Frame.Aid ||
        Frame.Speed>14 || Stand<.985)
    {
        Fixed=false;
        Stepping=-1;
        return;
    }
    const bool Guarding=Action==BladeRules::Guard ||
        (Frame.Reaction==BladeRules::Ring && Frame.CatchAge<.54) ||
        (Frame.Reaction==BladeRules::Catch && Frame.CatchAge<.36);
    const auto& Target=Guarding?Wall:Frame.Charging>.24?GatherLine:Intent>.45?ReadyLine:TrailLine;
    const auto Base=Target.Base;
    const FVector Spot[]={
        Frame.World.TransformPosition({-Base.Z,Base.X,0}),
        Frame.World.TransformPosition({ Base.Z,Base.Y,0})};
    if (!Fixed || First)
    {
        for (int I=0;I<2;++I)
        {
            Hold[I]=First || FVector::Dist2D(Feet[I],Spot[I])>86.?Spot[I]:Feet[I];
            Hold[I].Z=Spot[I].Z;
        }
        Fixed=true;
        Stepping=-1;
    }
    if (Stepping>=0 && LocalNow>=StepAt+StepLength)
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
        Replant|=FVector::Dist2D(Hold[I],Spot[I])>88. || (I?Local.X<-3.:Local.X>3.);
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
            StepAt=LocalNow;
            StepLength=FMath::Clamp((Guarding?.084:Recover?.074:.123)+Gap*.0025,.105,Recover?.176:.219);
            Leaving=Hold[I];
            Landing=Spot[I];
            break;
        }
    }
    if (Stepping<0) return;
    const double U=Ease(0.,StepLength,LocalNow-StepAt);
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
        return Rotate(FVector::ZAxisVector,8.*Tuck+DropYaw*(1.-Ease(0.,.116,LocalNow-DropAt)))*
            Rotate(FVector::XAxisVector,Turn)*
               Rotate(FVector::ZAxisVector,-10.*Tuck);
    const double TurnTime=Action==Light1?OpeningContact:
        GuardFromKick?.174:.132;
    const double Age=Action==Ready?LocalNow-SwitchAt:Frame.Time;
    const double Aim=Action==ReturnCut?0.:CounterYaw*(1.-Ease(0.,TurnTime,Age));
    if (Action==Heavy && Frame.LinkedFrom==Leap)
    {
        const double CarryOver=1.-Ease(0.,.072,Frame.Time);
        return Rotate(FVector::ZAxisVector,Aim+14.*Bank)*
            Rotate(FVector::YAxisVector,-21.*CarryOver-24.*Bank)*
            Rotate(FVector::XAxisVector,Turn)*Rotate(FVector::ZAxisVector,-34.*CarryOver-11.*Bank);
    }
    if (Action==Leap)
    {
        const double Drift=-11.+19.*Ease(.195,.908,PoseTime(Action,Frame.Time));
        return Rotate(FVector::ZAxisVector,Aim+Drift*Bank)*Rotate(FVector::YAxisVector,-89.*Bank)*
               Rotate(FVector::ZAxisVector,Turn-145.*Bank);
    }
    return Rotate(FVector::ZAxisVector,Aim+Turn);
}

FVector FSwordMotion::Foot(const FBladePose& Frame,const FSwordLine& Line,int Side,double Sole,double& Pitch,double& Roll)
{
    using namespace BladeRules;
    const bool Right=Side<0;
    const int Id=Right?0:1;
    const double T=PoseTime(Frame.Move,Frame.Time);
    const auto Step=[&](const FSwordLine& Form)
    {
        return FVector(Side*Form.Base.Z,Right?Form.Base.X:Form.Base.Y,Sole);
    };
    FVector Goal=Step(Line);
    const auto Stride=Steps(Action);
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
        const bool Leading=Right==(Frame.RollFrom<=32.f);
        const double Drive=Window(.023,.125,.197,.296,T);
        const double Reach=Window(.237,.347,.378,.481,T);
        Goal.X-=Side*Tuck*4.;
        Goal.Y+=Tuck*8.+(Leading?10.:-21.)*Drive+(Leading?12.:-7.)*Reach;
        if (!First && T<.08)
        {
            FVector Boot=Frame.World.InverseTransformPosition(Planted[Id]);
            Boot.Z=Sole;
            if (Boot.Size2D()<105.)
            {
                Boot.X=Side*FMath::Max(-3.,Side*Boot.X);
                Goal=FMath::Lerp(Boot,Goal,Ease(.006,.086,T));
            }
        }
        Pitch=23.*Tuck+(Leading?-9.:17.)*Drive-(Leading?12.:0.)*Reach;
    }
    else if (Action==Leap || Action==Heavy)
    {
        Pitch=InAir*(Action==Leap?40.:28.);
        if (Action==Heavy) Goal.Y+=InAir*(Right?11.:-25.);
        if (!First && T<(Action==Leap?.213:.139))
        {
            // Use the lead boot for support as the hips pass over it.
            // In the running takeoff the right foot takes the last step
            // and drives up. The heavy cut jumps straight off the left.
            FVector Origin=Frame.World.InverseTransformPosition(Planted[Id]);
            Origin.Z=Sole;
            if (Origin.Size2D()<175.)
            {
                if (Action==Leap && Right)
                {
                    const double StepOut=Ease(0.,.125,T);
                    const double Push=Ease(.149,.213,T);
                    const double Advance=Frame.Travel*.156/ReleaseStep(Leap);
                    const FVector Plant=Frame.World.InverseTransformPosition(
                        Takeoff.TransformPosition(FVector(-22.,Advance+8.,Sole)));
                    Goal=FMath::Lerp(FMath::Lerp(Origin,Plant,StepOut),Goal,Push);
                    Goal.Z=Sole;
                    Raise+=76.*StepOut*(1.-StepOut);
                    Pitch+=64.*StepOut*(1.-StepOut);
                }
                else
                {
                    const double Out=Action==Leap?Ease(.105,.213,T):Ease(Right?.0:.057,.139,T);
                    Goal=FMath::Lerp(Origin,Goal,Out);
                    Raise+=(Action==Leap?48.:Right?57.:24.)*Out*(1.-Out);
                    Pitch+=54.*Out*(1.-Out);
                }
            }
        }
        // Open once for the landing, then leave both soles in place.
        if (T>=Stride.Plant) Goal={Side*Stride.Base.Z,Right?Stride.Base.X:Stride.Base.Y,Sole};
    }
    else if (Action==Light4 && Frame.Kick>=0.)
    {
        // Tip the toe back. The front sole meets the bark just ahead of the push.
        const double K=Frame.Kick;
        const double Plant=Window(.012,.088,.113,.218,K);
        const double Fold=Window(.083,.171,.192,.255,K);
        if (Right)
        {
            Goal=FMath::Lerp(Goal,FVector(-14.,88.,Sole),Plant);
            Goal.Y-=16.*Fold;
            Pitch=-64.*Plant+24.*Fold;
        }
        else
        {
            Goal.Y+=11.*Fold;
            Pitch=37.*InAir;
        }
    }
    else if (Action==Light4 && !First && T<.111)
    {
        // Unwind the hip turn under the supporting foot until liftoff.
        const FVector Origin=Frame.World.InverseTransformPosition(Planted[Id]);
        const FVector Pivot(Line.Load.X,Line.Load.Y,Sole);
        const auto Local=Pivot+Orientation(Frame).UnrotateVector(Origin-Pivot);
        Goal=FMath::Lerp(Local,Goal,Right?Ease(0.,.063,T):Ease(.038,.111,T));
        Goal.Z=Sole;
        Pitch=Raise*.91;
    }
    else if (Swing(Action) && T>=Stride.Plant)
    {
        Goal={Side*Stride.Base.Z,Right?Stride.Base.X:Stride.Base.Y,Sole};
    }
    else if ((Action==Light1 || Action==Light2 || Action==Light3 || Action==Thrust ||
              Action==Riposte || Action==ReturnCut || Action==Dash) && !First)
    {
        // Interpolate a lift in world space so the stance foot doesn't skate
        // with the capsule. Never request movement or bypass collision here.
        // In the riposte the lead foot changes between the shield jab
        // and the thrust. Plant the left under the jab, drive off it once.
        const bool Jab=Action==Riposte && T<.146;
        const bool Thrusting=Action==Riposte && !Jab;
        const bool Lead=(Action==Light2 || Jab)!=Right;
        const double Stop=ReleaseStep(Action);
        const double Duration=FMath::Max(.05,Stop);
        const bool Far=Frame.Travel>76.;
        const double Begin=Thrusting?(Lead?.146:.211):Lead?0.:Duration*(Far?.04:.45);
        const double End=Thrusting?(Lead?.259:.314):Lead?Duration*.98:Jab?.135:Stride.Plant;
        const double Progress=Ease(Begin,End,T);
        const FVector JabFoot(Side*22.,Right?-31.:38.,Sole);
        Goal=Jab?JabFoot:FVector(Side*Stride.Base.Z,Right?Stride.Base.X:Stride.Base.Y,Sole);
        if (T<End && FVector::DistSquared(Planted[Id],Takeoff.GetLocation())<FMath::Square(215.))
        {
            const FVector Origin=Thrusting?JabFoot:Frame.World.InverseTransformPosition(Planted[Id]);
            const double Left=Frame.Travel*FMath::Max(0.,1.-T/Duration);
            const FVector Dest=Goal+FVector(0,Left,0);
            Goal=FMath::Lerp(Origin,Dest,Progress);
            Goal.Z=Sole;
            const double Gap=FVector::Dist2D(Origin,Dest);
            Raise=4.*Progress*(1.-Progress)*FMath::Clamp(Gap*.19,4.,Far && !Thrusting?19.:Lead?14.:10.);
            Pitch=Raise*FMath::Lerp(1.43,-.57,Progress);
            if (Action==ReturnCut && FMath::Abs(CounterYaw)>.01)
            {
                // Keep each boot on its own side during the pivot. Bring
                // the leading foot under the blade just before contact.
                const auto Axis=FVector::ZAxisVector;
                const auto Local=FQuat(Axis,FMath::DegreesToRadians(-Turn)).RotateVector(Goal);
                const auto Take=Takeoff.InverseTransformPosition(Planted[Id]);
                const auto StartFoot=FQuat(Axis,FMath::DegreesToRadians(-CounterYaw)).RotateVector(Take);
                const double Arc=Ease(38.,112.,FMath::Abs(CounterYaw));
                const double StepOut=Ease(0.,Right?Stop:.16,T);
                const FVector Finish(Side*Stride.Base.Z,Right?Stride.Base.X:Stride.Base.Y,Sole);
                // Draw the knees in through the turn, then catch the weight
                // over the lead boot. Keep the original landing footprint.
                const double TuckIn=1.-.29*Window(0.,.047,.068,.119,T);
                Goal=FMath::Lerp(Local,FMath::Lerp(StartFoot,Finish,StepOut)*TuckIn,Arc);
                Goal.Z=Sole;
                const double Spring=(Right?58.:38.)*StepOut*(1.-StepOut)+2.6*Window(0.,.027,.032,.069,T);
                Raise=FMath::Lerp(Raise,Spring,Arc);
                Pitch=Raise*FMath::Lerp(1.18,-.36,StepOut);
            }
        }
    }
    // A quick shield raise can interrupt with the boot still extended.
    // Pick up the exact outgoing ankle in the unturned pose. Retraction
    // runs alongside the block and never defers the guard or parry.
    if (GuardFromKick && Drop>0.)
    {
        const auto Previous=Takeoff.InverseTransformPosition(Planted[Id]);
        const double TimeLeft=1.-FMath::Clamp((LocalNow-DropAt)/.116,0.,1.);
        const double Retract=TimeLeft*(.52+.48*TimeLeft);
        Goal.X=FMath::Lerp(Goal.X,Previous.X,Retract);
        Goal.Y=FMath::Lerp(Goal.Y,Previous.Y,Retract);
        Pitch=FMath::Lerp(Pitch,Right?-64.*Ease(29.,81.,Previous.Y):37.,Retract);
    }
    // Roll onto the ball of the driving foot as the leading knee bends.
    // Let the heel settle again before locking the footprint for recovery.
    Roll=0.;
    const double Back=Right?Stride.Base.X:Stride.Base.Y;
    if (!Fixed && Swing(Action) && Back<0. && Frame.Kick<0.)
    {
        const double Drive=Ease(18.,47.,Line.Load.Y-Back);
        const double Push=Window(Stride.Plant-.059,Stride.Plant+.014,Stride.Recover-.078,Stride.Recover-.014,T);
        Roll=31.5*Drive*Push;
    }
    Goal.Z+=Raise;
    return Goal;
}
