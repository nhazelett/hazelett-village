#include "LaterDays.h"
#include "Camp.h"
#include "CampScenery.h"
#include "TrailRules.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "GameFramework/Controller.h"
#include "GameFramework/PlayerState.h"

FVector LaterDays::Grindstone()
{
    return FVillagePlan::Get().Lots.FindChecked(TEXT("forge")).Local(360,-250,0);
}

FVector LaterDays::WrenSeat() { return FVector(-262,-86,0); }

FVector LaterDays::Tower() { return FVector(-4850,-1300,0); }

bool LaterDays::AtStone(const FVector& P) { return FVector::Dist2D(P,Grindstone())<=165.; }

bool LaterDays::Visitor(const FString& Name)
{
    return Name==TEXT("Ezgi") || Name==TEXT("The Balloonist") || Name==TEXT("Ambrose");
}

FVector LaterDays::Spot(const FString& Name,const FFamilyStory& Story)
{
    const auto& Book=FStoryBook::Get();
    if (const auto* Now=Story.Current())
        if (const auto* Step=Book.Task(Now->Key); Step && Step->Giver==Name && Step->Stand.Num()) return Step->Stand[0];
    auto Mark=[&](const TCHAR* Key){ const auto* Task=Book.Task(Key); return Task?Task->Place.Point:FVector::ZeroVector; };
    if (Name==TEXT("Ezgi"))
        // On the wagon step until there is something dry to stand on.
        return Mark(TEXT("meet_ezgi"))+(Story.Done(TEXT("stones_c"))?FVector(23,-72+StepOut,StoneTop):FVector(23,-72,38));
    if (Name==TEXT("The Balloonist")) return Mark(TEXT("meet_balloon"))+FVector(-70,-60,0);
    return Mark(TEXT("meet_ambrose"))+FVector(25,125,0);
}

void LaterDays::Floor(ACampState& State)
{
    const auto* Lot=State.Story.Sites.Find(TEXT("pavilion"));
    if (State.StageFloor.Num() || !State.Story.Campaign() || !Lot || Lot->Stage<2) return;
    const auto& Plot=Lot->Plot();
    // The model is round, a little ahead of the middle of its lot. The steps
    // are walked as a slope, so nobody catches a foot on them.
    constexpr double Ahead=45,Wide=370,Run=160;
    const double Slope=FMath::RadiansToDegrees(FMath::Atan2(Stage,Run));
    const FVector Middle=Plot.Local(Ahead,0,0);
    State.StageFloor.Add(CampScenery::Block(State,TEXT("StageFloor"),TEXT("Cylinder"),Middle+FVector(0,0,Stage*.5),
        FVector(Wide*.02,Wide*.02,Stage*.01)));
    const FRotator Down(-Slope,Plot.Facing,0);
    auto* Steps=CampScenery::Block(State,TEXT("StageSteps"),TEXT("Cube"),
        Plot.Local(460,0,Stage*.5)-Down.RotateVector(FVector(0,0,10)),FVector(FMath::Sqrt(Run*Run+Stage*Stage)*.01,2.2,.2));
    Steps->SetWorldRotation(Down);
    State.StageFloor.Add(Steps);
    if (!State.HasAuthority()) return;
    // Anybody standing where the floor goes up is set down in front of it.
    for (TActorIterator<ACamper> It(State.GetWorld());It;++It)
        if (It->GetActorLocation().Z<Stage+60 && FVector::Dist2D(It->GetActorLocation(),Middle)<Wide+150)
            It->SetActorLocation(Plot.Local(640,FMath::Clamp(It->GetActorLocation().X-Plot.Centre.X,-150.,150.),
                It->GetActorLocation().Z+4),false,nullptr,ETeleportType::TeleportPhysics);
}

bool ACampMode::StumpAwake() const
{
    if (!Story.Campaign() || Story.Day<8) return false;
    // Hunted on day 8. After the tutorial it grows back like the rest.
    if (Story.Finished) return Story.Done(TEXT("fell_stump"));
    const auto* Mark=Story.Current();
    const auto* Step=Mark?FStoryBook::Get().Task(Mark->Key):nullptr;
    return Step && Step->Key==TEXT("fell_stump") && Story.HasLesson(*Step);
}

void ACampMode::StumpFelled(ACamper& Player)
{
    if (!Player.Skills.Heart)
    {
        Player.Skills.Heart=BladeRules::StumpHeart;
        Player.Blade.Life=uint8(FMath::Min(255,int(Player.Blade.Life)+BladeRules::StumpHeart));
        BattleEvent(TEXT("boss_first"),&Player,TEXT("old_stump"),Player.GetActorLocation(),BladeRules::StumpHeart);
        const auto& Sword=Story.Hunt.For(Player.Slot).Sword;
        Player.ClientNote(FString::Printf(TEXT("+%d health for good. %s"),BladeRules::StumpHeart,
            *(Sword.IsEmpty()?FString(TEXT("Your sword")):Sword))+TEXT(" remembers this."));
        Player.ForceNetUpdate();
    }
    StoryCredit(Player,TEXT("defeat"),TEXT("old_stump"));
    Save(TEXT("boss"));
}

void ACamper::FreshBlade()
{
    Blade=FBladeState();
    Blade.Life=uint8(FMath::Min(255,BladeRules::Health+Skills.Heart));
}

void ACampMode::Sharpen(ACamper& Player)
{
    Player.Skills.KeenUntil=Story.Kitchen.Time+BladeRules::KeenSeconds;
    Player.ForceNetUpdate();
    BattleEvent(TEXT("blade_sharpened"),&Player,TEXT("grindstone"),Player.GetActorLocation(),int32(BladeRules::KeenSeconds));
    Player.ClientNote(FString::Printf(TEXT("Keen edge    Hits harder for %d minutes"),int32(BladeRules::KeenSeconds/60)));
}

// Only real numbers go on a ribbon. Hale has something kind to say about a
// table with nothing on it yet.
FString ACampMode::FairResult(ACamper& Player,const FString& Entry) const
{
    const int32 Seat=Player.Slot;
    if (Entry==TEXT("vegetable"))
    {
        int32 Grams=Story.Farm.Trophy;
        if (Story.Farm.People.IsValidIndex(Seat-1))
            for (int32 Best:Story.Farm.People[Seat-1].Best) Grams=FMath::Max(Grams,Best);
        return Grams?FString::Printf(TEXT("%.1f kg on the big scale"),Grams*.001):FString(TEXT("The scale was very impressed"));
    }
    if (Entry==TEXT("pie"))
    {
        const auto& Cook=Story.Kitchen.For(Seat);
        return Cook.Sold?FString::Printf(TEXT("%d sold already, and Mags asked for the recipe"),Cook.Sold):
            FString(TEXT("Mags had two slices. For accuracy"));
    }
    if (Entry==TEXT("blade"))
    {
        FString Best;
        for (const auto& Tool:Story.Forge.Bag(Seat).Tools)
            if (Best.IsEmpty() || Tool.Quality==TEXT("masterwork") ||
                (Tool.Quality==TEXT("fine") && Best!=TEXT("masterwork"))) Best=Tool.Quality;
        return Best==TEXT("masterwork")?TEXT("Masterwork. Tobin nodded. Twice"):
            Best==TEXT("fine")?TEXT("Fine work. Tobin nodded. Once"):TEXT("Honest work. Tobin said so out loud");
    }
    const int32 Score=Story.Hunt.For(Seat).Mark.Score;
    return Score?FString::Printf(TEXT("%d points at Wren's Mark"),Score):FString(TEXT("Wren says the haystack never saw it coming"));
}

// What the finished step gives the player who did it. Every reward is written
// down before the story moves on, so a reload can never pay twice.
void ACampMode::LaterGift(ACamper& Player,const FStoryTask& Step,int32 Pick)
{
    auto& Skills=Player.Skills;
    const FString Choice=Step.OptionIds.IsValidIndex(Pick-1)?Step.OptionIds[Pick-1]:FString();
    if (Step.Key==TEXT("eat_well"))
    {
        if (const auto* Dish=Story.Kitchen.Recipe(Cooking::First())) EatDish(Player,*Dish);
    }
    else if (Step.Key==TEXT("sharpen")) Sharpen(Player);
    else if (Step.Key==TEXT("thumbprint")) AwardSkill(Player,TEXT("tool_forged"));
    else if (Step.Key==TEXT("take_oath"))
    {
        const auto* Craft=FVillageSkills::TradeOf(Choice);
        if (!Craft) return;
        Skills.Specialty=Craft;
        StoryEvent(TEXT("oath_taken"),Player.Slot,Choice,&Step,0,Pick);
        const auto* PS=Player.GetPlayerState();
        Player.ClientNote(FString::Printf(TEXT("%s the %s"),PS?*PS->GetPlayerName():TEXT("You are"),Skills.Title()));
    }
    else if (Step.Key==TEXT("enter_fair"))
    {
        StoryEvent(TEXT("ribbon_won"),Player.Slot,Choice,&Step,0,Pick);
        Player.ClientNote(TEXT("Blue ribbon    ")+FairResult(Player,Choice));
    }
    else if (Step.Key==TEXT("sell_one"))
    {
        // One thing, made here, with a name on it. Better tools fetch more.
        int32 Price=30;
        for (const auto& Tool:Story.Forge.Bag(Player.Slot).Tools)
            Price=FMath::Max(Price,Tool.Quality==TEXT("masterwork")?60:Tool.Quality==TEXT("fine")?45:30);
        Skills.Hazels+=Price;
        StoryEvent(TEXT("item_sold"),Player.Slot,TEXT("balloonist"),&Step,Price);
        Player.ClientNote(FString::Printf(TEXT("+%d Hazels"),Price));
    }
    else if (Step.Key==TEXT("pick_object"))
    {
        const auto* Spell=Spells::Find(Choice);
        if (!Spell) return;
        Skills.School=Choice;
        StoryEvent(TEXT("school_chosen"),Player.Slot,Spell->School,&Step,0,Pick);
    }
    Player.ForceNetUpdate();
}
