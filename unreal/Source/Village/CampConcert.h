#pragma once
#include "CoreMinimal.h"
#include "CampBand.h"

class ACampState;
class UAudioComponent;
class UPoseableMeshComponent;

// Pose deltas are in component space, from the immutable bind pose.
// Every joint has an independent track, including the instrument and bow.
struct FCampTake
{
    bool Read(const FString& Name);
    bool ReplaceWalk(const FString& Name);
    double Length() const { return Rate ? double(Frames-1)/Rate : 0.; }
    void Apply(UPoseableMeshComponent& Model, double Seconds) const;
    static void Stow(UPoseableMeshComponent& Model);
    FTransform At(int32 Joint, double Seconds) const;
    int32 Find(FName Name) const { return Joints.IndexOfByKey(Name); }
    int32 Count() const { return Joints.Num(); }
    FName NameOf(int32 Index) const { return Joints[Index]; }
private:
    TArray<FName> Joints;
    TArray<FTransform3f> Samples;
    int32 Frames=0, Rate=0;
    uint32 SourceKey=0, WalkKey=0;
};

struct FCampPerformer
{
    UPoseableMeshComponent* Body=nullptr;
    UAudioComponent* Voice=nullptr;
    FCampTake Take;
    // Travel per second of the walk at unit scale, zero for other kinds of takes.
    float WalkCmPerSecond=0.f;
    bool Make(ACampState& Owner, const FString& Name, FVector At, float Facing, const TCHAR* Part=nullptr);
    void Locate(FVector At, float Facing);
    void Say(const FString& Words,double Seconds);
};

struct FCampConcert
{
    FCampPerformer Players[2];
    FCampTake Seated[2];
    FCampTake Standing,Lift;
    void Cue(ACampState& Owner);
    bool BassTime(const ACampState& Owner,double& Time,FVector& Feet,float& Facing) const;
    void Listen(int32 Index,double Time);
    void Begin(ACampState& Owner);
    void Update(ACampState& Owner, float Dt,double Scene=-1);
    void ReturnToFire();
private:
    double LastSample=-1, Started=-1, SoundAt=0;
    float Elapsed=0;
    bool bReady=false;
    CampBand::Show LastShow=CampBand::Show::Quiet;
    CampBand::Tune Current=CampBand::Tune::Break;
    double LastEpoch=-1.,CheckAt=-1.;
    bool WithBass=false;
    UAudioComponent* SoloVoice=nullptr;
    class UStaticMeshComponent* Chairs[2]={};
    void SeatAtHouse(ACampState& Owner,bool Playing);
#if !UE_BUILD_SHIPPING
    int32 Review=0;
    void Inspect(ACampState& Owner);
#endif
};
