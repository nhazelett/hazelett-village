#include "Camp.h"
#include "CampProfiles.h"
#include "LaterDays.h"
#include "Engine/World.h"
#include "GameFramework/Controller.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "Misc/CommandLine.h"

namespace
{
int32 Bit(int32 Seat) { return CampRules::Roster::Bit(Seat); }
// The isolated visit preview keeps its shorter set of lessons.
bool VisitPreviewDone(const FFamilyStory& Story)
{
    return CampProfiles::VisitTest() && Story.Day>=CampProfiles::LastLesson();
}
bool CanWork(const ACamper& Player)
{
    return !Player.InOpening() && !Player.Crossing() && !Player.Blade.Down() &&
        Player.GetCharacterMovement()->IsMovingOnGround();
}
}

void ACampMode::StartStory()
{
    if (Story.Finished && Story.Page() && !Story.Page()->Practice && !VisitPreviewDone(Story))
    {
        const auto* Next=FStoryBook::Get().Days.Find(Story.Day+1);
        if (Next && !Next->Practice)
        {
            Story.Finished=false;
            ++Story.Day;
            ChangePhase(FFamilyStory::Morning);
            Save(TEXT("resume"));
        }
    }
#if !UE_BUILD_SHIPPING
    FString Run;
    int32 Jump=0;
    if (TestWorld(Run) && !FParse::Param(FCommandLine::Get(),TEXT("ProfileProof")) &&
        FParse::Value(FCommandLine::Get(),TEXT("StoryDay="),Jump) &&
        Jump!=Story.Day && FStoryBook::Get().Valid && FStoryBook::Get().Days.Contains(Jump))
    {
        Story=FFamilyStory();
        Story.Day=Jump;
        // A direct playtest starts with the street reached on earlier days.
        // It never awards past mission credit or touches a continuing town.
        if (Story.Campaign())
        {
            const auto& Book=FStoryBook::Get();
            for (int32 Day=1;Day<Jump;++Day)
                if (const auto* Page=Book.Days.Find(Day); Page && !Page->Practice)
                    for (const auto& Job:Page->Lots)
                    {
                        auto& Lots=Story.Sites.Lots;
                        auto* Preview=Lots.FindByPredicate([&](const auto& L){ return L.Id==Job.Id; });
                        if (!Preview)
                        {
                            Preview=&Lots.AddDefaulted_GetRef();
                            Preview->Id=Job.Id;
                        }
                        if (Job.Id==TEXT("forge")) *Preview=Book.PreviewForge();
                        else
                        {
                            Preview->Stage=FMath::Max3(Preview->Stage,Job.Stage,Job.Overnight);
                            for (const auto& Step:Page->Steps)
                                if (Step.Place.Lot==Job.Id) Preview->Stage=FMath::Max(Step.Stage,Preview->Stage);
                        }
                    }
        }
        StoryEvent(TEXT("story_phase"),0,Story.PhaseName());
        Save(TEXT("jump"));
    }
#endif
}

void ACampMode::StorySeats()
{
    if (!Story.Day) return;
    const int32 Before=Story.Present;
    Story.Present=0;
    for (const auto& Pair:Slots)
        if (IsValid(Pair.Key->GetPawn())) Story.Present|=Bit(Pair.Value);
    if (Story.Current()) Story.Steps.Last().Roster|=Story.Present;
    // A brand new guest still needs their own weapons and rune.
    if (Story.Day>=4 && Story.Campaign() && !Story.Finished)
        for (auto& Step:Story.Steps)
            if (Step.Closed && Step.Counts.Num()>1 && (FStoryBook::Get().Task(Step.Key)->Day==4 ||
                FStoryBook::Get().Task(Step.Key)->Day==5 || FStoryBook::Get().Task(Step.Key)->Day==6))
                Step.Roster|=Story.Present;
    if (Story.Present && (Before & ~Story.Present) && !IsEngineExitRequested())
    {
        if (Story.Current() && !Story.Current()->Remaining(Story.Present)) StoryAdvance(0);
        if (Story.Phase==FFamilyStory::Night && (Story.Beds&Story.Present)==Story.Present)
            ChangePhase(FFamilyStory::Sleep);
    }
    if (Story.Phase==FFamilyStory::Sleep && (Story.Present & ~Story.Beds)) ChangePhase(FFamilyStory::Night);
    StorySync({});
}

void ACampMode::StorySync(const FString& Reason)
{
    if (auto* State=GetGameState<ACampState>())
    {
        if(!Store.Layout.bOpen && Story.ReadyForCompany())
        {
            Story.Farm.SetValley(true);
            Store.OpenedAt=Clock();
            State->ValleyEpoch=State->StageTime();
            Store.Layout.bOpen=true;
            State->Field=Store.Layout;
            State->Refresh();
        }
        State->Story=Story;
        State->ForceNetUpdate();
    }
    if (!Reason.IsEmpty()) Save(Reason);
}

void ACampMode::StoryEvent(const FString& Verb,int32 Seat,const FString& Target,
    const FStoryTask* Step,int32 Units,int32 Pick)
{
    auto Data=MakeShared<FJsonObject>();
    Data->SetStringField(TEXT("phase"),Story.PhaseName());
    FGatherSite Site;
    Site.Id=Target;
    if (Step)
    {
        Site.Point=Step->Place.Point;
        if (Site.Point.X>TrailRules::Offset*.5)
        {
            Site.Point.X-=TrailRules::Offset;
            Data->SetStringField(TEXT("area"),TEXT("whisperwood"));
        }
        Data->SetStringField(TEXT("mission"),Step->Mission);
        Data->SetStringField(TEXT("step"),Step->Key);
        Data->SetStringField(TEXT("type"),Step->Kind);
        Data->SetStringField(TEXT("target"),Step->Target);
        Data->SetStringField(TEXT("scope"),Step->Each?TEXT("each"):TEXT("shared"));
        if (!Step->Brief.IsEmpty()) Data->SetStringField(TEXT("giver"),Step->Giver);
        if (Verb==TEXT("conversation_started") || Verb==TEXT("briefing_heard"))
            Site.Point=Story.Teacher(Step->Giver);
        if (Verb==TEXT("job_card_seen")) Data->SetStringField(TEXT("title"),Step->Card.Title);
        if (Verb==TEXT("mission_done")) Data->SetStringField(TEXT("opens"),Step->Opens);
        if (const auto* Mark=Story.Find(Step->Key))
        {
            Data->SetNumberField(TEXT("need"),Mark->Need);
            Data->SetNumberField(TEXT("progress"),Mark->Score(Seat));
            Data->SetBoolField(TEXT("catch_up"),Mark->Closed && Step->Each && Verb==TEXT("step_done"));
        }
        if (!Step->Material.IsEmpty()) Data->SetStringField(TEXT("material"),Step->Material);
        if (Units) Data->SetNumberField(TEXT("amount"),Units);
        if (Step->Options.IsValidIndex(Pick-1)) Data->SetStringField(TEXT("choice"),Step->Options[Pick-1]);
    }
    else if (Story.Page()) Site.Point=Story.Page()->Bed.Point;
    Event(Verb,Seat,TEXT(""),&Site,Data);
}

void ACampMode::ChangePhase(uint8 Phase)
{
    Story.Phase=Phase;
    StoryTime=0;
    if (Phase==FFamilyStory::Night && Story.Day==9) TownEvent(TEXT("bell_rung"),0,FVillagePlan::Get().Centre);
    if (Phase==FFamilyStory::Night && Story.Day==6) Story.Kitchen.Evening=Story.Hunt.Now;
    if (Phase==FFamilyStory::Night && Story.Day==5) Story.Farm.Goodnight=Story.Hunt.Now;
    if (Phase==FFamilyStory::Dusk && Story.Day==4) Story.Hunt.OutTheDoor=Story.Hunt.Now;
    if (Phase==FFamilyStory::Morning && Story.Day==2 && !Story.Finished) StoryMovie(true);
    StoryEvent(TEXT("story_phase"),0,Story.PhaseName());
}

void ACampMode::StoryBegin(const FStoryTask& Step)
{
    auto& Mark=Story.Steps.AddDefaulted_GetRef();
    Mark.Key=Step.Key;
    Mark.Roster=Story.Present;
    // Known players keep a personal task even when they are away for all of it.
    for (const auto& Pair:Players->Values)
        Mark.Roster|=Bit(int32(Pair.Value->AsObject()->GetNumberField(TEXT("slot"))));
    Mark.Need=Step.Required(FPlatformMath::CountBits64(uint64(Story.Present)));
    Mark.Counts.Init(0,Step.Each?8:1);
    if (!Step.Options.IsEmpty()) Mark.Picks.Init(0,Mark.Counts.Num());
    if (Step.FirstStep)
    {
        if (Step.Brief.Num()) Mark.Briefing.Init(0,8);
        else StoryEvent(TEXT("mission_started"),0,Step.Mission,&Step);
        if (Step.Scene.Exists())
        {
            Mark.Scene=1;
            StoryEvent(TEXT("scene_started"),1,Step.Mission,&Step);
        }
    }
}

void ACampMode::StoryAdvance(int32 Seat)
{
    if (!Story.Current() || !Story.Present) return;
    FStoryMark& Progress=Story.Steps.Last();
    if (Progress.Remaining(Story.Present)) return;
    const auto* Page=Story.Page();
    const int32 N=Page->Steps.IndexOfByPredicate([&](const auto& Row){ return Row.Key==Progress.Key; });
    if (N==INDEX_NONE) return;
    const auto& Step=Page->Steps[N];
    if (!Story.HasLesson(Step)) return;
    Progress.Closed=true;
    if (Step.LastStep && !Page->Practice)
    {
        Progress.Ending.Init(0,8);
        Progress.Ending[0]=1;
        if (Step.Finale.Exists())
        {
            Progress.Scene=1;
            StoryEvent(TEXT("scene_started"),1,Step.Mission,&Step);
        }
    }
    Story.Hands=0;
    StudyTime.Reset();
    StoryWork=0;
    if (Step.Key==TEXT("dress_crow"))
    {
        Story.Farm.Nibble=Story.Hunt.Now;
        FarmEvent(TEXT("hat_eaten"),0,Step.Place.Point,nullptr,TEXT("straw_hat"));
    }
    if (Step.Key==TEXT("mend_hat"))
    {
        Story.Farm.Reveal=Story.Hunt.Now;
        FarmGrowth();
    }
    if (Step.Key==TEXT("push_cart"))
    {
        Story.Kitchen.Rolled=Story.Kitchen.Time;
        for (const auto& Job:Page->Lots)
            if (Job.Id==Story.Posted())
                LotEvent(*Story.Sites.Find(Job.Id),TEXT("builder_posted"),0,0,Job.Builder);
    }
    if (Step.Key==TEXT("first_pot")) SharePot();
    if (Step.Stage>=0) RaiseLot(Step.Place.Lot,Step.Stage,Seat);
    if (Step.LastStep) StoryEvent(TEXT("mission_done"),Seat,Step.Mission,&Step);
    if (N+1==Page->Steps.Num())
    {
        ChangePhase(FFamilyStory::Dusk);
        StoryEvent(TEXT("day_ended"),Seat,FString::FromInt(Story.Day),&Step);
    }
    else StoryBegin(Page->Steps[N+1]);
}

void ACampMode::StoryAdd(ACamper& Player,const FStoryTask& Step,int32 Units,int32 Pick)
{
    auto* Mark=Story.Steps.FindByPredicate([&](const auto& Row){return Row.Key==Step.Key;});
    if (!Mark || !Mark->Owed(Player.Slot) || Units<=0 || !Story.HasLesson(Step)) return;
    const int32 Index=Mark->Index(Player.Slot);
    int32& Score=Mark->Counts[Index];
    const int32 Delta=FMath::Min(Units,Mark->Need-Score);
    Score+=Delta;
    if (Mark->Picks.IsValidIndex(Index)) Mark->Picks[Index]=Pick;
    if (Story.Campaign()) BuildForLesson(Step,Score,Mark->Need);
    const bool Done=Score==Mark->Need;
    const bool Hold=Step.Kind==TEXT("together");
    if (!Hold || Done)
        StoryEvent(Done?TEXT("step_done"):TEXT("story_action"),Player.Slot,Mark->Key,&Step,Delta,Pick);
    if (Done && Step.Day>=7)
    {
        LaterGift(Player,Step,Pick);
        if (!Step.Line.IsEmpty()) Player.ClientNote(Step.Voice+TEXT(": ")+Step.Line);
    }
    if (Done && !Mark->Closed) StoryAdvance(Player.Slot);
    StorySync((!Hold || Done)?TEXT("story"):TEXT(""));
}

// Only server gameplay code supplies material counts and defeated creatures.
void ACampMode::StoryCredit(ACamper& Player,const FString& Kind,const FString& Item,int32 Amount)
{
    if (!Story.Day || !bReady || Slots.FindRef(Player.GetController())!=Player.Slot) return;
    const auto* Mark=Story.Focus(Player.Slot);
    const auto* Step=Mark?FStoryBook::Get().Task(Mark->Key):nullptr;
    if (Story.Day==1 && Item==TEXT("wood") && Kind==TEXT("gather"))
    {
        if (auto* State=GetGameState<ACampState>()) Story.Town.Flourish=State->StageTime();
        if (Step && Step->Kind==Kind && Player.Skills.Level(TEXT("building"))>=2)
            Player.ClientNote(Step->Voice+TEXT(": ")+Step->Line);
        StorySync({});
    }
    if (Step && Story.Working(Mark,Player.Slot) && Step->Kind==Kind && (Step->Material.IsEmpty()?Step->Target:Step->Material)==Item)
        StoryAdd(Player,*Step,Amount);
}

void ACamper::StoryInput(int32 Choice,bool Press)
{
    const auto* State=GetWorld()->GetGameState<ACampState>();
    if (Press && bJournal && KitchenPress(Choice)) return;
    if (!State || !State->Story.Day || (Press && (FitView || bJournal || bFence || Crossing() || InOpening()))) return;
    if (Press && Choice && Choice<=2 && DeepChoose(Choice==1?-1:1)) return;
    if (Press && LessonInput(false,Choice)) return;
    if (Press && Choice && AtProjects()) { ServerProject(Choice-1); return; }
    if (Press && KitchenPress(Choice)) return;
    const auto* Mark=State->Story.Focus(Slot);
    if (Press && !Choice && GardenPress(true)) return;
    const auto* Forge=FStoryBook::Get().Task(TEXT("tool_heads"));
    const auto& S=State->Story;
    if (Press && !Choice && RestStop::CanSharpen(*this,S))
    {
        ServerStory(TEXT("sharpen"),0,true);
        return;
    }
    // The grindstone stays open once Tobin has shown it, unless a lesson is
    // already waiting on this spot.
    if (Press && !Choice && !bInWood && S.Done(TEXT("sharpen")) && LaterDays::AtStone(GetActorLocation()) &&
        (!Mark || !FStoryBook::Get().Task(Mark->Key)->Place.Near(GetActorLocation())))
    {
        ServerStory(TEXT("sharpen"),0,true);
        return;
    }
    // New arrivals can still use the forge after the family has moved on.
    if (Press && Forge && S.HasForge() && S.Done(*Forge->Key) && Forge->Place.Near(GetActorLocation()) &&
        (!Mark || !FStoryBook::Get().Task(Mark->Key)->Place.Near(GetActorLocation())) &&
        (S.Forge.Bag(Slot).Tools.Num()<FForgeRules::Get().Recipes.Num() || S.Reforges(Slot) || S.Reforges(Slot,FSmithBag::Vest)))
        ServerStory(Forge->Key,Choice,true);
    else ServerStory(Mark?Mark->Key:TEXT("bed"),Choice,Press);
}

void ACamper::ServerStory_Implementation(const FString& Step,int32 Choice,bool Press)
{
    if (Step.Len()<=192)
        if (auto* Host=GetWorld()->GetAuthGameMode<ACampMode>()) Host->StoryInput(*this,Step,Choice,Press);
}

void ACampMode::StoryRelease(int32 Seat)
{
    if (Story.Forge.Bag(Seat).Holding)
    {
        Story.Forge.Open(Seat).Holding=false;
        StoryEvent(TEXT("hammer_paused"),Seat,TEXT("forge"),FStoryBook::Get().Task(TEXT("tool_heads")));
        StorySync(TEXT("hammer"));
    }
    if (!(Story.Hands & Bit(Seat))) return;
    Story.Hands&=~Bit(Seat);
    const auto* Mark=Story.Current();
    if (Mark && Mark->Key==TEXT("steady_wall"))
    {
        // The earliest slip sets the permanent angle. A re-grip can finish the job.
        const int32 Lean=1000-1000*Mark->Score(Seat)/Mark->Need;
        if (Lean>Story.Town.Crooked)
        {
            Story.Town.Crooked=Lean;
            TownEvent(TEXT("wall_slipped"),Seat,FStoryBook::Get().Task(Mark->Key)->Place.Point);
        }
    }
    if (Mark) StoryEvent(TEXT("story_released"),Seat,Mark->Key,FStoryBook::Get().Task(Mark->Key));
    StorySync(TEXT("released"));
}

void ACampMode::StoryInput(ACamper& Player,const FString& Key,int32 Choice,bool Press)
{
    const int32 Seat=Player.Slot;
    auto* PC=Player.GetController();
    if (!bReady || !Story.Day || !PC || !Seat || Slots.FindRef(PC)!=Seat || PC->GetPawn()!=&Player) return;
    if (!Press) { StoryRelease(Seat); return; }
    const auto* Page=Story.Page();
    if (!Page || !CanWork(Player) || !(Story.Present & Bit(Seat))) return;
    const auto* Mark=Story.Focus(Seat);
    if (Story.Busy(Seat) || (Mark && !Story.Working(Mark,Seat))) return;
    if (Key==TEXT("tool_heads"))
    {
        if (!Player.bInWood && Story.HasForge() && ((Mark && Mark->Key==Key) || Story.Done(TEXT("tool_heads"))))
            SmithInput(Player,Choice);
        return;
    }
    if (Key==TEXT("sharpen") && Story.Done(TEXT("sharpen")))
    {
        const bool Home=!Player.bInWood && LaterDays::AtStone(Player.GetActorLocation());
        if ((!Home && !RestStop::CanSharpen(Player,Story)) || Clock()<StoryNext.FindRef(Seat)) return;
        StoryNext.Add(Seat,Clock()+1.);
        Sharpen(Player);
        StorySync(TEXT("sharpen"));
        return;
    }
    if (!Mark && Story.Phase==FFamilyStory::Night && Key==TEXT("bed") && Choice==0)
    {
        if (!Page->Bed.Near(Player.GetActorLocation())) { Player.ClientNote(TEXT("Come closer to the cabin.")); return; }
        Story.Beds^=Bit(Seat);
        StoryEvent(TEXT("story_rest"),Seat,(Story.Beds&Bit(Seat))?TEXT("bed"):TEXT("awake"));
        if ((Story.Beds & Story.Present)==Story.Present) ChangePhase(FFamilyStory::Sleep);
        StorySync(TEXT("rest"));
        return;
    }
    if (!Mark || Mark->Key!=Key || Clock()<StoryNext.FindRef(Seat)) return;
    const auto* Step=FStoryBook::Get().Task(Key);
    if (!Step) return;
    if (!Mark->Owed(Seat))
    {
        if (Mark==Story.Current() && !Mark->Remaining(Story.Present))
        {
            StoryAdvance(Seat);
            StorySync(TEXT("continue"));
        }
        return;
    }
    const FString& Kind=Step->Kind;
    if (Kind==TEXT("go") || Kind==TEXT("gather") || Kind==TEXT("study") ||
        (Kind==TEXT("defeat") && !Page->Practice)) return;
    // Mission credit for these actions requires a checked inventory or a real harvest.
    if ((Step->Day==5 && Key!=TEXT("cut_straw")) || (Step->Day==6 && (Step->Each || Key==TEXT("new_dishes")))) return;
    if (Key==TEXT("spin_post") || Key==TEXT("leave_glade") || Key==TEXT("cast_first")) return;
    if (Step->Illustrated())
    {
        if (!Player.IsLocallyControlled() || !Step->Options.IsValidIndex(Choice-1) ||
            (Step->Day>=7 && !Step->Place.Near(Player.GetActorLocation()))) return;
        StoryAdd(Player,*Step,1,Choice);
        return;
    }
    if (Step->Options.IsEmpty() ? Choice!=0 : !Step->Options.IsValidIndex(Choice-1)) return;
    if (Step->Haul()) { Haul(Player,*Mark,*Step); return; }
    const bool Pouch=Key==TEXT("seed_pouch") && Story.Campaign();
    if (!(Pouch?Story.AtTeacher(Step->Giver,Player.GetActorLocation()):Step->Place.Near(Player.GetActorLocation())))
    { Player.ClientNote(TEXT("Move closer to the gold flag.")); return; }
    StoryNext.Add(Seat,Clock()+.12);
    if (Kind==TEXT("together"))
    {
        if (!(Story.Hands & Bit(Seat)))
        {
            Story.Hands|=Bit(Seat);
            StoryEvent(TEXT("story_held"),Seat,Key,Step);
            StorySync({});
        }
        return;
    }
    if (Step->Day==4 && !HunterGift(Player,*Step)) return;
    int32 Units=1;
    if (Kind==TEXT("deliver"))
    {
        if (Step->Material!=TEXT("wood") && Step->Material!=TEXT("stone")) return;
        int32& Stock=Step->Material==TEXT("wood")?Store.Layout.Wood:Store.Layout.Stone;
        Units=FMath::Min(Stock,Mark->Need-Mark->Score(Seat));
        if (!Units) { Player.ClientNote(TEXT("Gather some ")+Step->Material+TEXT(" first.")); return; }
        Stock-=Units;
        auto* State=GetGameState<ACampState>();
        State->Field=Store.Layout;
        State->Refresh();
    }
    if (!Step->Line.IsEmpty() && Step->Day<7) Player.ClientNote(Step->Voice+TEXT(": ")+Step->Line);
    StoryAdd(Player,*Step,Units,Choice);
}

void ACampMode::StoryTick(ACampState& State,float Dt)
{
    if (!bReady || !Story.Day || !Story.Present || State.Opening.Active()) return;
    const auto* Page=Story.Page();
    if (!Page) return;
    using S=FFamilyStory;
    StoryTime+=Dt;
    if (Story.Campaign() && !Story.Busy(1)) VillageTick(Dt);
    if (Story.Campaign() && Story.Day>=4) HuntTick(State,Dt);
    if (Story.Campaign() && Story.Day>=5) FarmTick(State);
    if (Story.HasFarm() && Story.Day>=6) KitchenTick(Dt);
    if (Story.Campaign() && Story.Phase==S::Dusk && Story.Busy(1)) { StoryTime=0; return; }
    if (Story.Phase==S::Morning && !Story.Finished && StoryTime>=Page->Fade)
    {
        ChangePhase(S::Daytime);
        LotsForDay(true);
        StoryBegin(Page->Steps[0]);
        StorySync(TEXT("morning"));
    }
    const double Sunset=Story.Day==4?FHuntRules::Get().Procession:Page->Fade;
    if (Story.Phase==S::Dusk && StoryTime>=Sunset)
    {
        ChangePhase(S::Night);
        StorySync(TEXT("night"));
    }
    if (Story.Phase==S::Sleep && StoryTime>=Page->Fade)
    {
        LotsForDay(false);
        if (Story.HasFarm()) FarmMorning();
        Story.Beds=0;
        const auto* Next=FStoryBook::Get().Days.Find(Story.Day+1);
        if (Next && Next->Practice==Page->Practice && !VisitPreviewDone(Story)) ++Story.Day;
        else Story.Finished=true;
        ChangePhase(S::Morning);
        if (Story.ReadyForCompany()) StoryEvent(TEXT("tutorial_completed"),1,TEXT("village"));
        StorySync(TEXT("wake"));
        return;
    }
    ACamper* Lead=nullptr;
    int32 Workers=0;
    for (const auto& Pair:Slots)
    {
        auto* Player=Cast<ACamper>(Pair.Key->GetPawn());
        if (!Player || !Player->Slot) continue;
        const int32 Seat=Player->Slot;
        if (Story.Forge.Bag(Seat).Holding)
        {
            if (CanWork(*Player) && !Player->bInWood) SmithTick(*Player);
            else StoryRelease(Seat);
        }
        const auto* Mark=Story.Focus(Seat);
        const auto* Step=Mark?FStoryBook::Get().Task(Mark->Key):nullptr;
        const bool Near=Step && Mark->Owed(Seat) && Step->Place.Near(Player->GetActorLocation()) &&
            CanWork(*Player) && Story.Working(Mark,Seat);
        if (Story.Hands & Bit(Seat))
        {
            if (!Near || Step->Kind!=TEXT("together")) StoryRelease(Seat);
            else { ++Workers; Lead=Player; }
        }
        if (Story.Phase==S::Night && (Story.Beds&Bit(Seat)) && !Page->Bed.Near(Player->GetActorLocation()))
        {
            Story.Beds&=~Bit(Seat);
            StoryEvent(TEXT("story_rest"),Seat,TEXT("awake"));
            StorySync(TEXT("awake"));
        }
        if (!Near) { StudyTime.Remove(Seat); continue; }
        if (Step->Kind==TEXT("go")) { StoryAdd(*Player,*Step,1); return; }
        if (Page->Practice && Step->Kind==TEXT("study"))
        {
            // The paper bird looks along +Y. Moving or walking round in front breaks the study.
            if (Player->GetVelocity().Size2D()>Step->Quiet || Player->GetActorLocation().Y>=Step->Place.Point.Y)
                StudyTime.Remove(Seat);
            else if ((StudyTime.FindOrAdd(Seat)+=Dt)>=Step->Seconds)
            {
                StoryAdd(*Player,*Step,1);
                return;
            }
        }
    }
    if (Lead && Story.Current())
    {
        StoryWork+=Dt*Workers;
        const auto* Step=FStoryBook::Get().Task(Story.Current()->Key);
        if (Step && StoryWork>=.05f)
        {
            const int32 Millis=FMath::FloorToInt(StoryWork*1000);
            StoryWork-=Millis*.001f;
            if (Step->Key==TEXT("push_cart"))
            {
                const auto* Mark=Story.Current();
                const auto& Lines=FKitchenRules::Get().Apologies;
                const int32 Prior=Lines.Num()*Mark->Score(1)/Mark->Need;
                const int32 N=FMath::Min(Lines.Num()-1,Lines.Num()*(Mark->Score(1)+Millis)/Mark->Need);
                if (Lines.IsValidIndex(N) && (!Mark->Score(1) || N>Prior))
                    for (const auto& Pair:Slots)
                        if (auto* P=Cast<ACamper>(Pair.Key->GetPawn()))
                            P->ClientNote(TEXT("Mags    ")+Lines[N]);
            }
            StoryAdd(*Lead,*Step,Millis);
        }
    }
}
