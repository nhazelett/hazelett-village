#include "Forge.h"
#include "Story.h"
#include "VillageSkills.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"
#include "Serialization/JsonSerializer.h"

namespace
{
using Obj=TSharedPtr<FJsonObject>;
using Seq=TArray<TSharedPtr<FJsonValue>>;

bool Count(const Obj& Row,const TCHAR* Key,int32& Out,int32 Max=MAX_int32)
{
    double Value;
    if (!Row->TryGetNumberField(Key,Value) || !(Value>=0 && Value<=Max && Value==int32(Value))) return false;
    Out=int32(Value);
    return true;
}

bool Vector3(const Seq& A,FVector& P)
{
    return A.Num()==3 && A[0]->TryGetNumber(P.X) && A[1]->TryGetNumber(P.Y) && A[2]->TryGetNumber(P.Z) &&
        !P.ContainsNaN() && P.GetAbsMax()<100000;
}
}

const FForgeRules& FForgeRules::Get()
{
    static const FForgeRules Rules=[]{
        FForgeRules R;
        R.Valid=R.Load();
        return R;
    }();
    return Rules;
}

bool FForgeRules::Load()
{
    FString Text;
    Obj Row;
    const Obj *Stone=nullptr,*Cat=nullptr,*Grade=nullptr;
    const Seq *At=nullptr,*Places=nullptr,*Heads=nullptr;
    int32 Format=0;
    if (!FFileHelper::LoadFileToString(Text,*(FPaths::ProjectDir()/TEXT("World/forge.json"))) ||
        !FJsonSerializer::Deserialize(TJsonReaderFactory<>::Create(Text),Row) || !Row ||
        !Count(Row,TEXT("format"),Format) || Format!=1 ||
        !Row->TryGetStringArrayField(TEXT("outcrop"),Outcrop) || Outcrop.IsEmpty() ||
        !Count(Row,TEXT("ore"),Iron,1000) || !Iron ||
        !Row->TryGetNumberField(TEXT("regrow_seconds"),Regrow) || !(Regrow>0 && Regrow<=86400) ||
        !Row->TryGetObjectField(TEXT("geode"),Stone) || !Count(*Stone,TEXT("guaranteed_by"),Guarantee,1000) || !Guarantee ||
        !(*Stone)->TryGetNumberField(TEXT("chance"),Chance) || !(*Stone)->TryGetNumberField(TEXT("bonus"),Bonus) ||
        !(Chance>0 && Bonus>=0 && Chance+Bonus<=1) ||
        !Row->TryGetObjectField(TEXT("quality"),Grade) ||
        !(*Grade)->TryGetNumberField(TEXT("fine"),Fine) || !(*Grade)->TryGetNumberField(TEXT("masterwork"),Master) ||
        !(*Grade)->TryGetNumberField(TEXT("fine_bonus"),FineBonus) || !(*Grade)->TryGetNumberField(TEXT("masterwork_bonus"),MasterBonus) ||
        !(Fine>0 && Master>0 && FineBonus>0 && MasterBonus>0 && Fine+Master+FineBonus+MasterBonus<=1) ||
        !Row->TryGetArrayField(TEXT("stage_cm"),At) || !Vector3(*At,Stage) ||
        !Row->TryGetNumberField(TEXT("stage_yaw"),Facing) || !Row->TryGetStringField(TEXT("trio"),Trio) ||
        !Row->TryGetArrayField(TEXT("smith_local_cm"),At) || !Vector3(*At,Smith) ||
        !Row->TryGetObjectField(TEXT("soot"),Cat) || !(*Cat)->TryGetStringField(TEXT("pet"),Pet) ||
        !(*Cat)->TryGetNumberField(TEXT("reach_cm"),Reach) || !(Reach>0 && Reach<=500) ||
        !(*Cat)->TryGetArrayField(TEXT("stones_local_cm"),Places) || Places->Num()!=5 ||
        !Row->TryGetArrayField(TEXT("recipes"),Heads) || Heads->Num()!=2) return false;
    for (const auto& Place:*Places)
        if (!Place->TryGetArray(At) || !Vector3(*At,Stones.AddDefaulted_GetRef())) return false;
    for (const auto& Head:*Heads)
    {
        const Obj* Item=nullptr;
        FHeadRecipe R;
        const FSkillDefinition* Skill=nullptr;
        if (!Head->TryGetObject(Item) || !(*Item)->TryGetStringField(TEXT("id"),R.Id) ||
            R.Id!=(Recipes.IsEmpty()?TEXT("iron_axe"):TEXT("iron_pick")) ||
            !(*Item)->TryGetStringField(TEXT("name"),R.Name) || R.Name.IsEmpty() ||
            !(*Item)->TryGetStringField(TEXT("unlock"),R.Unlock) || !FSkillBook::Get().Unlock(R.Unlock,Skill) ||
            Skill->Id!=TEXT("smithing") || !Count(*Item,TEXT("iron"),R.Iron,1000) || !R.Iron ||
            !Count(*Item,TEXT("hammer_ms"),R.Millis,6000) || !R.Millis ||
            !(*Item)->TryGetStringArrayField(TEXT("opens"),R.Opens) || R.Opens.IsEmpty()) return false;
        Recipes.Add(MoveTemp(R));
    }
    return true;
}

const FIronHead* FSmithBag::Tool(const FString& Id) const
{
    return Tools.FindByPredicate([&](const auto& T){return T.Id==Id;});
}

const FHeadRecipe* FSmithBag::Recipe() const
{
    const auto& R=FForgeRules::Get().Recipes;
    return R.IsValidIndex(Choice-1)?&R[Choice-1]:nullptr;
}

FSmithBag& FForgeState::Open(int32 Seat)
{
    if (Bags.IsEmpty()) Bags.SetNum(8);
    return Bags[Seat-1];
}

const FSmithBag& FForgeState::Bag(int32 Seat) const
{
    static const FSmithBag Empty;
    return Bags.IsValidIndex(Seat-1)?Bags[Seat-1]:Empty;
}

void FForgeState::Write(const Obj& Row) const
{
    if (Bags.IsEmpty()) return;
    Seq Players;
    for (const auto& B:Bags)
    {
        Obj P=MakeShared<FJsonObject>();
        P->SetNumberField(TEXT("geodes"),B.Geodes);
        P->SetNumberField(TEXT("missed"),B.Missed);
        P->SetNumberField(TEXT("choice"),B.Choice);
        P->SetNumberField(TEXT("work_ms"),B.Work);
        Seq Items;
        for (const auto& T:B.Tools)
        {
            Obj Item=MakeShared<FJsonObject>();
            Item->SetStringField(TEXT("id"),T.Id);
            Item->SetStringField(TEXT("maker"),T.Maker);
            Item->SetStringField(TEXT("quality"),T.Quality);
            Items.Add(MakeShared<FJsonValueObject>(Item));
        }
        P->SetArrayField(TEXT("heads"),Items);
        Players.Add(MakeShared<FJsonValueObject>(P));
    }
    Row->SetArrayField(TEXT("smiths"),Players);
}

bool FForgeState::Read(const Obj& Row)
{
    if (!Row->HasField(TEXT("smiths"))) return true;
    const auto& Rules=FForgeRules::Get();
    const Seq* Players=nullptr;
    if (!Rules.Valid || !Row->TryGetArrayField(TEXT("smiths"),Players) || Players->Num()!=8) return false;
    for (const auto& Player:*Players)
    {
        const Obj* P=nullptr;
        const Seq* Items=nullptr;
        auto& B=Bags.AddDefaulted_GetRef();
        if (!Player->TryGetObject(P) || !Count(*P,TEXT("geodes"),B.Geodes) ||
            !Count(*P,TEXT("missed"),B.Missed,1000) || !Count(*P,TEXT("choice"),B.Choice,Rules.Recipes.Num()) ||
            !Count(*P,TEXT("work_ms"),B.Work,6000) || !(*P)->TryGetArrayField(TEXT("heads"),Items) ||
            Items->Num()>Rules.Recipes.Num()) return false;
        for (const auto& Value:*Items)
        {
            const Obj* Item=nullptr;
            FIronHead T;
            if (!Value->TryGetObject(Item) || !(*Item)->TryGetStringField(TEXT("id"),T.Id) || B.Tool(T.Id) ||
                !Rules.Recipes.ContainsByPredicate([&](const auto& R){return R.Id==T.Id;}) ||
                !(*Item)->TryGetStringField(TEXT("maker"),T.Maker) || T.Maker.IsEmpty() || T.Maker.Len()>64 ||
                !(*Item)->TryGetStringField(TEXT("quality"),T.Quality) ||
                (T.Quality!=TEXT("Normal") && T.Quality!=TEXT("Fine") && T.Quality!=TEXT("Masterwork"))) return false;
            B.Tools.Add(MoveTemp(T));
        }
        if (B.Choice ? B.Tool(B.Recipe()->Id)!=nullptr || B.Work>=B.Recipe()->Millis : B.Work!=0) return false;
    }
    return true;
}

bool FFamilyStory::HasForge() const
{
    return Day>=3 && Campaign() && FForgeRules::Get().Valid && Sites.Find(TEXT("forge"));
}

FVector FFamilyStory::Soot() const
{
    const auto& Lot=*Sites.Find(TEXT("forge"));
    const auto& Offset=FForgeRules::Get().Stones[Lot.Quarters];
    return Lot.Plot().Local(Offset.X,Offset.Y,Offset.Z);
}

bool FFamilyStory::CanPetSoot(const FVector& P) const
{
    return HasForge() && FVector::Dist2D(P,Soot())<=FForgeRules::Get().Reach;
}

FString FFamilyStory::ToolGate(const FString& Id,int32 Seat) const
{
    if (Campaign() && FForgeRules::Get().Valid)
        for (const auto& R:FForgeRules::Get().Recipes)
            if (R.Opens.Contains(Id) && !Forge.Bag(Seat).Tool(R.Id)) return TEXT("Tier 2   /   Needs ")+R.Name;
    return {};
}
