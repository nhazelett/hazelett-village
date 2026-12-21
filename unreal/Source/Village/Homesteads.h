#pragma once
#include "CoreMinimal.h"
#include "Dom/JsonObject.h"
#include "CampConcert.h"
#include "Homesteads.generated.h"

USTRUCT()
struct FHomeSite
{
    GENERATED_BODY()
    UPROPERTY() int32 Seat=0;
    UPROPERTY() FString Name;
    UPROPERTY() FVector At=FVector::ZeroVector;
    UPROPERTY() float Facing=0;
    FVector Mailbox() const { return At+FRotator(0,Facing,0).RotateVector({0,110,0}); }
};

USTRUCT()
struct FHomesteads
{
    GENERATED_BODY()
    UPROPERTY() TArray<FHomeSite> Homes;
    UPROPERTY() int32 Inspected=0;
    UPROPERTY() FVector Mayor=FVector::ZeroVector;
    UPROPERTY() int32 Crooked=0; // thousandths of the configured maximum lean
    UPROPERTY() int32 Porch=0;
    // Hands release on disconnect or restart. The post returns to the pile.
    UPROPERTY() int32 Front=0;
    UPROPERTY() int32 Back=0;
    UPROPERTY() double Flourish=-1;
    bool Carrying(int32 Seat) const { return Seat && (Seat==Front || Seat==Back); }
    const FHomeSite* Find(int32 Seat) const;
    void Write(const TSharedPtr<FJsonObject>& Row) const;
    bool Read(const TSharedPtr<FJsonObject>& Row);
};

struct FVillageScene
{
    FString Shown;
    FCampPerformer Mayor, Ox;
    FCampTake Hammer, Rest, Seated, Stage, Tally;
    float LastYaw=0;
    TArray<TWeakObjectPtr<class USceneComponent>> Parts;
    TWeakObjectPtr<class UStaticMeshComponent> Beam, Wall, Handle, Head, Cart;
    bool Tried=false;
    FVector LastAt=FVector::ZeroVector;
    void Show(ACampState& State);
    void HideCast(bool Hide);
};
