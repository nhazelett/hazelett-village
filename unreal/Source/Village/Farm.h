#pragma once
#include "CoreMinimal.h"
#include "Hunt.h"
#include <vector>
#include "Farm.generated.h"

namespace Garden
{
    enum : uint8 { None, Place, Sow, Water, Pull, Raise, Dress, Hat, Carry, Move, Pack, Claim, Donate, Pick, ReadBoard, Reap };
    enum : uint8 { Normal, Fine, Prize };
    // The first eight IDs are the saved day-five rotation. Field seeds
    // never take a mystery slot or change which camper grew which prize.
    constexpr int32 Mysteries=8, Wheat=Mysteries+1;
    // The two points on the can's curved handle, in mesh space (cm).
    inline const FVector Strap{0,3,38}, RearGrip{0,-19,20};
    const TCHAR* Grade(int32 Quality);
}

USTRUCT()
struct FFieldPoint
{
    GENERATED_BODY()
    UPROPERTY() float X=0;
    UPROPERTY() float Y=0;
    FVector At() const { return {X,Y,0}; }
};

USTRUCT()
struct FPlotSize
{
    GENERATED_BODY()
    UPROPERTY() int32 Side=0;
    UPROPERTY() int32 Building=0;
};

USTRUCT()
struct FVegetable
{
    GENERATED_BODY()
    UPROPERTY() FString Id;
    UPROPERTY() FString Name;
    UPROPERTY() FString Plural;
    UPROPERTY() int32 Days=0;
    UPROPERTY() int32 Amount=0;
    UPROPERTY() int32 Grams=0;
    UPROPERTY() int32 Seeds=0;
};

// Crop indices in beds are one-based. A mystery seed has no visible crop
// until the shared hat is finished. Its grade is decided once by the host.
USTRUCT()
struct FFarmRules
{
    GENERATED_BODY()
    UPROPERTY() int32 Format=0;
    UPROPERTY() TArray<FPlotSize> Sizes;
    UPROPERTY() TArray<FVegetable> Crops;
    UPROPERTY() float Square=0;
    UPROPERTY() float Reach=0;
    UPROPERTY() float Clearance=0;
    UPROPERTY() float Border=0;
    UPROPERTY() int32 BedLimit=0;
    UPROPERTY() int32 BagLimit=0;
    UPROPERTY() int32 HealingDays=0;
    UPROPERTY() int32 DaySeconds=0;
    UPROPERTY() float ChewSeconds=0;
    UPROPERTY() float ScoutSeconds=0;
    UPROPERTY() float SeedChance=0;
    UPROPERTY() int32 SeedsPerFind=0;
    UPROPERTY() float Fine=0;
    UPROPERTY() float FineGain=0;
    UPROPERTY() float Prize=0;
    UPROPERTY() float PrizeGain=0;
    UPROPERTY() float FineScale=0;
    UPROPERTY() float PrizeScale=0;
    UPROPERTY() float Variation=0;
    UPROPERTY() FFieldPoint SeedTable;
    UPROPERTY() FFieldPoint Tent;
    UPROPERTY() FFieldPoint Bunting;
    UPROPERTY() FFieldPoint Road;
    // Hazel's place by the bonfire, every evening after her first one.
    UPROPERTY() FFieldPoint Fireside;
    UPROPERTY() TArray<FFieldPoint> Bushes;
    bool Valid=false;
    static const FFarmRules& Get();
    const FPlotSize* Size(int32 Side) const;
    int32 Roll(double Bonus,double Draw) const;
    int32 Index(const FString& Name) const;
    float Scale(int32 Grade) const;
    FString Seed(int32 Crop) const;
    FVector Ahead(FVector At,double Facing,int32 Side,bool Open) const;
    FVector Bush(int32 Index) const;
private:
    bool Load();
};

USTRUCT()
struct FGardenBed
{
    GENERATED_BODY()
    UPROPERTY() int32 Id=0;
    UPROPERTY() int32 Owner=0;
    UPROPERTY() FVector At=FVector::ZeroVector;
    UPROPERTY() float Facing=0;
    UPROPERTY() int32 Side=0;
    UPROPERTY() int32 Crop=0;
    UPROPERTY() bool Mystery=false;
    UPROPERTY() int32 Plants=0;
    UPROPERTY() double Planted=0;
    UPROPERTY() bool Watered=false;
    UPROPERTY() double Bonus=0;
    UPROPERTY() TArray<int32> Grades;
    UPROPERTY() int32 Amount=0;
    UPROPERTY() int32 Grams=0;
    UPROPERTY() int32 Best=0;
    bool Grown() const { return !Grades.IsEmpty(); }
    float Extent() const { return Side*FFarmRules::Get().Square*.5f; }
    bool Valid(double Day) const;
    void Clear();
    void Ripen(int32 Kind,bool Prize,FRandomStream& Dice);
};

USTRUCT()
struct FGardener
{
    GENERATED_BODY()
    UPROPERTY() FString Name;
    UPROPERTY() int32 FirstBed=0;
    UPROPERTY() int32 Harvest=0;
    UPROPERTY() int32 Quality=0;
    UPROPERTY() FBagItem Gift;
    UPROPERTY() FPantry Delivery;
    UPROPERTY() TArray<int32> Best;
    UPROPERTY() TArray<FString> Feed;
};

USTRUCT()
struct FGreenPatch
{
    GENERATED_BODY()
    UPROPERTY() FVector At=FVector::ZeroVector;
    UPROPERTY() int32 Side=0;
    UPROPERTY() double Planted=0;
    UPROPERTY() int32 Owner=0;
    UPROPERTY() bool Healed=false;
    double Spread(double Day) const;
};

USTRUCT()
struct FFamilyFarm
{
    GENERATED_BODY()
    UPROPERTY() int32 Format=2;
    UPROPERTY() int32 LastId=0;
    UPROPERTY() int32 Winner=0;
    UPROPERTY() int32 Rotation=0;
    UPROPERTY() bool HatBack=false;
    UPROPERTY() int32 Trophy=0;
    UPROPERTY() double Day=0;
    UPROPERTY() int64 FreeStart=0;
    UPROPERTY() TArray<FGardenBed> Beds;
    UPROPERTY() TArray<FGardener> People;
    UPROPERTY() TArray<FGreenPatch> Patches;
    UPROPERTY() TArray<int32> Picked;
    UPROPERTY() TArray<int32> Reaped;  // Stable field sections cut this farm day.
    UPROPERTY(Transient) double Arrived=-1;
    UPROPERTY(Transient) double Nibble=-1;
    UPROPERTY(Transient) double Reveal=-1;
    UPROPERTY(Transient) double Goodnight=-1;
    bool Started() const { return People.Num()==8; }
    const FGardenBed* Find(int32 Id) const;
    const FGardenBed* Nearest(FVector Here,double Facing) const;
    bool Space(const struct FClearing& Field,FVector At,float Facing,int32 Side,int32 Moving=0) const;
    bool SetValley(bool Open);
    // Hazel's own bed for a camper's first lesson, already built.
    const FGardenBed* Prepare(const struct FClearing& Field,int32 Seat);
    int32 Record(int32 Crop) const;
    int32 Room(const FPantry& Bag) const;
    void Write(const TSharedPtr<FJsonObject>& Row) const;
    bool Read(const TSharedPtr<FJsonObject>& Row);
};

struct FFarmUse
{
    uint8 Action=Garden::None;
    int32 Id=0, Option=0;
    FString Hint;
};
struct FFamilyStory;
struct FStoryTask;
namespace Grain { struct Field; }
namespace Build { struct Piece; }
struct FGardenScene
{
    FCampPerformer Hazel, Buttons;
    bool HasCrate=false, HasStrawHat=false;
    TMap<FString,class UStaticMeshComponent*> Models;
    TArray<class UStaticMeshComponent*> Fixtures, Canvas;
    bool Tented=true;
    TSharedPtr<struct FWheatView> Wheat;
    void ShowWheat(class ACampState& State,const class ACamper* Local);
    void Show(class ACampState& State);
};
namespace Garden
{
    using FWorks=std::vector<Build::Piece>;
    bool StandingWheat(const FFamilyStory& Story,const FWorks& Works,const Grain::Field& Field,int32 Index);
    int32 RipeWheat(const FFamilyStory& Story,const FWorks& Works,FVector Here,bool Open);
    TArray<FBagItem> Gifts(const FFamilyStory& S,int32 Seat);
    FVector Delivery(const FFamilyStory& S,int32 Seat);
    FVector Stand();
    bool AtDisplay(const FFamilyStory& S);
    FVector Evening(const FFamilyStory& S);
    FVector Target(const FFamilyStory& S,int32 Seat,const FStoryTask& Task);
}
