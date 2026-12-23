#pragma once
#include "CoreMinimal.h"

struct FArcher;
struct FPantry;

// One thing a player can find. Id never changes. Name is what players read.
struct FLootItem
{
    FString Id, Name, Kind;
    TArray<FString> OldNames;
    // Plain goods are shared at the stockpile. The rest belongs to a player.
    bool Shared() const { return Kind==TEXT("plain_goods"); }
};

struct FLootRoll
{
    FString Item;
    int32 Count=0, SureBy=0;
    double Chance=0, PerLevel=0;
    // The first one a player ever tries for is certain.
    bool First=false;
};

struct FLootGoods
{
    FString Item;
    int32 Count=0;
    // One more for every so many levels of the trip. Zero never adds any.
    int32 Every=0;
};

struct FLootTable
{
    FString Creature;
    TArray<FLootGoods> Always;
    TArray<FLootRoll> Rolls;
    // A building pattern the player does not know yet. When they know them
    // all, the same roll pays the spare goods.
    FLootRoll Pattern;
};

// World/items.json and World/drops.json. See docs/loot.md.
struct FLootRules
{
    static const FLootRules& Get();
    bool Valid=false;
    TArray<FLootItem> Items;
    TArray<FLootTable> Tables;
    const FLootItem* Find(const FString& Id) const;
    const FLootTable* Table(const FString& Creature) const;
    FString Name(const FString& Id) const;
    // Bags and the stockpile hold names. An item renamed since the save was
    // written is found by its old name.
    void Rename(FPantry& Goods) const;
    // Everything one player gets from one creature. Moves their promises along.
    TArray<TPair<FString,int32>> Drops(const FLootTable& Table,int32 Level,int32 Seed,int32 Creature,
        int32 Seat,FArcher& Player) const;
    // The pattern this creature taught one player, or nothing. Adds the spare
    // goods to the list when there is nothing left to learn.
    FString Pattern(const FLootTable& Table,int32 Seed,int32 Creature,int32 Seat,FArcher& Player,
        TArray<TPair<FString,int32>>& Goods) const;
private:
    bool Load();
};
