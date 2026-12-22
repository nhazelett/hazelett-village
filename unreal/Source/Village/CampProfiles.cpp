#include "CampProfiles.h"
#include "CampRules.h"
#include "Story.h"
#include "TrailRules.h"
#include "HAL/FileManager.h"
#include "Misc/CommandLine.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"
#include "Serialization/JsonSerializer.h"

namespace CampProfiles
{
namespace
{
using Object=TSharedPtr<FJsonObject>;
FString Key(int32 Seat) { return FString::Printf(TEXT("local-%d"),Seat); }

FString Base()
{
#if !UE_BUILD_SHIPPING
    FString Id;
    if (ACampMode::TestWorld(Id)) return FPaths::ProjectSavedDir()/TEXT("Tests")/Id/TEXT("Worlds");
#endif
    return FPaths::ProjectSavedDir()/TEXT("Worlds");
}

// Pre-profile worlds used the generated name "Player 1" if the field was blank.
FString DisplayName(const Object& Rows)
{
    const Object* First=nullptr;
    FString Name;
    if (Rows && Rows->TryGetObjectField(Key(1),First)) (*First)->TryGetStringField(TEXT("name"),Name);
    if (Name==TEXT("Player 1")) return TEXT("Player-1");
    return Name;
}

FString SavedName(const FString& Dir)
{
    for (const auto* File:{TEXT("world.json"),TEXT("world.json.bak")})
    {
        FString Data;
        Object World;
        const Object* Rows=nullptr;
        if (FFileHelper::LoadFileToString(Data,*(Dir/File)) &&
            FJsonSerializer::Deserialize(TJsonReaderFactory<>::Create(Data),World) && World &&
            World->TryGetObjectField(TEXT("players"),Rows))
        {
            const auto Name=DisplayName(*Rows);
            if (Valid(Name)) return Name;
        }
    }
    return {};
}
}

bool Practice()
{
#if !UE_BUILD_SHIPPING
    // The automated networking exercises and direct chapter previews have
    // their own throwaway saves. They never issue a multiplayer unlock.
    FString Id;
    return ACampMode::TestWorld(Id) && !FParse::Param(FCommandLine::Get(),TEXT("ProfileProof"));
#else
    return false;
#endif
}

bool VisitTest()
{
#if !UE_BUILD_SHIPPING
    FString Id;
    return ACampMode::TestWorld(Id) && FParse::Param(FCommandLine::Get(),TEXT("ProfileProof")) &&
        FParse::Param(FCommandLine::Get(),TEXT("JoinProof")) &&
        !FCString::Strifind(FCommandLine::Get(),TEXT("StoryDay="));
#else
    return false;
#endif
}

int32 LastLesson()
{
    return VisitTest()?6:FVillagePlan::Get().TutorialDays;
}

bool Valid(const FString& Name)
{
    if (Name.IsEmpty() || Name.Len()>16) return false;
    for (TCHAR Ch:Name) if (!FChar::IsAlnum(Ch) && Ch!='-' && Ch!='_') return false;
    return true;
}

namespace
{
// Only the Development launcher opts into reading the story. Tests supply
// another numeric sandbox as the source. Neither accepts a path argument.
FString PreviewSource()
{
#if !UE_BUILD_SHIPPING
    FString From,Id;
    if (VisitTest() && ACampMode::TestWorld(Id) &&
        FParse::Value(FCommandLine::Get(),TEXT("ValleyFrom="),From))
    {
        if (From==TEXT("Story")) return FPaths::ProjectSavedDir()/TEXT("Worlds");
        if (From.IsEmpty() || From.Len()>16 || From==Id) return {};
        for (TCHAR Ch:From) if (Ch<'0' || Ch>'9') return {};
        return FPaths::ProjectSavedDir()/TEXT("Tests")/From/TEXT("Worlds");
    }
#endif
    return {};
}

FString FindFolder(const FString& Root,const FString& Name)
{
    if (!Valid(Name)) return {};
    const FString Legacy=Root/TEXT("campfire");
    if (SavedName(Legacy).Equals(Name,ESearchCase::IgnoreCase)) return Legacy;
    // A fixed prefix also keeps reserved Windows device names out of paths.
    return Root/(TEXT("camper-")+Name.ToLower());
}

void ListNames(const FString& Root,TArray<FString>& Result)
{
    TArray<FString> Folders;
    IFileManager::Get().FindFiles(Folders,*(Root/TEXT("camper-*")),false,true);
    Folders.Add(TEXT("campfire"));
    for (const auto& Leaf:Folders)
    {
        const auto Name=SavedName(Root/Leaf);
        if (Valid(Name) && (Leaf==TEXT("campfire") || Leaf.Equals(TEXT("camper-")+Name,ESearchCase::IgnoreCase)))
            Result.AddUnique(Name);
    }
}
}

bool MyValley() { return !PreviewSource().IsEmpty(); }

FString Folder(const FString& Name) { return FindFolder(Base(),Name); }

TArray<FString> Names()
{
    TArray<FString> Result;
    ListNames(Base(),Result);
    const auto Source=PreviewSource();
    if (!Source.IsEmpty()) ListNames(Source,Result);
    Result.Sort();
    return Result;
}

bool SelectPreview(const FString& Name,FString& Message,bool Start)
{
    const auto Source=PreviewSource();
    Message=TEXT("Finish Day 6 in Play the story to bring your camper here.");
    if (Source.IsEmpty() || !Valid(Name)) return false;
    const auto Dir=Folder(Name);
    const auto File=Dir/TEXT("world.json");
    auto& FS=IFileManager::Get();
    auto Exists=[&](){ return FS.FileExists(*File) || FS.FileExists(*(File+TEXT(".bak"))); };
    // Always prefer an existing preview, including one that needs recovery.
    // Re-importing on a failed validation would silently erase progress.
    if (Exists())
    {
        if (!FSave().Inspect(Name,Message)) return false;
        Message=TEXT("Continue your preview. Changes stay in My valley.");
        return true;
    }
    const auto Original=FindFolder(Source,Name)/TEXT("world.json");
    if (!FS.FileExists(*Original)) return false;
    FSave Solo;
    if (!Solo.Store.Open(FPaths::ProjectDir()/TEXT("World")) || !Solo.Read(Original) ||
        !Solo.Owner(Name) || Solo.Players->Values.Num()!=1)
    {
        Message=TEXT("Check this camper in Play the story first. Your save is safe.");
        return false;
    }
    if (!Solo.Story.ReadyForCompany()) return false;
    if (!CheckProfile(Solo.Players->GetObjectField(Key(1)),Solo.Story,1))
    {
        Message=TEXT("This camper needs attention before a visit. Your save is safe.");
        return false;
    }
    Message=TEXT("Play on a copy of your Day 6 village. Changes stay in My valley.");
    if (!Start) return true;

    // Browsing never reaches this point. Write only the verified snapshot,
    // with the same exclusive lock used by solo players and visiting guests.
    Message=TEXT("Couldn't start this preview. Your story is safe.");
    if (!FS.MakeDirectory(*Dir,true)) return false;
    TUniquePtr<FArchive> Lock(FS.CreateFileWriter(*(Dir/TEXT("host.lock")),FILEWRITE_Silent));
    if (!Lock || Exists()) return false;
    if (!Commit(Solo.Root,File,false)) return false;
    LogPreview(Dir,Solo.Story.Day);
    Message.Reset();
    return true;
}

bool Pose(const Object& Row,FVector& P,double& Yaw,bool& Wood,bool Open)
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
    if (!TrailRules::Playable(Saved,Wood,FVillagePlan::Get().West+10.,Open)) return false;
    const auto Converted=TrailRules::World(Saved,Wood);
    P=FVector(Converted.X,Converted.Y,Converted.Z);
    return !P.ContainsNaN();
}

bool FSave::Read(const FString& Path)
{
    FString Text;
    Object Candidate;
    if (!FFileHelper::LoadFileToString(Text,*Path) ||
        !FJsonSerializer::Deserialize(TJsonReaderFactory<>::Create(Text),Candidate) || !Candidate.IsValid()) return false;
    double Version=0;
    const Object* Lessons=nullptr;
    double StoryVersion=0;
    if ((Candidate->TryGetNumberField(TEXT("schema_version"),Version) && Version>4) ||
        (Candidate->TryGetObjectField(TEXT("story"),Lessons) &&
        (*Lessons)->TryGetNumberField(TEXT("format"),StoryVersion) && StoryVersion>StoryFormat))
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
    Store.Layout.bOpen=Story.ReadyForCompany();
    if(!Story.Farm.SetValley(Store.Layout.bOpen))return false;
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
            !Pose(*Row,P,Yaw,Wood,Store.Layout.bOpen) || !FBladeState().Restore(*Row,Wood,Story.Kitchen.For(Slot).MaxStamina(),
                BladeRules::Health+FVillageSkills::HeartIn(*Row)) || !Skills.Restore(*Row)) return false;
        // Upgrade sleeping seats too, preserving unknown fields on the player.
        Skills.Write(*Row);
    }
    TArray<FThorn> TrialPack;
    if (!FThornScene().Restore(Candidate,TrialPack,0.)) return false;
    if (!FDeepRun().Restore(Candidate)) return false;
    const Object* OpeningData=nullptr;
    FCampOpening Trial;
    if (Candidate->HasField(TEXT("opening")) &&
        (!Candidate->TryGetObjectField(TEXT("opening"),OpeningData) || !Trial.Restore(*OpeningData,0.))) return false;
    const Object* DogData=nullptr;
    FCampDog Check;
    if (Candidate->HasField(TEXT("baxter")) &&
        (!Candidate->TryGetObjectField(TEXT("baxter"),DogData) || !Check.Restore(*DogData,0.))) return false;
    if (!Trade.Restore(Candidate) || !Buildings.Restore(Candidate)) return false;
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

bool FSave::Owner(const FString& Name) const
{
    return Valid(Name) && DisplayName(Players).Equals(Name,ESearchCase::IgnoreCase);
}

bool FSave::Inspect(const FString& Name,FString& Message)
{
    if (!Valid(Name))
    {
        Message=TEXT("Use 1 to 16 letters, numbers, - or _.");
        return false;
    }
    const auto File=Folder(Name)/TEXT("world.json");
    if (!IFileManager::Get().FileExists(*File) && !IFileManager::Get().FileExists(*(File+TEXT(".bak"))))
    {
        Message=TEXT("A new village for ")+Name+TEXT(". Finish the solo tutorial to host or visit.");
        return false;
    }
    const auto LoadFile=[this](const FString& Path) {
        Store=FGatherStore();
        return Store.Open(FPaths::ProjectDir()/TEXT("World")) && Read(Path);
    };
    if ((!LoadFile(File) && (bNewerSave || !LoadFile(File+TEXT(".bak")))) || !Owner(Name))
    {
        Message=TEXT("This save needs attention. Both copies are safe.");
        return false;
    }
    if (!Story.ReadyForCompany())
    {
        Message=FString::Printf(TEXT("Day %d. Host or visit after day %d of your solo tutorial."),FMath::Max(1,Story.Day),LastLesson());
        return false;
    }
    if (!CheckProfile(Players->GetObjectField(Key(1)),Story,1))
    {
        Message=TEXT("This character needs attention before a visit. Your saves are safe.");
        return false;
    }
    Message=VisitTest()?TEXT("Visit preview. Use Host here or Join to visit a village on this PC."):
        TEXT("Tutorial complete. Host your village or visit another player on this PC.");
    return true;
}
}
