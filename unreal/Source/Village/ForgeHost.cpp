#include "Camp.h"
#include "GameFramework/PlayerState.h"

void ACampMode::Mine(ACamper& Player,FGatherSite& Site)
{
    const auto& Rules=FForgeRules::Get();
    if (!Rules.Valid) return;
    const auto& Skills=Player.Skills;
    const int32 Seat=Player.Slot;
    const double Bonus=FSkillBook::Get().Bonus(Skills.Level(TEXT("mining")));
    auto& Bag=Story.Forge.Open(Seat);
    const bool Ore=Story.HasForge() && Rules.Outcrop.Contains(Site.Id);
    const auto* Lesson=Story.Current();
    // One demonstration for the family. Every other rock uses the miner's own dry spell.
    const bool First=Ore && Lesson && Story.Working(Lesson,Seat) && Lesson->Key==TEXT("outcrop_ore") && Lesson->Score(Seat)==0;
    if (Bag.Geodes<MAX_int32 && (++Bag.Missed>=Rules.Guarantee || First || FMath::FRand()<Rules.Chance+Bonus*Rules.Bonus))
    {
        Bag.Missed=0;
        ++Bag.Geodes;
        auto Data=MakeShared<FJsonObject>();
        Data->SetNumberField(TEXT("geodes"),Bag.Geodes);
        Event(TEXT("geode_found"),Seat,TEXT(""),&Site,Data);
        if (First) Player.ClientNote(TEXT("Tobin    ")+FStoryBook::Get().Task(Lesson->Key)->Line);
        else Player.ClientNote(TEXT("A plain lump fell into your bag."));
    }
    if (Ore)
    {
        int32& Total=Store.Layout.Iron;
        const int32 Amount=FMath::Min(MAX_int32-Total,FMath::RoundToInt(Rules.Iron*(1+Bonus)));
        Total+=Amount;
        auto Data=MakeShared<FJsonObject>();
        Data->SetNumberField(TEXT("amount"),Amount);
        Data->SetNumberField(TEXT("total"),Total);
        Event(TEXT("iron_mined"),Seat,TEXT(""),&Site,Data);
        StoryCredit(Player,TEXT("gather"),TEXT("iron"),Amount);
    }
    StorySync({});
}

void ACampMode::SmithEvent(const TCHAR* Verb,ACamper& Player)
{
    const auto& Bag=Story.Forge.Bag(Player.Slot);
    const auto& Recipe=*Bag.Recipe();
    FGatherSite Site;
    Site.Point=Story.Sites.Find(TEXT("forge"))->Plot().Door;
    Site.Id=Recipe.Id;
    auto Data=MakeShared<FJsonObject>();
    Data->SetNumberField(TEXT("iron"),Store.Layout.Iron);
    Data->SetNumberField(TEXT("work_ms"),Bag.Work);
    if (const auto* Tool=Bag.Tool(Recipe.Id))
    {
        Data->SetStringField(TEXT("maker"),Tool->Maker);
        Data->SetStringField(TEXT("quality"),Tool->Quality);
        Data->SetNumberField(TEXT("spent"),Recipe.Iron);
    }
    Event(Verb,Player.Slot,TEXT(""),&Site,Data);
}

void ACampMode::SmithInput(ACamper& Player,int32 Choice)
{
    const auto* Step=FStoryBook::Get().Task(TEXT("tool_heads"));
    if (!Step || !Step->Place.Near(Player.GetActorLocation())) return;
    auto& Bag=Story.Forge.Open(Player.Slot);
    const auto& Recipes=FForgeRules::Get().Recipes;
    if (!Bag.Holding && (Choice==FSmithBag::Sword || (!Choice && Bag.Reforging())))
    {
        ReforgeStart(Player,Choice!=0);
        return;
    }
    if (Bag.Holding || Choice<0 || Choice>Recipes.Num()) return;
    if (Choice)
    {
        const auto& R=Recipes[Choice-1];
        if (Bag.Tool(R.Id)) { Player.ClientNote(TEXT("Already in your tool belt.")); return; }
        const auto Gate=Player.Skills.Gate(R.Unlock);
        if (!Gate.IsEmpty()) { Player.ClientNote(Gate); return; }
        if (Choice!=Bag.Choice)
        {
            Bag.Work=0;
            Bag.Choice=Choice;
            SmithEvent(TEXT("recipe_selected"),Player);
            StorySync(TEXT("recipe"));
        }
        return;
    }
    const auto* R=Bag.Recipe();
    if (!R) { Player.ClientNote(TEXT("Choose a head with 1 or 2 first.")); return; }
    if (Store.Layout.Iron<R->Iron) { Player.ClientNote(TEXT("Mine iron at the outcrop first.")); return; }
    Bag.Holding=true;
    SmithTime[Player.Slot-1]=Clock();
    SmithEvent(TEXT("hammer_started"),Player);
    StorySync({});
}

void ACampMode::SmithTick(ACamper& Player)
{
    const int32 Seat=Player.Slot;
    auto& Bag=Story.Forge.Open(Seat);
    if (Bag.Reforging()) { ReforgeTick(Player); return; }
    const auto* Recipe=Bag.Recipe();
    const auto* Step=FStoryBook::Get().Task(TEXT("tool_heads"));
    if (!Recipe || !Player.GetPlayerState() || !Step || !Step->Place.Near(Player.GetActorLocation()) ||
        Bag.Tool(Recipe->Id) || Store.Layout.Iron<Recipe->Iron || !Player.Skills.Gate(Recipe->Unlock).IsEmpty())
    {
        StoryRelease(Seat);
        return;
    }
    double& Last=SmithTime[Seat-1];
    const int32 Delta=FMath::FloorToInt((Clock()-Last)*1000.);
    if (Delta<75) return;
    Last+=Delta*.001;
    Bag.Work=FMath::Min(Bag.Work+Delta,Recipe->Millis);
    if (Bag.Work<Recipe->Millis) { StorySync({}); return; }

    // Check and spend at the same instant, even if two hammers land together.
    Store.Layout.Iron-=Recipe->Iron;
    auto* State=GetGameState<ACampState>();
    State->Field=Store.Layout;
    State->Refresh();
    const auto& Rules=FForgeRules::Get();
    const double Chance=FSkillBook::Get().Bonus(Player.Skills.Level(TEXT("smithing")));
    const double Roll=FMath::FRand()-Rules.Master-Chance*Rules.MasterBonus;
    auto& Head=Bag.Tools.AddDefaulted_GetRef();
    Head.Id=Recipe->Id;
    Head.Maker=Player.GetPlayerState()->GetPlayerName();
    Head.Quality=Roll<0?TEXT("Masterwork"):Roll<Rules.Fine+Chance*Rules.FineBonus?TEXT("Fine"):TEXT("Normal");
    SmithEvent(TEXT("tool_forged"),Player);
    Bag.Holding=false;
    Bag.Work=0;
    Bag.Choice=0;
    Story.Forge.Ring=State->StageTime();
    AwardSkill(Player,TEXT("tool_forged"));
    Player.ClientNote(Bag.Tools.Num()==1 ? TEXT("Tobin    ")+Step->Line :
        Head.Quality+TEXT("   ")+Recipe->Name+TEXT("    /    ")+Head.Maker);
    auto* Mark=Story.Find(Step->Key);
    if (Mark && Mark->Owed(Seat)) StoryAdd(Player,*Step,1);
    else StorySync(TEXT("tool"));
}
