#pragma once
#include "CoreMinimal.h"
#include "Dom/JsonObject.h"
#include "Timber.generated.h"

class ACampState;
class ACamper;
struct FClearing;

USTRUCT()
struct FTimberCost
{
    GENERATED_BODY()
    UPROPERTY() FString Key;
    UPROPERTY() FString Label;
    UPROPERTY() int32 Wood=0;
    UPROPERTY() int32 Stone=0;
};

USTRUCT()
struct FVillageSign
{
    GENERATED_BODY()
    UPROPERTY() int32 Piece=0;
    UPROPERTY() FString Name;
};

USTRUCT()
struct FTimberKit
{
    GENERATED_BODY()
    UPROPERTY() TArray<FTimberCost> Prices;
    UPROPERTY() FVector2D VillageCenter=FVector2D::ZeroVector;
    UPROPERTY() FVector2D BonfireCenter=FVector2D::ZeroVector;
    UPROPERTY() int32 CarvingWood=0;
    UPROPERTY() int32 CarvingStone=0;
    UPROPERTY() float Radius=0;
    UPROPERTY() float BonfireRadius=0;
    UPROPERTY() TArray<FVector4> Lots;
    bool Load();
};

namespace Timber
{
enum EKind : int32 {Floor,Wall,Frame,Door,Window,Fence,Stairs,Roof,Ridge,Pillar,Lantern,FlatRoof,Count};
enum ETier : int32 {Logs,Beams,Masonry,TierCount};
constexpr int32 CatalogSize=Count*TierCount;
constexpr int32 SignLimit=128;
bool ValidInscription(const FString& Name);
enum EAction : int32 {Place,BeginPickup,Remove,Toggle};
constexpr int32 MaxPieces=2048;
constexpr double Reach=1100.;
constexpr double Story=240.;
struct FPart
{
    int32 Id=0, Kind=Floor, X=0,Y=0, Turn=0, Level=0;
    bool Open=false;
    int32 Tier=Logs;
    int32 Index() const {return Kind+Tier*Count;}
    bool HeightAllowed() const {return Level+(Kind==Stairs?1:0)<2+Tier;}
    bool Side() const {return Kind==Wall || Kind==Frame || Kind==Window;}
    double Base() const {return 18.+Story*Level;}
    FVector At() const {return FVector(X*50.,Y*50.,Base()+((Kind==Roof || Kind==FlatRoof)?Story:Kind==Ridge?Story+100:0));}
    FRotator Rotation() const {return FRotator(0,90.*Turn,0);}
    FVector Normal() const {return Rotation().Vector();}
    FString Key() const {return FString::Printf(TEXT("wood-%08d"),Id);}
    uint64 Pack() const;
    static FPart Unpack(uint64 V);
};
struct FBoxPart
{
    FVector Center;
    FVector Size;
    FRotator Rot;
    FBox Bounds() const;
    FTransform Transform() const {return FTransform(Rot,Center,Size/100.);}
};
TArray<FBoxPart> Boxes(const FPart& P);
struct FPlan
{
    FPart Piece;
    FString Hint;
    bool Allowed() const {return Hint.IsEmpty();}
};
struct FReceipt
{
    FString Builder;
    int32 Wood=0,Stone=0;
};
struct FBook
{
    FTimberKit Kit;
    TArray<FPart> Pieces;
    TMap<int32,FReceipt> Paid;
    TMap<int32,FString> Signs;
    bool CarvingKit=false;
    int32 Next=1;
    bool Restore(const TSharedPtr<FJsonObject>& Root);
    void Snapshot(const TSharedPtr<FJsonObject>& Root) const;
    TSharedPtr<FJsonObject> Record(const FPart& P) const;
};
struct FCursor
{
    bool Active=false,Menu=false;
    int32 Kind=Floor,Turn=0,Target=0,DoorId=0,Pickup=0;
    double Held=0,Until=0;
    FString Message;
    FVector Aim=FVector::ZeroVector;
    FPlan Plan;
};
const FPart* Find(const TArray<FPart>& Pieces,int32 Id);
FPlan Snap(int32 Kind,int32 Turn,FVector Aim,int32 Anchor,const TArray<FPart>& Pieces);
FString Boundary(const FTimberKit& Kit,const FPart& Part);
FPlan Check(const ACampState& State,const ACamper& Actor,int32 Kind,int32 Turn,FVector Aim,int32 Anchor);
bool Blocks(const FPart& P,FVector Pawn);
bool Covers(const FPart& P,FVector Site);
bool Occupied(const ACampState& State,const FPart& P);
}
