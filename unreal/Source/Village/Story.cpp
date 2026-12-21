#include "Story.h"
#include "CampRules.h"
#include "HAL/FileManager.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"
#include "Serialization/JsonSerializer.h"

namespace
{
using Json=TSharedPtr<FJsonObject>;
using Array=TArray<TSharedPtr<FJsonValue>>;
const TCHAR* Phases[]={TEXT("morning"),TEXT("day"),TEXT("dusk"),TEXT("night"),TEXT("sleep")};

bool Text(const Json& Row,const TCHAR* Key,FString& Out)
{
    return Row->TryGetStringField(Key,Out) && !Out.IsEmpty() && Out.Len()<=192;
}

bool Point(const Json& Row,FStoryPlace& Place)
{
    const Array* Coords=nullptr;
    double Radius=0;
    if (Row->HasField(TEXT("border")))
    {
        bool Edge=false;
        if (!Row->TryGetBoolField(TEXT("border"),Edge) || !Edge || Row->Values.Num()!=1) return false;
        Place.Point=FVillagePlan::Get().Border;
        Place.Radius=float(FVillagePlan::Get().BorderReach);
        return Place.Radius>0;
    }
    if (Row->HasField(TEXT("lot")))
    {
        if (!Text(Row,TEXT("lot"),Place.Lot) || Row->HasField(TEXT("at_cm"))) return false;
        const auto* Plot=FVillagePlan::Get().Lots.Find(Place.Lot);
        if (!Plot) return false;
        Place.Point=Plot->Door;
    }
    else if (!Row->TryGetArrayField(TEXT("at_cm"),Coords) || Coords->Num()!=3 ||
        !(*Coords)[0]->TryGetNumber(Place.Point.X) || !(*Coords)[1]->TryGetNumber(Place.Point.Y) ||
        !(*Coords)[2]->TryGetNumber(Place.Point.Z) || Place.Point.ContainsNaN()) return false;
    if (!Row->TryGetNumberField(TEXT("radius_cm"),Radius) || Radius<=0 || Radius>3000) return false;
    Place.Radius=float(Radius);
    return true;
}

Array Numbers(const TArray<int32>& Values)
{
    Array Out;
    for (int32 Value:Values) Out.Add(MakeShared<FJsonValueNumber>(Value));
    return Out;
}

bool ReadNumbers(const Json& Row,const TCHAR* Key,int32 Length,int32 Max,TArray<int32>& Out)
{
    const Array* Values=nullptr;
    if (!Row->TryGetArrayField(Key,Values) || Values->Num()!=Length) return false;
    for (const auto& Value:*Values)
    {
        int32 N=0;
        if (!Value->TryGetNumber(N) || N<0 || N>Max) return false;
        Out.Add(N);
    }
    return true;
}
}

const FStoryBook& FStoryBook::Get()
{
    static const FStoryBook Book=[](){
        FStoryBook Result;
        Result.Valid=Result.Load();
        return Result;
    }();
    return Book;
}

const FStoryTask* FStoryBook::Task(const FString& Key) const
{
    for (const auto& Pair:Days)
        for (const auto& Step:Pair.Value.Steps) if (Step.Key==Key) return &Step;
    return nullptr;
}

bool FStoryBook::Load()
{
    const FString Folder=FPaths::ProjectDir()/TEXT("World/story");
    TArray<FString> Files;
    IFileManager::Get().FindFiles(Files,*(Folder/TEXT("day-*.json")),true,false);
    for (const auto& Name:Files) if (!ReadDay(Folder/Name)) return false;
    const auto* Lesson=Task(TEXT("spin_post"));
    if (Days.Contains(6))
    {
        const auto& R=FKitchenRules::Get();
        if (!R.Valid || !Days.Contains(5)) return false;
        for (const auto* Key:{TEXT("push_cart"),TEXT("stall_1"),TEXT("stall_2"),TEXT("stall_3"),
            TEXT("first_pot"),TEXT("taste_stew"),TEXT("pie_berries"),TEXT("bake_pie")})
            if (!Task(Key) || Task(Key)->Day!=6) return false;
        const auto& Map=FVillagePlan::Get();
        if (!Map.Lots.Contains(TEXT("kitchen")) || !Map.Inside(Task(TEXT("first_pot"))->Place.Point) ||
            !Map.Inside(Task(TEXT("bake_pie"))->Place.Point) ||
            !Task(TEXT("pie_berries"))->Place.Near(R.Berries[0].At.At())) return false;
    }
    if (Days.Contains(5))
    {
        if (!FFarmRules::Get().Valid) return false;
        for (const auto* Key:{TEXT("set_bed"),TEXT("sow_pouch"),TEXT("first_splash"),TEXT("raise_crow"),
            TEXT("dress_crow"),TEXT("mend_hat"),TEXT("pull_roots"),TEXT("show_harvest")})
            if (!Task(Key) || Task(Key)->Day!=5) return false;
    }
    return !Days.IsEmpty() && (!Days.Contains(3) || FForgeRules::Get().Valid) &&
        (!Days.Contains(4) || (FHuntRules::Get().Valid && Lesson && Lesson->Amount==FHuntRules::Get().Hits+2 &&
            Task(TEXT("take_bow")) && Task(TEXT("watch_hare")) && Task(TEXT("waystone"))));
}

// In a practice launch no one has made the four deliveries. Build the preview
// from the same bill of materials and keep the contributor mask empty.
FLotState FStoryBook::PreviewForge() const
{
    FLotState Lot;
    Lot.Id=TEXT("forge");
    Lot.Stage=3;
    if (const auto* Day=Days.Find(3))
        for (const auto& Step:Day->Steps)
            if (Step.Haul() && Step.Place.Lot==Lot.Id)
            {
                ++Lot.Quarters;
                (Step.Material==TEXT("wood")?Lot.Wood:Lot.Stone)+=Step.Amount;
            }
    return Lot;
}

bool FStoryBook::ReadDay(const FString& File)
{
    FString Source,Bed;
    Json Root;
    FStoryDay Page;
    const Json* Targets=nullptr;
    const Array* Missions=nullptr;
    int32 Format=0;
    double Fade=0;
    if (!FFileHelper::LoadFileToString(Source,*File) ||
        !FJsonSerializer::Deserialize(TJsonReaderFactory<>::Create(Source),Root) || !Root ||
        !Root->TryGetNumberField(TEXT("format"),Format) || Format!=1 ||
        !Root->TryGetNumberField(TEXT("day"),Page.Number) || Page.Number<1 || Page.Number>99 ||
        Days.Contains(Page.Number) || FPaths::GetCleanFilename(File)!=FString::Printf(TEXT("day-%02d.json"),Page.Number) ||
        !Text(Root,TEXT("hint"),Page.Hint) || !Text(Root,TEXT("entrance"),Page.Entrance) ||
        !Text(Root,TEXT("night"),Page.Night) || !Text(Root,TEXT("bed"),Bed) ||
        !Root->TryGetNumberField(TEXT("fade_seconds"),Fade) || !(Fade>0 && Fade<=30) ||
        !Root->TryGetObjectField(TEXT("targets"),Targets) ||
        !Root->TryGetArrayField(TEXT("missions"),Missions) || Missions->IsEmpty()) return false;
    Page.Fade=float(Fade);
    Root->TryGetBoolField(TEXT("test_only"),Page.Practice);
    const Array* Lots=nullptr;
    TSet<FString> Posted;
    bool Staff=false;
    if (Root->HasField(TEXT("lots")))
    {
        if (!Root->TryGetArrayField(TEXT("lots"),Lots)) return false;
        for (const auto& Item:*Lots)
        {
            FPosting Job;
            FString Stage;
            const Json* Row=nullptr;
            if (!Item->TryGetObject(Row) || !Text(*Row,TEXT("id"),Job.Id) || Posted.Contains(Job.Id) ||
                !FVillagePlan::Get().Lots.Contains(Job.Id) || !Text(*Row,TEXT("stage"),Stage) ||
                (Job.Stage=FVillagePlan::Stage(Stage))<0) return false;
            if ((*Row)->HasField(TEXT("overnight")) && (!Text(*Row,TEXT("overnight"),Stage) ||
                (Job.Overnight=FVillagePlan::Stage(Stage))<0)) return false;
            if (FVillagePlan::Get().Lots[Job.Id].Repair && (Job.Stage!=0 || Job.Overnight>=0)) return false;
            if ((*Row)->HasField(TEXT("builder")))
            {
                if (Staff || !Text(*Row,TEXT("builder"),Job.Builder)) return false;
                Staff=true;
            }
            Posted.Add(Job.Id);
            Page.Lots.Add(Job);
        }
    }
    TMap<FString,FStoryPlace> Places;
    for (const auto& Pair:(*Targets)->Values)
    {
        const Json* Row=nullptr;
        FStoryPlace Target;
        if (!Pair.Value->TryGetObject(Row) || !Point(*Row,Target)) return false;
        if (!Target.Lot.IsEmpty() && !Posted.Contains(Target.Lot)) return false;
        Places.Add(FString(Pair.Key.ToView()),Target);
    }
    if (!Places.Contains(Bed)) return false;
    Page.Bed=Places[Bed];
    static const TSet<FString> Kinds={TEXT("go"),TEXT("talk"),TEXT("gather"),TEXT("deliver"),
        TEXT("use"),TEXT("do"),TEXT("make"),TEXT("together"),TEXT("study"),TEXT("defeat"),TEXT("choose"),TEXT("place")};
    TSet<FString> Seen;
    for (int32 N=0;N<Missions->Num();++N)
    {
        const Json* Mission=nullptr;
        const Array* Steps=nullptr;
        FStoryTask Header;
        Header.Day=Page.Number;
        Header.Number=N+1;
        if (!(*Missions)[N]->TryGetObject(Mission) || !Text(*Mission,TEXT("id"),Header.Mission) ||
            !Text(*Mission,TEXT("giver"),Header.Giver) || !Text(*Mission,TEXT("name"),Header.Name) ||
            !Text(*Mission,TEXT("opens"),Header.Opens) || !(*Mission)->TryGetArrayField(TEXT("steps"),Steps) ||
            Steps->IsEmpty() || Seen.Contains(Header.Mission)) return false;
        Seen.Add(Header.Mission);
        (*Mission)->TryGetBoolField(TEXT("last"),Header.Last);
        if (Header.Last!=(N+1==Missions->Num())) return false;
        for (int32 I=0;I<Steps->Num();++I)
        {
            FStoryTask Step=Header;
            Step.FirstStep=I==0;
            Step.LastStep=I+1==Steps->Num();
            const Json* Row=nullptr;
            FString Scope;
            if (!(*Steps)[I]->TryGetObject(Row) || !Text(*Row,TEXT("id"),Step.Key) ||
                Task(Step.Key) || Seen.Contains(Step.Key) || !Text(*Row,TEXT("type"),Step.Kind) ||
                !Kinds.Contains(Step.Kind) || !Text(*Row,TEXT("text"),Step.Text) ||
                !Text(*Row,TEXT("scope"),Scope) || (Scope!=TEXT("shared") && Scope!=TEXT("each")) ||
                !Text(*Row,TEXT("target"),Step.Target) || !Places.Contains(Step.Target)) return false;
            Seen.Add(Step.Key);
            Step.Each=Scope==TEXT("each");
            Step.Place=Places[Step.Target];
            FString Stage;
            if ((*Row)->HasField(TEXT("stage")) && (Step.Place.Lot.IsEmpty() ||
                FVillagePlan::Get().Lots[Step.Place.Lot].Repair || !Text(*Row,TEXT("stage"),Stage) ||
                (Step.Stage=FVillagePlan::Stage(Stage))<1)) return false;
            (*Row)->TryGetStringField(TEXT("material"),Step.Material);
            (*Row)->TryGetStringField(TEXT("line"),Step.Line);
            (*Row)->TryGetStringArrayField(TEXT("options"),Step.Options);
            (*Row)->TryGetNumberField(TEXT("amount"),Step.Amount);
            (*Row)->TryGetNumberField(TEXT("per_player"),Step.PerPlayer);
            double Seconds=0,Quiet=0;
            (*Row)->TryGetNumberField(TEXT("seconds"),Seconds);
            (*Row)->TryGetNumberField(TEXT("quiet_cm_s"),Quiet);
            Step.Seconds=float(Seconds);
            Step.Quiet=float(Quiet);
            if (Step.Amount<1 || Step.Amount>10 || Step.PerPlayer<0 || Step.PerPlayer>10 ||
                (Step.Kind==TEXT("choose") && (Step.Options.Num()<2 || Step.Options.Num()>4)) ||
                (Step.Kind==TEXT("together") && (Step.Each || !(Seconds>0 && Seconds<=60))) ||
                (Step.Kind==TEXT("study") && (!(Seconds>0) || (Page.Practice && Quiet<=0))) ||
                ((Step.Kind==TEXT("gather") || Step.Kind==TEXT("deliver")) && Step.Material.IsEmpty())) return false;
            if (Step.Haul() && (Step.Each || (Step.Material!=TEXT("wood") && Step.Material!=TEXT("stone")))) return false;
            Page.Steps.Add(MoveTemp(Step));
        }
    }
    Days.Add(Page.Number,MoveTemp(Page));
    return true;
}

int32 FStoryTask::Required(int32 Seats) const
{
    if (Kind==TEXT("together")) return FMath::Max(1,FMath::RoundToInt(Seconds*1000.f));
    return FMath::Min(10,Amount+FMath::Max(0,Seats-1)*PerPlayer);
}

int32 FStoryMark::Score(int32 Seat) const
{
    return Counts.IsValidIndex(Index(Seat)) ? Counts[Index(Seat)] : 0;
}

bool FStoryMark::Owed(int32 Seat) const
{
    return (Roster & CampRules::Roster::Bit(Seat)) && Score(Seat)<Need;
}

int32 FStoryMark::Remaining(int32 Present) const
{
    int32 Left=0;
    for (int32 Seat=1;Seat<=CampRules::Capacity;++Seat)
        if ((Present & CampRules::Roster::Bit(Seat)) && Owed(Seat)) ++Left;
    return Left;
}

const FStoryDay* FFamilyStory::Page() const
{
    return Day ? FStoryBook::Get().Days.Find(Day) : nullptr;
}

const FStoryMark* FFamilyStory::Find(const FString& Key) const
{
    return Steps.FindByPredicate([&](const auto& Item){ return Key==Item.Key; });
}

const FStoryMark* FFamilyStory::Current() const
{
    return Phase==Daytime && Steps.Num() && !Steps.Last().Closed ? &Steps.Last() : nullptr;
}

const FStoryMark* FFamilyStory::Focus(int32 Seat) const
{
    for (const auto& Mark:Steps)
        if (Mark.Closed && Mark.Counts.Num()>1 && Mark.Owed(Seat)) return &Mark;
    return Current();
}

const TCHAR* FFamilyStory::PhaseName() const { return Phases[Phase]; }

TSharedPtr<FJsonObject> FFamilyStory::Snapshot() const
{
    Json Row=MakeShared<FJsonObject>();
    Row->SetNumberField(TEXT("format"),1);
    Row->SetNumberField(TEXT("day"),Day);
    Row->SetStringField(TEXT("phase"),PhaseName());
    Row->SetNumberField(TEXT("beds"),Beds);
    Row->SetBoolField(TEXT("finished"),Finished);
    Array History;
    for (const auto& Mark:Steps)
    {
        Json Item=MakeShared<FJsonObject>();
        Item->SetStringField(TEXT("step"),Mark.Key);
        Item->SetNumberField(TEXT("need"),Mark.Need);
        Item->SetNumberField(TEXT("roster"),Mark.Roster);
        Item->SetBoolField(TEXT("closed"),Mark.Closed);
        Item->SetArrayField(TEXT("counts"),Numbers(Mark.Counts));
        Item->SetArrayField(TEXT("picks"),Numbers(Mark.Picks));
        History.Add(MakeShared<FJsonValueObject>(Item));
    }
    Sites.Write(Row);
    Town.Write(Row);
    Forge.Write(Row);
    Hunt.Write(Row);
    Farm.Write(Row);
    Kitchen.Write(Row);
    Row->SetArrayField(TEXT("progress"),History);
    return Row;
}

bool FFamilyStory::Restore(const Json& Root)
{
    *this=FFamilyStory();
    if (!Root->HasField(TEXT("story"))) return true;
    const Json* Row=nullptr;
    const Array* History=nullptr;
    FString Name;
    int32 Format=0;
    if (!Root->TryGetObjectField(TEXT("story"),Row) || !(*Row)->TryGetNumberField(TEXT("format"),Format) ||
        Format!=1 || !(*Row)->TryGetNumberField(TEXT("day"),Day) || !Page() ||
        !Text(*Row,TEXT("phase"),Name) || !(*Row)->TryGetBoolField(TEXT("finished"),Finished) ||
        !(*Row)->TryGetNumberField(TEXT("beds"),Beds) || Beds<0 || Beds>255 ||
        !(*Row)->TryGetArrayField(TEXT("progress"),History)) return false;
    for (Phase=Morning;Phase<=Sleep && Name!=Phases[Phase];++Phase) {}
    if (Phase>Sleep || (Finished && Phase!=Morning) || (Phase!=Night && Phase!=Sleep && Beds)) return false;
    int32 PriorDay=0;
    int32 NextIndex=0;
    for (const auto& Value:*History)
    {
        const Json* Item=nullptr;
        FStoryMark Mark;
        if (!Value->TryGetObject(Item) || !Text(*Item,TEXT("step"),Mark.Key) || Find(Mark.Key) ||
            !(*Item)->TryGetNumberField(TEXT("need"),Mark.Need) || Mark.Need<1 ||
            !(*Item)->TryGetNumberField(TEXT("roster"),Mark.Roster) || Mark.Roster<1 || Mark.Roster>255 ||
            !(*Item)->TryGetBoolField(TEXT("closed"),Mark.Closed) || Current()) return false;
        const auto* Step=FStoryBook::Get().Task(Mark.Key);
        if (!Step || Step->Day>Day || Mark.Need>Step->Required(8) ||
            !ReadNumbers(*Item,TEXT("counts"),Step->Each?8:1,Mark.Need,Mark.Counts) ||
            !ReadNumbers(*Item,TEXT("picks"),Step->Options.IsEmpty()?0:Mark.Counts.Num(),Step->Options.Num(),Mark.Picks) ||
            (!Mark.Closed && (Phase!=Daytime || Step->Day!=Day))) return false;
        const auto& DayData=FStoryBook::Get().Days[Step->Day];
        if (PriorDay!=Step->Day)
        {
            if (PriorDay && (PriorDay+1!=Step->Day ||
                NextIndex!=FStoryBook::Get().Days[PriorDay].Steps.Num())) return false;
            NextIndex=0;
            PriorDay=Step->Day;
        }
        if (!DayData.Steps.IsValidIndex(NextIndex) || DayData.Steps[NextIndex++].Key!=Mark.Key) return false;
        if (Mark.Closed && !Mark.Counts.Contains(Mark.Need)) return false;
        for (int32 I=0;I<Mark.Picks.Num();++I)
            if ((Mark.Picks[I]>0)!=(Mark.Counts[I]>0)) return false;
        Steps.Add(MoveTemp(Mark));
    }
    if (!Sites.Read(*Row) || !Town.Read(*Row) || !Forge.Read(*Row) || !Hunt.Read(*Row)) return false;
    if (Find(TEXT("take_sword")) && !HasHunt()) return false;
    if (!Farm.Read(*Row) || (Find(TEXT("set_bed")) && !HasFarm()) ||
        (Farm.Started() && !HasFarm())) return false;
    if (!Kitchen.Read(*Row,*this)) return false;
    if (HasFarm())
    {
        if (Done(TEXT("mend_hat"))!=(Farm.Winner>0) || (Done(TEXT("show_harvest")) && !Farm.Trophy)) return false;
        for (int32 Seat=1;Seat<=8;++Seat)
        {
            const auto& Person=Farm.People[Seat-1];
            const auto* Bed=Farm.Find(Person.FirstBed);
            auto Did=[&](const TCHAR* Key) { const auto* M=Find(Key); return M && M->Score(Seat)>0; };
            if (Did(TEXT("set_bed"))!=bool(Person.FirstBed) ||
                Did(TEXT("sow_pouch"))!=bool(Person.Harvest || (Bed && Bed->Mystery)) ||
                Did(TEXT("first_splash"))!=bool(Person.Harvest || (Bed && Bed->Mystery && Bed->Watered)) ||
                Did(TEXT("dress_crow"))!=bool(Person.Gift.Count) ||
                Did(TEXT("pull_roots"))!=bool(Person.Harvest)) return false;
        }
    }
    if (HasHunt())
        for (int32 I=1;I<=8;++I)
        {
            const auto& A=Hunt.For(I);
            const auto* Sword=Find(TEXT("take_sword"));
            const auto* Bow=Find(TEXT("take_bow"));
            const auto* Lesson=Find(TEXT("spin_post"));
            if (Sword && bool(Sword->Score(I))!=!A.Owner.IsEmpty()) return false;
            if (Bow && bool(Bow->Score(I))!=A.Bow) return false;
            if (Lesson && Lesson->Score(I)!=A.Hits+int32(A.Block)+int32(A.Roll)) return false;
        }
    if (const auto* Heads=Find(TEXT("tool_heads")))
        for (int32 I=1;I<=8;++I)
            if ((Heads->Roster & CampRules::Roster::Bit(I)) && Heads->Score(I)!=Forge.Bag(I).Tools.Num()) return false;
    const auto* Claims=Find(TEXT("claim_home"));
    for (int32 I=1;I<=8;++I)
        if ((Town.Find(I)!=nullptr)!=bool(Claims && Claims->Score(I))) return false;
    if ((Town.Porch!=0)!=Done(TEXT("band_post"))) return false;
    if (Phase!=Morning || Finished)
        for (const auto& Job:Page()->Lots) if (!Sites.Find(Job.Id)) return false;
    TMap<FString,FIntPoint> Paid;
    for (const auto& Progress:Steps)
    {
        const auto* Step=FStoryBook::Get().Task(Progress.Key);
        if (!Step->Haul()) continue;
        const auto* Lot=Sites.Find(Step->Place.Lot);
        if (!Lot) return false;
        auto& Total=Paid.FindOrAdd(Lot->Id,FIntPoint(0,0));
        (Step->Material==TEXT("wood")?Total.X:Total.Y)+=Progress.Score(1);
    }
    for (const auto& Lot:Sites.Lots)
    {
#if !UE_BUILD_SHIPPING
        if (Lot.Id==TEXT("forge") && !Lot.Contributors && Day>=4 && Campaign() && !Paid.Contains(Lot.Id))
        {
            const auto Example=FStoryBook::Get().PreviewForge();
            if (Lot.Stage==Example.Stage && Lot.Wood==Example.Wood && Lot.Stone==Example.Stone) continue;
        }
#endif
        const auto Total=Paid.FindRef(Lot.Id,FIntPoint(0,0));
        if (Total.X!=Lot.Wood || Total.Y!=Lot.Stone || (Total.X+Total.Y>0)!=(Lot.Contributors!=0)) return false;
    }
    if (Sites.InTransit())
    {
        const auto* Step=Current()?FStoryBook::Get().Task(Current()->Key):nullptr;
        if (!Step || !Step->Haul() || Sites.InTransit()+Current()->Score(1)>Current()->Need) return false;
        const auto& Plot=Sites.Find(Step->Place.Lot)->Plot();
        for (int32 Load:Sites.Loads)
            if (Load>Plot.Bundle || (Plot.Repair && Load && Load!=Plot.Bundle)) return false;
    }
    if (Phase==Daytime) return Current()!=nullptr;
    if (Phase==Morning && !Finished)
        return Steps.IsEmpty() || (PriorDay+1==Day && NextIndex==FStoryBook::Get().Days[PriorDay].Steps.Num());
    return PriorDay==Day && NextIndex==Page()->Steps.Num();
}
