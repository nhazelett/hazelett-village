#include "Thorns.h"
#include "CampFitting.h"
#include "SwordMotion.h"
#include "SwordGrip.h"
#include "BoneContainer.h"

namespace
{
FTransform Carry(FQuat Rotation,FVector From,FVector To)
{
    return FTransform(Rotation,To-Rotation.RotateVector(From));
}

FQuat TurnAxis(FVector Axis,double Degrees)
{
    return FQuat(Axis,FMath::DegreesToRadians(Degrees));
}

// A toe joint alone misses the curved end of the boot on takeoff and the
// back of the heel on landing. Trace the rigid sole's lower edge in cm.
// Driven steps have a separate toe hinge and do not use this outline.
double BootFloor(const FTransform& Skin,int Side,bool Portrait)
{
    static const FVector Small[]={
        {13.4,-10.1,-1.8},{16.3,-10.1,-1.8},{15.8,12.8,-1.8},{11.3,14.4,-1.61},
        {20.1,14.65,-1.61},{13.3,16.55,-1.14},{15.7,17.1,-1.},{17.4,16.96,-1.04},
        {17.75,-9.45,-1.8},{10.16,9.48,-1.8},{10.71,12.31,-1.79},{17.06,16.95,-1.01}};
    static const FVector Large[]={
        {17.1,-12.95,-2.},{20.,-12.95,-2.},{20.5,14.2,-2.},{14.95,16.9,-1.72},
        {25.35,17.3,-1.61},{17.1,19.24,-1.14},{19.95,19.74,-1.12},{21.2,19.75,-1.05},
        {22.44,-12.14,-2.},{27.67,9.42,-2.},{13.81,14.09,-1.99},{19.97,19.72,-1.12}};
    static_assert(UE_ARRAY_COUNT(Small)==UE_ARRAY_COUNT(Large));
    auto Up=Skin.InverseTransformVectorNoScale(FVector::ZAxisVector);
    Up.X*=Side;
    double Low=UE_DOUBLE_BIG_NUMBER;
    for (const auto& Point:(Portrait?Small:Large)) Low=FMath::Min(Low,Up.Dot(Point));
    return Skin.GetLocation().Z+Low;
}

struct FChain
{
    FTransform Proximal,Distal;
    FVector End;
};

// Analytic elbow/knee. Respect the two bind lengths including the grip
// offset on the hand. Keep a little flex at full extension.
FChain Chain(FVector Upper,FVector Lower,FVector End,FVector Pivot,FVector Target,FVector Pole)
{
    const double A=(Lower-Upper).Size(),B=(End-Lower).Size();
    const FVector Direction=(Target-Pivot).GetSafeNormal();
    const double Reach=FMath::Clamp((Target-Pivot).Size(),FMath::Abs(A-B)+1.,A+B-.3);
    const double Along=(A*A-B*B+Reach*Reach)/(2.*Reach);
    FVector Bend=FVector::VectorPlaneProject(Pole,Direction).GetSafeNormal();
    if (Bend.IsNearlyZero()) Bend=FVector::CrossProduct(Direction,FVector::UpVector).GetSafeNormal();
    const FVector Corner=Pivot+Direction*Along+Bend*FMath::Sqrt(FMath::Max(0.,A*A-Along*Along));
    const FVector Goal=Pivot+Direction*Reach;
    const auto Base=FQuat::FindBetweenNormals((Lower-Upper).GetSafeNormal(),(Corner-Pivot).GetSafeNormal());
    const auto Tip=FQuat::FindBetweenNormals((End-Lower).GetSafeNormal(),(Goal-Corner).GetSafeNormal());
    return {Carry(Base,Upper,Pivot),Carry(Tip,Lower,Corner),Goal};
}

// Place the elbow on its reach circle. Swivel it toward a comfortable
// grip before asking the wrist to bend. The small return toward the pole
// keeps the elbow on the same side through a thrust along the forearm.
struct FHold
{
    FVector Elbow,Wrist,Grip;
    FQuat Hand;
};

FHold HoldTool(const FVector& Shoulder,const FVector& Goal,const FVector& Pole,const FVector& Shaft,
    const FQuat& BindGrip,double A,double B,double C,FSwordMotion& Flow,int Id)
{
    const auto Ahead=(Goal-Shoulder).GetSafeNormal(UE_SMALL_NUMBER,FVector::YAxisVector);
    const auto Across=FVector::VectorPlaneProject(Pole,Ahead).GetSafeNormal(UE_SMALL_NUMBER,FVector::XAxisVector);
    const auto Tangent=Ahead.Cross(Across);
    // Let the sword hand extend for a straight thrust. A static carry and
    // the shield arm retain the smaller range even at full speed.
    const double Reach=Id?0.:1.-Flow.Resting;
    // Let the elbow open and share the turn with the wrist.
    const bool Cut=!Id && BladeRules::Swing(Flow.Action);
    const double MaxBend=FMath::DegreesToRadians(Id?29.:Flow.Action==BladeRules::Dodge?51.:35.+3.*Reach);
    double Bend=0.;
    FVector Corner=Shoulder,Grip=Goal,Out=Ahead;
    double Theta=0.;
    for (int Pass=0;Pass<3;++Pass)
    {
        // The forearm and the short wrist-to-palm link form a triangle.
        const double Chord=FMath::Sqrt(B*B+C*C+2.*B*C*FMath::Cos(Bend));
        const double D=FMath::Clamp((Goal-Shoulder).Size(),FMath::Abs(A-Chord)+1.,A+Chord-.36-2.45*Reach);
        const double Along=(A*A-Chord*Chord+D*D)/(2.*D);
        const double Radius=FMath::Sqrt(FMath::Max(0.,A*A-Along*Along));
        const auto Centre=Shoulder+Ahead*Along;
        Grip=Shoulder+Ahead*D;
        if (!Pass)
        {
            for (int J=0;J<3;++J)
            {
                const double S=FMath::Sin(Theta),K=FMath::Cos(Theta);
                const double Error=(Grip-Centre-Radius*(Across*K+Tangent*S)).Dot(Shaft)/Chord;
                const double Rate=(Across*S-Tangent*K).Dot(Shaft)*Radius/Chord;
                const double Penalty=(Cut?.022:.036)+.036*Flow.Resting;
                const double MaxTurn=(Cut?1.06:.92)-(Id?.23:.37)*Flow.Resting;
                Theta=FMath::Clamp(Theta-(Error*Rate+Penalty*Theta)/(Penalty+Rate*Rate),-MaxTurn,MaxTurn);
            }
            if (!Flow.First) Theta=FMath::FInterpConstantTo(Flow.Swivel[Id],Theta,Flow.Delta,Cut?16.:11.);
            Flow.Swivel[Id]=Theta;
        }
        Corner=Centre+Radius*(Across*FMath::Cos(Theta)+Tangent*FMath::Sin(Theta));
        Out=(Grip-Corner).GetSafeNormal();
        if (Pass<2)
        {
            const double Cos=FMath::Clamp(Out.Dot(Shaft),-1.,1.);
            Bend=FMath::Clamp(FMath::Asin(Cos)+FMath::Asin(Cos*C/B),-MaxBend,MaxBend);
        }
    }

    // Solve in the plane of the closed fingers. Near a straight thrust
    // the shaft can line up exactly with the arm. Continue the existing
    // turn through that point instead of flipping the elbow upside down.
    auto Pad=FVector::VectorPlaneProject(Out,Shaft);
    // During the shoulder roll the blade passes from trailing behind
    // the hand to leading it. Carry the fist through this half turn.
    const bool Rolling=!Id && Flow.Tuck>0.;
    // Transport the palm with the shaft through a turn. Projecting the old
    // knuckles directly onto a nearly parallel new blade can reverse the hand.
    const bool CarryTurn=BladeRules::Swing(Flow.Action);
    const auto Prior=CarryTurn && !Flow.First && !Flow.Shafts[Id].IsNearlyZero()?
        FQuat::FindBetweenNormals(Flow.Shafts[Id],Shaft).RotateVector(Flow.Knuckles[Id]):Flow.Knuckles[Id];
    const auto Former=FVector::VectorPlaneProject(Prior,Shaft);
    if (!Flow.First && Former.SizeSquared()>.025)
    {
        const auto Old=Former.GetSafeNormal();
        const double Angle=FMath::Atan2(Shaft.Dot(Old.Cross(Pad)),Old.Dot(Pad));
        const double Range=FMath::SmoothStep(.08,.72,Pad.Size());
        const double Sweep=Flow.Delta*(19.+15.*Range);
        const double Limit=Rolling?Sweep:CarryTurn?Flow.Delta*39.:FMath::Max(Sweep,FMath::Abs(Angle)-1.5+1.5*Range);
        Pad=FQuat(Shaft,FMath::Clamp(Angle,-Limit,Limit)).RotateVector(Old);
    }
    if (!Pad.Normalize()) Pad=Shaft.Cross(Tangent).GetSafeNormal(UE_SMALL_NUMBER,Across);
    Flow.Knuckles[Id]=Pad;
    Flow.Shafts[Id]=Shaft;

    // Let the elbow share the reach when the ideal handle lies beyond
    // the wrist's range. Preserve both bone lengths and the blade angle.
    const auto Span=Pad*(C+B*FMath::Cos(Bend))+Shaft*(B*FMath::Sin(Bend));
    const auto Next=FMath::Lerp(Corner,Grip-Span,.82);
    auto Upper=(Next-Shoulder).GetSafeNormal(UE_SMALL_NUMBER,Ahead);
    const auto Previous=Flow.UpperArm[Id];
    if ((Rolling || CarryTurn) && !Flow.First && !Previous.IsNearlyZero())
    {
        const auto Swing=FQuat::FindBetweenNormals(Previous,Upper);
        const double Limit=Flow.Delta*(Rolling?32.:43.);
        const double Angle=Swing.GetAngle();
        if (Angle>Limit) Upper=FQuat::Slerp(FQuat::Identity,Swing,Limit/Angle).RotateVector(Previous);
    }
    Flow.UpperArm[Id]=Upper;
    Corner=Shoulder+A*Upper;
    Grip=Corner+Span;
    const auto Hand=FRotationMatrix::MakeFromZX(Shaft,Pad).ToQuat()*BindGrip.Inverse();
    return {Corner,Grip-C*Pad,Grip,Hand};
}

// Turn the forearm into the cut without changing the hilt or point path.
// The elbow lies on the intersection of two spheres (the arm lengths).
// Restrict its circle to the arc inside the wrist's bend limit.
void TurnCut(FHold& Hold,const FVector& Shoulder,const FVector& Axis,double Degrees)
{
    if (FMath::IsNearlyZero(Degrees)) return;
    const double A=FVector::Dist(Hold.Elbow,Shoulder),B=FVector::Dist(Hold.Wrist,Hold.Elbow);
    const auto ToPalm=Hold.Grip-Hold.Wrist;
    const double Limit=B*FMath::Cos(FMath::DegreesToRadians(37.98));
    const auto Try=[&](double Angle,FHold& Result)
    {
        const auto Arc=TurnAxis(Axis,Angle);
        const auto Palm=Arc.RotateVector(ToPalm);
        const auto Wrist=Hold.Grip-Palm;
        const auto Reach=Wrist-Shoulder;
        const double Length=Reach.Size();
        if (Length<=FMath::Abs(A-B) || Length>=A+B) return false;
        const auto N=Reach/Length;
        const double Along=(A*A-B*B+Length*Length)/(2.*Length);
        const double Radius=FMath::Sqrt(FMath::Max(0.,A*A-Along*Along));
        const auto Centre=Shoulder+N*Along;
        auto Side=FVector::VectorPlaneProject(Hold.Elbow-Centre,N);
        if (!Side.Normalize()) return false;
        const auto Pad=Palm.GetSafeNormal();
        const auto Ideal=FVector::VectorPlaneProject(-Pad,N);
        const double Need=Limit-(Length-Along)*N.Dot(Pad);
        if (Radius*Side.Dot(Ideal)<Need)
        {
            const double Span=Radius*Ideal.Size();
            if (Span<Need || Span<UE_SMALL_NUMBER) return false;
            const auto Best=Ideal.GetSafeNormal();
            auto Bend=FVector::VectorPlaneProject(Side,Best);
            if (!Bend.Normalize()) return false;
            const double Cos=Need/Span;
            Side=Best*Cos+Bend*FMath::Sqrt(FMath::Max(0.,1.-Cos*Cos));
        }
        Result={Centre+Radius*Side,Wrist,Hold.Grip,Arc*Hold.Hand};
        return true;
    };
    FHold Turned=Hold;
    if (!Try(Degrees,Turned))
    {
        // A shortened reach on either rig can leave only part of the turn.
        double Low=0.,High=Degrees;
        for (int Step=0;Step<8;++Step)
        {
            const double Mid=.5*(Low+High);
            if (Try(Mid,Turned)) Low=Mid;
            else High=Mid;
        }
    }
    Hold=Turned;
}

// Turning across the body can tuck a sleeve through the ribcage, especially
// the elbow behind the shield. Keep the elbow outside the curved flank in
// chest space. Leave room for the forearm to cross in front of the sternum.
void FitSleeve(FHold& Hold,FQuat& Tool,const FVector& Shoulder,const FVector& Chest,
    const FVector& Outward,const FVector& Front,bool Sword)
{
    const auto Upper=Hold.Elbow-Shoulder;
    const double Lateral=Upper.Dot(Outward);
    const double Width=(Shoulder-Chest).Dot(Outward)+6.;
    const double Depth=(Hold.Elbow-Chest).Dot(Front)/30.;
    const double Need=Width*(1.-Depth*Depth)-(Hold.Elbow-Chest).Dot(Outward);
    if (Need<=-2.) return;
    // Ease in over four cm. Move on the upper arm sphere, then aim the
    // forearm and everything in the hand as one rigid piece.
    const double Spread=Lateral+(Need>=2.?Need:FMath::Square(Need+2.)*.125);
    const double Radius=FMath::Sqrt(FMath::Max(0.,Upper.SizeSquared()-Spread*Spread));
    const auto Across=(Upper-Outward*Lateral).GetSafeNormal(UE_SMALL_NUMBER,Front);
    const auto Elbow=Shoulder+Outward*Spread+Across*Radius;
    const auto Pivot=Hold.Grip+Tool.RotateVector(Sword?FVector(0,0,65.):-SwordGrip::Bar());
    auto Turn=FQuat::FindBetweenNormals((Pivot-Hold.Elbow).GetSafeNormal(),(Pivot-Elbow).GetSafeNormal());
    if (!Sword) Turn=FQuat::Slerp(FQuat::Identity,Turn,.65);
    Hold.Grip=Elbow+Turn.RotateVector(Hold.Grip-Hold.Elbow);
    Hold.Wrist=Elbow+Turn.RotateVector(Hold.Wrist-Hold.Elbow);
    Hold.Elbow=Elbow;
    Hold.Hand=Turn*Hold.Hand;
    Tool=Turn*Tool;
}

// Both character rigs have the same named joints under a common mesh root.
// Convert a bind-space skin transform back through that root exactly once.
struct FBody
{
    FCompactPose& Pose;
    const FBoneContainer& Bones;
    const FCompactPoseBoneIndex Root{0};
    const FTransform Base,Inverse;
    explicit FBody(FCompactPose& P):Pose(P),Bones(P.GetBoneContainer()),
        Base(Bones.GetRefPoseTransform(Root)),Inverse(Pose[Root].Inverse()) {}
    FCompactPoseBoneIndex Index(FName Name) const
    {
        const int32 Id=Bones.GetPoseBoneIndexForBoneName(Name);
        if (Id<=0) return FCompactPoseBoneIndex(INDEX_NONE);
        const auto J=Bones.MakeCompactPoseIndex(FMeshPoseBoneIndex(Id));
        return J.IsValid() && Bones.GetParentBoneIndex(J)==Root ? J:FCompactPoseBoneIndex(INDEX_NONE);
    }
    FTransform Rest(FCompactPoseBoneIndex J) const { return Bones.GetRefPoseTransform(J)*Base; }
    FVector Bind(FName Name) const
    {
        const auto J=Index(Name);
        return J.IsValid()?Rest(J).GetLocation():FVector::ZeroVector;
    }
    FVector Seat(FName Name,const FTransform& Map,double Alpha=1.)
    {
        const auto J=Index(Name);
        if (!J.IsValid()) return FVector::ZeroVector;
        const auto At=Rest(J)*Map*Inverse;
        if (Alpha>=.9999) Pose[J]=At;
        else if (Alpha>.0001) Pose[J].BlendWith(At,float(Alpha));
        return (Pose[J]*Pose[Root]).GetLocation();
    }
    FVector At(FName Name) const
    {
        const auto J=Index(Name);
        return J.IsValid()?(Pose[J]*Pose[Root]).GetLocation():FVector::ZeroVector;
    }
    FQuat Rotation(FName Name) const
    {
        const auto J=Index(Name);
        return J.IsValid()?(Pose[J]*Pose[Root]).GetRotation()*Rest(J).GetRotation().Inverse():FQuat::Identity;
    }
};
}

void FBladePose::DrawBow(FCompactPose& Pose,bool Portrait)
{
    FBody Rig(Pose);
    if (!Motion) Motion=MakeShared<FSwordMotion>();
    // Both wrist goals are relative to the current chest. Keep the walking
    // pose from the waist down, then draw to the cheek on the string side.
    const auto Chest=Rig.At(TEXT("Chest"));
    const auto Aim=TurnAxis(FVector::XAxisVector,FMath::Clamp(Pitch,-58.f,59.f));
    const auto Spin=TurnAxis(FVector::ZAxisVector,38.);
    const auto Upper=Carry(Spin,Chest,Chest);
    const auto ShoulderPlane=Rig.At(TEXT("UpperArmL")).Z;
    for (auto Part:{TEXT("Chest"),TEXT("TorsoL"),TEXT("TorsoR"),TEXT("ShoulderL"),TEXT("ShoulderR")})
    {
        const auto Here=Rig.At(Part);
        Rig.Seat(Part,Carry(Spin*Rig.Rotation(Part),Rig.Bind(Part),Upper.TransformPosition(Here)));
    }
    const auto Anchor=FVector(Chest.X-9.,Chest.Y+7.,ShoulderPlane+7.);
    const auto Return=FMath::SmoothStep(.1f,.45f,ReleaseAge);
    for (int Side:{1,-1})
    {
        const bool Pull=Side<0;
        const FName Top=Pull?TEXT("UpperArmR"):TEXT("UpperArmL");
        const FName Middle=Pull?TEXT("ForeArmR"):TEXT("ForeArmL");
        const FName End=Pull?TEXT("HandR"):TEXT("HandL");
        const auto Shoulder=Rig.Bind(Top),Bend=Rig.Bind(Middle),Hand=Rig.Bind(End);
        if (Shoulder.IsNearlyZero() || Bend.IsNearlyZero()) return;
        const auto Palm=CampFitting::ClosedPalm(Portrait,Side);
        const auto StartAt=Upper.TransformPosition(Rig.At(Top));
        const auto Axis=Aim.RotateVector(FVector::ZAxisVector);
        const auto Goal=Anchor+Aim.RotateVector(Pull?FVector(-3.,4.-8.*(1.-Return),4.):
            FVector(9.,Portrait?61.:67.,1.-10.*(1.-Return)));
        const auto Basis=FRotationMatrix::MakeFromZX(SwordGrip::Axis(Portrait,Side),Palm-Hand).ToQuat();
        const auto Pole=Pull?FVector(-2,-1,.3):FVector(1,-.5,-.5);
        const auto Arm=HoldTool(StartAt,Goal,Pole,Axis,Basis,(Shoulder-Bend).Size(),(Bend-Hand).Size(),
            (Hand-Palm).Size(),*Motion,Pull?0:1);
        const auto High=FQuat::FindBetweenNormals((Bend-Shoulder).GetSafeNormal(),(Arm.Elbow-StartAt).GetSafeNormal());
        const auto Fore=FQuat::FindBetweenNormals(Arm.Hand.RotateVector((Hand-Bend).GetSafeNormal()),
            (Arm.Wrist-Arm.Elbow).GetSafeNormal())*Arm.Hand;
        Rig.Seat(Top,Carry(High,Shoulder,StartAt));
        Rig.Seat(Middle,Carry(Fore,Bend,Arm.Elbow));
        Rig.Seat(End,Carry(Arm.Hand,Hand,Arm.Wrist));
        Rig.Seat(Pull?TEXT("CuffR"):TEXT("CuffL"),Carry(Fore,Bend,Arm.Elbow));
        if (Pull) Sword=FTransform(Arm.Grip);
        else Shield=FTransform(Aim*TurnAxis(FVector::ZAxisVector,90.),Arm.Grip);
    }
}

void FBladePose::Apply(FCompactPose& Pose,bool Portrait)
{
    using namespace BladeRules;
    if (!Motion) Motion=MakeShared<FSwordMotion>();
    auto& Flow=*Motion;
    auto Line=Flow.Sample(*this);
    FBody Rig(Pose);
    const auto X=FVector::XAxisVector,Y=FVector::YAxisVector,Z=FVector::ZAxisVector;
    const auto Hip=Rig.Bind(TEXT("Hips"));
    const double Weight=Flow.Stand;
    if (Move==Ready && Weight<1. && !Aid && !Down)
    {
        // Read this stride's boots before replacing any joints. A longer
        // right step carries the left arm forward, even at a changing pace.
        const double Step=FMath::Clamp((Rig.At(TEXT("FootR")).Y-Rig.At(TEXT("FootL")).Y)*.014,-1.,1.)*(1.-Weight);
        Line.Guard.Y+=9.2*Step;
        Line.Guard.Z+=3.6*Step;
        Line.Face+=4.7*Step;
        Line.Hilt.Y-=11.6*Step;
        Line.Hilt.Z-=4.1*Step;
        Line.Edge.Y-=5.*Step;
    }
    // Keep the cutting arc and shoulders at full weight. Transfer the
    // moving hips onto the gait, then solve each knee from the resulting
    // thigh and boot. The fourth cut takes both feet off the ground.
    const double Tilt=Line.Load.X*.92+.085*(Line.Spine.Y-Line.Spine.X);
    const bool GroundCut=(Move>=Light1 && Move<=Light4) ||
        (Move==Heavy && Time>=SlamContact) || (Move==Leap && Time>=AirPlant);
    double Stride=GroundCut?Flow.StrideWeight:0.;
    if (Move==Light1 && LinkedFrom==Heavy)
        Stride*=1.-Flow.InAir;
    if (Move==Light4)
        Stride*=(1.-FMath::SmoothStep(0.,.083,double(Time))*(1.-FMath::SmoothStep(.25,.345,double(Time))))*(1.-Flow.InAir);
    if (Stride>0.)
    {
        const FVector Drive=Rig.At(TEXT("Hips"))-Hip;
        // Translate the grip goals with the shoulders. A change in hip
        // position must not shorten the reach and flip the wrist.
        const FVector MoveBy((Drive.X-Line.Load.X)*Stride*.7,(Drive.Y-Line.Load.Y)*Stride*.69,0.);
        Line.Load+=MoveBy;
        Line.Hilt+=MoveBy;
        Line.Guard+=MoveBy;
        Line.Load.Z=FMath::Lerp(Line.Load.Z,6.-Drive.Z,Stride*.73);
    }
    const double LegWeight=Weight*(1.-Stride);
    const double Yaw=Line.Spine.X*(1.-.62*Stride);
    const auto Pelvis=TurnAxis(Z,Yaw);
    struct FLeg
    {
        FName High,Low,Ankle,Toe,Rise,Knee;
        FVector Target=FVector::ZeroVector;
        FTransform Sole=FTransform::Identity;
        double Pitch=0,Roll=0,Heading=0;
    };
    FLeg Legs[]={{TEXT("ThighR"),TEXT("ShinR"),TEXT("FootR"),TEXT("ToeR"),TEXT("RiseR"),TEXT("KneecapR")},
                 {TEXT("ThighL"),TEXT("ShinL"),TEXT("FootL"),TEXT("ToeL"),TEXT("RiseL"),TEXT("KneecapL")}};
    const auto Shift=[&](){ return FVector(Line.Load.X,Line.Load.Y,-Line.Load.Z); };
    for (int Id=0;Id<2;++Id)
    {
        auto& Leg=Legs[Id];
        const FVector Thigh=Rig.Bind(Leg.High),Shin=Rig.Bind(Leg.Low),Ankle=Rig.Bind(Leg.Ankle);
        const int Side=Id?1:-1;
        Leg.Target=Flow.Foot(*this,Line,Side,Ankle.Z+2.,Leg.Pitch,Leg.Roll);
        const double Trail=FMath::SmoothStep(1.,34.,Line.Load.Y-Leg.Target.Y);
        const double FacingOut=-Side*(5.+Trail*25.)+Yaw*.15;
        Leg.Heading=FMath::Lerp(Swing(Move)?FacingOut:-Side*(4.+Line.Load.Z*.39)+Yaw*.24,
            Id?-3.:14.+Yaw*.56,Flow.Resting);
        if (Leg.Roll>0.)
        {
            // Bend the boot at its own toe joint. The wider sole has a
            // longer blend from heel to toe, so its bearing point sits
            // just ahead of the joint. Lift the heel before solving the knee.
            auto Ball=Rig.Bind(Leg.Toe)-Ankle;
            if (!Portrait) Ball.Y+=.68;
            Leg.Target+=TurnAxis(Z,Leg.Heading).RotateVector(Ball-TurnAxis(X,-Leg.Roll).RotateVector(Ball));
        }
        if (Flow.InAir>.2 || Move==Dodge || Stride>.5) continue;
        // Lower an overextended pelvis before lifting the back heel. When
        // stepping into a wall, the measured capsule position wins.
        const auto Joint=Pelvis.RotateVector(Thigh-Hip)+Hip+Shift();
        const double Reach=(Shin-Thigh).Size()+(Ankle-Shin).Size()-.48;
        const double Delta=FMath::Sqrt(FMath::Max(0.,Reach*Reach-FVector::DistSquared2D(Joint,Leg.Target)));
        const double Extra=Joint.Z-Leg.Target.Z-Delta;
        if (Extra>0.) Line.Load.Z+=FMath::Min(Extra,7.);
    }
    const FVector Center=Hip+Shift();
    const double Bow=Line.Spine.Z;
    const auto Bend=[&](double Part)
    {
        const double Heading=FMath::Lerp(Yaw,Line.Spine.Y,Part);
        return TurnAxis(Y,Tilt*Part)*TurnAxis(X,-Bow*Part)*TurnAxis(Z,Heading);
    };
    const auto Waist=Carry(Pelvis,Hip,Center);
    const auto Breast=Carry(Bend(1.),Hip,Center);
    const auto Neck=Rig.Bind(TEXT("Neck"));
    auto Look=TurnAxis(Y,Tilt*.53)*TurnAxis(X,-Bow*.45)*TurnAxis(Z,Line.Spine.Y*.46);
    // Fold the chin toward the sternum and away from the bracing shoulder.
    const auto Collar=Neck-3.5*Flow.Tuck*Z;
    if (Flow.Tuck>0.) Look=FQuat::Slerp(Look,Bend(1.)*TurnAxis(Y,14.)*TurnAxis(X,-47.),Flow.Tuck);
    const auto Head=Carry(Look,Collar,Breast.TransformPosition(Collar));

    Rig.Seat(TEXT("Hips"),Waist,Weight);
    Rig.Seat(TEXT("Spine"),Carry(Bend(.45),Hip,Center),Weight);
    for (FName Name:{FName(TEXT("Chest")),FName(TEXT("ShoulderL")),FName(TEXT("ShoulderR")),
                    FName(TEXT("TorsoL")),FName(TEXT("TorsoR"))}) Rig.Seat(Name,Breast,Weight);
    Rig.Seat(TEXT("Neck"),Head,Weight);
    Rig.Seat(TEXT("Head"),Head,Weight);

    for (int Id=0;Id<2;++Id)
    {
        const int Side=Id?1:-1;
        auto& Leg=Legs[Id];
        const auto Thigh=Rig.Bind(Leg.High);
        const auto Shin=Rig.Bind(Leg.Low);
        const auto Ankle=Rig.Bind(Leg.Ankle);
        const auto StartLeg=Waist.TransformPosition(Thigh);
        // Stagger the legs in guard. The front knee comes over the lead
        // boot, the rear knee opens a little to support the turn at the hip.
        const double Out=Side*FMath::Lerp(FMath::Lerp(.36+.014*Line.Load.Z,Id?.076:.38,Flow.Resting),
            .12,Flow.Tuck);
        const FVector Pole(Out,1,.12);
        auto Knee=Chain(Thigh,Shin,Ankle,StartLeg,Leg.Target,Pole);
        const double Heel=FMath::Clamp((Knee.End.Z-Leg.Target.Z)*2.7,0.,34.);
        const double Toe=Leg.Roll+(Heel>.1?FMath::Max(Heel,Leg.Pitch):Leg.Pitch);
        auto Boot=TurnAxis(Z,Leg.Heading)*TurnAxis(X,-Toe);
        if (LegWeight<.9999)
        {
            // The stride and the lunge can have opposite knees forward.
            // Blend hip and ankle targets, then solve the knee. Interpolating
            // all three positions independently can halve a thigh mid-step.
            const auto PivotLeg=FMath::Lerp(Rig.At(Leg.High),StartLeg,Weight);
            auto Walking=Rig.At(Leg.Ankle);
            auto Heading=Rig.Rotation(Leg.Ankle);
            const FVector Lane=Flow.FootAxis;
            const double Change=1.-FMath::SmoothStep(.75,.995,Lane.Y);
            if (Change>0. && (Move==Ready || Move==Guard || Stride>0.))
            {
                // Redirect the measured push of each ankle along the
                // actual path. Pass one boot ahead of the other when
                // sidestepping, keeping the knees off the same line.
                const double Lateral=FMath::Abs(Lane.X);
                const double Pace=FMath::Clamp(Walking.Y+6.,-36.,35.);
                const double Across=Side*18.+Pace*Lane.X;
                const double ForeStep=Side*Lane.X*16.;
                const double Along=-6.+Pace*Lane.Y+ForeStep;
                FVector Place(FMath::Lerp(Walking.X,Side*FMath::Max(-5.,Side*Across),Lateral),
                    Along,Walking.Z);
                // Lift without trailing a heel high behind a braced,
                // backward step. Recheck the actual sole after blending.
                Place.Z=FMath::Min(Place.Z,12.+(Place.Z-11.)*.68);
                Walking=FMath::Lerp(Walking,Place,Change);
                const double Open=-(Side*6.+Lane.X*21.);
                Heading=FQuat::Slerp(Heading,TurnAxis(Z,Open),Change*.86);
            }
            // Do not switch from a lateral stride back to the walk
            // clip for a frame. The roll target carries its own step.
            if (Move==Dodge && !Flow.First && Time<.09f)
            {
                const FVector Last=World.InverseTransformPosition(Flow.Planted[Id]);
                if (Last.Size2D()<105.) Walking=Last;
            }
            auto Foot=FMath::Lerp(Walking,Knee.End,LegWeight);
            const auto Direction=FMath::Lerp(FVector(Side*.074,1,0),Pole,LegWeight);
            Boot=FQuat::Slerp(Heading,Boot,LegWeight);
            if (Move==Ready || Move==Guard || Stride>0.)
                Foot.Z-=FMath::Min(0.,BootFloor(Carry(Boot,Ankle,Foot),Side,Portrait));
            Knee=Chain(Thigh,Shin,Ankle,PivotLeg,Foot,Direction);
        }
        Rig.Seat(Leg.High,Knee.Proximal);
        Rig.Seat(Leg.Rise,Knee.Proximal);
        Rig.Seat(Leg.Low,Knee.Distal);
        Rig.Seat(Leg.Knee,Knee.Distal);
        Leg.Sole=Carry(Boot,Ankle,Knee.End);
        const auto& Sole=Leg.Sole;
        Flow.Feet[Id]=World.TransformPosition(Rig.Seat(Leg.Ankle,Sole));
        // Cancel only the driven heel lift on the forefoot. The toe still
        // follows the pitch of an airborne step and the planted foot's yaw.
        const auto Hinge=Rig.Bind(Leg.Toe);
        Rig.Seat(Leg.Toe,Leg.Roll>0.
            ? Carry(Boot*TurnAxis(X,Leg.Roll*LegWeight),Hinge,Sole.TransformPosition(Hinge))
            : Sole);
    }

    const double Lean=Move==Dodge?56.*Flow.Bank:0.;
    const auto Forward=Flow.Orientation(*this);
    const auto Facing=TurnAxis(Y,-Lean)*Forward;
    const auto Chest=Rig.At(TEXT("Chest"));
    const auto RightShoulder=Rig.Seat(TEXT("UpperArmR"),Breast,Weight);
    const auto LeftShoulder=Rig.Seat(TEXT("UpperArmL"),Breast,Weight);
    const auto AcrossChest=(LeftShoulder-RightShoulder).GetSafeNormal(UE_SMALL_NUMBER,X);
    const auto Front=(Chest-Rig.At(TEXT("Hips"))).Cross(AcrossChest).GetSafeNormal(UE_SMALL_NUMBER,Y);
    for (int Side:{-1,1})
    {
        const bool Right=Side<0;
        const FName Top=Right?TEXT("UpperArmR"):TEXT("UpperArmL");
        const FName Middle=Right?TEXT("ForeArmR"):TEXT("ForeArmL");
        const FName End=Right?TEXT("HandR"):TEXT("HandL");
        const auto Arm=Rig.Bind(Top),Elbow=Rig.Bind(Middle);
        if (Arm.IsNearlyZero() || Elbow.IsNearlyZero()) continue;
        const auto Palm=CampFitting::ClosedPalm(Portrait,Side);
        const FVector From=Right?RightShoulder:LeftShoulder;
        FVector Target=Right?Line.Hilt:Line.Guard;
        Target.Z+=Arm.Z-135.-Line.Load.Z;
        const auto Wide=TurnAxis(Z,Line.Spine.Y*.61).RotateVector(
            FVector(Side*(Right?.87:.66),-.64,Right?-.73:-1.07));
        const auto Tucked=TurnAxis(Z,Line.Spine.Y*.07).RotateVector(
            FVector(Side*(Right?.5:.58),-.95,Right?-1.46:-1.66));
        const auto Pole=FMath::Lerp(Wide,Tucked,Flow.Resting);
        const auto Wrist=Rig.Bind(End);
        const auto Shaft=SwordGrip::Axis(Portrait,Side);
        const auto BindGrip=FRotationMatrix::MakeFromZX(Shaft,Palm-Wrist).ToQuat();
        const auto Aim=TurnAxis(Z,-Line.Edge.X)*TurnAxis(X,Line.Edge.Y);
        auto Tool=Right ? Aim*FRotationMatrix::MakeFromZX(Y,X).ToQuat() :
            TurnAxis(Z,-Line.Face)*TurnAxis(X,Line.Pitch);
        // Keep the edge outside the roll. Solve the arm to this orientation.
        if (Right && Move==Dodge)
        {
            const double Pull=FMath::SmoothStep(.184,.245,double(Time))*(1.-FMath::SmoothStep(.279,.351,double(Time)));
            Tool=Facing.Inverse()*TurnAxis(Z,55.*Pull)*Forward*Tool;
        }
        const auto Axis=Tool.RotateVector(Z);
        auto Grasp=HoldTool(From,Target,Pole,Axis,BindGrip,(Arm-Elbow).Size(),
            (Elbow-Wrist).Size(),(Palm-Wrist).Size(),Flow,Right?0:1);
        // A deep landing or a short arm can bring the point below the
        // forest floor. Lift the entire forearm through the last few
        // centimetres. The wrist and hilt stay in the same alignment.
        if (Right && !Down && !Aid && Move!=Dodge)
        {
            const FVector Reach=Facing.RotateVector(Grasp.Grip-Grasp.Elbow+Axis*81.45);
            const double At=Hip.Z+Flow.Height+Facing.RotateVector(Grasp.Elbow-Hip).Z;
            const double Tip=At+Reach.Z;
            if (Tip<9. && At>9.)
            {
                const double Floor=4.+5.*FMath::Exp((Tip-9.)*.2);
                const double Lowest=FMath::Clamp((Floor-At)/Reach.Size(),-1.,1.);
                const FVector Along=Reach.GetSafeNormal2D(UE_SMALL_NUMBER,Y);
                const FVector Raised=Along*FMath::Sqrt(1.-Lowest*Lowest)+Lowest*Z;
                const auto Arc=Facing.Inverse()*FQuat::FindBetweenNormals(Reach.GetSafeNormal(),Raised)*Facing;
                Grasp.Wrist=Grasp.Elbow+Arc.RotateVector(Grasp.Wrist-Grasp.Elbow);
                Grasp.Grip=Grasp.Elbow+Arc.RotateVector(Grasp.Grip-Grasp.Elbow);
                Grasp.Hand=Arc*Grasp.Hand;
                Tool=Arc*Tool;
                Flow.Knuckles[0]=Arc.RotateVector(Flow.Knuckles[0]);
                Flow.Shafts[0]=Arc.RotateVector(Flow.Shafts[0]);
            }
        }
        if (Right)
        {
            // Seat the crossguard against the same knuckles in every action.
            // Rolling the blade independently can spin the hilt in a closed fist.
            TurnCut(Grasp,From,Tool.RotateVector(Z),Flow.WristTurn);
            Tool=Grasp.Hand*BindGrip*TurnAxis(Z,-29.);
        }
        FitSleeve(Grasp,Tool,From,Chest,Side*AcrossChest,Front,Right);
        const auto RaiseArm=FQuat::FindBetweenNormals((Elbow-Arm).GetSafeNormal(),(Grasp.Elbow-From).GetSafeNormal());
        const auto Roll=FQuat::FindBetweenNormals(Grasp.Hand.RotateVector((Wrist-Elbow).GetSafeNormal()),
            (Grasp.Wrist-Grasp.Elbow).GetSafeNormal())*Grasp.Hand;
        const auto Sleeve=Carry(Roll,Elbow,Grasp.Elbow);
        const auto Fist=Carry(Grasp.Hand,Wrist,Grasp.Wrist);
        Rig.Seat(Top,Carry(RaiseArm,Arm,From));
        Rig.Seat(Middle,Sleeve);
        Rig.Seat(End,Fist);
        Rig.Seat(Right?TEXT("CuffR"):TEXT("CuffL"),Sleeve);
        const auto Grip=Grasp.Grip;
        if (Right)
        {
            Sword=FTransform(Tool,Grip);
            // The grip does not change during a cut. Keep the actor's
            // weapon in bone space, including when the edge points down.
            SwordInHand=Sword.GetRelativeTransform(Rig.Rest(Rig.Index(End))*Fist);
        }
        else Shield=Carry(Tool,SwordGrip::Bar(),Grip);
    }

    // The counter compensates a change of actor heading at the mesh root.
    // Rotating around the offset hip instead would slide both planted feet.
    const FVector Pivot=Move==Dodge?FVector(0,9,92):Move==ReturnCut?FVector::ZeroVector:Hip;
    double Height=Down?22.-Hip.Z:Flow.Height;
    if (Flow.Tuck>0. && !Down && !Aid)
    {
        // The supporting point moves from the leg to the outside of the
        // arm and back. Measure it on this rig, including the shorter legs.
        const auto Under=[&](FName Name,double Radius)
        {
            return Pivot.Z+Facing.RotateVector(Rig.At(Name)-Pivot).Z-Radius;
        };
        double Contact=Under(TEXT("UpperArmR"),12.);
        Contact=FMath::Min(Contact,Under(TEXT("ForeArmR"),9.));
        Contact=FMath::Min(Contact,Under(TEXT("HandR"),7.));
        Contact=FMath::Min(Contact,Under(TEXT("Head"),24.));
        Contact=FMath::Min(Contact,Under(TEXT("Chest"),18.));
        Contact=FMath::Min(Contact,Under(TEXT("Hips"),17.));
        for (const auto& Leg:Legs)
        {
            Contact=FMath::Min(Contact,Under(Leg.Low,11.));
            Contact=FMath::Min(Contact,Under(Leg.Ankle,9.));
            Contact=FMath::Min(Contact,Under(Leg.Toe,4.5));
        }
        const auto Rim=Facing.RotateVector(Shield.GetLocation()-Pivot);
        const auto Normal=Facing.RotateVector(Shield.GetUnitAxis(EAxis::Y));
        Contact=FMath::Min(Contact,Pivot.Z+Rim.Z-28.*Normal.Size2D()-5.);
        Height=FMath::SmoothStep(0.,.12,Flow.Tuck)*(1.5-Contact);
        // Only lift if an actual boot edge would cross the trail. Let
        // the arm carry the roll once the last toe leaves the ground.
        const auto Roll=Carry(Facing,Pivot,Pivot);
        for (int I=0;I<2;++I)
            Height=FMath::Max(Height,-BootFloor(Legs[I].Sole*Roll,I?1:-1,Portrait));
    }
    else if (!Down && !Aid && ((Move==Leap && Time<.14f) || Kick>=0.))
    {
        // At the start of the twist, the last step may still be
        // at an angle to the new stance. Check the whole heel.
        const auto PlantPose=Carry(Facing,Pivot,Pivot);
        for (int I=0;I<2;++I)
            Height=FMath::Max(Height,-BootFloor(Legs[I].Sole*PlantPose,I?1:-1,Portrait));
    }
    const auto Body=Carry(Facing,Pivot,Pivot+FVector(0,0,Height+Flow.Drop));
    // The return to lock arcs across the last part of the straight
    // sweep. Catch the weight on one boot, then the other. Pin only
    // the bearing part of each step and solve both leg lengths again
    // after the tumble has determined the height of the pelvis.
    if (Move==Dodge && !Down && !Aid && FMath::Abs(RollFrom)>32.f && Time>.32f)
    {
        for (int I=0;I<2;++I)
        {
            auto& Leg=Legs[I];
            const bool Near=(RollFrom>32.f)==(I==0);
            const double Plant=Near?.377:.448;
            const double LetGo=Near?.419:.495;
            const double Stop=Near?.505:.58;
            const auto PressInto=[&](double A,double B){return FMath::SmoothStep(A,B,double(Time));};
            const double Seat=PressInto(Plant-.008,Plant+.009)*(1.-PressInto(LetGo,Stop));
            const double LiftOff=Near?16.*PressInto(.408,.459)*(1.-PressInto(.465,.519)):
                10.*PressInto(.356,.401)*(1.-PressInto(.405,.452))+
                12.*PressInto(.492,.536)*(1.-PressInto(.538,.585));
            const auto Ankle=Rig.Bind(Leg.Ankle);
            const auto Raw=Leg.Sole*Body;
            const FVector BareAnkle=Raw.TransformPosition(Ankle);
            const FVector Here=World.TransformPosition(BareAnkle);
            if (Flow.First || Time-Flow.Delta<=Plant || FVector::Dist2D(Flow.Hold[I],Here)>132.)
                Flow.Hold[I]=Here;
            // Reach ahead into each plant. Take the heading from
            // actual travel so the catch also follows a sliding collision.
            const auto Direction=(World.GetLocation()-Flow.Takeoff.GetLocation()).GetSafeNormal2D();
            const double Reach=Near?(I?25.:27.)*PressInto(.416,.493)*(1.-PressInto(.497,.585)):
                (I?19.:29.)*PressInto(.375,Plant)*(1.-PressInto(LetGo,Stop));
            if (LiftOff+Seat+Reach>.001)
            {
                const int Side=I?1:-1;
                auto To=World.InverseTransformPosition(Flow.Hold[I]);
                To.Z=BareAnkle.Z-BootFloor(Raw,Side,Portrait);
                const auto StepOut=World.InverseTransformVectorNoScale(Direction)*Reach;
                const auto Goal=Body.InverseTransformPosition(FMath::Lerp(BareAnkle,To,Seat)+Z*LiftOff+StepOut);
                const auto Thigh=Rig.Bind(Leg.High);
                const auto Shin=Rig.Bind(Leg.Low);
                const auto Knee=Chain(Thigh,Shin,Ankle,Waist.TransformPosition(Thigh),Goal,{Side*.38,1.,.12});
                Rig.Seat(Leg.High,Knee.Proximal);
                Rig.Seat(Leg.Rise,Knee.Proximal);
                Rig.Seat(Leg.Low,Knee.Distal);
                Rig.Seat(Leg.Knee,Knee.Distal);
                Leg.Sole=Carry(Leg.Sole.GetRotation(),Ankle,Knee.End);
                Rig.Seat(Leg.Ankle,Leg.Sole);
                Rig.Seat(Leg.Toe,Leg.Sole);
            }
            Flow.Feet[I]=World.TransformPosition(Body.TransformPosition(Rig.At(Leg.Ankle)));
        }
    }
    if (Move==ReturnCut)
        for (int I=0;I<2;++I)
            Flow.Feet[I]=World.TransformPosition(Body.TransformPosition(Rig.At(Legs[I].Ankle)));
    Pose[Rig.Root]=Pose[Rig.Root]*Body;
    Sword=Sword*Body;
    Shield=Shield*Body;
}
