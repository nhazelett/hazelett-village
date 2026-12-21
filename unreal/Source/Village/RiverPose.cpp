#include "RiverPose.h"
#include "Camp.h"
#include "TrailRig.h"
#include "TrailHands.h"
#include "ValleyMovement.h"
#include "ValleyPaths.h"
#include "Engine/World.h"

using namespace ValleyRig;

void FRiverPose::Read(const ACamper& Player,const FTransform& World,float Dt,float Labor)
{
    const auto* Move=Cast<UValleyMovement>(Player.GetCharacterMovement());
    const auto* State=Player.GetWorld()->GetGameState<ACampState>();
    if (!Move || !State || !State->Field.bOpen || !Player.Slot || Player.bInWood ||
        Player.Crossing() || State->Opening.Watching(Player.Slot) || Labor>=.8f || Dt<=0.)
    {
        if (Active) *this={};
        return;
    }
    const ValleyTravel::FWater Water(Player.GetActorLocation());
    Swimming=Move->Paddling();
    if (!Swimming && !Water.Wet && Wade<.001 && (!Active || Change>=Span))
    {
        if (Active) *this={};
        return;
    }
    Active=true;
    const double D=SampleDt=FMath::Min(.07,double(Dt));
    Clock=State->ValleySeconds()+Player.Slot*1.877;
    const double Depth=Water.Wet?Water.Surface-World.GetLocation().Z:0.;
    if (Water.Wet)
    {
        Waterline=FMath::Clamp(Depth,42.,127.);
        WaterDepth=Water.Depth;
        if (Swimming)
        {
            // Sample the bed in the swimmer’s own axes on the game thread.
            // A trailing boot can still be over the bank on a steep entry.
            const auto Slope=[&](FVector D)
            {
                const auto V=World.TransformVectorNoScale(D);
                const Vale::XY Q{World.GetLocation().X*.01,World.GetLocation().Y*.01};
                const Vale::XY R{V.X*.55,V.Y*.55};
                return (Vale::Ground(Q+R)-Vale::Ground(Q-R))/1.1;
            };
            BedSlope={Slope(FVector::ForwardVector),Slope(FVector::RightVector)};
        }
    }
    const double Enter=Water.Wet && Move->IsMovingOnGround()?Ease(18.,76.,Depth):0.;
    Wade=Lag(Wade,Enter,10.,D);
    if (Swimming)
    {
        const double Speed=Player.GetVelocity().Size2D();
        Tread=Lag(Tread,1.-Ease(8.,148.,Speed),6.5,D);
        Stroke=FMath::Frac(Stroke+D*(.48+.0021*FMath::Min(257.,Speed)));
    }
}

namespace
{
const FVector TiltAxis(1,0,0),RollAxis(0,1,0),TurnAxis(0,0,1);
struct FReach
{
    FVector Wrist,Elbow,Ankle,Knee;
    FQuat Palm,Boot;
    double Grip=1.,FollowShin=0.,PointToe=0.;
};
struct FTargets
{
    FVector Hips;
    FQuat Pelvis,Chest,Head;
    FReach Side[2];
    void Set(FBody& Rig,double A) const
    {
        if (A<.001) return;
        const auto Root=Rig.Rest(TEXT("Hips"));
        const auto Neck=Rig.Rest(TEXT("Neck"));
        const auto Waist=Pivot(Pelvis,Root,Hips);
        const auto Ribs=Pivot(Chest,Root,Hips);
        const auto Collar=Pivot(Head,Neck,Ribs.TransformPosition(Neck));
        Rig.Set(TEXT("Hips"),Waist,A);
        Rig.Set(TEXT("Spine"),Pivot(FQuat::Slerp(Pelvis,Chest,.48),Root,Hips),A);
        Rig.Set(TEXT("Chest"),Ribs,A);
        Rig.Set(TEXT("TorsoL"),Ribs,A);
        Rig.Set(TEXT("TorsoR"),Ribs,A);
        Rig.Set(TEXT("Neck"),Collar,A);
        Rig.Set(TEXT("Head"),Collar,A);
        for (int I=0; I<2; ++I)
        {
            const auto& L=SideAt(I);
            const auto& Goal=Side[I];
            Rig.Set(L.Shoulder,Ribs,A);
            // Blend end targets, not independent joint positions. Re-solve
            // the two lengths even on the first and last frame of the action.
            const auto Limb=[&](bool Arm)
            {
                const auto Top=Arm?L.Upper:L.Thigh,Middle=Arm?L.Lower:L.Shin,End=Arm?L.Hand:L.Foot;
                const auto Prox=Rig.Rest(Top),Joint=Rig.Rest(Middle),Dist=Rig.Rest(End);
                const auto Sink=Arm?Ribs:Waist;
                const auto At=FMath::Lerp(Rig.At(Top),Sink.TransformPosition(Prox),A);
                const auto Target=FMath::Lerp(Rig.At(End),Arm?Goal.Wrist:Goal.Ankle,A);
                const auto Default=Arm?FVector(L.Side*.78,-1.,-.18):FVector(L.Side*.14,1.,.1);
                const auto D=(Rig.At(End)-Rig.At(Top)).GetSafeNormal();
                const auto Natural=FVector::VectorPlaneProject(Rig.At(Middle)-Rig.At(Top),D).GetSafeNormal(.01,Default);
                const auto Pole=FMath::Lerp(Natural,Arm?Goal.Elbow:Goal.Knee,A);
                const FJoint Pivoted(At,Target,Pole,(Prox-Joint).Size(),(Joint-Dist).Size(),.3);
                const auto TurnLink=[&](FName Name,FVector Start,FVector Finish,FVector P,FVector Q)
                {
                    const auto Want=Aim(Start,Finish,P,Q);
                    if (A>=.9999) return Want;
                    const auto Old=Rig.Skin(Name).GetRotation();
                    const auto Offset=FQuat::FindBetweenVectors(Old.RotateVector(Finish-Start),Q-P)*Old;
                    return Pivot(FQuat::Slerp(Offset,Want.GetRotation(),A),Start,P);
                };
                const auto TopMap=TurnLink(Top,Prox,Joint,At,Pivoted.Mid);
                const auto TipMap=TurnLink(Middle,Joint,Dist,Pivoted.Mid,Pivoted.End);
                // An unloaded hand follows the forearm. Bring the pad
                // into contact as it takes weight, then roll it off again.
                const auto GoalSpin=Arm ? FQuat::Slerp(TipMap.GetRotation(),Goal.Palm,Goal.Grip) : Goal.Boot;
                auto Spin=FQuat::Slerp(Rig.Skin(End).GetRotation(),GoalSpin,A);
                if(!Arm && Goal.FollowShin>0.)
                {
                    // Follow the actual knee plane even during the blend
                    // off the ground. The sole rolls with the folded leg
                    // instead of staying level as the ankle swings sideways.
                    const FVector UpLeg=(Pivoted.Mid-Pivoted.End).GetSafeNormal();
                    const FVector Along=FVector::VectorPlaneProject(Pivoted.Mid-At,UpLeg);
                    if(Along.SizeSquared()>1.)
                    {
                        const auto Neutral=FRotationMatrix::MakeFromZY(UpLeg,Along).ToQuat();
                        Spin=FQuat::Slerp(Spin,Neutral*Arc(TiltAxis,-Goal.PointToe),Goal.FollowShin);
                    }
                }
                const auto Last=Pivot(Spin,Dist,Pivoted.End);
                Rig.Set(Top,TopMap);
                Rig.Set(Middle,TipMap);
                Rig.Set(End,Last);
                if (Arm) Rig.Set(L.Cuff,TipMap);
                else
                {
                    Rig.Set(L.Rise,TopMap);
                    Rig.Set(L.Knee,TipMap);
                    Rig.Set(L.Toe,Last);
                }
            };
            Limb(true);
            Limb(false);
        }
    }
};

// A relaxed surface breaststroke. Reach, open the palms, sweep to the ribs,
// gather the knees, kick and coast. When input stops the feet sink and
// scissor alternately while the hands scull just under the surface.
FTargets InWater(const FRiverPose& M,const FBody& Rig,bool Small,double Blend)
{
    FTargets P;
    const auto Hip=Rig.Rest(TEXT("Hips"));
    const auto Neck=Rig.Rest(TEXT("Neck"));
    const double T=M.Stroke;
    const double Idle=M.Tread;
    const double Stage=UE_TWO_PI*T;
    const double Open=Ease(.12,.36,T)*(1.-Ease(.36,.61,T));
    const double Catch=Ease(.26,.54,T)*(1.-Ease(.52,.81,T));
    const double Gather=Ease(.29,.59,T)*(1.-Ease(.585,.79,T));
    const double Kick=Ease(.52,.69,T)*(1.-Ease(.69,.875,T));
    const double Inhale=Ease(.17,.5,T)*(1.-Ease(.51,.82,T));
    const double Rock=FMath::Sin(Stage);
    const double Bob=FMath::Lerp(-.8+Inhale*4.8,1.4*Rock,Idle);
    const double Tilt=FMath::Lerp(-69.+19.*Inhale,-14.+Rock*4.,Idle);
    P.Pelvis=Arc(RollAxis,Idle*4.*Rock)*Arc(TiltAxis,Tilt-5.);
    P.Chest=Arc(RollAxis,Idle*4.*Rock)*Arc(TiltAxis,Tilt);
    P.Head=Arc(TurnAxis,Idle*6.*FMath::Sin(.97*M.Clock))*Arc(TiltAxis,FMath::Lerp(-24.+16.*Inhale,-5.,Idle));
    P.Hips={Idle*2.5*Rock,FMath::Lerp(-26.,-5.,Idle),M.Waterline+3.5+Bob-P.Chest.RotateVector(Neck-Hip).Z};
    for (int I=0;I<2;I++)
    {
        const auto& L=SideAt(I);
        const double S=L.Side;
        auto& B=P.Side[I];
        const auto Arm=P.Hips+P.Chest.RotateVector(Rig.Rest(L.Upper)-Hip);
        const auto Thigh=P.Hips+P.Pelvis.RotateVector(Rig.Rest(L.Thigh)-Hip);
        const double Reach=Small?45.:51.;
        const FVector Pull(S*(14.+42.*Open-5.*Catch),Arm.Y+Reach-34.*Catch-19.*Open,
            M.Waterline-3.-14.*Catch-6.5*Open);
        const auto Cycle=Stage+S*.41;
        const FVector Paddle(S*(41.+11.*FMath::Sin(Cycle)),Arm.Y+19.+13.*FMath::Cos(Cycle),
            M.Waterline-8.+3.5*FMath::Sin(2.*Cycle));
        B.Wrist=FMath::Lerp(Pull,Paddle,Idle);
        B.Elbow={S*(.97+Open*.45),-.6,-.56-1.1*Catch};
        // Glide with the palm flat. Angle it back on the catch, then
        // bring the fingers together and slice forward under the chin.
        const FOpenHand Hand(Small,S);
        const auto Out=Hand.Face({S*(-.09+.83*Open-.36*Catch),1.-.43*Open,-.10-.58*Catch-.3*Open},
            {S*(.12+.32*Open),-.1-.96*Catch,-1.+.64*Catch});
        const auto Scull=Hand.Face({S*(.21+.43*FMath::Cos(Cycle)),1.,-.21},
            {S*.46*FMath::Sin(Cycle),-.26*FMath::Cos(Cycle),-1.});
        B.Palm=FQuat::Slerp(Out,Scull,Idle);
        const FVector Frog=Thigh+FVector(S*(4.+Gather*26.+Kick*14.),-(Small?77.:84.)+51.*Gather+17.*Kick,
            -7.-9.*Gather+5.*Kick);
        const FVector Tread=Thigh+FVector(S*(10.+7.*Rock),-19.+S*18.*Rock,-43.+S*11.*FMath::Cos(Stage));
        B.Ankle=FMath::Lerp(Frog,Tread,Idle);
        // The toe can hang a full boot length beneath a pointed ankle.
        // Fold the knees over a rising bed. Keep the same capsule and
        // physical surface height when the legs start to take the weight.
        const double Bank=FMath::Clamp(B.Ankle.X*M.BedSlope.X+B.Ankle.Y*M.BedSlope.Y
            +26.*M.BedSlope.Size(),0.,19.);
        B.Ankle.Z=FMath::Max(M.Waterline-M.WaterDepth+(Small?25.:28.)+Bank,B.Ankle.Z);
        // On push-off the heel leaves the bed before the toe points.
        // Target blending brings this short knee tuck in from zero.
        B.Ankle.Z+=11.*(1.-Ease(.365,.835,Blend))*(1.-Ease(110.,140.,M.WaterDepth));
        // Roll both feet out on the catch and trail the toes through the
        // glide. Treading has its own alternating kick. Never feed a
        // breaststroke catch to a hanging leg as the swimmer slows down.
        const double Scissor=S*FMath::Sin(Stage+.48);
        B.Knee={S*(.72+Gather*(1.-Idle)),.66+.6*Idle,-1.+Idle};
        const double Yaw=FMath::Lerp(4.+50.*Gather+16.*Kick,12.+6.*Scissor,Idle);
        const double Pitch=FMath::Lerp(-103.+59.*Gather,-51.+9.*Scissor,Idle);
        B.Boot=Arc(TurnAxis,-S*Yaw)*Arc(TiltAxis,Pitch);
        B.FollowShin=Ease(.02,.78,Blend)*FMath::Lerp(.74,.93,Idle);
        B.PointToe=FMath::Lerp(34.-42.*Gather+3.*Kick,22.+9.*Scissor,Idle);
    }
    return P;
}
}

void FRiverPose::Apply(FCompactPose& Pose,bool Small)
{
    if (!Active) return;
    const int32 Count=Pose.GetNumBones();
    const bool Target=Swimming;
    if (Prior.Num()!=Count || Smaller!=Small)
    {
        Smaller=Small;
        Prior.SetNum(Count);
        From.Reset();
        Was=Target;
    }
    if (Target!=Was)
    {
        From=Prior;
        Change=0.;
        Span=Target?.34:.265;
        Was=Target;
    }
    Change+=SampleDt;
    const double Mix=From.Num()==Count?Ease(0.,Span,Change):1.;
    if (Target && Mix<1.)
        for (int J=0;J<Count;++J) Pose[FCompactPoseBoneIndex(J)]=From[J];
    if (Target || Wade>.001)
    {
        FBody Rig(Pose);
        if (!Rig.Index(TEXT("Hips")).IsValid() || !Rig.Index(TEXT("HandR")).IsValid()) return;
        if (!Target && Wade>.001)
        {
            // A little extra balance while the water is below the waist.
            for (int I=0;I<2;++I)
            {
                const auto& L=SideAt(I);
                const auto Shoulder=Rig.At(L.Upper);
                const auto Elbow=Rig.At(L.Lower);
                const auto Wing=Arc(RollAxis,-L.Side*Wade*(16.+3.*FMath::Sin(Clock*2.2+L.Side)));
                const auto Lift=Pivot(Wing,Shoulder,Shoulder+TurnAxis*Wade);
                const auto Bend=Pivot(Arc(TiltAxis,Wade*12.),Elbow,Elbow)*Lift;
                Rig.Offset(L.Upper,Lift);
                for (auto J:{L.Lower,L.Cuff,L.Hand}) Rig.Offset(J,Bend);
            }
        }
        if (Target) InWater(*this,Rig,Small,Mix).Set(Rig,Mix);
    }
    for(int J=0;J<Count;++J)
    {
        auto& Link=Pose[FCompactPoseBoneIndex(J)];
        if (!Target && Mix<1.) Link.BlendWith(From[J],float(1.-Mix));
        Prior[J]=Link;
    }
}
