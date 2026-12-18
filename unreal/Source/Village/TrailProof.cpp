#include "Camp.h"
#if !UE_BUILD_SHIPPING
#include "TrailRules.h"
#include "AudioMixerBlueprintLibrary.h"
#include "Components/AudioComponent.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "GameFramework/PlayerController.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"
#include "UnrealClient.h"

// Scripted inputs for isolated Development worlds. The test drives the normal
// interaction and movement routes. Results are sampled from each process.
void ACamper::TrailProof(float Dt)
{
    FString Id;
    auto* State=GetWorld()->GetGameState<ACampState>();
    auto* PC=Cast<APlayerController>(GetController());
    if (!State || !PC || !ACampMode::TestWorld(Id)) return;
    const auto Dir=FPaths::ProjectSavedDir()/TEXT("Tests")/Id;
    if (bWalkToGate)
    {
        auto G=TrailRules::Gate(bInWood);
        // Pass a companion who may still be standing in the middle lane.
        FVector Offset=FVector(G.X,bInWood && Slot==2 ? 104. : G.Y,0)-GetActorLocation();
        bWalkToGate=Offset.Size2D()>(Slot==2 ? 125. : 195.) && !Crossing();
        if (bWalkToGate) AddMovementInput(Offset.GetSafeNormal2D());
    }
    if (ProofTime>0)
    {
        ProofTime-=Dt;
        if (!Crossing() && !InOpening()) AddMovementInput(FRotator(0,WorkYaw,0).Vector());
    }
    TrailSample-=Dt;
    if (TrailSample>0) return;
    TrailSample=.095f;
    FString Request;
    if (FFileHelper::LoadFileToString(Request,*(Dir/FString::Printf(TEXT("trail-%d.txt"),Slot))))
    {
        TArray<FString> Words;
        Request.ParseIntoArrayWS(Words);
        if (Words.Num()>=2 && FCString::Atoi(*Words[0])>TrailCommand)
        {
            TrailCommand=FCString::Atoi(*Words[0]);
            const FString& Op=Words[1];
            if (Op==TEXT("use")) Interact();
            if (Op==TEXT("approach"))
            {
                bWalkToGate=true;
                PC->SetControlRotation(FRotator(-9,bInWood?180.:90.,0));
            }
            if (Op==TEXT("bad")) ServerTrail(!bInWood);
            if (Op==TEXT("far")) ServerTrail(bInWood);
            if (Op==TEXT("skip")) SkipOpening();
            if (Op==TEXT("replay")) ReplayOpening();
            if (Op==TEXT("save"))
                if (auto* Mode=GetWorld()->GetAuthGameMode<ACampMode>()) Mode->Save(TEXT("test"));
            if (Op==TEXT("walk") && Words.Num()==4)
            {
                ProofTime=FCString::Atof(*Words[2]);
                WorkYaw=FCString::Atof(*Words[3]);
                PC->SetControlRotation(FRotator(-9,WorkYaw,0));
            }
            if (Op==TEXT("look") && Words.Num()==4)
                PC->SetControlRotation(FRotator(FCString::Atof(*Words[2]),FCString::Atof(*Words[3]),0));
            if (Op==TEXT("shot"))
                FScreenshotRequest::RequestScreenshot(Dir/FString::Printf(TEXT("view-%d-%d.png"),Slot,TrailCommand),true,false);
            if (Op==TEXT("record"))
                UAudioMixerBlueprintLibrary::StartRecordingOutput(this,12.);
            if (Op==TEXT("listen"))
                UAudioMixerBlueprintLibrary::StopRecordingOutputToAnyPath(this,EAudioRecordingExportType::WavFile,
                    FString::Printf(TEXT("view-%d-%d"),Slot,TrailCommand),Dir);
            if (Op==TEXT("quit")) FPlatformMisc::RequestExit(false);
        }
    }
    uint32 Present=0,Forest=0;
    for (TActorIterator<ACamper> It(GetWorld()); It; ++It)
    {
        const auto Bit=CampRules::Roster::Bit(It->Slot);
        Present|=Bit;
        if (It->bInWood) Forest|=Bit;
    }
    const FVector P=GetActorLocation();
    const auto& Players=State->Concert.Players;
    const bool Band=Players[0].Voice && Players[1].Voice && Players[0].Voice->IsPlaying() && Players[1].Voice->IsPlaying();
    UE_LOG(LogTemp,Display,TEXT("TRAIL_SAMPLE %d %d %u %u %d %d %d %.1f %.1f %.1f %d %d %d %d %d %d %.3f"),
        Slot,TrailCommand,Present,Forest,int(State->bWoodView),int(Crossing()),TrailCards,P.X,P.Y,P.Z,
        int(AtMarker()),int(InOpening()),int(Band),int(State->Opening.Run),int(GetCharacterMovement()->IsMovingOnGround()),
        State->Opening.Words.Num(),State->MusicTime());
}
#endif
