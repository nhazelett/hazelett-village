#pragma once
#include "CoreMinimal.h"
#include "DeepWood.h"
#include "DeepRun.generated.h"

class FJsonObject;

namespace DeepWay
{
    // What E does here.
    enum Use : uint8 { None, Enter, Leave, Rest, Pick, Home };
    // Where a crossing sets you down.
    enum Arrival : uint8 { Village, Glade, Deep, Back, Fire };
    constexpr double Hearth=190., Bush=165., Mend=1300.;
    // The way home stands at the far side of the Old Stump's hollow.
    constexpr double Out=590., In=250.;
}

// The trip under way. Seed draws the whole wood on every machine. A level of
// zero means nobody is out there.
USTRUCT()
struct FDeepRun
{
    GENERATED_BODY()
    UPROPERTY() int32 Seed=0;
    UPROPERTY() int32 Level=0;
    // The hardest trip this village has finished.
    UPROPERTY() int32 Best=0;
    // One bit for each clearing won and each side pocket picked.
    UPROPERTY() uint8 Cleared=0;
    UPROPERTY() uint8 Picked=0;
    UPROPERTY() bool Lit=false;
    // One bit for each creature that has already paid out. Row zero is the
    // stockpile, then one row for each player. Host only.
    static constexpr int32 Payees=9;
    uint32 Paid[Payees]={};
    // Any level up to one past the hardest trip won is open.
    int32 Hardest() const;
    bool Won(int32 Stop) const { return Cleared & (1<<Stop); }
    const DeepWood::Map& Map() const { return Layout(Seed); }
    static const DeepWood::Map& Layout(int32 Seed);
    static FVector Point(DeepWood::Spot P,double Z=0);
    TSharedPtr<FJsonObject> Snapshot() const;
    bool Restore(const TSharedPtr<FJsonObject>& Root);
};
