#pragma once
#include "CoreMinimal.h"
#include "Farm.h"
#include "Kitchen.generated.h"

namespace Cooking
{
    enum : uint8 { None, Contribute, Taste, Pick, Bake, Add, Undo, Simmer, Eat };
    enum : uint8 { Basket, Backpack, Stock };
    const TCHAR* First();
    const TCHAR* Unknown();
    int32 BushAt(const FVector& Here);
}

USTRUCT()
struct FSoupRecipe
{
    GENERATED_BODY()
    UPROPERTY() FString Id;
    UPROPERTY() FString Name;
    UPROPERTY() TArray<FString> Ingredients;
};

USTRUCT()
struct FBerryPatch
{
    GENERATED_BODY()
    UPROPERTY() FFieldPoint At;
    UPROPERTY() FString Fruit;
    UPROPERTY() FString Pie;
    UPROPERTY() FString Model;
    UPROPERTY() FString Colour;
};

USTRUCT()
struct FKitchenRules
{
    GENERATED_BODY()
    UPROPERTY() int32 Format=0;
    UPROPERTY() float Simmer=0;
    UPROPERTY() float Bake=0;
    UPROPERTY() float Minutes=0;
    UPROPERTY() float Refill=0;
    UPROPERTY() float MysteryRefill=0;
    UPROPERTY() float SaleSeconds=0;
    UPROPERTY() int32 ShelfSize=0;
    UPROPERTY() float Regrow=0;
    UPROPERTY() float RollSeconds=0;
    UPROPERTY() FFieldPoint CartPark;
    UPROPERTY() FFieldPoint SupperTable;
    UPROPERTY() TArray<FString> Buyers;
    UPROPERTY() TArray<FString> Basket;
    UPROPERTY() TArray<FString> Apologies;
    UPROPERTY() bool Draft=false;
    UPROPERTY() FString Mystery;
    UPROPERTY() FString Comment;
    UPROPERTY() TArray<FBerryPatch> Berries;
    UPROPERTY() TArray<FSoupRecipe> Recipes;
    TSet<FString> Food;
    bool Valid=false;
    static const FKitchenRules& Get();
    const FSoupRecipe* Match(TArray<FString> Items) const;
    const FBerryPatch* Patch(const FString& Fruit) const;
private:
    bool Load();
};

USTRUCT()
struct FPotItem
{
    GENERATED_BODY()
    UPROPERTY() FString Food;
    UPROPERTY() int32 Source=0;
    FString Label() const;
    bool operator==(const FPotItem& B) const { return Food==B.Food && Source==B.Source; }
};

USTRUCT()
struct FRecipeEntry
{
    GENERATED_BODY()
    UPROPERTY() FString Id;
    UPROPERTY() FString Title;
    UPROPERTY() TArray<FString> Ingredients;
    UPROPERTY() TArray<FString> Finders;
};

USTRUCT()
struct FCook
{
    GENERATED_BODY()
    UPROPERTY() FString Name;
    UPROPERTY() FString FirstItem;
    UPROPERTY() FPantry Fruit;
    UPROPERTY() TArray<double> NewGrowth;
    UPROPERTY() TArray<FPotItem> Pot;
    UPROPERTY() FString Baking;
    UPROPERTY() double Ready=0;
    UPROPERTY() FPantry Meals;
    UPROPERTY() TArray<FString> Tastes;
    UPROPERTY() double FedUntil=0;
    UPROPERTY() float Bonus=0;
    UPROPERTY() bool TrailFood=false;
    UPROPERTY() int32 Sold=0;
    UPROPERTY() FString LastSale;
    int32 MaxStamina() const;
};

USTRUCT()
struct FMarketPie
{
    GENERATED_BODY()
    UPROPERTY() int32 Seat=0;
    UPROPERTY() FString Maker;
    UPROPERTY() FString Fruit;
};

// Timers are measured on the host's active play clock. No offline spoilage.
USTRUCT()
struct FVillageKitchen
{
    GENERATED_BODY()
    UPROPERTY() int32 Format=1;
    UPROPERTY() double Time=0;
    UPROPERTY(Transient) double Arrived=-1;
    UPROPERTY(Transient) double Evening=-1;
    UPROPERTY() double Rolled=-1;
    UPROPERTY() double Supper=0;
    UPROPERTY() TArray<FCook> People;
    UPROPERTY() TArray<FRecipeEntry> Book;
    UPROPERTY() TArray<FMarketPie> Shelf;
    UPROPERTY() double Sale=0;
    UPROPERTY() int32 Customer=0;
    bool Open() const { return People.Num()==8; }
    const FCook& For(int32 Seat) const;
    const FRecipeEntry* Recipe(const FString& Id) const;
    TArray<FPotItem> Choices(const FHunt& H,int32 Seat) const;
    TArray<FString> Contents(int32 Seat) const;
    void Write(const TSharedPtr<FJsonObject>& Row) const;
    bool Read(const TSharedPtr<FJsonObject>& Row,const FFamilyStory& S);
};

struct FKitchenUse
{
    uint8 Action=0;
    int32 Option=0;
    FString Food,Hint;
};

struct FKitchenScene
{
    FCampPerformer Mags;
    bool Supper=false,Loaded=false;
    double Last=-1,Received=0;
    TMap<int32,class UPointLightComponent*> Glow;
    TArray<class UTextRenderComponent*> Tags;
    class UPointLightComponent* Lantern=nullptr;
    void Warmth(ACampState& State);
    TMap<FString,class UStaticMeshComponent*> Models;
    void Show(ACampState& State);
};
