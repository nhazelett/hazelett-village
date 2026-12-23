#include "Camp.h"
#include "CampProfiles.h"
#include "LaterDays.h"
#include "Engine/World.h"
#include "GameFramework/Controller.h"
#include "GameFramework/CharacterMovementComponent.h"

bool FFamilyStory::ReadyForCompany() const
{
    const int32 Last=CampProfiles::LastLesson();
    if (!Campaign() || !Finished || Phase!=Morning || Steps.IsEmpty() || Day<Last) return false;
    const auto& Book=FStoryBook::Get();
    for (int32 I=1;I<=Last;++I)
    {
        const auto* Chapter=Book.Days.Find(I);
        if (!Chapter || Chapter->Practice || Chapter->Steps.IsEmpty()) return false;
        for (const auto& Task:Chapter->Steps)
        {
            const auto* Mark=Find(Task.Key);
            if (!Mark || !Mark->Closed || Mark->Score(1)!=Mark->Need) return false;
            if (Task.FirstStep && Mark->Line(1)<=Task.Brief.Num()) return false;
            if (Mark->Scene) return false;
            if (Task.LastStep && Mark->End(1)<=Task.DoneLines.Num()+int32(Task.Card.Exists())) return false;
        }
    }
    bool Ending=false;
    return !Reading(1,Ending);
}

bool FFamilyStory::HasLesson(const FStoryTask& Task,int32 Seat) const
{
    if (Task.Brief.IsEmpty() || Finished) return true;
    const auto* Mark=Find(Task.First);
    if (!Mark) return Day>Task.Day;
    return Seat?Mark->Line(Seat)>Task.Brief.Num():Mark->Briefing.Contains(Task.Brief.Num()+1);
}

bool FFamilyStory::Working(const FStoryMark* Mark,int32 Seat) const
{
    if (!Mark) return false;
    const auto* Task=FStoryBook::Get().Task(Mark->Key);
    return Task && HasLesson(*Task) && !Busy(Seat);
}

const FStoryMark* FFamilyStory::Reading(int32 Seat,bool& Ending) const
{
    Ending=false;
    if (!Campaign() || !CampRules::ValidSlot(Seat)) return nullptr;
    for (const auto& Mark:Steps)
    {
        if (Mark.Line(Seat)>0 && Mark.Line(Seat)<=FStoryBook::Get().Task(Mark.Key)->Brief.Num()) return &Mark;
        if (Mark.End(Seat)>0)
        {
            const auto* Task=FStoryBook::Get().Task(Mark.Key);
            // The card waits until the film after the last line is over.
            const bool Card=Task->Card.Exists() && !Mark.Scene;
            if (Mark.End(Seat)<=Task->DoneLines.Num()+int32(Card))
            {
                Ending=true;
                return &Mark;
            }
        }
    }
    return nullptr;
}

const FStoryMark* FFamilyStory::Showing(int32 Seat) const
{
    bool Ending=false;
    if (!Campaign() || Finished || Seat!=1 || Reading(Seat,Ending)) return nullptr;
    return Steps.FindByPredicate([](const auto& Mark){ return Mark.Scene>0; });
}

const FCutscene* FFamilyStory::Film(const FStoryMark& Mark) const
{
    const auto* Task=FStoryBook::Get().Task(Mark.Key);
    return !Task?nullptr:Mark.Closed?&Task->Finale:&Task->Scene;
}

bool FFamilyStory::Busy(int32 Seat) const
{
    bool Ending=false;
    return Reading(Seat,Ending) || Showing(Seat);
}

// The band plays through the last line of the night Tobin joins in.
bool FFamilyStory::Music() const
{
    const auto* Mark=Showing(1);
    const auto* Cut=Mark?Film(*Mark):nullptr;
    return Cut && Cut->Lines.IsValidIndex(Mark->Scene-1) && Cut->Lines[Mark->Scene-1].Shot==TEXT("music");
}

const FStoryMark* FFamilyStory::Offer(int32 Seat) const
{
    if (!Campaign() || Finished || Seat!=1 || Showing(Seat)) return nullptr;
    const auto* Mark=Focus(Seat);
    const auto* Step=Mark?FStoryBook::Get().Task(Mark->Key):nullptr;
    return Step && !HasLesson(*Step,Seat)?Find(Step->First):nullptr;
}

const FHouseLook* FFamilyStory::Look(const FPlot& Plot) const
{
    if (!Campaign() || Plot.Looks.IsEmpty()) return nullptr;
    for (const auto& Mark:Steps)
        if (Mark.Closed && Mark.Picks.Num() && Plot.Looks.IsValidIndex(Mark.Picks[0]-1) &&
            FStoryBook::Get().Task(Mark.Key)->Place.Lot==Plot.Id) return &Plot.Looks[Mark.Picks[0]-1];
    return nullptr;
}

const FStoryTask* FFamilyStory::Placed() const
{
    // Nobody leaves the spot until their closing words are over.
    bool Ending=false;
    const auto* Mark=Reading(1,Ending);
    if (!Ending) Mark=Current();
    return Mark?FStoryBook::Get().Task(Mark->Key):nullptr;
}

FVector FFamilyStory::Teacher(const FString& Name) const
{
    const auto& Plan=FVillagePlan::Get();
    const auto& Book=FStoryBook::Get();
    // Whoever has the next job waits where the work is.
    if (const auto* Task=Placed(); Task && Task->Giver==Name && Task->Stand.Num() &&
        Task->Key!=TEXT("steady_wall")) return Task->Stand[0];
    if (Name==TEXT("Mayor Hale"))
    {
        if (Current() && Current()->Key==TEXT("steady_wall"))
        {
            const auto& Lot=Plan.Lots[TEXT("cottage")];
            return Lot.Local(Lot.Depth*.5+112,112,0);
        }
        return Town.Homes.IsEmpty()?Plan.Mayor:Town.Mayor;
    }
    if (Name==TEXT("Tobin"))
    {
        const auto& R=FForgeRules::Get();
        if (Phase==Night) return R.Stage;
        return Plan.Lots[TEXT("forge")].Local(R.Smith.X,R.Smith.Y,R.Smith.Z);
    }
    if (Name==TEXT("Wren") && Day>=8 && (Phase==Night || Phase==Sleep)) return LaterDays::WrenSeat();
    if (Name==TEXT("Wren"))
        return Day==4 && Done(TEXT("waystone"))?Plan.Border+FVector(116,-130,0):FHuntRules::Wren();
    if (Name==TEXT("Hazel"))
    {
        if (Done(TEXT("show_harvest")))
        {
            if (Garden::AtDisplay(*this) || Phase==Night || Phase==Dusk || Phase==Sleep)
                return Garden::Evening(*this);
            return FFarmRules::Get().SeedTable.At()+FVector(-84,57,0);
        }
        return Book.Task(TEXT("raise_crow"))->Place.Point+FVector(-20,-181,0);
    }
    if (Name==TEXT("Mags"))
    {
        if (!Done(TEXT("push_cart"))) return Book.Task(TEXT("push_cart"))->Place.Point+FVector(52,-174,0);
        return Plan.Lots[TEXT("kitchen")].Local(218,-214,0);
    }
    if (LaterDays::Visitor(Name)) return LaterDays::Spot(Name,*this)*FVector(1,1,0);
    if (Name==TEXT("Clem")) return FVector(264,-100,0);
    if (Day==1 && Done(TEXT("first_load")) && !Done(TEXT("road_stone")))
        return Book.Task(TEXT("build_bed"))->Place.Point+FVector(114,-178,0);
    return Book.Task(TEXT("meet_bramble"))->Place.Point;
}

const FStoryTask* FFamilyStory::Revisit(const FVector& Here) const
{
    if (!Finished || !Campaign()) return nullptr;
    const FStoryTask* Nearest=nullptr;
    double Range=FSkillBook::Get().Workshop.Talk;
    for (int32 I=Steps.Num()-1;I>=0;--I)
    {
        const auto* Task=FStoryBook::Get().Task(Steps[I].Key);
        if (!Steps[I].Closed || !Task || !Task->LastStep || Task->Card.Closing.IsEmpty()) continue;
        const double Dist=FVector::Dist2D(Teacher(Task->Giver),Here);
        if (Dist<Range) { Nearest=Task; Range=Dist; }
    }
    return Nearest;
}

bool FFamilyStory::AtTeacher(const FString& Name,const FVector& P) const
{
    if (Name==TEXT("Mags") && Done(TEXT("push_cart")) && !Done(TEXT("stall_3")) &&
        Kitchen.Time-Kitchen.Rolled<FKitchenRules::Get().RollSeconds) return false;
    return FVector::Dist2D(P,Teacher(Name))<=295.;
}

bool ACamper::LessonInput(bool Skip,int32 Pick)
{
    const auto* State=GetWorld()->GetGameState<ACampState>();
    if (!State || !State->Story.Campaign() || InOpening() || Crossing()) return false;
    const auto& S=State->Story;
    bool Ending=false;
    if (const auto* Page=S.Reading(Slot,Ending))
    {
        if (!Pick) ServerLesson(Page->Key,Ending?Page->End(Slot):Page->Line(Slot),Ending,Skip);
        return true;
    }
    if (const auto* Film=S.Showing(Slot))
    {
        if (!Pick) ServerScene(Film->Key,Film->Scene,Skip);
        return true;
    }
    const auto* Offer=S.Offer(Slot);
    const auto* Focus=S.Focus(Slot);
    if (Offer)
    {
        const auto& Task=*FStoryBook::Get().Task(Offer->Key);
        if (S.AtTeacher(Task.Giver,GetActorLocation()))
        {
            if (!Skip && !Pick) ServerLesson(Offer->Key,0,false,false);
            return true;
        }
        if (!S.HasLesson(Task)) return false;
    }
    if (Focus && FStoryBook::Get().Task(Focus->Key)->Illustrated())
    {
        if (Pick>0) ServerStory(Focus->Key,Pick,true);
        return true;
    }
    return false;
}

void ACamper::ServerLesson_Implementation(const FString& Key,int32 Cursor,bool End,bool Skip)
{
    if (Key.Len()<=192 && Cursor>=0 && Cursor<=5)
        if (auto* Host=GetWorld()->GetAuthGameMode<ACampMode>()) Host->LessonInput(*this,Key,Cursor,End,Skip);
}

void ACamper::ServerScene_Implementation(const FString& Key,int32 Cursor,bool Skip)
{
    if (Key.Len()<=192 && Cursor>0 && Cursor<=StoryLines)
        if (auto* Host=GetWorld()->GetAuthGameMode<ACampMode>()) Host->SceneInput(*this,Key,Cursor,Skip);
}

void ACampMode::SceneInput(ACamper& Player,const FString& Key,int32 Cursor,bool Skip)
{
    auto* PC=Player.GetController();
    if (!bReady || !PC || Slots.FindRef(PC)!=Player.Slot || PC->GetPawn()!=&Player ||
        Player.Crossing() || Player.InOpening()) return;
    const auto* Showing=Story.Showing(Player.Slot);
    if (!Showing || Showing->Key!=Key || Showing->Scene!=Cursor) return;
    auto& Mark=Story.Steps[Showing-Story.Steps.GetData()];
    const bool Over=Skip || Cursor>=Story.Film(Mark)->Lines.Num();
    Mark.Scene=Over?0:Cursor+1;
    const auto* Task=FStoryBook::Get().Task(Key);
    if (Over) StoryEvent(TEXT("scene_finished"),Player.Slot,Task->Mission,Task,Cursor);
    StorySync(TEXT("scene"));
}

void ACampMode::LessonInput(ACamper& Player,const FString& Key,int32 Cursor,bool End,bool Skip)
{
    const int32 Seat=Player.Slot;
    auto* PC=Player.GetController();
    if (!bReady || !Story.Campaign() || !PC || !CampRules::ValidSlot(Seat) || Slots.FindRef(PC)!=Seat ||
        PC->GetPawn()!=&Player || !(Story.Present & CampRules::Roster::Bit(Seat)) ||
        Player.Crossing() || Player.InOpening() || Player.Blade.Down()) return;
    bool Ending=false;
    const auto* Page=Story.Reading(Seat,Ending);
    if (!Page) Page=Story.Offer(Seat);
    if (!Page || End!=Ending || Page->Key!=Key || (End?Page->End(Seat):Page->Line(Seat))!=Cursor) return;
    const auto& Task=*FStoryBook::Get().Task(Key);
    auto& Mark=Story.Steps[Page-Story.Steps.GetData()];
    if (End)
    {
        if (Cursor<=Task.DoneLines.Num()) Mark.Ending[Seat-1]=Skip?Task.DoneLines.Num()+1:Cursor+1;
        else
        {
            if (!Task.Card.Exists()) return;
            ++Mark.Ending[Seat-1];
            StoryEvent(TEXT("job_card_seen"),Seat,Task.Mission,&Task);
            if (Task.Day==1 && Story.Phase==FFamilyStory::Dusk && Player.IsLocallyControlled()) StoryMovie(false);
        }
    }
    else if (!Cursor)
    {
        if (Skip || Player.bInWood || !Story.AtTeacher(Task.Giver,Player.GetActorLocation()) ||
            !Player.GetCharacterMovement()->IsMovingOnGround()) return;
        StoryRelease(Seat);
        Mark.Briefing[Seat-1]=1;
        StoryEvent(TEXT("conversation_started"),Seat,Task.Mission,&Task);
    }
    else
    {
        const bool Started=Story.HasLesson(Task);
        const int32 Next=Skip?Task.Brief.Num()+1:Cursor+1;
        Mark.Briefing[Seat-1]=Next;
        if (Next>Task.Brief.Num())
        {
            StoryEvent(TEXT("briefing_heard"),Seat,Task.Mission,&Task,Skip?Cursor:Task.Brief.Num());
            if (!Started) StoryEvent(TEXT("mission_started"),Seat,Task.Mission,&Task);
            if (!Started && Key==TEXT("first_pot")) RaiseLot(TEXT("kitchen"),2,0);
            if (!Mark.Closed && Task.Kind==TEXT("talk") && Task.FirstStep &&
                (Task.Day!=4 || HunterGift(Player,Task)))
            {
                StoryAdd(Player,Task,1);
                return;
            }
        }
    }
    StorySync(TEXT("conversation"));
}

void ACampMode::BuildForLesson(const FStoryTask& Step,int32 Score,int32 Need)
{
    if (Step.Key==TEXT("outcrop_ore"))
    {
        for (auto& Lot:Story.Sites.Lots)
            if (Lot.Id==TEXT("forge"))
                while (Lot.Quarters<4*Score/Need)
                {
                    ++Lot.Quarters;
                    ++Lot.VillageWork;
                    if (Lot.Quarters==4) Lot.Stage=3;
                    LotEvent(Lot,TEXT("lot_stage"),0);
                }
    }
    if (Step.Key==TEXT("band_post")) Story.Town.Porch=1;
    if (Step.Key==TEXT("cottage_look") && Story.Find(Step.Key)->Picks[0]==3) Story.Town.Crooked=780;
    if (Step.Key==TEXT("first_pot")) RaiseLot(TEXT("kitchen"),3,0);
}
