#include "Camp.h"
#include "DeepWood.h"
#include "Loot.h"

// What the Deep Wood leaves behind goes into the sword that won it. Tobin's
// anvil raises the blade one level at a time. The name and the sword stay.

namespace
{
struct FNeed { const TCHAR* Item; int32 Count; };
TArray<FNeed,TInlineAllocator<4>> Needs(int32 Edge)
{
    const auto P=DeepWood::Reforge(Edge+1);
    TArray<FNeed,TInlineAllocator<4>> Result;
    for (const FNeed& N:{FNeed{TEXT("heartwood"),P.Heartwood},FNeed{TEXT("thorns"),P.Thorns},
        FNeed{TEXT("wisp_glow"),P.Glow},FNeed{TEXT("mossback_tusk"),P.Tusk}})
        if (N.Count) Result.Add(N);
    return Result;
}

// Your own pouch first. Goods from before there were pouches are still at the
// stockpile, and anyone can use those.
int32 Have(const FHunt& Hunt,int32 Seat,const FNeed& N)
{
    const int32 Own=Hunt.For(Seat).Pouch.Count(N.Item);
    return Own+FMath::Min(MAX_int32-Own,Hunt.Stock.Count(FLootRules::Get().Name(N.Item)));
}
}

bool FFamilyStory::Reforges(int32 Seat) const
{
    if (!HasForge() || !HasHunt() || !(Finished || Done(TEXT("fell_stump")))) return false;
    const auto& A=Hunt.For(Seat);
    return !A.Owner.IsEmpty() && A.Edge+1<DeepWood::TopLevel;
}

bool FFamilyStory::CanReforge(int32 Seat) const
{
    if (!Reforges(Seat)) return false;
    for (const auto& N:Needs(Hunt.For(Seat).Edge)) if (Have(Hunt,Seat,N)<N.Count) return false;
    return true;
}

TArray<FString> FFamilyStory::ReforgeList(int32 Seat) const
{
    TArray<FString> Lines;
    for (const auto& N:Needs(Hunt.For(Seat).Edge))
        Lines.Add(FString::Printf(TEXT("%s    %d of %d"),*FLootRules::Get().Name(N.Item),
            FMath::Min(Have(Hunt,Seat,N),N.Count),N.Count));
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

void ACampMode::ReforgeStart(ACamper& Player,bool Choose)
{
    auto& Bag=Story.Forge.Open(Player.Slot);
    if (!Story.CanReforge(Player.Slot))
    {
        if (Story.Reforges(Player.Slot))
            Player.ClientNote(TEXT("Tobin    Not enough yet. Everything I need comes out of the Deep Wood."));
        return;
    }
    if (Choose)
    {
        if (Bag.Reforging()) return;
        Bag.Work=0;
        Bag.Choice=FSmithBag::Sword;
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
    if (!Step || !Step->Place.Near(Player.GetActorLocation()) || !Story.CanReforge(Seat))
    {
        StoryRelease(Seat);
        return;
    }
    double& Last=SmithTime[Seat-1];
    const int32 Delta=FMath::FloorToInt32((Clock()-Last)*1000.);
    if (Delta<75) return;
    Last+=Delta*.001;
    Bag.Work=FMath::Min(Bag.Work+Delta,FSmithBag::SwordMillis);
    if (Bag.Work<FSmithBag::SwordMillis) { StorySync({}); return; }

    // Check and spend at the same instant, even if two hammers land together.
    auto& A=Story.Hunt.Players[Seat-1];
    auto Spent=MakeShared<FJsonObject>();
    for (const auto& N:Needs(A.Edge))
    {
        const FString Name=FLootRules::Get().Name(N.Item);
        const int32 Own=FMath::Min(A.Pouch.Count(N.Item),N.Count);
        A.Pouch.Take(N.Item,Own);
        Story.Hunt.Stock.Take(Name,N.Count-Own);
        Spent->SetNumberField(Name,N.Count);
    }
    ++A.Edge;
    Bag.Holding=false;
    Bag.Work=0;
    Bag.Choice=0;
    Story.Forge.Ring=GetGameState<ACampState>()->StageTime();
    FGatherSite Site;
    Site.Id=TEXT("sword");
    Site.Point=Story.Sites.Find(TEXT("forge"))->Plot().Door;
    auto Data=MakeShared<FJsonObject>();
    Data->SetNumberField(TEXT("level"),A.Edge+1);
    Data->SetStringField(TEXT("name"),A.Sword);
    Data->SetObjectField(TEXT("spent"),Spent);
    Event(TEXT("sword_reforged"),Seat,TEXT(""),&Site,Data);
    AwardSkill(Player,TEXT("tool_forged"));
    const FString Name=A.Sword.IsEmpty()?FString(TEXT("Your sword")):A.Sword;
    Player.ClientNote(FString::Printf(TEXT("%s is level %d now."),*Name,A.Edge+1));
    if (A.Edge==1)
        Player.ClientNote(TEXT("Tobin    Heartwood in the grip, thorns along the edge, and a little wisp glow to hold it all together. It's still your sword. It just hits harder."));
    StorySync(TEXT("sword"));
}
