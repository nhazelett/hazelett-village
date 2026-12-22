#include "Thorns.h"
#include "Camp.h"
#include "TrailRules.h"
#include "Engine/World.h"

// Creatures of the deep wood. They share the Thornlings' health, warnings and
// hits, so parries, rolls and finishers mean the same thing out here. Only
// the way they move is their own.
namespace
{
using namespace BladeRules;

bool Free(const ACampState& State,const FThorn& T,FVector To)
{
    // Look a shoulder ahead so a wide body stops at the hedge, not inside it.
    const FVector Way=(To-T.Point).GetSafeNormal2D();
    return T.Room(To) && FThorn::Clear(*State.GetWorld(),T.Point,To+Way*T.Girth()*.45);
}

bool Go(const ACampState& State,FThorn& T,FVector To)
{
    To.Z=0;
    if (!Free(State,T,To)) return false;
    T.Point=To;
    return true;
}

double Pace(const FThorn& T)
{
    return T.Kind==DeepWood::Mossback?410.:T.Kind==DeepWood::Wisp?500.:T.Boss?430.:525.;
}

// Mossbacks open with the charge. Everything else keeps the third blow red.
bool Red(const FThorn& T) { return T.Kind==DeepWood::Mossback?T.Pattern==0:T.Pattern==2; }
}

void FThornScene::Populate(ACampState& State,double Now)
{
    if (State.Pack.Num()!=PackSize) return;
    const auto& Run=State.Deep;
    const auto M=Run.Level?DeepWood::Make(uint32(Run.Seed),Run.Level):DeepWood::Map();
    for (int32 I=GladeSize;I<PackSize;++I)
    {
        auto& T=State.Pack[I];
        T=FThorn();
        Steps[I]=FThornClock();
        T.Life=0;
        T.PhaseAt(Gone,Now-Regrow);
        const int32 N=I-GladeSize;
        if (N>=int32(M.Foes.size())) continue;
        const auto& F=M.Foes[N];
        T.Kind=F.Kind;
        T.Boss=F.Kind==DeepWood::Stump;
        T.Stop=uint8(F.Stop+1);
        T.Level=uint8(Run.Level);
        T.Burrow=T.Point=FDeepRun::Point(F.At);
        if (Run.Won(F.Stop)) continue;
        if (F.Hidden) { T.Hidden=true; continue; }
        T.Life=T.MaxLife();
        T.PhaseAt(Nest,Now);
        Steps[I].Next=Now+1.25;
    }
}

void FThornScene::Prowl(ACampState& State,ACampMode& Host,ACamper* const* People,double Now,float Dt)
{
    if (!State.Deep.Level) return;
    for (int32 I=GladeSize;I<State.Pack.Num();++I)
    {
        auto& T=State.Pack[I];
        auto& C=Steps[I];
        if (!T.Wild() || !T.Life) continue;
        const double Time=Now-T.At;
        const bool Boar=T.Kind==DeepWood::Mossback,Light=T.Kind==DeepWood::Wisp;
        if (T.Phase==Rise && Time<RiseTime) continue;

        // Half beaten, the Old Stump calls the two it kept back.
        if (T.Boss && T.Life*2<=T.MaxLife())
            for (int32 J=GladeSize;J<State.Pack.Num();++J)
            {
                auto& Friend=State.Pack[J];
                if (!Friend.Hidden || Friend.Stop!=T.Stop) continue;
                Friend.Hidden=false;
                Friend.Life=Friend.MaxLife();
                Friend.Point=Friend.Burrow;
                Friend.PhaseAt(Nest,Now);
                Steps[J].Next=Now+1.1+.5*(J%2);
                State.Clash(Friend.Point,Turn,0,0);
                State.ForceNetUpdate();
            }

        for (int32 Seat=1;Seat<=CampRules::Capacity;++Seat)
        {
            const auto* Person=People[Seat];
            if (!Person || !Person->bInWood || Person->Blade.Down() || Person->Blade.Waiting ||
                Person->Blade.Action==Dodge) continue;
            const auto Away=T.Point-Person->GetActorLocation();
            if (Away.SizeSquared2D()>=FMath::Square(T.Girth())) continue;
            const FVector Shift=Away.GetSafeNormal2D()*(T.Girth()-Away.Size2D());
            if (Go(State,T,T.Point+Shift)) { C.From+=Shift; C.Goal+=Shift; }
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
                // A charge carries on past the spot where you stood.
                const bool Charge=Boar && T.Spin;
                const FVector To=FMath::Lerp(C.From,C.Goal,FMath::Min(Charge?1./Move.Impact:1.,U/Move.Impact));
                const bool Struck=!Go(State,T,To) && Charge && FVector::DistSquared2D(To,T.Point)>25.;
                if (Struck)
                {
                    // Headfirst into a tree. This is the opening to wait for.
                    if (!C.Contact)
                        Host.BattleEvent(TEXT("foe_attack"),nullptr,FString::Printf(TEXT("local-%d"),T.Target),
                            T.Point,T.Damage(),TEXT("miss"),T.Id(I),true);
                    C.Contact=true;
                    State.Clash(T.Point+FVector(0,0,60),Scatter,T.Target,0);
                    T.Target=0;
                    T.PhaseAt(Stunned,Now);
                    C.Next=Now+Stagger+.5;
                    State.ForceNetUpdate();
                    continue;
                }
                if (!C.Contact && Time>=Move.Contact())
                {
                    C.Contact=true;
                    Land(State,Host,T,I,People[T.Target],Now);
                    State.ForceNetUpdate();
                    if (T.Phase==Stunned) continue;
                }
                if (U<1) continue;
                T.Phase=Hop;
                T.Target=0;
                C.From=T.Point;
                // A Wisp slips off to one side. The others step straight back.
                const double Lean=Light?((I+T.Pattern)%2?52.:-52.):0.;
                C.Goal=T.Point-FRotator(0,T.Yaw+Lean,0).Vector()*(Light?370.:Charge?20.:T.Spin?109.:152.);
                State.ForceNetUpdate();
            }
            const double A=FMath::Clamp((Time-Move.Active-Move.Warning)/.35,0.,1.);
            Go(State,T,FMath::Lerp(C.From,C.Goal,A*(2-A)));
            if (Time<Move.Length()) continue;
            C.Next=Now+(Boar?.85:Light?.55+.2*(I%3):.30);
        }

        ACamper* Nearest=nullptr;
        double Dist=T.Phase==Nest?T.Notice():DeepLeash;
        for (int32 Seat=1;Seat<=CampRules::Capacity;++Seat)
        {
            auto* Person=People[Seat];
            if (!Person || !Person->bInWood || Person->Crossing() || Person->Blade.Down() || Person->Blade.Waiting ||
                Now<Person->BladeClock.Invulnerable) continue;
            const FVector Point=Person->GetActorLocation();
            const double D=FVector::Dist2D(Point,T.Point);
            if (D<Dist && T.Room(Point) && FThorn::Clear(*State.GetWorld(),Point,T.Point))
            {
                Nearest=Person;
                Dist=D;
            }
        }
        if (!Nearest)
        {
            T.Target=0;
            if (FVector::DistSquared2D(T.Burrow,T.Point)>1.)
            {
                if (T.Phase!=Retreat) T.PhaseAt(Retreat,Now);
                if (Now-T.At>8.) T.Point=T.Burrow;
                else
                {
                    T.Yaw=(T.Burrow-T.Point).Rotation().Yaw;
                    Go(State,T,FMath::VInterpConstantTo(T.Point,T.Burrow,Dt,345.));
                }
            }
            else if (T.Phase!=Nest)
            {
                T.Life=T.MaxLife();
                T.PhaseAt(Nest,Now);
            }
            continue;
        }
        if (T.Buried()) { Rouse(State,Host,T,C,*Nearest,I,Now); continue; }
        if (T.Phase==Nest || T.Phase==Rise)
        {
            C.Next=FMath::Max(C.Next,Now+.6+.45*((I-GladeSize)%4));
            State.Clash(T.Point,Turn,Nearest->Slot,0);
        }
        if (T.Phase!=Chase) T.PhaseAt(Chase,Now);
        T.Target=uint8(Nearest->Slot);
        const FVector Dir=(Nearest->GetActorLocation()-T.Point).GetSafeNormal2D();
        const FVector Side(-Dir.Y,Dir.X,0);
        T.Yaw=Dir.Rotation().Yaw;
        T.Spin=Red(T);
        const auto& Move=T.Strike();
        const double Range=T.Range();

        // Two at once on one player, and never two warnings on the same beat.
        int32 Busy=0;
        bool Fresh=false;
        FVector Apart=FVector::ZeroVector;
        for (int32 J=GladeSize;J<State.Pack.Num();++J)
        {
            const auto& Other=State.Pack[J];
            if (J==I || !Other.Life) continue;
            if (Other.Target==T.Target && (Other.Phase==Tell || Other.Phase==Attack))
            {
                ++Busy;
                Fresh|=Now-Other.At<.56;
            }
            const FVector Off=T.Point-Other.Point;
            const double Need=(T.Girth()+Other.Girth())*.9,Gap=Off.Size2D();
            if (Gap<Need) Apart+=Side*(FVector::DotProduct(Side,Off)>0?1.:-1.)*FMath::Min(255.*Dt,Need-Gap);
        }
        // A charge needs a clear run. Close in instead when a trunk is in the way.
        if (Dist<=Range && Now>=C.Next && Busy<2 && !Fresh)
        {
            T.PhaseAt(Tell,Now);
            T.Pattern=uint8((T.Pattern+1)%3);
            C.From=T.Point;
            C.Goal=T.Point+Dir*FMath::Clamp(Dist-T.Girth()*.8,0.,Move.Lunge);
            C.Contact=false;
            State.Clash(T.Point+FVector(0,0,69),Warn,T.Target,T.Spin?2:1);
            State.ForceNetUpdate();
            continue;
        }
        const double Keep=FMath::Min(Range-17.,Boar?700.:Range);
        const double Travel=FMath::Clamp(Dist-Keep,-Dt*(Light?330.:190.),Dt*Pace(T));
        FVector Step=Dir*Travel+Apart;
        if (Light) Step+=Side*FMath::Sin(Now*1.35+I*2.1)*215.*Dt;
        else if (Boar && Dist<900.) Step+=Side*(I%2?1.:-1.)*95.*Dt;
        if (!Go(State,T,T.Point+Step)) Go(State,T,T.Point+Side*(I%2?1.:-1.)*120.*Dt);
    }
}
