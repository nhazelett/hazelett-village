#pragma once
#include "CoreMinimal.h"
#include "Dom/JsonObject.h"
#include "TradeLedger.generated.h"

struct FTeacherNote
{
    FString Name,Line;
    TOptional<FVector> At;
};

struct FWorkshopRules
{
    TMap<FString,FTeacherNote> Teachers;
    int32 Wood=0, Span=0, Limit=0;
    double Reach=0, Talk=0, Ring=0, Edge=0, Ceiling=0;
    bool Load(const TSharedPtr<FJsonObject>& Data);
};

USTRUCT()
struct FFamilyRecord
{
    GENERATED_BODY()
    UPROPERTY() int64 Total=0;
    UPROPERTY() int64 Best=0;
    UPROPERTY() int32 Leader=0;
    bool Add(int32 Slot,int64 Personal);
    void Write(const TSharedPtr<FJsonObject>& Parent,const TCHAR* Key) const;
    bool Restore(const TSharedPtr<FJsonObject>& Parent,const TCHAR* Key);
};

USTRUCT()
struct FCampFence
{
    GENERATED_BODY()
    UPROPERTY() int32 X=0;
    UPROPERTY() int32 Y=0;
    UPROPERTY() bool AlongY=true;
    UPROPERTY() int32 Builder=0;
    UPROPERTY() int32 Paid=0;
    static FCampFence Aim(const class ACamper& Player);
    FVector Point() const;
    FVector Along() const;
    bool Valid() const;
    FString Id() const;
    TSharedPtr<FJsonObject> Snapshot() const;
};

USTRUCT()
struct FTradeLedger
{
    GENERATED_BODY()
    UPROPERTY() FFamilyRecord Trees;
    UPROPERTY() FFamilyRecord Rocks;
    UPROPERTY() TArray<FCampFence> Fences;
    bool Restore(const TSharedPtr<FJsonObject>& Root);
    TSharedPtr<FJsonObject> Snapshot() const;
    int32 Find(const FCampFence& Site) const;
};

struct FFenceView
{
    TArray<TWeakObjectPtr<UStaticMeshComponent>> Parts;
    TArray<FString> Drawn;
    void Refresh(class ACampState& State);
};
