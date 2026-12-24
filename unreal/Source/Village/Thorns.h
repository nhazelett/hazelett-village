#pragma once
#include "CoreMinimal.h"
#include "BladeRules.h"
#include "Thorns.generated.h"

class ACamper;
class ACampState;
class ACampMode;
class FJsonObject;

USTRUCT()
struct FBladeState
{
    GENERATED_BODY()
    UPROPERTY() uint8 Life=BladeRules::Health;
    UPROPERTY() float Energy=BladeRules::Strength;
    UPROPERTY() uint8 Action=0;
    UPROPERTY() uint8 Focus=0;
    UPROPERTY() uint8 Helping=0;
    UPROPERTY() uint8 Response=0;
    UPROPERTY() bool Waiting=false;
    UPROPERTY() double Start=-10;
    UPROPERTY() double Charge=-1;
    UPROPERTY() double ParryStart=-10;
    UPROPERTY() double LastCutAt=-10;
    UPROPERTY() uint8 LastCut=0;
    UPROPERTY() uint8 LinkedFrom=0;
    UPROPERTY() float Travel=0;
    UPROPERTY() double KickAt=-10;
    UPROPERTY() float KickTurn=0;
    UPROPERTY() double HelpAt=0;
    UPROPERTY() double CounterUntil=-1;
    UPROPERTY() double Hurt=-10;
    UPROPERTY() double Denied=-10;
    UPROPERTY() float Facing=0;
    UPROPERTY() float RollFrom=0;
    bool Attacking() const { return BladeRules::Swing(Action); }
    bool Down() const { return Life==0; }
    TSharedPtr<FJsonObject> Snapshot() const;
    bool Restore(const TSharedPtr<FJsonObject>& Row,bool Wood,int32 MaxEnergy=BladeRules::Strength,
        int32 MaxLife=BladeRules::Health);
};

// Input latches and scheduling are never accepted in network state or saves.
struct FBladeClock
{
    double Pressed=-1,NextRoll=0,NextParry=0,ParryUntil=-1,Ready=0,Regen=0;
    double ChainEnd=-10,QueuedUntil=-1,Invulnerable=0;
    int32 Previous=0,Beat=0;
    bool HoldingGuard=false,Charged=false,Queued=false,FromSprint=false,QueuedSprint=false,QueuedHeavy=false;
    uint8 Defense=0;
    double DefenseUntil=-1;
    float DefenseYaw=0,QueuedYaw=0;
    bool ReleaseGuard=false,SlamHit=false,RunningCut=false;
    uint8 BootTarget=0;
    float Aim=0;
    FVector RollOrigin=FVector::ZeroVector;
    double RollStart=-10.,RollTo=0.;
};

USTRUCT()
struct FThorn
{
    GENERATED_BODY()
    UPROPERTY() FVector Point=FVector::ZeroVector;
    UPROPERTY() float Yaw=180;
    UPROPERTY() int32 Life=BladeRules::ThornHealth;
    UPROPERTY() uint8 Phase=BladeRules::Nest;
    UPROPERTY() uint8 Target=0;
    UPROPERTY() uint8 Pattern=0;
    UPROPERTY() double At=0;
    UPROPERTY() double Hurt=-10;
    UPROPERTY() bool Spin=false;
    // The first nest grows into the Old Stump for the day 8 hunt.
    UPROPERTY() bool Boss=false;
    // It has climbed out once since it grew. Until then it looks like a stump.
    UPROPERTY() bool Met=false;
    bool Buried() const { return Boss && !Met && Phase==BladeRules::Nest; }
    // The deep wood. Stop is zero for the two nests in the glade.
    UPROPERTY() uint8 Kind=0;
    UPROPERTY() uint8 Stop=0;
    UPROPERTY() uint8 Level=1;
    UPROPERTY() FVector Burrow=FVector::ZeroVector;
    // Held back until the Old Stump calls. Only the host needs to know.
    bool Hidden=false;
    bool Wild() const { return Stop>0; }
    const BladeRules::Strike& Strike() const
    {
        if (Kind==DeepWood::Mossback) return Spin?BladeRules::MossCharge:BladeRules::MossGore;
        if (Kind==DeepWood::Wisp) return Spin?BladeRules::WispFlare:BladeRules::WispDart;
        return Boss?(Spin?BladeRules::StumpSweep:BladeRules::StumpStomp):Spin?BladeRules::Spin:BladeRules::Lunge;
    }
    int32 Damage() const { return FMath::RoundToInt32(Strike().Damage*DeepWood::Harm(Level)); }
    // What one blow costs a player whose vest has been raised this many times.
    int32 Blow(int32 Vest) const
    {
        return FMath::Max(1,FMath::RoundToInt32(Strike().Damage*DeepWood::Harm(Level)/DeepWood::Guarded(Vest)));
    }
    int32 MaxLife() const
    {
        const int32 Base=Boss?BladeRules::StumpHealth:Kind==DeepWood::Mossback?BladeRules::MossHealth:
            Kind==DeepWood::Wisp?BladeRules::WispHealth:BladeRules::ThornHealth;
        return FMath::RoundToInt32(Base*DeepWood::Health(Level));
    }
    double Girth() const { return Boss?150.:Kind==DeepWood::Mossback?125.:Kind==DeepWood::Wisp?70.:88.; }
    const TCHAR* Name() const
    {
        return Boss?TEXT("The Old Stump"):Kind==DeepWood::Mossback?TEXT("Mossback"):
            Kind==DeepWood::Wisp?TEXT("Wisp"):TEXT("Thornling");
    }
    double Range() const { return Kind==DeepWood::Mossback?(Spin?1050.:235.):Kind==DeepWood::Wisp?(Spin?175.:480.):Boss?(Spin?230.:300.):Spin?155.:223.; }
    double Notice() const { return Wild()?BladeRules::DeepNotice:Boss?BladeRules::StumpNotice:BladeRules::Notice; }
    FVector Den(int Index) const { return Wild()?Burrow:Boss?Stump():Home(Index); }
    void Grow(int Index,bool Big);
    static FVector Stump();
    FString Id(int Index) const;
    static FVector Home(int Index);
    static bool InGlade(FVector P);
    static bool InDeep(FVector P);
    // Anywhere a foe may fight. A deep one stays near its own clearing.
    static bool InFight(FVector P) { return InGlade(P) || InDeep(P); }
    bool Room(FVector P) const
    {
        return Wild()?InDeep(P) && FVector::DistSquared2D(P,Burrow)<FMath::Square(BladeRules::DeepLeash):InGlade(P);
    }
    static bool Clear(const UWorld& World,FVector A,FVector B);
    void PhaseAt(uint8 New,double Now) { Phase=New; At=Now; }
};

struct FThornClock
{
    FVector From=FVector::ZeroVector,Goal=FVector::ZeroVector;
    double Next=0;
    bool Contact=false;
};

struct FThornScene
{
    FThornClock Steps[BladeRules::PackSize];
    double Absent=-1;
    bool bReset=false;
    void Update(ACampState& State,ACampMode& Host,double Now,float Dt);
    // The deep wood's own creatures, in DeepFoes.cpp.
    void Prowl(ACampState& State,ACampMode& Host,ACamper* const* People,double Now,float Dt);
    void Populate(ACampState& State,double Now);
    // In StumpRise.cpp.
    void Rouse(ACampState& State,ACampMode& Host,FThorn& T,FThornClock& C,ACamper& First,int32 Index,double Now);
    void Land(ACampState& State,ACampMode& Host,FThorn& Foe,int32 Index,ACamper* Player,double Now);
    void Swing(ACampState& State,ACampMode& Host,ACamper& Player,double Now);
    // Shared by the sword and by spells. Returns true when the blow lands the kill.
    bool Harm(ACampState& State,ACampMode& Host,ACamper& Player,int32 Index,int32 Damage,bool Stun,
        const FString& Name,double Now);
    TSharedPtr<FJsonObject> Snapshot(const TArray<FThorn>& Pack,double Now) const;
    bool Restore(const TSharedPtr<FJsonObject>& Root,TArray<FThorn>& Pack,double Now);
};

struct FBladePose
{
    bool Equipped=false,Down=false,Aid=false,Threat=false;
    bool Twists=true,Archery=false;
    uint8 ExtraTurns=0,LinkedFrom=0;
    float Pitch=0,ReleaseAge=0,RollFrom=0;
    void DrawBow(struct FCompactPose& Pose,bool Portrait);
    int Move=0;
    float Time=0,Recoil=0;
    float Kick=-1,KickTurn=0;
    float Charging=0,GuardAge=1,CatchAge=1,Travel=0,Speed=0;
    int Reaction=0;
    double Start=-1,Now=0;
    FTransform World=FTransform::Identity;
    FTransform Sword=FTransform::Identity,Shield=FTransform::Identity;
    FTransform SwordInHand=FTransform::Identity;
    TSharedPtr<struct FSwordMotion> Motion;
    void Apply(struct FCompactPose& Pose,bool Portrait);
};
