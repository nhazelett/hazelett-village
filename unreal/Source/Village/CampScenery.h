#pragma once
#include "CoreMinimal.h"

class UStaticMeshComponent;
class UMaterialInterface;
class UAudioComponent;
class USoundWave;
class UStaticMesh;

// Local art is optional. Collision, harvest rules and save data are identical on
// a dedicated server, in a source checkout and in the illustrated family build.
namespace CampScenery
{
    bool Visible(const AActor& Owner);
    void VillageLane(AActor& Owner,bool Painted);
    void GroundShape(UStaticMeshComponent& Mesh,const TCHAR* Hue);
    UStaticMesh* Model(const FString& Asset);
    UMaterialInterface* Shader(const FString& Asset);
    USoundWave* Sound(const FString& Asset);
    bool Dress(UStaticMeshComponent& Part,const FString& Asset,UMaterialInterface* Parent=nullptr);
    UStaticMeshComponent* Piece(AActor& Owner,const FString& Asset,const FTransform& Pose,
        const TCHAR* Fallback=TEXT("Cube"),const TCHAR* Color=TEXT("825133"));
    UStaticMeshComponent* Shape(AActor& Owner,const TCHAR* Type,FVector P,FVector Scale,
        const TCHAR* Color,FRotator Angle=FRotator::ZeroRotator,bool Shadow=true);
    UStaticMeshComponent* Block(AActor& Owner,FName Name,const TCHAR* Type,FVector P,FVector Scale);
    UAudioComponent* Loop(AActor& Owner,const FString& Sound,FVector P,float Gain,float Inner,float Outer);
    void Step(AActor& Owner,FVector P,float Speed,int32 Number,bool Landing);
    void Play(AActor& Owner,const FString& Sound,FVector P,float Gain=1,float Speed=1);
}
