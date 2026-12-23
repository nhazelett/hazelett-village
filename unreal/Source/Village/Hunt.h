#pragma once
#include "CoreMinimal.h"
#include "CampConcert.h"
#include "Dom/JsonObject.h"
#include "Hunt.generated.h"

namespace HuntAction { enum : uint8 { Equip=1, Fire, Enter, Rename, Lock }; }

struct FTrialRules
{
    FString Id, Name, Host;
    double Seconds=0;
    int32 Rounds=0, Hit=0, TimeBonus=0;
};

struct FWildKind
{
    FString Id, Name, Place, Meat, Plain, Special;
    int32 Shots=0;
    double Height=0;
    bool Wood=false;
    FVector Nest=FVector::ZeroVector, Bolt=FVector::ZeroVector;
};

struct FHuntRules
{
    static const FHuntRules& Get();
    bool Valid=false;
    FString Welcome;
    FTrialRules Trial;
    // Something to pick from when a new sword needs a name.
    TArray<FString> SwordNames;
    TArray<FWildKind> Kinds;
    TArray<FVector> Marks, Prints, WalkHome;
    double Procession=0;
    double RollProtection=0;
    FVector RunTo=FVector::ZeroVector;
    int32 Hits=0, ClipCost=0, Reveal=0;
    double Radius=0, Reach=0, Turn=0, Impact=0, Dwell=0, Rise=0, Slide=0, Ring=0;
    double Reload=0, Range=0, Aim=0, Shoulder=0, Speed=0, Spook=0, Cone=0, Flee=0, Return=0;
    double Rest=0, Fade=0, Fine=0, Bonus=0, Rare=0;
    static FVector Post();
    static FVector Wren();
    const FWildKind* Kind(const FString& Id) const;
private:
    bool Load();
};

USTRUCT()
struct FBagItem
{
    GENERATED_BODY()
    UPROPERTY() FString Item;
    UPROPERTY() int32 Count=0;
    UPROPERTY() bool Fine=false;
    UPROPERTY() FString Maker;
    UPROPERTY() FString Origin;
    UPROPERTY() int32 Mark=0;
};

USTRUCT()
struct FPantry
{
    GENERATED_BODY()
    UPROPERTY() TArray<FBagItem> Goods;
    void Store(const FString& Item,int32 Count,bool Fine=false,const FString& Maker={},
        const FString& Origin={},int32 Mark=0);
    int32 Count(const FString& Item) const;
    bool Take(const FString& Item,int32 Amount);
    bool Valid() const;
};

// How long a player has gone without one rare find.
USTRUCT()
struct FLuck
{
    GENERATED_BODY()
    UPROPERTY() FString Roll;
    UPROPERTY() int32 Misses=0;
};

USTRUCT()
struct FTrialBest
{
    GENERATED_BODY()
    UPROPERTY() int32 Score=0;
};

USTRUCT()
struct FArcher
{
    GENERATED_BODY()
    UPROPERTY() FString Owner;
    UPROPERTY() FString Sword;
    // How many times Tobin has reforged it. A new sword is level 1.
    UPROPERTY() int32 Edge=0;
    // The trail vest under their clothes. It never shows, and counts the same way.
    UPROPERTY() int32 Vest=0;
    UPROPERTY() bool Bow=false;
    UPROPERTY() int32 Hits=0;
    UPROPERTY() bool Block=false;
    UPROPERTY() bool Roll=false;
    // The practice post used to keep score. Old villages still carry it.
    UPROPERTY() FTrialBest Post;
    UPROPERTY() FTrialBest Mark;
    UPROPERTY() FPantry Bag;
    // What creatures left for this player, by the permanent ids in items.json.
    UPROPERTY() FPantry Pouch;
    UPROPERTY() TArray<FLuck> Luck;
    // Building patterns found out in the wild, by id. Each one only once.
    UPROPERTY() TArray<FString> Patterns;
    // The pouch and the bag together, under the names players read.
    TArray<FBagItem> Carried() const;
    // A round is live only while present. Personal bests survive all trips.
    UPROPERTY(Transient) bool Contest=false;
    UPROPERTY(Transient) int32 Points=0;
    UPROPERTY(Transient) int32 Rounds=0;
    UPROPERTY(Transient) int32 LastTarget=-1;
    UPROPERTY(Transient) double Start=-1;
    UPROPERTY(Transient) bool Drawn=false;
    UPROPERTY(Transient) bool Pending=false;
    UPROPERTY(Transient) double LastArrow=-10;
    UPROPERTY(Transient) FVector ArrowFrom=FVector::ZeroVector;
    UPROPERTY(Transient) FVector ArrowTo=FVector::ZeroVector;
    UPROPERTY(Transient) double Watch=0;
    UPROPERTY(Transient) double NextInput=-1;
    UPROPERTY(Transient) FString Subject;
    // The one animal this player has locked on to.
    UPROPERTY(Transient) FString Prey;
    int32 Target(double Now,FVector& At,float& Lift) const;
};

USTRUCT()
struct FWildlife
{
    GENERATED_BODY()
    UPROPERTY() FString Id;
    UPROPERTY() FString Finder;
    UPROPERTY() int32 Taken=0;
    UPROPERTY() int32 Studied=0;
    UPROPERTY() int32 Wounds=0;
    UPROPERTY() int32 Mark=0;
    UPROPERTY() bool Fine=false;
    UPROPERTY() bool Away=false;
    UPROPERTY() bool Gone=false;
    UPROPERTY() double Remaining=0;
    UPROPERTY(Transient) double Spooked=-100;
    UPROPERTY(Transient) double Changed=-100;
    UPROPERTY(Transient) double Reset=0;
    bool Lesson() const { return Id==TEXT("lesson"); }
    const FWildKind& Kind() const;
    FVector Home() const;
    FVector Escape() const;
    FVector At(double Now) const;
    bool Calm(double Now) const { return !Gone && !(Away && Lesson()) && Now>=Changed+FHuntRules::Get().Return; }
    void Spawn(double Bonus);
};

USTRUCT()
struct FHunt
{
    GENERATED_BODY()
    UPROPERTY() TArray<FArcher> Players;
    UPROPERTY() TArray<FWildlife> Animals;
    UPROPERTY() FPantry Stock;
    UPROPERTY() int32 Perch=0;
    UPROPERTY(Transient) double Arrival=-100;
    UPROPERTY(Transient) double OutTheDoor=-100;
    UPROPERTY(Transient) double Spin=-100;
    UPROPERTY(Transient) float Heading=0;
    UPROPERTY(Transient) double Now=0;
    void Begin();
    const FArcher& For(int32 Seat) const;
    // What one player can spend of a creature's goods: their own pouch, then
    // the stockpile. Goods from before there were pouches are still there.
    int32 Carries(int32 Seat,const FString& Id) const;
    void Spend(int32 Seat,const FString& Id,int32 Count);
    FWildlife* Find(const FString& Id);
    void Write(const TSharedPtr<FJsonObject>& Row) const;
    bool Read(const TSharedPtr<FJsonObject>& Row);
    void Resume(double Clock);
    bool Visible(const FWildlife& Animal,const struct FFamilyStory& Story) const;
    const FWildlife* Ahead(const FVector& From,float Yaw,bool Wood,const struct FFamilyStory& Story,const FString& Skip={}) const;
    static constexpr double LockOn=1700, LetGo=2200;
    static bool CleanName(const FString& Name);
};

struct FHuntScene
{
    struct FAnimalView
    {
        FCampPerformer Model;
        FCampTake Run;
        bool Tried=false;
    };
    TMap<FString,FAnimalView> Herd;
    FCampPerformer Wren;
    FCampTake Rest,March[2];
    bool OnRoad=false;
    void WalkHome(ACampState& State);
    TArray<class UStaticMeshComponent*> Briars;
    TArray<class UStaticMeshComponent*> Runes;
    bool Ready=false;
    double LastHit=-100;
    TMap<FString,class UPointLightComponent*> Glow;
    TMap<FString,class UStaticMeshComponent*> Parts;
    void Show(ACampState& State);
    void Edge(ACampState& State);
};
