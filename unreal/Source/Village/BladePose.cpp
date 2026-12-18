#include "Thorns.h"
#include "CampFitting.h"
#include "BoneContainer.h"

namespace
{
using namespace BladeRules;

struct Stroke
{
    FVector Wrist;
    FVector Edge;
    double Turn;
};

Stroke Mix(const Stroke& A,const Stroke& B,double Alpha)
{
    return {FMath::Lerp(A.Wrist,B.Wrist,Alpha),FMath::Lerp(A.Edge,B.Edge,Alpha),FMath::Lerp(A.Turn,B.Turn,Alpha)};
}

// The guard, strike and follow-through are timed against the host's contact
// beats. Local positive Y points along the path. The right hand is at -X.
Stroke CutPose(int Move,double Time,double& Weight,double& SpinAngle,double& Air)
{
    const Stroke Rest={{-35,19,94},{-.67,.58,-.51},-.09};
    if (Move==Guard) return {{-40,27,108},{-.12,.33,.95},.34};
    if (!Swing(Move)) return Rest;
    const auto& Cut=Moves[Move];
    const bool High=Move==Heavy || Move==Light3;
    const bool Jab=Move==Thrust || Move==Dash;
    const bool Reverse=Move==Light2 || Move==ReturnCut;
    double Beat=Cut.First;
    double Duration=Cut.Duration;
    if (Move==Riposte && Time>.18) { Beat=Cut.Second; }
    if (Move==Leap || Move==Light4)
    {
        const double Pivot=Move==Leap?.98:.46;
        SpinAngle=(Move==Leap?2.:1.)*2*UE_DOUBLE_PI*FMath::SmoothStep(.04,Pivot,Time);
        if (Move==Leap) Air=65*FMath::Sin(UE_DOUBLE_PI*FMath::Clamp((Time-.21)/.83,0.,1.));
    }
    const double Lead=FMath::SmoothStep(0.,Cut.First*.55,Time);
    const double End=Move==Leap?.88:Move==Riposte?.36:Beat+.08;
    Weight=Lead*(1.-FMath::SmoothStep(End,Duration,Time));
    const double A=FMath::SmoothStep(Beat-FMath::Min(Beat*.72,.195),Beat,Time);
    const double B=FMath::SmoothStep(Beat,Beat+(High?.18:.112),Time);
    Stroke Raise={{-59,-8,140},{-.81,-.28,.58},-.61};
    Stroke Hit={{-9,62,103},{.09,.97,-.24},.39};
    Stroke Past={{26,34,91},{.79,.32,-.51},.87};
    if (Reverse || (Move==Riposte && Beat==Cut.Second))
    {
        Raise={{18,29,116},{.91,.12,.46},.86};
        Hit={{-15,58,96},{-.28,.95,-.16},-.02};
        Past={{-66,7,100},{-.89,.02,-.39},-.58};
    }
    if (High)
    {
        Raise={{-27,11,179},{-.32,-.54,.81},-.40};
        Hit={{-9,61,113},{.06,.81,-.63},.22};
        Past={{-2,37,84},{.24,.41,-.84},.51};
    }
    if (Jab)
    {
        Raise={{-32,13,106},{.24,.94,-.13},-.37};
        Hit={{-4,74,111},{.02,.94,-.29},.47};
        Past={{-6,62,106},{-.11,.96,-.22},.57};
    }
    if (Move==Leap || Move==Light4)
        return Mix(Rest,{{-59,39,107},{-.77,.62,-.15},.33},Weight);
    if (Move==Riposte && Beat==Cut.Second)
        return Mix(Rest,Mix(Mix({{26,34,91},{.79,.32,-.51},.87},Hit,FMath::SmoothStep(.18,.26,Time)),Past,B),Weight);
    return Mix(Rest,Mix(Mix(Raise,Hit,A),Past,B),Weight);
}

FTransform PivotAround(FQuat Rotation,FVector Center,FVector Shift=FVector::ZeroVector)
{
    return FTransform(Rotation,Center+Shift-Rotation.RotateVector(Center));
}
}

void FBladePose::Apply(FCompactPose& Pose,bool Portrait)
{
    using namespace BladeRules;
    const auto& Bones=Pose.GetBoneContainer();
    const FCompactPoseBoneIndex Root(0);
    const auto Inverse=Pose[Root].Inverse();
    const FTransform Base=Bones.GetRefPoseTransform(Root);
    const auto Joint=[&](FName Name)
    {
        const int32 Index=Bones.GetPoseBoneIndexForBoneName(Name);
        return Index<=0?FCompactPoseBoneIndex(INDEX_NONE):Bones.MakeCompactPoseIndex(FMeshPoseBoneIndex(Index));
    };
    const auto Bind=[&](FCompactPoseBoneIndex J) { return Bones.GetRefPoseTransform(J)*Base; };
    const auto Change=[&](FName Name,const FTransform& Offset)
    {
        const auto J=Joint(Name);
        if (J.IsValid() && Bones.GetParentBoneIndex(J)==Root) Pose[J]=Pose[J]*Pose[Root]*Offset*Inverse;
    };

    const bool RollNow=Move==Dodge;
    const double Tuck=RollNow?FMath::SmoothStep(.0,.12,double(Time))*(1.-FMath::SmoothStep(.39,.58,double(Time))):0.;
    double Weight=0,Twist=0,Air=0;
    Stroke Cut=CutPose(Move,Time,Weight,Twist,Air);
    const double Bow=Aid&&!Down?.59:RollNow?.87*Tuck:.105*Weight-.19*Recoil;
    const FQuat Torso=FQuat(FVector::ZAxisVector,Cut.Turn)*FQuat(FVector::XAxisVector,-Bow);
    const auto Bend=PivotAround(Torso,{0,0,99});
    for (FName Name:{FName(TEXT("Spine")),FName(TEXT("Chest")),FName(TEXT("Neck")),FName(TEXT("Head")),
                     FName(TEXT("ShoulderR")),FName(TEXT("ShoulderL")),FName(TEXT("TorsoR")),FName(TEXT("TorsoL"))})
        Change(Name,Bend);

    for (int Side:{-1,1})
    {
        const auto Arm=Joint(Side<0?TEXT("UpperArmR"):TEXT("UpperArmL"));
        const auto Forearm=Joint(Side<0?TEXT("ForeArmR"):TEXT("ForeArmL"));
        const auto Hand=Joint(Side<0?TEXT("HandR"):TEXT("HandL"));
        if (!Arm.IsValid() || !Forearm.IsValid() || !Hand.IsValid()) continue;
        const FVector Upper=Bind(Arm).GetLocation(),Lower=Bind(Forearm).GetLocation(),End=Bind(Hand).GetLocation();
        const double A=(Lower-Upper).Size(),B=(End-Lower).Size();
        const FVector From=(Pose[Arm]*Pose[Root]*Bend).GetLocation();
        const FVector GuardPose=Move==Guard ? FVector(7,53,117) : FVector(32,27-21*Weight,102);
        FVector To=Side<0?Cut.Wrist:GuardPose;
        if (Down) To=FVector(40*Side,11,89);
        else if (Aid) To=FVector(17*Side,51,75);
        else if (RollNow) To=FMath::Lerp(To,FVector(21*Side,49,96),Tuck);
        To.Z+=From.Z-(Portrait?133.:138.);
        const FVector Dir=(To-From).GetSafeNormal();
        const double Reach=FMath::Clamp((To-From).Size(),FMath::Abs(A-B)+1.,A+B-.4);
        const double Along=(A*A-B*B+Reach*Reach)/(2.*Reach);
        const FVector Pole(.78*Side,-.59,-1);
        const FVector Elbow=From+Dir*Along+FVector::VectorPlaneProject(Pole,Dir).GetSafeNormal()*
            FMath::Sqrt(FMath::Max(0.,A*A-Along*Along));
        const FVector Wrist=From+Dir*Reach;
        const auto Seat=[&](FCompactPoseBoneIndex J,FVector Pivot,FVector Delta,FVector Source,FVector Destination)
        {
            const auto Rot=FQuat::FindBetweenNormals(Source.GetSafeNormal(),Destination.GetSafeNormal());
            const auto Map=FTransform(Rot,Delta-Rot.RotateVector(Pivot));
            Pose[J]=Bind(J)*Map*Inverse;
            return Map;
        };
        Seat(Arm,Upper,From,Lower-Upper,Elbow-From);
        const auto Palm=Seat(Forearm,Lower,Elbow,End-Lower,Wrist-Elbow);
        Pose[Hand]=Bind(Hand)*Palm*Inverse;
        const auto Cuff=Joint(Side<0?TEXT("CuffR"):TEXT("CuffL"));
        if (Cuff.IsValid() && Bones.GetParentBoneIndex(Cuff)==Root) Pose[Cuff]=Bind(Cuff)*Palm*Inverse;
        const auto Grip=Palm.TransformPosition(CampFitting::ClosedPalm(Portrait,Side));
        if (Side<0)
        {
            Sword=FTransform(FRotationMatrix::MakeFromZX(Cut.Edge,FVector::XAxisVector).ToQuat(),Grip);
        }
        else
        {
            const FVector Normal=Move==Guard?FVector(.06,1,.05).GetSafeNormal():FVector(.86,.48,.12).GetSafeNormal();
            Shield=FTransform(FRotationMatrix::MakeFromYZ(Normal,FVector::ZAxisVector).ToQuat(),Grip+Normal*9.);
        }
    }
    if (RollNow)
    {
        for (int Side:{-1,1})
        {
            const auto Hip=Joint(Side<0?TEXT("ThighR"):TEXT("ThighL"));
            const auto Knee=Joint(Side<0?TEXT("ShinR"):TEXT("ShinL"));
            if (!Hip.IsValid() || !Knee.IsValid()) continue;
            auto Fold=PivotAround(FQuat(FVector::XAxisVector,1.52*Tuck),(Pose[Hip]*Pose[Root]).GetLocation());
            const auto Leg=PivotAround(FQuat(FVector::XAxisVector,-1.86*Tuck),(Pose[Knee]*Pose[Root]).GetLocation())*Fold;
            Pose[Hip]=Pose[Hip]*Pose[Root]*Fold*Inverse;
            Pose[Knee]=Pose[Knee]*Pose[Root]*Leg*Inverse;
            Change(Side<0?TEXT("RiseR"):TEXT("RiseL"),Fold);
            Change(Side<0?TEXT("FootR"):TEXT("FootL"),Leg);
            Change(Side<0?TEXT("ToeR"):TEXT("ToeL"),Leg);
            Change(Side<0?TEXT("KneecapR"):TEXT("KneecapL"),Leg);
        }
    }
    const auto Body=Down ? PivotAround(FQuat(FVector::XAxisVector,1.49),{0,0,92},{0,0,-66}) :
        RollNow ? PivotAround(FQuat(FVector::XAxisVector,-2.*UE_DOUBLE_PI*FMath::SmoothStep(.038,.538,double(Time))),
                              {0,18,99},{0,0,-33*Tuck}) :
        FTransform(FQuat(FVector::ZAxisVector,Twist),FVector(0,0,Air));
    Pose[Root]=Pose[Root]*Body;
    Sword= Sword*Body;
    Shield=Shield*Body;
}
