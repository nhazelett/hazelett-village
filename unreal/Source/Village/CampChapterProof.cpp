#include "Camp.h"
#if !UE_BUILD_SHIPPING
#include "AudioMixerBlueprintLibrary.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Engine/GameViewportClient.h"
#include "ImageCore.h"
#include "ImageUtils.h"
#include "HAL/FileManager.h"
#include "Misc/Paths.h"
#include "UnrealClient.h"

double FCampChapter::Review(ACampState& State,double At)
{
    FString Run,Dir;
    const auto* Args=FCommandLine::Get();
    if (!FParse::Param(Args,TEXT("IntroReview")) || !ACampMode::TestWorld(Run)) return At;
    const bool Film=FParse::Value(Args,TEXT("IntroDir="),Dir);
    constexpr int32 Count=int32(FCampOpening::Length*30);
    if (ReviewFrame==-12 && Film)
    {
        // Keep the entire take in a small verification folder on the family PC.
        Capture=UGameViewportClient::OnScreenshotCaptured().AddLambda(
            [](int32 Width,int32 Height,const TArray<FColor>& Pixels)
            {
                const FString Path=FScreenshotRequest::GetFilename();
                const FImageView Image(Pixels.GetData(),Width,Height);
                if (IFileManager::Get().FileExists(*Path) || !FImageUtils::SaveImageByExtension(*Path,Image,97))
                    UE_LOG(LogTemp,Error,TEXT("CAMP_FAIL frame export"));
            });
    }
    if (ReviewFrame==-12 && !Film)
    {
        FString List;
        if (FParse::Value(Args,TEXT("IntroFrames="),List))
        {
            TArray<FString> Keys;
            List.ParseIntoArray(Keys,TEXT("+"));
            for (auto& S:Keys)
            {
                const int32 K=FCString::Atoi(*S);
                if (K>=0 && K<Count) Selection.AddUnique(K);
            }
            Selection.Sort();
        }
        if (Selection.IsEmpty()) for (int K=4;K<Count;K+=45) Selection.Add(K);
    }
    if (ReviewFrame<0)
    {
        ++ReviewFrame;
        return 0.;
    }
    const int32 K=Film ? ReviewFrame : (Selection.IsValidIndex(Next)?Selection[Next]:Count);
    if (Film && !ReviewFrame && State.GetWorld()->AllowAudioPlayback())
        UAudioMixerBlueprintLibrary::StartRecordingOutput(&State,FCampOpening::Length+1.);
    if (K>=Count)
    {
        if (ReviewFrame<Count+1)
        {
            if (Film && State.GetWorld()->AllowAudioPlayback())
                UAudioMixerBlueprintLibrary::StopRecordingOutputToAnyPath(&State,EAudioRecordingExportType::WavFile,
                    TEXT("Intro"),FPaths::ProjectSavedDir()/TEXT("Tests")/Run);
            if (Capture.IsValid()) UGameViewportClient::OnScreenshotCaptured().Remove(Capture);
            UE_LOG(LogTemp,Display,TEXT("INTRO_REVIEW complete"));
            ReviewFrame=Count+1;
        }
        return FCampOpening::Length;
    }
    if (Film || (ReviewFrame%3)==2)
    {
        const FString Name=Film ? Dir/FString::Printf(TEXT("%06d.jpg"),K) :
            FString::Printf(TEXT("Intro_%s_%06d"),*Run,K);
        FScreenshotRequest::RequestScreenshot(Name,true,false);
        ++Next;
    }
    ++ReviewFrame;
    return K/30.;
}

void ACamper::OpeningProof(float Dt)
{
    FString Run;
    auto* GS=GetWorld()->GetGameState<ACampState>();
    if (!GS || !ACampMode::TestWorld(Run) || GS->Opening.Run<1 || (!HasAuthority() && !GS->bHasTime)) return;
    auto& O=GS->Opening;
    auto Dir=FPaths::ProjectSavedDir()/TEXT("Tests")/Run;
    auto Signal=[&Dir](const TCHAR* Key){ return IFileManager::Get().FileExists(*(Dir/Key)); };
    if (!IntroStep)
    {
        IntroStep=1;
        UE_LOG(LogTemp,Display,TEXT("INTRO_WORDS seat=%d lines=%d invalid=%d first=%d"),
            Slot,O.Words.Num(),O.BadLine,O.Words.Num()?O.Words[0].Len():0);
        UE_LOG(LogTemp,Display,TEXT("INTRO_READY slot=%d take=%d t=%.3f mask=%d done=%d"),
            Slot,O.Run,O.At(GS->StageTime()),int(O.Left),O.Finished?1:0);
    }
    if (IntroStep==1 && Signal(TEXT("skip")))
    {
        IntroStep=2;
        if (Slot==3 && !O.Left) ServerWear(CampWardrobe::RiverPortrait);
        if (Slot==2)
        {
            ServerOpening(O.Run-1,false);
            SkipOpening();
            ServerOpening(O.Run,false);
        }
    }
    if (IntroStep==2 && O.Left==2)
    {
        // All peers, including the audience, should see the one player who
        // stepped out change clothes. A request from a spectator is ignored.
        if (Slot==2) ServerWear(CampWardrobe::RiverVillage);
        IntroStep=3;
        UE_LOG(LogTemp,Display,TEXT("INTRO_SKIP slot=%d watching=%d"),Slot,InOpening()?1:0);
    }
    if (IntroStep==3 && !SawCostume)
    {
        for (TActorIterator<ACamper> It(GetWorld()); It; ++It)
            if (It->Slot==2 && It->LookId==CampWardrobe::RiverVillage)
            {
                SawCostume=true;
                UE_LOG(LogTemp,Display,TEXT("INTRO_COSTUME slot=%d"),Slot);
            }
    }
    if (IntroStep==3 && Signal(TEXT("finish")))
    {
        IntroStep=4;
        if (HasAuthority())
        {
            O.Epoch=GS->StageTime()-FCampOpening::Length+.93;
            GS->ForceNetUpdate();
        }
    }
    if (IntroStep==4 && O.Finished)
    {
        IntroStep=5;
        UE_LOG(LogTemp,Display,TEXT("INTRO_RETURN slot=%d"),Slot);
        if (Slot==2) ServerOpening(O.Run,true);
    }
    if (IntroStep==5 && Signal(TEXT("again")))
    {
        IntroStep=6;
        if (HasAuthority()) ReplayOpening();
    }
    if (IntroStep==6 && O.Run==2 && InOpening())
    {
        IntroStep=7;
        UE_LOG(LogTemp,Display,TEXT("INTRO_REWRITE seat=%d lines=%d first=%d"),
            Slot,O.Words.Num(),O.Words.Num()?O.Words[0].Len():0);
        UE_LOG(LogTemp,Display,TEXT("INTRO_AGAIN slot=%d"),Slot);
    }
    if (IntroStep==7 && Signal(TEXT("all")))
    {
        IntroStep=8;
        SkipOpening();
    }
    if (IntroStep==8 && O.Finished)
    {
        IntroStep=9;
        UE_LOG(LogTemp,Display,TEXT("INTRO_LAST slot=%d mask=%d"),Slot,int(O.Left));
    }
    IntroClock+=Dt;
    if (IntroClock>=.5)
    {
        IntroClock=0;
        UE_LOG(LogTemp,Display,TEXT("INTRO_CLOCK slot=%d take=%d t=%.5f timestamp=%.5f"),
            Slot,O.Run,O.At(GS->StageTime()),FPlatformTime::Seconds());
    }
}
#endif
