#include "Camp.h"
#if !UE_BUILD_SHIPPING
#include "TrailRules.h"
#include "AudioMixerBlueprintLibrary.h"
#include "Engine/GameViewportClient.h"
#include "Engine/World.h"
#include "GameFramework/PlayerController.h"
#include "HAL/FileManager.h"
#include "ImageCore.h"
#include "ImageUtils.h"
#include "Misc/Paths.h"
#include "UnrealClient.h"

// A continuous 30 fps rehearsal in a fresh -CampTest world. This is a
// player-side input sequence. All travel, AI, damage and recovery stay live.
struct FTrailReview
{
    FString Folder;
    FDelegateHandle Capture;
    int K=-60,Last=-1,Finish=-1,Hit=-1,Guard=-1,Roll=-1,Victory=-1,Gate=-1;
    bool Countered=false;
};

void ACamper::TrailReview(ACampState& State,APlayerController& PC,const FString& Directory)
{
    using namespace BladeRules;
    if (State.Pack.Num()!=PackSize) return;
    if (!ReviewTrail)
    {
        ReviewTrail=MakeShared<FTrailReview>();
        auto& R=*ReviewTrail;
        if (FParse::Value(FCommandLine::Get(),TEXT("TrailFrames="),R.Folder))
        {
            if (!IFileManager::Get().DirectoryExists(*R.Folder) ||
                IFileManager::Get().FileExists(*(R.Folder/TEXT("000000.jpg"))))
            {
                UE_LOG(LogTemp,Error,TEXT("CAMP_FAIL expected a fresh frames directory"));
                FPlatformMisc::RequestExit(false);
                return;
            }
            R.Capture=UGameViewportClient::OnScreenshotCaptured().AddLambda(
                [](int32 Width,int32 Height,const TArray<FColor>& Pixels)
                {
                    const FString Path=FScreenshotRequest::GetFilename();
                    const FImageView Image(Pixels.GetData(),Width,Height);
                    if (IFileManager::Get().FileExists(*Path) || !FImageUtils::SaveImageByExtension(*Path,Image,94))
                        UE_LOG(LogTemp,Error,TEXT("CAMP_FAIL trail frame export"));
                });
        }
    }
    auto& R=*ReviewTrail;
    const int K=R.K++;
    if (K<0) return;
    if (R.Finish>=0)
    {
        if (K>=R.Finish+45) FPlatformMisc::RequestExit(false);
        return;
    }
    const bool Film=R.Capture.IsValid();
    if (Film && !K && GetWorld()->AllowAudioPlayback())
        UAudioMixerBlueprintLibrary::StartRecordingOutput(this,46.);
    if (K>1310 || Blade.Down() || (R.Gate>=0 && K>=R.Gate+105))
    {
        if (Film && GetWorld()->AllowAudioPlayback())
            UAudioMixerBlueprintLibrary::StopRecordingOutputToAnyPath(this,EAudioRecordingExportType::WavFile,
                TEXT("Whisperwood"),Directory);
        if (Film) UGameViewportClient::OnScreenshotCaptured().Remove(R.Capture);
        UE_LOG(LogTemp,Display,TEXT("TRAIL_REVIEW frames=%d defeated=%d village=%d cards=%d"),
            K,int(R.Victory>=0),int(!bInWood),TrailCards);
        R.Finish=K;
        return;
    }
    const auto Walk=[&](FVector Goal,double Range)
    {
        const auto Delta=Goal-GetActorLocation();
        if (Delta.Size2D()>Range) AddMovementInput(Delta.GetSafeNormal2D());
    };
    if (K>=22 && K<130)
        Walk(FVillagePlan::Get().Border+FVector(96,0,0),174.);
    if (K==137) Interact();
    if (K==214) BeginWalk();
    if (K>=222 && K<325 && bInWood)
        Walk(FVector(TrailRules::Offset-3175.,-312.,0),867.);
    const auto& A=State.Pack[0];
    const auto& B=State.Pack[1];
    if (K>=290 && bInWood)
    {
        if (A.Life && R.Guard<0 && A.Target==Slot && !A.Spin &&
            (A.Phase==Tell || A.Phase==Attack) && State.StageTime()-A.At>A.Strike().Contact()-.13)
        {
            RaiseShield();
            R.Guard=K;
        }
        if (Blade.Response==Riposte && !R.Countered)
        {
            LowerShield();
            AttackPress();
            AttackRelease();
            R.Countered=true;
        }
        if (A.Life && R.Guard>=0 && K-R.Guard>38 && !Blade.Attacking() && K-R.Last>12)
        {
            LowerShield();
            AttackPress();
            AttackRelease();
            R.Last=K;
        }
        if (!A.Life && B.Life && !Blade.Attacking() && R.Roll<0)
        {
            if (!B.Spin && Blade.Action==Ready) RaiseShield();
            if (B.Spin && (B.Phase==Tell || B.Phase==Attack) && State.StageTime()-B.At>B.Strike().Contact()-.18)
            {
                LowerShield();
                BeginRun();
                EndRun();
                R.Roll=K;
            }
        }
        if (R.Roll>=0 && B.Life)
        {
            if (Blade.Response==ReturnCut && K-R.Last>18)
            {
                AttackPress();
                AttackRelease();
                R.Last=K;
            }
            if (K>R.Roll+45 && !Blade.Attacking() && R.Hit<0)
            {
                AttackPress();
                R.Hit=K;
            }
            if (K==R.Hit+14) AttackRelease();
            if (R.Hit>0 && K>R.Hit+48 && K-R.Last>12)
            {
                AttackPress();
                AttackRelease();
                R.Last=K;
            }
        }
        if (!A.Life && !B.Life && R.Victory<0) R.Victory=K;
    }
    if (R.Victory>=0 && K>R.Victory+23 && R.Gate<0)
    {
        auto G=TrailRules::WoodGate;
        const FVector Target(G.X,0,93);
        const FRotator Aim(-9,(Target-GetActorLocation()).Rotation().Yaw,0);
        PC.SetControlRotation(FMath::RInterpTo(PC.GetControlRotation(),Aim,1.f/30.f,4.f));
        if (K>R.Victory+53) Walk(Target,177.);
        if (AtMarker() && GetVelocity().Size2D()<5)
        {
            if (R.Gate<0 && R.Last<K-30) R.Last=K;
            if (K-R.Last>=23) { Interact(); R.Gate=K; }
        }
    }
    if (Film)
        FScreenshotRequest::RequestScreenshot(R.Folder/FString::Printf(TEXT("%06d.jpg"),K),true,false);
    if (K%15==0)
        UE_LOG(LogTemp,Display,TEXT("TRAIL_FRAME %d %.2f %.0f %.0f wood=%d action=%d life=%d pack=%d,%d"),
            K,State.StageTime(),GetActorLocation().X,GetActorLocation().Y,int(bInWood),int(Blade.Action),
            int(Blade.Life),int(A.Life),int(B.Life));
}
#endif
