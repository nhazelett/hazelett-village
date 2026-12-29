#include "Camp.h"
#include "RestStop.h"
#include "Engine/World.h"
#include "GameFramework/PlayerController.h"

void ACamper::Recipes()
{
    const auto* State=GetWorld()->GetGameState<ACampState>();
    const auto* PC=Cast<APlayerController>(GetController());
    if (!PC || PC->bShowMouseCursor || !State || !State->Story.HasKitchen() || FitView ||
        InOpening() || Crossing() || Blade.Down()) return;
    if (bJournal && TradePage==RecipePage) { Journal(); return; }
    if (!bJournal) Journal();
    TradePage=RecipePage;
    RecipeRow=FMath::Max(0,State->Story.Kitchen.Book.Num()-1);
}

FKitchenUse ACamper::CookUse(const FFamilyStory& S,int32 Key) const
{
    using namespace Cooking;
    if (!S.HasKitchen() || !S.Done(TEXT("stall_3")) || Slot<1 || Slot>8 || BedSide || bFence) return {};
    const auto& K=S.Kitchen;
    const auto& R=FKitchenRules::Get();
    const auto& P=K.For(Slot);
    const auto Here=GetActorLocation();
    const auto* Mark=S.Focus(Slot);
    if (Mark && !S.Working(Mark,Slot)) return {};
    const auto Step=Mark && Mark->Owed(Slot)?Mark->Key:FString();
    const int32 Picked=SelectionKey==Step?Selection:0;
    auto EatFrom=[&](int32 Index)->FKitchenUse
    {
        if (!K.Book.IsValidIndex(Index)) return {};
        const auto& Entry=K.Book[Index];
        return P.Meals.Count(Entry.Id)?FKitchenUse{Eat,0,Entry.Id,TEXT("F   Eat ")+Entry.Title}:FKitchenUse{};
    };
    if (bJournal) return TradePage==RecipePage && !Key?EatFrom(RecipeRow):FKitchenUse{};
    // Out on a trip, a lit fire has a pot of its own.
    const bool Trail=bInWood && RestStop::AtPot(*this);
    if (bInWood && !Trail) return {};
    const auto& Book=FStoryBook::Get();
    // After day 6 a mission can use the pot too. Its step gets the key first.
    if (!Trail && !Step.IsEmpty())
        if (const auto* Task=Book.Task(Step); Task && Task->Day>=7 && Task->Place.Near(Here)) return {};
    const bool Pot=Trail || Book.Task(TEXT("first_pot"))->Place.Near(Here);
    const bool Oven=!Trail && Book.Task(TEXT("bake_pie"))->Place.Near(Here);
    const auto* Baked=S.Find(TEXT("bake_pie"));
    const bool Free=S.Finished || (Baked && Baked->Score(Slot));
    if (Trail && !Free) return {};
    const int32 I=Trail?INDEX_NONE:BushAt(Here);
    if (P.Ready)
    {
        if ((Pot && P.Baking.IsEmpty()) || (Oven && !P.Baking.IsEmpty()))
            return {None,0,{},P.Ready<=K.Time && !P.Baking.IsEmpty()?TEXT("Waiting for a space on the shelf"):
                FString::Printf(TEXT("%s     %.1f s"),P.Baking.IsEmpty()?TEXT("Simmering"):TEXT("Baking"),FMath::Max(0.,P.Ready-K.Time))};
        return {};
    }
    if (I!=INDEX_NONE && (Free || Step==TEXT("pie_berries") || Step==TEXT("bake_pie")))
    {
        const auto& Berry=R.Berries[I];
        if (K.Time<P.NewGrowth[I])
            return {None,0,{},FString::Printf(TEXT("More %s in %d s"),*Berry.Fruit,FMath::CeilToInt32(P.NewGrowth[I]-K.Time))};
        return {Pick,I,Berry.Fruit,TEXT("F   Pick ")+Berry.Fruit};
    }
    if (Oven && (Step==TEXT("bake_pie") || Free))
    {
        if (P.Pot.Num()) return {None,0,{},TEXT("Finish your order at the pot first.")};
        if (P.Fruit.Goods.IsEmpty()) return {None,0,{},TEXT("Pick berries beyond the street.")};
        const auto& Fruit=P.Fruit.Goods[Picked%P.Fruit.Goods.Num()].Item;
        return {Bake,0,Fruit,(P.Fruit.Goods.Num()>1?TEXT("T   Choose     "):TEXT(""))+FString(TEXT("F   Bake "))+R.Patch(Fruit)->Pie};
    }
    if (!Pot) return {};
    if (Step==TEXT("taste_stew"))
    {
        const auto* Supper=K.Recipe(First());
        if (!Supper || K.Time<K.Supper) return {None,0,{},TEXT("The stew is simmering...")};
        return {Taste,0,{},TEXT("F   Taste ")+Supper->Title};
    }
    const bool Mix=Free || Step==TEXT("new_dishes");
    if (!Mix && Step!=TEXT("first_pot")) return {};
    if (Mix && Key==1 && P.Pot.Num()) return {Simmer,0,{},TEXT("1   Simmer")};
    if (Mix && Key==2 && P.Pot.Num()) return {Undo,0,{},TEXT("2   Undo")};
    if (Key) return {};
    if (P.Pot.Num()>=3) return {None,0,{},TEXT("1   Simmer       2   Undo")};
    const auto Items=Trail?RestStop::Carried(S,Slot):K.Choices(S.Hunt,Slot);
    if (Items.IsEmpty())
        return Trail?FKitchenUse{None,0,{},P.Pot.Num()?TEXT("That's all the food in your bag."):TEXT("Nothing in your bag to cook.")}:FKitchenUse{};
    const auto& Pick=Items[Picked%Items.Num()];
    return {Mix?Add:Contribute,Pick.Source,Pick.Food,TEXT("T   Choose      F   Add ")+Pick.Label()};
}

bool ACamper::KitchenPress(int32 Key)
{
    const auto* State=GetWorld()->GetGameState<ACampState>();
    const auto* PC=Cast<APlayerController>(GetController());
    if (!State || !PC || PC->bShowMouseCursor || FitView || InOpening() || Crossing() ||
        !State->Story.HasKitchen()) return false;
    const auto Use=CookUse(State->Story,Key);
    if (Use.Action) ServerCook(Use.Action,Use.Option,Use.Food);
    return Use.Action || !Use.Hint.IsEmpty() || (bJournal && TradePage==RecipePage);
}

void ACamper::ServerCook_Implementation(uint8 Action,int32 Option,const FString& Food)
{
    if (Food.Len()<=96)
        if (auto* Host=GetWorld()->GetAuthGameMode<ACampMode>()) Host->CookInput(*this,Action,Option,Food);
}
