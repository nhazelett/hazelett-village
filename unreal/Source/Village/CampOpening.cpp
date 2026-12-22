#include "CampOpening.h"
#include "Camp.h"
#include "CampJournal.h"
#include "CampScenery.h"
#include "Engine/World.h"
#include "GameFramework/PlayerController.h"
#include "HAL/FileManager.h"
#include "Misc/Paths.h"

TSharedPtr<FJsonObject> FCampOpening::Snapshot(double Now) const
{
    auto Data=MakeShared<FJsonObject>();
    Data->SetNumberField(TEXT("v"),1);
    Data->SetNumberField(TEXT("run"),Run);
    Data->SetNumberField(TEXT("left"),Left);
    Data->SetNumberField(TEXT("seconds"),At(Now));
    return Data;
}

bool FCampOpening::Restore(const TSharedPtr<FJsonObject>& Data,double Now)
{
    double Version=0,Serial=0,Mask=0,AtTime=0;
    if (!Data || !Data->TryGetNumberField(TEXT("v"),Version) ||
        !Data->TryGetNumberField(TEXT("run"),Serial) || !Data->TryGetNumberField(TEXT("left"),Mask) ||
        !Data->TryGetNumberField(TEXT("seconds"),AtTime) ||
        !CampOpening::Bookmark(Version,Serial,Mask,AtTime)) return false;
    Run=int32(Serial);
    Left=uint8(Mask);
    Epoch=Now-AtTime;
    Finished=AtTime>=Length;
    return true;
}

void ACampMode::StartOpening(ACampState& State)
{
    // Save-free title maps and conventional test clients never start the story.
    // A source-only host can still open the family save without erasing a bookmark.
    const FString Path=FPaths::ProjectContentDir()/TEXT("Firelight/Tracks/Stage.hvp");
    bAllowOpening=IFileManager::Get().FileExists(*Path);
#if !UE_BUILD_SHIPPING
    FString Id;
    if (TestWorld(Id))
        bAllowOpening=(bAllowOpening && Story.Campaign()) || FParse::Param(FCommandLine::Get(),TEXT("IntroPeers")) ||
            (bAllowOpening && FParse::Param(FCommandLine::Get(),TEXT("MenuOpening"))) ||
            (bAllowOpening && FParse::Param(FCommandLine::Get(),TEXT("IntroReview")));
#endif
    if (!bAllowOpening) return;
    auto& Opening=State.Opening;
    Opening.ReadLines();
    const TSharedPtr<FJsonObject>* Data=nullptr;
    if (Root->TryGetObjectField(TEXT("opening"),Data))
    {
        Opening.Restore(*Data,State.StageTime());
        if (Opening.Active()) Event(TEXT("opening_resumed"));
    }
    else
    {
        if (Story.Campaign()) return;
        Opening.Run=1;
        Opening.Epoch=State.StageTime()+.5;
        Event(TEXT("opening_started"));
    }
    for (const auto& Pair:Slots)
        if (const auto* Other=Cast<ACamper>(Pair.Key->GetPawn()); Other && Other->bInWood)
            Opening.Left|=FCampOpening::Bit(Pair.Value);
    CAMP_LOG(Display,TEXT("OPENING captions rows=%d invalid=%d"),Opening.Words.Num(),Opening.BadLine);
    CAMP_LOG(Display,TEXT("OPENING start run=%d at=%.4f left=%u finished=%d"),
        Opening.Run,Opening.At(State.StageTime()),Opening.Left,int(Opening.Finished));
}

void ACampMode::StoryMovie(bool Wake)
{
    auto* State=GetGameState<ACampState>();
    if (!State || !bAllowOpening) return;
    auto& Scene=State->Opening;
    Scene.ReadLines();
    Scene.Epoch=State->StageTime()+(Wake?-CampOpening::Dawn:.5);
    Scene.Left=0;
    Scene.Finished=false;
    ++Scene.Run;
    for (const auto& Pair:Slots)
        if (const auto* Player=Cast<ACamper>(Pair.Key->GetPawn());Player && (Player->bInWood || Player->Crossing()))
            Scene.Left|=FCampOpening::Bit(Pair.Value);
    Event(TEXT("opening_started"),0,Wake?TEXT("welcome"):TEXT("wagon"));
    CAMP_LOG(Display,TEXT("OPENING story day=%d run=%d at=%.3f"),Story.Day,Scene.Run,Scene.At(State->StageTime()));
}

void ACampMode::AdvanceOpening(ACampState& State)
{
    auto& Opening=State.Opening;
    if (!bReady || !Opening.Active()) return;
#if !UE_BUILD_SHIPPING
    FString ReviewId;
    if (FParse::Param(FCommandLine::Get(),TEXT("IntroReview")) && TestWorld(ReviewId)) return;
#endif
    const double End=Story.Day==1?CampOpening::Dawn:FCampOpening::Length;
    const bool Played=Opening.At(State.StageTime())>=End;
    bool AllLeft=Slots.Num()>0;
    for (const auto& Seat:Slots)
        if (Opening.Watching(Seat.Value)) AllLeft=false;
    if (!Played && !AllLeft) return;
    Opening.Finished=true;
    State.ForceNetUpdate();
    Event(TEXT("opening_finished"),0,Played?TEXT("played"):TEXT("skipped"));
    Save(TEXT("opening"));
}

void ACampMode::OpeningAction(ACamper* Pawn,int32 Run,bool Replay)
{
    auto* State=GetGameState<ACampState>();
    if (!State || !bReady || !bAllowOpening || !IsValid(Pawn) || !Pawn->Slot ||
        !Pawn->GetController() || Pawn->GetController()->GetPawn()!=Pawn ||
        Slots.FindRef(Pawn->GetController())!=Pawn->Slot) return;
    auto& Opening=State->Opening;
    if (!CampOpening::Accept(Opening.Run,Run,Opening.Finished,Pawn->Slot,Opening.Left,
        Replay,Pawn->IsLocallyControlled())) return;
    if (Replay)
    {
        if (Story.Day==1 || Pawn->bInWood || Pawn->Crossing()) return;
        Opening=FCampOpening();
        Opening.ReadLines();
        Opening.Run=Run+1;
        // A village replay must never take control of an explorer's camera.
        for (const auto& Pair:Slots)
            if (const auto* Other=Cast<ACamper>(Pair.Key->GetPawn()); Other && (Other->bInWood || Other->Crossing()))
                Opening.Left|=FCampOpening::Bit(Pair.Value);
        Opening.Epoch=State->StageTime()+.5;
        Event(TEXT("opening_replayed"),Pawn->Slot);
    }
    else
    {
        Opening.Left|=FCampOpening::Bit(Pawn->Slot);
        Event(TEXT("opening_skipped"),Pawn->Slot);
        AdvanceOpening(*State);
        if (Opening.Finished) return;
    }
    State->ForceNetUpdate();
    Save(TEXT("opening"));
}

bool ACamper::InOpening() const
{
    auto* State=GetWorld()->GetGameState<ACampState>();
    return !bInWood && State && State->Opening.Watching(Slot);
}

void ACamper::JumpPress()
{
    if (!InOpening() && !Crossing() && !Blade.Down() && Blade.Action!=BladeRules::Dodge) Jump();
}

void ACamper::SkipOpening()
{
    if (InOpening()) ServerOpening(GetWorld()->GetGameState<ACampState>()->Opening.Run,false);
    else CastPress();
}

void ACamper::ReplayOpening()
{
    if (bInWood) { if (Blade.Down()) BladeInput(BladeRules::GetUp); return; }
    if (Building()) return;
    auto* State=GetWorld()->GetGameState<ACampState>();
    if (State && HasAuthority() && !FitView && !bInWood && !Crossing() && State->Opening.Finished)
        ServerOpening(State->Opening.Run,true);
}

void ACamper::ServerOpening_Implementation(int32 Run,bool Replay)
{
    if (auto* Mode=GetWorld()->GetAuthGameMode<ACampMode>()) Mode->OpeningAction(this,Run,Replay);
}

bool ACampState::ShowOpening(float Dt)
{
    if ((!Opening.Active() && (!Chapter || !Chapter->Watching)) || !CampScenery::Visible(*this)) return false;
    auto* PC=GetWorld()->GetFirstPlayerController();
    if (!PC || !PC->IsLocalController()) return false;
    auto* Local=Cast<ACamper>(PC->GetPawn());
    if (Local && Local->InOpening() && (HasAuthority() || bHasTime))
    {
        if (!bTriedChapter)
        {
            bTriedChapter=true;
            Chapter=MakeShared<FCampChapter>();
            if (!Chapter->Begin(*this))
            {
                Chapter.Reset();
                CAMP_LOG(Warning,TEXT("Opening artwork unavailable"));
            }
        }
        if (Chapter)
        {
            double At=Opening.At(StageTime());
#if !UE_BUILD_SHIPPING
            At=Chapter->Review(*this,At);
#endif
            Chapter->Show(*this,*PC,At,Dt);
            return true;
        }
        if (SkippedMissingRun!=Opening.Run)
        {
            SkippedMissingRun=Opening.Run;
            Local->SkipOpening();
        }
    }
    if (Chapter && Chapter->Watching) Chapter->End(*this,*PC);
    return false;
}
