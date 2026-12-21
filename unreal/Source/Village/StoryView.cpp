#include "Camp.h"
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
    const auto& Story=State.Story;
    const auto* Page=Story.Page();
    if (!Page) return;
    const auto* Mark=Story.Focus(Camper.Slot);
    const auto* Step=Mark?FStoryBook::Get().Task(Mark->Key):nullptr;
    const int32 Bit=CampRules::Roster::Bit(Camper.Slot);
    const bool Rest=Story.Phase==FFamilyStory::Night;
    const bool Last=Step && Step->Last;
    const auto* Goal=Step ? &Step->Place : Rest ? &Page->Bed : nullptr;
    FStoryPlace Pile;
    int32 Load=Story.Sites.Load(Camper.Slot);
    if (Step && Step->Day==5 && Story.HasFarm())
    {
        Pile=Step->Place;
        Pile.Point=Garden::Target(Story,Camper.Slot,*Step);
        if (Step->Target==TEXT("field") && Step->Key!=TEXT("set_bed")) Pile.Radius=FFarmRules::Get().Reach;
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
    if (Step && Step->Key==TEXT("claim_home")) Goal=nullptr;
    if (Step && Step->Key==TEXT("band_post") && !Town.Carrying(Camper.Slot))
    {
        Pile.Point=Plan.Pile;
        Pile.Radius=Plan.Reach;
        const int32 Holder=Town.Front?Town.Front:Town.Back;
        if (Holder)
            for (TActorIterator<ACamper> It(GetWorld());It;++It)
                if (It->Slot==Holder) { Pile.Point=It->GetActorLocation(); Pile.Radius=Plan.Grip; }
        Goal=&Pile;
    }
    const FVector P=Camper.GetActorLocation();
    const auto& Bag=Story.Forge.Bag(Camper.Slot);
    const auto* Forge=FStoryBook::Get().Task(TEXT("tool_heads"));
    const bool Making=Step && Step==Forge && Mark->Owed(Camper.Slot);
    const bool EmptyIron=Making && State.Field.Iron<(Bag.Recipe()?Bag.Recipe()->Iron:1);
    const bool Ore=EmptyIron || (Step && Step->Material==TEXT("iron"));
    // On the forest side of the lane show the whole bill. Turning the
    // flag around after the first pine would send campers on seven walks.
    const bool Kitchen=Step && Step->Haul() && Step->Place.Lot==TEXT("kitchen");
    int32 Needed=0;
    if (Kitchen)
    {
        for (const auto& Task:Page->Steps)
            if (Task.Place.Lot==Step->Place.Lot && Task.Material==Step->Material) Needed+=Task.Amount;
        if (const auto* Stand=Story.Sites.Find(Step->Place.Lot)) Needed-=Stand->Wood;
    }
    const bool More=Kitchen && P.X>Plan.Entrance() && State.Field.Wood+Story.Sites.InTransit()<Needed;
    const bool Supply=Step && Step->Haul() && !Load && (More || (!Story.Sites.InTransit() &&
        (Step->Material==TEXT("wood")?State.Field.Wood:State.Field.Stone)<
        (Plan.Lots[Step->Place.Lot].Repair?Plan.Lots[Step->Place.Lot].Bundle:1)));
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
            if (Supply && Site.Rock() && FForgeRules::Get().Outcrop.Contains(Site.Id)) continue;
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
    const bool HereInWood=Story.HasHunt() && Camper.bInWood && !Glade;
    if (Story.HasHunt())
    {
        if ((Glade || Back) && !Camper.bInWood) Goal=&FStoryBook::Get().Task(TEXT("waystone"))->Place;
        if (HereInWood) Goal=&FStoryBook::Get().Task(TEXT("leave_glade"))->Place;
        if (Archer.Contest || Archer.Drawn) Goal=nullptr;
    }
    const bool Near=Goal && Goal->Near(P);
    const bool Waiting=Step && !Mark->Owed(Camper.Slot);
    const float W=Canvas->SizeX,H=Canvas->SizeY;
    const float Scale=FMath::Clamp(FMath::Min(W/1050.f,H/665.f),.7f,1.24f);
    const float Y=Camper.bInWood?122.f:106.f;
    const FLinearColor Paper(.012f,.037f,.041f,.94f),Gold(1,.69f,.28f),Cream(1,.94f,.8f),Mint(.48f,.9f,.7f);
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
        else if (Step->Day==6 && Step->Each && Story.HasKitchen())
        {
            const auto Use=Camper.CookUse(Story);
            Hint=Near && !Use.Hint.IsEmpty()?Use.Hint:
                Step->Key==TEXT("first_pot")?TEXT("T   Choose    F   Add to the pot"):
                Step->Key==TEXT("taste_stew")?TEXT("F   Taste your stew"):
                Step->Key==TEXT("pie_berries")?TEXT("F   Pick from any of the bushes"):TEXT("F   Bake at the oven");
        }
        else if (Step->Day==5 && Story.HasFarm())
        {
            const auto Use=Camper.GardenUse(Story,true);
            Hint=Use.Hint;
            if (Use.Action==Garden::Pull && Step->Key==TEXT("show_harvest")) Info=TEXT("Bring the big one too.");
        }
        else if (Step->Key==TEXT("spin_post"))
        {
            Info=FString::Printf(TEXT("Hits %d / %d      Block %s      Roll %s"),Archer.Hits,FHuntRules::Get().Hits,
                Archer.Block?TEXT("done"):TEXT("-"),Archer.Roll?TEXT("done"):TEXT("-"));
            Hint=Camper.UsingPost()?TEXT("Click to swing. Face the shield."):TEXT("N    Name your sword");
        }
        else if (Step->Key==TEXT("watch_hare"))
        {
            Info=TEXT("Walk up to the hare and wait 3 seconds.");
            Hint=TEXT("Stay within 5 m. Sprinting scares it.");
            Ratio=Archer.Subject==TEXT("lesson")?Archer.Watch/Step->Seconds:0.;
        }
        else if (Step->Key==TEXT("take_sword")) Hint=TEXT("F   Take sword      N   Name it");
        else if (Step->Key==TEXT("waystone"))
            Hint=TEXT("F   Light your rune");
        else if (Glade || Back)
        {
            if (!Camper.bInWood) Hint=TEXT("E    Enter at the stone");
            else if (Back) Hint=TEXT("E    Return at the lamp");
            else Hint=FString::Printf(TEXT("Thornlings     %d / %d"),Mark->Score(Camper.Slot),Mark->Need);
        }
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
        else if (Step->Key==TEXT("claim_home"))
        {
            const auto* Reason=Plan.ClearFor(P,Plan.Spacing*.5,Plan.Spacing*.5);
            Hint=!Plan.OnGround(P,2980,Plan.Spacing*.5)?TEXT("Step in from the treeline."):
                Reason?Reason:TEXT("F    Plant here and get a mailbox");
        }
        else if (Step->Key==TEXT("band_post"))
        {
            const bool Pair=Town.Front && Town.Back;
            if (Town.Carrying(Camper.Slot))
            {
                Info=Pair?TEXT("Walk together. First end down wins."):TEXT("Take the post to the Band House.");
                Hint=Near?(Pair?TEXT("F    Lower your end"):TEXT("1    Fire end      2    Road end")):
                    (Town.Front==Camper.Slot?TEXT("Fire end     /     F   Let go"):TEXT("Road end    /    F   Let go"));
            }
            else Hint=Pair?TEXT("Both ends are taken"):Town.Front || Town.Back?
                TEXT("F    Lend a hand at the other end"):TEXT("F    Lift one end");
        }
        else if (!Step->Options.IsEmpty())
        {
            for (int32 I=0;I<Step->Options.Num();++I)
                Hint+=FString::Printf(TEXT("%d  %s    "),I+1,*Step->Options[I]);
        }
        else if (Step->Kind==TEXT("together"))
            Hint=FString::Printf(TEXT("Hold F    /    %d helping     %d%%"),FPlatformMath::CountBits64(uint64(Story.Hands)),int32(100*Ratio));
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
                else if (Kitchen && Supply)
                {
                    Info=TEXT("Wood for all of Mags' stand");
                    Hint=FString::Printf(TEXT("E    Chop     %d / %d wood"),Stock+Story.Sites.InTransit(),Needed);
                }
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
            else if (Step->Kind==TEXT("go")) Hint=TEXT("Follow the marker");
            else if (Step->Kind==TEXT("study")) Hint=TEXT("Watch quietly");
            else if (Step->Kind==TEXT("gather")) Hint=Ore && !Goal?TEXT("Iron is growing back"):TEXT("E    Gather");
            else if (Step->Kind==TEXT("do")) Hint=TEXT("F    Work");
            else Hint=TEXT("F    ")+Step->Kind.Left(1).ToUpper()+Step->Kind.Mid(1);
            if (Step->Each) Hint+=TEXT("    /    Each of you");
            if (Mark->Need>1 && !(Kitchen && Supply)) Hint+=FString::Printf(TEXT("    %d / %d"),Mark->Score(Camper.Slot),Mark->Need);
        }
    }
    else if (Rest || Story.Phase==FFamilyStory::Dusk)
    {
        Title=Rest?TEXT("A night at the fire"):TEXT("The sun is setting");
        Info=Page->Night;
        if (Story.Day==6)
        {
            Title=Rest?TEXT("Stew and four musicians"):TEXT("Supper around the fire");
            if (Rest) Head+=TEXT("    /    MAYOR HALE");
            Info=Rest?Page->Night:TEXT("Bring a spoon. Mags brought two.");
        }
        if (Story.Day==3 && !Rest) Info=TEXT("Tobin    ")+FForgeRules::Get().Trio;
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
            Hint=FString::Printf(TEXT("F    %s    /    %d of %d resting"),(Story.Beds&Bit)?TEXT("Get up"):TEXT("Sleep"),Ready,Count);
            Ratio=Ready/float(FMath::Max(1,Count));
        }
    }
    else if (Story.Finished)
    {
        Title=TEXT("Good morning");
        Info=Page->Practice?TEXT("Practice complete"):TEXT("You're free to explore");
        Ratio=1;
    }
    else if (Story.Phase==FFamilyStory::Sleep)
    {
        Title=TEXT("Good night");
        Info=TEXT("Everyone is tucked in");
        DrawRect(FLinearColor(.01f,.015f,.02f,.82f),0,0,W,H);
    }
    if (HereInWood && !Back) { Info=TEXT("Your next stop is back in the village."); Hint=TEXT("E    Return at the lamp"); }
    if (Archer.Contest)
    {
        const auto& Trial=FHuntRules::Get().Trial[Archer.Contest-1];
        Head=Trial.Host.ToUpper()+TEXT("    /    C   FINISH");
        Title=Trial.Name;
        Info=FString::Printf(TEXT("%d pts    /    %d of %d    /    %.0f s"),Archer.Points,Archer.Rounds,Trial.Rounds,
            FMath::Max(0.,Trial.Seconds-State.StageTime()+Archer.Start));
        Hint=FString::Printf(TEXT("Bronze %d    Silver %d    Gold %d"),Trial.Bronze,Trial.Silver,Trial.Gold);
        Ratio=Archer.Rounds/float(Trial.Rounds);
    }
    DrawRect(Paper,16,Y,312*Scale,105*Scale);
    DrawRect(Gold,16,Y,3*Scale,105*Scale);
    Text(Head,14,8,.96f,Gold,252);
    Text(Title,14,28,1.22f,Cream,282);
    const int32 Break=Story.Day==6 && Rest && !Step && Info.Len()>48?
        Info.Find(TEXT(" "),ESearchCase::CaseSensitive,ESearchDir::FromStart,Info.Len()/2-4):INDEX_NONE;
    if (Break>=0)
    {
        Text(Info.Left(Break),14,48,.98f,Cream,282);
        Text(Info.Mid(Break+1),14,63,.98f,Cream,282);
    }
    else Text(Info,14,52,1.05f,Cream,282);
    Text(Hint,14,Break>=0?81:77,1.f,Mint,232);
    if (Last && !Archer.Contest)
    {
        // Draw a crescent without relying on a particular font.
        for (int32 I=-8;I<=8;++I)
        {
            const float A=FMath::Sqrt(float(64-I*I));
            const float B=FMath::Sqrt(FMath::Max(0.f,float(49-(I+3)*(I+3))));
            const float Edge=B>0?FMath::Min(A,4-B):A;
            DrawRect(Gold,16+(290-A)*Scale,Y+(16+I)*Scale,(Edge+A)*Scale,Scale+1);
        }
    }
    DrawRect(Mint,16,Y+103*Scale,312*Scale*Ratio,2*Scale);
    if (Story.HasForge() && Forge && Forge->Place.Near(P) && (Making || Story.Done(*Forge->Key)) &&
        Bag.Tools.Num()<FForgeRules::Get().Recipes.Num())
    {
        // Keep the recipe list off the left-hand dialogue feed.
        const float Left=(W-32)/Scale-312;
        DrawRect(Paper,16+Left*Scale,112,312*Scale,84*Scale);
        DrawRect(Gold,16+Left*Scale,112,3*Scale,84*Scale);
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
    }
    if (const auto* Sign=Story.Sites.Sign(); Sign && (Sign->Id!=TEXT("kitchen") || Story.Done(TEXT("push_cart"))) && (Sign->Id!=TEXT("band_house") || Story.Done(TEXT("town_plan"))))
    {
        const auto& Plot=Sign->Plot();
        FVector2D Screen;
        const auto At=Plot.Local(Plot.Depth*.5+20,-Plot.Width*.33,100);
        if (!Camper.bInWood && FVector::Dist2D(P,At)<1600 &&
            PlayerOwner->ProjectWorldLocationToScreen(At,Screen) && (Screen.Y>Y+125*Scale || Screen.X>400*Scale))
        {
            DrawRect(Paper,Screen.X-57*Scale,Screen.Y-10*Scale,114*Scale,22*Scale);
            DrawText(TEXT("Coming soon"),Gold,Screen.X-44*Scale,Screen.Y-8*Scale,GEngine->GetSmallFont(),Scale);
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
            if (Story.Day==3 && Rest && FVector::Dist2D(P,Plan.Lots[TEXT("cottage")].Door)<360)
                Label(Plan.Lots[TEXT("cottage")].Door+FVector(0,0,173),TEXT("An owl feather. Is that a map?"));
        }
        if (Story.Day==2 && Rest && Story.Done(TEXT("flag_d")))
            Label(Plan.Board+FVector(0,0,183),Plan.Letter);
    }
    if (Goal && !Waiting)
    {
        const FVector Delta=Goal->Point-P;
        const float Turn=FRotator::NormalizeAxis(Delta.Rotation().Yaw-PlayerOwner->GetControlRotation().Yaw);
        const TCHAR* Way=FMath::Abs(Turn)<26?TEXT(""):Turn>0?TEXT(" >"):TEXT(" <");
        Text(Near?TEXT("Here"):FString::Printf(TEXT("%.0f m%s"),Delta.Size2D()*.01,Way),251,77,1.f,Gold,49);
        FVector2D Screen;
        const double Height=Goal==&Pile ? 108. : !Goal->Lot.IsEmpty() ? 197. : 162.;
        if (PlayerOwner->ProjectWorldLocationToScreen(Goal->Point+FVector(0,0,Height),Screen) &&
            Screen.X>0 && Screen.X<W && Screen.Y>0 && Screen.Y<H)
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
