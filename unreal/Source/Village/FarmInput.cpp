#include "Camp.h"
#include "RestStop.h"
#include "Engine/World.h"
#include "GameFramework/PlayerController.h"

namespace
{
const FFamilyStory* Available(const ACamper& P)
{
    auto* PC=Cast<APlayerController>(P.GetController());
    auto* State=P.GetWorld()->GetGameState<ACampState>();
    return PC && !PC->bShowMouseCursor && P.Slot>0 && !P.bInWood && !P.bFence && !P.bJournal && !P.Paddling() &&
        !P.InOpening() && !P.Crossing() && State && State->Story.HasFarm()?&State->Story:nullptr;
}
}

FFarmUse ACamper::GardenUse(const FFamilyStory& S,bool Lesson) const
{
    if (!S.HasFarm() || Slot<1 || Slot>8 || Paddling()) return {};
    const auto& R=FFarmRules::Get();
    const auto& F=S.Farm;
    const auto& P=F.People[Slot-1];
    const auto& Bag=S.Hunt.For(Slot).Bag;
    const auto* M=S.Focus(Slot);
    const auto Here=GetActorLocation();
    auto Near=[&](FVector At){ return FVector::Dist2D(Here,At)<=R.Reach && FMath::Abs(Here.Z-92.-At.Z)<125.; };
    const auto Key=M && M->Owed(Slot)?M->Key:FString();
    auto Choice=[&](int32 N){return SelectionKey==Key?Selection%N:0;};
    const auto* Bed=F.Nearest(Here,GetControlRotation().Yaw);
    if (Lesson)
    {
        if (BedSide)
            return {MovingBed?Garden::Move:Garden::Place,MovingBed,BedSide,
                FString::Printf(TEXT("F   %s %d x %d garden"),MovingBed?TEXT("Move"):TEXT("Place"),BedSide,BedSide)};
        if (Key==TEXT("sow_pouch")) return {Garden::Sow,P.FirstBed,0,TEXT("F   Plant your mystery seed")};
        if (Key==TEXT("first_splash")) return {Garden::Water,P.FirstBed,0,TEXT("F   Water the whole garden")};
        if (Key==TEXT("pull_roots")) return {Garden::Pull,P.FirstBed,0,TEXT("F   Harvest your garden")};
        if (Key==TEXT("raise_crow")) return {Garden::Raise,0,0,TEXT("F   Build the scarecrow")};
        if (Key==TEXT("dress_crow"))
        {
            const auto Items=Garden::Gifts(S,Slot);
            if (Items.IsEmpty()) return {};
            const int32 I=Choice(Items.Num());
            return {Garden::Dress,0,I,TEXT("T   Choose    F   Give ")+Items[I].Item};
        }
        if (Key==TEXT("mend_hat"))
            return {Garden::Hat,0,0,F.Nibble>=0 && GetWorld()->GetGameState<ACampState>()->StageTime()-F.Nibble<R.ChewSeconds?
                TEXT("Buttons! That was his hat."):TEXT("F   Make a new hat")};
        if (Key==TEXT("show_harvest"))
        {
            if (F.Winner && !F.People[F.Winner-1].Harvest)
                return {Garden::Pull,F.People[F.Winner-1].FirstBed,0,TEXT("F   Pull the Prize for your friend")};
            return {Garden::Carry,0,0,TEXT("F   Put the harvest on display")};
        }
        return {};
    }
    if (P.Delivery.Goods.Num() && Near(Garden::Delivery(S,Slot)))
    {
        const auto I=Choice(P.Delivery.Goods.Num());
        const auto& Item=P.Delivery.Goods[I];
        return {Garden::Claim,0,I,FString::Printf(TEXT("T   Choose     E   Collect %s x%d"),*Item.Item,Item.Count)};
    }
    const auto& Plan=FVillagePlan::Get();
    if (S.Phase!=FFamilyStory::Sleep && Near(Plan.Board) &&
        GetControlRotation().Vector().GetSafeNormal2D().Dot((Plan.Board-Here).GetSafeNormal2D())>.87)
        return {Garden::ReadBoard,0,0,TEXT("E   Read the garden board")};
    const auto Bin=Plan.Basket;
    // A camper petting Baxter or chopping beside the hearth should never
    // give away a vegetable by mistake. Look at the shared crate to offer it.
    if (S.Done(TEXT("show_harvest")) && Near(Bin) &&
        GetControlRotation().Vector().GetSafeNormal2D().Dot((Bin-Here).GetSafeNormal2D())>.82)
    {
        TArray<int32> Food;
        for (int32 I=0;I<Bag.Goods.Num();++I)
            if (R.Index(Bag.Goods[I].Item)) Food.Add(I);
        if (Food.Num())
        {
            const int32 I=Food[Choice(Food.Num())];
            const auto& Item=Bag.Goods[I];
            return {Garden::Donate,0,I,TEXT("T   Choose     E   Share one    /    ")+Item.Origin+TEXT(" ")+Item.Item};
        }
    }
    if (Bed)
    {
        const bool Mine=Bed->Owner==Slot;
        const auto& Grower=F.People[Bed->Owner-1];
        if (Bed->Grown()) return {Garden::Pull,Bed->Id,0,TEXT("E   Harvest for ")+Grower.Name};
        if (Bed->Plants && !Bed->Watered) return {Garden::Water,Bed->Id,0,TEXT("E   Water for ")+Grower.Name};
        if (Mine && !Bed->Plants)
        {
            if (Bed->Id==P.FirstBed && !P.Harvest) return {Garden::Sow,Bed->Id,0,TEXT("E   Plant your mystery seed")};
            TArray<int32> Seeds;
            for (int32 I=1;I<=R.Crops.Num();++I) if (Bag.Count(R.Seed(I))) Seeds.Add(I);
            if (!Seeds.Num()) return {Garden::None,0,0,TEXT("Look for seeds in the berry bushes.")};
            const int32 I=Seeds[Choice(Seeds.Num())];
            return {Garden::Sow,Bed->Id,I,FString::Printf(TEXT("T   Choose     E   Plant %d %s"),
                FMath::Min(Bag.Count(R.Seed(I)),Bed->Side*Bed->Side),*R.Seed(I))};
        }
    }
    if (S.Done(TEXT("show_harvest")))
        for (int32 I=0;I<F.Picked.Num();++I)
            if (Near(R.Bush(I)) && F.Picked[I]<FMath::FloorToInt(F.Day))
                return {Garden::Pick,I,0,TEXT("E   Pick wild berries   /   Look for seeds")};
    if (const auto* State=GetWorld()->GetGameState<ACampState>())
        if (const int32 Id=Garden::RipeWheat(S,State->Works,Here,State->Field.bOpen))
            return {Garden::Reap,Id,0,TEXT("E   Cut wheat")};
    return {};
}

bool ACamper::GardenPress(bool Lesson)
{
    const auto* S=Available(*this);
    if (!S || FitView) return false;
    const auto Use=GardenUse(*S,Lesson);
    if (!Use.Action) return false;
    // This is the same read-only journal page, with no host state to change.
    if (Use.Action==Garden::ReadBoard)
    {
        Journal();
        if (bJournal) TradePage=GardenPage;
        return true;
    }
    ServerFarm(Use.Action,Use.Id,Use.Option);
    if (Use.Action==Garden::Place || Use.Action==Garden::Move) BedSide=MovingBed=0;
    return true;
}

void ACamper::GardenChoice()
{
    if (bJournal)
    {
        const auto* State=GetWorld()->GetGameState<ACampState>();
        if (State && State->Story.HasKitchen() && TradePage==RecipePage)
        {
            RecipeRow=(RecipeRow+1)%FMath::Max(1,State->Story.Kitchen.Book.Num());
            return;
        }
        if (State && State->Story.HasFarm()) TradePage=TradePage==GardenPage?0:GardenPage;
        return;
    }
    const auto* S=Available(*this);
    // The pot at a rest stop picks its food with the same key.
    if (!S && RestStop::AtPot(*this) && !Crossing() && !InOpening())
        if (const auto* State=GetWorld()->GetGameState<ACampState>(); State && State->Story.HasKitchen()) S=&State->Story;
    if (!S || FitView) return;
    const auto* M=S->Focus(Slot);
    const auto Key=M && M->Owed(Slot)?M->Key:FString();
    Selection=(SelectionKey==Key && Selection<MAX_int32)?Selection+1:1;
    SelectionKey=Key;
}

void ACamper::GardenSize()
{
    const auto* S=Available(*this);
    if (!S || FitView) return;
    if (!S->Done(TEXT("show_harvest"))) return;
    if (MovingBed) { MovingBed=BedSide=0; return; }
    const auto& Sizes=FFarmRules::Get().Sizes;
    const int32 Current=BedSide;
    BedSide=0;
    for (const auto& Size:Sizes)
        if (Size.Side>Current && Size.Building<=Skills.Level(TEXT("building"))) { BedSide=Size.Side; break; }
}

void ACamper::GardenMove()
{
    const auto* S=Available(*this);
    if (!S || FitView || !S->Done(TEXT("show_harvest"))) return;
    if (MovingBed) { MovingBed=BedSide=0; return; }
    const auto* B=S->Farm.Nearest(GetActorLocation(),GetControlRotation().Yaw);
    if (!B || B->Owner!=Slot) return;
    MovingBed=B->Id;
    BedSide=B->Side;
}

void ACamper::GardenPack()
{
    const auto* S=Available(*this);
    if (!S || FitView || BedSide) return;
    const auto* B=S->Farm.Nearest(GetActorLocation(),GetControlRotation().Yaw);
    if (B && B->Owner==Slot && !B->Plants) ServerFarm(Garden::Pack,B->Id,0);
}

void ACamper::ServerFarm_Implementation(uint8 Action,int32 Id,int32 Option)
{
    if (auto* Host=GetWorld()->GetAuthGameMode<ACampMode>()) Host->FarmInput(*this,Action,Id,Option);
}
