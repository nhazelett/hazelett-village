#include "Lots.h"
#include "VillageSquare.h"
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

bool FVillagePlan::Inside(const FVector& P,double Margin) const
{
    return FMath::Abs(P.X-Centre.X)<=Reserve.X+Margin && FMath::Abs(P.Y-Centre.Y)<=Reserve.Y+Margin;
}

bool FVillagePlan::OnGround(const FVector& P,double Edge,double Radius) const
{
    return !P.ContainsNaN() && P.X-Radius>=West+10. && P.X+Radius<=Edge && FMath::Abs(P.Y)+Radius<=Edge;
}

const TCHAR* FVillagePlan::ClearFor(const FVector& P,double HalfX,double HalfY,double Facing) const
{
    // Use the nearest point on each footprint, including the far end of
    // a fence and the corners of a bed aimed diagonally across the verge.
    const auto Turn=FRotator(0,Facing,0);
    const auto Axis=Turn.Vector().GetAbs();
    auto Crowds=[&](FVector At,double Radius)
    {
        const auto D=Turn.UnrotateVector(At-P).GetAbs();
        return FMath::Square(FMath::Max(0.,D.X-HalfX))+FMath::Square(FMath::Max(0.,D.Y-HalfY))<=Radius*Radius;
    };
    if (Crowds(FVector::ZeroVector,KeepClear)) return TEXT("Leave the bonfire clearing open.");
    if (Crowds(Border,BorderReach)) return TEXT("Leave the trail open.");
    // Reserve the rear stage for new work. Existing beds and fences
    // can still be loaded, moved and reclaimed.
    if (const auto* Stage=Lots.Find(TEXT("pavilion")); Stage &&
        Crowds(VillageSquare::Orchestra(*Stage),VillageSquare::Radius*VillageSquare::Across+22.))
        return TEXT("The village keeps this land for its buildings.");
    const auto D=(Centre-P).GetAbs();
    if (D.X<=Reserve.X+HalfX*Axis.X+HalfY*Axis.Y && D.Y<=Reserve.Y+HalfX*Axis.Y+HalfY*Axis.X)
    {
        const auto Local=Turn.UnrotateVector(Centre-P).GetAbs();
        if (Local.X<=HalfX+Reserve.X*Axis.X+Reserve.Y*Axis.Y && Local.Y<=HalfY+Reserve.X*Axis.Y+Reserve.Y*Axis.X)
            return TEXT("The village keeps this land for its buildings.");
    }
    return nullptr;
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
    const Json *District=nullptr,*Food=nullptr;
    if (!Root->TryGetObjectField(TEXT("district"),District) || !Coordinates(*District,Centre) ||
        !(*District)->TryGetNumberField(TEXT("half_depth_cm"),Reserve.X) || Reserve.X<600 ||
        !(*District)->TryGetNumberField(TEXT("half_width_cm"),Reserve.Y) || Reserve.Y<600 ||
        !(*District)->TryGetNumberField(TEXT("road_width_cm"),Road) || Road<200 || Road>600 ||
        !(*District)->TryGetNumberField(TEXT("west_edge_cm"),West) || West< -20000 ||
        Centre.X-Reserve.X<West+300 || Entrance()>-3000 || Centre.Z!=0 ||
        FMath::Abs(Centre.Y)+Reserve.Y>2790 || !Inside(Pile) ||
        !Root->TryGetObjectField(TEXT("fire_basket"),Food) || !Coordinates(*Food,Basket)) return false;
    const Json *Post=nullptr,*Hale=nullptr,*Seat=nullptr,*Cart=nullptr,*Notice=nullptr;
    const Array* Lanterns=nullptr;
    if (!Root->TryGetNumberField(TEXT("tutorial_days"),TutorialDays) || TutorialDays<1 || TutorialDays>89 ||
        !Root->TryGetNumberField(TEXT("keep_clear_cm"),KeepClear) || KeepClear<=0 ||
        !Root->TryGetNumberField(TEXT("stake_spacing_cm"),Spacing) || Spacing<=0 ||
        !Root->TryGetObjectField(TEXT("mayor"),Hale) || !Coordinates(*Hale,Mayor) ||
        !(*Hale)->TryGetNumberField(TEXT("walk_cm_s"),Walk) || Walk<=0 ||
        !(*Hale)->TryGetNumberField(TEXT("lean_degrees"),Lean) || Lean<=0 || Lean>45 ||
        !Root->TryGetObjectField(TEXT("bench"),Seat) || !Coordinates(*Seat,Bench) ||
        !Root->TryGetObjectField(TEXT("wagon"),Cart) || !Coordinates(*Cart,Wagon) ||
        !Root->TryGetObjectField(TEXT("board"),Notice) || !Coordinates(*Notice,Board) ||
        !Root->TryGetObjectField(TEXT("post"),Post) ||
        !(*Post)->TryGetNumberField(TEXT("solo_cm_s"),Solo) || Solo<=0 ||
        !(*Post)->TryGetNumberField(TEXT("pair_cm_s"),Pair) || Pair<=Solo ||
        !(*Post)->TryGetNumberField(TEXT("grip_cm"),Grip) || Grip<=0 ||
        !(*Post)->TryGetNumberField(TEXT("porch_degrees"),Porch) ||
        !Root->TryGetArrayField(TEXT("lamps"),Lanterns) || Lanterns->Num()!=4) return false;
    if (Basket.Size2D()>KeepClear || !Inside(Board) || !Inside(Wagon)) return false;
    for (const auto& Item:*Lanterns)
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
        if ((*Row)->HasField(TEXT("looks")))
        {
            const Array* Looks=nullptr;
            if (!(*Row)->TryGetArrayField(TEXT("looks"),Looks) || Looks->Num()!=3) return false;
            TSet<FString> Ids,Shapes;
            for (const auto& Choice:*Looks)
            {
                const Json* Style=nullptr;
                FHouseLook L;
                auto Paint=[&](const TCHAR* Channel,FString& Hex){
                    if (!(*Style)->TryGetStringField(Channel,Hex) || Hex.Len()!=6) return false;
                    for (TCHAR C:Hex) if (!FChar::IsHexDigit(C)) return false;
                    return true;
                };
                if (!Choice->TryGetObject(Style) || !(*Style)->TryGetStringField(TEXT("id"),L.Id) ||
                    L.Id.IsEmpty() || Ids.Contains(L.Id) || !(*Style)->TryGetStringField(TEXT("label"),L.Label) ||
                    L.Label.IsEmpty() || !(*Style)->TryGetStringField(TEXT("picture"),L.Shape) ||
                    Shapes.Contains(L.Shape) || (L.Shape!=TEXT("gable") && L.Shape!=TEXT("double") &&
                    L.Shape!=TEXT("loft") && L.Shape!=TEXT("crooked")) || !Paint(TEXT("wall"),L.Wall) ||
                    !Paint(TEXT("roof"),L.Roof) || !Paint(TEXT("trim"),L.Trim)) return false;
                Ids.Add(L.Id);
                Shapes.Add(L.Shape);
                Plot.Looks.Add(MoveTemp(L));
            }
        }
        Plot.Door=Plot.Local(Plot.Depth*.5+Clearance,0,0);
        VillageSquare::SetBack(Plot);
        for (double X:{-1.,1.})
            for (double Y:{-1.,1.})
                if (!Inside(Plot.Local(X*Plot.Depth*.5,Y*Plot.Width*.5,0))) return false;
        if (!Inside(Plot.Door)) return false;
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
        if (Lot.VillageWork) Item->SetNumberField(TEXT("village_work"),Lot.VillageWork);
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
        // Tobin lives at his forge. An older save can still hold a house for him.
        if (!Item->TryGetObject(Data) || !(*Data)->TryGetStringField(TEXT("id"),Lot.Id)) return false;
        if (Lot.Id==TEXT("tobin_home")) continue;
        if (!FVillagePlan::Get().Lots.Contains(Lot.Id) || Find(Lot.Id) ||
            !(*Data)->TryGetStringField(TEXT("stage"),Stage) || (Lot.Stage=FVillagePlan::Stage(Stage))<0 ||
            !(*Data)->TryGetNumberField(TEXT("quarters"),Lot.Quarters) || Lot.Quarters<0 || Lot.Quarters>4 ||
            !(*Data)->TryGetNumberField(TEXT("wood"),Lot.Wood) || Lot.Wood<0 || Lot.Wood>100000 ||
            !(*Data)->TryGetNumberField(TEXT("stone"),Lot.Stone) || Lot.Stone<0 || Lot.Stone>100000 ||
            !(*Data)->TryGetNumberField(TEXT("contributors"),Lot.Contributors) ||
            Lot.Contributors<0 || Lot.Contributors>255) return false;
        const int32 Repair=Lot.Plot().Repair;
        if ((*Data)->HasField(TEXT("village_work")) && (!Repair || Row->GetNumberField(TEXT("format"))<2 ||
            !(*Data)->TryGetNumberField(TEXT("village_work"),Lot.VillageWork) ||
            Lot.VillageWork<0 || Lot.VillageWork>Lot.Quarters)) return false;
        if (Repair ? ((Lot.Quarters-Lot.VillageWork)*Lot.Plot().Bundle!=Lot.Wood+Lot.Stone ||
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
