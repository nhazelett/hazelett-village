#include "Camp.h"
#include "Engine/World.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "GameFramework/PlayerState.h"

namespace
{
FString CamperName(const ACamper& Player)
{
    if (const auto* PS=Player.GetPlayerState()) return PS->GetPlayerName().Left(64);
    return FString::Printf(TEXT("Player %d"),Player.Slot);
}
double Fortune(const ACamper& Player)
{
    return FSkillBook::Get().Bonus(Player.Skills.Level(TEXT("hunting")));
}
}

void ACampMode::HuntEvent(const TCHAR* Verb,ACamper& Player,const FString& Target,const FVector& At,
    const FString& Detail,int32 Amount)
{
    auto Data=MakeShared<FJsonObject>();
    if (!Detail.IsEmpty()) Data->SetStringField(TEXT("result"),Detail);
    if (Amount) Data->SetNumberField(TEXT("amount"),Amount);
    FGatherSite Site;
    Site.Id=Target;
    const bool Wood=At.X>TrailRules::Offset*.5;
    Data->SetStringField(TEXT("area"),Wood?TEXT("whisperwood"):TEXT("village"));
    Site.Point=At-FVector(Wood?TrailRules::Offset:0.,0,0);
    Event(Verb,Player.Slot,TEXT(""),&Site,Data);
}

bool ACampMode::HunterGift(ACamper& Player,const FStoryTask& Step)
{
    if (!Story.HasHunt() || Player.bInWood) return false;
    auto& H=Story.Hunt;
    auto& A=H.Players[Player.Slot-1];
    if (Step.Key==TEXT("take_sword"))
    {
        A.Owner=CamperName(Player);
        HuntEvent(TEXT("sword_received"),Player,TEXT("iron"),Step.Place.Point);
    }
    else if (Step.Key==TEXT("feather_map"))
    {
        H.Perch=Player.Slot;
        H.Arrival=H.Now;
        for (const auto& Pair:Slots)
            if (auto* P=Cast<ACamper>(Pair.Key->GetPawn()))
                P->ClientNote(TEXT("Mayor Hale    ")+FHuntRules::Get().Welcome);
        HuntEvent(TEXT("pip_landed"),Player,TEXT("feather_map"),Step.Place.Point);
    }
    else if (Step.Key==TEXT("take_bow") && !A.Owner.IsEmpty())
    {
        A.Bow=true;
        HuntEvent(TEXT("bow_received"),Player,TEXT("bow"),Step.Place.Point);
    }
    else if (Step.Key==TEXT("waystone") && A.Bow)
    {
        A.Drawn=false;
        HuntEvent(TEXT("rune_lit"),Player,TEXT("waystone"),Step.Place.Point);
    }
    else return false;
    return true;
}

void ACampMode::HuntInput(ACamper& Player,uint8 Action,FRotator Aim,const FString& Name)
{
    auto* PC=Player.GetController();
    auto* State=GetGameState<ACampState>();
    const int32 Seat=Player.Slot;
    using namespace HuntAction;
    if (!State || !bReady || !PC || !Seat || PC->GetPawn()!=&Player || Slots.FindRef(PC)!=Seat ||
        !Story.HasHunt() || Player.Blade.Down() || Player.Blade.Helping || Player.InOpening() || Player.Crossing() ||
        (Player.Paddling() && Action!=HuntAction::Rename) ||
        Action<Equip || Action>HuntAction::Lock || Name.Len()>24 || Aim.ContainsNaN()) return;
    auto& A=Story.Hunt.Players[Seat-1];
    const auto& R=FHuntRules::Get();
    const double Now=State->StageTime();
    const auto P=Player.GetActorLocation();
    if (A.Owner.IsEmpty() || Player.Blade.Attacking() || Player.Blade.Action==BladeRules::Dodge) return;
    if (Action==Fire)
    {
        if (A.Drawn && A.Bow && Now>=A.LastArrow+R.Reload) HuntShot(Player,Aim.GetNormalized(),Now);
        return;
    }
    if (Now<A.NextInput) return;
    A.NextInput=Now+.16;
    if (Action==HuntAction::Rename)
    {
        if (Name==A.Sword || !FHunt::CleanName(Name)) return;
        A.Sword=Name;
        HuntEvent(TEXT("sword_named"),Player,TEXT("iron"),P,Name);
        Player.ClientNote(A.Owner+TEXT("    /    ")+(A.Sword.IsEmpty()?TEXT("Iron sword"):A.Sword));
        StorySync(TEXT("etch"));
        return;
    }
    if (Action==HuntAction::Lock)
    {
        // The next animal in view, or nothing when this was the only one.
        const auto* Next=Story.Hunt.Ahead(P,Aim.Yaw,Player.bInWood,Story,A.Prey);
        if (!Next && A.Prey.IsEmpty()) return;
        A.Prey=Next?Next->Id:FString();
        if (Next) HuntEvent(TEXT("animal_locked"),Player,Next->Id,Next->At(Now));
        StorySync({});
        return;
    }
    if (Action==Equip)
    {
        if (!A.Bow) return;
        if (A.Contest) FinishTrial(Player);
        A.Drawn=!A.Drawn;
        Player.LeaveFight();
        HuntEvent(TEXT("bow_equipped"),Player,TEXT("bow"),P,A.Drawn?TEXT("ready"):TEXT("away"));
    }
    else if (Action==Enter)
    {
        if (A.Contest) { FinishTrial(Player); return; }
        if (A.Pending) return; // No fresh scorecard in the middle of a return.
        if (Player.bInWood || !Player.GetCharacterMovement()->IsMovingOnGround()) return;
        if (!A.Bow || !FStoryBook::Get().Task(TEXT("take_bow"))->Place.Near(P)) return;
        A.Contest=true;
        A.Points=A.Rounds=0;
        A.Pending=false;
        A.LastTarget=-1;
        A.Start=Now;
        A.Drawn=true;
        Player.LeaveFight();
        const auto& Trial=R.Trial;
        HuntEvent(TEXT("challenge_started"),Player,Trial.Id,P);
        Player.ClientNote(Trial.Host+TEXT("    /    ")+Trial.Name);
    }
    StorySync({});
}

void ACampMode::FinishTrial(ACamper& Player)
{
    auto& A=Story.Hunt.Players[Player.Slot-1];
    if (!A.Contest) return;
    const auto& Trial=FHuntRules::Get().Trial;
    auto& Best=A.Mark;
    const int32 Score=A.Points;
    HuntEvent(TEXT("challenge_ended"),Player,Trial.Id,Player.GetActorLocation(),{},Score);
    if (Score>Best.Score)
    {
        Best.Score=Score;
        HuntEvent(TEXT("record_set"),Player,Trial.Id,Player.GetActorLocation(),{},Score);
    }
    Player.ClientNote(FString::Printf(TEXT("%s    %d    /    Best %d"),*Trial.Name,Score,Best.Score));
    A.Contest=false;
    StorySync(TEXT("challenge"));
}

void ACampMode::PostHit(ACamper& Player,double Now)
{
    using namespace BladeRules;
    if (!Story.HasHunt() || !Player.UsingPost() || !Player.Slot) return;
    const auto P=Player.GetActorLocation();
    const auto& R=FHuntRules::Get();
    auto& H=Story.Hunt;
    auto& A=H.Players[Player.Slot-1];
    const FVector Pole=R.Post(),To=Pole-P;
    const auto& Blade=Player.Blade;
    auto* State=GetGameState<ACampState>();
    State->Clash(P,Slash,Player.Slot,Blade.Action);
    if (To.Size2D()>R.Reach || !Within(Moves[Blade.Action],To.Size2D(),
        FMath::UnwindDegrees(To.Rotation().Yaw-Blade.Facing))) return;
    State->Clash(Pole+FVector(0,0,104),Contact,Player.Slot,Blade.Action);
    if (Now>=H.Spin+R.Turn)
    {
        H.Spin=Now;
        H.Heading=(-To).Rotation().Yaw;
    }
    // Each player can set off one return per revolution, even in a crowd.
    if (A.Pending || Now>=H.Spin+R.Impact) return;
    const auto* M=Story.Focus(Player.Slot);
    const bool Lesson=M && M->Key==TEXT("spin_post") && M->Owed(Player.Slot);
    A.Pending=true;
    HuntEvent(TEXT("post_hit"),Player,TEXT("post"),Pole);
    AwardSkill(Player,TEXT("sword_hit"));
    if (Lesson && A.Hits<R.Hits)
    {
        ++A.Hits;
        StoryAdd(Player,*FStoryBook::Get().Task(M->Key),1);
    }
    else StorySync({});
}

void ACampMode::ResolvePost(ACamper& Player,ACampState& State,double Beat)
{
    using namespace BladeRules;
    const auto& R=FHuntRules::Get();
    auto& A=Story.Hunt.Players[Player.Slot-1];
    const auto& ClockData=Player.BladeClock;
    const auto P=Player.GetActorLocation();
    const auto& Shield=Player.Blade;
    const bool Near=FVector::Dist2D(P,R.Post())<=R.Reach;
    const bool Evade=InRoll(Beat,ClockData.NextRoll,R.RollProtection) &&
        (Near || FVector::Dist2D(ClockData.RollOrigin,R.Post())<=R.Radius);
    const bool Block=Near && !Evade && ((Shield.Action==Guard && Shield.Start<=Beat) ||
        OnBeat(Beat,ClockData.ParryUntil,Parry));
    const auto* Mark=Story.Focus(Player.Slot);
    const auto* Task=FStoryBook::Get().Task(TEXT("spin_post"));
    const bool Credit=Mark && Mark->Key==Task->Key && Mark->Owed(Player.Slot) && ((Block && !A.Block) || (Evade && !A.Roll));
    A.Pending=false;
    if (Block || Evade)
    {
        State.Clash(P,Evade?Skip:Catch,Player.Slot,0);
        if (!Evade || InRoll(Beat,ClockData.NextRoll,PerfectRoll))
            AwardSkill(Player,Evade?TEXT("perfect_dodge"):TEXT("sword_parried"));
        if (Credit)
        {
            if (Block) A.Block=true;
            else A.Roll=true;
        }
    }
    else if (Near)
    {
        Player.Spend(State.StageTime(),FMath::Min(Shield.Energy,float(R.ClipCost)));
        State.Clash(P,Bruise,Player.Slot,R.ClipCost);
        Player.ClientNote(TEXT("Clipped! Block or tap Shift just before the sack comes back."));
    }
    HuntEvent(TEXT("post_return"),Player,TEXT("post"),P,
        Evade?TEXT("roll"):Block?TEXT("block"):Near?TEXT("clip"):TEXT("miss"));
    if (Credit)
    {
        Player.ClientNote(A.Hits==R.Hits && A.Roll && A.Block ? Task->Giver+TEXT("    ")+Task->Line :
            Evade?TEXT("Roll counted!"):TEXT("Block counted!"));
        StoryAdd(Player,*Task,1);
    }
    StorySync({});
}

void ACampMode::HuntTick(ACampState& State,float Dt)
{
    auto& H=Story.Hunt;
    const auto& R=FHuntRules::Get();
    const double Now=State.StageTime();
    const auto* Lesson=FStoryBook::Get().Task(TEXT("watch_hare"));
    bool Dirty=false;
    double BestBonus=0;
    for (const auto& Pair:Slots)
        if (auto* Player=Cast<ACamper>(Pair.Key->GetPawn()))
            BestBonus=FMath::Max(BestBonus,Fortune(*Player));
    if (!Story.HasHunt())
    {
        H.Begin();
        for (auto& Animal:H.Animals) Animal.Spawn(BestBonus);
        H.Resume(Now);
        StorySync(TEXT("trailhead"));
    }
    H.Now=Now;
    for (auto& Animal:H.Animals)
    {
        if (Animal.Gone && Now>=Animal.Reset)
        {
            Animal.Spawn(BestBonus);
            Dirty=true;
        }
        if (!H.Visible(Animal,Story) || !Animal.Kind().Shots) continue;
        // Nothing grazes beside the Old Stump once it stirs. It comes back
        // when the clearing is quiet again.
        const bool Scared=State.Pack.ContainsByPredicate([&](const FThorn& T)
        {
            return T.Boss && T.Life && (T.Phase==BladeRules::Rise?Now-T.At>.3:T.Met && T.Phase!=BladeRules::Nest) &&
                FVector::Dist2D(T.Point,Animal.Home())<1400;
        });
        if (Scared)
        {
            if (!Animal.Away)
            {
                Animal.Spooked=Animal.Changed=Now;
                Animal.Away=true;
                Dirty=true;
            }
            Animal.Reset=FMath::Max(Animal.Reset,Now+R.Return);
            continue;
        }
        if (Animal.Away && !Animal.Wounds && Now>=Animal.Reset)
        {
            Animal.Away=false;
            Animal.Changed=Now;
            Dirty=true;
        }
        if (!Animal.Calm(Now) || Animal.Away) continue;
        for (const auto& Pair:Slots)
        {
            auto* P=Cast<ACamper>(Pair.Key->GetPawn());
            if (!P || P->Crossing() || P->Blade.Down() || P->bInWood!=Animal.Kind().Wood) continue;
            const FVector To=Animal.Home()-P->GetActorLocation();
            const auto Speed=P->GetVelocity();
            if (To.Size2D()>R.Spook || P->GetCharacterMovement()->MaxWalkSpeed<=CampRules::WalkCm ||
                Speed.Size2D()<=CampRules::WalkCm+70 || (Speed.GetSafeNormal2D()|To.GetSafeNormal2D())<R.Cone)
                continue;
            Animal.Spooked=Animal.Changed=Now;
            Animal.Reset=Now+R.Return;
            Animal.Away=true;
            HuntEvent(TEXT("animal_bolted"),*P,Animal.Id,Animal.Home(),TEXT("sprint"));
            if (Animal.Lesson()) P->ClientNote(TEXT("The tracks are fresh. Wait a moment, then walk."));
            Dirty=true;
            break;
        }
    }
    for (const auto& Pair:Slots)
    {
        auto* Player=Cast<ACamper>(Pair.Key->GetPawn());
        if (!Player || !Player->Slot) continue;
        const int32 Seat=Player->Slot;
        auto& A=H.Players[Seat-1];
        if (A.Pending && Now>=H.Spin+R.Impact) ResolvePost(*Player,State,H.Spin+R.Impact);
        if (A.Contest && (Player->Crossing() || Now>=A.Start+R.Trial.Seconds)) FinishTrial(*Player);
        if (A.Drawn && (Player->Crossing() || Player->Blade.Down())) { A.Drawn=false; Dirty=true; }
        FWildlife* Nearest=nullptr;
        double Radius=Lesson->Place.Radius;
        const auto Bit=CampRules::Roster::Bit(Seat);
        if (!A.Prey.IsEmpty())
        {
            const auto* Held=H.Find(A.Prey);
            if (!Held || !H.Visible(*Held,Story) || Player->Crossing() || Player->Blade.Down() ||
                Player->bInWood!=Held->Kind().Wood ||
                FVector::Dist2D(Held->At(Now),Player->GetActorLocation())>FHunt::LetGo)
            {
                A.Prey.Empty();
                Dirty=true;
            }
        }
        // Only the animal you have locked on to. Standing near one teaches nothing.
        for (auto& Animal:H.Animals)
        {
            if (Animal.Id!=A.Prey || A.Contest || Player->Crossing() || Player->Blade.Down() || !Animal.Calm(Now) ||
                !H.Visible(Animal,Story) || (Animal.Studied&Bit) || Player->bInWood!=Animal.Kind().Wood) continue;
            const double Range=FVector::Dist2D(Animal.At(Now),Player->GetActorLocation());
            if (Range<=Radius) { Nearest=&Animal; Radius=Range; }
        }
        const FString Subject=Nearest?Nearest->Id:FString();
        if (Subject!=A.Subject)
        {
            A.Subject=Subject;
            A.Watch=0.;
            Dirty=true;
        }
        if (!Nearest) continue;
        A.Watch+=Dt;
        if (int(A.Watch*6)!=int((A.Watch-Dt)*6)) Dirty=true;
        if (A.Watch<Lesson->Seconds) continue;
        const auto& Kind=Nearest->Kind();
        auto& Page=*H.Find(Kind.Id);
        if (Page.Finder.IsEmpty()) Page.Finder=CamperName(*Player);
        Nearest->Studied|=Bit;
        A.Subject.Empty();
        A.Prey.Empty();
        A.Watch=0.;
        AwardSkill(*Player,TEXT("animal_studied"));
        HuntEvent(TEXT("animal_studied"),*Player,Kind.Id,Nearest->At(Now),Page.Finder);
        Player->ClientNote(Kind.Name+TEXT("   /   Found by ")+Page.Finder+TEXT("    ·    J  Bestiary"));
        if (Nearest->Lesson() && !Story.Done(*Lesson->Key)) StoryAdd(*Player,*Lesson,1);
        else StorySync(TEXT("bestiary"));
    }
    if (Dirty) StorySync({});
}
