#include "Camp.h"
#include "DeepWood.h"
#include "Loot.h"

// What the Deep Wood leaves behind goes into the sword that won it, and into
// the vest worn there. Tobin's anvil raises either one a level at a time.

namespace
{
struct FNeed { const TCHAR* Item; int32 Count; };
using FBill=TArray<FNeed,TInlineAllocator<4>>;
FBill Needs(const FArcher& A,int32 Gear)
{
    if (Gear==FSmithBag::Vest)
        return {{TEXT("moss_hide"),DeepWood::Vest.Hide},{TEXT("bramble_fiber"),DeepWood::Vest.Fiber}};
    const auto P=DeepWood::Reforge(A.Edge+1);
    FBill Result;
    for (const FNeed& N:{FNeed{TEXT("heartwood"),P.Heartwood},FNeed{TEXT("thorns"),P.Thorns},
        FNeed{TEXT("wisp_glow"),P.Glow},FNeed{TEXT("mossback_tusk"),P.Tusk}})
        if (N.Count) Result.Add(N);
    return Result;
}
}

int32 FHunt::Carries(int32 Seat,const FString& Id) const
{
    const int32 Own=For(Seat).Pouch.Count(Id);
    return Own+FMath::Min(MAX_int32-Own,Stock.Count(FLootRules::Get().Name(Id)));
}

void FHunt::Spend(int32 Seat,const FString& Id,int32 Count)
{
    auto& Pouch=Players[Seat-1].Pouch;
    const int32 Own=FMath::Min(Pouch.Count(Id),Count);
    Pouch.Take(Id,Own);
    Stock.Take(FLootRules::Get().Name(Id),Count-Own);
}

bool FFamilyStory::Reforges(int32 Seat,int32 Gear) const
{
    if (!HasForge() || !HasHunt() || !(Finished || Done(TEXT("fell_stump")))) return false;
    const auto& A=Hunt.For(Seat);
    return !A.Owner.IsEmpty() && (Gear==FSmithBag::Vest?A.Vest:A.Edge)+1<DeepWood::TopGear;
}

bool FFamilyStory::CanReforge(int32 Seat,int32 Gear) const
{
    if (!Reforges(Seat,Gear)) return false;
    for (const auto& N:Needs(Hunt.For(Seat),Gear)) if (Hunt.Carries(Seat,N.Item)<N.Count) return false;
    return true;
}

TArray<FString> FFamilyStory::ReforgeList(int32 Seat,int32 Gear) const
{
    TArray<FString> Lines;
    for (const auto& N:Needs(Hunt.For(Seat),Gear))
        Lines.Add(FString::Printf(TEXT("%s    %d of %d"),*FLootRules::Get().Name(N.Item),
            FMath::Min(Hunt.Carries(Seat,N.Item),N.Count),N.Count));
    return Lines;
}

bool FPantry::Take(const FString& Item,int32 Amount)
{
    if (Amount<0 || Count(Item)<Amount) return false;
    for (int32 I=Goods.Num()-1;I>=0 && Amount;--I)
    {
        if (Goods[I].Item!=Item) continue;
        const int32 Used=FMath::Min(Amount,Goods[I].Count);
        Amount-=Used;
        Goods[I].Count-=Used;
        if (!Goods[I].Count) Goods.RemoveAt(I);
    }
    return true;
}

void ACampMode::ReforgeStart(ACamper& Player,int32 Choose)
{
    auto& Bag=Story.Forge.Open(Player.Slot);
    const int32 Gear=Choose?Choose:Bag.Choice;
    if (!Story.CanReforge(Player.Slot,Gear))
    {
        if (Story.Reforges(Player.Slot,Gear))
            Player.ClientNote(TEXT("Tobin    Not enough yet. Everything I need comes out of the Deep Wood."));
        return;
    }
    if (Choose)
    {
        if (Bag.Choice==Gear) return;
        Bag.Work=0;
        Bag.Choice=Gear;
        StorySync({});
        return;
    }
    Bag.Holding=true;
    SmithTime[Player.Slot-1]=Clock();
    StorySync({});
}

void ACampMode::ReforgeTick(ACamper& Player)
{
    const int32 Seat=Player.Slot;
    auto& Bag=Story.Forge.Open(Seat);
    const auto* Step=FStoryBook::Get().Task(TEXT("tool_heads"));
    if (!Step || !Step->Place.Near(Player.GetActorLocation()) || !Story.CanReforge(Seat,Bag.Choice))
    {
        StoryRelease(Seat);
        return;
    }
    double& Last=SmithTime[Seat-1];
    const int32 Delta=FMath::FloorToInt32((Clock()-Last)*1000.);
    if (Delta<75) return;
    Last+=Delta*.001;
    Bag.Work=FMath::Min(Bag.Work+Delta,FSmithBag::GearMillis);
    if (Bag.Work<FSmithBag::GearMillis) { StorySync({}); return; }

    // Check and spend at the same instant, even if two hammers land together.
    auto& A=Story.Hunt.Players[Seat-1];
    const bool Vest=Bag.Choice==FSmithBag::Vest;
    auto Spent=MakeShared<FJsonObject>();
    for (const auto& N:Needs(A,Bag.Choice))
    {
        Story.Hunt.Spend(Seat,N.Item,N.Count);
        // The sword's receipt has always used names. The vest's uses ids.
        Spent->SetNumberField(Vest?FString(N.Item):FLootRules::Get().Name(N.Item),N.Count);
    }
    const int32 Level=++(Vest?A.Vest:A.Edge)+1;
    Bag.Holding=false;
    Bag.Work=0;
    Bag.Choice=0;
    Story.Forge.Ring=GetGameState<ACampState>()->StageTime();
    FGatherSite Site;
    Site.Id=Vest?TEXT("trail_vest"):TEXT("sword");
    Site.Point=Story.Sites.Find(TEXT("forge"))->Plot().Door;
    auto Data=MakeShared<FJsonObject>();
    if (Vest) Data->SetNumberField(TEXT("v"),1);
    Data->SetNumberField(TEXT("level"),Level);
    if (!Vest) Data->SetStringField(TEXT("name"),A.Sword);
    Data->SetObjectField(TEXT("spent"),Spent);
    Event(Vest?TEXT("vest_raised"):TEXT("sword_reforged"),Seat,TEXT(""),&Site,Data);
    AwardSkill(Player,TEXT("tool_forged"));
    if (Vest)
    {
        Player.ClientNote(FString::Printf(TEXT("Your trail vest is level %d now."),Level));
        if (A.Vest==1)
            Player.ClientNote(TEXT("Tobin    Moss hide on the outside, bramble fiber on the inside. Wear it under whatever you like. Things will hit you just as often, but it won't hurt as much."));
        StorySync(TEXT("vest"));
        return;
    }
    const FString Name=A.Sword.IsEmpty()?FString(TEXT("Your sword")):A.Sword;
    Player.ClientNote(FString::Printf(TEXT("%s is level %d now."),*Name,Level));
    if (A.Edge==1)
        Player.ClientNote(TEXT("Tobin    Heartwood in the grip, thorns along the edge, and a little wisp glow to hold it all together. It's still your sword. It just hits harder."));
    StorySync(TEXT("sword"));
}
