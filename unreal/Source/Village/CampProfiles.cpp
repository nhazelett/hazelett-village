#include "CampProfiles.h"
#include "CampRules.h"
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

FString Folder(const FString& Name)
{
    if (!Valid(Name)) return {};
    const FString Root=Base();
    const FString Legacy=Root/TEXT("campfire");
    if (SavedName(Legacy).Equals(Name,ESearchCase::IgnoreCase)) return Legacy;
    // A fixed prefix also keeps reserved Windows device names out of paths.
    return Root/(TEXT("camper-")+Name.ToLower());
}

TArray<FString> Names()
{
    const FString Root=Base();
    TArray<FString> Folders,Result;
    IFileManager::Get().FindFiles(Folders,*(Root/TEXT("camper-*")),false,true);
    Folders.Add(TEXT("campfire"));
    for (const auto& Leaf:Folders)
    {
        const auto Name=SavedName(Root/Leaf);
        if (Valid(Name) && (Leaf==TEXT("campfire") || Leaf.Equals(TEXT("camper-")+Name,ESearchCase::IgnoreCase)))
            Result.AddUnique(Name);
    }
    Result.Sort();
    return Result;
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
        (*Lessons)->TryGetNumberField(TEXT("format"),StoryVersion) && StoryVersion>3))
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
