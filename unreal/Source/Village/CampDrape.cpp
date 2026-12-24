#include "CampDrape.h"
#include "Animation/MorphTarget.h"
#include "Engine/SkeletalMesh.h"
#include "Misc/Crc.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"
#include "Serialization/MemoryReader.h"

void UCampDrape::Fit(const FString& Path)
{
    // HVD1 stores a checksum, shape count, interval count and a sequence of
    // (source take checksum, first sample, length, per-frame shape weights).
    auto* Mesh = Cast<USkeletalMesh>(GetSkinnedAsset());
    if (!Mesh || !FPaths::FileExists(Path)) return;
    TArray<uint8> Bytes;
    if (!FFileHelper::LoadFileToArray(Bytes, *Path) || Bytes.Num() < 16 ||
        FMemory::Memcmp(Bytes.GetData(), "HVD1", 4)) return;

    FMemoryReader Input(Bytes);
    Input.Seek(4);
    uint32 Tag;
    int32 Width, Runs;
    Input << Tag << Width << Runs;
    if (Width < 1 || Width > 96 || Runs < 1 || Runs > 32 ||
        Tag != FCrc::MemCrc32(Bytes.GetData()+16, Bytes.Num()-16)) return;

    TArray<int32> Indices;
    for (int32 I=0; I<Width; ++I)
    {
        const FName Shape(*FString::Printf(TEXT("Drape_%08X_%03d"), Tag, I));
        int32 Index;
        if (!Mesh->FindMorphTargetAndIndex(Shape, Index)) return;
        Indices.Add(Index);
    }
    TArray<FInterval> Data;
    for (int32 Run=0; Run<Runs; ++Run)
    {
        if (Input.TotalSize() - Input.Tell() < 12) return;
        auto& Span = Data.AddDefaulted_GetRef();
        Input << Span.Take << Span.Start << Span.Count;
        if (Span.Start < 0 || Span.Start > 35998 || Span.Count < 2 || Span.Count > 36000-Span.Start) return;
        const int32 Size = Span.Count * Width;
        const int32 Length = Size * sizeof(float);
        if (Input.TotalSize() - Input.Tell() < Length) return;
        Span.Weights.SetNumUninitialized(Size);
        Input.Serialize(Span.Weights.GetData(), Length);
        for (const float Value : Span.Weights)
            if (!FMath::IsFinite(Value) || FMath::Abs(Value) > 1.f) return;
    }
    if (Input.IsError() || !Input.AtEnd()) return;
    Intervals = MoveTemp(Data);
    Shapes = MoveTemp(Indices);
    Pending.SetNumZeroed(Width);
    Visible.SetNumZeroed(Width);
}

void UCampDrape::Sample(uint32 Take, float Frame)
{
    const int32 Width = Shapes.Num();
    Pending.Reset(Width);
    Pending.AddZeroed(Width);
    for (const auto& Span : Intervals)
    {
        const float Relative = Frame - Span.Start;
        if (Take != Span.Take || Relative < 0.f || Relative > Span.Count-1) continue;
        const int32 At = FMath::Min(FMath::FloorToInt(Relative), Span.Count-2);
        const float* A = Span.Weights.GetData() + At*Width;
        for (int32 I=0; I<Width; ++I)
            Pending[I] = FMath::Lerp(A[I], A[Width+I], Relative-At);
        break;
    }
}

void UCampDrape::RefreshBoneTransforms(FActorComponentTickFunction* TickFunction)
{
    // Poseable meshes can receive the next take after this frame's bone refresh.
    Visible = Pending;
    Super::RefreshBoneTransforms(TickFunction);
}

void UCampDrape::MergeGarmentWeights()
{
    // Merge after speech updates and only touch this garment's own channels.
    const auto* Mesh = Cast<USkeletalMesh>(GetSkinnedAsset());
#if WITH_EDITOR
    if (Mesh && Mesh->IsCompiling()) return;
#endif
    if (Mesh && !Shapes.Num())
    {
        int32 Index=INDEX_NONE;
        if (auto* Patch=Mesh->FindMorphTargetAndIndex(TEXT("SleeveFit"), Index))
        {
            MorphTargetWeights.SetNumZeroed(Mesh->GetMorphTargets().Num());
            MorphTargetWeights[Index]=1.f;
            ActiveMorphTargets.Add(Patch, Index);
        }
    }
    if (Mesh && Shapes.Num())
    {
        const auto& Targets = Mesh->GetMorphTargets();
        MorphTargetWeights.SetNumZeroed(Targets.Num());
        // This dress rig has closely spaced lips, teeth and cheek corners.
        // Keep the extreme speech shapes apart. Caps are idempotent when
        // a visibility change sends the same pose to the renderer twice.
        auto Limit=[&](FName Name,float Ceiling)
        {
            int32 Channel=INDEX_NONE;
            if (Mesh->FindMorphTargetAndIndex(Name,Channel) && MorphTargetWeights.IsValidIndex(Channel))
                MorphTargetWeights[Channel]=FMath::Min(MorphTargetWeights[Channel],Ceiling);
        };
        Limit(TEXT("SayWide"),.36f);
        Limit(TEXT("SaySmile"),.08f);
        Limit(TEXT("SayJaw"),.56f);
        Limit(TEXT("SayRound"),.64f);
        Limit(TEXT("SayPress"),.62f);
        for (int32 I=0; I<Shapes.Num(); ++I)
        {
            const int32 Index = Shapes[I];
            if (!Targets.IsValidIndex(Index)) continue;
            MorphTargetWeights[Index] = Visible[I];
            if (FMath::Abs(Visible[I]) > .0001f)
                ActiveMorphTargets.Add(Targets[Index], Index);
            else
                ActiveMorphTargets.Remove(Targets[Index]);
        }
    }
}

void UCampDrape::CreateRenderState_Concurrent(FRegisterComponentContext* Context)
{
    // Visibility changes rebuild the proxy instead of updating it in place.
    MergeGarmentWeights();
    Super::CreateRenderState_Concurrent(Context);
}

void UCampDrape::SendRenderDynamicData_Concurrent()
{
    MergeGarmentWeights();
    Super::SendRenderDynamicData_Concurrent();
}
