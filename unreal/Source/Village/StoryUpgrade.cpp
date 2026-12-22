#include "Story.h"
#include "CampRules.h"

// Only used to validate an old save. Reconstruct the former bills, ordering
// and score shapes before changing anything, including a load still in hand.
void FStoryBook::UseOldPages(int32 Format)
{
    // Ezgi used to design a house for Tobin, who already lives at his forge.
    if (auto* Page=Days.Find(7))
    {
        auto& Rows=Page->Steps;
        const int32 N=Rows.IndexOfByPredicate([](const auto& Row){ return Row.Key==TEXT("pick_mags"); });
        if (N!=INDEX_NONE)
        {
            FStoryTask House=Rows[N];
            House.Key=TEXT("pick_tobin");
            House.FirstStep=House.LastStep=false;
            Rows.Insert(MoveTemp(House),N+1);
        }
    }
    if (Format>=5) return;
    // Players used to build their first garden bed before planting it.
    if (auto* Page=Days.Find(5))
    {
        FStoryTask Bed;
        Bed.Key=Bed.First=TEXT("set_bed");
        Bed.Day=5;
        Bed.FirstStep=Bed.LastStep=Bed.Each=true;
        Bed.Brief.SetNum(3);
        Bed.DoneLines.SetNum(1);
        Page->Steps.Insert(MoveTemp(Bed),0);
    }
    if (Format>=4) return;
    // Every earlier campaign went straight to the lamps and the scarecrow.
    for (const auto* Key:{TEXT("road_stone"),TEXT("cut_straw")})
    {
        const auto* Added=Task(Key);
        if (!Added) continue;
        auto& Rows=Days[Added->Day].Steps;
        const int32 N=Rows.IndexOfByPredicate([&](const auto& Row){ return Row.Key==Key; });
        Rows.RemoveAt(N);
        if (!Rows.IsValidIndex(N)) continue;
        Rows[N].FirstStep=true;
        const FString First=Rows[N].Key;
        for (auto& Row:Rows) if (Row.First==Key) Row.First=First;
    }
    if (Format>=3) return;
    // Both previous campaigns had two extra steps at the start of day two.
    // Only the private validation copy of the book knows their score shapes.
    if (auto* Page=Days.Find(2))
    {
        FStoryTask Claim;
        Claim.Key=Claim.First=TEXT("claim_home");
        Claim.Day=2;
        Claim.FirstStep=Claim.Each=true;
        Claim.Brief.SetNum(2);
        FStoryTask Plan;
        Plan.Key=TEXT("town_plan");
        Plan.Day=2;
        Plan.First=Claim.Key;
        Plan.LastStep=true;
        Plan.Brief.SetNum(2);
        Plan.DoneLines.SetNum(1);
        Page->Steps.Insert(MoveTemp(Claim),0);
        Page->Steps.Insert(MoveTemp(Plan),1);
    }
    if (Format!=1) return;
    for (auto& Pair:Days)
    {
        auto& Page=Pair.Value;
        if (Page.Practice) continue;
        TArray<FStoryTask> Old;
        for (auto Step:Page.Steps)
        {
            if (Step.Key==TEXT("cottage_look") || Step.Key==TEXT("new_dishes")) continue;
            if (Step.Key==TEXT("steady_wall")) Step.Seconds=7;
            if (Step.Key==TEXT("pick_ribbon")) Step.Each=true;
            else if (Step.Illustrated())
            {
                Step.Options.Reset();
                if (Step.Key==TEXT("band_post")) Step.Kind=TEXT("do");
                else
                {
                    const bool Forge=Step.Key==TEXT("repair_4");
                    Step.Kind=TEXT("deliver");
                    Step.Amount=10;
                    for (int32 I=1;I<=(Forge?4:3);++I)
                    {
                        Step.Key=FString(Forge?TEXT("repair_"):TEXT("stall_"))+FString::FromInt(I);
                        Step.Material=(Forge && I%2)?TEXT("stone"):TEXT("wood");
                        Old.Add(Step);
                    }
                    continue;
                }
            }
            Old.Add(MoveTemp(Step));
        }
        Page.Steps=MoveTemp(Old);
    }
}

// Nobody loses a day over a house that is gone. Whoever was choosing it goes
// straight on to Wren's.
void FFamilyStory::RetireTobinsHouse()
{
    const int32 N=Steps.IndexOfByPredicate([](const auto& Mark){ return Mark.Key==TEXT("pick_tobin"); });
    if (N==INDEX_NONE) return;
    if (Steps[N].Closed) Steps.RemoveAt(N);
    else Steps[N].Key=TEXT("pick_wren");
}

// Hazel builds that first bed now. One already on the field stays there, and
// anyone still looking for a spot goes straight to the seeds.
bool FFamilyStory::RetireBedLesson(bool Talks)
{
    const int32 N=Steps.IndexOfByPredicate([](const auto& Mark){ return Mark.Key==TEXT("set_bed"); });
    if (N==INDEX_NONE) return true;
    const auto* Task=FStoryBook::Get().Task(TEXT("sow_pouch"));
    if (!Task) return false;
    if (Steps.IsValidIndex(N+1))
    {
        // They have met Hazel. Don't introduce her twice.
        Steps[N+1].Scene=0;
        Steps.RemoveAt(N);
        return true;
    }
    FStoryMark Mark;
    Mark.Key=Task->Key;
    Mark.Roster=Steps[N].Roster;
    Mark.Need=Task->Required(1);
    Mark.Counts.Init(0,8);
    Mark.Briefing.Init(0,8);
    Mark.Scene=Talks && Steps[N].Scene;
    Steps[N]=MoveTemp(Mark);
    return true;
}

bool FFamilyStory::RetireLandClaim(int32 Format)
{
    // Check genuine old receipts before removing them. Existing mailboxes
    // still accept deliveries, but nobody has to place or visit one.
    const auto* Claims=Find(TEXT("claim_home"));
    for (int32 I=1;I<=8;++I)
        if ((Town.Find(I)!=nullptr)!=bool(Claims && Claims->Score(I))) return false;
    auto Retired=[](const FStoryMark& M)
    {
        return M.Key==TEXT("claim_home") || M.Key==TEXT("town_plan");
    };
    const int32 Resume=Current() && Retired(*Current())?Current()->Roster:0;
    Steps.RemoveAll(Retired);
    if (Format==1 && !UpgradeLessons()) return false;
    if (Resume)
    {
        // Restart at Hale's first real conversation. Leave the choice and
        // its briefing completely unearned, even on a pre-dialogue save.
        const auto& First=Page()->Steps[0];
        auto& Mark=Steps.AddDefaulted_GetRef();
        Mark.Key=First.Key;
        Mark.Roster=Resume;
        Mark.Need=First.Required(1);
        Mark.Counts.Init(0,First.Each?8:1);
        if (First.Options.Num()) Mark.Picks.Init(0,Mark.Counts.Num());
        Mark.Briefing.Init(0,8);
        Mark.Scene=int32(First.Scene.Exists());
    }
    return true;
}

// The conversations have new lines. Anything already heard counts as heard,
// and a talk that was cut off in the middle starts again from the top.
void FStoryMark::Rewritten(const FStoryTask& Step)
{
    const bool Moved=Closed || Counts.ContainsByPredicate([](int32 Count){ return Count!=0; });
    for (int32& Seen:Briefing) if (Seen) Seen=Moved?Step.Brief.Num()+1:0;
    for (int32& Seen:Ending) if (Seen>1) Seen=Step.DoneLines.Num()+1+int32(Step.Card.Exists());
    if (Step.FirstStep && !Closed && !Moved && Step.Scene.Exists()) Scene=1;
}

namespace
{
void Archive(FStoryMark& Mark,const FStoryTask& Step)
{
    if (Step.FirstStep)
    {
        Mark.Briefing.Init(0,8);
        for (int32 Seat=1;Seat<=8;++Seat)
            if (Mark.Roster & CampRules::Roster::Bit(Seat)) Mark.Briefing[Seat-1]=Step.Brief.Num()+1;
    }
    if (Step.LastStep && Mark.Closed)
    {
        Mark.Ending.Init(0,8);
        for (int32 Seat=1;Seat<=8;++Seat)
            if (Mark.Roster & CampRules::Roster::Bit(Seat))
                Mark.Ending[Seat-1]=Step.DoneLines.Num()+1+int32(Step.Card.Exists());
    }
}

void OldChoice(FStoryMark& Mark,int32 Style)
{
    Mark.Need=1;
    Mark.Counts={int32(Mark.Closed)};
    Mark.Picks={Mark.Closed?Style:0};
}
}

bool FFamilyStory::UpgradeLessons()
{
    const auto& Book=FStoryBook::Get();
    TArray<FStoryMark> Updated;
    for (auto Mark:Steps)
    {
        const bool Repair=Mark.Key.StartsWith(TEXT("repair_"));
        if (Repair || Mark.Key.StartsWith(TEXT("stall_")))
        {
            const FString Last=Repair?TEXT("repair_4"):TEXT("stall_3");
            if (Mark.Closed && Mark.Key!=Last) continue;
            if (!Mark.Closed && Sites.InTransit())
            {
                if (Mark.Key==TEXT("repair_1") || Mark.Key==TEXT("repair_3")) ReturnStone=Sites.InTransit();
                else ReturnWood=Sites.InTransit();
                for (auto& Load:Sites.Loads) Load=0;
            }
            Mark.Key=Last;
            OldChoice(Mark,1);
        }
        if (Mark.Key==TEXT("band_post")) OldChoice(Mark,Town.Porch<0?2:1);
        if (Mark.Key==TEXT("steady_wall") || (Mark.Key==TEXT("pie_berries") && Done(TEXT("taste_stew"))))
        {
            // A completed pie lesson is grandfathered. No new recipes, XP,
            // materials or permanent taste bonuses are issued by this change.
            const bool Wall=Mark.Key==TEXT("steady_wall");
            FStoryMark Insert;
            Insert.Key=Wall?TEXT("cottage_look"):TEXT("new_dishes");
            const auto* Task=Book.Task(Insert.Key);
            if (!Task) return false;
            Insert.Roster=Mark.Roster;
            Insert.Closed=true;
            Insert.Need=Task->Amount;
            Insert.Counts={Insert.Need};
            if (Wall)
            {
                OldChoice(Insert,Town.Crooked?3:1);
                const int32 Time=Book.Task(Mark.Key)->Required(1);
                Mark.Counts[0]=Mark.Closed?Time:FMath::Min(Time-1,int32(int64(Time)*Mark.Counts[0]/Mark.Need));
                Mark.Need=Time;
            }
            Archive(Insert,*Task);
            Updated.Add(MoveTemp(Insert));
        }
        if (Mark.Key==TEXT("pick_ribbon"))
        {
            const auto Personal=Mark.Picks;
            int32 Favourite=0,Most=0;
            for (int32 Pick:Personal)
            {
                int32 Count=0;
                for (const int32 Other:Personal) if (Other==Pick) ++Count;
                if (Pick && Count>Most) { Most=Count; Favourite=Pick; }
            }
            OldChoice(Mark,Favourite);
            Mark.OldColours=Personal;
        }
        const auto* Step=Book.Task(Mark.Key);
        if (!Step) return false;
        Archive(Mark,*Step);
        Updated.Add(MoveTemp(Mark));
    }
    Steps=MoveTemp(Updated);
    return true;
}

// Mining for the road and straw for the scarecrow arrived after some villages
// had already done the work. They keep it. A job nobody has started yet opens
// on its new first step.
bool FFamilyStory::AddNewSteps()
{
    const auto& Book=FStoryBook::Get();
    static const TCHAR* const Added[][2]={{TEXT("road_stone"),TEXT("lamp_a")},{TEXT("cut_straw"),TEXT("raise_crow")}};
    for (const auto& Pair:Added)
    {
        const int32 N=Steps.IndexOfByPredicate([&](const auto& Mark){ return Mark.Key==Pair[1]; });
        if (N==INDEX_NONE) continue;
        const auto* Task=Book.Task(Pair[0]);
        if (!Task) return false;
        FStoryMark First;
        First.Key=Task->Key;
        First.Roster=Steps[N].Roster;
        First.Need=Task->Required(1);
        First.Closed=Steps[N].Closed || Steps[N].Score(1)>0;
        First.Counts={First.Closed?First.Need:0};
        First.Briefing=MoveTemp(Steps[N].Briefing);
        First.Scene=Steps[N].Closed?0:Steps[N].Scene;
        // The oldest saves have no conversations to move.
        if (First.Briefing.IsEmpty()) Archive(First,*Task);
        Steps[N].Briefing.Reset();
        if (!Steps[N].Closed) Steps[N].Scene=0;
        if (First.Closed) Steps.Insert(MoveTemp(First),N);
        else Steps[N]=MoveTemp(First);
    }
    return true;
}
