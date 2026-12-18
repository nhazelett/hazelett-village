#include "Camp.h"
#if !UE_BUILD_SHIPPING
#include "Animation/AnimInstance.h"
#include "CampWardrobe.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "Components/SkeletalMeshComponent.h"
#include "GameFramework/PlayerController.h"
#include "GameFramework/SpringArmComponent.h"
#include "UnrealClient.h"
#include "HAL/FileManager.h"
#include "Engine/World.h"
#include "Misc/FileHelper.h"
#include "Misc/CoreDelegates.h"
#include "Misc/Paths.h"
#include "Serialization/BufferArchive.h"
#include "Engine/SkeletalMesh.h"
#include "AudioMixerBlueprintLibrary.h"

// Observe the same guest from every process, then repeat on a fresh load.
void ACamper::ReviewPace(ACamper* Runner,float Dt)
{
    FString Id;
    if (!ACampMode::TestWorld(Id)) return;
    if (!ProofStep)
    {
        ProofStep=1;
        UE_LOG(LogTemp,Display,TEXT("STRIDE_READY slot=%d"),Slot);
    }
    if (ProofStep==1)
    {
        const FString Start=FPaths::ProjectSavedDir()/TEXT("Tests")/Id/TEXT("stride.start");
        if (!IFileManager::Get().FileExists(*Start)) return;
        ProofStep=2;
    }
    Session.Elapsed+=Dt;
    const bool Reload=FParse::Param(FCommandLine::Get(),TEXT("CampReload"));
    if (!Reload && Runner==this)
    {
        if (ProofStep==2) { BeginWalk(); ++ProofStep; }
        if (ProofStep==3 && Session.Elapsed>=1.25f) { EndWalk(); ++ProofStep; }
        if (ProofStep==4 && Session.Elapsed>=2.45f) { BeginRun(); ++ProofStep; }
        if (ProofStep==5 && Session.Elapsed>=3.08f) { Jump(); ++ProofStep; }
        if (ProofStep==6 && Session.Elapsed>=3.24f) { StopJumping(); ++ProofStep; }
        if (Session.Elapsed<3.85f) AddMovementInput(FVector::ForwardVector);
        else if (ProofStep==7) { EndRun(); ++ProofStep; }
    }
    const auto Velocity=Runner->GetVelocity();
    const auto Speed=Velocity.Size2D();
    const auto Position=Runner->GetActorLocation();
    if (!Reload && GaitStage<4)
    {
        const double Rates[]={156.,380.,660.};
        const bool Correct=GaitStage<3 ? FMath::Abs(Speed-Rates[GaitStage])<5. : Velocity.Z>100 && Position.Z>120.;
        GaitHeld=Correct ? GaitHeld+Dt : 0;
        if (GaitHeld>.085f)
        {
            UE_LOG(LogTemp,Display,TEXT("STRIDE_STAGE slot=%d stage=%d speed=%.1f height=%.1f"),Slot,GaitStage,Speed,Position.Z);
            ++GaitStage;
            GaitHeld=0;
        }
    }
    if (Session.Elapsed>(Reload ? .85f : 5.5f) && Speed<2. && (Reload || GaitStage==4) &&
        FMath::Abs(Position.Z-92.)<4. && FMath::Abs(Runner->GetCharacterMovement()->MaxWalkSpeed-380.)<.01)
    {
        if (auto* Mode=GetWorld()->GetAuthGameMode<ACampMode>()) Mode->Save(TEXT("stride_test"));
        UE_LOG(LogTemp,Display,TEXT("STRIDE_DONE slot=%d xyz=%.2f %.2f %.2f"),Slot,Position.X,Position.Y,Position.Z);
        Session.bChecked=true;
    }
}

namespace
{
// A length-prefixed pose sample from the actual animation evaluation. These
// matrices include interpolated clips, compression and the lower follower.
// Only an isolated, opt-in Development review can write a trace.
bool TraceLayers(const FString& Run,int32 Step,uint8 Look,USkeletalMeshComponent& Upper,USkeletalMeshComponent* Lower)
{
    FBufferArchive Block;
    uint32 Magic=0x48464d31;
    uint8 Count=Lower ? 2 : 1;
    Block << Magic << Step << Look << Count;
    for (auto* Layer : {&Upper,Lower})
    {
        if (!Layer) continue;
        TArray<FMatrix44f> Matrices;
        Layer->GetCurrentRefToLocalMatrices(Matrices,0);
        int32 Num=Layer->GetNumBones();
        if (Num<1 || Matrices.Num()<Num) return false;
        Block << Num;
        if (Step==0)
        {
            for (int32 Bone=0; Bone<Num; ++Bone)
            {
                FString Name=Layer->GetBoneName(Bone).ToString();
                Block << Name;
            }
        }
        const FMatrix44f World(Layer->GetComponentTransform().ToMatrixWithScale());
        for (int32 Bone=-1; Bone<Num; ++Bone)
        {
            const FMatrix44f& M=Bone<0 ? World : Matrices[Bone];
            for (int32 Row=0; Row<4; ++Row)
                for (int32 Col=0; Col<3; ++Col)
                {
                    float Value=M.M[Row][Col];
                    if (!FMath::IsFinite(Value)) return false;
                    Block << Value;
                }
        }
    }
    if (Block.IsError()) return false;
    const FString File=FPaths::ProjectSavedDir()/TEXT("Tests")/Run/TEXT("layers.bin");
    return FFileHelper::SaveArrayToFile(Block,*File,&IFileManager::Get(),
        Step==0 ? FILEWRITE_NoReplaceExisting : FILEWRITE_Append);
}

float LidClosure(const USkeletalMeshComponent* Mesh)
{
    const int32 Lid=Mesh->GetBoneIndex(TEXT("LidLowering"));
    if (Lid==INDEX_NONE)
        return Mesh->GetAnimInstance() ? Mesh->GetAnimInstance()->GetCurveValue(TEXT("Blink")) : 0.f;
    const int32 Head=Mesh->GetBoneIndex(TEXT("Head"));
    const auto& Transforms=Mesh->GetComponentSpaceTransforms();
    if (!Transforms.IsValidIndex(Lid) || !Transforms.IsValidIndex(Head)) return -1.f;
    const double Rest=Mesh->GetSkeletalMeshAsset()->GetRefSkeleton().GetRefBonePose()[Lid].GetTranslation().Size();
    return Rest>UE_SMALL_NUMBER ?
        float(FVector::Dist(Transforms[Lid].GetTranslation(),Transforms[Head].GetTranslation())/Rest-1.) : -1.f;
}
}

// Opt-in standalone test, always paired with an isolated -CampTest world.
// Exercise the same pawn, RPC, materials, gait blends and camera as local play.
// Pair the component transform with the evaluated pose from the same frame.
// The movement tick precedes parallel animation evaluation.
void ACamper::TraceMotion()
{
    if (MotionStep<0) return;
    const int32 Step=MotionStep;
    MotionStep=-1;
    FString Run;
    if (!ACampMode::TestWorld(Run)) return;
    if (FParse::Param(FCommandLine::Get(),TEXT("FitClearance")) &&
        !TraceLayers(Run,Step,LookId,*GetMesh(),Legwear->IsVisible() ? Legwear.Get() : nullptr))
    {
        UE_LOG(LogTemp,Error,TEXT("CAMP_FAIL layer trace step=%d"),Step);
        ReviewFrame=-1;
        return;
    }
    if (FParse::Param(FCommandLine::Get(),TEXT("FitTrace")))
    {
        TArray<FMatrix44f> RefToLocal;
        auto* Legs=Legwear->IsVisible() ? Legwear.Get() : GetMesh();
        Legs->GetCurrentRefToLocalMatrices(RefToLocal,0);
        FString Record;
        for (const TCHAR* Joint : {TEXT("FootL"),TEXT("ToeL"),TEXT("FootR"),TEXT("ToeR")})
        {
            const int32 Index=Legs->GetBoneIndex(Joint);
            if (!RefToLocal.IsValidIndex(Index)) continue;
            const FMatrix44f M=RefToLocal[Index]*FMatrix44f(Legs->GetComponentTransform().ToMatrixWithScale());
            for (int32 Row=0; Row<4; ++Row)
                for (int32 Column=0; Column<3; ++Column)
                    Record+=FString::Printf(TEXT(" %.6f"),M.M[Row][Column]);
        }
        const FVector Velocity=GetVelocity();
        const float Blink=LidClosure(GetMesh());
        UE_LOG(LogTemp,Display,TEXT("FIT_TRACE %d %.3f %.3f %.4f%s"),Step,Velocity.Size2D(),Velocity.Z,Blink,*Record);
    }
}

void ACamper::ReviewFit()
{
    auto* PC=Cast<APlayerController>(GetController());
    if (!IsLocallyControlled() || !PC || !Slot) return;
    FString Run;
    if (!ACampMode::TestWorld(Run)) return;
    auto* Arm=FindComponentByClass<USpringArmComponent>();
    const bool Film=FParse::Param(FCommandLine::Get(),TEXT("FitFilm"));
    // Do not advance the pose clock while an outfit is still streaming.
    // In particular, the motion trace must begin on the new rig at frame 0.
    if (PendingOutfit) return;
    if (ReviewFrame==80)
    {
        int32 First=0;
        if (FParse::Value(FCommandLine::Get(),TEXT("FitMotion="),First) &&
            CampWardrobe::Valid(First) && LookId!=First)
        {
            ServerWear(uint8(First));
            if (PendingOutfit || LookId!=First) return;
        }
    }
    const int32 Step=ReviewFrame++ - 80;
    if (Step<0) return;
    if (Wearing!=LookId || !GetMesh()->GetSkeletalMeshAsset() || !Arm)
    {
        UE_LOG(LogTemp,Error,TEXT("CAMP_FAIL missing wardrobe assets"));
        ReviewFrame=-1;
        return;
    }
    if (Step==0)
    {
        if (auto* Hud=PC->GetHUD()) Hud->bShowHUD=false;
        if (FParse::Param(FCommandLine::Get(),TEXT("FitAmbient"))) bFitLight=false;
        InspectFit();
        int32 Light=0;
        FParse::Value(FCommandLine::Get(),TEXT("FitLight="),Light);
        ReviewLighting(Light);
        int32 View=1;
        if (FParse::Value(FCommandLine::Get(),TEXT("FitView="),View) && View>=1 && View<=5)
        {
            FitView=View;
            FrameFit();
        }
        if (FParse::Param(FCommandLine::Get(),TEXT("FitOverlay")))
            if (auto* Hud=PC->GetHUD()) Hud->bShowHUD=true;
    }
    int32 Crowd=0;
    if (FParse::Value(FCommandLine::Get(),TEXT("FitBudget="),Crowd) && (Crowd==1 || Crowd==8))
    {
        ReviewBudget(Step,Crowd,Run);
        return;
    }
    int32 Turn=0;
    FParse::Value(FCommandLine::Get(),TEXT("FitTurn="),Turn);
    if (CampWardrobe::Valid(Turn))
    {
        if (Step==0 && LookId!=Turn) ServerWear(uint8(Turn));
        if (Step==12 && (LookId!=Turn || !GetMesh()->IsVisible() || GetMesh()->GetPredictedLODLevel()!=0 ||
            (Legwear->IsVisible() && Legwear->GetPredictedLODLevel()!=0)))
        {
            UE_LOG(LogTemp,Error,TEXT("CAMP_FAIL inspection detail"));
            ReviewFrame=-1;
            return;
        }
        const int32 K=Step-14;
        if (K>=240)
        {
            UE_LOG(LogTemp,Display,TEXT("FIT_REVIEW complete"));
            ReviewFrame=-1;
            return;
        }
        if (K<0) return;
        const float Orbit=K*(360.f/240.f);
        PC->SetControlRotation(FRotator(-4,GetActorRotation().Yaw+157+Orbit,0));
        if (Film || K%20==0)
            FScreenshotRequest::RequestScreenshot(FString::Printf(TEXT("Fit_%s_%06d"),*Run,K),false,false);
        return;
    }
    int32 MotionLook=0;
    FParse::Value(FCommandLine::Get(),TEXT("FitMotion="),MotionLook);
    if (CampWardrobe::Valid(MotionLook))
    {
        // Fixed 30 Hz only. Cross the unobstructed side of the clearing with
        // actual movement input and the same character movement used in play.
        if (Step==0)
        {
            SetActorLocationAndRotation(FVector(-1050,345,92.15),FRotator::ZeroRotator,
                false,nullptr,ETeleportType::TeleportPhysics);
            BeginWalk();
            if (FParse::Param(FCommandLine::Get(),TEXT("FitClearance")) ||
                FParse::Param(FCommandLine::Get(),TEXT("FitTrace")))
                TraceHandle=FCoreDelegates::OnEndFrame.AddUObject(this,&ACamper::TraceMotion);
        }
        FString Frames;
        const bool bRecording=Film && FParse::Value(FCommandLine::Get(),TEXT("StrideDir="),Frames) && !Frames.IsEmpty();
        if (bRecording && Step==0 && GetWorld()->AllowAudioPlayback())
            UAudioMixerBlueprintLibrary::StartRecordingOutput(this,8.f);
        if (Step==76) EndWalk();
        if (Step==121) BeginRun();
        if (Step==141) Jump();
        if (Step==147) StopJumping();
        if (Step>=16 && Step<174) AddMovementInput(FVector::ForwardVector);
        if (Step==174) EndRun();
        if (Step==218)
        {
            FCoreDelegates::OnEndFrame.Remove(TraceHandle);
            TraceHandle.Reset();
            if (bRecording && GetWorld()->AllowAudioPlayback())
                UAudioMixerBlueprintLibrary::StopRecordingOutputToAnyPath(this,EAudioRecordingExportType::WavFile,
                    TEXT("Stride"),FPaths::ProjectSavedDir()/TEXT("Tests")/Run);
            UE_LOG(LogTemp,Display,TEXT("FIT_REVIEW complete"));
            ReviewFrame=-1;
            return;
        }
        const float Phase=FMath::Clamp((Step-8.f)/199.f,0.f,1.f);
        const float Arc=Phase*Phase*(3-2*Phase);
        const float Yaw=bRecording ? 212.f+95.f*Arc : 137.f-101.f*Arc;
        if (bRecording) Arm->TargetArmLength=346.f+29.f*FMath::Sin(Phase*UE_PI);
        PC->SetControlRotation(FRotator(-4,Yaw,0));
        if (TraceHandle.IsValid()) MotionStep=Step;
        if (bRecording)
            FScreenshotRequest::RequestScreenshot(Frames/FString::Printf(TEXT("%06d.png"),Step),false,false);
        else if (Film || Step%9==5 || (Step>=160 && Step<=169) || Step==78)
        {
            FScreenshotRequest::RequestScreenshot(FString::Printf(TEXT("Fit_%s_%06d"),*Run,Step),false,false);
        }
        return;
    }

    static const int32 Views[]={1,1,1,2,3,4,5,1};
    static const float Angles[]={164,90,8,177,194,140,115,205};
    const int32 Index=Step/120;
    const int32 K=Step%120;
    const bool Pairs=FParse::Param(FCommandLine::Get(),TEXT("FitPairs"));
    if (Index>=(Pairs ? 16 : 6))
    {
        UE_LOG(LogTemp,Display,TEXT("FIT_REVIEW complete"));
        ReviewFrame=-1;
        return;
    }
    static constexpr uint8 Order[]={1,2,3,5,4,6};
    const uint8 Target=Pairs ? uint8(CampWardrobe::FirstFitting+Index) : Order[Index];
    if (K==0 && LookId!=Target) ServerWear(Target);
    if (K==10 && (LookId!=Target || !GetMesh()->IsVisible() || Pairs!=Legwear->IsVisible()
        || (Pairs && (!Legwear->GetSkeletalMeshAsset() || Legwear->LeaderPoseComponent.Get()!=GetMesh()))))
    {
        UE_LOG(LogTemp,Error,TEXT("CAMP_FAIL wrong fitting %d"),int32(Target));
        ReviewFrame=-1;
        return;
    }
    const int32 View=K/15;
    if (K%15==0)
    {
        FitView=Views[View];
        FrameFit();
    }
    const float Yaw=GetActorRotation().Yaw + Angles[View]+(Film ? (K%15-7)*1.5f : 0);
    PC->SetControlRotation(FRotator(View>=3 && View<=6 ? -9 : -3,Yaw,0));
    // Inspect the cold first swap before a warm material cache can hide a missing part.
    const bool FirstFrames=Index==0 && K<12 && FParse::Param(FCommandLine::Get(),TEXT("FitFirst"));
    if (K%15==12 || Film || FirstFrames)
    {
        const FString Name=FString::Printf(TEXT("Fit_%s_%06d"),*Run,Step);
        FScreenshotRequest::RequestScreenshot(Name,false,false);
        UE_LOG(LogTemp,Display,TEXT("FIT_FRAME step=%d look=%d view=%d blink=%.3f"),Step,
            int32(LookId),FitView,LidClosure(GetMesh()));
    }
}
#endif
