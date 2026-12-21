#pragma once

#include "CoreMinimal.h"
#include "Dom/JsonObject.h"
#include "CampRules.h"
#include "Gather.generated.h"

struct FWorkContact
{
    double Radius;
    double Height;
    double Stance;
};

USTRUCT()
struct FGatherSite
{
    GENERATED_BODY()
    UPROPERTY() FString Id;
    UPROPERTY() FString Kind;
    UPROPERTY() FString Requirement;
    UPROPERTY() FVector Point=FVector::ZeroVector;
    UPROPERTY() float Size=1;
    UPROPERTY() float Yaw=0;
    UPROPERTY() int32 Variant=0;
    UPROPERTY() int32 Sector=0;
    // 0 = intact. -1 = depleted. The deadline belongs only to the host.
    UPROPERTY() int32 Damage=0;
    // The high five bits of the site byte retain the last tool direction.
    UPROPERTY() uint8 Cut=0;
    double Deadline=0;
    bool Tree() const { return Kind==TEXT("pine"); }
    bool Rock() const { return Kind==TEXT("boulder"); }
    bool Loose() const { return Kind==TEXT("fallen_stick") || Kind==TEXT("loose_stone"); }
    bool Wood() const { return Tree() || Kind==TEXT("fallen_stick"); }
    int32 Strength() const { return Tree()?CampRules::PineStrength(Size):(Rock()?4:1); }
    // The largest source boulders would put their top above the camper's
    // head. Keep both the stone and its blocking volume within working height.
    float DisplayScale() const { return Rock() && Size>1.f ? 1.f+.32f*(Size-1.f) : Size; }
    FWorkContact Contact(int32 Index,const FVector& Worker) const;
    bool InReach(FVector P) const
    {
        return (Tree() || Rock() || Loose()) && CampRules::InReach(Damage,FVector::DistSquared(P,Point));
    }
};

USTRUCT()
struct FClearing
{
    GENERATED_BODY()
    UPROPERTY() TArray<FGatherSite> Sites;
    UPROPERTY() TArray<FString> Areas;
    UPROPERTY() TArray<int32> Sectors;
    UPROPERTY() int32 Wood=0;
    UPROPERTY() int32 Stone=0;
    UPROPERTY() int32 Iron=0;
    int32 Find(const FString& Id) const
    {
        return Sites.IndexOfByPredicate([&](const FGatherSite& S){return S.Id==Id;});
    }
    static int32 Cell(const FVector& P)
    {
        const int32 X=FMath::FloorToInt((P.Y+1600)/3200);
        const int32 Z=FMath::FloorToInt((-P.X+1600)/3200);
        return FMath::Abs(X)<=1 && FMath::Abs(Z)<=1 ? 3*(Z+1)+X+1 : INDEX_NONE;
    }
    // The extension of the west meadows retains the original boundary
    // sector numbers in events. Never index the 3x3 grid with INDEX_NONE.
    static int32 MeadowCell(FVector P)
    {
        P.X=FMath::Max(P.X,-3200.);
        return Cell(P);
    }
    int32 Nearest(FVector P) const;
    uint32 LayoutId() const;
};

// Only mutable state rides the game-state channel. The absolute layout is
// requested once if a peer has a different revision of the bundled clearing.
USTRUCT()
struct FHarvestState
{
    GENERATED_BODY()
    UPROPERTY() uint32 Map=0;
    UPROPERTY() TArray<uint8> Wear;
    UPROPERTY() int32 Wood=0;
    UPROPERTY() int32 Stone=0;
    UPROPERTY() int32 Iron=0;
    void Update(const FClearing& Field);
    bool Apply(FClearing& Field) const;
};

struct FGatherStore
{
    FClearing Layout;
    TMap<FString,TSharedPtr<FJsonObject>> Dormant;
    double ClockBase=0, Regrow=1200, Pickup=600;
    bool Open(const FString& Path);
    bool Restore(const TSharedPtr<FJsonObject>& Doc);
    TSharedPtr<FJsonObject> Snapshot(double Now) const;
    static TSharedPtr<FJsonObject> Record(const FGatherSite& S);
};
