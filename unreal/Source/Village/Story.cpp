#include "Story.h"
#include "TrailRules.h"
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
    return Row->TryGetStringField(Key,Out) && !Out.TrimStartAndEnd().IsEmpty() && Out.Len()<=192;
}

const TSet<FString>& Cast()
{
    static const TSet<FString> Names={TEXT("Bramble"),TEXT("Mayor Hale"),TEXT("Clem"),TEXT("Tobin"),
        TEXT("Wren"),TEXT("Hazel"),TEXT("Mags"),TEXT("Ezgi"),TEXT("The Balloonist"),TEXT("Ambrose")};
    return Names;
}

bool Spoken(const Json& Words,FSpokenLine& Line)
{
    return Text(Words,TEXT("speaker"),Line.Speaker) && Cast().Contains(Line.Speaker) &&
        Text(Words,TEXT("line"),Line.Line) &&
        (!Words->HasField(TEXT("shot")) || Text(Words,TEXT("shot"),Line.Shot));
}

bool Speech(const Json& Row,const TCHAR* Key,TArray<FSpokenLine>& Out)
{
    const Array* Lines=nullptr;
    if (!Row->TryGetArrayField(Key,Lines) || Lines->IsEmpty() || Lines->Num()>4) return false;
    for (const auto& Value:*Lines)
    {
        const Json* Words=nullptr;
        if (!Value->TryGetObject(Words) || !Spoken(*Words,Out.AddDefaulted_GetRef())) return false;
    }
    return true;
}

bool Sentences(const Json& Row,const TCHAR* Field,TArray<FString>& Out,int32 Min,int32 Max)
{
    if (!Row->TryGetStringArrayField(Field,Out) || Out.Num()<Min || Out.Num()>Max) return false;
    for (const FString& Line:Out) if (Line.TrimStartAndEnd().IsEmpty() || Line.Len()>192) return false;
    return true;
}

// Two numbers stand on the ground. A third one is the height.
bool Spot(const TSharedPtr<FJsonValue>& Value,FVector& P)
{
    const Array* Coords=nullptr;
    P=FVector::ZeroVector;
    return Value->TryGetArray(Coords) && (Coords->Num()==2 || Coords->Num()==3) &&
        (*Coords)[0]->TryGetNumber(P.X) && (*Coords)[1]->TryGetNumber(P.Y) &&
        (Coords->Num()==2 || (*Coords)[2]->TryGetNumber(P.Z)) && !P.ContainsNaN() && P.GetAbsMax()<20000;
}

bool Path(const Array& Points,TArray<FVector>& Out)
{
    for (const auto& Value:Points) if (!Spot(Value,Out.AddDefaulted_GetRef())) return false;
    return !Points.IsEmpty() && Points.Num()<=16;
}

bool Camera(const Json& Row,FSceneShot& Shot)
{
    const Array *Eye=nullptr,*Look=nullptr;
    double Lens=Shot.Lens;
    if (!Row->TryGetArrayField(TEXT("eye"),Eye) || !Path(*Eye,Shot.Eye) || Eye->Num()>4 ||
        !Row->TryGetArrayField(TEXT("look"),Look) || Look->IsEmpty() || Look->Num()>2) return false;
    Row->TryGetNumberField(TEXT("fov"),Lens);
    Shot.Lens=float(Lens);
    for (const auto& Value:*Look)
    {
        auto& Subject=Shot.Look.AddDefaulted_GetRef();
        if (!Value->TryGetString(Subject.Name) && !Spot(Value,Subject.Point)) return false;
        if (!Subject.Name.IsEmpty() && !Cast().Contains(Subject.Name) && !FSceneStage::Prop(Subject.Name)) return false;
    }
    return Lens>=20 && Lens<=95;
}

// One beat of a film: somebody speaks, or the camera and the cast carry it.
bool Beat(const Json& Row,FSpokenLine& Line)
{
    if (Row->HasField(TEXT("line")) ? !Spoken(Row,Line) : Row->HasField(TEXT("speaker"))) return false;
    if (!Line.Shot.IsEmpty() && Line.Shot!=TEXT("wide") && Line.Shot!=TEXT("tall") && Line.Shot!=TEXT("music")) return false;
    double Seconds=0;
    Row->TryGetNumberField(TEXT("seconds"),Seconds);
    Line.Seconds=float(Seconds);
    const Json *Shot=nullptr,*Moves=nullptr,*Pace=nullptr,*Acts=nullptr,*Facing=nullptr;
    if (Row->HasField(TEXT("cam")) && (!Row->TryGetObjectField(TEXT("cam"),Shot) || !Camera(*Shot,Line.Camera))) return false;
    if (Line.Line.IsEmpty() && (!Line.Camera.Exists() || Seconds<=0)) return false;
    auto Actor=[](const FString& Name){ return Cast().Contains(Name) || FSceneStage::Prop(Name); };
    if (Row->TryGetObjectField(TEXT("move"),Moves))
        for (const auto& Pair:(*Moves)->Values)
        {
            const Array* Points=nullptr;
            const FString Name(Pair.Key.ToView());
            if (!Actor(Name) || !Pair.Value->TryGetArray(Points) || !Path(*Points,Line.Moves.Add(Name))) return false;
        }
    if (Row->TryGetObjectField(TEXT("pace"),Pace))
        for (const auto& Pair:(*Pace)->Values)
        {
            double Speed=0;
            const FString Name(Pair.Key.ToView());
            if (!Line.Moves.Contains(Name) || !Pair.Value->TryGetNumber(Speed) || Speed<20 || Speed>900) return false;
            Line.Pace.Add(Name,float(Speed));
        }
    if (Row->TryGetObjectField(TEXT("act"),Acts))
        for (const auto& Pair:(*Acts)->Values)
        {
            const FString Name(Pair.Key.ToView());
            if (!Actor(Name) || !Pair.Value->TryGetString(Line.Acts.Add(Name))) return false;
        }
    if (Row->TryGetObjectField(TEXT("face"),Facing))
        for (const auto& Pair:(*Facing)->Values)
        {
            const FString Name(Pair.Key.ToView());
            if (!Actor(Name) || !Spot(Pair.Value,Line.Facing.Add(Name))) return false;
        }
    return Seconds>=0 && Seconds<=30;
}

bool Film(const Json& Mission,const TCHAR* Key,FCutscene& Out)
{
    if (!Mission->HasField(Key)) return true;
    const Json *Row=nullptr,*Spots=nullptr;
    const Array* Beats=nullptr;
    double View=0;
    if (!Mission->TryGetObjectField(Key,Row) || !(*Row)->TryGetNumberField(TEXT("view"),View) ||
        !(*Row)->TryGetArrayField(TEXT("lines"),Beats) || Beats->Num()<2 || Beats->Num()>StoryLines ||
        !(*Row)->TryGetObjectField(TEXT("at"),Spots)) return false;
    for (const auto& Pair:(*Spots)->Values)
        if (!Spot(Pair.Value,Out.Marks.Add(FString(Pair.Key.ToView())))) return false;
    for (const auto& Value:*Beats)
    {
        const Json* Line=nullptr;
        if (!Value->TryGetObject(Line) || !Beat(*Line,Out.Lines.AddDefaulted_GetRef())) return false;
    }
    Out.View=float(View);
    return true;
}

bool Briefing(const Json& Mission,FStoryTask& Header)
{
    if (!Text(Mission,TEXT("why"),Header.Why) || !Speech(Mission,TEXT("brief"),Header.Brief) ||
        Header.Brief.Num()<2 || Header.Brief[0].Speaker!=Header.Giver ||
        (Mission->HasField(TEXT("done")) && !Speech(Mission,TEXT("done"),Header.DoneLines)) ||
        !Film(Mission,TEXT("scene"),Header.Scene) || !Film(Mission,TEXT("finale"),Header.Finale)) return false;
    const Array* Stand=nullptr;
    if (Mission->TryGetArrayField(TEXT("stand"),Stand) &&
        !Spot(Mission->TryGetField(TEXT("stand")),Header.Stand.AddDefaulted_GetRef())) return false;
    if (Mission->HasField(TEXT("job_card")))
    {
        const Json* Card=nullptr;
        if (!Mission->TryGetObjectField(TEXT("job_card"),Card) || !Text(*Card,TEXT("title"),Header.Card.Title) ||
            !Text(*Card,TEXT("closing"),Header.Card.Closing) ||
            !Sentences(*Card,TEXT("lines"),Header.Card.Lines,2,4)) return false;
    }
    return true;
}

bool Choices(const Json& Row,FStoryTask& Step)
{
    const Array* Options=nullptr;
    if (!Row->TryGetArrayField(TEXT("options"),Options) || Step.Each || Options->Num()<2 ||
        Options->Num()>(Step.Place.Lot.IsEmpty()?StoryPicks:4)) return false;
    const auto* Lot=FVillagePlan::Get().Lots.Find(Step.Place.Lot);
    if (Lot && Options->Num()!=Lot->Looks.Num()) return false;
    for (const auto& Option:*Options)
    {
        const Json* Pick=nullptr;
        FString Id,Label,Picture,Detail;
        if (!Option->TryGetObject(Pick) || !Text(*Pick,TEXT("id"),Id) || Step.OptionIds.Contains(Id) ||
            !Text(*Pick,TEXT("label"),Label) || !Text(*Pick,TEXT("picture"),Picture)) return false;
        if (Lot)
        {
            const auto& Look=Lot->Looks[Step.Options.Num()];
            if (Look.Id!=Id || Look.Label!=Label || Look.Shape!=Picture) return false;
        }
        else
        {
            if (Picture.Len()!=6) return false;
            for (TCHAR C:Picture) if (!FChar::IsHexDigit(C)) return false;
        }
        Step.OptionIds.Add(Id);
        Step.Options.Add(Label);
        Step.Pictures.Add(Picture);
        if ((*Pick)->HasField(TEXT("detail")) && !Text(*Pick,TEXT("detail"),Detail)) return false;
        Step.Details.Add(Detail);
    }
    return true;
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
    if (Row->HasField(TEXT("area")))
    {
        FString Area;
        if (!Place.Lot.IsEmpty() || !Row->TryGetStringField(TEXT("area"),Area) ||
            Area!=TEXT("whisperwood") || Place.Point.GetAbsMax()>=6000.) return false;
        Place.Point.X+=TrailRules::Offset;
    }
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
    static const TPair<int32,const TCHAR*> Later[]={{7,TEXT("hazel_gift")},{7,TEXT("stones_c")},
        {8,TEXT("fell_stump")},{8,TEXT("eat_well")},{8,TEXT("sharpen")},{8,TEXT("lucky_turnip")},
        {9,TEXT("take_oath")},{10,TEXT("enter_fair")},{10,TEXT("sell_one")},
        {11,TEXT("pick_object")},{11,TEXT("cast_first")}};
    for (const auto& Step:Later)
        if (Days.Contains(Step.Key) && (!Task(Step.Value) || Task(Step.Value)->Day!=Step.Key)) return false;
    if (Days.Contains(6))
    {
        const auto& R=FKitchenRules::Get();
        if (!R.Valid || !Days.Contains(5)) return false;
        for (const auto* Key:{TEXT("push_cart"),TEXT("stall_3"),TEXT("first_pot"),TEXT("taste_stew"),
            TEXT("new_dishes"),TEXT("pie_berries"),TEXT("bake_pie")})
            if (!Task(Key) || Task(Key)->Day!=6) return false;
        const auto& Map=FVillagePlan::Get();
        if (!Map.Lots.Contains(TEXT("kitchen")) || !Map.Inside(Task(TEXT("first_pot"))->Place.Point) ||
            !Map.Inside(Task(TEXT("bake_pie"))->Place.Point) ||
            !Task(TEXT("pie_berries"))->Place.Near(R.Berries[0].At.At())) return false;
    }
    if (Days.Contains(5))
    {
        if (!FFarmRules::Get().Valid) return false;
        for (const auto* Key:{TEXT("sow_pouch"),TEXT("first_splash"),TEXT("cut_straw"),TEXT("raise_crow"),
            TEXT("dress_crow"),TEXT("mend_hat"),TEXT("pull_roots"),TEXT("show_harvest")})
            if (!Task(Key) || Task(Key)->Day!=5) return false;
    }
    return !Days.IsEmpty() && (!Days.Contains(3) || FForgeRules::Get().Valid) &&
        (!Days.Contains(4) || (FHuntRules::Get().Valid && Lesson && Lesson->Amount==FHuntRules::Get().Hits+2 &&
            Task(TEXT("take_bow")) && Task(TEXT("watch_hare")) && Task(TEXT("waystone"))));
}

// A direct launch previews the villagers' work without spending player stock.
FLotState FStoryBook::PreviewForge() const
{
    FLotState Lot;
    Lot.Id=TEXT("forge");
    Lot.Stage=3;
    Lot.VillageWork=Lot.Quarters=4;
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
    TSet<FString> Seen,Teachers,Cards;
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
        if (!Page.Practice)
        {
            if (!Briefing(*Mission,Header) || Cards.Contains(Header.Giver)) return false;
            Teachers.Add(Header.Giver);
            if (Header.Card.Exists()) Cards.Add(Header.Giver);
        }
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
            if (Step.FirstStep) Header.First=Step.Key;
            Step.First=Header.First;
            Step.Each=Scope==TEXT("each");
            Step.Place=Places[Step.Target];
            FString Stage;
            if ((*Row)->HasField(TEXT("stage")) && (Step.Place.Lot.IsEmpty() ||
                FVillagePlan::Get().Lots[Step.Place.Lot].Repair || !Text(*Row,TEXT("stage"),Stage) ||
                (Step.Stage=FVillagePlan::Stage(Stage))<1)) return false;
            (*Row)->TryGetStringField(TEXT("material"),Step.Material);
            (*Row)->TryGetStringField(TEXT("line"),Step.Line);
            Step.Voice=Step.Giver;
            if (((*Row)->HasField(TEXT("voice")) && !Text(*Row,TEXT("voice"),Step.Voice)) ||
                ((*Row)->HasField(TEXT("confirm")) && !Text(*Row,TEXT("confirm"),Step.Confirm))) return false;
            if ((*Row)->HasField(TEXT("teach")) && !Sentences(*Row,TEXT("teach"),Step.Teach,1,2)) return false;
            if (Step.Kind==TEXT("choose"))
            {
                if (Page.Practice) (*Row)->TryGetStringArrayField(TEXT("options"),Step.Options);
                else if (!Choices(*Row,Step)) return false;
            }
            else if ((*Row)->HasField(TEXT("options"))) return false;
            (*Row)->TryGetNumberField(TEXT("amount"),Step.Amount);
            (*Row)->TryGetNumberField(TEXT("per_player"),Step.PerPlayer);
            double Seconds=0,Quiet=0;
            (*Row)->TryGetNumberField(TEXT("seconds"),Seconds);
            (*Row)->TryGetNumberField(TEXT("quiet_cm_s"),Quiet);
            Step.Seconds=float(Seconds);
            Step.Quiet=float(Quiet);
            if (Step.Amount<1 || Step.Amount>10 || Step.PerPlayer<0 || Step.PerPlayer>10 ||
                (Step.Kind==TEXT("choose") && (Step.Options.Num()<2 || Step.Options.Num()>StoryPicks)) ||
                (Step.Kind==TEXT("together") && (Step.Each || !(Seconds>0 && Seconds<=60))) ||
                (Step.Kind==TEXT("study") && (!(Seconds>0) || (Page.Practice && Quiet<=0))) ||
                ((Step.Kind==TEXT("gather") || Step.Kind==TEXT("deliver")) && Step.Material.IsEmpty())) return false;
            if (Step.Haul() && (Step.Each || (Step.Material!=TEXT("wood") && Step.Material!=TEXT("stone")))) return false;
            Page.Steps.Add(MoveTemp(Step));
        }
    }
    if (Cards.Num()!=Teachers.Num()) return false;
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
    if (Finished && Campaign()) return nullptr;
    for (const auto& Mark:Steps)
        if (Mark.Closed && Mark.Counts.Num()>1 && Mark.Owed(Seat)) return &Mark;
    return Current();
}

const TCHAR* FFamilyStory::PhaseName() const { return Phases[Phase]; }

TSharedPtr<FJsonObject> FFamilyStory::Snapshot() const
{
    Json Row=MakeShared<FJsonObject>();
    Row->SetNumberField(TEXT("format"),Campaign()?StoryFormat:1);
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
        if (Mark.Briefing.Num()) Item->SetArrayField(TEXT("briefing"),Numbers(Mark.Briefing));
        if (Mark.Ending.Num()) Item->SetArrayField(TEXT("ending"),Numbers(Mark.Ending));
        if (Mark.Scene) Item->SetNumberField(TEXT("scene"),Mark.Scene);
        if (Mark.OldColours.Num()) Item->SetArrayField(TEXT("old_colours"),Numbers(Mark.OldColours));
        History.Add(MakeShared<FJsonValueObject>(Item));
    }
    Sites.Write(Row);
    Town.Write(Row);
    Forge.Write(Row);
    Hunt.Write(Row);
    Farm.Write(Row);
    Kitchen.Write(Row);
    Projects.Write(Row);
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
        Format<1 || Format>StoryFormat || !(*Row)->TryGetNumberField(TEXT("day"),Day) || !Page() ||
        (Format>=2 && !Campaign()) ||
        !Text(*Row,TEXT("phase"),Name) || !(*Row)->TryGetBoolField(TEXT("finished"),Finished) ||
        !(*Row)->TryGetNumberField(TEXT("beds"),Beds) || Beds<0 || Beds>255 ||
        !(*Row)->TryGetArrayField(TEXT("progress"),History)) return false;
    for (Phase=Morning;Phase<=Sleep && Name!=Phases[Phase];++Phase) {}
    if (Phase>Sleep || (Finished && Phase!=Morning) || (Phase!=Night && Phase!=Sleep && Beds)) return false;
    int32 PriorDay=0;
    int32 NextIndex=0;
    const bool Upgrade=Format<StoryFormat && Campaign();
    TUniquePtr<FStoryBook> Old;
    if (Upgrade)
    {
        Old=MakeUnique<FStoryBook>(FStoryBook::Get());
        Old->UseOldPages(Format);
    }
    const auto& Book=Upgrade?*Old:FStoryBook::Get();
    for (const auto& Value:*History)
    {
        const Json* Item=nullptr;
        FStoryMark Mark;
        if (!Value->TryGetObject(Item) || !Text(*Item,TEXT("step"),Mark.Key) || Find(Mark.Key) ||
            !(*Item)->TryGetNumberField(TEXT("need"),Mark.Need) || Mark.Need<1 ||
            !(*Item)->TryGetNumberField(TEXT("roster"),Mark.Roster) || Mark.Roster<1 || Mark.Roster>255 ||
            !(*Item)->TryGetBoolField(TEXT("closed"),Mark.Closed) || Current()) return false;
        const auto* Step=Book.Task(Mark.Key);
        if (!Step || Step->Day>Day || Mark.Need>Step->Required(8) ||
            !ReadNumbers(*Item,TEXT("counts"),Step->Each?8:1,Mark.Need,Mark.Counts) ||
            !ReadNumbers(*Item,TEXT("picks"),Step->Options.IsEmpty()?0:Mark.Counts.Num(),Step->Options.Num(),Mark.Picks) ||
            (!Mark.Closed && (Phase!=Daytime || Step->Day!=Day))) return false;
        const auto& DayData=Book.Days[Step->Day];
        if (DayData.Practice!=Page()->Practice) return false;
        if (PriorDay!=Step->Day)
        {
            if (PriorDay && (PriorDay+1!=Step->Day ||
                NextIndex!=Book.Days[PriorDay].Steps.Num())) return false;
            NextIndex=0;
            PriorDay=Step->Day;
        }
        if (!DayData.Steps.IsValidIndex(NextIndex) || DayData.Steps[NextIndex++].Key!=Mark.Key) return false;
        if (Mark.Closed && !Mark.Counts.Contains(Mark.Need)) return false;
        for (int32 I=0;I<Mark.Picks.Num();++I)
            if ((Mark.Picks[I]>0)!=(Mark.Counts[I]>0)) return false;
        if (Format>=2)
        {
            if (Step->FirstStep!=(*Item)->HasField(TEXT("briefing")) ||
                (Step->LastStep && Mark.Closed)!=(*Item)->HasField(TEXT("ending"))) return false;
            if (Step->FirstStep && !ReadNumbers(*Item,TEXT("briefing"),8,
                Upgrade?6:Step->Brief.Num()+1,Mark.Briefing)) return false;
            if (Step->LastStep && Mark.Closed && !ReadNumbers(*Item,TEXT("ending"),8,
                Upgrade?6:Step->DoneLines.Num()+1+int32(Step->Card.Exists()),Mark.Ending)) return false;
            if (Upgrade) Mark.Rewritten(*Step);
            if ((*Item)->HasField(TEXT("old_colours")) && (Mark.Key!=TEXT("pick_ribbon") ||
                !ReadNumbers(*Item,TEXT("old_colours"),8,Step->Options.Num(),Mark.OldColours))) return false;
            if ((*Item)->TryGetNumberField(TEXT("scene"),Mark.Scene))
            {
                // A film that has been cut or shortened since is simply over.
                if (Mark.Scene<0) return false;
                const auto& Cut=Mark.Closed?Step->Finale:Step->Scene;
                if (Mark.Closed?!Step->LastStep:!Step->FirstStep || Mark.Line(1)) Mark.Scene=0;
                if (Mark.Scene>Cut.Lines.Num()) Mark.Scene=0;
                // The introductions were filmed again. Half of one starts over.
                if (Upgrade && Mark.Scene>1) Mark.Scene=1;
            }
            const auto* First=Step->FirstStep?&Mark:Find(Step->First);
            if (!First || (!First->Briefing.Contains(Step->Brief.Num()+1) &&
                (!Step->FirstStep || Mark.Closed ||
                Mark.Counts.ContainsByPredicate([](int32 Count){ return Count!=0; })))) return false;
        }
        Steps.Add(MoveTemp(Mark));
    }
    if (!Sites.Read(*Row) || !Town.Read(*Row) || !Forge.Read(*Row) || !Hunt.Read(*Row)) return false;
    if (Find(TEXT("take_sword")) && !HasHunt()) return false;
    if (!Farm.Read(*Row) || ((Find(TEXT("set_bed")) || Find(TEXT("sow_pouch"))) && !HasFarm()) ||
        (Farm.Started() && !HasFarm())) return false;
    if (!Kitchen.Read(*Row,*this) || !Projects.Read(*Row)) return false;
    if (HasFarm())
    {
        if (Done(TEXT("mend_hat"))!=(Farm.Winner>0) || (Done(TEXT("show_harvest")) && !Farm.Trophy)) return false;
        for (int32 Seat=1;Seat<=8;++Seat)
        {
            const auto& Person=Farm.People[Seat-1];
            const auto* Bed=Farm.Find(Person.FirstBed);
            auto Did=[&](const TCHAR* Key) { const auto* M=Find(Key); return M && M->Score(Seat)>0; };
            // Only an older save had a camper build this bed themselves.
            if ((Find(TEXT("set_bed")) && Did(TEXT("set_bed"))!=bool(Person.FirstBed)) ||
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
    if ((Town.Porch!=0)!=Done(TEXT("band_post"))) return false;
    if (Phase!=Morning || Finished)
        for (const auto& Job:Page()->Lots) if (!Sites.Find(Job.Id)) return false;
    TMap<FString,FIntPoint> Paid;
    for (const auto& Progress:Steps)
    {
        const auto* Step=Book.Task(Progress.Key);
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
            if (Lot.Stage==3 && ((Lot.Wood==20 && Lot.Stone==20) ||
                (Lot.VillageWork==4 && !Lot.Wood && !Lot.Stone))) continue;
        }
#endif
        auto Total=Paid.FindRef(Lot.Id,FIntPoint(0,0));
        // Old contributions remain part of an upgrade. Only the actual former
        // batches can predate a town-funded repair. They cannot be paid out.
        if (Format>=2 && Lot.Id==TEXT("forge") && Find(TEXT("repair_4")))
        {
            const int32 OldWork=Lot.Quarters-Lot.VillageWork;
            Total=FIntPoint(10*(OldWork/2),10*((OldWork+1)/2));
        }
        if (Format>=2 && Lot.Id==TEXT("kitchen") && Find(TEXT("stall_3")) &&
            Lot.Wood<=30 && Lot.Wood<=10*Lot.Stage+9) Total.X=Lot.Wood;
        if (Total.X!=Lot.Wood || Total.Y!=Lot.Stone || (Total.X+Total.Y>0)!=(Lot.Contributors!=0)) return false;
    }
    if (Sites.InTransit())
    {
        const auto* Step=Current()?Book.Task(Current()->Key):nullptr;
        if (!Step || !Step->Haul() || Sites.InTransit()+Current()->Score(1)>Current()->Need) return false;
        const auto& Plot=Sites.Find(Step->Place.Lot)->Plot();
        for (int32 Load:Sites.Loads)
            if (Load>Plot.Bundle || (Plot.Repair && Load && Load!=Plot.Bundle)) return false;
    }
    if (Phase==Daytime)
    {
        if (!Current()) return false;
    }
    else if (Phase==Morning && !Finished)
    {
        if (!Steps.IsEmpty() && (PriorDay+1!=Day || NextIndex!=Book.Days[PriorDay].Steps.Num())) return false;
    }
    else if (PriorDay!=Day || NextIndex!=Book.Days[Day].Steps.Num()) return false;
    if (!Upgrade) return true;
    RetireTobinsHouse();
    return RetireBedLesson(Format>=2) &&
        (Format>=3 || RetireLandClaim(Format)) && (Format>=4 || AddNewSteps());
}
