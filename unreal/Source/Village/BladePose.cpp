#include "Thorns.h"
#include "CampFitting.h"
#include "SwordMotion.h"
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
};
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
    const double Yaw=Line.Spine.X;
    const auto Pelvis=TurnAxis(Z,Yaw);
    struct FLeg
    {
        FName High,Low,Ankle,Toe,Rise,Knee;
        FVector Target=FVector::ZeroVector;
        double Pitch=0;
    };
    FLeg Legs[]={{TEXT("ThighR"),TEXT("ShinR"),TEXT("FootR"),TEXT("ToeR"),TEXT("RiseR"),TEXT("KneecapR")},
                 {TEXT("ThighL"),TEXT("ShinL"),TEXT("FootL"),TEXT("ToeL"),TEXT("RiseL"),TEXT("KneecapL")}};
    const auto Shift=[&](){ return FVector(Line.Load.X,Line.Load.Y,-Line.Load.Z); };
    for (int Id=0;Id<2;++Id)
    {
        auto& Leg=Legs[Id];
        const FVector Thigh=Rig.Bind(Leg.High),Shin=Rig.Bind(Leg.Low),Ankle=Rig.Bind(Leg.Ankle);
        Leg.Target=Flow.Foot(*this,Line,Id?1:-1,Ankle.Z+2.,Leg.Pitch);
        if (Flow.InAir>.2 || Move==Dodge) continue;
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
    const double Tilt=Line.Load.X*.92+.085*(Line.Spine.Y-Line.Spine.X);
    const auto Bend=[&](double Part)
    {
        const double Heading=FMath::Lerp(Yaw,Line.Spine.Y,Part);
        return TurnAxis(Y,Tilt*Part)*TurnAxis(X,-Bow*Part)*TurnAxis(Z,Heading);
    };
    const auto Waist=Carry(Pelvis,Hip,Center);
    const auto Breast=Carry(Bend(1.),Hip,Center);
    const auto Neck=Rig.Bind(TEXT("Neck"));
    const auto Look=TurnAxis(Y,Tilt*.53)*TurnAxis(X,-Bow*.45)*TurnAxis(Z,Line.Spine.Y*.46);
    const auto Head=Carry(Look,Neck,Breast.TransformPosition(Neck));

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
        const double Out=Side*(.36+.014*Line.Load.Z);
        const auto Knee=Chain(Thigh,Shin,Ankle,StartLeg,Leg.Target,FVector(Out,1,.12));
        Rig.Seat(Leg.High,Knee.Proximal,Weight);
        Rig.Seat(Leg.Rise,Knee.Proximal,Weight);
        Rig.Seat(Leg.Low,Knee.Distal,Weight);
        Rig.Seat(Leg.Knee,Knee.Distal,Weight);
        const double Heel=FMath::Clamp((Knee.End.Z-Ankle.Z-2.)*2.7,0.,34.);
        const auto Boot=TurnAxis(Z,-Side*(4.+Line.Load.Z*.39)+Yaw*.24)*
            TurnAxis(X,-FMath::Max(Leg.Pitch,Heel));
        const auto Sole=Carry(Boot,Ankle,Knee.End);
        Flow.Feet[Id]=World.TransformPosition(Rig.Seat(Leg.Ankle,Sole,Weight));
        Rig.Seat(Leg.Toe,Sole,Weight);
    }

    for (int Side:{-1,1})
    {
        const bool Right=Side<0;
        const FName Top=Right?TEXT("UpperArmR"):TEXT("UpperArmL");
        const FName Middle=Right?TEXT("ForeArmR"):TEXT("ForeArmL");
        const FName End=Right?TEXT("HandR"):TEXT("HandL");
        const auto Arm=Rig.Bind(Top),Elbow=Rig.Bind(Middle);
        if (Arm.IsNearlyZero() || Elbow.IsNearlyZero()) continue;
        const auto Palm=CampFitting::ClosedPalm(Portrait,Side);
        const FVector From=Rig.Seat(Top,Breast,Weight);
        FVector Target=Right?Line.Hilt:Line.Guard;
        Target.Z+=Arm.Z-135.-Line.Load.Z;
        const auto Pole=TurnAxis(Z,Line.Spine.Y*.61).RotateVector(
            FVector(Side*(Right?.87:.66),-.64,Right?-.73:-1.07));
        const auto ArmPose=Chain(Arm,Elbow,Palm,From,Target,Pole);
        Rig.Seat(Top,ArmPose.Proximal);
        Rig.Seat(Middle,ArmPose.Distal);
        Rig.Seat(End,ArmPose.Distal);
        Rig.Seat(Right?TEXT("CuffR"):TEXT("CuffL"),ArmPose.Distal);
        const FVector Grip=ArmPose.Distal.TransformPosition(Palm);
        if (Right)
        {
            const auto Aim=TurnAxis(Z,-Line.Edge.X)*TurnAxis(X,Line.Edge.Y);
            const auto GuardBar=TurnAxis(Y,Line.Edge.Z).RotateVector(X);
            const auto Blade=Aim*FRotationMatrix::MakeFromZX(Y,GuardBar).ToQuat();
            Sword=FTransform(Blade,Grip);
        }
        else
        {
            const auto Cover=TurnAxis(Z,-Line.Face)*TurnAxis(X,5.);
            const auto Normal=Cover.RotateVector(Y);
            Shield=FTransform(Cover,Grip+Normal*9.);
        }
    }

    const auto Facing=Flow.Orientation(*this);
    const FVector Pivot=Move==Dodge?FVector(0,9,92):Hip;
    // Clear the crown of the taller rig as the back rolls over the floor.
    const double RollUp=FMath::Square(FMath::Sin(FMath::DegreesToRadians(.5*Flow.Turn)));
    const double Shoulder=FMath::SmoothStep(.125,.212,double(Time))*(1.-FMath::SmoothStep(.216,.305,double(Time)));
    const double Height=Down?22.-Hip.Z:Flow.Height-(37.-(Portrait?11.:19.)*RollUp-13.*Shoulder)*Flow.Tuck;
    const auto Body=Carry(Facing,Pivot,Pivot+FVector(0,0,Height));
    Pose[Rig.Root]=Pose[Rig.Root]*Body;
    Sword=Sword*Body;
    Shield=Shield*Body;
    // A counter can begin in a deeper crouch than its authored opening.
    // Pivot at the closed palm to keep the point above the forest floor.
    if (!Down && !Aid && Move!=Dodge)
    {
        const auto Edge=Sword.GetUnitAxis(EAxis::Z);
        const double Lowest=(3.-Sword.GetLocation().Z)/81.45;
        if (Edge.Z<Lowest && Lowest<0.)
        {
            const FVector Along=Edge.GetSafeNormal2D(UE_SMALL_NUMBER,Y);
            const FVector Raised=Along*FMath::Sqrt(1.-Lowest*Lowest)+Lowest*Z;
            Sword.SetRotation(FQuat::FindBetweenNormals(Edge,Raised)*Sword.GetRotation());
        }
    }
}
