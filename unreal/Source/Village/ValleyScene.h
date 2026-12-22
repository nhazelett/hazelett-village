#pragma once
#include "CoreMinimal.h"
#include "ProceduralMeshComponent.h"
#include "ValleyPaths.h"

class ACampState;
class UAudioComponent;

struct FValleyScene
{
    struct Patch
    {
        FIntPoint Cell;
        bool Dirty=false;
        TArray<class UInstancedStaticMeshComponent*> Beds;
    };
    TArray<Patch> Meadow;
    TSharedPtr<struct FValleyField> Field;
    void PrepareField(ACampState& State);
    void VisitField(ACampState& State,Vale::XY P);
    void BendField(const ACampState& State);
    void ClearField(const FVector& P);
    TSharedPtr<struct FValleyTimber> Timber;
    void SyncTimber(ACampState& State);
    void CloseUp(int32 Site,bool Show);
    bool IsFelled(int32 Site) const;
    TMap<int32,FVector> Gardens;
    TSharedPtr<struct FValleyForageView> Forage;
    void PrepareForage(ACampState& State);
    void VisitForage(const ACampState& State,const FVector* Viewer);
    bool ShowingFind(int32 Index) const;
    TSharedPtr<struct FValleySounds> Sounds;
    UProceduralMeshComponent* Billows=nullptr;
    class UMaterialInstanceDynamic* Vapour=nullptr;
    void BuildBillows(ACampState& State);
    UProceduralMeshComponent* Wheel=nullptr;
    UProceduralMeshComponent* Pinwheel=nullptr;
    UProceduralMeshComponent* WindWheel=nullptr;
    class UMaterialInstanceDynamic* Reflect=nullptr;
    class UMaterialInstanceDynamic* Rapids=nullptr;
    class UMaterialInstanceDynamic* Backdrop=nullptr;
    UAudioComponent* River=nullptr;
    UAudioComponent* Woods=nullptr;
    UAudioComponent* NightSong=nullptr;
    double UpdateAt=-1.;
    bool AudioReady=false,Chimed=false;
    float RiverGain=0.f,CopseGain=0.f;
    void BuiltAt(FVector Location);
    // Wild bushes give way to a building and come back when it is gone.
    void Prune(const ACampState& State,const TArray<FVector>& Changed);
    TWeakObjectPtr<class UInstancedStaticMeshComponent> Bushes;
    void Build(ACampState& State);
    void Visit(ACampState& State);
};

// Mesh construction is batched by landscape patch or landmark. Positions are
// world centimetres except for moving pieces such as the water wheel.
namespace ValeView
{
using Vale::XY;
void Terrain(ACampState& State);
enum Grove {Spruce,FirTree,YoungFir,OakTree,GraniteBed,SlateBed,CragBed,HedgeBed,GreatOak,
    BirchSilver,BirchRiver,BirchGold,BirchCoppice,GroveCount};
inline FVector At(XY P,double Z){return {P.X*100.,P.Y*100.,Z*100.};}
inline FVector Land(XY P,double Extra=0.){return At(P,Vale::Ground(P)+Extra);}
inline FVector Axis(XY P){return FVector(P.X,P.Y,0);}
enum class Surface { Meadow,Water,Paint,Hidden };
struct Mesh
{
    TArray<FVector> Points,Normals;
    TArray<FVector2D> UV,Detail,Trail;
    TArray<FProcMeshTangent> Tangents;
    TArray<FColor> Color;
    TArray<int32> Indices;
    int32 Add(FVector P,FVector N,FColor Tint,FVector2D Texture,FVector2D Other=FVector2D::ZeroVector);
    void Quad(FVector A,FVector B,FVector C,FVector D,FColor Ink);
    void Box(FVector Center,FVector Size,FColor Ink,FRotator Tilt=FRotator::ZeroRotator);
    void Beam(FVector From,FVector To,double Width,double Height,FColor Ink);
    UProceduralMeshComponent* Build(ACampState& State,FName Name,Surface Type,bool Solid=false,bool Shadows=true);
};
inline FColor Dye(const TCHAR* Hex){return FLinearColor::FromSRGBColor(FColor::FromHex(Hex)).ToFColor(false);}
void BeaconLight(ACampState& State,FVector P,double Angle);
void Bridges(ACampState& State);
void Shorelines(ACampState& State);
void Watermill(ACampState& State,FValleyScene& View);
void Landmarks(ACampState& State,FValleyScene& View);
void Outlands(ACampState& State,FValleyScene& View);
void Woods(ACampState& State);
void Meadow(ACampState& State,FValleyScene& View,XY P);
#if !UE_BUILD_SHIPPING
void Probe(ACampState& State,int32 Slot,int32 Serial,const TArray<FString>& Words,
    const FString& Dir,const FVector& Here,const FString& Locked);
#endif
}
