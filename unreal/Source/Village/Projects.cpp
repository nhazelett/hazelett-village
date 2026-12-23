#include "Projects.h"
#include "Camp.h"
#include "CampScenery.h"
#include "Loot.h"
#include "ValleyLife.h"
#include "Components/PointLightComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"
#include "Serialization/JsonSerializer.h"

namespace
{
using Obj=TSharedPtr<FJsonObject>;
using Seq=TArray<TSharedPtr<FJsonValue>>;

bool Word(const Obj& Row,const TCHAR* Key,FString& Out)
{
    return Row->TryGetStringField(Key,Out) && !Out.IsEmpty() && Out.Len()<=160;
}
bool Whole(const Obj& Row,const TCHAR* Key,int32 Low,int32 High,int32& Out)
{
    double N=0;
    if (!Row->TryGetNumberField(Key,N) || !(N>=Low && N<=High) || N!=FMath::FloorToDouble(N)) return false;
    Out=int32(N);
    return true;
}
}

const FProjectRules& FProjectRules::Get()
{
    static const FProjectRules Rules=[]{
        FProjectRules R;
        R.Valid=R.Load();
        return R;
    }();
    return Rules;
}

bool FProjectRules::Load()
{
    FString Text;
    Obj Root;
    const Seq* List=nullptr;
    int32 Format=0;
    if (!FLootRules::Get().Valid ||
        !FFileHelper::LoadFileToString(Text,*(FPaths::ProjectDir()/TEXT("World/projects.json"))) ||
        !FJsonSerializer::Deserialize(TJsonReaderFactory<>::Create(Text),Root) || !Root ||
        !Whole(Root,TEXT("format"),1,1,Format) || !Root->TryGetArrayField(TEXT("projects"),List)) return false;
    for (const auto& Value:*List)
    {
        const Obj* Row=nullptr;
        const Seq* Goods=nullptr;
        FProjectPlan P;
        if (!Value->TryGetObject(Row) || !Word(*Row,TEXT("id"),P.Id) || Find(P.Id) || !Word(*Row,TEXT("name"),P.Name) ||
            !Word(*Row,TEXT("does"),P.Does) || !Word(*Row,TEXT("done"),P.Done) ||
            !(*Row)->TryGetArrayField(TEXT("goods"),Goods) || Goods->IsEmpty()) return false;
        for (const auto& Entry:*Goods)
        {
            const Obj* G=nullptr;
            FProjectGood Good;
            if (!Entry->TryGetObject(G) || !Word(*G,TEXT("item"),Good.Item) || !FLootRules::Get().Find(Good.Item) ||
                !Whole(*G,TEXT("count"),1,1000,Good.Count) || !Whole(*G,TEXT("at_once"),1,Good.Count,Good.AtOnce)) return false;
            P.Goods.Add(MoveTemp(Good));
        }
        Plans.Add(MoveTemp(P));
    }
    // The board gives to one with the keys 1 to 4.
    return Plans.Num()>0 && Plans.Num()<=4;
}

const FProjectPlan* FProjectRules::Find(const FString& Id) const
{
    return Plans.FindByPredicate([&](const auto& P){ return P.Id==Id; });
}

const FVillageProject* FVillageProjects::Find(const FString& Id) const
{
    return Rows.FindByPredicate([&](const auto& P){ return P.Id==Id; });
}

FVillageProject& FVillageProjects::Open(const FProjectPlan& Plan,int32 Players)
{
    if (auto* Row=Rows.FindByPredicate([&](const auto& P){ return P.Id==Plan.Id; })) return *Row;
    auto& Row=Rows.AddDefaulted_GetRef();
    Row.Id=Plan.Id;
    Row.Size=FMath::Clamp(Players,1,8);
    Row.Given.Init(0,Plan.Goods.Num());
    return Row;
}

int32 FVillageProjects::Need(int32 Count,int32 Players)
{
    return FMath::CeilToInt32(Count*FMath::Min(1.+.5*(FMath::Max(1,Players)-1),3.)-.001);
}

void FVillageProjects::Write(const Obj& Row) const
{
    if (Rows.IsEmpty()) return;
    Seq List;
    for (const auto& P:Rows)
    {
        const auto* Plan=FProjectRules::Get().Find(P.Id);
        if (!Plan) continue;
        auto Item=MakeShared<FJsonObject>();
        auto Goods=MakeShared<FJsonObject>();
        for (int32 I=0;I<P.Given.Num();++I) Goods->SetNumberField(Plan->Goods[I].Item,P.Given[I]);
        Item->SetStringField(TEXT("id"),P.Id);
        Item->SetNumberField(TEXT("players"),P.Size);
        Item->SetObjectField(TEXT("given"),Goods);
        Item->SetBoolField(TEXT("paid"),P.Paid);
        Item->SetBoolField(TEXT("up"),P.Up);
        List.Add(MakeShared<FJsonValueObject>(Item));
    }
    Row->SetArrayField(TEXT("projects"),List);
}

bool FVillageProjects::Read(const Obj& Row)
{
    // Villages saved before December 23, 2026 have not started any.
    if (!Row->HasField(TEXT("projects"))) return true;
    const Seq* List=nullptr;
    if (!FProjectRules::Get().Valid || !Row->TryGetArrayField(TEXT("projects"),List)) return false;
    for (const auto& Value:*List)
    {
        const Obj *Item=nullptr,*Goods=nullptr;
        FString Id;
        int32 Players=0;
        if (!Value->TryGetObject(Item) || !Word(*Item,TEXT("id"),Id) || Find(Id) ||
            !Whole(*Item,TEXT("players"),1,8,Players) || !(*Item)->TryGetObjectField(TEXT("given"),Goods)) return false;
        const auto* Plan=FProjectRules::Get().Find(Id);
        if (!Plan) return false;
        auto& P=Open(*Plan,Players);
        if (!(*Item)->TryGetBoolField(TEXT("paid"),P.Paid) || !(*Item)->TryGetBoolField(TEXT("up"),P.Up) || (P.Up && !P.Paid)) return false;
        bool Full=true;
        for (int32 I=0;I<Plan->Goods.Num();++I)
        {
            const int32 Most=Need(Plan->Goods[I].Count,Players);
            if (!Whole(*Goods,*Plan->Goods[I].Item,0,Most,P.Given[I])) return false;
            Full&=P.Given[I]==Most;
        }
        if (Full!=P.Paid) return false;
    }
    return true;
}

bool ACamper::AtProjects() const
{
    const auto* State=GetWorld()->GetGameState<ACampState>();
    return State && State->Story.Projecting() && !bInWood && !Crossing() && !Building() &&
        FVector::Dist2D(GetActorLocation(),FVillagePlan::Get().Board)<FProjectRules::Reach;
}

void ACamper::ServerProject_Implementation(int32 Index)
{
    if (auto* Host=GetWorld()->GetAuthGameMode<ACampMode>()) Host->ProjectGive(*this,Index);
}

// A few of each good for every press, out of the player's own pouch first.
// The board remembers what the village has, never who brought it.
void ACampMode::ProjectGive(ACamper& Player,int32 Index)
{
    const auto& Rules=FProjectRules::Get();
    const int32 Seat=Player.Slot;
    if (!bReady || !Seat || Slots.FindRef(Player.GetController())!=Seat || !Player.AtProjects() ||
        !Rules.Plans.IsValidIndex(Index) || Clock()<StoryNext.FindRef(Seat)) return;
    StoryNext.Add(Seat,Clock()+.15);
    const auto& Plan=Rules.Plans[Index];
    int32 Known=0;
    for (const auto& A:Story.Hunt.Players) Known+=!A.Owner.IsEmpty();
    if (const auto* Row=Story.Projects.Find(Plan.Id); Row && Row->Paid)
    {
        Player.ClientNote(Row->Up?Plan.Name+TEXT(" is finished."):Plan.Name+TEXT(" has everything it needs. It goes up in the morning."));
        return;
    }
    const auto* Row=Story.Projects.Find(Plan.Id);
    const int32 Size=Row?Row->Size:FMath::Clamp(Known,1,8);
    TArray<int32> Gift;
    int32 Total=0;
    for (int32 I=0;I<Plan.Goods.Num();++I)
    {
        const auto& G=Plan.Goods[I];
        const int32 Left=FVillageProjects::Need(G.Count,Size)-(Row?Row->Given[I]:0);
        Total+=Gift.Add_GetRef(FMath::Min3(G.AtOnce,Left,Story.Hunt.Carries(Seat,G.Item)));
    }
    if (!Total)
    {
        FString Wants;
        for (int32 I=0;I<Plan.Goods.Num();++I)
            if (!Row || Row->Given[I]<FVillageProjects::Need(Plan.Goods[I].Count,Size))
                Wants+=(Wants.IsEmpty()?TEXT(""):TEXT(" and "))+FLootRules::Get().Name(Plan.Goods[I].Item).ToLower();
        Player.ClientNote(Plan.Name+TEXT(" still needs ")+Wants+TEXT(". You'll find it in the Deep Wood."));
        return;
    }
    auto& Project=Story.Projects.Open(Plan,Known);
    auto Goods=MakeShared<FJsonObject>(),Sum=MakeShared<FJsonObject>();
    bool Full=true;
    for (int32 I=0;I<Plan.Goods.Num();++I)
    {
        const auto& G=Plan.Goods[I];
        Story.Hunt.Spend(Seat,G.Item,Gift[I]);
        Project.Given[I]+=Gift[I];
        Full&=Project.Given[I]>=FVillageProjects::Need(G.Count,Project.Size);
        if (Gift[I]) Goods->SetNumberField(G.Item,Gift[I]);
        Sum->SetNumberField(G.Item,Project.Given[I]);
    }
    Project.Paid=Full;
    FGatherSite Site;
    Site.Id=Plan.Id;
    Site.Point=FVillagePlan::Get().Board;
    auto Data=MakeShared<FJsonObject>();
    Data->SetNumberField(TEXT("v"),1);
    Data->SetObjectField(TEXT("goods"),Goods);
    Data->SetObjectField(TEXT("total"),Sum);
    Data->SetBoolField(TEXT("complete"),Full);
    Event(TEXT("project_given"),Seat,TEXT(""),&Site,Data);
    if (Full)
        for (TActorIterator<ACamper> It(GetWorld());It;++It)
            if (It->Slot) It->ClientNote(Plan.Name+TEXT(" has everything it needs. It goes up in the morning."));
    StorySync(TEXT("project"));
}

// Everything that was paid for goes up at sunrise. A village that was closed
// in between has had its night too.
void ACampMode::ProjectMorning(const ACampState& State)
{
    const int32 Dawn=ValeLife::Morning(State.ValleySeconds());
    if (Slots.IsEmpty() || LastDawn==Dawn) return;
    LastDawn=Dawn;
    bool Any=false;
    for (auto& Project:Story.Projects.Rows)
    {
        if (!Project.Paid || Project.Up) continue;
        Project.Up=Any=true;
        const auto* Plan=FProjectRules::Get().Find(Project.Id);
        FGatherSite Site;
        Site.Id=Project.Id;
        Site.Point=FVillagePlan::Get().Board;
        auto Data=MakeShared<FJsonObject>();
        Data->SetNumberField(TEXT("v"),1);
        Data->SetNumberField(TEXT("players"),Project.Size);
        Event(TEXT("project_done"),0,TEXT(""),&Site,Data);
        for (TActorIterator<ACamper> It(GetWorld());It;++It) if (It->Slot) It->ClientNote(Plan->Done);
    }
    if (Any) StorySync(TEXT("project"));
}

namespace
{
void Glow(ACampState& State,FVector At,FLinearColor Hue,float Power,float Radius)
{
    auto* Light=NewObject<UPointLightComponent>(&State);
    Light->SetMobility(EComponentMobility::Movable);
    Light->SetWorldLocation(At);
    Light->SetLightColor(Hue);
    Light->SetIntensity(Power);
    Light->SetAttenuationRadius(Radius);
    Light->SetCastShadows(false);
    Light->MaxDrawDistance=5200.f;
    Light->MaxDistanceFadeRange=900.f;
    Light->RegisterComponent();
}
const FLinearColor Wisp(.42f,1.f,.76f),Flame(1.f,.56f,.20f);
}

// Posts and tabletops are solid on every machine. The art is only where
// somebody can see it.
void FProjectScene::Show(ACampState& State)
{
    using namespace CampScenery;
    const auto& Projects=State.Story.Projects;
    const auto& Plan=FVillagePlan::Get();
    const bool Seen=Visible(State);
    int32 Part=0;
    auto Solid=[&](const TCHAR* Id,const TCHAR* Form,FVector P,FVector Size,double Yaw=0)
    {
        auto* Box=Block(State,FName(*FString::Printf(TEXT("%s_%d"),Id,Part++)),Form,P,Size);
        Box->SetWorldRotation(FRotator(0,Yaw,0));
    };
    if (Projects.Stands(TEXT("lantern_walk")) && !Built.Contains(TEXT("lantern_walk")))
    {
        Built.Add(TEXT("lantern_walk"));
        TArray<TPair<FVector,double>> Lamps;
        // Side to side along the lane, then out from the fire to the marker.
        for (int32 I=1;I<8;++I)
        {
            const double X=-5130.+590.*I,Side=I%2?1.:-1.;
            Lamps.Emplace(FVector(X,Plan.LaneY(X)+Side*238.,0),Side>0?180.:0.);
        }
        for (const auto& P:{FVector(-245,1040,0),FVector(-235,1420,0),FVector(190,1760,0),FVector(-300,2060,0),FVector(95,2550,0)})
            Lamps.Emplace(P,P.X>0?90.:-90.);
        for (const auto& Lamp:Lamps)
        {
            const FRotator Turn(0,Lamp.Value,0);
            Solid(TEXT("WalkLamp"),TEXT("Cylinder"),Lamp.Key+FVector(0,0,100),{.34,.34,2.});
            if (!Seen) continue;
            Piece(State,TEXT("BK_village_wisp_lamp"),FTransform(Turn,Lamp.Key),TEXT("Cylinder"),TEXT("5d3823"));
            Glow(State,Lamp.Key+Turn.RotateVector(FVector(0,34,160)),Wisp,6200.f,900.f);
        }
    }
    if (Projects.Stands(TEXT("rose_arch")) && !Built.Contains(TEXT("rose_arch")))
    {
        Built.Add(TEXT("rose_arch"));
        // Past the waymark, so neither one hides the other from either side.
        const double X=Plan.Entrance()+500.;
        const FVector P(X,Plan.LaneY(X),0);
        for (int32 Side:{-1,1}) Solid(TEXT("RoseArch"),TEXT("Cube"),P+FVector(0,Side*246.,110),{.98,.34,2.2});
        if (Seen)
        {
            Piece(State,TEXT("BK_village_rose_arch"),FTransform(P),TEXT("Cube"),TEXT("8a5533"));
            Glow(State,P+FVector(0,0,300),Wisp,6200.f,900.f);
        }
    }
    if (Projects.Stands(TEXT("long_table")) && !Built.Contains(TEXT("long_table")))
    {
        Built.Add(TEXT("long_table"));
        const FVector P(-8010,850,0);
        const FRotator Turn(0,90,0);
        auto Local=[&](double A,double B,double Z){ return P+Turn.RotateVector(FVector(A,B,Z)); };
        Solid(TEXT("LongTable"),TEXT("Cube"),P+FVector(0,0,40),{.96,5.74,.8},90);
        for (int32 Side:{-1,1})
        {
            Solid(TEXT("LongTable"),TEXT("Cube"),Local(Side*88.,0,23),{.34,5.6,.46},90);
            Solid(TEXT("LongTable"),TEXT("Cylinder"),Local(0,Side*318.,120),{.34,.34,2.4});
        }
        if (Seen)
        {
            Piece(State,TEXT("BK_village_long_table"),FTransform(Turn,P),TEXT("Cube"),TEXT("9b572c"));
            for (double Y:{-170.,0.,170.}) Glow(State,Local(0,Y,186),Y?Flame:Wisp,4600.f,640.f);
        }
    }
}
