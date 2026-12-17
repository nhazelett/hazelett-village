#include "Camp.h"
#include "CampFamily.h"
#include "CampTransport.h"
#include "CampRules.h"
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
FString LocalKey(int32 Slot) { return FString::Printf(TEXT("local-%d"), Slot); }
FString Encode(const Object& Doc)
{
    FString Text;
    auto Writer = TJsonWriterFactory<TCHAR,TCondensedJsonPrintPolicy<TCHAR>>::Create(&Text);
    return FJsonSerializer::Serialize(Doc.ToSharedRef(), Writer) ? Text : FString();
}
bool Pose(const Object& Row,FVector& P,double& Yaw)
{
    const TArray<TSharedPtr<FJsonValue>>* V=nullptr;
    if (!Row.IsValid() || !Row->TryGetArrayField(TEXT("position"),V) || V->Num()!=3 ||
        !Row->TryGetNumberField(TEXT("yaw"),Yaw) || !FMath::IsFinite(Yaw)) return false;
    double X,Y,Z;
    if (!(*V)[0]->TryGetNumber(X) || !(*V)[1]->TryGetNumber(Y) || !(*V)[2]->TryGetNumber(Z)) return false;
    auto Converted=CampRules::ToEngine({X,Y,Z});
    P=FVector(Converted.X,Converted.Y,Converted.Z);
    return !P.ContainsNaN() && FMath::Abs(P.X)<11000 && FMath::Abs(P.Y)<11000 && P.Z>=88 && P.Z<1250;
}
}
FString ACampMode::Key(int32 Slot) const
{
    const FString* OnlineId=Accounts.Find(Slot);
    return OnlineId?*OnlineId:LocalKey(Slot);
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
    if (Candidate->TryGetNumberField(TEXT("schema_version"),Version) && Version>5)
    {
        bNewerSave=true;
        return false;
    }
    const Object* Rows=nullptr;
    FString World;
    if (!Candidate->TryGetNumberField(TEXT("schema_version"),Version) || (Version!=1 && Version!=2 && Version!=3 && Version!=4 && Version!=5) ||
        !Candidate->TryGetStringField(TEXT("world"),World) || World!=TEXT("campfire") ||
        !Candidate->TryGetObjectField(TEXT("players"),Rows) || (Version==1 && (*Rows)->Values.Num()>8)) return false;
    for (const auto& Pair : (*Rows)->Values)
    {
        const Object* Row=nullptr;
        int32 Slot=0;
        FVector P;
        double Yaw;
        FString Name;
        if (!Pair.Value->TryGetObject(Row) || !(*Row)->TryGetNumberField(TEXT("slot"),Slot) ||
            Slot<1 || Slot>8 || !(*Row)->TryGetStringField(TEXT("name"),Name) ||
            !Pose(*Row,P,Yaw)) return false;
        // Keep all slot-based records during the v1 upgrade. Online keys are SteamID64.
        const FString Identifier(Pair.Key.ToView());
        if (Identifier!=LocalKey(Slot) && (Version<2 || Identifier.Len()!=17 ||
            !Identifier.IsNumeric() || !Identifier.StartsWith(TEXT("76561")))) return false;
    }
    const Object* Gathering=nullptr;
    Timber::FBook CandidateBook;
    CandidateBook.Kit=Book.Kit;
    if (Version>=4 && !CandidateBook.Restore(Candidate)) return false;
    if ((Version>=3 || Candidate->HasField(TEXT("gathering"))) &&
        (!Candidate->TryGetObjectField(TEXT("gathering"),Gathering) || !Store.Restore(*Gathering))) return false;
    Book=MoveTemp(CandidateBook);
    Candidate->SetNumberField(TEXT("schema_version"),5);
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
    if (bTitle) return; // Browsing and failed connections never open the host's save.
    Dir=FPaths::ProjectSavedDir()/TEXT("Worlds/campfire");
    if (UGameplayStatics::HasOption(Options,TEXT("Family")))
    {
        if (!GetGameInstance<UCampInstance>()->Family->Hosting() || !CampTransport::IsSteamWorld(GetWorld()))
        {
            Error=TEXT("A Steam lobby is required.");
            return;
        }
        Dir=FPaths::ProjectSavedDir()/TEXT("Worlds/family");
    }
    FString RunID;
    if (FParse::Value(FCommandLine::Get(),TEXT("CampTest="),RunID) && RunID.IsNumeric() && RunID.Len()<=16)
        Dir=FPaths::ProjectSavedDir()/TEXT("Tests")/RunID;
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
    if (!Book.Kit.Load() || !Store.Open(FPaths::ProjectDir()/TEXT("World")))
    {
        Error=TEXT("Invalid clearing or world drop. No saved data changed.");
        UE_LOG(LogTemp,Error,TEXT("%s"),*Error);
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
        UE_LOG(LogTemp, Error, TEXT("%s"),*Error);
        return;
    }
    else
    {
        Root=MakeShared<FJsonObject>();
        Players=MakeShared<FJsonObject>();
        Root->SetNumberField(TEXT("schema_version"),5);
        Root->SetStringField(TEXT("world"),TEXT("campfire"));
        Root->SetStringField(TEXT("created_at"),FDateTime::UtcNow().ToIso8601());
        Root->SetObjectField(TEXT("players"),Players);
        bReady=true;
        Event(TEXT("world_created"));
        Save(TEXT("initial"));
    }
    GetWorld()->SpawnActor<APlayerStart>(FVector(0,425,93),FRotator::ZeroRotator);
}
FString ACampMode::InitNewPlayer(APlayerController* PC,const FUniqueNetIdRepl& Id,const FString& Options,const FString& Portal)
{
    if (bTitle) return Super::InitNewPlayer(PC,Id,Options,Portal);
    if (!bReady) return TEXT("World unavailable");
    FString Account;
    if (CampTransport::IsSteamWorld(GetWorld()))
    {
        auto& Family=*GetGameInstance<UCampInstance>()->Family;
        if (!PC->IsLocalController() && !FCampFamily::Compatible(UGameplayStatics::ParseOption(Options,TEXT("CampBuild"))))
            return TEXT("Update your game.");
        Account=CampTransport::Peer(PC);
        if (!Family.Authorize(Account)) return TEXT("Friends in this lobby only.");
        if (Accounts.FindKey(Account)) return TEXT("Already connected.");
    }
    const FString Requested=UGameplayStatics::ParseOption(Options,TEXT("Slot"));
    int32 Slot=0;
    if (!Account.IsEmpty())
    {
        const Object* Prior=nullptr;
        if (Players->TryGetObjectField(Account,Prior))
            (*Prior)->TryGetNumberField(TEXT("slot"),Slot);
        if (Slots.FindKey(Slot)) Slot=0;
    }
    else if (!Requested.IsEmpty())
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
        if (!Slot && Account.IsEmpty())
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
    if (!Account.IsEmpty() && !Slot)
    {
        // Prefer colors that do not already belong to a returning guest.
        TSet<int32> Reserved;
        for (auto& Pair:Players->Values)
        {
            int32 Prior=0;
            if (Pair.Value->AsObject()->TryGetNumberField(TEXT("slot"),Prior)) Reserved.Add(Prior);
        }
        Slot=CampRules::Allocate(0,[&](int32 S){return Reserved.Contains(S) || Slots.FindKey(S);});
    }
    Slot=CampRules::Allocate(Slot,[this](int32 S){return Slots.FindKey(S)!=nullptr;});
    if (!Slot) return TEXT("Local slot unavailable");
    FString Error=Super::InitNewPlayer(PC,Id,Options,Portal);
    if (!Error.IsEmpty()) return Error;
    Slots.Add(PC,Slot);
    if (!Account.IsEmpty()) Accounts.Add(Slot,Account);
    FString Label=FString::Printf(TEXT("Player %d"),Slot);
    if (!Account.IsEmpty())
    {
        FString Persona=GetGameInstance<UCampInstance>()->Family->Persona(Account);
        Persona.ReplaceInline(TEXT("\r"),TEXT(" "));
        Persona.ReplaceInline(TEXT("\n"),TEXT(" "));
        if (!Persona.IsEmpty()) Label=Persona;
    }
    const Object* Old=nullptr;
    if (Players->TryGetObjectField(Key(Slot),Old)) (*Old)->TryGetStringField(TEXT("name"),Label);
    if (!Name.IsEmpty()) Label=Name;
    ChangeName(PC,Label,false);
    return FString();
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
    if (Players->TryGetObjectField(Key(Slot),Old)) Pose(*Old,P,Yaw);
    RestartPlayerAtTransform(PC,FTransform(FRotator(0,-FMath::RadiansToDegrees(Yaw),0),P));
    SecureSpawn(PC);
    if (auto* Pawn=Cast<ACamper>(PC->GetPawn()))
    {
        Pawn->SetSlot(Slot);
        PC->SetControlRotation(FRotator(-13,Pawn->GetActorRotation().Yaw,0));
        Capture(PC,Slot);
        Event(TEXT("player_joined"),Slot);
        Save(TEXT("join"));
    }
}
void ACampMode::Capture(AController* PC,int32 Slot)
{
    if (!IsValid(PC) || !IsValid(PC->GetPawn()) || !PC->GetPlayerState<APlayerState>()) return;
    const FVector P=PC->GetPawn()->GetActorLocation();
    if (P.ContainsNaN() || P.Z<88 || P.Z>=1250 || FMath::Abs(P.X)>=11000 || FMath::Abs(P.Y)>=11000) return;
    Object Row=MakeShared<FJsonObject>();
    Row->SetStringField(TEXT("name"),PC->GetPlayerState<APlayerState>()->GetPlayerName());
    Row->SetNumberField(TEXT("slot"),Slot);
    Row->SetStringField(TEXT("color"),CampRules::Colors[Slot-1]);
    TArray<TSharedPtr<FJsonValue>> A;
    auto Converted=CampRules::ToSave({P.X,P.Y,P.Z});
    for (double C : {Converted.X,Converted.Y,Converted.Z}) A.Add(MakeShared<FJsonValueNumber>(C));
    Row->SetArrayField(TEXT("position"),A);
    Row->SetNumberField(TEXT("yaw"),-FMath::DegreesToRadians(PC->GetPawn()->GetActorRotation().Yaw));
    Players->SetObjectField(Key(Slot),Row);
}
void ACampMode::Event(const FString& Verb,int32 Slot,const FString& Reason,const FGatherSite* Site,Object Payload)
{
    Object Row=MakeShared<FJsonObject>(), Details=MakeShared<FJsonObject>();
    Row->SetNumberField(TEXT("v"),1);
    Row->SetStringField(TEXT("ts"),FDateTime::UtcNow().ToIso8601());
    Row->SetNumberField(TEXT("game_day"),0);
    Row->SetStringField(TEXT("actor"),Slot ? Key(Slot) : FString(TEXT("world")));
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
        for (const TCHAR* K : {TEXT("slot"),TEXT("name"),TEXT("color")}) Details->SetField(K,(*Player)->Values[K]);
        Details->SetObjectField(TEXT("look"),MakeShared<FJsonObject>());
    }
    if (!Reason.IsEmpty())
    {
        Details->SetStringField(Verb==TEXT("world_loaded") ? TEXT("source") : TEXT("reason"),Reason);
        Details->SetNumberField(TEXT("bytes"),IFileManager::Get().FileSize(*(Dir/TEXT("world.json"))));
    }
    Row->SetObjectField(TEXT("details"),Details);
    if (!FFileHelper::SaveStringToFile(Encode(Row)+TEXT("\n"),*(Dir/TEXT("events.jsonl")),
        FFileHelper::EEncodingOptions::ForceUTF8WithoutBOM,&IFileManager::Get(),FILEWRITE_Append))
        UE_LOG(LogTemp,Error,TEXT("Camp event write failed"));
    UE_LOG(LogTemp,Display,TEXT("Camp %s slot=%d %s"),*Verb,Slot,*Reason);
}
void ACampMode::Save(const FString& Reason)
{
    if (!bReady) return;
    for (const auto& Pair:Slots) Capture(Pair.Key,Pair.Value);
    Book.Snapshot(Root);
    Root->SetObjectField(TEXT("gathering"),Store.Snapshot(Clock()));
    Root->SetStringField(TEXT("last_saved_at"),FDateTime::UtcNow().ToIso8601());
    const FString Path=Dir/TEXT("world.json"), Temp=Path+TEXT(".tmp"), Data=Encode(Root);
    auto& FS=IFileManager::Get();
    if (Data.IsEmpty() || !FFileHelper::SaveStringToFile(Data,*Temp,FFileHelper::EEncodingOptions::ForceUTF8WithoutBOM)
        || (bPrimaryValid && FS.Copy(*(Path+TEXT(".bak")),*Path)!=COPY_OK) || !ReplaceWorld(FS,Temp,Path))
    {
        UE_LOG(LogTemp,Error,TEXT("Camp save failed, check disk space and write access"));
        return;
    }
    bPrimaryValid=true;
    Event(TEXT("world_saved"),0,Reason);
}
void ACampMode::StartPlay()
{
    if (bReady)
    {
        auto* State=GetGameState<ACampState>();
        State->Field=Store.Layout;
        State->Kit=Book.Kit;
        State->Publish(Book);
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
        Event(TEXT("player_left"),Slot);
        Accounts.Remove(Slot);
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
