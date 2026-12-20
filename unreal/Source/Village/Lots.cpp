#include "Lots.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"
#include "Serialization/JsonSerializer.h"

namespace
{
using Json=TSharedPtr<FJsonObject>;
using Array=TArray<TSharedPtr<FJsonValue>>;
const TCHAR* Stages[]={TEXT("staked"),TEXT("framed"),TEXT("roofed"),TEXT("finished")};

bool Coordinates(const Json& Row,FVector& At)
{
    const Array* P=nullptr;
    return Row->TryGetArrayField(TEXT("at_cm"),P) && P->Num()==3 &&
        (*P)[0]->TryGetNumber(At.X) && (*P)[1]->TryGetNumber(At.Y) && (*P)[2]->TryGetNumber(At.Z) &&
        !At.ContainsNaN() && At.GetAbsMax()<100000;
}
}

int32 FVillagePlan::Stage(const FString& Name)
{
    for (int32 I=0;I<4;++I) if (Name==Stages[I]) return I;
    return INDEX_NONE;
}

const TCHAR* FVillagePlan::Name(int32 Stage)
{
    return Stage>=0 && Stage<4 ? Stages[Stage] : TEXT("unknown");
}

const FVillagePlan& FVillagePlan::Get()
{
    static const FVillagePlan Plan=[](){
        FVillagePlan Result;
        if (!Result.Load()) return FVillagePlan();
        return Result;
    }();
    return Plan;
}

bool FVillagePlan::Load()
{
    FString Source;
    Json Root;
    const Json *Stock=nullptr,*Edge=nullptr;
    const Array* Plans=nullptr;
    int32 Format=0;
    double Clearance=0;
    const auto File=FPaths::ProjectDir()/TEXT("World/village.json");
    if (!FFileHelper::LoadFileToString(Source,*File) ||
        !FJsonSerializer::Deserialize(TJsonReaderFactory<>::Create(Source),Root) || !Root ||
        !Root->TryGetNumberField(TEXT("format"),Format) || Format!=1 ||
        !Root->TryGetObjectField(TEXT("forest_edge"),Edge) || !Coordinates(*Edge,Border) ||
        Border.Y<2600 || Border.Y>=2900 || FMath::Abs(Border.X)>2200 ||
        !(*Edge)->TryGetNumberField(TEXT("radius_cm"),BorderReach) || BorderReach<250 || BorderReach>350 ||
        !Root->TryGetObjectField(TEXT("stockpile"),Stock) || !Coordinates(*Stock,Pile) ||
        !(*Stock)->TryGetNumberField(TEXT("radius_cm"),Reach) || Reach<=0 || Reach>500 ||
        !Root->TryGetNumberField(TEXT("door_clearance_cm"),Clearance) || Clearance<0 || Clearance>500 ||
        !Root->TryGetArrayField(TEXT("lots"),Plans) || Plans->IsEmpty()) return false;
    const Json *Post=nullptr,*Hale=nullptr,*Seat=nullptr,*Cart=nullptr,*Notice=nullptr;
    const Array* Road=nullptr;
    if (!Root->TryGetNumberField(TEXT("keep_clear_cm"),KeepClear) || KeepClear<=0 ||
        !Root->TryGetNumberField(TEXT("stake_spacing_cm"),Spacing) || Spacing<=0 ||
        !Root->TryGetObjectField(TEXT("mayor"),Hale) || !Coordinates(*Hale,Mayor) ||
        !(*Hale)->TryGetNumberField(TEXT("walk_cm_s"),Walk) || Walk<=0 ||
        !(*Hale)->TryGetNumberField(TEXT("lean_degrees"),Lean) || Lean<=0 || Lean>45 ||
        !(*Hale)->TryGetStringField(TEXT("letter"),Letter) ||
        !Root->TryGetObjectField(TEXT("bench"),Seat) || !Coordinates(*Seat,Bench) ||
        !Root->TryGetObjectField(TEXT("wagon"),Cart) || !Coordinates(*Cart,Wagon) ||
        !Root->TryGetObjectField(TEXT("board"),Notice) || !Coordinates(*Notice,Board) ||
        !Root->TryGetObjectField(TEXT("post"),Post) ||
        !(*Post)->TryGetNumberField(TEXT("solo_cm_s"),Solo) || Solo<=0 ||
        !(*Post)->TryGetNumberField(TEXT("pair_cm_s"),Pair) || Pair<=Solo ||
        !(*Post)->TryGetNumberField(TEXT("grip_cm"),Grip) || Grip<=0 ||
        !(*Post)->TryGetNumberField(TEXT("porch_degrees"),Porch) ||
        !Root->TryGetArrayField(TEXT("lamps"),Road) || Road->Num()!=4) return false;
    for (const auto& Item:*Road)
    {
        const Json* Lamp=nullptr;
        FString Key;
        float Facing=0;
        if (!Item->TryGetObject(Lamp) || !(*Lamp)->TryGetStringField(TEXT("step"),Key) ||
            !(*Lamp)->TryGetNumberField(TEXT("yaw"),Facing)) return false;
        Lamps.Emplace(Key,Facing);
    }
    for (const auto& Item:*Plans)
    {
        const Json* Row=nullptr;
        const Array* Size=nullptr;
        FPlot Plot;
        if (!Item->TryGetObject(Row) || !Coordinates(*Row,Plot.Centre) ||
            !(*Row)->TryGetStringField(TEXT("id"),Plot.Id) || Plot.Id.IsEmpty() || Lots.Contains(Plot.Id) ||
            !(*Row)->TryGetStringField(TEXT("name"),Plot.Name) ||
            !(*Row)->TryGetStringField(TEXT("kind"),Plot.Kind) ||
            (Plot.Kind!=TEXT("house") && Plot.Kind!=TEXT("ruin")) ||
            !(*Row)->TryGetNumberField(TEXT("facing"),Plot.Facing) ||
            !(*Row)->TryGetArrayField(TEXT("footprint_cm"),Size) || Size->Num()!=2 ||
            !(*Size)[0]->TryGetNumber(Plot.Depth) || !(*Size)[1]->TryGetNumber(Plot.Width) ||
            Plot.Depth<200 || Plot.Width<200 || Plot.Depth>3000 || Plot.Width>3000 ||
            !(*Row)->TryGetNumberField(TEXT("bundle"),Plot.Bundle) || Plot.Bundle<1 || Plot.Bundle>10) return false;
        if (Plot.Kind==TEXT("ruin") && (!(*Row)->TryGetNumberField(TEXT("repair_units"),Plot.Repair) ||
            Plot.Repair!=4*Plot.Bundle)) return false;
        Plot.Door=Plot.Local(Plot.Depth*.5+Clearance,0,0);
        Lots.Add(Plot.Id,Plot);
    }
    return true;
}

const FLotState* FWorkSites::Find(const FString& Id) const
{
    return Lots.FindByPredicate([&](const auto& Lot){ return Lot.Id==Id; });
}

const FLotState* FWorkSites::Sign() const
{
    return Lots.FindByPredicate([](const auto& Lot){
        const auto* Plan=FVillagePlan::Get().Lots.Find(Lot.Id);
        return Plan && !Lot.Stage && !Plan->Repair;
    });
}

int32 FWorkSites::InTransit(int32 Mask) const
{
    int32 Total=0;
    for (int32 I=0;I<Loads.Num();++I) if (Mask & (1<<I)) Total+=Loads[I];
    return Total;
}

void FWorkSites::Write(const Json& Row) const
{
    Array List,Bundles;
    for (const auto& Lot:Lots)
    {
        auto Item=MakeShared<FJsonObject>();
        Item->SetStringField(TEXT("id"),Lot.Id);
        Item->SetStringField(TEXT("stage"),FVillagePlan::Name(Lot.Stage));
        Item->SetNumberField(TEXT("quarters"),Lot.Quarters);
        Item->SetNumberField(TEXT("wood"),Lot.Wood);
        Item->SetNumberField(TEXT("stone"),Lot.Stone);
        Item->SetNumberField(TEXT("contributors"),Lot.Contributors);
        List.Add(MakeShared<FJsonValueObject>(Item));
    }
    for (int32 Count:Loads) Bundles.Add(MakeShared<FJsonValueNumber>(Count));
    Row->SetArrayField(TEXT("lots"),List);
    Row->SetArrayField(TEXT("bundles"),Bundles);
}

bool FWorkSites::Read(const Json& Row)
{
    const Array *List=nullptr,*Bundles=nullptr;
    if (!Row->HasField(TEXT("lots"))) return !Row->HasField(TEXT("bundles"));
    if (!Row->TryGetArrayField(TEXT("lots"),List) || !Row->TryGetArrayField(TEXT("bundles"),Bundles) ||
        (Bundles->Num()!=0 && Bundles->Num()!=8)) return false;
    for (const auto& Item:*List)
    {
        FLotState Lot;
        const Json* Data=nullptr;
        FString Stage;
        if (!Item->TryGetObject(Data) || !(*Data)->TryGetStringField(TEXT("id"),Lot.Id) ||
            !FVillagePlan::Get().Lots.Contains(Lot.Id) || Find(Lot.Id) ||
            !(*Data)->TryGetStringField(TEXT("stage"),Stage) || (Lot.Stage=FVillagePlan::Stage(Stage))<0 ||
            !(*Data)->TryGetNumberField(TEXT("quarters"),Lot.Quarters) || Lot.Quarters<0 || Lot.Quarters>4 ||
            !(*Data)->TryGetNumberField(TEXT("wood"),Lot.Wood) || Lot.Wood<0 || Lot.Wood>100000 ||
            !(*Data)->TryGetNumberField(TEXT("stone"),Lot.Stone) || Lot.Stone<0 || Lot.Stone>100000 ||
            !(*Data)->TryGetNumberField(TEXT("contributors"),Lot.Contributors) ||
            Lot.Contributors<0 || Lot.Contributors>255) return false;
        const int32 Repair=Lot.Plot().Repair;
        if (Repair ? (Lot.Quarters*Lot.Plot().Bundle!=Lot.Wood+Lot.Stone ||
            Lot.Stage!=(Lot.Quarters==4?3:0)) : Lot.Quarters!=0) return false;
        Lots.Add(Lot);
    }
    for (const auto& Value:*Bundles)
    {
        int32 Count=0;
        if (!Value->TryGetNumber(Count) || Count<0 || Count>10) return false;
        Loads.Add(Count);
    }
    return true;
}
