#pragma once
#include "CoreMinimal.h"
#include "CampConcert.h"
#include "CampOpeningRules.h"
#include "CampOpening.generated.h"

class ACampState;
class ACamper;
class ACameraActor;
class APlayerController;
class FJsonObject;
class UPointLightComponent;
class UStaticMeshComponent;

// A single host clock drives shots, dialogue and sound. A player can leave
// the audience without changing the point in the scene for everyone else.
USTRUCT()
struct FCampOpening
{
    GENERATED_BODY()
    static constexpr double Length=CampOpening::Duration;
    UPROPERTY() double Epoch=0;
    UPROPERTY() int32 Run=0;
    UPROPERTY() uint8 Left=0;
    UPROPERTY() bool Finished=false;
    UPROPERTY() TArray<FString> Words;
    int32 BadLine=0; // Only the host sees a local file error.
    void ReadLines();

    static uint8 Bit(int32 Slot) { return CampOpening::Seat(Slot); }
    bool Active() const { return Run>0 && !Finished; }
    bool Watching(int32 Slot) const { return CampOpening::Watching(Slot,Run,Finished,Left); }
    double At(double Now) const { return CampOpening::Time(Now,Epoch,Finished); }
    TSharedPtr<FJsonObject> Snapshot(double Now) const;
    bool Restore(const TSharedPtr<FJsonObject>& Data,double Now);
};

struct FCampChapter
{
    bool Watching=false;
    bool CloseToFire=false;
    double Time=0;
    bool Begin(ACampState& State);
    void Show(ACampState& State,APlayerController& PC,double At,float Dt);
    void End(ACampState& State,APlayerController& PC);
private:
    ACameraActor* Camera=nullptr;
    TWeakObjectPtr<AActor> FormerView;
    TArray<TWeakObjectPtr<AActor>> Hidden;
    int32 Shot=INDEX_NONE;
    double LastTime=-1,SoundAt=0,Started=-1;
    FCampPerformer Cart,Mayor,Ox;
    FCampTake Stage,Clem,Bramble,Walking;
    TArray<UStaticMeshComponent*> Set, Pages;
    TArray<UPointLightComponent*> Lights;
    UPointLightComponent *Key=nullptr,*Glow=nullptr;
    UStaticMeshComponent *Harness=nullptr,*Pen=nullptr,*Book=nullptr;
    UStaticMeshComponent *OpenCart=nullptr,*DayHarness=nullptr;
    UAudioComponent* Road=nullptr;
    void Frame(const ACampState& State,APlayerController& PC,double At);
    bool HasSubjects(bool Campaign) const;
    void Sound(ACampState& State,double At);
    void Props(bool Visible);
    float Dialogue(ACampState& State,double At);
    void Actors(ACampState& State,double At,float Dt,bool Cut);
#if !UE_BUILD_SHIPPING
public:
    double Review(ACampState& State,double At);
private:
    FDelegateHandle Capture;
    int32 ReviewFrame=-12;
    TArray<int32> Selection;
    int32 Next=0;
#endif
};
