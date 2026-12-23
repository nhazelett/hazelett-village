#include "Camp.h"
#include "CampProfiles.h"
#include "CampJournal.h"
#include "CampWardrobe.h"
#include "CampRules.h"
#include "TrailRules.h"
#include "ValleyGrove.h"
#include "ValleyMovement.h"
#include "CollisionShape.h"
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
// A virus scan, backup or anything else reading a save makes Windows refuse
// to replace it for a few milliseconds. This runs on the game thread, so
// play only waits a frame or two. Closing the game can wait for longer.
template<typename F> bool Persist(const TCHAR* Step,double Patience,F&& Try)
{
    const double Began=FPlatformTime::Seconds();
    uint32 Code=0;
    for (int32 Tries=1;;++Tries)
    {
        const bool Done=Try();
        if (!Done) Code=FPlatformMisc::GetLastError();
        const double Spent=FPlatformTime::Seconds()-Began;
        if (Done && Tries>1)
            CAMP_LOG(Display,TEXT("Camp save %s took %d tries and %.0f ms, last error %u"),Step,Tries,Spent*1000.,Code);
        if (Done) return true;
        if (Spent>=Patience)
        {
            CAMP_LOG(Error,TEXT("Camp save could not %s in %d tries and %.0f ms, error %u"),Step,Tries,Spent*1000.,Code);
            return false;
        }
        FPlatformProcess::Sleep(.002f);
    }
}
FString Key(int32 Slot) { return FString::Printf(TEXT("local-%d"), Slot); }
// A guest can log out on a stump. If the host played until it grew back,
// return them on the nearest clear side without delaying the tree for days.
FVector ReturnPoint(UWorld& World,const FClearing& Field,const FVector& Saved,double Facing)
{
    const FGatherSite* Blocked=nullptr;
    auto Check=[&](const FGatherSite& Site)
    {
        if (Site.Damage<0 || (!Site.Tree() && !Site.Rock())) return;
        const double Height=Site.Tree()?405.:105.*Site.DisplayScale();
        if (Saved.Z-90.>=Site.Point.Z+Height || Saved.Z+90.<Site.Point.Z-64.) return;
        // The valley uses seven-sided trunks. Test the inscribed radius
        // so that leaning against the outside does not shift a valid save.
        const double Inner=Site.Width()*(Site.Outside()?.90:.99);
        if (FVector::DistSquared2D(Saved,Site.Point)<FMath::Square(Inner+36.)) Blocked=&Site;
    };
    for (const auto& Site:Field.Sites) Check(Site);
    FValleyGrove::Get().Around(Saved,240.,[&](int32 I){ Check(Field.At(Field.Sites.Num()+I)); });
    if (!Blocked) return Saved;

    const double Start=FVector::DistSquared2D(Saved,Blocked->Point)<1.?
        Facing:(Saved-Blocked->Point).Rotation().Yaw;
    for (int Ring=0;Ring<4;++Ring)
        for (int Step=0;Step<16;++Step)
        {
            const double Turn=Start+22.5*((Step+1)/2)*(Step%2?1.:-1.);
            FVector P=Blocked->Point+FRotator(0,Turn,0).Vector()*(Blocked->Width()+69.+84.*Ring);
            const Vale::XY XY{P.X*.01,P.Y*.01};
            if (XY.Box()>=Vale::Extent || ValleyTravel::FWater(P).Wet) continue;
            P.Z=98.+(Vale::InsideGlen(XY)?0.:100.*Vale::Ground(XY));
            if (FMath::Abs(P.Z-Blocked->Point.Z-98.)>110. || !Field.Room(P,35.,Turn)) continue;
            if (!World.OverlapBlockingTestByChannel(P,FQuat::Identity,ECC_Pawn,FCollisionShape::MakeCapsule(40.f,90.f)))
                return P;
        }
    return Saved;
}

FString Encode(const Object& Doc)
{
    FString Text;
    auto Writer = TJsonWriterFactory<TCHAR,TCondensedJsonPrintPolicy<TCHAR>>::Create(&Text);
    return FJsonSerializer::Serialize(Doc.ToSharedRef(), Writer) ? Text : FString();
}

Object EventHeader(int32 Day,const FString& Actor,const FString& Verb)
{
    auto Row=MakeShared<FJsonObject>();
    Row->SetNumberField(TEXT("v"),1);
    Row->SetStringField(TEXT("ts"),FDateTime::UtcNow().ToIso8601());
    Row->SetNumberField(TEXT("game_day"),Day);
    Row->SetStringField(TEXT("actor"),Actor);
    Row->SetStringField(TEXT("verb"),Verb);
    Row->SetStringField(TEXT("target"),TEXT("hazelett"));
    Row->SetField(TEXT("pos"),MakeShared<FJsonValueNull>());
    return Row;
}

void AppendEvent(const FString& Dir,const Object& Row,const Object& Details)
{
    Row->SetObjectField(TEXT("details"),Details);
    const FString Line=Encode(Row)+TEXT("\n");
    if (!Persist(TEXT("add an event"),.02,[&]{ return FFileHelper::SaveStringToFile(Line,*(Dir/TEXT("events.jsonl")),
        FFileHelper::EEncodingOptions::ForceUTF8WithoutBOM,&IFileManager::Get(),FILEWRITE_Append); }))
        CAMP_LOG(Error,TEXT("Camp event write failed"));
}
}

void CampProfiles::LogPreview(const FString& Dir,int32 Day)
{
    AppendEvent(Dir,EventHeader(Day,TEXT("world"),TEXT("preview_created")),MakeShared<FJsonObject>());
}

bool CampProfiles::Commit(const Object& Data,const FString& Path,bool Backup,double Patience)
{
    auto& FS=IFileManager::Get();
    const FString Temp=Path+TEXT(".tmp"), Text=Encode(Data);
    if (Text.IsEmpty())
    {
        CAMP_LOG(Error,TEXT("Camp save could not be encoded"));
        return false;
    }
    return Persist(TEXT("write"),Patience,[&]{ return FFileHelper::SaveStringToFile(Text,*Temp,FFileHelper::EEncodingOptions::ForceUTF8WithoutBOM); })
        && (!Backup || Persist(TEXT("copy"),Patience,[&]{ return FS.Copy(*(Path+TEXT(".bak")),*Path)==COPY_OK; }))
        && Persist(TEXT("replace"),Patience,[&]{ return ReplaceWorld(FS,Temp,Path); });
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
    CampProfiles::FSave Saved;
    Saved.Store=Store;
    if (!Saved.Read(Path))
    {
        bNewerSave=Saved.bNewerSave;
        return false;
    }
    if (!HomeName.IsEmpty() && Saved.Players->Values.Num() && !Saved.Owner(HomeName)) return false;
    Root=MoveTemp(Saved.Root);
    Players=MoveTemp(Saved.Players);
    Story=MoveTemp(Saved.Story);
    Trade=MoveTemp(Saved.Trade);
    Buildings=MoveTemp(Saved.Buildings);
    Store=MoveTemp(Saved.Store);
    return true;
}
void ACampMode::InitGame(const FString& Map,const FString& Options,FString& Error)
{
    Super::InitGame(Map,Options,Error);
    if (!Error.IsEmpty()) return;
    const bool Preview=CampProfiles::MyValley();
    if (!Preview && FCString::Strifind(FCommandLine::Get(),TEXT("ValleyFrom=")))
    {
        Error=TEXT("Use the Development launcher for a personal valley preview.");
        return;
    }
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
    if (!FBuildKit::Get().Valid)
    {
        Error=TEXT("Check World/building.json. No saved data changed.");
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
    FString RunID;
    if (CampProfiles::Practice() && TestWorld(RunID))
        Dir=FPaths::ProjectSavedDir()/TEXT("Tests")/RunID;
    else if ((FCString::Strifind(FCommandLine::Get(),TEXT("CampTest=")) && !TestWorld(RunID)) ||
             (FParse::Param(FCommandLine::Get(),TEXT("ProfileProof")) && !TestWorld(RunID)) ||
             FParse::Param(FCommandLine::Get(),TEXT("FitReview")) ||
             FParse::Param(FCommandLine::Get(),TEXT("FitManual")) ||
             FCString::Strifind(FCommandLine::Get(),TEXT("FitStudy=")))
    {
        Error=TEXT("An isolated test world needs a 1-16 digit ID");
        return;
    }
    else
    {
        HomeName=UGameplayStatics::ParseOption(Options,TEXT("Camper"));
        auto* Game=GetGameInstance<UCampInstance>();
        Dir=CampProfiles::Folder(HomeName);
        if (Dir.IsEmpty())
        {
            bTitle=true;
            Game->Message=TEXT("Enter your name to open your own village.");
            return;
        }
        Game->Nickname=HomeName;
        bHosting=UGameplayStatics::HasOption(Options,TEXT("listen"));
        if ((bHosting || Preview) && !CampProfiles::FSave().Inspect(HomeName,Game->Message))
        {
            bTitle=true;
            return;
        }
    }
    auto& FS=IFileManager::Get();
    const FString File=Dir/TEXT("world.json");
    if (!FS.MakeDirectory(*Dir,true)) { Error=TEXT("Cannot create camp save folder"); return; }
    // Hold an exclusive handle through shutdown, including the last save.
    WorldLock.Reset(FS.CreateFileWriter(*(Dir/TEXT("host.lock")),FILEWRITE_Silent));
    if (!WorldLock)
    {
        bTitle=true;
        GetGameInstance<UCampInstance>()->Message=TEXT("That village is already open. Choose a different player.");
        return;
    }
    bPrimaryValid=Load(File);
    if (bPrimaryValid || (!bNewerSave && Load(File+TEXT(".bak"))))
    {
        // Recheck the copy actually opened under the world lock.
        if ((bHosting || Preview) && (!Story.ReadyForCompany() || !Players->HasField(Key(1)) ||
            !CampProfiles::CheckProfile(Players->GetObjectField(Key(1)),Story,1)))
        {
            bTitle=true;
            WorldLock.Reset();
            GetGameInstance<UCampInstance>()->Message=TEXT("Finish the tutorial before hosting.");
            return;
        }
        if (!HomeName.IsEmpty() && Players->HasField(Key(1)))
        {
            const auto Saved=Players->GetObjectField(Key(1))->GetStringField(TEXT("name"));
            if (CampProfiles::Valid(Saved)) HomeName=Saved;
        }
        if (!HomeName.IsEmpty() && Story.Day==0) Story.Day=1;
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
        if (bHosting || Preview)
        {
            bTitle=true;
            WorldLock.Reset();
            GetGameInstance<UCampInstance>()->Message=TEXT("No finished village found for that name.");
            return;
        }
        Root=MakeShared<FJsonObject>();
        Players=MakeShared<FJsonObject>();
        Root->SetNumberField(TEXT("schema_version"),4);
        Root->SetStringField(TEXT("world"),TEXT("campfire"));
        Root->SetStringField(TEXT("created_at"),FDateTime::UtcNow().ToIso8601());
        Root->SetObjectField(TEXT("players"),Players);
        bReady=true;
        if (!HomeName.IsEmpty() && FStoryBook::Get().Days.Contains(1)) Story.Day=1;
        Event(TEXT("world_created"));
        Save(TEXT("initial"));
    }
    StartStory();
    GetWorld()->SpawnActor<APlayerStart>(FVector(0,425,93),FRotator::ZeroRotator);
}
void ACampMode::PreLogin(const FString& Options,const FString& Address,const FUniqueNetIdRepl& Id,FString& Error)
{
    Super::PreLogin(Options,Address,Id,Error);
    // This milestone shares profiles on this PC. Remote machines cannot
    // select a local family member's character through a network URL.
    if (Error.IsEmpty() && !HomeName.IsEmpty() &&
        (!bHosting || !bReady || !Story.ReadyForCompany() ||
         (Address!=TEXT("127.0.0.1") && Address!=TEXT("::1") && !Address.StartsWith(TEXT("127.0.0.1:")))))
        Error=TEXT("This village is not accepting visits.");
}

FString ACampMode::InitNewPlayer(APlayerController* PC,const FUniqueNetIdRepl& Id,const FString& Options,const FString& Portal)
{
    const bool Local=PC->IsLocalPlayerController();
    if (bTitle) return Local?Super::InitNewPlayer(PC,Id,Options,Portal):TEXT("No village is hosting.");
    if (!bReady) return TEXT("World unavailable");
    const FString Requested=UGameplayStatics::ParseOption(Options,TEXT("Slot"));
    int32 Slot=0;
    if (!Requested.IsEmpty())
    {
        if (Requested.Len()!=1 || !Requested.IsNumeric()) return TEXT("Invalid local slot");
        Slot=FCString::Atoi(*Requested);
        if (!CampRules::ValidSlot(Slot)) return TEXT("Invalid local slot");
    }
    FString Name=UGameplayStatics::ParseOption(Options,TEXT("Camper"));
    const bool Visitor=!HomeName.IsEmpty() && !Local;
    if (Visitor)
    {
        if (!bHosting || !Story.ReadyForCompany() || UGameplayStatics::HasOption(Options,TEXT("Slot")) ||
            !CampProfiles::Valid(Name) || HomeName.Equals(Name,ESearchCase::IgnoreCase))
            return TEXT("Choose a different player who has finished the tutorial.");
    }
    else if (!HomeName.IsEmpty())
    {
        Name=HomeName;
        Slot=1;
    }
    else if (!Local && Story.Campaign() && !FParse::Param(FCommandLine::Get(),TEXT("TrailPeers")))
        return TEXT("Chapter previews are for one player.");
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
    // Empty seats may still own a home, growing crops or a pie on the shelf.
    if (Visitor && !Slot)
    {
        for (int32 S=2;S<=CampRules::Capacity;++S)
            if (!Players->HasField(Key(S)) && !Slots.FindKey(S)) { Slot=S; break; }
        if (!Slot) return TEXT("This village already has eight residents.");
    }
    Slot=CampRules::Allocate(Slot,[this](int32 S){return Slots.FindKey(S)!=nullptr;});
    if (!Slot) return TEXT("Local slot unavailable");
    FString Error=Super::InitNewPlayer(PC,Id,Options,Portal);
    if (!Error.IsEmpty()) return Error;
    if (Visitor)
    {
        auto Visit=MakeShared<CampProfiles::FVisit>();
        if (!Visit->Arrive(Name,Slot,Players,Story))
            return TEXT("Finish your own tutorial and close your village before visiting.");
        Name=Visit->Name;
        Visits.Add(Slot,MoveTemp(Visit));
    }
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
    if (Players->TryGetObjectField(Key(Slot),Old)) CampProfiles::Pose(*Old,P,Yaw,Wood,Store.Layout.bOpen);
    if (Wood && FThorn::InDeep(P))
    {
        // The trip ended while this camper was away. Start back at the marker.
        const auto* State=GetGameState<ACampState>();
        if (!State || !State->Deep.Level) P=ACamper::DeepLanding(DeepWay::Back,1,Slot-1);
    }
    if (Old && !Wood && Store.Layout.bOpen) P=Works::Free(Buildings.Pieces,ReturnPoint(*GetWorld(),Store.Layout,P,-FMath::RadiansToDegrees(Yaw)));
    RestartPlayerAtTransform(PC,FTransform(FRotator(0,-FMath::RadiansToDegrees(Yaw),0),P));
    if (auto* Pawn=Cast<ACamper>(PC->GetPawn()))
    {
        Pawn->bInWood=Wood;
        if (Old) Pawn->Blade.Restore(*Old,Wood,Story.Kitchen.For(Slot).MaxStamina(),
            BladeRules::Health+FVillageSkills::HeartIn(*Old));
        Pawn->Skills.Restore(Old?*Old:nullptr);
        Pawn->SetSlot(Slot,ReadLook(Old,Slot));
        // The world-start notification travels on the game-state channel.
        // A seated guest needs that initial snapshot even in an idle camp.
        if (auto* State=GetGameState<ACampState>())
        {
            if (Wood && State->Opening.Active()) State->Opening.Left|=FCampOpening::Bit(Slot);
            Pawn->Blade.Waiting=Wood && !Pawn->Blade.Down() && FThorn::InFight(P);
            State->ForceNetUpdate();
        }
        PC->SetControlRotation(FRotator(-9,Pawn->GetActorRotation().Yaw,0));
        Capture(PC,Slot);
        StorySeats();
        Event(TEXT("player_joined"),Slot);
        if (const auto* Visiting=Visits.Find(Slot))
            VisitEvent(Slot,(*Visiting)->FromHost?TEXT("host"):TEXT("home"),true);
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
    if (!TrailRules::Playable(Local,Pawn->bInWood,FVillagePlan::Get().West+10.,Store.Layout.bOpen)) return;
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
    int32 Amount,const FString& Detail,const FString& Source,bool Spin)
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
        if (Source==TEXT("old_stump"))
            Data->SetStringField(TEXT("attack"),Spin?TEXT("stump_sweep"):TEXT("stump_stomp"));
        else if (Source.StartsWith(TEXT("mossback")))
            Data->SetStringField(TEXT("attack"),Spin?TEXT("mossback_charge"):TEXT("mossback_gore"));
        else if (Source.StartsWith(TEXT("wisp")))
            Data->SetStringField(TEXT("attack"),Spin?TEXT("wisp_flare"):TEXT("wisp_dart"));
        else Data->SetStringField(TEXT("attack"),Spin?TEXT("thornling_spin"):TEXT("thornling_lunge"));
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
    if (Player && Verb==TEXT("boss_defeated")) StumpFelled(*Player);
}

void ACampMode::Event(const FString& Verb,int32 Slot,const FString& Reason,const FGatherSite* Site,Object Payload,const FString& Source)
{
    const auto Actor=Source.IsEmpty() ? (Slot ? Key(Slot) : FString(TEXT("world"))) : Source;
    Object Row=EventHeader(Story.Day,Actor,Verb), Details=MakeShared<FJsonObject>();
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
    AppendEvent(Dir,Row,Details);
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
        if (State->Deep.Best || State->Deep.Level) Root->SetObjectField(TEXT("deep_wood"),State->Deep.Snapshot());
        if (State->Opening.Run) Root->SetObjectField(TEXT("opening"),State->Opening.Snapshot(State->StageTime()));
    }
    if (Story.Day) Root->SetObjectField(TEXT("story"),Story.Snapshot());
    Root->SetObjectField(TEXT("trade"),Trade.Snapshot());
    if (!Buildings.Empty()) Root->SetObjectField(TEXT("building"),Buildings.Snapshot());
    bBuildUnsaved=false;
    Root->SetObjectField(TEXT("gathering"),Store.Snapshot(Clock()));
    Root->SetStringField(TEXT("last_saved_at"),FDateTime::UtcNow().ToIso8601());
    if (!HomeName.IsEmpty())
        for (int32 Seat=1;Seat<=CampRules::Capacity;++Seat)
        {
            const Object* Row=nullptr;
            if ((Seat==1 || Visits.Contains(Seat)) && Players->TryGetObjectField(Key(Seat),Row))
                (*Row)->SetNumberField(TEXT("profile_revision"),double(CampProfiles::Revision(*Row)+1));
        }
    if (!CampProfiles::Commit(Root,Dir/TEXT("world.json"),bPrimaryValid,Reason==TEXT("shutdown")?1.:.03))
    {
        CAMP_LOG(Error,TEXT("Camp save failed, check disk space and write access"));
        // Try again soon instead of waiting for the next minute.
        GetWorldTimerManager().SetTimer(RetryTimer,this,&ACampMode::AutoSave,2.f,false);
        return;
    }
    bPrimaryValid=true;
    Event(TEXT("world_saved"),0,Reason);
    SaveProfiles(Reason);
}
void ACampMode::StartPlay()
{
    if (auto* State=GetGameState<ACampState>())
    {
        State->Field=Store.Layout;
        State->Trade=Trade;
        State->Publish(Buildings);
        if (Story.HasHunt())
        {
            Story.Hunt.Resume(State->StageTime());
            if (Story.Day==4 && Story.Phase==FFamilyStory::Dusk) Story.Hunt.OutTheDoor=State->StageTime();
        }
        State->Story=Story;
        if (bReady) State->Thorns.Restore(Root,State->Pack,State->StageTime());
        if (bReady && State->Deep.Restore(Root)) State->Thorns.Populate(*State,State->StageTime());
        if (bReady) StartOpening(*State);
        const Object* DogData=nullptr;
        if (bReady && Root->TryGetObjectField(TEXT("baxter"),DogData))
            State->Dog.Restore(*DogData,State->StageTime());
        double At=CampRules::FirstPhrase;
        if (bReady) Root->TryGetNumberField(TEXT("duet_seconds"),At);
        State->DuetEpoch=State->GetServerWorldTimeSeconds()-CampRules::SavedPhrase(At);
        State->ValleyEpoch=State->StageTime()-(Clock()-Store.OpenedAt);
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
            Player.Contest=false;
            Player.Prey.Empty();
            Player.Watch=0;
        }
        StorySeats();
        Event(TEXT("player_left"),Slot);
        Save(TEXT("leave"));
        Visits.Remove(Slot);
    }
    Super::Logout(PC);
}
void ACampMode::EndPlay(const EEndPlayReason::Type Reason)
{
    Save(TEXT("shutdown"));
    bReady=false;
    Visits.Reset();
    WorldLock.Reset();
    Super::EndPlay(Reason);
}
