#pragma once
#include "CoreMinimal.h"
#include "CampConcert.h"
#include "Dom/JsonObject.h"
#include "Forge.generated.h"

struct FHeadRecipe
{
    FString Id, Name, Unlock;
    int32 Iron=0, Millis=0;
    TArray<FString> Opens;
};

struct FForgeRules
{
    static const FForgeRules& Get();
    bool Valid=false;
    TArray<FString> Outcrop;
    TArray<FHeadRecipe> Recipes;
    TArray<FVector> Stones;
    FVector Smith, Stage;
    FString Pet;
    double Facing=0, Reach=0, Regrow=0, Chance=0, Bonus=0;
    double Fine=0, FineBonus=0, Master=0, MasterBonus=0;
    int32 Iron=0, Guarantee=0;
private:
    bool Load();
};

USTRUCT()
struct FIronHead
{
    GENERATED_BODY()
    UPROPERTY() FString Id;
    UPROPERTY() FString Maker;
    UPROPERTY() FString Quality;
};

USTRUCT()
struct FSmithBag
{
    GENERATED_BODY()
    UPROPERTY() int32 Geodes=0;
    UPROPERTY() int32 Choice=0;
    UPROPERTY() int32 Work=0;
    UPROPERTY() bool Holding=false;
    UPROPERTY() TArray<FIronHead> Tools;
    int32 Missed=0; // Host and save only
    const FIronHead* Tool(const FString& Id) const;
    const FHeadRecipe* Recipe() const;
    // Three on the anvil is the player's own sword and four is their trail
    // vest. Neither has a recipe row.
    static constexpr int32 Sword=3, Vest=4, GearMillis=4200;
    static constexpr bool Gear(int32 N) { return N==Sword || N==Vest; }
    bool Reforging() const { return Gear(Choice); }
};

USTRUCT()
struct FForgeState
{
    GENERATED_BODY()
    UPROPERTY() TArray<FSmithBag> Bags;
    UPROPERTY() double Purr=-1;
    UPROPERTY(Transient) int32 Petter=0;
    UPROPERTY() double Ring=-1;
    FSmithBag& Open(int32 Seat);
    const FSmithBag& Bag(int32 Seat) const;
    void Write(const TSharedPtr<FJsonObject>& Row) const;
    bool Read(const TSharedPtr<FJsonObject>& Row);
};

class UStaticMeshComponent;

struct FForgeScene
{
    FCampPerformer Tobin, Soot;
    FCampTake Trio,Bellows;
    UStaticMeshComponent* Grip=nullptr;
    UStaticMeshComponent *Bass=nullptr, *Pack=nullptr, *Cat=nullptr, *Head=nullptr, *Tail=nullptr, *Stone=nullptr;
    UStaticMeshComponent *Coal=nullptr, *Arm=nullptr, *Hammer=nullptr, *Shaft=nullptr;
    class UPointLightComponent* Heat=nullptr;
    TArray<UStaticMeshComponent*> Smoke, Sparks, Chimney;
    TMap<FString,TArray<UStaticMeshComponent*>> Veins;
    bool Ready=false, Playing=false, PaintedOre=false;
    double LastRing=-1;
    void Show(ACampState& State);
};
