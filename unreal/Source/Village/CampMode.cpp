#include "Camp.h"
#include "CampJournal.h"
#include "CampWardrobe.h"
#include "CampRules.h"
#include "TrailRules.h"
#include "GameFramework/PlayerController.h"
#include "GameFramework/PlayerState.h"
#include "GameFramework/PlayerStart.h"
#include "Kismet/GameplayStatics.h"
#include "Engine/World.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"
#include "Serialization/JsonSerializer.h"
#include "TimerManager.h"
#include "HAL/FileManager.h"
#if PLATFORM_WINDOWS
#include "Windows/WindowsHWrapper.h"
#endif

namespace
{
using Object = TSharedPtr<FJsonObject>;
// Never unlink the current primary while the replacement is being written.
bool ReplaceWorld(IFileManager& FS,const FString& Temp,const FString& Path)
{
#if PLATFORM_WINDOWS
    const FString From=FS.ConvertToAbsolutePathForExternalAppForWrite(*Temp);
    const FString To=FS.ConvertToAbsolutePathForExternalAppForWrite(*Path);
    return ::MoveFileExW(*From,*To,MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH)!=0;
#else
    return FS.Move(*Path,*Temp,true);
#endif
}
FString Key(int32 Slot) { return FString::Printf(TEXT("local-%d"), Slot); }
FString Encode(const Object& Doc)
{
    FString Text;
    auto Writer = TJsonWriterFactory<TCHAR,TCondensedJsonPrintPolicy<TCHAR>>::Create(&Text);
    return FJsonSerializer::Serialize(Doc.ToSharedRef(), Writer) ? Text : FString();
}
bool Pose(const Object& Row,FVector& P,double& Yaw,bool& Wood)
{
    const TArray<TSharedPtr<FJsonValue>>* V=nullptr;
    if (!Row.IsValid() || !Row->TryGetArrayField(TEXT("position"),V) || V->Num()!=3 ||
        !Row->TryGetNumberField(TEXT("yaw"),Yaw) || !FMath::IsFinite(Yaw)) return false;
    double X,Y,Z;
    if (!(*V)[0]->TryGetNumber(X) || !(*V)[1]->TryGetNumber(Y) || !(*V)[2]->TryGetNumber(Z)) return false;
    FString Area=TEXT("village");
    if (Row->HasField(TEXT("area")) && (!Row->TryGetStringField(TEXT("area"),Area) ||
        (Area!=TEXT("village") && Area!=TEXT("whisperwood")))) return false;
    Wood=Area==TEXT("whisperwood");
    const auto Saved=CampRules::ToEngine({X,Y,Z});
    if (!TrailRules::Safe(Saved,Wood,FVillagePlan::Get().West+10.)) return false;
    const auto Converted=TrailRules::World(Saved,Wood);
    P=FVector(Converted.X,Converted.Y,Converted.Z);
    return !P.ContainsNaN();
}
}
bool ACampMode::TestWorld(FString& Id)
{
    if (!FParse::Value(FCommandLine::Get(),TEXT("CampTest="),Id) || Id.IsEmpty() || Id.Len()>16)
        return false;
    for (TCHAR Ch : Id) if (Ch<'0' || Ch>'9') return false;
    return true;
}

ACampMode::ACampMode()
{
    DefaultPawnClass=ACamper::StaticClass();
    GameStateClass=ACampState::StaticClass();
    HUDClass=ACampHUD::StaticClass();
}
bool ACampMode::Load(const FString& Path)
{
    FString Text;
    Object Candidate;
    if (!FFileHelper::LoadFileToString(Text,*Path) ||
        !FJsonSerializer::Deserialize(TJsonReaderFactory<>::Create(Text),Candidate) || !Candidate.IsValid()) return false;
    double Version=0;
    if (Candidate->TryGetNumberField(TEXT("schema_version"),Version) && Version>4)
    {
        bNewerSave=true;
        return false;
    }
    const Object* Rows=nullptr;
    FString World;
    if (!Candidate->TryGetNumberField(TEXT("schema_version"),Version) || (Version!=1 && Version!=2 && Version!=3 && Version!=4) ||
        !Candidate->TryGetStringField(TEXT("world"),World) || World!=TEXT("campfire") ||
        !Candidate->TryGetObjectField(TEXT("players"),Rows) || (*Rows)->Values.Num()>8) return false;
    if (!Story.Restore(Candidate)) return false;
    for (const auto& Pair : (*Rows)->Values)
    {
        const Object* Row=nullptr;
        int32 Slot=0;
        FVector P;
        double Yaw;
        bool Wood=false;
        FString Name;
        FVillageSkills Skills;
        if (!Pair.Value->TryGetObject(Row) || !(*Row)->TryGetNumberField(TEXT("slot"),Slot) ||
            Slot<1 || Slot>8 || !Pair.Key.ToView().Equals(Key(Slot), ESearchCase::CaseSensitive) || !(*Row)->TryGetStringField(TEXT("name"),Name) ||
            !Pose(*Row,P,Yaw,Wood) || !FBladeState().Restore(*Row,Wood,Story.Kitchen.For(Slot).MaxStamina()) || !Skills.Restore(*Row)) return false;
        // Upgrade sleeping seats too, preserving unknown fields on the player.
        Skills.Write(*Row);
    }
    TArray<FThorn> TrialPack;
    if (!FThornScene().Restore(Candidate,TrialPack,0.)) return false;
    const Object* OpeningData=nullptr;
    FCampOpening Trial;
    if (Candidate->HasField(TEXT("opening")) &&
        (!Candidate->TryGetObjectField(TEXT("opening"),OpeningData) || !Trial.Restore(*OpeningData,0.))) return false;
    const Object* DogData=nullptr;
    FCampDog Check;
    if (Candidate->HasField(TEXT("baxter")) &&
        (!Candidate->TryGetObjectField(TEXT("baxter"),DogData) || !Check.Restore(*DogData,0.))) return false;
    if (!Trade.Restore(Candidate)) return false;
    const Object* Gathering=nullptr;
    if ((Version>=3 || Candidate->HasField(TEXT("gathering"))) &&
        (!Candidate->TryGetObjectField(TEXT("gathering"),Gathering) || !Store.Restore(*Gathering))) return false;
    if (Story.ReturnWood || Story.ReturnStone)
    {
        if (!Gathering || Store.Layout.Wood>MAX_int32-Story.ReturnWood ||
            Store.Layout.Stone>MAX_int32-Story.ReturnStone) return false;
        Store.Layout.Wood+=Story.ReturnWood;
        Store.Layout.Stone+=Story.ReturnStone;
        Story.ReturnWood=Story.ReturnStone=0;
    }
    Candidate->SetNumberField(TEXT("schema_version"),4);
    Root=Candidate;
    Players=*Rows;
    return true;
}
void ACampMode::InitGame(const FString& Map,const FString& Options,FString& Error)
{
    Super::InitGame(Map,Options,Error);
    if (!Error.IsEmpty()) return;
    bTitle=!UGameplayStatics::HasOption(Options,TEXT("listen")) &&
        !UGameplayStatics::HasOption(Options,TEXT("Slot")) &&
        (UGameplayStatics::HasOption(Options,TEXT("Menu")) ||
         !FParse::Param(FCommandLine::Get(),TEXT("CampOutfits")));
    if (!FSkillBook::Get().Valid)
    {
        Error=TEXT("Check World/skills.json. No saved data changed.");
        CAMP_LOG(Error,TEXT("%s"),*Error);
        return;
    }
    if (!FStoryBook::Get().Valid)
    {
        Error=TEXT("Check the story pages and station recipes. No saved data changed.");
        CAMP_LOG(Error,TEXT("%s"),*Error);
        return;
    }
    if (!Store.Open(FPaths::ProjectDir()/TEXT("World")))
    {
        Error=TEXT("Invalid clearing or world drop. No saved data changed.");
        CAMP_LOG(Error,TEXT("%s"),*Error);
        return;
    }
    if (bTitle) return; // Browsing and failed connections never open the host's save.
    Dir=FPaths::ProjectSavedDir()/TEXT("Worlds/campfire");
    FString RunID;
    if (TestWorld(RunID))
        Dir=FPaths::ProjectSavedDir()/TEXT("Tests")/RunID;
    else if (FCString::Strifind(FCommandLine::Get(),TEXT("CampTest=")) ||
             FParse::Param(FCommandLine::Get(),TEXT("FitReview")) ||
             FParse::Param(FCommandLine::Get(),TEXT("FitManual")) ||
             FCString::Strifind(FCommandLine::Get(),TEXT("FitStudy=")))
    {
        Error=TEXT("An isolated test world needs a 1-16 digit ID");
        return;
    }
    auto& FS=IFileManager::Get();
    const FString File=Dir/TEXT("world.json");
    if (!FS.MakeDirectory(*Dir,true)) { Error=TEXT("Cannot create camp save folder"); return; }
    // Hold an exclusive handle through shutdown, including the last save.
    WorldLock.Reset(FS.CreateFileWriter(*(Dir/TEXT("host.lock")),FILEWRITE_Silent));
    if (!WorldLock)
    {
        bTitle=true;
        GetGameInstance<UCampInstance>()->Message=TEXT("Camp is busy. Try Join on this PC.");
        return;
    }
    bPrimaryValid=Load(File);
    if (bPrimaryValid || (!bNewerSave && Load(File+TEXT(".bak"))))
    {
        if (!bPrimaryValid && FS.FileExists(*File))
        {
            const FString Archive=File+TEXT(".corrupt-")+FGuid::NewGuid().ToString();
            if (FS.Copy(*Archive,*File,false)!=COPY_OK)
            {
                Error=TEXT("Could not preserve damaged save. No data changed.");
                return;
            }
        }
        bReady=true;
        Event(TEXT("world_loaded"),0,bPrimaryValid ? TEXT("primary") : TEXT("backup"));
    }
    else if (FS.FileExists(*File) || FS.FileExists(*(File+TEXT(".bak"))))
    {
        Error=TEXT("Camp save unreadable. Both files preserved.");
        CAMP_LOG(Error, TEXT("%s"),*Error);
        return;
    }
    else
    {
        Root=MakeShared<FJsonObject>();
        Players=MakeShared<FJsonObject>();
        Root->SetNumberField(TEXT("schema_version"),4);
        Root->SetStringField(TEXT("world"),TEXT("campfire"));
        Root->SetStringField(TEXT("created_at"),FDateTime::UtcNow().ToIso8601());
        Root->SetObjectField(TEXT("players"),Players);
        bReady=true;
        if (!TestWorld(RunID) && FStoryBook::Get().Days.Contains(1)) Story.Day=1;
        Event(TEXT("world_created"));
        Save(TEXT("initial"));
    }
    StartStory();
    GetWorld()->SpawnActor<APlayerStart>(FVector(0,425,93),FRotator::ZeroRotator);
}
FString ACampMode::InitNewPlayer(APlayerController* PC,const FUniqueNetIdRepl& Id,const FString& Options,const FString& Portal)
{
    if (bTitle) return Super::InitNewPlayer(PC,Id,Options,Portal);
    if (!bReady) return TEXT("World unavailable");
    const FString Requested=UGameplayStatics::ParseOption(Options,TEXT("Slot"));
    int32 Slot=0;
    if (!Requested.IsEmpty())
    {
        if (Requested.Len()!=1 || !Requested.IsNumeric()) return TEXT("Invalid local slot");
        Slot=FCString::Atoi(*Requested);
        if (!CampRules::ValidSlot(Slot)) return TEXT("Invalid local slot");
    }
    const FString Name=UGameplayStatics::ParseOption(Options,TEXT("Camper"));
    if (!Name.IsEmpty())
    {
        if (Name.Len()>16) return TEXT("Name too long");
        for (TCHAR Ch:Name)
            if (!FChar::IsAlnum(Ch) && Ch!='-' && Ch!='_') return TEXT("Invalid name");
        // A returning guest can reclaim a saved seat even if the join order changes.
        if (!Slot)
            for (int32 S=2; S<=CampRules::Capacity; ++S)
            {
                const Object* Row=nullptr;
                FString Prior;
                if (Players->TryGetObjectField(Key(S),Row) && (*Row)->TryGetStringField(TEXT("name"),Prior)
                    && Prior.Equals(Name,ESearchCase::IgnoreCase))
                {
                    Slot=S;
                    break;
                }
            }
    }
    Slot=CampRules::Allocate(Slot,[this](int32 S){return Slots.FindKey(S)!=nullptr;});
    if (!Slot) return TEXT("Local slot unavailable");
    FString Error=Super::InitNewPlayer(PC,Id,Options,Portal);
    if (!Error.IsEmpty()) return Error;
    Slots.Add(PC,Slot);
    FString Label=FString::Printf(TEXT("Player %d"),Slot);
    const Object* Old=nullptr;
    if (Players->TryGetObjectField(Key(Slot),Old)) (*Old)->TryGetStringField(TEXT("name"),Label);
    if (!Name.IsEmpty()) Label=Name;
    ChangeName(PC,Label,false);
    return FString();
}
namespace
{
uint8 ReadLook(const Object* Row,int32 Slot)
{
    const Object* Look=nullptr;
    FString Model,Outfit;
    if (!Row || !(*Row)->TryGetObjectField(TEXT("look"),Look) ||
        !(*Look)->TryGetStringField(TEXT("model"),Model) ||
        !(*Look)->TryGetStringField(TEXT("outfit"),Outfit) ||
        (Model!=TEXT("portrait_07") && Model!=TEXT("village_09")) ||
        (Outfit!=TEXT("homespun_01") && Outfit!=TEXT("homespun_04")))
        return CampWardrobe::Default(Slot);
    FString Bottom,Boots;
    if (Outfit==TEXT("homespun_01") && (*Look)->TryGetStringField(TEXT("bottom"),Bottom)
        && (*Look)->TryGetStringField(TEXT("boots"),Boots) && Bottom==Boots)
    {
        const auto Body=Model==TEXT("portrait_07") ? CampWardrobe::Portrait : CampWardrobe::Village;
        for (int32 N=1; N<=CampWardrobe::SetCount; ++N)
        {
            const uint8 Id=CampWardrobe::ForPair(Body,N);
            if (CampWardrobe::Fitting(Id) && Bottom==CampWardrobe::Collection[N].Code) return Id;
        }
    }
    bool Cloth=true;
    (*Look)->TryGetBoolField(TEXT("handkerchief"),Cloth);
    return CampWardrobe::FromParts(Model==TEXT("portrait_07"),Outfit==TEXT("homespun_04"),Cloth);
}

Object WriteLook(uint8 Id)
{
    Object Look=MakeShared<FJsonObject>();
    Look->SetStringField(TEXT("model"),CampWardrobe::IsPortrait(Id) ? TEXT("portrait_07") : TEXT("village_09"));
    Look->SetStringField(TEXT("outfit"),CampWardrobe::Overalls(Id) ? TEXT("homespun_04") : TEXT("homespun_01"));
    Look->SetBoolField(TEXT("handkerchief"),CampWardrobe::Kerchief(Id));
    if (CampWardrobe::Fitting(Id))
    {
        const auto* Code=CampWardrobe::Collection[CampWardrobe::PairNumber(Id)].Code;
        Look->SetStringField(TEXT("bottom"),Code);
        Look->SetStringField(TEXT("boots"),Code);
    }
    return Look;
}
}

void ACampMode::RecordLook(ACamper* Pawn)
{
    if (!bReady || !IsValid(Pawn) || Slots.FindRef(Pawn->GetController())!=Pawn->Slot) return;
    Capture(Pawn->GetController(),Pawn->Slot);
    // A pose can be temporarily outside the save bounds at a clearing edge.
    // Preserve the last safe position and still persist the accepted clothing.
    const Object* Row=nullptr;
    if (Players->TryGetObjectField(Key(Pawn->Slot),Row))
        (*Row)->SetObjectField(TEXT("look"),WriteLook(Pawn->LookId));
    Event(TEXT("player_card_changed"),Pawn->Slot);
    Save(TEXT("wardrobe"));
}

void ACampMode::RestartPlayer(AController* PC)
{
    if (!Slots.Contains(PC) || PC->GetPawn()) return;
    const int32 Slot=Slots[PC];
    const double Angle=CampRules::SpawnAngle(Slot);
    FVector P=FRotator(0,-Angle,0).Vector()*-CampRules::RadiusCm;
    P.Z=93;
    double Yaw=FMath::DegreesToRadians(Angle);
    const Object* Old=nullptr;
    bool Wood=false;
    if (Players->TryGetObjectField(Key(Slot),Old)) Pose(*Old,P,Yaw,Wood);
    RestartPlayerAtTransform(PC,FTransform(FRotator(0,-FMath::RadiansToDegrees(Yaw),0),P));
    if (auto* Pawn=Cast<ACamper>(PC->GetPawn()))
    {
        Pawn->bInWood=Wood;
        if (Old) Pawn->Blade.Restore(*Old,Wood,Story.Kitchen.For(Slot).MaxStamina());
        Pawn->Skills.Restore(Old?*Old:nullptr);
        Pawn->SetSlot(Slot,ReadLook(Old,Slot));
        // The world-start notification travels on the game-state channel.
        // A seated guest needs that initial snapshot even in an idle camp.
        if (auto* State=GetGameState<ACampState>())
        {
            if (Wood && State->Opening.Active()) State->Opening.Left|=FCampOpening::Bit(Slot);
            Pawn->Blade.Waiting=Wood && !Pawn->Blade.Down() && FThorn::InGlade(P);
            State->ForceNetUpdate();
        }
        PC->SetControlRotation(FRotator(-9,Pawn->GetActorRotation().Yaw,0));
        Capture(PC,Slot);
        StorySeats();
        Event(TEXT("player_joined"),Slot);
        Save(TEXT("join"));
    }
}
void ACampMode::Capture(AController* PC,int32 Slot)
{
    if (!IsValid(PC) || !IsValid(PC->GetPawn()) || !PC->GetPlayerState<APlayerState>()) return;
    const FVector P=PC->GetPawn()->GetActorLocation();
    const auto* Pawn=Cast<ACamper>(PC->GetPawn());
    if (!Pawn || Pawn->Slot!=Slot) return;
    const auto Local=TrailRules::Local({P.X,P.Y,P.Z},Pawn->bInWood);
    const Object* Previous=nullptr;
    Object Row=Players->TryGetObjectField(Key(Slot),Previous) ? *Previous : MakeShared<FJsonObject>();
    Pawn->Skills.Write(Row);
    if (!TrailRules::Safe(Local,Pawn->bInWood,FVillagePlan::Get().West+10.)) return;
    Row->SetStringField(TEXT("name"),PC->GetPlayerState<APlayerState>()->GetPlayerName());
    Row->SetNumberField(TEXT("slot"),Slot);
    Row->SetStringField(TEXT("color"),CampRules::Colors[Slot-1]);
    TArray<TSharedPtr<FJsonValue>> A;
    Row->SetStringField(TEXT("area"),Pawn->bInWood?TEXT("whisperwood"):TEXT("village"));
    auto Converted=CampRules::ToSave(Local);
    for (double C : {Converted.X,Converted.Y,Converted.Z}) A.Add(MakeShared<FJsonValueNumber>(C));
    Row->SetArrayField(TEXT("position"),A);
    Row->SetNumberField(TEXT("yaw"),-FMath::DegreesToRadians(PC->GetPawn()->GetActorRotation().Yaw));
    Row->SetObjectField(TEXT("look"),WriteLook(Pawn->LookId));
    Row->SetObjectField(TEXT("vitals"),Pawn->Blade.Snapshot());
    Players->SetObjectField(Key(Slot),Row);
}
void ACampMode::RecordAction(ACamper* Pawn,const FString& Verb)
{
    AController* PC=Pawn ? Pawn->GetController() : nullptr;
    const int32 Slot=Slots.FindRef(PC);
    if (!PC || !Slot || !Players || PC->GetPawn()!=Pawn) return;
    Capture(PC,Slot);
    Event(Verb,Slot);
}

void ACampMode::BattleEvent(const FString& Verb,ACamper* Player,const FString& Target,FVector At,
    int32 Amount,const FString& Detail,const FString& Source)
{
    if (!bReady || (Player && Slots.FindRef(Player->GetController())!=Player->Slot)) return;
    const bool Wood=At.X>TrailRules::Offset*.5;
    FGatherSite Site;
    Site.Id=Target;
    Site.Point=At-FVector(Wood?TrailRules::Offset:0.,0,0);
    Object Data=MakeShared<FJsonObject>();
    Data->SetStringField(TEXT("area"),Wood?TEXT("whisperwood"):TEXT("village"));
    if (Player)
    {
        Data->SetNumberField(TEXT("health"),Player->Blade.Life);
        Data->SetNumberField(TEXT("stamina"),Player->Blade.Energy);
    }
    if (Amount) Data->SetNumberField(TEXT("amount"),Amount);
    if (Verb==TEXT("foe_attack"))
    {
        const bool Spin=Amount==BladeRules::Spin.Damage;
        Data->SetStringField(TEXT("attack"),Spin?TEXT("thornling_spin"):TEXT("thornling_lunge"));
        Data->SetStringField(TEXT("kind"),Spin?TEXT("heavy"):TEXT("light"));
        Data->SetStringField(TEXT("result"),Detail);
        Data->SetNumberField(TEXT("damage"),Detail==TEXT("hit")?Amount:0);
    }
    else if (Verb==TEXT("area_left"))
    {
        Data->SetStringField(TEXT("via"),Detail);
        Data->SetStringField(TEXT("from"),TEXT("whisperwood"));
        Data->SetStringField(TEXT("to"),TEXT("village"));
    }
    else if (!Detail.IsEmpty()) Data->SetStringField(TEXT("action"),Detail);
    Event(Verb,Player?Player->Slot:0,TEXT(""),&Site,Data,Source);
    if (Player && Verb==TEXT("thornling_defeated")) StoryCredit(*Player,TEXT("defeat"),TEXT("thornling"));
}

void ACampMode::Event(const FString& Verb,int32 Slot,const FString& Reason,const FGatherSite* Site,Object Payload,const FString& Source)
{
    Object Row=MakeShared<FJsonObject>(), Details=MakeShared<FJsonObject>();
    Row->SetNumberField(TEXT("v"),1);
    Row->SetStringField(TEXT("ts"),FDateTime::UtcNow().ToIso8601());
    Row->SetNumberField(TEXT("game_day"),Story.Day);
    Row->SetStringField(TEXT("actor"),Source.IsEmpty() ? (Slot ? Key(Slot) : FString(TEXT("world"))) : Source);
    Row->SetStringField(TEXT("verb"),Verb);
    Row->SetStringField(TEXT("target"),TEXT("hazelett"));
    Row->SetField(TEXT("pos"),MakeShared<FJsonValueNull>());
    const Object* Player=nullptr;
    if (Site && Payload)
    {
        Details=Payload;
        Row->SetStringField(TEXT("target"),Site->Id);
        const auto Q=CampRules::ToSave({Site->Point.X,Site->Point.Y,Site->Point.Z});
        TArray<TSharedPtr<FJsonValue>> Pos;
        for (double C:{Q.X,Q.Y,Q.Z}) Pos.Add(MakeShared<FJsonValueNumber>(C));
        Row->SetArrayField(TEXT("pos"),Pos);
    }
    else if (Slot && Players->TryGetObjectField(Key(Slot),Player))
    {
        Row->SetArrayField(TEXT("pos"),(*Player)->GetArrayField(TEXT("position")));
        FString Area;
        if ((*Player)->TryGetStringField(TEXT("area"),Area)) Details->SetStringField(TEXT("area"),Area);
        if (Verb==TEXT("area_entered") || Verb==TEXT("area_left"))
        {
            Row->SetStringField(TEXT("target"),TEXT("whisperwood"));
            Details->SetStringField(TEXT("via"),TEXT("wren_trail"));
            Details->SetStringField(TEXT("from"),Verb==TEXT("area_entered") ? TEXT("village") : TEXT("whisperwood"));
            Details->SetStringField(TEXT("to"),Area);
        }
        for (const TCHAR* K : {TEXT("slot"),TEXT("name"),TEXT("color")}) Details->SetField(K,(*Player)->Values[K]);
        const Object* Look=nullptr;
        Details->SetObjectField(TEXT("look"),(*Player)->TryGetObjectField(TEXT("look"),Look)
            ? *Look : MakeShared<FJsonObject>());
    }
    if (!Reason.IsEmpty())
    {
        Details->SetStringField(Verb==TEXT("world_loaded") ? TEXT("source") : TEXT("reason"),Reason);
        Details->SetNumberField(TEXT("bytes"),IFileManager::Get().FileSize(*(Dir/TEXT("world.json"))));
    }
    Row->SetObjectField(TEXT("details"),Details);
    if (!FFileHelper::SaveStringToFile(Encode(Row)+TEXT("\n"),*(Dir/TEXT("events.jsonl")),
        FFileHelper::EEncodingOptions::ForceUTF8WithoutBOM,&IFileManager::Get(),FILEWRITE_Append))
        CAMP_LOG(Error,TEXT("Camp event write failed"));
    CAMP_LOG(Display,TEXT("Camp %s slot=%d %s"),*Verb,Slot,*Reason);
}
void ACampMode::Save(const FString& Reason)
{
    if (!bReady) return;
    for (const auto& Pair:Slots) Capture(Pair.Key,Pair.Value);
    if (const auto* State=GetWorld()->GetGameState<ACampState>(); State && State->HasBegunPlay())
    {
        Root->SetNumberField(TEXT("duet_seconds"),State->MusicTime());
        Root->SetObjectField(TEXT("baxter"),State->Dog.Snapshot(State->StageTime()));
        if (State->Pack.Num()==BladeRules::PackSize)
            Root->SetObjectField(TEXT("whisperwood"),State->Thorns.Snapshot(State->Pack,State->StageTime()));
        if (State->Opening.Run) Root->SetObjectField(TEXT("opening"),State->Opening.Snapshot(State->StageTime()));
    }
    if (Story.Day) Root->SetObjectField(TEXT("story"),Story.Snapshot());
    Root->SetObjectField(TEXT("trade"),Trade.Snapshot());
    Root->SetObjectField(TEXT("gathering"),Store.Snapshot(Clock()));
    Root->SetStringField(TEXT("last_saved_at"),FDateTime::UtcNow().ToIso8601());
    const FString Path=Dir/TEXT("world.json"), Temp=Path+TEXT(".tmp"), Data=Encode(Root);
    auto& FS=IFileManager::Get();
    if (Data.IsEmpty() || !FFileHelper::SaveStringToFile(Data,*Temp,FFileHelper::EEncodingOptions::ForceUTF8WithoutBOM)
        || (bPrimaryValid && FS.Copy(*(Path+TEXT(".bak")),*Path)!=COPY_OK) || !ReplaceWorld(FS,Temp,Path))
    {
        CAMP_LOG(Error,TEXT("Camp save failed, check disk space and write access"));
        return;
    }
    bPrimaryValid=true;
    Event(TEXT("world_saved"),0,Reason);
}
void ACampMode::StartPlay()
{
    if (auto* State=GetGameState<ACampState>())
    {
        State->Field=Store.Layout;
        State->Trade=Trade;
        if (Story.HasHunt())
        {
            Story.Hunt.Resume(State->StageTime());
            if (Story.Day==4 && Story.Phase==FFamilyStory::Dusk) Story.Hunt.OutTheDoor=State->StageTime();
        }
        State->Story=Story;
        if (bReady) State->Thorns.Restore(Root,State->Pack,State->StageTime());
        if (bReady) StartOpening(*State);
        const Object* DogData=nullptr;
        if (bReady && Root->TryGetObjectField(TEXT("baxter"),DogData))
            State->Dog.Restore(*DogData,State->StageTime());
        double At=CampRules::FirstPhrase;
        if (bReady) Root->TryGetNumberField(TEXT("duet_seconds"),At);
        State->DuetEpoch=State->GetServerWorldTimeSeconds()-CampRules::SavedPhrase(At);
        CAMP_LOG(Display,TEXT("DUET start=%.4f"),State->MusicTime());
    }
    Super::StartPlay();
    if (!bReady) return;
    GetWorldTimerManager().SetTimer(RegrowTimer,this,&ACampMode::Grow,.5f,true);
    GetWorldTimerManager().SetTimer(SaveTimer,this,&ACampMode::AutoSave,60.f,true);
}
void ACampMode::AutoSave() { Save(TEXT("timer")); }
void ACampMode::Logout(AController* PC)
{
    int32 Slot=0;
    if (Slots.RemoveAndCopyValue(PC,Slot))
    {
        Capture(PC,Slot);
        StoryRelease(Slot);
        if (Story.HasHunt())
        {
            auto& Player=Story.Hunt.Players[Slot-1];
            Player.Drawn=Player.Pending=false;
            Player.Contest=0;
            Player.Watch=0;
        }
        StorySeats();
        Event(TEXT("player_left"),Slot);
        Save(TEXT("leave"));
    }
    Super::Logout(PC);
}
void ACampMode::EndPlay(const EEndPlayReason::Type Reason)
{
    Save(TEXT("shutdown"));
    bReady=false;
    WorldLock.Reset();
    Super::EndPlay(Reason);
}
