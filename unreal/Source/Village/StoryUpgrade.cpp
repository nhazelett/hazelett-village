#include "Story.h"
#include "CampRules.h"

// Only used to validate an old save. Reconstruct the former bills, ordering
// and score shapes before changing anything, including a load still in hand.
void FStoryBook::UseOldPages(int32 Format)
{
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
    }
    return true;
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
