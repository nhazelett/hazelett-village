#pragma once
#include "CoreMinimal.h"

class ACampState;
class UPoseableMeshComponent;
struct FCampPerformer;
struct FCutscene;

// One person, animal or wagon in the film that is playing.
struct FSceneActor
{
    FVector At=FVector::ZeroVector;
    float Yaw=0;
    TArray<FVector> Path;
    double Speed=0, Pace=150;
    // Distance covered so far, for legs and wheels.
    double Travelled=0;
    bool Moving=false;
    // Still aboard the wagon, the cart or the balloon.
    const TCHAR* Vehicle=nullptr;
    // Seconds left of climbing out. The feet move inside the motion itself.
    double Busy=0;
    // The tortoise has lain down and stays down.
    bool Down=false;
    // Holds the direction of the basket or the doorway instead of turning to talk.
    bool Steady() const;
    // Behind the closed half of the tower door until there is something to say.
    bool Hidden() const;
    FString Act;
    double ActAt=0;
    // Where the camera last saw their model, for whatever they hold or drop.
    FTransform Placed=FTransform::Identity;
    // The pose being blended away from, so no gesture starts with a snap.
    TArray<FTransform> From, Shown;
    FString Doing;
    double Changed=-10;
};

// The film's own copy of where everybody is. Each beat of a scene adds to it,
// so nobody jumps when a line is clicked through early. The people and props
// are drawn by the same code as the rest of the day and look here first.
struct FSceneStage
{
    static bool Prop(const FString& Name);
    void Update(ACampState& State);
    const FSceneActor* Find(const TCHAR* Name) const { return Playing?Actors.Find(Name):nullptr; }
    bool On() const { return Playing!=nullptr; }
    double Age() const { return Clock-BeatAt; }
    // Walking, a gesture or standing, whichever this beat calls for.
    void Pose(ACampState& State,const FString& Name,FCampPerformer& Person,double Now,bool Talking);
    // The middle of somebody's face, or of whatever they arrived in.
    FVector Subject(const FString& Name,const FVector& Otherwise) const;

    // Off camera, people walk to where they are needed next.
    struct FStroll { FVector At=FVector::ZeroVector; float Yaw=0; double Last=-1; bool Walking=false; };
    const FStroll& Stroll(const TCHAR* Name,const FVector& Goal,float Facing,double Now,bool Jump);
    // Walk one of the village's own people to their place and stand them there.
    void Attend(ACampState& State,const TCHAR* Name,FCampPerformer& Person,float Facing);
private:
    const FCutscene* Playing=nullptr;
    // Somebody is close enough, and ready, to take the hand they hold out.
    bool Shaking(const FString& Name) const;
    TMap<FString,FSceneActor> Actors;
    TMap<FString,FStroll> Strolls;
    int32 Beat=-1;
    double BeatAt=0, Clock=0;
    void Enter(const FCutscene& Film,int32 Index,double Now,bool Fresh);
    void Advance(double Dt);
    static void Land(FSceneActor& Actor);
};

// Hands, head and shoulders for somebody standing up. A recorded motion for
// the same gesture is used instead as soon as the build has one.
namespace Gesture
{
    void Play(UPoseableMeshComponent& Model,const FString& Act,double Age,double Now,float Weight);
}
