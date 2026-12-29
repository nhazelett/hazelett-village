#include "Camp.h"
#include "RestStop.h"
#include "Engine/World.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "GameFramework/PlayerState.h"

namespace
{
const FStoryTask& Lesson(const TCHAR* Key) { return *FStoryBook::Get().Task(Key); }

bool Take(FPantry& Bag,const FString& Id)
{
    for (int32 I=0;I<Bag.Goods.Num();++I)
        if (Bag.Goods[I].Item==Id)
        {
            if (!--Bag.Goods[I].Count) Bag.Goods.RemoveAt(I);
            return true;
        }
    return false;
}

// Recheck the full order before removing anything. Two cooks can select
// the same last leek, but only the first one to light the stove gets it.
bool Pay(FFamilyStory& S,int32 Seat,const TArray<FPotItem>& Order)
{
    const auto& R=FKitchenRules::Get();
    auto& Fruit=S.Kitchen.People[Seat-1].Fruit;
    auto Source=[&](const FPotItem& Item)->FPantry&
    {
        if (Item.Source==Cooking::Stock) return S.Hunt.Stock;
        return R.Patch(Item.Food)?Fruit:S.Hunt.Players[Seat-1].Bag;
    };
    for (const auto& Item:Order)
    {
        if (Item.Source==Cooking::Basket)
        {
            if (!R.Basket.Contains(Item.Food)) return false;
            continue;
        }
        int32 Need=0;
        for (const auto& Other:Order) if (Item==Other) ++Need;
        if (Source(Item).Count(Item.Food)<Need) return false;
    }
    for (const auto& Item:Order) if (Item.Source!=Cooking::Basket) Take(Source(Item),Item.Food);
    return true;
}
}

void ACampMode::CookEvent(const TCHAR* Verb,int32 Seat,const FString& Food,const FVector& Where,
    const FString& Detail,int32 Amount)
{
    FGatherSite Site;
    Site.Point=Where;
    Site.Id=Food;
    auto Data=MakeShared<FJsonObject>();
    Data->SetStringField(TEXT("item"),Food);
    if (!Detail.IsEmpty()) Data->SetStringField(TEXT("detail"),Detail);
    if (Amount>0) Data->SetNumberField(TEXT("amount"),Amount);
    Event(Verb,Seat,TEXT(""),&Site,Data);
}

void ACampMode::SharePot()
{
    auto& K=Story.Kitchen;
    auto& Entry=K.Book.AddDefaulted_GetRef();
    Entry.Id=Cooking::First();
    TArray<FString> Vegetables;
    for (const auto& P:K.People)
        if (!P.FirstItem.IsEmpty())
        {
            Entry.Finders.Add(P.Name);
            Entry.Ingredients.Add(P.FirstItem);
            Vegetables.AddUnique(P.FirstItem);
        }
    Entry.Title=FString::Join(Vegetables,TEXT(" & "))+TEXT(" Stew");
    K.Supper=K.Time+FKitchenRules::Get().Simmer;
    CookEvent(TEXT("recipe_discovered"),0,Entry.Id,Lesson(TEXT("first_pot")).Place.Point,
        Entry.Title,Entry.Finders.Num());
}

void ACampMode::EatDish(ACamper& Player,const FRecipeEntry& Dish)
{
    auto& K=Story.Kitchen;
    auto& P=K.People[Player.Slot-1];
    const auto& R=FKitchenRules::Get();
    const double Strength=1.+FSkillBook::Get().Bonus(Player.Skills.Level(TEXT("cooking"))-1);
    P.FedUntil=K.Time+60.*R.Minutes*Strength;
    P.Bonus=(Dish.Id==Cooking::Unknown()?R.MysteryRefill:R.Refill)*Strength;
    P.TrailFood=Player.Skills.Gate(TEXT("trail_food")).IsEmpty();
    const bool First=!P.Tastes.Contains(Dish.Id);
    const auto At=Player.GetActorLocation()-FVector(Player.bInWood?TrailRules::Offset:0.,0,0);
    if (First)
    {
        P.Tastes.Add(Dish.Id);
        Player.Blade.Energy+=1;
        Player.ForceNetUpdate();
        CookEvent(TEXT("first_taste"),Player.Slot,Dish.Id,At,Dish.Title,P.MaxStamina());
    }
    CookEvent(TEXT("meal_eaten"),Player.Slot,Dish.Id,At,Dish.Title,FMath::RoundToInt(P.FedUntil-K.Time));
    Player.ClientNote(Dish.Title+(First?TEXT("    +1 stamina for good"):TEXT(""))+TEXT("    Well Fed"));
}

void ACampMode::CookInput(ACamper& Player,uint8 Action,int32 Option,const FString& Food)
{
    const int32 Seat=Player.Slot;
    auto* PC=Player.GetController();
    if (!bReady || !PC || Seat<1 || Seat>8 || Slots.FindRef(PC)!=Seat || PC->GetPawn()!=&Player ||
        !(Story.Present&CampRules::Roster::Bit(Seat)) || !Story.HasKitchen() || !Story.Done(TEXT("stall_3")) ||
        Player.Crossing() || Player.InOpening() || Player.Blade.Down() || Player.Blade.Attacking() ||
        Player.Blade.Action!=BladeRules::Ready || Story.Phase==FFamilyStory::Sleep ||
        !Player.GetCharacterMovement()->IsMovingOnGround() || Clock()<CookNext.FindRef(Seat)) return;
    auto& K=Story.Kitchen;
    auto& P=K.People[Seat-1];
    const auto& R=FKitchenRules::Get();
    const auto* Mark=Story.Focus(Seat);
    if (Story.Busy(Seat) || (Mark && !Story.Working(Mark,Seat))) return;
    const auto Key=Mark && Mark->Owed(Seat)?Mark->Key:FString();
    const auto Here=Player.GetActorLocation();
    const auto& Pot=Lesson(TEXT("first_pot")).Place;
    const bool Trail=Player.bInWood && RestStop::AtPot(Player);
    const bool Stove=Trail || (!Player.bInWood && Pot.Near(Here));
    const FVector Where=Trail?Here-FVector(TrailRules::Offset,0,0):Pot.Point;
    const auto& Oven=Lesson(TEXT("bake_pie")).Place;
    const bool BakingLesson=Key==TEXT("bake_pie");
    const auto* Pie=Story.Find(TEXT("bake_pie"));
    const bool Learned=Story.Finished || (Pie && Pie->Score(Seat));
    const bool Mix=Learned || Key==TEXT("new_dishes");
    CookNext.Add(Seat,Clock()+.12);
    auto Say=[&]() { if (!Lesson(*Key).Line.IsEmpty()) Player.ClientNote(TEXT("Mags    ")+Lesson(*Key).Line); };
    if (Action==Cooking::Eat)
    {
        const auto* Entry=K.Recipe(Food);
        if (!Entry || !Take(P.Meals,Food)) return;
        EatDish(Player,*Entry);
    }
    else if ((Player.bInWood && (!Trail || !Learned)) || P.Ready || !Player.GetPlayerState()) return;
    else if (Action==Cooking::Contribute || Action==Cooking::Add)
    {
        const bool Shared=Action==Cooking::Contribute;
        if (!Stove || (Trail && Shared) || (Shared ? Key!=TEXT("first_pot") : !Mix || P.Pot.Num()>=3)) return;
        const FPotItem Pick{Food,Option};
        if (!(Trail?RestStop::Carried(Story,Seat):K.Choices(Story.Hunt,Seat)).Contains(Pick)) return;
        if (Shared)
        {
            if (!P.FirstItem.IsEmpty() || !Pay(Story,Seat,{Pick})) return;
            P.Name=Player.GetPlayerState()->GetPlayerName().Left(64);
            P.FirstItem=Food;
            CookEvent(TEXT("stew_contributed"),Seat,Food,Pot.Point,Pick.Label());
            AwardSkill(Player,TEXT("dish_cooked"));
            Say();
            PersonalStep(Seat,TEXT("first_pot"));
        }
        else
        {
            P.Pot.Add(Pick);
            CookEvent(TEXT("ingredient_chosen"),Seat,Food,Where,Pick.Label(),P.Pot.Num());
        }
    }
    else if (Action==Cooking::Taste)
    {
        const auto* Dish=K.Recipe(Cooking::First());
        if (Key!=TEXT("taste_stew") || !Pot.Near(Here) || !Dish || K.Time<K.Supper || P.FirstItem.IsEmpty()) return;
        Say();
        EatDish(Player,*Dish);
        PersonalStep(Seat,TEXT("taste_stew"));
    }
    else if (Action==Cooking::Pick)
    {
        if ((!BakingLesson && Key!=TEXT("pie_berries") && !Learned) || !R.Berries.IsValidIndex(Option) ||
            Cooking::BushAt(Here)!=Option || K.Time<P.NewGrowth[Option]) return;
        const auto& B=R.Berries[Option];
        if (Food!=B.Fruit) return;
        P.Fruit.Store(Food,1);
        P.NewGrowth[Option]=K.Time+R.Regrow;
        CookEvent(TEXT("pie_fruit_picked"),Seat,Food,B.At.At());
        if (Key==TEXT("pie_berries"))
        {
            Say();
            PersonalStep(Seat,TEXT("pie_berries"));
        }
        else Player.ClientNote(Food+TEXT("    +1"));
    }
    else if (Action==Cooking::Bake)
    {
        if ((!BakingLesson && !Learned) || !Oven.Near(Here) || !R.Patch(Food) || P.Pot.Num() ||
            !Take(P.Fruit,Food)) return;
        P.Baking=Food;
        P.Ready=K.Time+R.Bake;
        CookEvent(TEXT("pie_started"),Seat,Food,Oven.Point);
    }
    else if (Action==Cooking::Undo && Mix && Stove && P.Pot.Num())
    {
        CookEvent(TEXT("ingredient_removed"),Seat,P.Pot.Last().Food,Where);
        P.Pot.Pop();
    }
    else if (Action==Cooking::Simmer && Mix && Stove && P.Pot.Num())
    {
        // An order started at Mags' pot can hold food that never left home.
        if (Trail && !RestStop::Packed(P.Pot))
        {
            Player.ClientNote(TEXT("Some of that is still at home. Press 2 to take it out."));
            return;
        }
        if (!Pay(Story,Seat,P.Pot))
        {
            Player.ClientNote(TEXT("Someone used the last one. Press 2 to change ingredients."));
            return;
        }
        P.Ready=K.Time+R.Simmer;
        CookEvent(TEXT("pot_started"),Seat,TEXT("pot"),Where,FString::Join(K.Contents(Seat),TEXT(", ")),P.Pot.Num());
    }
    else return;
    StorySync(TEXT("kitchen"));
}

void ACampMode::KitchenTick(float Dt)
{
    auto& K=Story.Kitchen;
    const auto& R=FKitchenRules::Get();
    if (!K.Open())
    {
        K.Arrived=GetGameState<ACampState>()->StageTime();
        K.People.SetNum(8);
        for (auto& P:K.People) P.NewGrowth.Init(0.,R.Berries.Num());
        StorySync({});
    }
    const double Before=K.Time;
    K.Time+=Dt;
    bool Changed=false;
    const auto Stall=FVillagePlan::Get().Lots[TEXT("kitchen")].Door;
    if (K.Shelf.Num() && K.Time>=K.Sale)
    {
        const auto Pie=K.Shelf[0];
        auto& Seller=K.People[Pie.Seat-1];
        const auto& Buyer=R.Buyers[K.Customer];
        Seller.LastSale=Buyer+TEXT(" bought ")+Pie.Maker+TEXT("'s ")+R.Patch(Pie.Fruit)->Pie;
        if (Seller.Sold<MAX_int32) ++Seller.Sold;
        CookEvent(TEXT("pie_sold"),Pie.Seat,Pie.Fruit,Stall,Buyer,Seller.Sold);
        K.Shelf.RemoveAt(0);
        K.Sale=K.Shelf.Num()?K.Time+R.SaleSeconds:0;
        K.Customer=(K.Customer+1)%R.Buyers.Num();
        Changed=true;
        for (const auto& Pair:Slots)
            if (auto* Player=Cast<ACamper>(Pair.Key->GetPawn())) Player->ClientNote(Seller.LastSale);
    }
    for (const auto& Pair:Slots)
    {
        auto* Player=Cast<ACamper>(Pair.Key->GetPawn());
        if (!Player || !K.People.IsValidIndex(Player->Slot-1)) continue;
        const int32 Seat=Player->Slot;
        auto& P=K.People[Seat-1];
        if (P.FedUntil && (K.Time>=P.FedUntil || (Player->Blade.Down() && !P.TrailFood)))
        {
            P.FedUntil=0;
            P.Bonus=0;
            P.TrailFood=false;
            CookEvent(TEXT("well_fed_ended"),Seat,TEXT("meal"),Player->GetActorLocation()-
                FVector(Player->bInWood?TrailRules::Offset:0.,0,0),Player->Blade.Down()?TEXT("down"):TEXT("time"));
            Changed=true;
        }
        if (Before<K.Supper && K.Time>=K.Supper)
            Player->ClientNote(TEXT("Mags    ")+K.Recipe(Cooking::First())->Title+TEXT("!"));
        // Paid work finishes once. A disconnected cook collects their plate,
        // mission credit and XP together when they have a pawn again.
        if (!P.Ready || K.Time<P.Ready || !Player->GetPlayerState()) continue;
        const auto Name=Player->GetPlayerState()->GetPlayerName().Left(64);
        if (!P.Baking.IsEmpty())
        {
            if (K.Shelf.Num()>=R.ShelfSize) continue;
            auto& Pie=K.Shelf.AddDefaulted_GetRef();
            Pie.Seat=Seat;
            Pie.Fruit=P.Baking;
            Pie.Maker=Name;
            if (!K.Sale) K.Sale=K.Time+R.SaleSeconds;
            CookEvent(TEXT("pie_baked"),Seat,Pie.Fruit,Stall,Name,K.Shelf.Num());
            Player->ClientNote(R.Patch(Pie.Fruit)->Pie+TEXT("    /    ")+Name);
            P.Baking.Reset();
            AwardSkill(*Player,TEXT("pie_baked"));
            PersonalStep(Seat,TEXT("bake_pie"));
        }
        else
        {
            const auto Items=K.Contents(Seat);
            const auto* Match=R.Match(Items);
            const FString Id=Match?Match->Id:Cooking::Unknown();
            const FString Title=Match?Match->Name:R.Mystery;
            const FVector At=Player->bInWood?Player->GetActorLocation()-FVector(TrailRules::Offset,0,0):
                Lesson(TEXT("first_pot")).Place.Point;
            const bool Fresh=!K.Recipe(Id);
            if (Fresh)
            {
                auto& Discovery=K.Book.AddDefaulted_GetRef();
                Discovery.Id=Id;
                Discovery.Title=Title;
                Discovery.Ingredients=Items;
                Discovery.Finders.Add(Name);
                CookEvent(TEXT("recipe_discovered"),Seat,Id,At,Title,1);
            }
            P.Meals.Store(Id,1,false,Name,TEXT("pot"));
            CookEvent(TEXT("dish_cooked"),Seat,Id,At,Name,Items.Num());
            const auto* LessonMark=Story.Focus(Seat);
            const bool Teaching=LessonMark && LessonMark->Key==TEXT("new_dishes");
            if (Teaching && !Fresh) Player->ClientNote(TEXT("Already in the book. Try a different mix."));
            else Player->ClientNote(Match || Player->bInWood?Title+TEXT("    /    P   Recipe book"):TEXT("Mags    ")+R.Comment);
            P.Pot.Reset();
            P.Ready=0;
            AwardSkill(*Player,TEXT("dish_cooked"));
            if (Teaching && Fresh) StoryAdd(*Player,Lesson(TEXT("new_dishes")),1);
        }
        P.Ready=0;
        Changed=true;
    }
    if (Changed) StorySync(TEXT("kitchen"));
    else if (FMath::FloorToInt(Before*4)!=FMath::FloorToInt(K.Time*4))
        if (auto* State=GetGameState<ACampState>()) State->Story.Kitchen.Time=K.Time;
}
