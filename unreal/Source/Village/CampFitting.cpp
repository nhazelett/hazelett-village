#include "CampFitting.h"
#include "BoneContainer.h"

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

void FinishPose(FCompactPose& Pose,bool Portrait,bool Blending)
{
    const auto& Bones=Pose.GetBoneContainer();
    static const FName Root(TEXT("VillageRig"));
    if (!Find(Bones,Root).IsValid()) return;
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
