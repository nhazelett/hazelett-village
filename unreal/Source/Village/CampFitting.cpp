#include "CampFitting.h"
#include "BoneContainer.h"
#include "CampStride.h"

namespace CampFitting
{
namespace
{
FCompactPoseBoneIndex Find(const FBoneContainer& Bones,FName Name)
{
    const int32 Index=Bones.GetPoseBoneIndexForBoneName(Name);
    return Index==INDEX_NONE ? FCompactPoseBoneIndex(INDEX_NONE) :
        Bones.MakeCompactPoseIndex(FMeshPoseBoneIndex(Index));
}

// The imported arm joints are siblings under the root. A straight blend
// of independent translations cuts the corner as the elbow rotates.
// Preserve each joint's authored rotation and restore its attachment.
void Attach(FCompactPose& Pose,FName Parent,FName Child)
{
    const auto& Bones=Pose.GetBoneContainer();
    const auto A=Find(Bones,Parent),B=Find(Bones,Child);
    if (!A.IsValid() || !B.IsValid() || Bones.GetParentBoneIndex(A)!=Bones.GetParentBoneIndex(B)) return;
    const FVector Pivot=Bones.GetRefPoseTransform(B).GetTranslation();
    const FVector Relative=Bones.GetRefPoseTransform(A).InverseTransformPosition(Pivot);
    Pose[B].SetTranslation(Pose[A].TransformPosition(Relative));
}

// The upper panel follows the same bone as the leg in the rest pose.
// In a deep bend the front eases away from the belt. The weight tapers
// to zero at the seat, knee and fly so the hard fittings stay put.
void ShapeStride(FCompactPose& Pose,bool Portrait)
{
    const auto& Bones=Pose.GetBoneContainer();
    static const FName Names[2][6]={
        {TEXT("ThighL"),TEXT("ShinL"),TEXT("FootL"),TEXT("ToeL"),TEXT("RiseL"),TEXT("KneecapL")},
        {TEXT("ThighR"),TEXT("ShinR"),TEXT("FootR"),TEXT("ToeR"),TEXT("RiseR"),TEXT("KneecapR")}};
    static const FName Hips(TEXT("Hips"));
    const FCompactPoseBoneIndex Root(0);
    const auto Pelvis=Find(Bones,Hips);
    if (!Pelvis.IsValid() || !Find(Bones,Names[0][4]).IsValid()) return;
    const auto Base=Bones.GetRefPoseTransform(Root);
    const auto Inverse=Pose[Root].Inverse();
    const auto Bind=[&](FCompactPoseBoneIndex J){ return Bones.GetRefPoseTransform(J)*Base; };
    const auto Skin=[&](FCompactPoseBoneIndex J){ return Bind(J).Inverse()*Pose[J]*Pose[Root]; };
    const auto Center=Skin(Pelvis);
    const FVector Up=Center.GetUnitAxis(EAxis::Z);
    const FVector Forward=Center.GetUnitAxis(EAxis::Y);
    const FVector Axis=FVector::CrossProduct(Up,Forward).GetSafeNormal();
    for (const auto& Leg:Names)
    {
        FCompactPoseBoneIndex J[6];
        bool Ready=true;
        for (int32 I=0;I<6;++I)
        {
            J[I]=Find(Bones,Leg[I]);
            if (I!=5 && (!J[I].IsValid() || Bones.GetParentBoneIndex(J[I])!=Root)) Ready=false;
        }
        if (!Ready) continue;
        const auto Thigh=Skin(J[0]);
        const FVector Direction=Thigh.GetUnitAxis(EAxis::Z);
        const double Bend=FMath::RadiansToDegrees(FMath::Atan2(-FVector::DotProduct(Direction,Forward),
                                                            FVector::DotProduct(Direction,Up)));
        const auto Foot=Pose[J[2]]*Pose[Root];
        const auto Curve=CampStride::Profile(Bend,Foot.GetLocation().Z,Portrait);
        auto New=Thigh;
        if (Curve.Relax>UE_SMALL_NUMBER)
        {
            const FVector Socket=Bind(J[0]).GetLocation();
            const FVector Knee=Bind(J[1]).GetLocation();
            New.SetRotation(FQuat(Axis,FMath::DegreesToRadians(Curve.Relax))*Thigh.GetRotation());
            New.SetTranslation(Thigh.TransformPosition(Socket)-Curve.Drop*Up-New.TransformVector(Socket));
            // Carry the whole free lower leg by the change at the knee.
            // The sole's pitch and the length of the shin are preserved.
            const FVector Shift=Inverse.TransformVector(New.TransformPosition(Knee)-Thigh.TransformPosition(Knee));
            for (int32 I=1;I<=3;++I) Pose[J[I]].AddToTranslation(Shift);
            if (J[5].IsValid()) Pose[J[5]].AddToTranslation(Shift);
        }
        // As the front unfolds, open the back around the actual knee
        // instead of pulling the two sides of the trouser leg together.
        // Separate boot sets have a longer rise than the two one-piece rigs.
        const bool LongRise=J[5].IsValid();
        const double Flex=FMath::Min(1.18,Curve.Front*.1);
        const auto Turn=[&](FTransform& Link,const FVector& Pivot,double Angle)
        {
            const FVector Fixed=Link.TransformPosition(Pivot);
            Link.SetRotation(FQuat(Axis,FMath::DegreesToRadians(Flex*Angle))*Link.GetRotation());
            Link.SetTranslation(Fixed-Link.TransformVector(Pivot));
        };
        auto Back=New;
        Turn(Back,Bind(J[1]).GetLocation(),LongRise ? -18. : -14.);
        Pose[J[0]]=Bind(J[0])*Back*Inverse;
        const FVector Fold(Bind(J[0]).GetLocation().X,10.5,73.1);
        Turn(New,Fold,LongRise ? 17. : 7.);
        New.AddToTranslation(-Curve.Front*Up+Flex*((LongRise ? 4.1 : 2.3)*Forward-.16*Up));
        Pose[J[4]]=Bind(J[4])*New*Inverse;
    }
}

// Optional two-panel coat. Rows run down from the waistband and columns
// run back from the open front. The authored animation supplies the folds.
// At a change of gait the leg can take a shorter path than the moving hem.
constexpr int32 Rows=12;
constexpr int32 Columns=9;
constexpr int32 Points=Rows*Columns;

struct FSupport
{
    int32 Joint;
    float Across,Height,Forward,Width,Radius;
};

// Cross sections in millimetres, with an allowance for laces and pockets.
// Coordinates refer to the same space as the original bind pose.
constexpr FSupport PortraitSupport[]={
    {3,164,29,130,77,93},{2,148,66,2,74,115},{2,148,76,-61,77,92},
    {1,140,147,-39,82,95},{1,141,218,-43,85,106},{1,130,303,-51,88,109},
    {1,124,394,-51,98,108},{1,119,450,-34,91,100},{0,108,518,-24,89,105},
    {0,105,594,-7,92,108},{0,107,665,-4,109,130},{0,105,726,-3,113,131},{4,107,788,-9,122,139}};
constexpr FSupport VillageSupport[]={
    {3,197,24,149,103,107},{2,185,70,13,93,113},{2,185,71,-64,94,113},
    {1,178,152,-56,94,109},{1,176,231,-60,101,121},{1,165,311,-62,102,118},
    {1,160,397,-62,112,116},{1,155,451,-50,106,123},{0,143,518,-40,117,127},
    {0,127,594,-20,114,130},{0,118,671,-12,118,137},{0,113,735,-9,122,144},{4,109,794,-13,130,144}};

constexpr int32 Sections=UE_ARRAY_COUNT(PortraitSupport);
static_assert(Sections==UE_ARRAY_COUNT(VillageSupport));

struct FPanelNames
{
    FName Joint[2*Points];
    FPanelNames()
    {
        for (int32 I=0; I<2*Points; ++I) Joint[I]=FName(*FString::Printf(TEXT("Drape%03d"),I));
    }
};

void EaseHem(FCompactPose& Pose,bool Portrait,int32 Side)
{
    static const FPanelNames Names;
    static const FName Leg[2][5]={
        {TEXT("ThighR"),TEXT("ShinR"),TEXT("FootR"),TEXT("ToeR"),TEXT("Hips")},
        {TEXT("ThighL"),TEXT("ShinL"),TEXT("FootL"),TEXT("ToeL"),TEXT("Hips")}};
    const auto& Bones=Pose.GetBoneContainer();
    const auto* Form=Portrait ? PortraitSupport : VillageSupport;
    const float Sign=Side ? 1.f : -1.f;
    FVector3f Center[Sections];
    FCompactPoseBoneIndex Chain[5];
    for (int32 J=0; J<5; ++J)
    {
        Chain[J]=Find(Bones,Leg[Side][J]);
        if (!Chain[J].IsValid()) return;
    }
    for (int32 I=0; I<Sections; ++I)
    {
        const auto& S=Form[I];
        const FVector Bind=FVector(Sign*S.Across,S.Forward,S.Height)*.1;
        const auto Bone=Chain[S.Joint];
        const auto Local=Bones.GetRefPoseTransform(Bone).InverseTransformPosition(Bind);
        Center[I]=FVector3f(Pose[Bone].TransformPosition(Local))*10.f;
    }

    FCompactPoseBoneIndex Joint[Rows][Columns];
    for (int32 R=0; R<Rows; ++R)
        for (int32 C=0; C<Columns; ++C)
        {
            Joint[R][C]=Find(Bones,Names.Joint[Side*Points+R*Columns+C]);
            if (!Joint[R][C].IsValid()) return;
        }

    constexpr float Ease[Rows]={0,.05f,.28f,.68f,.96f,1,1,1,1,1,1,1};
    constexpr float Spread[Columns]={1,.89f,.62f,.31f,.12f,.02f,0,0,0};
    float Pressure[Rows][4]={};
    const auto Clearance=[&](const FVector3f& P)
    {
        float Gap=0;
        for (int32 I=0; I<Sections; ++I)
        {
            const FVector3f D=P-Center[I];
            const float R=Form[I].Radius;
            const float D2=D.Y*D.Y+D.Z*D.Z;
            if (D2<R*R)
            {
                const float Edge=Form[I].Width*FMath::Sqrt(1.f-D2/(R*R));
                Gap=FMath::Max(Gap,Edge-Sign*D.X);
            }
        }
        return Gap;
    };
    for (int32 R=0; R<Rows; ++R)
    {
        FVector3f Previous=FVector3f::ZeroVector;
        for (int32 C=0; C<4; ++C)
        {
            const FVector3f P=FVector3f(Pose[Joint[R][C]].GetTranslation())*10.f;
            Pressure[R][C]=FMath::Max(Pressure[R][C],Clearance(P)*Ease[R]);
            if (C)
            {
                const float Mid=Clearance((P+Previous)*.5f)*Ease[R];
                Pressure[R][C]=FMath::Max(Pressure[R][C],Mid);
                Pressure[R][C-1]=FMath::Max(Pressure[R][C-1],Mid);
            }
            Previous=P;
        }
    }
    // Spread contact over adjacent folds. Keep the centre back in place.
    for (int32 R=0; R<Rows; ++R)
    {
        float Out[Columns]={};
        for (int32 C=0; C<4; ++C)
        {
            float Offset=Pressure[R][C];
            if (R>0) Offset=FMath::Max(Offset,Pressure[R-1][C]*.76f);
            if (R+1<Rows) Offset=FMath::Max(Offset,Pressure[R+1][C]*.76f);
            if (Offset<=0.f) continue;
            for (int32 U=0; U<Columns; ++U)
                Out[U]=FMath::Max(Out[U],Spread[FMath::Abs(U-C)]*Offset);
        }
        for (int32 C=0; C<Columns; ++C)
            if (Out[C]>0.f) Pose[Joint[R][C]].AddToTranslation(FVector(Sign*Out[C]*.106f,0,0));
    }
}
}

// Follow the material point in contact with the ground. A rolling boot can
// pivot on its heel and then the ball without locking the ankle in place.
// Store this history on one animation proxy, never on the shared clip.
void KeepContact(FCompactPose& Pose,bool Portrait,FSole (&Feet)[2],const FTransform& World,
                 double Delta,bool Changing,bool InStride)
{
    const auto& Bones=Pose.GetBoneContainer();
    // Across, forward, height, toe influence in percent. The trough between
    // the heel and forefoot is deliberately absent.
    constexpr double Small[][4]={
        {14.2,-9.6,-1.8,0},{14.7,-1.6,-1.8,0},{15.7,5.9,-1.8,4},
        {16.0,9.75,-1.8,89},{16.2,12.4,-1.8,100},{15.9,16.1,-1.24,100}};
    constexpr double Large[][4]={
        {18.0,-12.5,-2.0,0},{18.7,-3.0,-2.0,0},{20.1,6.3,-2.0,6},
        {20.2,10.9,-2.0,86},{20.5,14.24,-1.98,100},{20.1,18.74,-1.34,100}};
    static_assert(UE_ARRAY_COUNT(Small)==FSole::Count && UE_ARRAY_COUNT(Large)==FSole::Count);
    static const FName Joints[2][5]={
        {TEXT("ThighL"),TEXT("ShinL"),TEXT("FootL"),TEXT("ToeL"),TEXT("KneecapL")},
        {TEXT("ThighR"),TEXT("ShinR"),TEXT("FootR"),TEXT("ToeR"),TEXT("KneecapR")}};
    const FCompactPoseBoneIndex Root(0);
    const auto Base=Bones.GetRefPoseTransform(Root);
    const auto Inv=Pose[Root].Inverse();
    const auto Bind=[&](FCompactPoseBoneIndex Index){ return Bones.GetRefPoseTransform(Index)*Base; };
    for (int32 Leg=0;Leg<2;++Leg)
    {
        auto& Contact=Feet[Leg];
        if (Delta<=0 || Delta>.115 || (!InStride && !Changing))
        {
            Contact.bCurrent=false;
            Contact.Correction=FVector::ZeroVector;
            continue;
        }
        FCompactPoseBoneIndex Joint[5];
        bool Ready=true;
        for (int32 I=0;I<5;++I)
        {
            Joint[I]=Find(Bones,Joints[Leg][I]);
            if (I<4 && (!Joint[I].IsValid() || Bones.GetParentBoneIndex(Joint[I])!=Root)) Ready=false;
        }
        if (!Ready) continue;
        const auto Skin=[&](int32 I){ return Bind(Joint[I]).Inverse()*Pose[Joint[I]]*Pose[Root]; };
        const auto Shoe=Skin(2),Toe=Skin(3);
        double Weight=0;
        FVector Shift=FVector::ZeroVector;
        const auto* Samples=Portrait?Small:Large;
        for (int32 I=0;I<FSole::Count;++I)
        {
            const auto& S=Samples[I];
            const FVector Ref(Leg ? -S[0] : S[0],S[1],S[2]);
            const FVector P=FMath::Lerp(Shoe.TransformPosition(Ref),Toe.TransformPosition(Ref),S[3]*.01);
            const FVector Now=World.TransformPosition(P);
            const double W=1.-FMath::SmoothStep(.38,1.65,FMath::Max(Contact.Height[I],P.Z));
            Shift+=W*(Contact.Previous[I]-Now);
            Weight+=W;
            Contact.Previous[I]=Now;
            Contact.Height[I]=P.Z;
        }
        const bool Active=Contact.bCurrent && (Changing || !Contact.Correction.IsNearlyZero(.06));
        Contact.bCurrent=true;
        if (!Active) continue;
        const FVector Drift=Weight>.001 ? Shift/Weight : FVector::ZeroVector;
        const double Press=FMath::SmoothStep(.02,.63,Weight);
        // Never carry a planted foot across a teleport, a missed evaluation
        // or a large correction from the server.
        if (Drift.SizeSquared()>32.*32.) Contact.Correction=FVector::ZeroVector;
        else
        {
            Contact.Correction=FMath::Lerp(Contact.Correction*FMath::Exp(-Delta*22.),
                Contact.Correction+Drift,Press).GetClampedToMaxSize2D(18.5);
            Contact.Correction.Z=0;
        }
        const FVector Step=World.InverseTransformVector(Contact.Correction);
        if (Step.IsNearlyZero(.015)) continue;

        // Solve the two links in the plane of the posed knee. A near-straight
        // leg blends toward the midpoint instead of flipping the knee pole.
        const auto LegPose=Skin(0),Calf=Skin(1);
        const FVector Waist=Bind(Joint[0]).GetLocation();
        const FVector Knee=Bind(Joint[1]).GetLocation();
        const FVector Heel=Bind(Joint[2]).GetLocation();
        const FVector A=LegPose.TransformPosition(Waist);
        const FVector B=Calf.TransformPosition(Knee);
        const FVector C=Shoe.TransformPosition(Heel);
        const FVector Line=C+Step-A;
        const double Length=FMath::Max(1.,Line.Size());
        const FVector Axis=Line/Length;
        const double Upper=(B-A).SizeSquared(),Lower=(C-B).SizeSquared();
        const double Along=(Upper-Lower+Length*Length)/(2*Length);
        const FVector Pole=FVector::VectorPlaneProject(B+.5*Step-A,Axis);
        const FVector Reach=A+Axis*Along+Pole.GetSafeNormal()*FMath::Sqrt(FMath::Max(0.,Upper-Along*Along));
        const FVector Next=FMath::Lerp(B+.5*Step,Reach,FMath::SmoothStep(2.,8.,Pole.Size())*.84);
        auto Reorient=[&](int32 I,FTransform M,FVector From,FVector To,FVector Pivot,FVector Target)
        {
            M.SetRotation(FQuat::FindBetweenVectors(From,To)*M.GetRotation());
            M.SetTranslation(Target-M.TransformVector(Pivot));
            Pose[Joint[I]]=Bind(Joint[I])*M*Inv;
        };
        Reorient(0,LegPose,B-A,Next-A,Waist,A);
        Reorient(1,Calf,C-B,C+Step-Next,Knee,Next);
        Pose[Joint[2]].AddToTranslation(Inv.TransformVector(Step));
        Pose[Joint[3]].AddToTranslation(Inv.TransformVector(Step));
        if (Joint[4].IsValid()) Pose[Joint[4]].AddToTranslation(Inv.TransformVector(Next-B));
    }
}

void FinishPose(FCompactPose& Pose,bool Portrait,bool Blending)
{
    const auto& Bones=Pose.GetBoneContainer();
    static const FName Root(TEXT("VillageRig"));
    if (!Find(Bones,Root).IsValid()) return;
    ShapeStride(Pose,Portrait);
    if (Blending)
    {
        static const FName UpperL(TEXT("UpperArmL")),LowerL(TEXT("ForeArmL")),HandL(TEXT("HandL"));
        static const FName UpperR(TEXT("UpperArmR")),LowerR(TEXT("ForeArmR")),HandR(TEXT("HandR"));
        Attach(Pose,UpperL,LowerL);
        Attach(Pose,LowerL,HandL);
        Attach(Pose,UpperR,LowerR);
        Attach(Pose,LowerR,HandR);
    }
    static const FName Hem(TEXT("Drape215"));
    if (Find(Bones,Hem).IsValid())
    {
        EaseHem(Pose,Portrait,0);
        EaseHem(Pose,Portrait,1);
    }
}
}
