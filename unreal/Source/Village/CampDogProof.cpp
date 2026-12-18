#include "Camp.h"
#if !UE_BUILD_SHIPPING
#include "Camera/CameraActor.h"
#include "Camera/PlayerCameraManager.h"
#include "Camera/CameraComponent.h"
#include "Components/PoseableMeshComponent.h"
#include "Engine/World.h"
#include "GameFramework/PlayerController.h"
#include "Misc/Paths.h"
#include "UnrealClient.h"
#include "HAL/FileManager.h"
#include "AudioMixerBlueprintLibrary.h"

void ACamper::DogProof(float Dt)
{
    FString Test;
    auto* GS=GetWorld()->GetGameState<ACampState>();
    if (!GS || !ACampMode::TestWorld(Test)) return;
    const double Now=GS->StageTime();
    const bool Reload=FParse::Param(FCommandLine::Get(),TEXT("CampReload"));
    if (!ProofStep)
    {
        ProofStep=1;
        UE_LOG(LogTemp,Display,TEXT("DOG_READY slot=%d"),Slot);
    }
    if (ProofStep==1)
    {
        const auto Trigger=FPaths::ProjectSavedDir()/TEXT("Tests")/Test/TEXT("dog.start");
        if (!IFileManager::Get().FileExists(*Trigger)) return;
        if (HasAuthority() && !Reload)
        {
            // Put the dog at a known stop after all the guests are here.
            GS->Dog.Start=Now-(FParse::Param(FCommandLine::Get(),TEXT("SitTest")) ? 18. : 1.);
            GS->ForceNetUpdate();
        }
        ProofStep=2;
    }
    if (ProofStep==2)
    {
        ProofTime+=Dt;
        if (Reload) ProofStep=3;
        else
        {
            const float When=Slot==4 ? .24f : Slot==2 ? .66f : 1.15f;
            if (ProofTime<When) return;
            if (Slot>=2 && Slot<=4) ServerPet();
            ProofStep=3;
        }
    }
    if (ProofStep==3 && GS->Dog.Petter && (Reload || GS->Dog.Greeting(Now)>1.01))
    {
        const auto Frame=GS->Dog.At(GS->Dog.Resume-3.);
        UE_LOG(LogTemp,Display,TEXT("DOG_MATCH slot=%d petter=%d pose=%d point=%.3f %.3f at=%.3f"),
            Slot,GS->Dog.Petter,int32(Frame.Action),Frame.X,Frame.Y,GS->Dog.Resume);
        ProofStep=4;
    }
}

bool FCampDogView::Inspect(ACampState& State,float Dt)
{
    FString Run,Dir;
    if (State.GetNetMode()!=NM_Standalone || !FParse::Param(FCommandLine::Get(),TEXT("PawReview")) ||
        !ACampMode::TestWorld(Run) || FrameId<0) return false;
    auto* PC=State.GetWorld()->GetFirstPlayerController();
    const bool Film=FParse::Value(FCommandLine::Get(),TEXT("PawDir="),Dir) && !Dir.IsEmpty();
    if (!FrameId)
    {
        Camera=State.GetWorld()->SpawnActor<ACameraActor>();
        Camera->GetCameraComponent()->bConstrainAspectRatio=false;
        PC->SetViewTarget(Camera);
        if (auto* HUD=PC->GetHUD()) HUD->bShowHUD=false;
        PC->GetPawn()->SetActorHiddenInGame(true);
    }
    const int K=(FrameId++)-18;
    if (K==0 && Film && State.GetWorld()->AllowAudioPlayback())
        UAudioMixerBlueprintLibrary::StartRecordingOutput(&State,21.f);
    const bool Visit=FParse::Param(FCommandLine::Get(),TEXT("PawVisit"));
    if (K==(Visit?498:600))
    {
        if (Film && State.GetWorld()->AllowAudioPlayback())
            UAudioMixerBlueprintLibrary::StopRecordingOutputToAnyPath(&State,EAudioRecordingExportType::WavFile,
                TEXT("Paws"),FPaths::ProjectSavedDir()/TEXT("Tests")/Run);
        UE_LOG(LogTemp,Display,TEXT("PAW_REVIEW complete"));
        FrameId=-1;
        return true;
    }
    const double T=FMath::Max(K,0)/30.;
    using namespace CampDog;
    Frame At={13,494,90,T,Wag};
    double Orbit=55+18*T,Height=66,Up=0,Aim=64,Radius=146,FOV=45;
    if (Visit && K==281)
    {
        auto* Player=CastChecked<ACamper>(PC->GetPawn());
        const bool Stand=FParse::Param(FCommandLine::Get(),TEXT("PawStand"));
        Player->SetActorLocationAndRotation(Stand?FVector(-328,133,92.15):FVector(-426,-94,92.15),
            FRotator::ZeroRotator,false,nullptr,ETeleportType::TeleportPhysics);
        Player->SetSlot(1,FParse::Param(FCommandLine::Get(),TEXT("PawVillage"))?2:1);
    }
    if (T>=3. && T<7.)
    {
        At={13,494+113*(T-3),90,(T-3)*113/Stride,Walk};
        Orbit=22-7*(T-3);
        Height=41+12*(T-3);
        Radius=301;
        Aim=39;
    }
    else if (T>=7. && T<10.)
    {
        At={13,946,90,T-7,Nose};
        Orbit=-6+19*(T-7);
        Radius=301;
        Aim=39;
    }
    else if (T>=10. && T<16.6)
    {
        At={36,535,-128,T-10,Scratch};
        Orbit=145+23*(T-10);
        Radius=238.+16*FMath::Cos(1.51*T);
        Height=66;
        Aim=42;
        if (Visit)
        {
            const bool Stand=FParse::Param(FCommandLine::Get(),TEXT("PawStand"));
            if (K==300)
            {
                State.Dog.Start=State.StageTime()-(Stand?1.:18.);
                auto* Player=CastChecked<ACamper>(PC->GetPawn());
                Player->SetActorHiddenInGame(false);
                State.GetWorld()->GetAuthGameMode<ACampMode>()->Pet(Player);
                if (!State.Dog.Petter) UE_LOG(LogTemp,Error,TEXT("CAMP_FAIL pet request"));
            }
            At=State.Dog.At(State.StageTime());
            Orbit=86.+5.6*(T-10.);
            Radius=463.-59.*Ease((T-10.)/1.8)+59.*Ease((T-15.)/1.6);
            Aim=81.-11.*Ease((T-10.)/1.4)+11.*Ease((T-15.)/1.54);
            Height=92.;
            if (K>=389 && K<450)
            {
                Orbit=253.-9*(T-13.);
                Radius=212;
                Aim=93;
                Height=70;
            }
        }
    }
    else if (T>=16.6)
    {
        const double Q=T-16.6;
        const double Jump=FMath::Clamp((Q-1.)/.65,0.,1.);
        const double H=.83*(1.-Jump)+.5*9.8*.65*.65*Jump*(1.-Jump);
        At={0,678-186*Jump,-90,Q,Leap};
        Up=100*H;
        Aim=44+Up;
        Orbit=184+8*Q;
        Height=91;
        Radius=268;
    }
    Pose(At,Dt,Up,K==90 || K==300 || K==498);
    const bool Detail=Visit && K>=389 && K<450;
    const FVector Subject(At.X-(Visit && K>=300 ? (Detail?34.:37.) : 0.),At.Y,Aim);
    FVector Eye=Subject+FRotator(0,Orbit,0).Vector()*Radius;
    Eye.Z=Height;
    Camera->SetActorLocationAndRotation(Eye,(Subject-Eye).Rotation());
    Camera->GetCameraComponent()->SetFieldOfView(FOV);
    if (K==90 || K==300 || K==498 || (Visit && (K==389 || K==450)))
    {
        PC->PlayerCameraManager->SetGameCameraCutThisFrame();
        PC->PlayerCameraManager->UpdateCamera(0.f);
    }
    if (K>=0 && (Film || K%15==0 || (K>515 && K%3==0) || K==389 || K==34 || K==367))
    {
        const auto Name=Film ? Dir/FString::Printf(TEXT("%06d.png"),K) :
            FString::Printf(TEXT("Paw_%s_%06d"),*Run,K);
        FScreenshotRequest::RequestScreenshot(Name,false,false);
    }
    return true;
}
#endif
