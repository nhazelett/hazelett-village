#include "Thorns.h"
#include "Camp.h"
#include "TrailRules.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "GameFramework/CharacterMovementComponent.h"

FVector FThorn::Home(int Index)
{
    return Index==0 ? FVector(TrailRules::Offset-3175,-312,0) : FVector(TrailRules::Offset-2820,-78,0);
}

FVector FThorn::Stump() { return FVector(TrailRules::Offset+370,960,0); }

void FThorn::Grow(int Index,bool Big)
{
    *this=FThorn();
    Boss=Big;
    Life=MaxLife();
    Point=Den(Index);
}

FString FThorn::Id(int Index) const
{
    if (Boss) return TEXT("old_stump");
    if (Wild()) return FString::Printf(TEXT("%s_%02d"),Kind==DeepWood::Mossback?TEXT("mossback"):
        Kind==DeepWood::Wisp?TEXT("wisp"):TEXT("thornling"),Index+1);
    return Index==0 ? TEXT("thornling_01") : TEXT("thornling_02");
}

bool FThorn::InDeep(FVector P) { return DeepWood::Inside(P.X-TrailRules::Offset,P.Y); }

bool FThorn::InGlade(FVector P)
{
    return P.X>=TrailRules::Offset+BladeRules::SafeEnd &&
        (FVector::DistSquared2D(Home(0),P)<=FMath::Square(BladeRules::Leash) ||
         FVector::DistSquared2D(Stump(),P)<=FMath::Square(BladeRules::StumpReach));
}

bool FThorn::Clear(const UWorld& World,FVector A,FVector B)
{
    A.Z=B.Z=70.;
    return !World.LineTraceTestByObjectType(A,B,FCollisionObjectQueryParams(ECC_WorldStatic));
}

namespace
{
using namespace BladeRules;
FString SeatId(int Slot) { return FString::Printf(TEXT("local-%d"),Slot); }

void Repel(ACampState& State,ACampMode& Host,FThorn& Enemy,int Index,ACamper* Player,double Now)
{
    const auto& Hit=Enemy.Strike();
    const FString Id=Enemy.Id(Index);
    const FString Target=SeatId(Enemy.Target);
    if (!Player || !Player->bInWood || Player->Blade.Down() || Player->Blade.Waiting || Player->Crossing() ||
        Now<Player->BladeClock.Invulnerable || !Enemy.Room(Player->GetActorLocation()))
    {
        Host.BattleEvent(TEXT("foe_attack"),nullptr,Target,Enemy.Point,Enemy.Damage(),TEXT("miss"),Id,Enemy.Spin);
        return;
    }
    auto& Blade=Player->Blade;
    auto& Clock=Player->BladeClock;
    const FVector P=Player->GetActorLocation();
    const double Beat=Enemy.At+Hit.Contact();
    const auto& Rules=FHuntRules::Get();
    const bool Safe=InRoll(Beat,Clock.NextRoll,Rules.Valid?Rules.RollProtection:RollSafe);
    const bool Timed=OnBeat(Beat,Clock.ParryUntil,Parry);
    const double Reach2=FMath::Square(Hit.Reach);
    const bool WouldHit=Safe && FVector::DistSquared2D(Clock.RollOrigin,Enemy.Point)<=Reach2;
    const bool InReach=(FVector::DistSquared2D(P,Enemy.Point)<=Reach2 || WouldHit) &&
        P.Z<176. && FThorn::Clear(*State.GetWorld(),Enemy.Point,P);
    const bool Held=Blade.Action==Guard && Blade.Start<=Beat;
    const auto Outcome=Resolve(InReach,Enemy.Spin,Safe,Timed,Held,Blade.Energy);
    const TCHAR* Names[]={TEXT("miss"),TEXT("hit"),TEXT("parried"),TEXT("blocked"),TEXT("dodged")};
    Host.BattleEvent(TEXT("foe_attack"),Player,Target,Enemy.Point,Enemy.Damage(),Names[Outcome],Id,Enemy.Spin);
    State.Clash(Enemy.Point+FVector(0,0,55),Scratch,Enemy.Target,0);
    switch (Outcome)
    {
    case Deflected:
        Clock.ParryUntil=-1;
        // Finish batting the weapon aside. A click during the deflection
        // is already eligible for the counter, even if the shield is released.
        Clock.Ready=Now+ParryStop;
        Blade.CounterUntil=Now+Counter;
        Blade.Response=!State.Story.Campaign() || Player->Skills.Gate(TEXT("shield_counter")).IsEmpty()?Riposte:0;
        Enemy.PhaseAt(Stunned,Now);
        Enemy.Target=0;
        Host.BattleEvent(TEXT("sword_parried"),Player,Id,P);
        Host.AwardSkill(*Player,TEXT("sword_parried"));
        Host.Save(TEXT("defence"));
        State.Clash(P,Ring,Player->Slot,0);
        break;
    case Blocked:
        Player->Spend(Now,BlockCost);
        Host.BattleEvent(TEXT("sword_blocked"),Player,Id,P,BlockCost);
        State.Clash(P,Catch,Player->Slot,0);
        break;
    case Evaded:
        // Carry the actual answer window with the cosmetic cue.
        // An early roll is still safe. Supply the attacker only for a close call.
        if (!InRoll(Beat,Clock.NextRoll,PerfectRoll))
        {
            State.Clash(P,Skip,Player->Slot,0);
            break;
        }
        State.Clash(P,Skip,Player->Slot,Index+1);
        Blade.CounterUntil=Now+Counter;
        Blade.Response=ReturnCut;
        Host.BattleEvent(TEXT("perfect_dodge"),Player,Id,P);
        Host.AwardSkill(*Player,TEXT("perfect_dodge"));
        Host.Save(TEXT("defence"));
        break;
    case BladeRules::Hit:
    {
        const int32 Blow=Enemy.Blow(State.Story.Hunt.For(Player->Slot).Vest);
        Blade.Life=uint8(FMath::Max(0,int(Blade.Life)-Blow));
        Blade.Hurt=Now;
        if (Blade.Helping)
        {
            Host.BattleEvent(TEXT("help_cancelled"),Player,SeatId(Blade.Helping),P);
            Blade.Helping=0;
        }
        if (Enemy.Spin && Blade.Action==Dodge)
        {
            Player->GetCharacterMovement()->RemoveRootMotionSource(TEXT("ForestStep"));
            Blade.Action=Ready;
        }
        Host.BattleEvent(TEXT("player_hit"),Player,Target,P,Blow,Id,Id);
        State.Clash(P,Bruise,Player->Slot,Blow);
        if (Blade.Down()) Player->Fell(Host,Now);
        Host.Save(TEXT("combat"));
        break;
    }
    default: break;
    }
    Player->ForceNetUpdate();
}

// Never cross a trunk or follow a player through the safe approach to the sign.
void Place(ACampState& State,FThorn& T,FVector P)
{
    P.Z=0;
    if (FThorn::InGlade(P) && FThorn::Clear(*State.GetWorld(),T.Point,P)) T.Point=P;
}
}

void FThornScene::Land(ACampState& State,ACampMode& Host,FThorn& Foe,int32 Index,ACamper* Player,double Now)
{
    Repel(State,Host,Foe,Index,Player,Now);
}

void FThornScene::Update(ACampState& State,ACampMode& Host,double Now,float Dt)
{
    using namespace BladeRules;
    ACamper* People[CampRules::Capacity+1]={};
    bool Occupied=false;
    for (TActorIterator<ACamper> It(State.GetWorld());It;++It)
    {
        if (!CampRules::ValidSlot(It->Slot) || !It->GetController()) continue;
        People[It->Slot]=*It;
        It->BattleTick(Host,State,Now,Dt);
        if (It->bInWood && FThorn::InGlade(It->GetActorLocation())) Occupied=true;
    }
    if (Occupied) { Absent=-1; bReset=false; }
    else if (Absent<0) Absent=Now;
    const bool Hunted=Host.StumpAwake();
    const bool ResetNow=!bReset && Absent>=0 && Now-Absent>=Reset;
    Prowl(State,Host,People,Now,Dt);
    for (int I=0;I<GladeSize;++I)
    {
        auto& T=State.Pack[I];
        auto& C=Steps[I];
        const bool Big=!I && Hunted;
        if (T.Boss!=Big && (T.Phase==Nest || (T.Phase==Gone && Big)))
        {
            T.Grow(I,Big);
            C=FThornClock();
            if (Big) Host.BattleEvent(TEXT("boss_awake"),nullptr,T.Id(I),T.Point);
            State.ForceNetUpdate();
        }
        const FVector Home=T.Den(I);
        const double Time=Now-T.At;
        if (T.Phase==Gone)
        {
            if (Time<Regrow || Occupied) continue;
            T.Grow(I,Big);
            C=FThornClock();
            Host.BattleEvent(T.Boss?TEXT("boss_returned"):TEXT("thornling_returned"),nullptr,T.Id(I),T.Point);
            State.ForceNetUpdate();
            continue;
        }
        if (ResetNow) { T.Grow(I,T.Boss); C=FThornClock(); }
        if (T.Phase==Rise && Time<RiseTime) continue;
        for (const auto* Person:People)
        {
            if (!Person || !Person->bInWood || Person->Blade.Down() || Person->Blade.Waiting ||
                Person->Blade.Action==Dodge) continue;
            const auto Away=T.Point-Person->GetActorLocation();
            const double Girth=T.Girth();
            if (Away.SizeSquared2D()>=Girth*Girth) continue;
            const FVector Shift=Away.GetSafeNormal2D()*(Girth-Away.Size2D());
            const FVector Before=T.Point;
            Place(State,T,T.Point+Shift);
            C.From+=T.Point-Before;
            C.Goal+=T.Point-Before;
        }
        if (T.Phase==Stunned && Time<Stagger) continue;
        if (T.Phase==Tell || T.Phase==Attack || T.Phase==Hop)
        {
            const auto& Move=T.Strike();
            if (Time<Move.Warning) continue;
            if (T.Phase==Tell) { T.Phase=Attack; State.ForceNetUpdate(); }
            const double U=FMath::Clamp((Time-Move.Warning)/Move.Active,0.,1.);
            if (T.Phase==Attack)
            {
                Place(State,T,FMath::Lerp(C.From,C.Goal,FMath::Min(1.,U/Move.Impact)));
                if (!C.Contact && Time>=Move.Contact())
                {
                    C.Contact=true;
                    Repel(State,Host,T,I,People[T.Target],Now);
                    State.ForceNetUpdate();
                    if (T.Phase==Stunned) continue;
                }
                if (U<1) continue;
                T.Phase=Hop;
                T.Target=0;
                C.From=T.Point;
                C.Goal=T.Point-FRotator(0,T.Yaw,0).Vector()*(T.Spin?109.:152.);
                State.ForceNetUpdate();
            }
            const double A=FMath::Clamp((Time-Move.Active-Move.Warning)/.35,0.,1.);
            Place(State,T,FMath::Lerp(C.From,C.Goal,A*(2-A)));
            if (Time<Move.Length()) continue;
            C.Next=Now+.20;
        }
        ACamper* Nearest=nullptr;
        double Dist=T.Phase==Nest?T.Notice():Leash;
        for (auto* Person:People)
        {
            if (!Person || !Person->bInWood || Person->Crossing() || Person->Blade.Down() || Person->Blade.Waiting ||
                Now<Person->BladeClock.Invulnerable) continue;
            const FVector Point=Person->GetActorLocation();
            const double D=FVector::Dist2D(Point,T.Point);
            if (D<Dist && FThorn::InGlade(Point) && FThorn::Clear(*State.GetWorld(),Point,T.Point))
            {
                Nearest=Person;
                Dist=D;
            }
        }
        if (!Nearest)
        {
            T.Target=0;
            if (FVector::DistSquared2D(Home,T.Point)>1.)
            {
                if (T.Phase!=Retreat) T.PhaseAt(Retreat,Now);
                if (Now-T.At>6.) T.Point=Home;
                else
                {
                    T.Yaw=(Home-T.Point).Rotation().Yaw;
                    Place(State,T,FMath::VInterpConstantTo(T.Point,Home,Dt,345.));
                }
            }
            else if (T.Phase!=Nest) { T.Yaw=180; T.PhaseAt(Nest,Now); }
            continue;
        }
        if (T.Buried()) { Rouse(State,Host,T,C,*Nearest,I,Now); continue; }
        if (T.Phase==Nest || T.Phase==Rise)
        {
            C.Next=FMath::Max(C.Next,Now+.59+.49*I);
            State.Clash(T.Point,Turn,Nearest->Slot,0);
        }
        if (T.Phase!=Chase) T.PhaseAt(Chase,Now);
        T.Target=uint8(Nearest->Slot);
        const FVector Dir=(Nearest->GetActorLocation()-T.Point).GetSafeNormal2D();
        T.Yaw=Dir.Rotation().Yaw;
        T.Spin=(T.Pattern==2);
        const auto& Strike=T.Strike();
        const double Range=T.Range();
        const auto& Other=State.Pack[1-I];
        const bool Waiting=Other.Target==T.Target && (Other.Phase==Tell || Other.Phase==Attack) && Now-Other.At<.56;
        if (Dist<=Range && Now>=C.Next && !Waiting)
        {
            T.PhaseAt(Tell,Now);
            T.Pattern=(T.Pattern+1)%3;
            C.From=T.Point;
            C.Goal=T.Point+Dir*FMath::Clamp(Dist-T.Girth(),0.,Strike.Lunge);
            C.Contact=false;
            State.Clash(T.Point+FVector(0,0,69),Warn,T.Target,T.Spin?2:1);
            State.ForceNetUpdate();
            continue;
        }
        const double Travel=FMath::Clamp(Dist-(Range-17.),-Dt*205.,Dt*525.);
        FVector Step=Dir*Travel;
        const double Gap=FVector::Dist2D(T.Point,Other.Point);
        if (Other.Life && Gap<154)
        {
            const FVector Side(-Dir.Y,Dir.X,0);
            const FVector Away=T.Point-Other.Point;
            Step+=Side*(FVector::DotProduct(Side,Away)>0?1.:-1.)*FMath::Min(255.*Dt,154.-Gap);
        }
        Place(State,T,T.Point+Step);
    }
    if (ResetNow) bReset=true;
}

void FThornScene::Swing(ACampState& State,ACampMode& Host,ACamper& Player,double Now)
{
    using namespace BladeRules;
    const auto& Blade=Player.Blade;
    auto AttackMove=Moves[Blade.Action];
    double Skill=1.;
    if (State.Story.Campaign())
    {
        // Every move is there from the first sword. Levels make them hit
        // harder, reach farther and catch more of the crowd.
        auto Open=[&](const TCHAR* Key){ return Player.Skills.Gate(Key).IsEmpty(); };
        Skill=FSkillBook::Get().SwordPower(Player.Skills.Level(TEXT("sword")));
        if (Open(TEXT("sweeping_cuts"))) ++AttackMove.Targets;
        if (Blade.Action==Heavy && Open(TEXT("earth_shaker"))) { AttackMove.Arc=360; AttackMove.Targets=PackSize; }
        if (Blade.Action==Leap && Open(TEXT("storm_leap"))) { AttackMove.Range=AttackMove.Range*7/5; AttackMove.Targets+=2; }
        if (Open(TEXT("long_edge"))) AttackMove.Range=AttackMove.Range*23/20;
        if ((Blade.Action==Light4 && Open(TEXT("whirlwind"))) || Open(TEXT("one_against_all"))) AttackMove.Targets=PackSize;
    }
    const FVector P=Player.GetActorLocation();
    const FString Name(UTF8_TO_TCHAR(AttackMove.Id));
    State.Clash(P,Slash,Player.Slot,Blade.Action);
    int Count=0;
    // The locked foe first, then whoever stands closest.
    TArray<int32> Near;
    for (int32 I=0;I<State.Pack.Num();++I) if (State.Pack[I].Life) Near.Add(I);
    Near.Sort([&](int32 A,int32 B)
    {
        if ((A+1==Blade.Focus)!=(B+1==Blade.Focus)) return A+1==Blade.Focus;
        return FVector::DistSquared2D(P,State.Pack[A].Point)<FVector::DistSquared2D(P,State.Pack[B].Point);
    });
    for (int Order=0;Order<Near.Num() && Count<AttackMove.Targets;++Order)
    {
        const int I=Near[Order];
        auto& T=State.Pack[I];
        FVector Delta=T.Point-P;
        if (!T.Life || P.Z>185 || !FThorn::InFight(P) ||
            !Within(AttackMove,Delta.Size2D(),FMath::UnwindDegrees(Delta.Rotation().Yaw-Blade.Facing)) ||
            !FThorn::Clear(*State.GetWorld(),T.Point,P)) continue;
        ++Count;
        const bool Finish=State.Story.Campaign() && T.Phase==Stunned && Blade.Action==Heavy &&
            Player.Skills.Gate(TEXT("finisher")).IsEmpty();
        const bool Keen=State.Story.HasKitchen() && Player.Skills.KeenUntil>State.Story.Kitchen.Time;
        const double Power=Skill*(State.Story.HasHunt()?DeepWood::Edge(State.Story.Hunt.For(Player.Slot).Edge):1.);
        const int Damage=Finish?(T.Boss || T.Kind==DeepWood::Mossback?
            FMath::Min(FMath::RoundToInt32(StumpFinish*Power),int(T.Life)):T.Life):
            FMath::RoundToInt32(AttackMove.Damage*Power*(Keen?KeenGain:1.));
        const bool Stun=(Blade.Action==Heavy || Blade.Action==Light4 || Blade.Action==Thrust) && !T.Spin;
        Harm(State,Host,Player,I,Damage,Stun,Finish?TEXT("finisher"):Name,Now);
    }
    if (Count) { State.ForceNetUpdate(); Host.Save(TEXT("sword")); }
}

bool FThornScene::Harm(ACampState& State,ACampMode& Host,ACamper& Player,int32 Index,int32 Damage,bool Stun,
    const FString& Name,double Now)
{
    using namespace BladeRules;
    auto& T=State.Pack[Index];
    if (T.Buried() || T.Phase==Rise) return false;
    const FString Id=T.Id(Index);
    const bool Magic=Name.StartsWith(TEXT("spell_"));
    T.Life=FMath::Max(0,T.Life-Damage);
    T.Hurt=Now;
    if (!Magic && Player.Blade.Action==Heavy) Player.BladeClock.SlamHit=true;
    if (!Magic && Player.Blade.Action==Light4 && Player.BladeClock.RunningCut)
    {
        // A sweep can connect on both sides. Pick the actual hit
        // nearest the foot in front, not a closer foe behind us.
        auto& Pick=Player.BladeClock.BootTarget;
        const FVector Plant=Player.GetActorLocation()+FRotator(0,Player.Blade.Facing,0).Vector()*115.;
        if (!Pick || FVector::DistSquared2D(Plant,T.Point)<FVector::DistSquared2D(Plant,State.Pack[Pick-1].Point))
            Pick=uint8(Index+1);
    }
    Host.BattleEvent(Magic?TEXT("spell_hit"):TEXT("sword_hit"),&Player,Id,T.Point,Damage,Name);
    if (!Magic) Host.AwardSkill(Player,TEXT("sword_hit"));
    State.Clash(T.Point+FVector(0,0,65),Contact,Player.Slot,Magic?uint8(Heavy):Player.Blade.Action);
    if (T.Life && (!Stun || T.Boss || T.Phase!=Tell)) return false;
    if (T.Phase==Tell || (T.Phase==Attack && !Steps[Index].Contact))
        Host.BattleEvent(TEXT("foe_attack"),nullptr,SeatId(T.Target),T.Point,T.Damage(),TEXT("interrupted"),Id,T.Spin);
    T.Target=0;
    T.PhaseAt(T.Life?Stunned:Gone,Now);
    if (T.Life) return false;
    State.Clash(T.Point+FVector(0,0,48),Scatter,Player.Slot,0);
    Host.BattleEvent(T.Boss?TEXT("boss_defeated"):T.Kind==DeepWood::Mossback?TEXT("mossback_defeated"):
        T.Kind==DeepWood::Wisp?TEXT("wisp_defeated"):TEXT("thornling_defeated"),&Player,Id,T.Point,0,
        Name==TEXT("finisher")?FString(UTF8_TO_TCHAR(Moves[Heavy].Id)):Name);
    if (T.Wild()) Host.DeepFell(Player,Index);
    return true;
}
