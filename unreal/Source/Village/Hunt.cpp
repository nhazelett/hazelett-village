#include "Hunt.h"
#include "BladeRules.h"
#include "DeepWood.h"
#include "Loot.h"
#include "Story.h"
#include "JsonObjectConverter.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"
#include "Serialization/JsonSerializer.h"

namespace
{
using Obj=TSharedPtr<FJsonObject>;
using Seq=TArray<TSharedPtr<FJsonValue>>;
bool XYZ(const Seq* A,FVector& P,bool Meadow=false)
{
    return A && A->Num()==3 && (*A)[0]->TryGetNumber(P.X) && (*A)[1]->TryGetNumber(P.Y) &&
        (*A)[2]->TryGetNumber(P.Z) && !P.ContainsNaN() && (Meadow?(P.Z==0 && FVillagePlan::Get().OnGround(P,2980)):P.GetAbsMax()<6000);
}
bool Point(const Obj& Row,const TCHAR* Key,FVector& P)
{
    const Seq* A=nullptr;
    return Row->TryGetArrayField(Key,A) && XYZ(A,P);
}
bool Path(const Obj& Row,const TCHAR* Key,TArray<FVector>& Out,bool Meadow=false)
{
    const Seq* A=nullptr;
    if (!Row->TryGetArrayField(Key,A) || A->Num()<2 || A->Num()>32) return false;
    for (const auto& V:*A)
    {
        const Seq* Coords=nullptr;
        if (!V->TryGetArray(Coords) || !XYZ(Coords,Out.AddDefaulted_GetRef(),Meadow)) return false;
    }
    return true;
}
bool Word(const Obj& Row,const TCHAR* Key,FString& Out)
{
    return Row->TryGetStringField(Key,Out) && !Out.IsEmpty() && Out.Len()<=96;
}
template<class T>
bool Number(const Obj& Row,const TCHAR* Key,T& Out,double Max=10000)
{
    return Row->TryGetNumberField(Key,Out) && Out>0 && Out<=Max;
}
}

const FHuntRules& FHuntRules::Get()
{
    static const FHuntRules Data=[](){
        FHuntRules Value;
        Value.Valid=Value.Load();
        return Value;
    }();
    return Data;
}

const FWildKind* FHuntRules::Kind(const FString& Id) const
{
    return Kinds.FindByPredicate([&](const auto& K){ return K.Id==Id; });
}

bool FHuntRules::Load()
{
    FString Source;
    Obj Root;
    const Obj *T=nullptr,*R=nullptr,*B=nullptr,*W=nullptr;
    const Seq* List=nullptr;
    const Obj* Contest=nullptr;
    TArray<FString> Friends;
    int32 Format=0;
    if (!FFileHelper::LoadFileToString(Source,*(FPaths::ProjectDir()/TEXT("World/hunt.json"))) ||
        !FJsonSerializer::Deserialize(TJsonReaderFactory<>::Create(Source),Root) || !Root ||
        !Root->TryGetNumberField(TEXT("format"),Format) || Format!=1 ||
        !Number(Root,TEXT("roll_protection_s"),RollProtection,BladeRules::RollCooldown) ||
        RollProtection<BladeRules::PerfectRoll ||
        !Number(Root,TEXT("procession_s"),Procession,60) || !Path(Root,TEXT("walk_home_cm"),WalkHome,true) ||
        !Word(Root,TEXT("welcome"),Welcome) || !Root->TryGetStringArrayField(TEXT("friends"),Friends) ||
        !Root->TryGetObjectField(TEXT("teaching"),T) || !Root->TryGetObjectField(TEXT("range"),R) ||
        !Root->TryGetObjectField(TEXT("bow"),B) || !Root->TryGetObjectField(TEXT("wildlife"),W) ||
        !Root->TryGetObjectField(TEXT("challenge"),Contest) ||
        !Root->TryGetStringArrayField(TEXT("sword_names"),SwordNames) || SwordNames.IsEmpty() || SwordNames.Num()>36 ||
        !Root->TryGetArrayField(TEXT("species"),List) || List->Num()>32) return false;
    if (!Number(*T,TEXT("hits"),Hits,8) || !Number(*T,TEXT("radius_cm"),Radius,800) ||
        !Number(*T,TEXT("reach_cm"),Reach,Radius) || !Number(*T,TEXT("turn_s"),Turn,5) ||
        !Number(*T,TEXT("impact_s"),Impact,Turn) || !Number(*T,TEXT("clipped_stamina"),ClipCost,50) ||
        !Number(*R,TEXT("on_s"),Dwell,15) || !Number(*R,TEXT("rise_s"),Rise,Dwell*.45) ||
        !Number(*R,TEXT("slide_cm"),Slide) || !Number(*R,TEXT("target_cm"),Ring) ||
        !Path(*R,TEXT("marks_cm"),Marks) || !Point(Root,TEXT("lesson_bolt_cm"),RunTo) ||
        !Path(Root,TEXT("prints_cm"),Prints) || !Number(*B,TEXT("interval_s"),Reload,5) ||
        !Number(*B,TEXT("range_cm"),Range,6000) || !Number(*B,TEXT("assist_cm"),Aim,100) ||
        !Number(*B,TEXT("shoulder_cm"),Shoulder,110) || !Number(*B,TEXT("flight_cm_s"),Speed) ||
        !Number(*W,TEXT("spook_cm"),Spook) || !Number(*W,TEXT("approach_cos"),Cone,1) ||
        !Number(*W,TEXT("flight_cm_s"),Flee) || !Number(*W,TEXT("calm_s"),Return,60) ||
        !Number(*W,TEXT("respawn_s"),Rest,86400) || !Number(*W,TEXT("print_s"),Fade,90) ||
        !Number(*W,TEXT("fine"),Fine,1) || !Number(*W,TEXT("fine_bonus"),Bonus,1-Fine) ||
        !Number(*W,TEXT("special"),Rare,1) || !Number(*W,TEXT("reveal_at"),Reveal,100)) return false;
    for (const auto& Name:SwordNames) if (Name.IsEmpty() || !FHunt::CleanName(Name)) return false;
    auto& D=Trial;
    if (!Word(*Contest,TEXT("id"),D.Id) || !Word(*Contest,TEXT("name"),D.Name) || !Word(*Contest,TEXT("host"),D.Host) ||
        !Number(*Contest,TEXT("seconds"),D.Seconds,180) || !Number(*Contest,TEXT("rounds"),D.Rounds,20) ||
        !Number(*Contest,TEXT("hit"),D.Hit) || !Number(*Contest,TEXT("time_bonus"),D.TimeBonus)) return false;
    for (const auto& Value:*List)
    {
        const Obj* Row=nullptr;
        FWildKind K;
        if (!Value->TryGetObject(Row) || !Word(*Row,TEXT("id"),K.Id) || Kind(K.Id) || K.Id==TEXT("lesson") ||
            !Word(*Row,TEXT("name"),K.Name) || !Word(*Row,TEXT("place"),K.Place) ||
            !Number(*Row,TEXT("size_cm"),K.Height,500) || !Point(*Row,TEXT("at_cm"),K.Nest) ||
            !Point(*Row,TEXT("bolt_cm"),K.Bolt) || !(*Row)->TryGetNumberField(TEXT("shots"),K.Shots) ||
            K.Shots<0 || K.Shots>4 || (K.Shots==0)!=Friends.Contains(K.Id) ||
            (K.Shots && (!Word(*Row,TEXT("meat"),K.Meat) || !Word(*Row,TEXT("plain"),K.Plain) ||
                !Word(*Row,TEXT("special"),K.Special)))) return false;
        K.Wood=K.Place==TEXT("Whisperwood");
        if (K.Wood) { K.Nest.X+=TrailRules::Offset; K.Bolt.X+=TrailRules::Offset; }
        Kinds.Add(MoveTemp(K));
    }
    return FLootRules::Get().Valid && Kind(TEXT("hare")) && Kind(TEXT("hare"))->Shots==1 && Kind(TEXT("owl")) && !Kind(TEXT("owl"))->Shots;
}

FVector FHuntRules::Post() { return FStoryBook::Get().Task(TEXT("spin_post"))->Place.Point; }
FVector FHuntRules::Wren() { return FStoryBook::Get().Task(TEXT("take_bow"))->Place.Point; }

void FPantry::Store(const FString& Item,int32 Amount,bool Fine,const FString& Maker,const FString& Origin,int32 Mark)
{
    if (Amount<=0) return;
    for (auto& Stack:Goods)
        if (Stack.Item==Item && Stack.Fine==Fine && Stack.Maker==Maker && Stack.Origin==Origin && Stack.Mark==Mark)
        {
            Stack.Count+=FMath::Min(MAX_int32-Stack.Count,Amount);
            return;
        }
    auto& New=Goods.AddDefaulted_GetRef();
    New.Item=Item;
    New.Count=Amount;
    New.Fine=Fine;
    New.Maker=Maker;
    New.Origin=Origin;
    New.Mark=Mark;
}

int32 FPantry::Count(const FString& Item) const
{
    int32 N=0;
    for (const auto& S:Goods) if (S.Item==Item) N+=FMath::Min(MAX_int32-N,S.Count);
    return N;
}

bool FPantry::Valid() const
{
    for (const auto& S:Goods)
        if (S.Count<1 || S.Item.IsEmpty() || S.Item.Len()>96 || S.Maker.Len()>64 ||
            S.Origin.Len()>96 || S.Mark<0 || S.Mark>8) return false;
    return true;
}

TArray<FBagItem> FArcher::Carried() const
{
    // The journal lists the end of the list first.
    auto All=Bag.Goods;
    for (auto Item:Pouch.Goods)
    {
        Item.Item=FLootRules::Get().Name(Item.Item);
        All.Add(MoveTemp(Item));
    }
    return All;
}

int32 FArcher::Target(double Now,FVector& At,float& Lift) const
{
    const auto& R=FHuntRules::Get();
    const double Elapsed=Now-Start;
    if (!Contest || Elapsed<0 || Elapsed>=R.Trial.Seconds) return -1;
    const int32 Index=FMath::FloorToInt(Elapsed/R.Dwell);
    if (Index==LastTarget) return -1;
    const double Time=Elapsed-R.Dwell*Index;
    Lift=FMath::SmoothStep(0.,R.Rise,FMath::Min(Time,R.Dwell-Time));
    At=R.Marks[Index%R.Marks.Num()];
    At.X+=R.Slide*FMath::Sin(Time*2*PI/R.Dwell);
    At.Z-=(1.-Lift)*(At.Z+R.Ring);
    return Index;
}

const FWildKind& FWildlife::Kind() const
{
    return *FHuntRules::Get().Kind(Lesson()?TEXT("hare"):Id);
}

FVector FWildlife::Home() const
{
    return Lesson()?FStoryBook::Get().Task(TEXT("watch_hare"))->Place.Point:Kind().Nest;
}

FVector FWildlife::Escape() const
{
    return Lesson()?FHuntRules::Get().RunTo:Kind().Bolt;
}

FVector FWildlife::At(double Now) const
{
    const auto A=Home(),B=Escape();
    const auto Phase=FMath::Clamp((Now-Changed)*FHuntRules::Get().Flee/FMath::Max(1.,FVector::Dist(A,B)),0.,1.);
    return FMath::Lerp(A,B,Away?Phase:1.-Phase);
}

void FWildlife::Spawn(double LevelBonus)
{
    const auto& Rules=FHuntRules::Get();
    Away=Gone=false;
    Spooked=Changed=-100;
    Wounds=Studied=0;
    Mark=FMath::RandRange(1,8);
    Fine=Kind().Shots && !Lesson() && FMath::FRand()<Rules.Fine+Rules.Bonus*LevelBonus;
    Remaining=Reset=0;
}

void FHunt::Begin()
{
    if (!Players.IsEmpty()) return;
    Players.SetNum(8);
    for (const auto& K:FHuntRules::Get().Kinds)
    {
        auto& A=Animals.AddDefaulted_GetRef();
        A.Id=K.Id;
        A.Spawn(0);
    }
    auto& Lesson=Animals.AddDefaulted_GetRef();
    Lesson.Id=TEXT("lesson");
    Lesson.Spawn(0);
}

const FArcher& FHunt::For(int32 Seat) const
{
    static const FArcher Empty;
    return Players.IsValidIndex(Seat-1)?Players[Seat-1]:Empty;
}

FWildlife* FHunt::Find(const FString& Id)
{
    return Animals.FindByPredicate([&](const auto& A){ return A.Id==Id; });
}

bool FHunt::Visible(const FWildlife& A,const FFamilyStory& Story) const
{
    if (A.Gone) return false;
    if (A.Lesson()) return Story.Done(TEXT("feather_map"));
    return Story.Done(TEXT("watch_hare")) || Story.Day>4;
}

// The closest animal roughly in the middle of the view.
const FWildlife* FHunt::Ahead(const FVector& From,float Yaw,bool Wood,const FFamilyStory& Story,const FString& Skip) const
{
    const FWildlife* Best=nullptr;
    double Score=LockOn;
    for (const auto& Animal:Animals)
    {
        if (!Visible(Animal,Story) || Animal.Kind().Wood!=Wood || Animal.Id==Skip) continue;
        const FVector To=Animal.At(Now)-From;
        const double Range=To.Size2D(),Turn=FMath::Abs(FRotator::NormalizeAxis(To.Rotation().Yaw-Yaw));
        // A hare two steps to the side still beats a stag dead ahead at the tree line.
        if (Range>LockOn || (Turn>55 && Range>260)) continue;
        const double Rank=Range*(1.+Turn/70.);
        if (!Best || Rank<Score) { Best=&Animal; Score=Rank; }
    }
    return Best;
}

bool FHunt::CleanName(const FString& Name)
{
    if (Name.Len()>24 || Name.TrimStartAndEnd()!=Name) return false;
    for (TCHAR C:Name)
        if (!FChar::IsAlnum(C) && C!=' ' && C!='-' && C!='\'') return false;
    return true;
}

void FHunt::Write(const Obj& Row) const
{
    if (Players.IsEmpty()) return;
    FHunt Copy=*this;
    for (auto& A:Copy.Animals)
        A.Remaining=FMath::Max(0.,A.Reset-Now);
    Row->SetObjectField(TEXT("hunt"),FJsonObjectConverter::UStructToJsonObject(Copy,0,CPF_Transient));
}

// Saves from before December 21, 2026 hold a medal beside each best score.
// Saves from before December 22, 2026 have no sword level, and ones from before
// December 23 have no pouch, vest or found patterns. Goods already at the stockpile stay there.
static void DropMedals(const Obj& Data)
{
    const TArray<TSharedPtr<FJsonValue>>* List=nullptr;
    if (!Data->TryGetArrayField(TEXT("players"),List)) return;
    for (const auto& Value:*List)
    {
        const Obj* Archer=nullptr;
        if (!Value->TryGetObject(Archer)) continue;
        if (!(*Archer)->HasField(TEXT("edge"))) (*Archer)->SetNumberField(TEXT("edge"),0);
        if (!(*Archer)->HasField(TEXT("pouch")))
        {
            auto Empty=MakeShared<FJsonObject>();
            Empty->SetArrayField(TEXT("goods"),TArray<TSharedPtr<FJsonValue>>());
            (*Archer)->SetObjectField(TEXT("pouch"),Empty);
        }
        if (!(*Archer)->HasField(TEXT("vest"))) (*Archer)->SetNumberField(TEXT("vest"),0);
        if (!(*Archer)->HasField(TEXT("patterns"))) (*Archer)->SetArrayField(TEXT("patterns"),TArray<TSharedPtr<FJsonValue>>());
        if (!(*Archer)->HasField(TEXT("luck"))) (*Archer)->SetArrayField(TEXT("luck"),TArray<TSharedPtr<FJsonValue>>());
        for (const TCHAR* Name:{TEXT("post"),TEXT("mark")})
        {
            const Obj* Best=nullptr;
            if ((*Archer)->TryGetObjectField(Name,Best)) (*Best)->RemoveField(TEXT("medal"));
        }
    }
}

bool FHunt::Read(const Obj& Row)
{
    if (!Row->HasField(TEXT("hunt"))) return true;
    const auto& R=FHuntRules::Get();
    const Obj* Value=nullptr;
    if (!R.Valid || !Row->TryGetObjectField(TEXT("hunt"),Value)) return false;
    DropMedals(*Value);
    if (!FJsonObjectConverter::JsonObjectToUStruct((*Value).ToSharedRef(),this,0,CPF_Transient,true) ||
        Players.Num()!=8 || Perch<0 || Perch>8 || !Stock.Valid()) return false;
    const auto& Loot=FLootRules::Get();
    Loot.Rename(Stock);
    for (auto& P:Players)
    {
        Loot.Rename(P.Bag);
        if (!P.Pouch.Valid() || P.Luck.Num()>256) return false;
        for (const auto& L:P.Luck) if (L.Roll.IsEmpty() || L.Roll.Len()>128 || L.Misses<0) return false;
        if (!CleanName(P.Sword) || P.Owner.Len()>64 || (P.Owner.IsEmpty() && (P.Bow || !P.Sword.IsEmpty())) ||
            P.Edge<0 || P.Edge>=DeepWood::TopGear || P.Vest<0 || P.Vest>=DeepWood::TopGear ||
            (P.Owner.IsEmpty() && (P.Edge || P.Vest || P.Patterns.Num())) || P.Patterns.Num()>250 ||
            TSet<FString>(P.Patterns).Num()!=P.Patterns.Num() ||
            !P.Bag.Valid() || P.Hits<0 || P.Hits>R.Hits || P.Post.Score<0 || P.Mark.Score<0) return false;
    }
    TSet<FString> Seen;
    for (const auto& A:Animals)
    {
        const auto* K=R.Kind(A.Lesson()?TEXT("hare"):A.Id);
        if (!K || Seen.Contains(A.Id) || A.Finder.Len()>64 || A.Taken<0 || A.Studied<0 || A.Studied>255 ||
            A.Mark<1 || A.Mark>8 || A.Wounds<0 || (A.Wounds>0 && A.Wounds>=K->Shots) ||
            ((A.Lesson() || !K->Shots) && (A.Taken || A.Wounds || A.Gone || A.Fine)) ||
            !(A.Remaining>=0 && A.Remaining<=86400)) return false;
        Seen.Add(A.Id);
    }
    return Seen.Num()==R.Kinds.Num()+1 && Seen.Contains(TEXT("lesson"));
}

void FHunt::Resume(double Clock)
{
    Now=Clock;
    for (auto& A:Animals)
    {
        A.Reset=Clock+A.Remaining;
        if (A.Away) A.Changed=Clock-FHuntRules::Get().Return+FMath::Min(A.Remaining,FHuntRules::Get().Return);
    }
}
