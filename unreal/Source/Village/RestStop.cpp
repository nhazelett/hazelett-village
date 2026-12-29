#include "RestStop.h"
#include "Camp.h"
#include "CampScenery.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/World.h"

namespace
{
bool WithinSpot(const ACamper& Player,FVector (*Spot)(const FVector&),double Reach)
{
    const auto* State=Player.GetWorld()->GetGameState<ACampState>();
    const FVector Here=Player.GetActorLocation();
    FVector At;
    return State && Player.bInWood && Here.Z<176. && RestStop::Hearth(*State,Here,At) &&
        FVector::Dist2D(Here,Spot(At))<Reach;
}
FVector FireItself(const FVector& Hearth) { return Hearth; }
}

bool RestStop::Hearth(const ACampState& State,const FVector& Here,FVector& At)
{
    const auto& Run=State.Deep;
    if (!Run.Level || !Run.Lit) return false;
    for (const auto& G:Run.Map().Glades)
    {
        if (G.Kind!=DeepWood::Fire) continue;
        At=FDeepRun::Point(G.At);
        return FVector::Dist2D(Here,At)<=G.Radius+100.;
    }
    return false;
}

FVector RestStop::Pot(const FVector& Hearth) { return Hearth+FVector(-51,-141,0); }
FVector RestStop::Stone(const FVector& Hearth) { return Hearth+FVector(-85,-385,0); }
bool RestStop::AtPot(const ACamper& Player) { return WithinSpot(Player,&FireItself,PotReach); }
bool RestStop::AtStone(const ACamper& Player) { return WithinSpot(Player,&RestStop::Stone,StoneReach); }

bool RestStop::CanSharpen(const ACamper& Player,const FFamilyStory& Story)
{
    return Story.HasKitchen() && Story.Done(TEXT("sharpen")) && AtStone(Player);
}

TArray<FPotItem> RestStop::Carried(const FFamilyStory& Story,int32 Seat)
{
    auto Items=Story.Kitchen.Choices(Story.Hunt,Seat);
    Items.RemoveAll([](const FPotItem& Item){ return Item.Source!=Cooking::Backpack; });
    return Items;
}

bool RestStop::Packed(const TArray<FPotItem>& Order)
{
    return !Order.ContainsByPredicate([](const FPotItem& Item){ return Item.Source!=Cooking::Backpack; });
}

void RestStop::Furnish(ACampState& State,const FVector& Hearth,TArray<UActorComponent*>& Props)
{
    using namespace CampScenery;
    const FVector P=Pot(Hearth),S=Stone(Hearth);
    if (Model(TEXT("SoupKettle")) && Model(TEXT("KettleFrame")))
        for (const TCHAR* Name:{TEXT("SoupKettle"),TEXT("KettleFrame")})
            Props.Add(Piece(State,Name,FTransform(FRotator(0,70,0),P,FVector(.62))));
    else
        Props.Add(Shape(State,TEXT("Cylinder"),P+FVector(0,0,34),{.6,.6,.5},TEXT("3a3d40")));

    // A chopping stump with a worn stone let into the top, and a water pail.
    const FRotator Turn(0,25,0);
    Props.Add(Shape(State,TEXT("Cylinder"),S+FVector(0,0,33),{.52,.52,.66},TEXT("6d4a30")));
    Props.Add(Shape(State,TEXT("Cylinder"),S+FVector(0,0,66.5),{.48,.48,.02},TEXT("b98a5c")));
    Props.Add(Shape(State,TEXT("Cube"),S+FVector(0,0,71),{.42,.15,.08},TEXT("908d83"),Turn));
    Props.Add(Shape(State,TEXT("Cube"),S+FVector(0,0,75.2),{.36,.11,.01},TEXT("bdb7a6"),Turn));
    Props.Add(Shape(State,TEXT("Cylinder"),S+FVector(-48,14,15),{.31,.31,.3},TEXT("845b3d")));
    Props.Add(Shape(State,TEXT("Cylinder"),S+FVector(-48,14,30),{.27,.27,.01},TEXT("65858c")));
}
