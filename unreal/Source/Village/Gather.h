#pragma once

#include "CoreMinimal.h"
#include "Dom/JsonObject.h"
#include "Gather.generated.h"

USTRUCT()
struct FGatherSite
{
    GENERATED_BODY()
    UPROPERTY() FString Id;
    UPROPERTY() FString Kind;
    UPROPERTY() FVector Point=FVector::ZeroVector;
    UPROPERTY() float Size=1;
    UPROPERTY() float Yaw=0;
    UPROPERTY() int32 Variant=0;
    UPROPERTY() int32 Sector=0;
    // 0 = intact. -1 = depleted. The deadline belongs only to the host.
    UPROPERTY() int32 Damage=0;
    double Deadline=0;
    bool Tree() const { return Kind==TEXT("pine"); }
    bool Rock() const { return Kind==TEXT("boulder"); }
    bool Loose() const { return Kind==TEXT("fallen_stick") || Kind==TEXT("loose_stone"); }
    bool Wood() const { return Tree() || Kind==TEXT("fallen_stick"); }
    int32 Strength() const { return Tree()?FMath::Clamp(FMath::RoundToInt(Size*3.5f),3,5):(Rock()?4:1); }
    bool InReach(FVector P) const
    {
        return Damage>=0 && (Tree() || Rock() || Loose()) && FVector::DistSquared(P,Point)<=275.*275.;
    }
};

USTRUCT()
struct FClearing
{
    GENERATED_BODY()
    UPROPERTY() TArray<FGatherSite> Sites;
    UPROPERTY() TArray<FString> Areas;
    UPROPERTY() TArray<int32> Numbers;
    UPROPERTY() int32 Wood=0;
    UPROPERTY() int32 Stone=0;
    int32 Find(const FString& Id) const
    {
        return Sites.IndexOfByPredicate([&](const FGatherSite& S){return S.Id==Id;});
    }
    static int32 Cell(const FVector& P)
    {
        const int32 X=FMath::FloorToInt((P.Y+1600)/3200);
        const int32 Z=FMath::FloorToInt((-P.X+1600)/3200);
        return FMath::Abs(X)<=3 && FMath::Abs(Z)<=3 ? 7*(Z+3)+X+3 : INDEX_NONE;
    }
    int32 Nearest(FVector P) const;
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
