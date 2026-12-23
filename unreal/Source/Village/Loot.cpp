#include "Loot.h"
#include "Building.h"
#include "DeepWood.h"
#include "Hunt.h"
#include "LootDice.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"
#include "Serialization/JsonSerializer.h"

namespace
{
using Obj=TSharedPtr<FJsonObject>;
using Seq=TArray<TSharedPtr<FJsonValue>>;

bool Open(const TCHAR* File,Obj& Root)
{
    FString Text;
    int32 Format=0;
    return FFileHelper::LoadFileToString(Text,*(FPaths::ProjectDir()/TEXT("World")/File)) &&
        FJsonSerializer::Deserialize(TJsonReaderFactory<>::Create(Text),Root) && Root &&
        Root->TryGetNumberField(TEXT("format"),Format) && Format==1;
}

bool Word(const Obj& Row,const TCHAR* Key,FString& Out)
{
    return Row->TryGetStringField(Key,Out) && !Out.IsEmpty() && Out.Len()<=96;
}

// A missing number keeps its default. One that is there has to make sense.
bool Whole(const Obj& Row,const TCHAR* Key,int32& Out,int32 Low,int32 High)
{
    if (!Row->HasField(Key)) return Out>=Low;
    double N=0;
    if (!Row->TryGetNumberField(Key,N) || !(N>=Low && N<=High) || N!=FMath::FloorToDouble(N)) return false;
    Out=int32(N);
    return true;
}
}

const FLootRules& FLootRules::Get()
{
    static const FLootRules Rules=[]{
        FLootRules R;
        R.Valid=R.Load();
        return R;
    }();
    return Rules;
}

bool FLootRules::Load()
{
    Obj Root;
    const Seq* List=nullptr;
    if (!Open(TEXT("items.json"),Root) || !Root->TryGetArrayField(TEXT("items"),List)) return false;
    TSet<FString> Names;
    for (const auto& Value:*List)
    {
        const Obj* Row=nullptr;
        FLootItem Item;
        if (!Value->TryGetObject(Row) || !Word(*Row,TEXT("id"),Item.Id) || Find(Item.Id) ||
            !Word(*Row,TEXT("name"),Item.Name) || !Word(*Row,TEXT("kind"),Item.Kind)) return false;
        (*Row)->TryGetStringArrayField(TEXT("old_names"),Item.OldNames);
        TArray<FString> All=Item.OldNames;
        All.Add(Item.Name);
        for (const auto& Label:All)
        {
            bool Taken=false;
            Names.Add(Label,&Taken);
            if (Taken || Label.IsEmpty()) return false;
        }
        Items.Add(MoveTemp(Item));
    }
    if (!Open(TEXT("drops.json"),Root) || !Root->TryGetArrayField(TEXT("tables"),List)) return false;
    for (const auto& Value:*List)
    {
        const Obj* Row=nullptr;
        const Seq *Always=nullptr,*Rolls=nullptr;
        FLootTable T;
        if (!Value->TryGetObject(Row) || !Word(*Row,TEXT("creature"),T.Creature) || Table(T.Creature) ||
            !(*Row)->TryGetArrayField(TEXT("always"),Always) || Always->IsEmpty() ||
            !(*Row)->TryGetArrayField(TEXT("rolls"),Rolls)) return false;
        for (const auto& Entry:*Always)
        {
            const Obj* G=nullptr;
            FLootGoods Goods;
            if (!Entry->TryGetObject(G) || !Word(*G,TEXT("item"),Goods.Item) || !Find(Goods.Item) ||
                !Whole(*G,TEXT("count"),Goods.Count,1,99) || !Whole(*G,TEXT("one_more_every"),Goods.Every,0,150)) return false;
            T.Always.Add(MoveTemp(Goods));
        }
        for (const auto& Entry:*Rolls)
        {
            const Obj* G=nullptr;
            FLootRoll R;
            if (!Entry->TryGetObject(G) || !Word(*G,TEXT("item"),R.Item) || !Find(R.Item) || Find(R.Item)->Shared() ||
                T.Rolls.ContainsByPredicate([&](const auto& Other){ return Other.Item==R.Item; }) ||
                !Whole(*G,TEXT("count"),R.Count,1,99) || !Whole(*G,TEXT("sure_by"),R.SureBy,1,1000) ||
                !(*G)->TryGetNumberField(TEXT("chance"),R.Chance) || !(R.Chance>=0 && R.Chance<=1)) return false;
            (*G)->TryGetNumberField(TEXT("chance_per_level"),R.PerLevel);
            (*G)->TryGetBoolField(TEXT("first_is_sure"),R.First);
            if (!(R.PerLevel>=0 && R.PerLevel<=1) || !(R.Chance+R.PerLevel>0)) return false;
            T.Rolls.Add(MoveTemp(R));
        }
        const Obj* Page=nullptr;
        if ((*Row)->TryGetObjectField(TEXT("pattern"),Page))
        {
            auto& R=T.Pattern;
            if (!Word(*Page,TEXT("spare"),R.Item) || !Find(R.Item) || Find(R.Item)->Shared() ||
                !Whole(*Page,TEXT("count"),R.Count,1,99) || !Whole(*Page,TEXT("sure_by"),R.SureBy,1,1000) ||
                !(*Page)->TryGetNumberField(TEXT("chance"),R.Chance) || !(R.Chance>0 && R.Chance<=1)) return false;
        }
        Tables.Add(MoveTemp(T));
    }
    return Table(TEXT("thornling")) && Table(TEXT("wisp")) && Table(TEXT("mossback")) && Table(TEXT("old_stump"));
}

const FLootItem* FLootRules::Find(const FString& Id) const
{
    return Items.FindByPredicate([&](const auto& I){ return I.Id==Id; });
}

const FLootTable* FLootRules::Table(const FString& Creature) const
{
    return Tables.FindByPredicate([&](const auto& T){ return T.Creature==Creature; });
}

FString FLootRules::Name(const FString& Id) const
{
    const auto* Item=Find(Id);
    return Item?Item->Name:Id;
}

void FLootRules::Rename(FPantry& Goods) const
{
    for (auto& Stack:Goods.Goods)
        if (const auto* Item=Items.FindByPredicate([&](const auto& I){ return I.OldNames.Contains(Stack.Item); }))
            Stack.Item=Item->Name;
}

TArray<TPair<FString,int32>> FLootRules::Drops(const FLootTable& T,int32 Level,int32 Seed,int32 Creature,
    int32 Seat,FArcher& Player) const
{
    TArray<TPair<FString,int32>> Out;
    auto Add=[&](const FString& Id,int32 Count)
    {
        for (auto& Row:Out) if (Row.Key==Id) { Row.Value+=Count; return; }
        Out.Emplace(Id,Count);
    };
    for (const auto& G:T.Always)
        if (!Find(G.Item)->Shared()) Add(G.Item,G.Count+(G.Every?Level/G.Every:0));
    for (const auto& R:T.Rolls)
    {
        // The same item can come from two creatures, each with its own odds.
        const FString Key=T.Creature+TEXT("/")+R.Item;
        auto* Luck=Player.Luck.FindByPredicate([&](const auto& L){ return L.Roll==Key; });
        const bool Fresh=!Luck;
        if (Fresh)
        {
            Luck=&Player.Luck.AddDefaulted_GetRef();
            Luck->Roll=Key;
        }
        const double Roll=LootDice::Roll(Seed,Creature,Seat,LootDice::Name(*Key));
        if ((Fresh && R.First) || LootDice::Lands(Roll,R.Chance+R.PerLevel*Level,Luck->Misses,R.SureBy))
        {
            Luck->Misses=0;
            Add(R.Item,R.Count);
        }
        else ++Luck->Misses;
    }
    return Out;
}

FString FLootRules::Pattern(const FLootTable& T,int32 Seed,int32 Creature,int32 Seat,FArcher& Player,
    TArray<TPair<FString,int32>>& Goods) const
{
    const auto& R=T.Pattern;
    if (!R.SureBy) return {};
    const FString Key=T.Creature+TEXT("/pattern");
    auto* Luck=Player.Luck.FindByPredicate([&](const auto& L){ return L.Roll==Key; });
    if (!Luck)
    {
        Luck=&Player.Luck.AddDefaulted_GetRef();
        Luck->Roll=Key;
    }
    if (!LootDice::Lands(LootDice::Roll(Seed,Creature,Seat,LootDice::Name(*Key)),R.Chance,Luck->Misses,R.SureBy))
    {
        ++Luck->Misses;
        return {};
    }
    Luck->Misses=0;
    TArray<FString> New;
    for (const auto& P:FBuildKit::Get().Patterns)
        if (P.Found==T.Creature && !Player.Patterns.Contains(P.Id)) New.Add(P.Id);
    if (New.IsEmpty())
    {
        for (auto& Row:Goods) if (Row.Key==R.Item) { Row.Value+=R.Count; return {}; }
        Goods.Emplace(R.Item,R.Count);
        return {};
    }
    const double Which=LootDice::Roll(Seed,Creature,Seat,LootDice::Name(*(Key+TEXT("/which"))));
    return Player.Patterns.Add_GetRef(New[FMath::Min(int32(Which*New.Num()),New.Num()-1)]);
}
