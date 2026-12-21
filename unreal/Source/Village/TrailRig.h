#pragma once

#include "CoreMinimal.h"
#include "BonePose.h"
#include "BoneContainer.h"

// Both production clips store the links as siblings. Work in the original
// bind frame (centimetres, +Y forward, +X to the wearer's left, +Z up).
namespace ValleyRig
{
inline FQuat Arc(const FVector& Axis,double Degrees)
{
    return FQuat(Axis,FMath::DegreesToRadians(Degrees));
}
inline FTransform Pivot(const FQuat& Q,const FVector& From,const FVector& To)
{
    return FTransform(Q,To-Q.RotateVector(From));
}
inline double Ease(double A,double B,double X)
{
    const double T=FMath::Clamp((X-A)/(B-A),0.,1.);
    return T*T*(3.-2.*T);
}
inline double Lag(double Old,double Target,double Rate,double Dt)
{
    return FMath::Lerp(Old,Target,1.-FMath::Exp(-Rate*Dt));
}
struct FLimb
{
    FName Thigh,Shin,Foot,Toe,Knee,Rise;
    FName Upper,Lower,Hand,Cuff,Shoulder;
    int32 Side;
};
inline const FLimb& SideAt(int32 Id)
{
    static const FLimb Sides[]={
        {TEXT("ThighL"),TEXT("ShinL"),TEXT("FootL"),TEXT("ToeL"),TEXT("KneecapL"),TEXT("RiseL"),
            TEXT("UpperArmL"),TEXT("ForeArmL"),TEXT("HandL"),TEXT("CuffL"),TEXT("ShoulderL"),1},
        {TEXT("ThighR"),TEXT("ShinR"),TEXT("FootR"),TEXT("ToeR"),TEXT("KneecapR"),TEXT("RiseR"),
            TEXT("UpperArmR"),TEXT("ForeArmR"),TEXT("HandR"),TEXT("CuffR"),TEXT("ShoulderR"),-1}};
    return Sides[Id];
}
struct FBody
{
    FCompactPose& Pose;
    const FBoneContainer& Bones;
    const FCompactPoseBoneIndex Root{0};
    const FTransform Base,Inv;
    explicit FBody(FCompactPose& P):Pose(P),Bones(P.GetBoneContainer()),
        Base(Bones.GetRefPoseTransform(Root)),Inv(Pose[Root].Inverse()) {}
    FCompactPoseBoneIndex Index(FName Name) const
    {
        const int32 IndexInMesh=Bones.GetPoseBoneIndexForBoneName(Name);
        if (IndexInMesh<=0) return FCompactPoseBoneIndex(INDEX_NONE);
        const auto I=Bones.MakeCompactPoseIndex(FMeshPoseBoneIndex(IndexInMesh));
        return I.IsValid() && Bones.GetParentBoneIndex(I)==Root?I:FCompactPoseBoneIndex(INDEX_NONE);
    }
    FTransform Bind(FCompactPoseBoneIndex I) const {return Bones.GetRefPoseTransform(I)*Base;}
    FVector Rest(FName Name) const
    {
        const auto I=Index(Name);
        return I.IsValid()?Bind(I).GetLocation():FVector::ZeroVector;
    }
    FVector At(FName Name) const
    {
        const auto I=Index(Name);
        return I.IsValid()?(Pose[I]*Pose[Root]).GetLocation():FVector::ZeroVector;
    }
    FTransform Skin(FName Name) const
    {
        const auto I=Index(Name);
        return I.IsValid()?Bind(I).Inverse()*Pose[I]*Pose[Root]:FTransform::Identity;
    }
    void Set(FName Name,const FTransform& SkinMap,double Weight=1.)
    {
        const auto I=Index(Name);
        if (!I.IsValid()) return;
        const FTransform Target=Bind(I)*SkinMap*Inv;
        if (Weight>.99999) Pose[I]=Target;
        else if (Weight>0.) Pose[I].BlendWith(Target,float(Weight));
    }
    void Offset(FName Name,const FTransform& Map)
    {
        const auto I=Index(Name);
        if (I.IsValid()) Pose[I]=Pose[I]*Pose[Root]*Map*Inv;
    }
};

// Analytic two-link solve in the pole plane. Preserve the lengths at full
// extension and clamp the target before computing the internal angle.
struct FJoint
{
    FVector Mid,End;
    FJoint(const FVector& Start,const FVector& Target,const FVector& Pole,double A,double B,double Slack=.015)
    {
        const auto Line=Target-Start;
        const double D=FMath::Clamp(Line.Size(),FMath::Abs(A-B)+.2,A+B-Slack);
        const auto Direction=Line.GetSafeNormal(UE_SMALL_NUMBER,-FVector::UpVector);
        const double U=(A*A+D*D-B*B)/(2.*D);
        const auto Bend=FVector::VectorPlaneProject(Pole,Direction).GetSafeNormal(UE_SMALL_NUMBER,FVector::XAxisVector);
        Mid=Start+Direction*U+Bend*FMath::Sqrt(FMath::Max(0.,A*A-U*U));
        End=Start+Direction*D;
    }
};
inline FTransform Aim(const FVector& A,const FVector& B,const FVector& From,const FVector& To)
{
    return Pivot(FQuat::FindBetweenVectors(B-A,To-From),A,From);
}
}
