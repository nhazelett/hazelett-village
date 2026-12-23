#include "Farm.h"
#include "Story.h"
#include "WheatFields.h"
#include "ValleyGrove.h"
#include "ValleySoil.h"
#include "JsonObjectConverter.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"
#include "Serialization/JsonSerializer.h"

const TCHAR* Garden::Grade(int32 Quality)
{
    return Quality==Prize?TEXT("Prize"):Quality==Fine?TEXT("Fine"):TEXT("Normal");
}

const FFarmRules& FFarmRules::Get()
{
    static const auto Rules=[] { FFarmRules R; R.Valid=R.Load(); return R; }();
    return Rules;
}

bool FFarmRules::Load()
{
    FString Source;
    if (!FFileHelper::LoadFileToString(Source,*(FPaths::ProjectDir()/TEXT("World/farm.json"))) ||
        !FJsonObjectConverter::JsonObjectStringToUStruct(Source,this,0,0,true) ||
        Format!=1 || Crops.Num()!=Garden::Wheat || Crops.Last().Id!=TEXT("wheat") || Crops.Last().Seeds ||
        Sizes.IsEmpty() || Sizes.Num()>4 ||
        Square<30 || Square>90 || Clearance<20 || Clearance>150 || Reach<200 || Reach>400 ||
        Border<2000 || Border>3000 || BedLimit<8 || BedLimit>128 || BagLimit<8 || BagLimit>500 ||
        HealingDays<2 || HealingDays>30 || DaySeconds<60 || DaySeconds>86400 ||
        ChewSeconds<1 || ChewSeconds>10 || ScoutSeconds<1 || ScoutSeconds>10 ||
        SeedChance<=0 || SeedChance>1 || SeedsPerFind<=0 || SeedsPerFind>16 ||
        Fine<=0 || Prize<=0 || FineGain<=0 || PrizeGain<=0 || Fine+Prize+FineGain+PrizeGain>1 ||
        FineScale<=1 || FineScale>=PrizeScale || PrizeScale>3 || Variation<=0 || Variation>=1 ||
        Bushes.IsEmpty() || Bushes.Num()>64) return false;
    int32 Side=0,Level=0,Starters=0;
    for (const auto& SizeRow:Sizes)
    {
        if (SizeRow.Side<=Side || SizeRow.Side>4 || SizeRow.Building<=Level ||
            SizeRow.Building>100 || FMath::Square(SizeRow.Side*Square*.5+Clearance)+FMath::Square(1.6*Square)>=FMath::Square(Reach)) return false;
        Side=SizeRow.Side;
        Level=SizeRow.Building;
    }
    if (Sizes[0].Building!=1) return false;
    TSet<FString> Ids,Names;
    for (const auto& Crop:Crops)
    {
        if (Crop.Name.IsEmpty() || Crop.Id.IsEmpty() || Crop.Plural.IsEmpty() ||
            Ids.Contains(Crop.Id) || Names.Contains(Crop.Name) || Crop.Days<1 || Crop.Days>30 ||
            Crop.Amount<1 || Crop.Amount>16 || Crop.Grams<1 || Crop.Grams>100000 ||
            Crop.Seeds<0 || Crop.Seeds>64) return false;
        Ids.Add(Crop.Id);
        Names.Add(Crop.Name);
        if (Crop.Seeds) ++Starters;
    }
    for (const auto& Point:{Tent,SeedTable,Bunting,Road,Fireside})
        if (!FVillagePlan::Get().OnGround(Point.At(),Border)) return false;
    for (const auto& Bush:Bushes) if (!FVillagePlan::Get().OnGround(Bush.At(),Border)) return false;
    return Starters>0;
}

const FPlotSize* FFarmRules::Size(int32 Side) const
{
    return Sizes.FindByPredicate([Side](const auto& Row){ return Side==Row.Side; });
}
int32 FFarmRules::Index(const FString& Name) const
{
    return 1+Crops.IndexOfByPredicate([&](const auto& Row){return Row.Name==Name;});
}
int32 FFarmRules::Roll(double Bonus,double Draw) const
{
    const double Chance=Prize+PrizeGain*Bonus;
    return Draw<Chance ? Garden::Prize : Draw<Chance+Fine+FineGain*Bonus ? Garden::Fine : Garden::Normal;
}
float FFarmRules::Scale(int32 Grade) const
{
    return Grade==Garden::Prize ? PrizeScale : Grade==Garden::Fine ? FineScale : 1.f;
}
FString FFarmRules::Seed(int32 Crop) const { return Crops[Crop-1].Name+TEXT(" seeds"); }

FVector FFarmRules::Bush(int32 Index) const
{
    return Bushes.IsValidIndex(Index)?Bushes[Index].At():FValleyGrove::Get().Berries[Index-Bushes.Num()];
}

FVector FFarmRules::Ahead(FVector At,double Facing,int32 Side,bool Open) const
{
    // Keep the work visible beside the camper in the chase camera.
    At+=FRotator(0,Facing,0).RotateVector({Side*Square*.5+Clearance,1.6*Square,0});
    At.Z=Open?100.*Vale::Ground({At.X*.01,At.Y*.01}):0.;
    return At;
}

void FGardenBed::Clear()
{
    Crop=Plants=Grams=Amount=Best=0;
    Bonus=Planted=0;
    Watered=Mystery=false;
    Grades.Reset();
}

void FGardenBed::Ripen(int32 Kind,bool Prize,FRandomStream& Dice)
{
    const auto& R=FFarmRules::Get();
    Crop=Kind;
    const auto& Item=R.Crops[Crop-1];
    for (int32 I=0;I<Plants;++I)
    {
        int32 Grade=R.Roll(Bonus,Dice.FRand());
        if (Mystery) Grade=Prize ? Garden::Prize : FMath::Min(Grade,int32(Garden::Fine));
        Grades.Add(Grade);
        Best=FMath::Max(Best,Grade);
        const double Weight=R.Scale(Grade)*Item.Grams*(1.+R.Variation*(Dice.FRand()*2.-1.));
        Grams=FMath::Max(Grams,FMath::Max(1,FMath::RoundToInt(Weight)));
    }
    // Stochastic rounding gives even a one-seed bed its share of the level bonus.
    const int32 Base=Plants*Item.Amount;
    Amount=Base+FMath::Min(Base,FMath::FloorToInt(Base*Bonus+Dice.FRand()));
}

bool FGardenBed::Valid(double Day) const
{
    const auto& R=FFarmRules::Get();
    if (!R.Size(Side) || Id<=0 || Owner<1 || Owner>8 || At.ContainsNaN() ||
        !FMath::IsFinite(Facing) || FMath::Abs(Facing)>180 ||
        !(FVillagePlan::Get().OnGround(At,R.Border)?At.Z==0:
          Vale::Arable({At.X*.01,At.Y*.01},At.Z*.01,Extent()*.01,FMath::DegreesToRadians(double(Facing)))) ||
        Bonus<0 || Bonus>1 || Planted<0 || Planted>Day || Plants<0 || Plants>Side*Side ||
        (Mystery && (Plants!=1 || (!Grown() && Crop!=-1))) ||
        (!Mystery && (Plants ? !R.Crops.IsValidIndex(Crop-1) : Crop!=0 || Watered))) return false;
    if (!Grown()) return Grams==0 && Best==0 && Amount==0;
    if (!Watered || !R.Crops.IsValidIndex(Crop-1) || Grades.Num()!=Plants) return false;
    const int32 N=R.Crops[Crop-1].Amount*Plants;
    for (int32 G:Grades) if (G<0 || G>Best) return false;
    return Best<=Garden::Prize && Grades.Contains(Best) && Amount>=N && Amount<=2*N && Grams>0;
}

double FGreenPatch::Spread(double Day) const
{
    return Healed?1.:FMath::Clamp((1.+Day-Planted)/FFarmRules::Get().HealingDays,0.,1.);
}

const FGardenBed* FFamilyFarm::Find(int32 Id) const
{
    return Beds.FindByPredicate([Id](const auto& B){return Id==B.Id;});
}
const FGardenBed* FFamilyFarm::Nearest(FVector Here,double Facing) const
{
    const FVector Look=FRotator(0,Facing,0).Vector();
    const FGardenBed* Result=nullptr;
    double Best=DBL_MAX;
    for (const auto& B:Beds)
    {
        const auto D=B.At-Here;
        const double Range=D.Size2D(), Dot=Look.Dot(D.GetSafeNormal2D());
        if (Range>FFarmRules::Get().Reach || FMath::Abs(Here.Z-92.-B.At.Z)>125. ||
            (Range>B.Extent() && Dot<.35)) continue;
        const double Score=Range*(1.75-Dot);
        if (Score<Best) { Result=&B; Best=Score; }
    }
    return Result;
}

bool FFamilyFarm::SetValley(bool Open)
{
    if(!Started())return true;
    const auto& R=FFarmRules::Get();
    if(!Open)
    {
        if(Picked.Num()!=R.Bushes.Num())return false;
        for (int32 Id:Reaped) if (Id/100!=1) return false;
        for(const auto& B:Beds)if(!FVillagePlan::Get().OnGround(B.At,R.Border))return false;
        for(const auto& Patch:Patches)if(!FVillagePlan::Get().OnGround(Patch.At,R.Border))return false;
        return true;
    }
    const int32 Count=R.Bushes.Num()+FValleyGrove::Get().Berries.Num();
    if(Picked.Num()==R.Bushes.Num())while(Picked.Num()<Count)Picked.Add(-1);
    return Picked.Num()==Count;
}

bool FFamilyFarm::Space(const FClearing& Field,FVector At,float Facing,int32 Side,int32 Moving) const
{
    const auto& R=FFarmRules::Get();
    const auto& Plan=FVillagePlan::Get();
    const double Half=Side*R.Square*.5;
    // Check the actual rotated square so neighbours can put beds close
    // together without a snap grid or reserving a surrounding farm.
    const auto Axis=FRotator(0,Facing,0).Vector();
    auto Inside=[&](FVector Centre,double Radius)
    {
        const auto Local=FRotator(0,Facing,0).UnrotateVector(Centre-At);
        return (Local.GetAbs()-FVector(Half)).ComponentMax(FVector::ZeroVector).Size2D()<Radius;
    };
    if(!Plan.OnGround(At,R.Border,Half*(FMath::Abs(Axis.X)+FMath::Abs(Axis.Y))))
    {
        if(!Field.bOpen || !Vale::Arable({At.X*.01,At.Y*.01},At.Z*.01,Half*.01,FMath::DegreesToRadians(double(Facing))))return false;
        for(const auto& Bush:FValleyGrove::Get().Berries)if(Inside(Bush,69.))return false;
    }
    if ((!Moving && Beds.Num()>=R.BedLimit) || (Field.bOpen && !Field.Room(At,Half,Facing)) ||
        Plan.ClearFor(At,Half,Half,Facing) ||
        Inside(FStoryBook::Get().Task(TEXT("raise_crow"))->Place.Point,R.Clearance) ||
        Inside(R.Tent.At(),2*R.Square) || Inside(R.SeedTable.At(),R.Square)) return false;
    for (const auto& B:Beds)
    {
        if (B.Id==Moving) continue;
        const auto Other=FRotator(0,B.Facing,0).Vector();
        const auto D=At-B.At;
        const auto Cos=FMath::Abs(Axis.Dot(Other))+FMath::Abs(Axis.Cross(Other).Z);
        auto Over=[](FVector P,FVector N,double Width)
        {
            return FMath::Max(FMath::Abs(N.Dot(P)),FMath::Abs(N.Cross(P).Z))<Width;
        };
        if (Over(D,Axis,Half+B.Extent()*Cos) && Over(D,Other,B.Extent()+Half*Cos)) return false;
    }
    return true;
}

const FGardenBed* FFamilyFarm::Prepare(const FClearing& Field,int32 Seat)
{
    const auto& R=FFarmRules::Get();
    const auto Row=FStoryBook::Get().Task(TEXT("sow_pouch"))->Place.Point;
    const int32 Side=R.Sizes[0].Side;
    // Two tidy rows of four, one bed for each seat. If somebody has built
    // on a spot, carry on west along the field until there is room.
    for (int32 I=Seat-1;I<48;++I)
    {
        const FVector At(Row.X+150-300*(I%2)-600*(I/8),Row.Y-255+170*(I/2%4),0);
        if (!Space(Field,At,0,Side)) continue;
        auto& Bed=Beds.AddDefaulted_GetRef();
        Bed.Id=++LastId;
        Bed.Owner=Seat;
        Bed.Side=Side;
        Bed.At=At;
        People[Seat-1].FirstBed=Bed.Id;
        return &Bed;
    }
    return nullptr;
}

int32 FFamilyFarm::Record(int32 Crop) const
{
    int32 Holder=0;
    for (int32 I=0;I<People.Num();++I)
        if (People[I].Best.IsValidIndex(Crop-1) &&
            People[I].Best[Crop-1]>(Holder?People[Holder-1].Best[Crop-1]:0)) Holder=I+1;
    return Holder;
}

int32 FFamilyFarm::Room(const FPantry& Bag) const
{
    const auto& R=FFarmRules::Get();
    int32 SpaceLeft=R.BagLimit;
    for (const auto& Item:Bag.Goods)
        if (R.Index(Item.Item)) SpaceLeft-=FMath::Min(SpaceLeft,Item.Count);
    return SpaceLeft;
}

TArray<FBagItem> Garden::Gifts(const FFamilyStory& S,int32 Seat)
{
    auto Items=S.Hunt.For(Seat).Bag.Goods;
    if (S.Forge.Bag(Seat).Geodes)
    {
        auto& Gem=Items.AddDefaulted_GetRef();
        Gem.Item=TEXT("Geode");
        Gem.Count=S.Forge.Bag(Seat).Geodes;
    }
    return Items;
}

FVector Garden::Delivery(const FFamilyStory& S,int32 Seat)
{
    if (const auto* Home=S.Town.Find(Seat))
        return Home->At+FRotator(0,Home->Facing,0).RotateVector(FVector(38,108,0));
    return FFarmRules::Get().SeedTable.At();
}

// The marker is on the road, so everybody walks up to the front of the display.
FVector Garden::Stand()
{
    return FStoryBook::Get().Task(TEXT("show_harvest"))->Place.Point+FVector(0,150,0);
}

// On her first evening Hazel stays with the display she put up.
bool Garden::AtDisplay(const FFamilyStory& S)
{
    return S.Day==5 && !S.Finished && S.Done(TEXT("show_harvest"));
}

FVector Garden::Evening(const FFamilyStory& S)
{
    return AtDisplay(S)?Stand()+FVector(-128,-75,0):
        FFarmRules::Get().Fireside.At();
}

FVector Garden::Target(const FFamilyStory& S,int32 Seat,const FStoryTask& Task)
{
    if (Task.Key==TEXT("show_harvest") && S.Farm.Winner && !S.Farm.People[S.Farm.Winner-1].Harvest)
        if (const auto* Bed=S.Farm.Find(S.Farm.People[S.Farm.Winner-1].FirstBed)) return Bed->At;
    if (Task.Target==TEXT("field") && S.Farm.People.IsValidIndex(Seat-1))
        if (const auto* Bed=S.Farm.Find(S.Farm.People[Seat-1].FirstBed)) return Bed->At;
    return Task.Place.Point;
}

void FFamilyFarm::Write(const TSharedPtr<FJsonObject>& Row) const
{
    if (Started()) Row->SetObjectField(TEXT("farm"),FJsonObjectConverter::UStructToJsonObject(*this,0,CPF_Transient));
}

bool FFamilyFarm::Read(const TSharedPtr<FJsonObject>& Row)
{
    if (!Row->HasField(TEXT("farm"))) return true;
    const auto& R=FFarmRules::Get();
    const TSharedPtr<FJsonObject>* Data=nullptr;
    if (!R.Valid || !Row->TryGetObjectField(TEXT("farm"),Data)) return false;
    // Upgrade the in-memory copy only. An old farm has no cut wheat
    // and exactly eight columns of personal records.
    auto Input=(*Data).ToSharedRef();
    int32 Version=0;
    if (!Input->TryGetNumberField(TEXT("format"),Version) || (Version!=1 && Version!=2)) return false;
    if (Version==1)
    {
        if (Input->HasField(TEXT("reaped"))) return false;
        Input=MakeShared<FJsonObject>(*Input);
        Input->SetArrayField(TEXT("reaped"),{});
    }
    if (!FJsonObjectConverter::JsonObjectToUStruct(Input,this,0,CPF_Transient,true) ||
        !Started() || Winner<0 || Winner>8 || Rotation<0 || Rotation>=Garden::Mysteries ||
        LastId<0 || LastId==MAX_int32 || Day<0 || Day>MAX_int32 || FreeStart<0 ||
        Beds.Num()>R.BedLimit || (Picked.Num()!=R.Bushes.Num() &&
            Picked.Num()!=R.Bushes.Num()+FValleyGrove::Get().Berries.Num()) || Trophy<0 || Trophy>Garden::Mysteries) return false;
    if (Version==1)
    {
        for (auto& P:People)
        {
            if (P.Best.Num()!=Garden::Mysteries) return false;
            P.Best.Add(0);
        }
        Format=2;
    }
    TSet<int32> Cuts;
    for (int32 Id:Reaped)
    {
        if (!Grain::Find(Id) || Cuts.Contains(Id)) return false;
        Cuts.Add(Id);
    }
    for (int32 When:Picked) if (When<-1 || When>Day) return false;
    TSet<int32> Ids;
    for (const auto& B:Beds)
    {
        if (!B.Valid(Day) || (Version==1 && B.Crop>Garden::Mysteries) || Ids.Contains(B.Id) || B.Id>LastId) return false;
        Ids.Add(B.Id);
        if (B.Mystery && (People[B.Owner-1].FirstBed!=B.Id ||
            (B.Grown() && (!Winner || (B.Best==Garden::Prize)!=(B.Owner==Winner) ||
                B.Crop!=1+(Rotation+B.Owner-1)%Garden::Mysteries)))) return false;
    }
    for (int32 I=0;I<8;++I)
    {
        const auto& P=People[I];
        const auto* Bed=Find(P.FirstBed);
        if (P.Name.Len()>64 || P.Best.Num()!=R.Crops.Num() || P.Quality<0 || P.Quality>Garden::Prize ||
            P.FirstBed<0 || P.FirstBed>LastId || (Bed && Bed->Owner!=I+1) ||
            (!Bed && P.FirstBed && !P.Harvest) || (P.Harvest && P.Harvest!=1+(Rotation+I)%Garden::Mysteries) ||
            (P.Harvest && ((P.Quality==Garden::Prize)!=(Winner==I+1) || (Bed && Bed->Mystery))) ||
            P.Gift.Count!=int32(!P.Gift.Item.IsEmpty()) || P.Gift.Item.Len()>96 ||
            !P.Delivery.Valid() || P.Feed.Num()>8) return false;
        for (const auto& Note:P.Feed) if (Note.Len()>256) return false;
        for (int32 Grams:P.Best) if (Grams<0) return false;
        for (const auto& Item:P.Delivery.Goods) if (!R.Index(Item.Item)) return false;
    }
    for (const auto& Patch:Patches)
        if (Patch.At.ContainsNaN() || (FVillagePlan::Get().OnGround(Patch.At,R.Border)?Patch.At.Z!=0:
            (Patch.At.GetAbsMax()>91000. || FMath::Abs(Patch.At.Z-100.*Vale::Ground({Patch.At.X*.01,Patch.At.Y*.01}))>.5)) ||
            !R.Size(Patch.Side) || Patch.Owner<1 || Patch.Owner>8 || Patch.Planted<0 || Patch.Planted>Day) return false;
    if (Winner)
    {
        const auto& Grower=People[Winner-1];
        const auto* WinningBed=Find(Grower.FirstBed);
        if (!Grower.Harvest && (!WinningBed || !WinningBed->Mystery || !WinningBed->Grown())) return false;
    }
    return !Trophy || (Winner && People[Winner-1].Harvest==Trophy);
}
