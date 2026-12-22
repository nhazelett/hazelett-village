#include "Spells.h"
#include "Camp.h"
#include "TrailRules.h"
#include "Components/CapsuleComponent.h"
#include "Engine/World.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "GameFramework/Controller.h"

namespace
{
constexpr FSpell Book[]={
    {TEXT("matchstick"),TEXT("destruction"),TEXT("spell_fire"),620.,50.,22},
    {TEXT("whistle"),TEXT("summoning"),TEXT("spell_fox"),950.,180.,18},
    {TEXT("seed"),TEXT("wild"),TEXT("spell_roots"),520.,180.,8},
    {TEXT("candle"),TEXT("trickery"),TEXT("spell_blink"),0.,0.,0},
};
constexpr int32 Schools=int32(UE_ARRAY_COUNT(Book));

// As far as Blink allows, stopping short of a wall, a trunk or a drop.
FVector Landing(const ACamper& Player,FVector Way)
{
    const auto* Shape=Player.GetCapsuleComponent();
    const FVector From=Player.GetActorLocation();
    FCollisionQueryParams Query(TEXT("Blink"),false,&Player);
    FHitResult Wall;
    const FVector To=From+Way*Spells::Blink;
    const bool Hit=Player.GetWorld()->SweepSingleByChannel(Wall,From+FVector(0,0,12),To+FVector(0,0,12),
        FQuat::Identity,ECC_Pawn,FCollisionShape::MakeCapsule(Shape->GetScaledCapsuleRadius(),
        Shape->GetScaledCapsuleHalfHeight()-10.f),Query);
    return Hit?From+Way*FMath::Max(0.,Spells::Blink*Wall.Time-12.):To;
}
}

const FSpell* Spells::Find(const FString& Id)
{
    for (const auto& Row:Book) if (Id==Row.Id) return &Row;
    return nullptr;
}

int32 Spells::Index(const FString& Id)
{
    for (int32 I=0;I<Schools;++I) if (Id==Book[I].Id) return I;
    return INDEX_NONE;
}

const FSpell& Spells::Get(int32 N) { return Book[FMath::Clamp(N,0,Schools-1)]; }

double Spells::Cooldown(int64 Level)
{
    return Rest*(1.-.5*FSkillBook::Get().Bonus(FMath::Max<int64>(0,Level-1)));
}

void ACamper::CastPress()
{
    if (Skills.School.IsEmpty() || InOpening() || Crossing() || InLesson || Rising() || bJournal || bFence || FitView ||
        bTakingNote || !GetController()) return;
    ServerCast(float(GetController()->GetControlRotation().Yaw));
}

void ACamper::ServerCast_Implementation(float Yaw)
{
    if (FMath::IsFinite(Yaw) && !Rising())
        if (auto* Host=GetWorld()->GetAuthGameMode<ACampMode>()) Host->CastSpell(*this,FMath::UnwindDegrees(Yaw));
}

void ACampMode::CastSpell(ACamper& Player,float Yaw)
{
    const int32 Seat=Player.Slot;
    auto* PC=Player.GetController();
    auto* State=GetGameState<ACampState>();
    const auto* Spell=Spells::Find(Player.Skills.School);
    if (!bReady || !Spell || !State || !PC || Slots.FindRef(PC)!=Seat || PC->GetPawn()!=&Player ||
        Player.Crossing() || Player.InOpening() || Player.Blade.Down() || Player.Blade.Attacking() ||
        Story.Phase==FFamilyStory::Sleep || Story.Busy(Seat) ||
        !Player.GetCharacterMovement()->IsMovingOnGround()) return;
    const double Now=Clock(),Stage=State->StageTime();
    if (Now<SpellNext.FindRef(Seat)) return;
    SpellNext.Add(Seat,Now+Spells::Cooldown(Player.Skills.Level(TEXT("magic"))));
    const FVector From=Player.GetActorLocation();
    const FVector Way=FRotator(0,Yaw,0).Vector();
    FVector To=From+Way*FMath::Max(Spell->Reach*.7,300.);
    if (Player.Blade.Waiting) Player.Blade.Waiting=false;

    if (!Spell->Damage)
    {
        const auto Spot=Landing(Player,Way);
        const auto Flat=Spot-FVector(Player.bInWood?TrailRules::Offset:0.,0,0);
        const bool Ground=Player.bInWood?(FMath::Abs(Flat.X)<5800. && FMath::Abs(Flat.Y)<5800.) || Player.DeepGround(Spot):
            Store.Layout.bOpen || FVillagePlan::Get().OnGround(Spot,2950);
        if (Ground && Player.TeleportTo(Spot,Player.GetActorRotation())) To=Player.GetActorLocation();
        else To=From;
        Player.BladeClock.Invulnerable=FMath::Max(Player.BladeClock.Invulnerable,Stage+Spells::Unseen);
    }
    else if (Player.bInWood)
    {
        // Fire takes everything in front. Roots hold everyone close by. The
        // fox goes to the nearest foe and comes straight back.
        const bool Roots=Player.Skills.School==TEXT("seed"),Fox=Player.Skills.School==TEXT("whistle");
        TArray<int32> Near;
        for (int32 I=0;I<State->Pack.Num();++I)
        {
            const auto& T=State->Pack[I];
            const FVector Delta=T.Point-From;
            if (T.Life && Delta.Size2D()<=Spell->Reach+T.Girth() && FThorn::InFight(T.Point) &&
                FMath::Abs(FMath::UnwindDegrees(Delta.Rotation().Yaw-Yaw))<=Spell->Cone &&
                FThorn::Clear(*GetWorld(),T.Point,From)) Near.Add(I);
        }
        Near.Sort([&](int32 A,int32 B)
        {
            return FVector::DistSquared2D(State->Pack[A].Point,From)<FVector::DistSquared2D(State->Pack[B].Point,From);
        });
        if (Fox && Near.Num()>1) Near.SetNum(1);
        if (Near.Num()) To=State->Pack[Near[0]].Point;
        for (int32 I:Near)
        {
            State->Thorns.Harm(*State,*this,Player,I,Spell->Damage,true,Spell->Event,Stage);
            if (Roots && State->Pack[I].Life && !State->Pack[I].Boss)
            {
                State->Pack[I].Target=0;
                State->Pack[I].PhaseAt(BladeRules::Stunned,Stage);
            }
        }
    }
    State->Spell(uint8(Spells::Index(Player.Skills.School)),Seat,From,To);
    State->ForceNetUpdate();
    Player.ForceNetUpdate();
    BattleEvent(TEXT("spell_cast"),&Player,Spell->School,From,0,Spell->Event);
    AwardSkill(Player,TEXT("spell_cast"));
    const auto* Odd=FStoryBook::Get().Task(TEXT("cast_first"));
    if (Player.bInWood && Odd && Odd->Place.Near(From)) StoryCredit(Player,TEXT("do"),TEXT("odd_place"));
    Save(TEXT("spell"));
}

void ACampState::Spell_Implementation(uint8 School,int32 Slot,FVector From,FVector To)
{
    StoryScene.Later.Casts.Add({School,Slot,StageTime(),From,To});
}
