#include "CampProfiles.h"
#include "Building.h"
#include "CampRules.h"
#include "TrailRules.h"
#include "Loot.h"
#include "GameFramework/Controller.h"
#include "HAL/FileManager.h"
#include "Misc/Paths.h"

namespace CampProfiles
{
namespace
{
using Object=TSharedPtr<FJsonObject>;
FString SeatKey(int32 Seat) { return FString::Printf(TEXT("local-%d"),Seat); }

bool Outfit(const Object& Row)
{
    const Object* Look=nullptr;
    FString Model,Clothes,Bottom,Boots;
    bool Scarf=false;
    if (!Row->TryGetObjectField(TEXT("look"),Look) ||
        !(*Look)->TryGetStringField(TEXT("model"),Model) ||
        (Model!=TEXT("portrait_07") && Model!=TEXT("village_09")) ||
        !(*Look)->TryGetStringField(TEXT("outfit"),Clothes) ||
        (Clothes!=TEXT("homespun_01") && Clothes!=TEXT("homespun_04")) ||
        !(*Look)->TryGetBoolField(TEXT("handkerchief"),Scarf)) return false;
    if (!(*Look)->HasField(TEXT("bottom")) && !(*Look)->HasField(TEXT("boots"))) return true;
    if (Clothes!=TEXT("homespun_01") || !(*Look)->TryGetStringField(TEXT("bottom"),Bottom) ||
        !(*Look)->TryGetStringField(TEXT("boots"),Boots) || Bottom!=Boots) return false;
    for (int32 I=1;I<=CampWardrobe::SetCount;++I)
        if (CampWardrobe::Fitting(CampWardrobe::ForPair(CampWardrobe::Portrait,I)) &&
            Bottom==CampWardrobe::Collection[I].Code) return true;
    return false;
}

bool KnownBag(const FPantry& Bag)
{
    const auto& Garden=FFarmRules::Get();
    int32 Space=Garden.BagLimit;
    for (const auto& Item:Bag.Goods)
    {
        if (Garden.Index(Item.Item))
        {
            if (Item.Count>Space || Item.Mark) return false;
            Space-=Item.Count;
            continue;
        }
        if (Item.Item==TEXT("Bramble's pouch") || Item.Item==TEXT("Wild berries")) continue;
        bool Known=false;
        for (int32 I=1;I<=Garden.Crops.Num();++I)
            if (Item.Item==Garden.Seed(I)) Known=true;
        for (const auto& Kind:FHuntRules::Get().Kinds)
            if (Kind.Shots && Kind.Special==Item.Item && Item.Mark && Item.Origin==Kind.Place) Known=true;
        if (!Known) return false;
    }
    return true;
}

// Only patterns that a creature can teach.
bool KnownPatterns(const FArcher& Hunter)
{
    const auto& Kit=FBuildKit::Get();
    for (const auto& Id:Hunter.Patterns)
    {
        const int32 I=Kit.FindPattern(Id);
        if (I==INDEX_NONE || Kit.Patterns[I].Found.IsEmpty()) return false;
    }
    return true;
}

// Only things from the master list travel, and never plain village goods.
bool KnownPouch(const FArcher& Hunter)
{
    for (const auto& Stack:Hunter.Pouch.Goods)
    {
        const auto* Item=FLootRules::Get().Find(Stack.Item);
        if (!Item || Item->Shared() || Stack.Fine || Stack.Mark || !Stack.Maker.IsEmpty() ||
            !Stack.Origin.IsEmpty()) return false;
    }
    return true;
}

bool SameName(const FString& A,const FString& B) { return A.Equals(B,ESearchCase::IgnoreCase); }

Object NewSeat(int32 Seat)
{
    const double Angle=CampRules::SpawnAngle(Seat);
    const auto Spawn=FRotator(0,-Angle,0).Vector()*-CampRules::RadiusCm;
    const auto Local=CampRules::ToSave({Spawn.X,Spawn.Y,93});
    auto Row=MakeShared<FJsonObject>();
    Row->SetNumberField(TEXT("slot"),Seat);
    Row->SetStringField(TEXT("color"),CampRules::Colors[Seat-1]);
    Row->SetStringField(TEXT("area"),TEXT("village"));
    Row->SetNumberField(TEXT("yaw"),-FMath::DegreesToRadians(Angle));
    TArray<TSharedPtr<FJsonValue>> Position;
    for (double N:{Local.X,Local.Y,Local.Z}) Position.Add(MakeShared<FJsonValueNumber>(N));
    Row->SetArrayField(TEXT("position"),Position);
    return Row;
}

// Only transfer the camper's own portion of each system. In particular the
// original pot, ovens, berry patch timers, sales and planted beds stay put.
bool Carry(const Object& From,const FFamilyStory& Source,int32 A,Object To,FFamilyStory& Dest,int32 B)
{
    const auto Name=From->GetStringField(TEXT("name"));
    FVillageSkills Skills,Previous;
    if (!Skills.Restore(From) || !Previous.Restore(To)) return false;
    Skills.LocalTrees=Previous.LocalTrees;
    Skills.LocalRocks=Previous.LocalRocks;
    const double Edge=FMath::Max(0.,Skills.KeenUntil-Source.Kitchen.Time);
    Skills.KeenUntil=Edge>0?Dest.Kitchen.Time+Edge:0;
    To->RemoveField(TEXT("skills"));
    Skills.Write(To);
    To->SetStringField(TEXT("name"),Name);
    To->SetObjectField(TEXT("look"),From->GetObjectField(TEXT("look")));
    To->SetNumberField(TEXT("profile_revision"),double(Revision(From)));

    // The fixed body model determines stature in the current wardrobe.
    // Location, facing and downed state belong to the destination.
    Dest.Forge.Open(B)=Source.Forge.Bag(A);
    Dest.Forge.Open(B).Holding=false;
    auto& Archer=Dest.Hunt.Players[B-1];
    const auto& Hunter=Source.Hunt.For(A);
    Archer.Owner=Name;
    Archer.Sword=Hunter.Sword;
    Archer.Edge=Hunter.Edge;
    Archer.Bow=Hunter.Bow;
    Archer.Hits=Hunter.Hits;
    Archer.Block=Hunter.Block;
    Archer.Roll=Hunter.Roll;
    Archer.Post=Hunter.Post;
    Archer.Mark=Hunter.Mark;
    Archer.Bag=Hunter.Bag;
    Archer.Pouch=Hunter.Pouch;
    Archer.Luck=Hunter.Luck;
    Archer.Vest=Hunter.Vest;
    Archer.Patterns=Hunter.Patterns;
    auto& Cook=Dest.Kitchen.People[B-1];
    const auto& Learned=Source.Kitchen.For(A);
    Cook.Name=Name;
    Cook.Fruit=Learned.Fruit;
    Cook.Meals=Learned.Meals;
    Cook.Tastes=Learned.Tastes;
    const double Left=FMath::Max(0.,Learned.FedUntil-Source.Kitchen.Time);
    Cook.FedUntil=Left>0?Dest.Kitchen.Time+Left:0;
    Cook.Bonus=Left>0?Learned.Bonus:0;
    Cook.TrailFood=Left>0 && Learned.TrailFood;

    for (const auto& Animal:Source.Hunt.Animals)
    {
        if (Animal.Lesson() || !SameName(Animal.Finder,Name)) continue;
        auto* Page=Dest.Hunt.Animals.FindByPredicate([&](const auto& P){ return P.Id==Animal.Id; });
        if (!Page) return false;
        if (Page->Finder.IsEmpty()) Page->Finder=Name;
    }
    for (const auto& Recipe:Source.Kitchen.Book)
    {
        // Each village keeps its original first stew and its list of cooks.
        if (Recipe.Id==Cooking::First()) continue;
        const bool Found=Recipe.Finders.ContainsByPredicate([&](const auto& N){ return SameName(N,Name); });
        if (!Found && !Learned.Tastes.Contains(Recipe.Id) && !Learned.Meals.Count(Recipe.Id)) continue;
        auto* Page=Dest.Kitchen.Book.FindByPredicate([&](const auto& P){ return P.Id==Recipe.Id; });
        if (!Page)
        {
            auto Copy=Recipe;
            if (Found) Copy.Finders={Name};
            Dest.Kitchen.Book.Add(MoveTemp(Copy));
        }
        else if (Found && Page->Finders.Num()<CampRules::Capacity &&
            !Page->Finders.ContainsByPredicate([&](const auto& N){return SameName(Name,N);}))
            Page->Finders.Add(Name);
    }
    // Personal equipment and first tastes have consistency checks against
    // the old per-seat receipts. No village choices or objectives are copied.
    for (auto& Mark:Dest.Steps)
    {
        const auto* Original=Source.Find(Mark.Key);
        if (!Original) continue;
        if (Mark.Briefing.Num()) Mark.Briefing[B-1]=Original->Line(A);
        if (Mark.Ending.Num()) Mark.Ending[B-1]=Original->End(A);
        if (Mark.Key==TEXT("take_sword") || Mark.Key==TEXT("spin_post") || Mark.Key==TEXT("take_bow") ||
            Mark.Key==TEXT("waystone") || Mark.Key==TEXT("tool_heads") || Mark.Key==TEXT("taste_stew") ||
            Mark.Key==TEXT("pie_berries") || Mark.Key==TEXT("bake_pie"))
        {
            if (!Mark.Counts.IsValidIndex(B-1) || Mark.Need!=Original->Need) return false;
            Mark.Roster|=CampRules::Roster::Bit(B);
            Mark.Counts[B-1]=Original->Score(A);
        }
    }
    return true;
}
}

int64 Revision(const Object& Row)
{
    if (!Row || !Row->HasField(TEXT("profile_revision"))) return 0;
    double N=0;
    if (!Row->TryGetNumberField(TEXT("profile_revision"),N) || !(N>=0 && N<9007199254740991.) ||
        N!=FMath::FloorToDouble(N)) return -1;
    return int64(N);
}

bool CheckProfile(const Object& Row,const FFamilyStory& Story,int32 Seat)
{
    FVillageSkills Skills;
    const auto& Rules=FSkillBook::Get();
    const Object* Ranks=nullptr;
    FString Name;
    if (!Row || !CampRules::ValidSlot(Seat) || !Story.HasKitchen() || !Story.HasForge() ||
        !Row->TryGetStringField(TEXT("name"),Name) || !Valid(Name) || Revision(Row)<0 ||
        !Outfit(Row) || !Skills.Restore(Row) || !Row->TryGetObjectField(TEXT("skills"),Ranks) ||
        (*Ranks)->Values.Num()!=Rules.Skills.Num() ||
        (!Skills.Specialty.IsEmpty() && !Rules.Find(Skills.Specialty))) return false;
    TSet<FString> Queue;
    for (const auto& Id:Skills.Pending)
    {
        const FSkillDefinition* Skill=nullptr;
        if (!Rules.Unlock(Id,Skill) || !Skills.Gate(Id).IsEmpty() || Queue.Contains(Id)) return false;
        Queue.Add(Id);
    }
    const auto& Hunter=Story.Hunt.For(Seat);
    const auto& Bow=FHuntRules::Get().Trial;
    if (!SameName(Hunter.Owner,Name) || !Hunter.Bow || !KnownBag(Hunter.Bag) || !KnownPouch(Hunter) || !KnownPatterns(Hunter) ||
        Hunter.Mark.Score>Bow.Rounds*Bow.Hit+Bow.Seconds*Bow.TimeBonus) return false;
    const auto& Cook=Story.Kitchen.For(Seat);
    if (!Cook.Tastes.Contains(Cooking::First()) || !SameName(Cook.Name,Name)) return false;
    if (const auto* Tools=Story.Find(TEXT("tool_heads")); !Tools ||
        Tools->Need!=Story.Forge.Bag(Seat).Tools.Num()) return false;
    return true;
}

bool FVisit::Arrive(const FString& Requested,int32 Seat,const Object& Players,FFamilyStory& Story)
{
    if (!Valid(Requested) || !Story.ReadyForCompany() || Seat<2 || !CampRules::ValidSlot(Seat)) return false;
    const FString Dir=Folder(Requested);
    Path=Dir/TEXT("world.json");
    auto& FS=IFileManager::Get();
    if (!FS.FileExists(*Path)) return false;
    Lock.Reset(FS.CreateFileWriter(*(Dir/TEXT("host.lock")),FILEWRITE_Silent));
    if (!Lock || !Home.Store.Open(FPaths::ProjectDir()/TEXT("World")) ||
        !Home.Read(Path) || !Home.Owner(Requested) || !Home.Story.ReadyForCompany()) return false;
    const Object Traveller=Home.Players->GetObjectField(SeatKey(1));
    if (!CheckProfile(Traveller,Home.Story,1)) return false;
    Name=Traveller->GetStringField(TEXT("name"));
    Home.Story.Hunt.Resume(0.);
    const auto Key=SeatKey(Seat);
    const Object* Old=nullptr;
    if (Players->TryGetObjectField(Key,Old))
    {
        if (!SameName((*Old)->GetStringField(TEXT("name")),Name)) return false;
        if (Revision(*Old)>Revision(Traveller))
        {
            if (!CheckProfile(*Old,Story,Seat)) return false;
            FromHost=true;
            return true;
        }
    }
    Object Camper=NewSeat(Seat);
    if (Old) Camper->Values=(*Old)->Values;
    FFamilyStory Candidate=Story;
    if (!Carry(Traveller,Home.Story,1,Camper,Candidate,Seat)) return false;
    // Reject the whole arrival before changing the live village if the new
    // combination of challenge, ownership and recipe records cannot reload.
    auto Test=MakeShared<FJsonObject>();
    Test->SetObjectField(TEXT("story"),Candidate.Snapshot());
    if (!FFamilyStory().Restore(Test) || !CheckProfile(Camper,Candidate,Seat)) return false;
    Story=MoveTemp(Candidate);
    Players->SetObjectField(Key,Camper);
    return true;
}

bool FVisit::Return(int32 Seat,const Object& Row,const FFamilyStory& Story)
{
    if (!Lock || !Row || !SameName(Row->GetStringField(TEXT("name")),Name)) return false;
    const auto Owner=Home.Players->GetObjectField(SeatKey(1));
    if (!Carry(Row,Story,Seat,Owner,Home.Story,1)) return false;
    Home.Root->SetObjectField(TEXT("story"),Home.Story.Snapshot());
    if (!FFamilyStory().Restore(Home.Root) || !CheckProfile(Owner,Home.Story,1)) return false;
    Home.Root->SetStringField(TEXT("last_saved_at"),FDateTime::UtcNow().ToIso8601());
    return Commit(Home.Root,Path,true);
}
}

void ACampMode::VisitEvent(int32 Seat,const FString& Direction,bool Joined)
{
    const auto Key=FString::Printf(TEXT("local-%d"),Seat);
    const auto Row=Players->GetObjectField(Key);
    FGatherSite Site;
    Site.Id=TEXT("village");
    double Yaw=0;
    bool Wood=false;
    if (CampProfiles::Pose(Row,Site.Point,Yaw,Wood,Store.Layout.bOpen) && Wood) Site.Point.X-=TrailRules::Offset;
    auto Fields=MakeShared<FJsonObject>();
    Fields->SetStringField(TEXT("name"),Row->GetStringField(TEXT("name")));
    Fields->SetNumberField(TEXT("revision"),double(CampProfiles::Revision(Row)));
    if (Joined)
    {
        // Keep the version-one receipt readable by existing log tools.
        Fields->SetBoolField(TEXT("stake"),false);
        Event(TEXT("joined_village"),Seat,TEXT(""),&Site,Fields);
    }
    Fields->SetStringField(TEXT("direction"),Joined?TEXT("in"):TEXT("out"));
    Fields->SetStringField(TEXT("source"),Direction);
    Event(TEXT("profile_carried"),Seat,TEXT(""),&Site,Fields);
}

void ACampMode::SaveProfiles(const FString& Reason)
{
    for (const auto& Pair:Visits)
    {
        const int32 Seat=Pair.Key;
        const auto Key=FString::Printf(TEXT("local-%d"),Seat);
        if (!Pair.Value->Return(Seat,Players->GetObjectField(Key),Story))
        {
            UE_LOG(LogTemp,Warning,TEXT("Visit: profile %d saved in host village only. Retrying on next save."),Seat);
            if (const auto* PC=Slots.FindKey(Seat))
                if (auto* P=Cast<ACamper>((*PC)->GetPawn()))
                    P->ClientNote(TEXT("Couldn't update home yet. This village has your latest progress."));
        }
        else if (!Slots.FindKey(Seat) || Reason==TEXT("shutdown") || Reason==TEXT("quit"))
            VisitEvent(Seat,TEXT("host"));
    }
}
