#include "SwordGrip.h"

#if WITH_EDITOR && WITH_DEV_AUTOMATION_TESTS
#include "Animation/MorphTarget.h"
#include "Engine/SkeletalMesh.h"
#include "Misc/AutomationTest.h"
#include "Rendering/SkeletalMeshModel.h"

// Run on the art workstation after importing the six optional player bodies.
// A matching USkeleton alone cannot rule out an FBX bind or weight change.
IMPLEMENT_SIMPLE_AUTOMATION_TEST(FSwordHandsTest,"Village.Art.SwordHands",
    EAutomationTestFlags::EditorContext | EAutomationTestFlags::ProductFilter)

namespace
{
bool SameBinding(const USkeletalMesh& A,const USkeletalMesh& B)
{
    const auto& R=A.GetRefSkeleton();
    const auto& S=B.GetRefSkeleton();
    if (A.GetSkeleton()!=B.GetSkeleton() || R.GetRawBoneNum()!=S.GetRawBoneNum()) return false;
    for (int32 I=0;I<R.GetRawBoneNum();++I)
        if (R.GetBoneName(I)!=S.GetBoneName(I) || R.GetParentIndex(I)!=S.GetParentIndex(I)
            || !R.GetRefBonePose()[I].Equals(S.GetRefBonePose()[I],1.e-5)) return false;
    return true;
}

bool SameSkin(const FSkeletalMeshLODModel& A,const FSkeletalMeshLODModel& B)
{
    if (!A.NumVertices || A.NumVertices!=B.NumVertices || A.NumTexCoords!=B.NumTexCoords ||
        A.Sections.Num()!=B.Sections.Num() || A.IndexBuffer!=B.IndexBuffer) return false;
    for (int32 I=0;I<A.Sections.Num();++I)
    {
        const auto& P=A.Sections[I];
        const auto& Q=B.Sections[I];
        if (P.BoneMap!=Q.BoneMap || P.MaterialIndex!=Q.MaterialIndex ||
            !P.SoftVertices.Num() || P.SoftVertices.Num()!=Q.SoftVertices.Num()) return false;
        for (int32 V=0;V<P.SoftVertices.Num();++V)
        {
            const auto& X=P.SoftVertices[V];
            const auto& Y=Q.SoftVertices[V];
            if (!X.Position.Equals(Y.Position,1.e-5f) || X.Color!=Y.Color ||
                !X.TangentZ.Equals(Y.TangentZ,1.e-4f)) return false;
            for (uint32 J=0;J<A.NumTexCoords;++J)
                if (!X.UVs[J].Equals(Y.UVs[J],1.e-5f)) return false;
            for (int32 J=0;J<MAX_TOTAL_INFLUENCES;++J)
                if (X.InfluenceWeights[J]!=Y.InfluenceWeights[J] ||
                    (X.InfluenceWeights[J] && X.InfluenceBones[J]!=Y.InfluenceBones[J])) return false;
        }
    }
    return true;
}

bool SameToolPose(const UMorphTarget* A,const UMorphTarget* B)
{
    if (!A || !B) return false;
    const auto P=A->GetMorphTargetDeltas(0);
    const auto Q=B->GetMorphTargetDeltas(0);
    if (P.IsEmpty() || P.Num()!=Q.Num()) return false;
    for (int32 I=0;I<P.Num();++I)
        if (P[I].SourceIdx!=Q[I].SourceIdx || !P[I].PositionDelta.Equals(Q[I].PositionDelta,1.e-5f)
            || !P[I].TangentZDelta.Equals(Q[I].TangentZDelta,1.e-4f)) return false;
    return true;
}
}

bool FSwordHandsTest::RunTest(const FString&)
{
    for (const TCHAR* Name:{TEXT("river1"),TEXT("river0"),TEXT("wagon1"),TEXT("wagon0"),TEXT("travel1"),TEXT("travel0")})
    {
        auto Load=[Name](const TCHAR* Set)
        {
            const FString Path=FString::Printf(TEXT("/Game/Firelight/%s/%s/%s.%s"),Set,Name,Name,Name);
            return LoadObject<USkeletalMesh>(nullptr,*Path);
        };
        const auto* A=Load(TEXT("Stride"));
        const auto* B=Load(TEXT("SwordHands"));
        if (!A || !B || !A->GetImportedModel() || !B->GetImportedModel() ||
            A->GetImportedModel()->LODModels.IsEmpty() || B->GetImportedModel()->LODModels.IsEmpty())
        {
            AddError(FString::Printf(TEXT("%s missing original or sword mesh"),Name));
            continue;
        }
        const auto& Old=A->GetImportedModel()->LODModels[0];
        const auto& Body=B->GetImportedModel()->LODModels[0];
        const auto* Hand=B->FindMorphTarget(TEXT("BladeGrip"));
        const FString Label=Name;
        TestTrue(Label+TEXT(" bones and bind transforms"),SameBinding(*A,*B));
        TestTrue(Label+TEXT(" weighted body and sections"),SameSkin(Old,Body));
        TestTrue(Label+TEXT(" gathering pose"),SameToolPose(A->FindMorphTarget(TEXT("CraftGrip")),B->FindMorphTarget(TEXT("CraftGrip"))));
        TestTrue(Label+TEXT(" fallback grip"),SwordGrip::Shape(A)==TEXT("CraftGrip"));
        TestTrue(Label+TEXT(" sword grip"),Hand && Hand->GetNumDeltasForLOD(0)>0 && SwordGrip::Shape(B)==TEXT("BladeGrip"));
        AddInfo(FString::Printf(TEXT("%s checked %d bones, %u vertices and %d combat deltas"),Name,
            B->GetRefSkeleton().GetRawBoneNum(),Body.NumVertices,Hand?Hand->GetNumDeltasForLOD(0):0));
    }
    return !HasAnyErrors();
}
#endif
