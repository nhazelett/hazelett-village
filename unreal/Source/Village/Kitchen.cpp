#include "Kitchen.h"
#include "Story.h"
#include "BladeRules.h"
#include "JsonObjectConverter.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"

const TCHAR* Cooking::First() { return TEXT("first_stew"); }
const TCHAR* Cooking::Unknown() { return TEXT("mystery"); }

const FKitchenRules& FKitchenRules::Get()
{
    static const auto R=[] { FKitchenRules Data; Data.Valid=Data.Load(); return Data; }();
    return R;
}

bool FKitchenRules::Load()
{
    FString Text;
    if (!FFileHelper::LoadFileToString(Text,*(FPaths::ProjectDir()/TEXT("World/cooking.json"))) ||
        !FJsonObjectConverter::JsonObjectStringToUStruct(Text,this,0,0,true) ||
        Format!=1 || Simmer<1 || Simmer>6 || Bake<1 || Bake>6 || Minutes<=0 || Minutes>60 ||
        Refill<=0 || Refill>1 || MysteryRefill<=0 || MysteryRefill>Refill ||
        SaleSeconds<5 || SaleSeconds>600 || ShelfSize<8 || ShelfSize>16 || Regrow<1 || Regrow>600 ||
        RollSeconds<1 || RollSeconds>60 || Basket.IsEmpty() || Berries.Num()!=3 || Recipes.IsEmpty() ||
        Recipes.Num()>64 || !Draft || Apologies.IsEmpty() || Buyers.IsEmpty() || Comment.IsEmpty() ||
        Mystery.IsEmpty() || !FVillagePlan::Get().Inside(CartPark.At()) ||
        SupperTable.At().Size2D()>FVillagePlan::Get().KeepClear) return false;
    TSet<FString> Ids={Cooking::First(),Cooking::Unknown()},Fruit,Titles={Mystery};
    Food.Add(TEXT("Wild berries"));
    for (const auto& Crop:FFarmRules::Get().Crops) Food.Add(Crop.Name);
    for (const auto& K:FHuntRules::Get().Kinds) if (!K.Meat.IsEmpty()) Food.Add(K.Meat);
    for (const auto& B:Berries)
    {
        if (B.Fruit.IsEmpty() || B.Pie.IsEmpty() || B.Model.IsEmpty() || B.Colour.Len()!=6 ||
            Fruit.Contains(B.Fruit) || Titles.Contains(B.Pie) || !FVillagePlan::Get().OnGround(B.At.At(),2900) ||
            FVillagePlan::Get().Inside(B.At.At())) return false;
        Fruit.Add(B.Fruit);
        Titles.Add(B.Pie);
        Food.Add(B.Fruit);
    }
    for (const auto& Item:Basket) if (!FFarmRules::Get().Index(Item)) return false;
    for (const auto& Line:Apologies) if (Line.IsEmpty()) return false;
    for (const auto& Buyer:Buyers) if (Buyer.IsEmpty()) return false;
    for (auto& R:Recipes)
    {
        if (R.Id.IsEmpty() || Ids.Contains(R.Id) || R.Name.IsEmpty() || Titles.Contains(R.Name) ||
            R.Ingredients.IsEmpty() || R.Ingredients.Num()>3) return false;
        for (const auto& Item:R.Ingredients) if (!Food.Contains(Item)) return false;
        R.Ingredients.Sort();
        if (Match(R.Ingredients)!=&R) return false;
        Ids.Add(R.Id);
        Titles.Add(R.Name);
    }
    return true;
}

const FSoupRecipe* FKitchenRules::Match(TArray<FString> Items) const
{
    Items.Sort();
    return Recipes.FindByPredicate([&](const auto& R){return R.Ingredients==Items;});
}
const FBerryPatch* FKitchenRules::Patch(const FString& Fruit) const
{
    return Berries.FindByPredicate([&](const auto& B){return B.Fruit==Fruit;});
}
int32 Cooking::BushAt(const FVector& Here)
{
    const auto& R=FKitchenRules::Get();
    const auto* Step=FStoryBook::Get().Task(TEXT("pie_berries"));
    return R.Berries.IndexOfByPredicate([&](const auto& B){
        return Step && FVector::Dist2D(B.At.At(),Here)<=Step->Place.Radius;});
}

FString FPotItem::Label() const
{
    return Food+(Source==Cooking::Basket ? TEXT("  /  Mags' basket") :
        Source==Cooking::Stock ? TEXT("  /  shared") : TEXT("  /  your bag"));
}

int32 FCook::MaxStamina() const { return BladeRules::Strength+Tastes.Num(); }
const FCook& FVillageKitchen::For(int32 Seat) const
{
    static const FCook Empty;
    return People.IsValidIndex(Seat-1)?People[Seat-1]:Empty;
}

const FRecipeEntry* FVillageKitchen::Recipe(const FString& Id) const
{
    return Book.FindByPredicate([&](const auto& Row){return Row.Id==Id;});
}

TArray<FPotItem> FVillageKitchen::Choices(const FHunt& H,int32 Seat) const
{
    const auto& R=FKitchenRules::Get();
    const auto& P=For(Seat);
    TArray<FPotItem> Out;
    for (const auto& Name:R.Basket) Out.Add({Name,Cooking::Basket});
    auto Add=[&](const FPantry& Bag,int32 Source)
    {
        for (const auto& Stack:Bag.Goods)
        {
            if (!R.Food.Contains(Stack.Item)) continue;
            FPotItem Pick{Stack.Item,Source};
            int32 Used=0;
            for (const auto& Item:P.Pot) if (Item==Pick) ++Used;
            if (Bag.Count(Stack.Item)>Used) Out.AddUnique(Pick);
        }
    };
    Add(H.For(Seat).Bag,Cooking::Backpack);
    Add(P.Fruit,Cooking::Backpack);
    Add(H.Stock,Cooking::Stock);
    return Out;
}

TArray<FString> FVillageKitchen::Contents(int32 Seat) const
{
    TArray<FString> Items;
    for (const auto& Item:For(Seat).Pot) Items.Add(Item.Food);
    return Items;
}

void FVillageKitchen::Write(const TSharedPtr<FJsonObject>& Row) const
{
    if (Open()) Row->SetObjectField(TEXT("kitchen"),FJsonObjectConverter::UStructToJsonObject(*this,0,CPF_Transient));
}

bool FVillageKitchen::Read(const TSharedPtr<FJsonObject>& Row,const FFamilyStory& S)
{
    if (!Row->HasField(TEXT("kitchen"))) return !S.Find(TEXT("push_cart"));
    const auto& R=FKitchenRules::Get();
    const TSharedPtr<FJsonObject>* Data=nullptr;
    if (!R.Valid || !Row->TryGetObjectField(TEXT("kitchen"),Data) ||
        !FJsonObjectConverter::JsonObjectToUStruct((*Data).ToSharedRef(),this,0,CPF_Transient,true) ||
        Format!=1 || !Open() || !S.HasKitchen() || Time<0 || Rolled>Time ||
        (Rolled>=0)!=S.Done(TEXT("push_cart")) || Supper<0 || Supper>Time+R.Simmer ||
        (Supper>0)!=S.Done(TEXT("first_pot")) || Customer<0 || Customer>=R.Buyers.Num() ||
        Book.Num()>R.Recipes.Num()+2 || Shelf.Num()>R.ShelfSize || Sale<0 || Sale>Time+R.SaleSeconds || (Sale>0)==Shelf.IsEmpty()) return false;
    const auto* Baked=S.Find(TEXT("bake_pie"));
    for (const auto& Pie:Shelf)
        if (!People.IsValidIndex(Pie.Seat-1) || !Baked || !Baked->Score(Pie.Seat) || !R.Patch(Pie.Fruit) || Pie.Maker.IsEmpty() ||
            Pie.Maker.Len()>64) return false;
    TSet<FString> Known;
    for (const auto& E:Book)
    {
        if (Known.Contains(E.Id) || E.Title.IsEmpty() || E.Title.Len()>192 || E.Finders.IsEmpty() ||
            E.Finders.Num()>8 || E.Ingredients.IsEmpty()) return false;
        for (const auto& Finder:E.Finders) if (Finder.IsEmpty() || Finder.Len()>64) return false;
        for (const auto& Food:E.Ingredients) if (!R.Food.Contains(Food)) return false;
        if (E.Id==Cooking::First())
        {
            if (!Supper || E.Finders.Num()!=E.Ingredients.Num()) return false;
            // Original contributors are in seat order. Catch-up players
            // may have cooked later and must leave the first entry alone.
            int32 Index=0;
            TArray<FString> Foods;
            for (const auto& Cook:People)
                if (E.Finders.IsValidIndex(Index) && E.Finders[Index]==Cook.Name &&
                    E.Ingredients[Index]==Cook.FirstItem)
                {
                    Foods.AddUnique(Cook.FirstItem);
                    ++Index;
                }
            if (Index!=E.Finders.Num() || E.Title!=FString::Join(Foods,TEXT(" & "))+TEXT(" Stew")) return false;
        }
        else
        {
            const auto* Def=R.Match(E.Ingredients);
            TSet<FString> Names;
            for (const auto& Finder:E.Finders) Names.Add(Finder.ToLower());
            if (E.Ingredients.Num()>3 || Names.Num()!=E.Finders.Num() ||
                (Def?Def->Id!=E.Id || Def->Name!=E.Title:E.Id!=Cooking::Unknown() || E.Title!=R.Mystery)) return false;
        }
        Known.Add(E.Id);
    }
    if (Known.Contains(Cooking::First())!=bool(Supper)) return false;
    if (const auto* Mark=S.Find(TEXT("new_dishes")); Mark && !S.Find(TEXT("pie_berries")) &&
        Mark->Score(1)!=Book.Num()-1) return false;
    for (int32 I=1;I<=8;++I)
    {
        const auto& P=For(I);
        auto Did=[&](const TCHAR* Id){const auto* M=S.Find(Id);return M && M->Score(I)>0;};
        if (P.Name.Len()>64 || P.NewGrowth.Num()!=R.Berries.Num() || !P.Fruit.Valid() || !P.Meals.Valid() ||
            P.Pot.Num()>3 || P.Ready<0 || P.Ready>Time+FMath::Max(R.Simmer,R.Bake) ||
            P.FedUntil<0 || P.FedUntil>Time+120.*R.Minutes || P.Bonus<0 || P.Bonus>R.Refill*2 ||
            ((P.FedUntil>0)!=(P.Bonus>0)) || (P.TrailFood && !P.FedUntil) ||
            P.Sold<0 || P.LastSale.Len()>192 || ((P.Sold>0)==P.LastSale.IsEmpty()) ||
            ((!P.Fruit.Goods.IsEmpty() || !P.Baking.IsEmpty()) && !Did(TEXT("pie_berries")) && !S.Finished) ||
            (P.Sold && !Did(TEXT("bake_pie")) && !S.Finished) ||
            ((P.Pot.Num() || P.Meals.Goods.Num() || P.Tastes.Num()>1) && !S.Finished && !Did(TEXT("bake_pie")) &&
                (!Did(TEXT("taste_stew")) || !S.Find(TEXT("new_dishes")))) ||
            Did(TEXT("first_pot"))!=!P.FirstItem.IsEmpty() ||
            (!P.FirstItem.IsEmpty() && (P.Name.IsEmpty() || !R.Food.Contains(P.FirstItem))) ||
            (P.Ready && P.Baking.IsEmpty() && P.Pot.IsEmpty()) ||
            (!P.Baking.IsEmpty() && (!R.Patch(P.Baking) || !P.Ready || P.Pot.Num()))) return false;
        for (double At:P.NewGrowth) if (At<0 || At>Time+R.Regrow) return false;
        for (const auto& Stack:P.Fruit.Goods) if (!R.Patch(Stack.Item)) return false;
        for (const auto& Stack:P.Meals.Goods) if (!Known.Contains(Stack.Item)) return false;
        for (const auto& Item:P.Pot)
            if (Item.Source<0 || Item.Source>Cooking::Stock || !R.Food.Contains(Item.Food) ||
                (Item.Source==Cooking::Basket && !R.Basket.Contains(Item.Food))) return false;
        TSet<FString> Tasted;
        for (const auto& Id:P.Tastes)
        {
            if (Tasted.Contains(Id) || !Known.Contains(Id)) return false;
            Tasted.Add(Id);
        }
        if (Did(TEXT("taste_stew"))!=Tasted.Contains(Cooking::First()) ||
            (P.Tastes.Num() && P.Tastes[0]!=Cooking::First())) return false;
    }
    return true;
}
