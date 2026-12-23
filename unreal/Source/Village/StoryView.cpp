#include "Camp.h"
#include "ValleyLife.h"
#include "TrailRules.h"
#include "CampScenery.h"
#include "Engine/Canvas.h"
#include "EngineUtils.h"
#include "Engine/World.h"
#include "Engine/Engine.h"
#include "Components/StaticMeshComponent.h"
#include "GameFramework/PlayerController.h"

void FStoryScene::Refresh(ACampState& State)
{
    const auto& Story=State.Story;
    const auto* Day=Story.Page();
    if (!Day || !CampScenery::Visible(State)) return;
    const auto* Mark=Story.Current();
    const auto* Step=Mark?FStoryBook::Get().Task(Mark->Key):nullptr;
    const auto Night=Story.Phase==FFamilyStory::Night || Story.Phase==FFamilyStory::Sleep;
    const float Light=Story.WaitingForWagon()?.37f+.08f*(Step?Step->Number:0):Step?.065f*(Step->Number-1):0.f;
    State.SetNight(Night?1.f:Story.Phase==FFamilyStory::Dusk?.46f:Light);
    Village.Refresh(State);
    if (!Day->Practice)
    {
        Hunting.Edge(State);
        OpeningDays.Show(State);
        if (Story.HasForge()) Smithy.Show(State);
        if (Story.HasFarm()) Garden.Show(State);
        if (Story.HasKitchen()) Kitchen.Show(State);
        return;
    }
    FString Name=FString::FromInt(Day->Number)+Story.PhaseName()+(Mark?Mark->Key:TEXT(""));
    const auto* Colours=Story.Find(TEXT("choose_colour"));
    if (Colours) for (int32 Pick:Colours->Picks) Name+=FString::FromInt(Pick);
    const auto* Hoist=Story.Find(TEXT("hoist_line"));
    const float Raised=Hoist?Hoist->Score(1)/float(FMath::Max(1,Hoist->Need)):0.f;
    if (Shown==Name)
    {
        if (Step && Hoist && !Hoist->Closed && Parts.Num() && Parts.Last().IsValid())
            Parts.Last()->SetWorldLocation(Step->Place.Point+FVector(0,50,40+110*Raised));
        return;
    }
    Shown=Name;
    for (const auto& Part:Parts) if (Part.IsValid()) Part->DestroyComponent();
    Parts.Reset();
    auto Block=[&](const TCHAR* Type,FVector P,FVector Size,const TCHAR* Hue)
    {
        Parts.Add(CampScenery::Shape(State,Type,P,Size,Hue));
    };
    Block(TEXT("Cube"),Day->Bed.Point+FVector(0,0,4),{1.6,1.15,.06},TEXT("326866"));
    Block(TEXT("Cube"),Day->Bed.Point+FVector(58,0,11),{.3,.8,.1},TEXT("f8d39d"));
    if (Day->Number!=90) return;
    const auto* Pole=FStoryBook::Get().Task(TEXT("light_pole"));
    if (Pole)
    {
        const auto Here=Pole->Place.Point;
        Block(TEXT("Cube"),Here+FVector(0,0,90),{.1,.1,1.8},TEXT("805633"));
        Block(TEXT("Cube"),Here+FVector(0,25,180),{.12,.69,.1},TEXT("aa7241"));
        if (Colours)
        {
            constexpr const TCHAR* Dyes[]={TEXT("febd4e"),TEXT("61bcde"),TEXT("e65370")};
            for (int32 I=0;I<Colours->Picks.Num();++I)
            {
                const int32 Pick=Colours->Picks[I];
                if (Pick>=1 && Pick<=3)
                    Block(TEXT("Cube"),Here+FVector(0,11+I*8,162),{.026,.056,.29},Dyes[Pick-1]);
            }
        }
        if (Story.Find(Pole->Key) && Story.Find(Pole->Key)->Closed)
        {
            Block(TEXT("Sphere"),Here+FVector(0,50,146),{.44,.44,.52},TEXT("ffa435"));
            Block(TEXT("Cylinder"),Here+FVector(0,50,172),{.29,.29,.08},TEXT("6c3623"));
        }
    }
    if (!Step) return;
    const auto At=Step->Place.Point;
    if (Step->Key==TEXT("hoist_line"))
    {
        Block(TEXT("Cube"),At+FVector(0,50,99),{.022,.022,1.6},TEXT("86552f"));
        Block(TEXT("Cylinder"),At+FVector(0,50,40+110*Raised),{.26,.26,.18},TEXT("f7ba6b"));
        Parts.Last()->SetMobility(EComponentMobility::Movable);
    }
    else if (Step->Kind==TEXT("study") || Step->Kind==TEXT("defeat"))
    {
        const bool Bird=Step->Kind==TEXT("study");
        Block(TEXT("Sphere"),At+FVector(0,0,105),{.25,.45,.3},Bird?TEXT("5399a6"):TEXT("734544"));
        for (int32 I:{-1,1})
            Block(TEXT("Sphere"),At+FVector(21*I,0,114),{.38,.25,.09},Bird?TEXT("a2dacb"):TEXT("e1ae42"));
        if (Bird) Block(TEXT("Cube"),At+FVector(0,22,111),{.06,.15,.06},TEXT("f7aa40"));
    }
    else if (Step->Target==TEXT("mat"))
    {
        Block(TEXT("Cube"),At+FVector(0,0,3),{1.2,.81,.04},TEXT("c68a47"));
        Block(TEXT("Cylinder"),At+FVector(0,0,17),{.21,.21,.28},TEXT("fdce68"));
    }
}

void ACampHUD::DrawStory(const ACampState& State,const ACamper& Camper)
{
    if (Camper.InDeep()) return;
    const auto& Story=State.Story;
    const auto* Page=Story.Page();
    if (!Page) return;
    const auto* Mark=Story.Focus(Camper.Slot);
    const auto* Step=Mark?FStoryBook::Get().Task(Mark->Key):nullptr;
    const int32 Bit=CampRules::Roster::Bit(Camper.Slot);
    const bool Rest=Story.Phase==FFamilyStory::Night;
    const auto* Goal=Step ? &Step->Place : Rest ? &Page->Bed : nullptr;
    FStoryPlace Pile;
    int32 Load=Story.Sites.Load(Camper.Slot);
    if (Step && Step->Day==5 && Story.HasFarm())
    {
        Pile=Step->Place;
        Pile.Point=Garden::Target(Story,Camper.Slot,*Step);
        if (Step->Target==TEXT("field")) Pile.Radius=FFarmRules::Get().Reach;
        Goal=&Pile;
    }
    if (Step && Step->Haul() && !Load)
    {
        Pile.Point=FVillagePlan::Get().Pile;
        Pile.Radius=FVillagePlan::Get().Reach;
        Goal=&Pile;
    }
    const auto& Town=Story.Town;
    const auto& Plan=FVillagePlan::Get();
    if (Step && Step->Key==TEXT("seed_pouch"))
    {
        Pile.Point=Story.Teacher(Step->Giver);
        Pile.Radius=295;
        Goal=&Pile;
    }
    const FVector P=Camper.GetActorLocation();
    const auto& Bag=Story.Forge.Bag(Camper.Slot);
    const auto* Forge=FStoryBook::Get().Task(TEXT("tool_heads"));
    const bool Making=Step && Step==Forge && Mark->Owed(Camper.Slot);
    const bool EmptyIron=Making && State.Field.Iron<(Bag.Recipe()?Bag.Recipe()->Iron:1);
    const bool Ore=EmptyIron || (Step && Step->Material==TEXT("iron"));
    const bool Supply=Step && Step->Haul() && !Load && !Story.Sites.InTransit() &&
        (Step->Material==TEXT("wood")?State.Field.Wood:State.Field.Stone)<
        (Plan.Lots[Step->Place.Lot].Repair?Plan.Lots[Step->Place.Lot].Bundle:1);
    if (Step && (Step->Kind==TEXT("gather") || Supply || EmptyIron))
    {
        double Best=DBL_MAX;
        Goal=nullptr;
        for (const auto& Site:State.Field.Sites)
        {
            if (Site.Damage<0 || !Camper.Skills.Gate(Site.Requirement).IsEmpty() ||
                !Story.ToolGate(Site.Id,Camper.Slot).IsEmpty()) continue;
            if (Ore ? !FForgeRules::Get().Outcrop.Contains(Site.Id) :
                Step->Material==TEXT("wood") ? !Site.Tree() : !Site.Rock()) continue;
            if ((Supply || !Ore) && Site.Rock() && FForgeRules::Get().Outcrop.Contains(Site.Id)) continue;
            const auto Range=FVector::DistSquared(P,Site.Point);
            if (Range>=Best) continue;
            Pile.Point=Site.Point;
            Pile.Radius=CampRules::ReachCm;
            Goal=&Pile;
            Best=Range;
        }
    }
    const auto& Archer=Story.Hunt.For(Camper.Slot);
    const bool Glade=Step && Step->Key==TEXT("clear_glade");
    const bool Back=Step && Step->Key==TEXT("leave_glade");
    // Steps with a mark of their own in the wood, from day 8 on.
    const bool Deep=Step && Step->Day>=7 && Step->Place.Point.X>TrailRules::Offset*.5;
    const bool HereInWood=Story.HasHunt() && Camper.bInWood && !Glade && !(Deep && Story.HasLesson(*Step));
    if (Story.HasHunt())
    {
        if ((Glade || Back || Deep) && !Camper.bInWood) Goal=&FStoryBook::Get().Task(TEXT("waystone"))->Place;
        if (HereInWood) Goal=&FStoryBook::Get().Task(TEXT("leave_glade"))->Place;
        if (Archer.Contest || Archer.Drawn) Goal=nullptr;
    }
    if (Step && !Story.HasLesson(*Step))
    {
        Pile.Point=Story.Teacher(Step->Giver);
        Pile.Radius=295;
        Goal=&Pile;
    }
    const bool Near=Goal && Goal->Near(P);
    const bool Waiting=Step && !Mark->Owed(Camper.Slot);
    const float W=Canvas->SizeX,H=Canvas->SizeY;
    const float Scale=FMath::Clamp(FMath::Min(W/1050.f,H/665.f),.7f,1.24f);
    const float Y=Camper.bInWood?122.f:Page->Practice?106.f:61.f;
    const FLinearColor Paper(.045f,.018f,.009f,.96f),Gold(1,.69f,.28f),Cream(1,.94f,.8f),Mint(.63f,.91f,.69f);
    auto Text=[&](const FString& Line,float X,float Down,float Size,FLinearColor Tint,float Span)
    {
        float TW,TH;
        GetTextSize(Line,TW,TH,GEngine->GetSmallFont(),Size);
        DrawText(Line,Tint,16+X*Scale,Y+Down*Scale,GEngine->GetSmallFont(),
            Size*Scale*FMath::Min(1.f,Span/FMath::Max(1.f,TW)));
    };
    const FString Day=Page->Practice?TEXT("PRACTICE"):FString::Printf(TEXT("DAY %d"),Story.Day);
    FString Head=Day+TEXT("    /    ")+FString(Story.PhaseName()).ToUpper();
    FString Title=Page->Entrance, Info=Page->Hint, Hint;
    float Ratio=0;
    if (Step)
    {
        Head=Day+TEXT("    /    ")+Step->Giver.ToUpper()+(Mark->Closed?TEXT("    /    FOR YOU"):TEXT(""));
        Title=Step->Name;
        Info=Step->Text;
        Ratio=Mark->Score(Camper.Slot)/float(FMath::Max(1,Mark->Need));
        if (Waiting)
        {
            int32 Left=Mark->Remaining(Story.Present);
            Hint=Left?FString::Printf(TEXT("Yours is done.   %d still working"),Left):TEXT("F   Continue");
        }
        else if (Step->Day==6 && (Step->Each || Step->Key==TEXT("new_dishes")) && Story.HasKitchen())
        {
            const auto Use=Camper.CookUse(Story);
            Hint=Near && !Use.Hint.IsEmpty()?Use.Hint:
                Step->Key==TEXT("first_pot")?TEXT("T   Choose    F   Add to the pot"):
                Step->Key==TEXT("taste_stew")?TEXT("F   Taste your stew"):
                Step->Key==TEXT("new_dishes")?TEXT("T   Choose     F   Add     1   Simmer"):
                Step->Key==TEXT("pie_berries")?TEXT("F   Pick from any of the bushes"):TEXT("F   Bake at the oven");
            if (Step->Key==TEXT("new_dishes"))
                Info=FString::Printf(TEXT("New dishes     %d / 2     P    Recipes"),Mark->Score(1));
        }
        else if (Step->Day==5 && Story.HasFarm())
        {
            const auto Use=Camper.GardenUse(Story,true);
            Hint=Step->Key==TEXT("cut_straw")?FString::Printf(TEXT("F    Cut straw    %d / %d"),Mark->Score(Camper.Slot),Mark->Need):Use.Hint;
            if (Use.Action==Garden::Pull && Step->Key==TEXT("show_harvest")) Info=TEXT("Bring the big one too.");
        }
        else if (Step->Key==TEXT("spin_post"))
        {
            Info=FString::Printf(TEXT("Hits %d / %d      Block %s      Roll %s"),Archer.Hits,FHuntRules::Get().Hits,
                Archer.Block?TEXT("done"):TEXT("-"),Archer.Roll?TEXT("done"):TEXT("-"));
            Hint=Camper.UsingPost()?TEXT("Click to swing. Face the shield."):TEXT("Step up to the dummy");
        }
        else if (Step->Key==TEXT("watch_hare"))
        {
            const bool Held=Archer.Prey==TEXT("lesson");
            Info=Held?TEXT("Walk up to the hare and watch it for 3 seconds."):TEXT("Find the hare and lock on to it.");
            Hint=Held?TEXT("Stay within 5 m. Sprinting scares it."):TEXT("Tab    Lock on");
            Ratio=Archer.Subject==TEXT("lesson")?Archer.Watch/Step->Seconds:0.;
        }
        else if (Step->Key==TEXT("take_sword")) Hint=TEXT("F   Pick up your sword");
        else if (Step->Key==TEXT("waystone"))
            Hint=TEXT("F   Light your rune");
        else if (Glade || Back)
        {
            if (!Camper.bInWood) Hint=TEXT("E    Enter at the stone");
            else if (Back) Hint=TEXT("E    Return at the lamp");
            else Hint=FString::Printf(TEXT("Thornlings     %d / %d"),Mark->Score(Camper.Slot),Mark->Need);
        }
        else if (Deep)
        {
            const auto& Stump=State.Pack.IsValidIndex(0)?State.Pack[0]:FThorn();
            if (!Camper.bInWood) Hint=TEXT("E    Enter at the stone");
            else if (Step->Kind==TEXT("defeat"))
            {
                Hint=TEXT("Gold  Block      Red  Roll");
                if (Stump.Boss) Ratio=1.f-float(Stump.Life)/Stump.MaxLife();
            }
            else if (Step->Kind==TEXT("do")) Hint=TEXT("X    Do it on purpose");
            else Hint=TEXT("F    Look closely");
        }
        else if (Step->Key==TEXT("sharpen") && !Mark->Score(1)) Hint=TEXT("Hold F at the grindstone");
        else if (Making)
        {
            if (EmptyIron)
            {
                Info=TEXT("Mine iron at the striped outcrop.");
                Hint=Goal?TEXT("E    Mine iron"):TEXT("The outcrop is growing back");
            }
            else if (const auto* Recipe=Bag.Recipe())
            {
                Info=Recipe->Name+FString::Printf(TEXT("     /     %d iron"),Recipe->Iron);
                Ratio=float(Bag.Work)/Recipe->Millis;
                Hint=FString::Printf(TEXT("Hold F to hammer      %d%%"),int32(100*Ratio));
            }
            else Hint=TEXT("1    Axe head       2    Pick head");
        }
        else if (Step->Illustrated()) Hint=TEXT("Walk up to choose");
        else if (!Step->Options.IsEmpty())
        {
            for (int32 I=0;I<Step->Options.Num();++I)
                Hint+=FString::Printf(TEXT("%d  %s    "),I+1,*Step->Options[I]);
        }
        else if (Step->Kind==TEXT("together"))
            Hint=FString::Printf(TEXT("Hold F       %d%%"),int32(100*Ratio));
        else
        {
            if (Step->Haul())
            {
                const auto& Plot=FVillagePlan::Get().Lots[Step->Place.Lot];
                int32 Stock=Step->Material==TEXT("wood")?State.Field.Wood:State.Field.Stone;
                if (Load)
                {
                    Info=FString::Printf(TEXT("Carrying %d %s to %s"),Load,*Step->Material,*Plot.Name);
                    Hint=TEXT("F    Deliver");
                }
                else if (Mark->Score(1)+Story.Sites.InTransit(Story.Present)>=Mark->Need)
                    Hint=TEXT("Supplies on the way");
                else if (Stock+Story.Sites.InTransit(~Story.Present)<(Plot.Repair?Plot.Bundle:1))
                {
                    Info=TEXT("Gather ")+Step->Material+TEXT(" for ")+Plot.Name;
                    Hint=FString::Printf(TEXT("E    Gather    %d / %d"),Stock,Plot.Repair?Plot.Bundle:1);
                    if (!Supply) Goal=nullptr;
                }
                else
                {
                    Info=TEXT("Take ")+Step->Material+TEXT(" from the stockpile");
                    Hint=TEXT("F    Pick up");
                }
            }
            else if (Step->Kind==TEXT("go") || Step->Illustrated()) Hint=TEXT("Follow the marker");
            else if (Step->Kind==TEXT("study")) Hint=TEXT("Watch quietly");
            else if (Step->Kind==TEXT("gather")) Hint=Ore && !Goal?TEXT("Iron is growing back"):
                Step->Material==TEXT("stone")?TEXT("E    Mine"):TEXT("E    Gather");
            else if (Step->Kind==TEXT("deliver") && Step->Material==TEXT("stone") && !State.Field.Stone)
            {
                Info=TEXT("You're out of stone. Mine a little more.");
                Hint=TEXT("E    Mine");
            }
            else if (Step->Kind==TEXT("deliver") && Step->Target.StartsWith(TEXT("lane_"))) Hint=TEXT("F    Set the post");
            else if (Step->Kind==TEXT("do")) Hint=TEXT("F    Work");
            else Hint=TEXT("F    ")+Step->Kind.Left(1).ToUpper()+Step->Kind.Mid(1);
            if (Mark->Need>1) Hint+=FString::Printf(TEXT("    %d / %d"),Mark->Score(Camper.Slot),Mark->Need);
        }
    }
    else if (Rest || Story.Phase==FFamilyStory::Dusk)
    {
        Title=Rest?TEXT("A night at the fire"):TEXT("The sun is setting");
        Info=Page->Night;
        if (Story.Day==6)
        {
            Title=Rest?TEXT("A place at the table"):TEXT("Supper around the fire");
            if (Rest) Head+=TEXT("    /    MAYOR HALE");
            Info=Rest?Page->Night:TEXT("Bring a spoon. Mags brought two.");
        }
        if (Story.Day==4 && !Rest)
        {
            Title=TEXT("The Band House");
            Info=TEXT("Watch them come through their own door.");
            Hint=TEXT("Look for Wren on the roof.");
        }
        if (Rest)
        {
            const int32 Count=FPlatformMath::CountBits64(uint64(Story.Present));
            const int32 Ready=FPlatformMath::CountBits64(uint64(Story.Present&Story.Beds));
            Hint=Count==1?FString(TEXT("F    Sleep in the cabin")):
                FString::Printf(TEXT("F    %s    /    %d of %d resting"),(Story.Beds&Bit)?TEXT("Get up"):TEXT("Sleep"),Ready,Count);
            Ratio=Ready/float(FMath::Max(1,Count));
        }
    }
    else if (Story.Finished)
    {
        const bool Open=Story.ReadyForCompany();
        const bool Beyond=Open && !Camper.bInWood && !Plan.OnGround(P,2990);
        if (Open)
        {
            const auto Sky=ValeLife::Sky(State.ValleySeconds());
            const TCHAR* Hour=Sky.Night>.6?TEXT("NIGHT"):Sky.Dusk>.42?
                (Sky.Phase<.25 || Sky.Phase>.75?TEXT("DAWN"):TEXT("DUSK")):
                Sky.Phase<.25?TEXT("MORNING"):TEXT("AFTERNOON");
            Head=Camper.bInWood?TEXT("WHISPERWOOD"):FString(Beyond?TEXT("OPEN VALLEY"):TEXT("HAZELETT VILLAGE"))+TEXT("    /    ")+Hour;
        }
        if (Beyond)
        {
            Title=TEXT("Out in the valley");
            Info=Camper.Paddling()?TEXT("Swim toward the shallows to get back on your feet."):
                TEXT("E   Chop, mine or gather");
            Hint=Camper.Paddling()?TEXT("M    Find a crossing"):Vale::InsideGlen({P.X*.01,P.Y*.01})?
                TEXT("Z   Plant a garden on level soil"):Camper.Building()?TEXT("B   Finish building"):
                TEXT("B   Build        Z   Plant a garden");
        }
        else if (Open && !HereInWood && FVector::Dist2D(P,Plan.Border)<640.)
        {
            Title=TEXT("Two paths");
            Info=TEXT("Walk past the sign to explore the valley. Use E for Whisperwood.");
            Hint=TEXT("Shift + M    See the whole valley");
        }
        else if (Open && GetNetMode()!=NM_Standalone)
        {
            Title=Camper.Slot==1?TEXT("Your village is open"):TEXT("Visiting the village");
            Info=Camper.Slot==1?TEXT("Friends can join you in the valley."):
                TEXT("Your skills, bag and discoveries travel home with you.");
        }
        else if (Open && !Camper.bInWood && Story.CanReforge(Camper.Slot))
        {
            Title=TEXT("Tobin can reforge your sword");
            Info=TEXT("The goods you brought back from the Deep Wood will make it hit harder.");
            Hint=TEXT("Press 3 at his anvil, then hold F");
        }
        else if (Open && !Camper.bInWood && Story.CanReforge(Camper.Slot,FSmithBag::Vest))
        {
            Title=TEXT("Tobin can work on your trail vest");
            Info=TEXT("With the goods you brought back, he can make it take more of the sting out of a hit.");
            Hint=TEXT("Press 4 at his anvil, then hold F");
        }
        else
        {
            // Hale has no more introductions to make. This is his last word on it.
            Title=Open?TEXT("Mayor Hale"):TEXT("Good morning");
            Info=Open?TEXT("Well! I've run out of people to introduce you to. For now! What would you like to do?"):
                Page->Practice?TEXT("Practice complete"):FString::Printf(
                    TEXT("Explore the village. The valley and visits open after Day %d."),Plan.TutorialDays);
        }
        if (Open && !Camper.bInWood && Hint.IsEmpty() && Story.Projecting() && FProjectRules::Get().Plans.ContainsByPredicate(
            [&](const auto& Project){ const auto* Row=Story.Projects.Find(Project.Id); return !Row || !Row->Paid; }))
            Hint=TEXT("The noticeboard shows what the village could build next");
        Ratio=1;
    }
    else if (Story.Phase==FFamilyStory::Sleep)
    {
        Title=TEXT("Good night");
        Info=TEXT("Rest until the morning.");
        DrawRect(FLinearColor(.01f,.015f,.02f,.82f),0,0,W,H);
    }
    if (HereInWood && !Back) { Info=TEXT("Your next stop is back in the village."); Hint=TEXT("E    Return at the lamp"); }
    if (Archer.Contest)
    {
        const auto& Trial=FHuntRules::Get().Trial;
        Head=Trial.Host.ToUpper()+TEXT("    /    C   FINISH");
        Title=Trial.Name;
        Info=FString::Printf(TEXT("%d pts    /    %d of %d    /    %.0f s"),Archer.Points,Archer.Rounds,Trial.Rounds,
            FMath::Max(0.,Trial.Seconds-State.StageTime()+Archer.Start));
        Hint=Archer.Mark.Score>0?FString::Printf(TEXT("Your best is %d"),Archer.Mark.Score):
            FString(TEXT("Shoot the wooden targets as they slide out"));
        Ratio=Archer.Rounds/float(Trial.Rounds);
    }
    const bool Offered=Step && !Story.HasLesson(*Step);
    if (Offered)
    {
        if (Step->Key==TEXT("stall_3") && Story.Kitchen.Time-Story.Kitchen.Rolled<FKitchenRules::Get().RollSeconds)
            Info=TEXT("Follow Mags and the cart to the village.");
        else Info=TEXT("Talk to ")+Step->Giver+TEXT(".");
        Hint=Story.AtTeacher(Step->Giver,P)?TEXT("F    Listen"):TEXT("Follow the gold pennant");
        Ratio=0;
    }
    FString Toward;
    if (Goal && !Waiting)
    {
        const FVector Delta=Goal->Point-P;
        const float Turn=FRotator::NormalizeAxis(Delta.Rotation().Yaw-PlayerOwner->GetControlRotation().Yaw);
        const TCHAR* Way=FMath::Abs(Turn)<26?TEXT(""):Turn>0?TEXT(" >"):TEXT(" <");
        Toward=Near?TEXT("Here"):FString::Printf(TEXT("%.0f m%s"),Delta.Size2D()*.01,Way);
    }
    const bool Show=Step && !Offered && !Archer.Contest && (!HereInWood || Back);
    const FString Teach=Show && !Step->Teach.IsEmpty()?FString::Join(Step->Teach,TEXT(" ")):FString();
    DrawQuest(Head,Title,Show?Step->Why:FString(),Info,Hint,Toward,Teach,Ratio,Y);
    if (Story.HasForge() && Forge && Forge->Place.Near(P) && (Making || Story.Done(*Forge->Key)) &&
        (Bag.Tools.Num()<FForgeRules::Get().Recipes.Num() || Story.Reforges(Camper.Slot) || Story.Reforges(Camper.Slot,FSmithBag::Vest)))
    {
        // His recipes, then the two things of yours that he can keep raising.
        TArray<TPair<int32,TArray<FString>>,TInlineAllocator<2>> Yours;
        float Tall=84;
        for (const int32 Gear:{FSmithBag::Sword,FSmithBag::Vest})
            if (Story.Reforges(Camper.Slot,Gear))
            {
                const auto& Row=Yours.Emplace_GetRef(Gear,Story.ReforgeList(Camper.Slot,Gear));
                Tall+=27+20*((Row.Value.Num()+1)/2);
            }
        // Keep the recipe list off the left-hand dialogue feed.
        const float Left=(W-32)/Scale-312;
        DrawRect(Paper,16+Left*Scale,112,312*Scale,Tall*Scale);
        DrawRect(Gold,16+Left*Scale,112,3*Scale,Tall*Scale);
        const float Top=(112-Y)/Scale+7;
        Text(TEXT("AT THE ANVIL    /    HOLD F"),Left+14,Top,.96f,Gold,282);
        int32 I=0;
        for (const auto& Recipe:FForgeRules::Get().Recipes)
        {
            ++I;
            const auto* Tool=Bag.Tool(Recipe.Id);
            const auto Label=FString::Printf(TEXT("%d    %s     /     "),I,*Recipe.Name);
            const auto Cost=FString::Printf(TEXT("%d iron    %.1f s"),Recipe.Iron,Recipe.Millis*.001);
            Text(Label+(Tool?Tool->Quality:Cost),Left+14,Top+I*23,1.08f,Tool?Mint:I==Bag.Choice?Gold:Cream,282);
        }
        float Down=Top+73;
        for (const auto& [Gear,List]:Yours)
        {
            const bool Ready=Story.CanReforge(Camper.Slot,Gear),Vest=Gear==FSmithBag::Vest;
            Text(FString::Printf(TEXT("%d    %s to level %d"),Gear,Vest?TEXT("Your trail vest"):
                Archer.Sword.IsEmpty()?TEXT("Your sword"):*Archer.Sword,(Vest?Archer.Vest:Archer.Edge)+2),
                Left+14,Down,1.08f,Bag.Choice==Gear?Gold:Ready?Cream:Cream*.62f,282);
            for (int32 J=0;J<List.Num();++J)
                Text(List[J],Left+32+J%2*138,Down+23+J/2*20,.96f,Ready?Mint:Cream*.75f,130);
            Down+=27+20*((List.Num()+1)/2);
        }
    }
    if (!Camper.bInWood)
    {
        auto Label=[&](FVector At,const FString& Caption)
        {
            FVector2D S;
            if (FVector::Dist2D(P,At)>950 || !PlayerOwner->ProjectWorldLocationToScreen(At,S) ||
                (S.Y<Y+120*Scale && S.X<350*Scale)) return;
            float TW,TH;
            GetTextSize(Caption,TW,TH,GEngine->GetSmallFont(),Scale);
            DrawRect(Paper,S.X-TW*.5-9,S.Y-4,TW+18,TH+8);
            DrawText(Caption,Gold,S.X-TW*.5,S.Y,GEngine->GetSmallFont(),Scale);
        };
        for (const auto& Home:Town.Homes) Label(Home.Mailbox()+FVector(0,0,186),Home.Name);
        if (Story.HasForge())
        {
            Label(Story.Soot()+FVector(0,0,99),TEXT("Soot"));
        }
    }
    if (Goal && !Waiting && !(Near && Step && Step->Illustrated() && !Offered))
    {
        FVector2D Screen;
        const double Height=Offered?237.:Goal==&Pile ? 108. : !Goal->Lot.IsEmpty() ? 197. : 162.;
        if (PlayerOwner->ProjectWorldLocationToScreen(Goal->Point+FVector(0,0,Height),Screen) &&
            Screen.X>0 && Screen.X<W && Screen.Y>0 && Screen.Y<H &&
            // The card on the left already says how far it is.
            !(Screen.X<QuestWide+30.f && Screen.Y>Y-20.f && Screen.Y<QuestFoot+18.f))
        {
            const float X=Screen.X,Top=Screen.Y;
            // A pennant stays distinct from the small gathering diamond.
            DrawLine(X,Top+12,X,Top-15,Paper,5);
            DrawLine(X,Top+12,X,Top-15,Cream,2);
            for (int32 I=-7;I<=7;++I)
            {
                DrawRect(Paper,X+1,Top-8+I,21-2*FMath::Abs(I),1);
                if (FMath::Abs(I)<7) DrawRect(Gold,X+1,Top-8+I,18-2*FMath::Abs(I),1);
            }
        }
    }
}
