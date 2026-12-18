#include "Camp.h"
#if !UE_BUILD_SHIPPING
#include "Animation/AnimInstance.h"
#include "CampWardrobe.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "Components/SkeletalMeshComponent.h"
#include "GameFramework/PlayerController.h"
#include "GameFramework/SpringArmComponent.h"
#include "UnrealClient.h"
#include "Engine/SkeletalMesh.h"

namespace
{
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
void ACamper::ReviewFit()
{
    auto* PC=Cast<APlayerController>(GetController());
    if (!IsLocallyControlled() || !PC || !Slot) return;
    FString Run;
    if (!ACampMode::TestWorld(Run)) return;
    auto* Arm=FindComponentByClass<USpringArmComponent>();
    const bool Film=FParse::Param(FCommandLine::Get(),TEXT("FitFilm"));
    const int32 Step=ReviewFrame++ - 80;
    if (Step<0) return;
    if (!GetMesh()->GetSkeletalMeshAsset() || !Arm)
    {
        UE_LOG(LogTemp,Error,TEXT("CAMP_FAIL missing wardrobe assets"));
        ReviewFrame=-1;
        return;
    }
    if (Step==0)
    {
        if (auto* Hud=PC->GetHUD()) Hud->bShowHUD=false;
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
            if (LookId!=MotionLook) ServerWear(uint8(MotionLook));
            SetActorLocationAndRotation(FVector(-1050,345,92.15),FRotator::ZeroRotator,
                false,nullptr,ETeleportType::TeleportPhysics);
            GetCharacterMovement()->MaxWalkSpeed=156;
        }
        if (Step==76) EndRun();
        if (Step==121) BeginRun();
        if (Step==141) Jump();
        if (Step==147) StopJumping();
        if (Step>=16 && Step<174) AddMovementInput(FVector::ForwardVector);
        if (Step==174) EndRun();
        if (Step==218)
        {
            UE_LOG(LogTemp,Display,TEXT("FIT_REVIEW complete"));
            ReviewFrame=-1;
            return;
        }
        const float Phase=FMath::Clamp((Step-8.f)/199.f,0.f,1.f);
        const float Yaw=137.f-101.f*Phase*Phase*(3-2*Phase);
        PC->SetControlRotation(FRotator(-4,Yaw,0));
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
        if (Film || Step%9==5 || (Step>=160 && Step<=169) || Step==78)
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
