#pragma once
#include "CoreMinimal.h"
#include "Dom/JsonObject.h"
#include "CampConcert.h"
#include "TrailRules.h"
#include "Lots.generated.h"

struct FHouseLook
{
    FString Id, Label, Shape, Wall, Roof, Trim;
};

struct FPlot
{
    FString Id, Name, Kind;
    TArray<FHouseLook> Looks;
    FVector Centre, Door;
    float Facing=0, Depth=0, Width=0;
    int32 Bundle=0, Repair=0;
    FVector Local(double X,double Y,double Z) const
    {
        return Centre+FRotator(0,Facing,0).RotateVector(FVector(X,Y,Z));
    }
    // Hinged at the sill. The same transform carries Bramble's handrail.
    FTransform WallLift(double Up) const
    {
        return FTransform(FRotator(75.*(Up-1.),Facing,0),Local(Depth*.5,0,12));
    }
};

struct FPosting
{
    FString Id, Builder;
    int32 Stage=0, Overnight=-1;
};

struct FVillagePlan
{
    static const FVillagePlan& Get();
    static int32 Stage(const FString& Name);
    static const TCHAR* Name(int32 Stage);
    TMap<FString,FPlot> Lots;
    FVector Border=FVector::ZeroVector;
    double BorderReach=0;
    static TrailRules::Route Trail()
    {
        const auto& Plan=Get();
        return {{Plan.Border.X,Plan.Border.Y,0.},Plan.BorderReach};
    }
    // The fire remains at the origin. The street follows the negative X
    // axis into a separate reserve. Only the western boundary has moved.
    FVector Centre=FVector::ZeroVector, Reserve=FVector::ZeroVector, Basket=FVector::ZeroVector;
    double West=-2990., Road=0;
    double Entrance() const { return Centre.X+Reserve.X; }
    double LaneY(double X) const
    {
        return Centre.Y+(40.*FMath::Sin(X*.0019)+18.*FMath::Sin(X*.0043))*
            FMath::SmoothStep(Entrance()-500.,Entrance()+900.,X);
    }
    bool Inside(const FVector& P,double Margin=0) const;
    bool OnGround(const FVector& P,double Edge,double Radius=0) const;
    const TCHAR* ClearFor(const FVector& P,double HalfX,double HalfY,double Facing=0.) const;
    FVector Pile=FVector::ZeroVector;
    float Reach=0, KeepClear=0, Spacing=0, Solo=0, Pair=0, Grip=0, Porch=0, Lean=0, Walk=0;
    int32 TutorialDays=0;
    FVector Mayor=FVector::ZeroVector, Bench=FVector::ZeroVector, Wagon=FVector::ZeroVector;
    FVector Board=FVector::ZeroVector;
    TArray<TPair<FString,float>> Lamps;
private:
    bool Load();
};

USTRUCT()
struct FLotState
{
    GENERATED_BODY()
    UPROPERTY() FString Id;
    UPROPERTY() int32 Stage=0;
    UPROPERTY() int32 Quarters=0;
    UPROPERTY() int32 VillageWork=0;
    UPROPERTY() int32 Wood=0;
    UPROPERTY() int32 Stone=0;
    UPROPERTY() int32 Contributors=0;
    const FPlot& Plot() const { return FVillagePlan::Get().Lots.FindChecked(Id); }
};

USTRUCT()
struct FWorkSites
{
    GENERATED_BODY()
    UPROPERTY() TArray<FLotState> Lots;
    UPROPERTY() TArray<int32> Loads;
    const FLotState* Find(const FString& Id) const;
    const FLotState* Sign() const;
    int32 Load(int32 Seat) const { return Loads.IsValidIndex(Seat-1)?Loads[Seat-1]:0; }
    int32 InTransit(int32 Mask=255) const;
    void Write(const TSharedPtr<FJsonObject>& Row) const;
    bool Read(const TSharedPtr<FJsonObject>& Row);
};

struct FLotAppearance
{
    FString Key;
    bool Done=false;
};

struct FLotScene
{
    FString Shown;
    TSet<FString> Exteriors;
    TArray<TWeakObjectPtr<class UMeshComponent>> Parts;
    TSharedPtr<struct FLotReveal> Raising;
    double LastVisit=-1.;
    void Reveal(ACampState& State,const FString& Id);
    TWeakObjectPtr<class UPoseableMeshComponent> Body;
    TWeakObjectPtr<class UStaticMeshComponent> Handle, Head;
    FCampTake Swing;
    void Refresh(ACampState& State);
    // Nobody walks through a finished house.
    void Harden(ACampState& State);
private:
    TMap<FString,TWeakObjectPtr<class UStaticMeshComponent>> Solid;
    TMap<FString,FLotAppearance> Drawn;
    void Build(ACampState& State,const FLotState& Lot,bool Sign,bool Staff);
    void Worker(ACampState& State,const FPlot& Plot);
};
