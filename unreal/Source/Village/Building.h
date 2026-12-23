#pragma once
#include "CoreMinimal.h"
#include "Dom/JsonObject.h"
#include "BuildRules.h"
#include "Building.generated.h"

class ACamper;
class ACampState;
class UInstancedStaticMeshComponent;
class UStaticMeshComponent;

struct FBuildShape { FString Id,Name; int32 Units=0; };
struct FBuildFamily { FString Id,Name; };
struct FBuildPattern
{
    FString Id,Name,Post;
    // The creature that teaches it. Empty for the ones that come with skill.
    FString Found;
    int32 Family=0,Level=1;
    double Wood=0,Stone=0;
    uint32 Shapes=0;
    bool Known(int64 Skill,const TArray<FString>& Learned) const { return Found.IsEmpty()?Skill>=Level:Learned.Contains(Id); }
};

// World/building.json, read once on each machine.
struct FBuildKit
{
    static const FBuildKit& Get();
    bool Valid=false;
    TArray<FBuildShape> Shapes;
    TArray<FBuildFamily> Families;
    TArray<FBuildPattern> Patterns;
    int32 Limit=0;
    double Reach=0,Ceiling=0;
    bool Has(int32 Kind,int32 Pattern) const;
    int32 Wood(int32 Kind,int32 Pattern) const;
    int32 Stone(int32 Kind,int32 Pattern) const;
    FString Title(int32 Kind,int32 Pattern) const;
    int32 FindShape(const FString& Id) const;
    int32 FindPattern(const FString& Id) const;
    int32 First(int32 Kind) const;
private:
    bool Load();
};

// One piece on the wire. Receipts and builders stay with the host.
USTRUCT()
struct FBuiltPiece
{
    GENERATED_BODY()
    UPROPERTY() int32 Id=0;
    UPROPERTY() uint32 Place=0;
    UPROPERTY() uint32 Look=0;
    FBuiltPiece()=default;
    explicit FBuiltPiece(const Build::Piece& P);
    Build::Piece Open() const;
    bool operator==(const FBuiltPiece& B) const { return Id==B.Id && Place==B.Place && Look==B.Look; }
};

struct FBuildReceipt { FString Builder; int32 Wood=0,Stone=0; };

struct FBuildBook
{
    std::vector<Build::Piece> Pieces;
    TMap<int32,FBuildReceipt> Paid;
    int32 Next=1;
    // The most pieces this village has ever had standing. Only a new record
    // teaches anything, so taking down and rebuilding one wall doesn't.
    int32 Most=0;
    // Pieces from a newer pattern list. They are kept and written back.
    TArray<TSharedPtr<FJsonValue>> Strange;
    bool Restore(const TSharedPtr<FJsonObject>& Root);
    TSharedPtr<FJsonObject> Snapshot() const;
    TSharedPtr<FJsonObject> Record(const Build::Piece& P) const;
    bool Empty() const { return Pieces.empty() && Strange.IsEmpty() && !Most; }
};

// What the local player is holding while building.
struct FBuildHand
{
    bool On=false,Menu=false,Good=false,Close=false;
    int32 Kind=Build::Floor,Pattern=0,Turn=0,Target=0;
    int32 Style[Build::Shapes]={};
    bool Chosen=false;
    float Held=0,Lift=0,Room=-1;
    bool Spent=false;
    Build::Piece Plan;
    FString Hint,Note,GhostName;
    double Until=0;
    TWeakObjectPtr<UStaticMeshComponent> Ghost;
    TArray<TWeakObjectPtr<class UPrimitiveComponent>> Hidden;
};

struct FBuildHot { FBox2f Area; int32 Kind=INDEX_NONE,Pattern=INDEX_NONE; };

namespace Works
{
enum EAction : uint8 { Place,Remove,Toggle };
constexpr float HoldSeconds=.55f;
double Soil(double X,double Y);
std::vector<Build::Piece> Nearby(const std::vector<Build::Piece>& All,FVector At,double Radius);
const Build::Piece* Find(const std::vector<Build::Piece>& All,int32 Id);
inline FVector ToWorld(Build::Spot S) { return FVector(S.X,S.Y,S.Z); }
inline Build::Spot ToSpot(const FVector& P) { return {P.X,P.Y,P.Z}; }
// The reason a piece can't stand here, or nothing.
FString Refuse(const ACampState& State,const ACamper& Player,const Build::Piece& Piece);
// The reason the land itself won't take a piece, or null.
const TCHAR* Site(const Build::Piece& Piece);
bool Touches(const Build::Piece& Piece,FVector Pawn);
// The middle of an area is this far from the footprint of a piece.
double Gap(const Build::Piece& Piece,FVector At);
bool Covers(const std::vector<Build::Piece>& All,FVector At,double Reach);
FVector Free(const std::vector<Build::Piece>& All,FVector Pawn);
FTransform BodyPose(const Build::Piece& Piece);
TArray<FTransform> Boxes(const Build::Piece& Piece);
FString MeshName(int32 Trim,const Build::Piece& Piece);
void Layout(FVector2D Screen,int32 Kind,TArray<FBuildHot>& Out);
}

// Draws every standing piece, with one batch for each model.
struct FWorksView
{
    explicit FWorksView(ACampState& Owner);
    void Refresh();
    int32 Hit(const FHitResult& Trace) const;
    struct FBatch { TWeakObjectPtr<UInstancedStaticMeshComponent> Mesh; TArray<FTransform> Drawn; };
private:
    ACampState& State;
    UInstancedStaticMeshComponent* Make(FName Name,bool Solid);
    static void Sync(FBatch& Batch,const TArray<FTransform>& Next);
    FBatch Solid,Trim;
    TArray<int32> Ids;
    TMap<FString,FBatch> Batches;
    TMap<FString,bool> HasArt;
    TMap<int32,double> Ground;
    TMap<int32,TWeakObjectPtr<class UPointLightComponent>> Lights;
    TMap<int32,FVector> Soil;
};
