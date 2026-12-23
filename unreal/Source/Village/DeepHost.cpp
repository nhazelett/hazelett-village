#include "Camp.h"
#include "TrailRules.h"
#include "Loot.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "GameFramework/CharacterMovementComponent.h"

namespace
{
using Json=TSharedPtr<FJsonObject>;

bool Whole(const Json& Row,const TCHAR* Key,double Low,double High,double& Out)
{
    return Row->TryGetNumberField(Key,Out) && Out>=Low && Out<=High && Out==FMath::FloorToDouble(Out);
}
}

const DeepWood::Map& FDeepRun::Layout(int32 Seed)
{
    // The trail, trees and pockets never depend on the level.
    static int32 Drawn=0;
    static DeepWood::Map Last=DeepWood::Make(1,1);
    if (Seed && Seed!=Drawn)
    {
        Last=DeepWood::Make(uint32(Seed),1);
        Drawn=Seed;
    }
    return Last;
}

FVector FDeepRun::Point(DeepWood::Spot P,double Z) { return FVector(TrailRules::Offset+P.X,P.Y,Z); }

Json FDeepRun::Snapshot() const
{
    auto Row=MakeShared<FJsonObject>();
    Row->SetNumberField(TEXT("v"),1);
    Row->SetNumberField(TEXT("best"),Best);
    if (!Level) return Row;
    auto Trip=MakeShared<FJsonObject>();
    Trip->SetNumberField(TEXT("seed"),Seed);
    Trip->SetNumberField(TEXT("level"),Level);
    Trip->SetNumberField(TEXT("cleared"),Cleared);
    Trip->SetNumberField(TEXT("picked"),Picked);
    Trip->SetBoolField(TEXT("fire"),Lit);
    TArray<TSharedPtr<FJsonValue>> Rows;
    for (uint32 Bits:Paid) Rows.Add(MakeShared<FJsonValueNumber>(double(Bits)));
    Trip->SetArrayField(TEXT("paid"),Rows);
    Row->SetObjectField(TEXT("trip"),Trip);
    return Row;
}

bool FDeepRun::Restore(const Json& Root)
{
    *this=FDeepRun();
    if (!Root->HasField(TEXT("deep_wood"))) return true;
    const Json *Row=nullptr,*Trip=nullptr;
    double V=0,B=0,S=0,L=0,C=0,P=0;
    bool F=false;
    if (!Root->TryGetObjectField(TEXT("deep_wood"),Row) || !Whole(*Row,TEXT("v"),1,1,V) ||
        !Whole(*Row,TEXT("best"),0,DeepWood::TopLevel,B)) return false;
    if ((*Row)->HasField(TEXT("trip")))
    {
        if (!(*Row)->TryGetObjectField(TEXT("trip"),Trip) || !Whole(*Trip,TEXT("seed"),1,MAX_int32,S) ||
            !Whole(*Trip,TEXT("level"),1,FMath::Min(B+1,double(DeepWood::TopLevel)),L) ||
            !Whole(*Trip,TEXT("cleared"),0,255,C) || !Whole(*Trip,TEXT("picked"),0,3,P) ||
            !(*Trip)->TryGetBoolField(TEXT("fire"),F)) return false;
        // Trips saved before December 23, 2026 paid the stockpile only.
        const TArray<TSharedPtr<FJsonValue>>* Rows=nullptr;
        if ((*Trip)->HasField(TEXT("paid")))
        {
            if (!(*Trip)->TryGetArrayField(TEXT("paid"),Rows) || Rows->Num()!=Payees) return false;
            for (int32 I=0;I<Payees;++I)
            {
                double Bits=0;
                if (!(*Rows)[I]->TryGetNumber(Bits) || !(Bits>=0 && Bits<=MAX_uint32) ||
                    Bits!=FMath::FloorToDouble(Bits)) return false;
                Paid[I]=uint32(Bits);
            }
        }
        Seed=int32(S);
        Level=int32(L);
        Cleared=uint8(C);
        Picked=uint8(P);
        Lit=F;
    }
    Best=int32(B);
    return true;
}

FVector ACamper::DeepLanding(uint8 To,int32 Seed,int32 N)
{
    const auto& M=FDeepRun::Layout(Seed);
    const int32 Col=N%5;
    const double Across=((Col+1)/2)*(Col%2==1?1.:-1.)*102.,Behind=(N/5)*106.;
    if (To==DeepWay::Back)
        return FVector(TrailRules::Offset+DeepWood::GateX-380.-Behind,DeepWood::GateY+Across*.6,93.);
    if (To==DeepWay::Fire)
        for (const auto& G:M.Glades)
            if (G.Kind==DeepWood::Fire)
            {
                // Everyone gets up around the fire, on the side the trail comes in.
                const double A=PI+(N%2?1.:-1.)*((N+1)/2)*.42;
                return FDeepRun::Point({G.At.X+FMath::Cos(A)*260.,G.At.Y+FMath::Sin(A)*260.},93.);
            }
    const auto& Start=M.Glades.front().At;
    return FDeepRun::Point({Start.X+40.-Behind,Start.Y+Across},93.);
}

bool ACamper::DeepGround(FVector Point) const
{
    const auto* State=GetWorld()->GetGameState<ACampState>();
    return State && State->Deep.Level && FThorn::InDeep(Point) &&
        State->Deep.Map().Margin({Point.X-TrailRules::Offset,Point.Y})<-45.;
}

uint8 ACamper::DeepUse(int32* Which) const
{
    const auto* State=GetWorld()->GetGameState<ACampState>();
    if (!State || !bInWood || Blade.Down()) return DeepWay::None;
    const FVector P=GetActorLocation();
    if (P.Z>176.) return DeepWay::None;
    const DeepWood::Spot Here{P.X-TrailRules::Offset,P.Y};
    if (!InDeep())
        return State->DeepOpen() && DeepWood::Far(Here,{DeepWood::GateX,DeepWood::GateY})<DeepWood::Touch ?
            DeepWay::Enter : DeepWay::None;
    const auto& Run=State->Deep;
    if (!Run.Level) return DeepWay::Leave;
    const auto& M=Run.Map();
    const auto &A=M.Glades.front().At,&Z=M.Glades.back().At;
    if (DeepWood::Far(Here,{A.X-DeepWay::In,A.Y})<200.) return DeepWay::Leave;
    if (Run.Won(DeepWood::Stops-1) && DeepWood::Far(Here,{Z.X+DeepWay::Out,Z.Y})<DeepWood::Touch) return DeepWay::Home;
    for (const auto& G:M.Glades)
        if (G.Kind==DeepWood::Fire && DeepWood::Far(Here,G.At)<DeepWay::Hearth) return DeepWay::Rest;
    for (int32 I=0;I<int32(M.Pockets.size());++I)
        if (!(Run.Picked & (1<<I)) && DeepWood::Far(Here,M.Pockets[I].At)<DeepWay::Bush)
        {
            if (Which) *Which=I;
            return DeepWay::Pick;
        }
    return DeepWay::None;
}

bool ACampState::DeepOpen() const
{
    return !Story.Campaign() || Story.Finished || Story.Done(TEXT("fell_stump"));
}

int32 FDeepRun::Hardest() const { return FMath::Min(Best+1,DeepWood::TopLevel); }

int32 ACamper::DeepLevel() const
{
    const auto* State=GetWorld()->GetGameState<ACampState>();
    if (!State) return 0;
    const int32 Top=State->Deep.Hardest();
    return DeepPick?FMath::Clamp(DeepPick,1,Top):Top;
}

// Only while nobody is out there. A trip under way keeps its level.
bool ACamper::DeepChoose(int32 Way)
{
    const auto* State=GetWorld()->GetGameState<ACampState>();
    if (!State || State->Deep.Level || State->Deep.Hardest()<2 || DeepUse()!=DeepWay::Enter) return false;
    DeepPick=FMath::Clamp(DeepLevel()+Way,1,State->Deep.Hardest());
    // Back at the top, keep following it as harder trips open.
    if (DeepPick==State->Deep.Hardest()) DeepPick=0;
    return true;
}

void ACamper::ServerDeep_Implementation(uint8 Use,int32 Level)
{
    auto* Host=GetWorld()->GetAuthGameMode<ACampMode>();
    int32 Which=0;
    if (!Host || !Slot || !GetController() || GetController()->GetPawn()!=this || Crossing() || InOpening() ||
        Blade.Down() || Blade.Attacking() || Blade.Action==BladeRules::Dodge ||
        !GetCharacterMovement()->IsMovingOnGround() || Use==DeepWay::None || DeepUse(&Which)!=Use) return;
    Host->DeepAct(*this,Use,Which,Level);
}

void ACampMode::DeepAct(ACamper& Player,uint8 Use,int32 Which,int32 Level)
{
    auto* State=GetGameState<ACampState>();
    if (!bReady || !State || Slots.FindRef(Player.GetController())!=Player.Slot) return;
    auto& Run=State->Deep;
    const FVector P=Player.GetActorLocation();
    switch (Use)
    {
    case DeepWay::Enter:
        if (!Run.Level)
        {
            Run.Seed=FMath::RandRange(1,MAX_int32-1);
            Run.Level=FMath::Clamp(Level?Level:Run.Hardest(),1,Run.Hardest());
#if !UE_BUILD_SHIPPING
            FParse::Value(FCommandLine::Get(),TEXT("DeepSeed="),Run.Seed);
#endif
            Run.Cleared=Run.Picked=0;
            FMemory::Memzero(Run.Paid);
            Run.Lit=bDeepBusy=false;
            State->Thorns.Populate(*State,State->StageTime());
            BattleEvent(TEXT("deep_trip_started"),&Player,TEXT("deep_wood"),P,Run.Level);
        }
        BattleEvent(TEXT("deep_entered"),&Player,TEXT("deep_wood"),P,Run.Level);
        Player.BeginCrossing(Run.Lit?DeepWay::Fire:DeepWay::Deep);
        break;
    case DeepWay::Leave:
        BattleEvent(TEXT("deep_left"),&Player,TEXT("deep_wood"),P,Run.Level,TEXT("gate"));
        Player.BeginCrossing(DeepWay::Back);
        break;
    case DeepWay::Home:
        BattleEvent(TEXT("deep_left"),&Player,TEXT("deep_wood"),P,Run.Level,TEXT("home"));
        Player.BeginCrossing(DeepWay::Village);
        break;
    case DeepWay::Rest:
    {
        const bool First=!Run.Lit;
        Run.Lit=true;
        for (TActorIterator<ACamper> It(GetWorld());It;++It)
        {
            if (!It->Slot || !It->InDeep() || It->Blade.Down() || FVector::Dist2D(It->GetActorLocation(),P)>DeepWay::Mend) continue;
            It->Blade.Life=uint8(FMath::Min(255,BladeRules::Health+It->Skills.Heart));
            It->Blade.Energy=Story.Kitchen.For(It->Slot).MaxStamina();
            It->ForceNetUpdate();
        }
        State->Clash(P,BladeRules::Mend,Player.Slot,0);
        BattleEvent(First?TEXT("deep_fire_lit"):TEXT("deep_fire_rest"),&Player,TEXT("deep_campfire"),P);
        Player.ClientNote(First?TEXT("The fire is lit. If you fall, you get up here."):TEXT("Rested. Health and stamina are full."));
        break;
    }
    case DeepWay::Pick:
        Run.Picked|=uint8(1<<Which);
        if (Story.HasHunt())
        {
            auto& Bag=Story.Hunt.Players[Player.Slot-1].Bag;
            Bag.Store(TEXT("Wild berries"),3);
            Player.ClientNote(TEXT("Wild berries x3 in your bag"));
            StorySync(TEXT("deep"));
        }
        BattleEvent(TEXT("deep_forage"),&Player,TEXT("Wild berries"),P,3);
        break;
    default: return;
    }
    State->ForceNetUpdate();
    Player.ForceNetUpdate();
    Save(TEXT("deep"));
}

// Everyone out here gets a full set in their own pouch, even from the ground.
// Plain goods go to the village once. A creature never pays anyone twice.
void ACampMode::DeepGain(ACamper& Player,ACampState& State,int32 Index)
{
    // Before the bow lesson there is nowhere to keep any of it.
    if (!Story.HasHunt()) return;
    const auto& T=State.Pack[Index];
    const auto& Rules=FLootRules::Get();
    const auto* Table=Rules.Table(T.Boss?TEXT("old_stump"):T.Kind==DeepWood::Mossback?TEXT("mossback"):
        T.Kind==DeepWood::Wisp?TEXT("wisp"):TEXT("thornling"));
    const int32 Creature=Index-BladeRules::GladeSize;
    if (!Table || Creature<0 || Creature>=32) return;
    auto& Run=State.Deep;
    const uint32 Bit=1u<<Creature;
    FGatherSite Site;
    Site.Id=T.Id(Index);
    TArray<FString> Shared;
    TArray<int32> Added,Now;
    if (!(Run.Paid[0]&Bit))
    {
        Run.Paid[0]|=Bit;
        TArray<TPair<FString,int32>> Goods;
        for (const auto& G:Table->Always)
            if (Rules.Find(G.Item)->Shared()) Goods.Emplace(G.Item,G.Count+(G.Every?T.Level/G.Every:0));
        auto Row=MakeShared<FJsonObject>();
        for (const auto& Item:Goods)
        {
            const FString Name=Rules.Name(Item.Key);
            Story.Hunt.Stock.Store(Name,Item.Value);
            Row->SetNumberField(Name,Item.Value);
            Shared.Add(Name);
            Added.Add(Item.Value);
            Now.Add(Story.Hunt.Stock.Count(Name));
        }
        if (Goods.Num())
        {
            Site.Point=Player.GetActorLocation()-FVector(TrailRules::Offset,0,0);
            auto Data=MakeShared<FJsonObject>();
            Data->SetStringField(TEXT("area"),TEXT("whisperwood"));
            Data->SetObjectField(TEXT("goods"),Row);
            Event(TEXT("deep_loot"),Player.Slot,TEXT(""),&Site,Data);
        }
    }
    for (TActorIterator<ACamper> It(GetWorld());It;++It)
    {
        const int32 Seat=It->Slot;
        if (!Seat || !It->InDeep() || !Story.Hunt.Players.IsValidIndex(Seat-1)) continue;
        if (!(Run.Paid[Seat]&Bit))
        {
            Run.Paid[Seat]|=Bit;
            auto& Hunter=Story.Hunt.Players[Seat-1];
            auto Goods=Rules.Drops(*Table,T.Level,Run.Seed,Creature,Seat,Hunter);
            const FString Found=Rules.Pattern(*Table,Run.Seed,Creature,Seat,Hunter,Goods);
            auto Row=MakeShared<FJsonObject>();
            TArray<FString> Names;
            TArray<int32> Counts,Totals;
            for (const auto& Item:Goods)
            {
                Hunter.Pouch.Store(Item.Key,Item.Value);
                Row->SetNumberField(Item.Key,Item.Value);
                Names.Add(Rules.Name(Item.Key));
                Counts.Add(Item.Value);
                Totals.Add(Hunter.Pouch.Count(Item.Key));
            }
            It->ClientPickup(Names,Counts,Totals,0);
            Site.Point=It->GetActorLocation()-FVector(TrailRules::Offset,0,0);
            auto Data=MakeShared<FJsonObject>();
            Data->SetNumberField(TEXT("v"),1);
            Data->SetStringField(TEXT("area"),TEXT("whisperwood"));
            Data->SetStringField(TEXT("creature"),Table->Creature);
            Data->SetNumberField(TEXT("level"),T.Level);
            Data->SetObjectField(TEXT("goods"),Row);
            Event(TEXT("loot_gained"),Seat,TEXT(""),&Site,Data);
            if (!Found.IsEmpty())
            {
                const auto& Kit=FBuildKit::Get();
                const FString Name=Kit.Patterns[Kit.FindPattern(Found)].Name;
                auto Page=MakeShared<FJsonObject>();
                Page->SetNumberField(TEXT("v"),1);
                Page->SetStringField(TEXT("area"),TEXT("whisperwood"));
                Page->SetStringField(TEXT("pattern"),Found);
                Page->SetStringField(TEXT("creature"),Table->Creature);
                Event(TEXT("pattern_found"),Seat,TEXT(""),&Site,Page);
                It->ClientPickup({Name},{1},{Hunter.Patterns.Num()},2);
                It->ClientNote(FString::Printf(TEXT("You found a building pattern: %s. It's in your building menu for good."),*Name));
            }
        }
        if (Shared.Num()) It->ClientPickup(Shared,Added,Now,1);
    }
    StorySync(TEXT("deep"));
}

void ACampMode::DeepFell(ACamper& Player,int32 Index)
{
    auto* State=GetGameState<ACampState>();
    if (!State || !State->Pack.IsValidIndex(Index)) return;
    const auto& T=State->Pack[Index];
    if (T.Boss)
        for (int32 I=BladeRules::GladeSize;I<State->Pack.Num();++I)
        {
            auto& Friend=State->Pack[I];
            if (I==Index || Friend.Stop!=T.Stop) continue;
            if (Friend.Life) State->Clash(Friend.Point+FVector(0,0,48),BladeRules::Scatter,Player.Slot,0);
            Friend.Life=0;
            Friend.Target=0;
            Friend.Hidden=false;
            Friend.PhaseAt(BladeRules::Gone,State->StageTime());
        }
    DeepGain(Player,*State,Index);
}

void ACampMode::DeepClose(ACampState& State,const TCHAR* Reason)
{
    auto& Run=State.Deep;
    const int32 Level=Run.Level;
    Run.Seed=Run.Level=0;
    Run.Cleared=Run.Picked=0;
    FMemory::Memzero(Run.Paid);
    Run.Lit=bDeepBusy=false;
    State.Thorns.Populate(State,State.StageTime());
    BattleEvent(TEXT("deep_trip_ended"),nullptr,TEXT("deep_wood"),
        FVector(TrailRules::Offset+DeepWood::GateX,DeepWood::GateY,0),Level,Reason);
    State.ForceNetUpdate();
    Save(TEXT("deep"));
}

void ACampMode::DeepTick(ACampState& State)
{
    auto& Run=State.Deep;
    if (!bReady || !Run.Level) return;
    bool Inside=false;
    for (TActorIterator<ACamper> It(GetWorld());It;++It)
        if (It->Slot && It->GetController() && (It->InDeep() || (It->Crossing() &&
            (It->Destination==DeepWay::Deep || It->Destination==DeepWay::Fire)))) Inside=true;
    if (Inside) bDeepBusy=true;
    else if (bDeepBusy)
    {
        // The wood has moved by the next time anyone comes back.
        DeepClose(State,Run.Won(DeepWood::Stops-1)?TEXT("finished"):TEXT("left"));
        return;
    }
    const auto& M=Run.Map();
    for (int32 I=0;I<DeepWood::Stops;++I)
    {
        if (Run.Won(I) || !DeepWood::Fight(M.Glades[I].Kind)) continue;
        const bool Busy=State.Pack.ContainsByPredicate([I](const FThorn& T){ return T.Stop==I+1 && T.Life; });
        if (Busy) continue;
        Run.Cleared|=uint8(1<<I);
        const FVector At=FDeepRun::Point(M.Glades[I].At);
        BattleEvent(TEXT("deep_clearing_won"),nullptr,FString::Printf(TEXT("clearing_%d"),I),At,Run.Level);
        FString Line=TEXT("The brambles pull back from the trail.");
        if (I==DeepWood::Stops-1)
        {
            const bool Harder=Run.Level>Run.Best;
            Run.Best=FMath::Max(Run.Best,Run.Level);
            Line=Harder && Run.Best<DeepWood::TopLevel?
                FString::Printf(TEXT("The Old Stump is down. Level %d of the Deep Wood is open now."),Run.Best+1):
                FString(TEXT("The Old Stump is down. The way home is open."));
            BattleEvent(TEXT("deep_trip_won"),nullptr,TEXT("deep_wood"),At,Run.Level);
        }
        for (TActorIterator<ACamper> It(GetWorld());It;++It)
            if (It->Slot && It->InDeep())
            {
                It->ClientNote(Line);
                if (I!=DeepWood::Stops-1) continue;
                const bool Sword=Story.CanReforge(It->Slot),Vest=Story.CanReforge(It->Slot,FSmithBag::Vest);
                if (Sword || Vest)
                    It->ClientNote(FString::Printf(TEXT("You have what Tobin needs for your %s. Take it to his anvil."),
                        Sword && Vest?TEXT("sword and your trail vest"):Sword?TEXT("sword"):TEXT("trail vest")));
            }
        State.ForceNetUpdate();
        Save(TEXT("deep"));
    }
}
