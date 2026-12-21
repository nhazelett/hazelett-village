#include "Camp.h"

FString FFamilyStory::Posted() const
{
    if (Phase==Daytime && Page())
        for (const auto& Job:Page()->Lots)
            if (!Job.Builder.IsEmpty() && (Job.Id!=TEXT("kitchen") || Done(TEXT("push_cart"))))
                if (const auto* Lot=Sites.Find(Job.Id); Lot && Lot->Stage<3) return Job.Id;
    return {};
}

void ACampMode::LotEvent(const FLotState& Lot,const TCHAR* Verb,int32 Seat,int32 Amount,const FString& What)
{
    auto Data=MakeShared<FJsonObject>();
    Data->SetStringField(TEXT("stage"),FVillagePlan::Name(Lot.Stage));
    Data->SetNumberField(TEXT("quarters"),Lot.Quarters);
    Data->SetNumberField(TEXT("wood"),Lot.Wood);
    Data->SetNumberField(TEXT("stone"),Lot.Stone);
    Data->SetNumberField(TEXT("contributors"),Lot.Contributors);
    if (Amount) Data->SetNumberField(TEXT("amount"),Amount);
    if (!What.IsEmpty()) Data->SetStringField(Amount?TEXT("material"):TEXT("builder"),What);
    FGatherSite Site;
    Site.Id=Lot.Id;
    Site.Point=(FCString::Strncmp(Verb,TEXT("bundle_"),7)==0)?FVillagePlan::Get().Pile:Lot.Plot().Door;
    Event(Verb,Seat,TEXT(""),&Site,Data);
}

void ACampMode::RaiseLot(const FString& Id,int32 Stage,int32 Seat)
{
    for (auto& Lot:Story.Sites.Lots)
        if (Lot.Id==Id && !Lot.Plot().Repair && Stage==Lot.Stage+1)
        {
            Lot.Stage=Stage;
            LotEvent(Lot,TEXT("lot_stage"),Seat);
        }
}

void ACampMode::LotsForDay(bool Morning)
{
    for (const auto& Job:Story.Page()->Lots)
    {
        if (!Morning)
        {
            if (Job.Overnight>=0) RaiseLot(Job.Id,Job.Overnight,0);
            continue;
        }
        if (!Story.Sites.Find(Job.Id))
        {
            auto& Lot=Story.Sites.Lots.AddDefaulted_GetRef();
            Lot.Id=Job.Id;
            Lot.Stage=Job.Stage;
            LotEvent(Lot,TEXT("lot_stage"));
        }
        else if (!Story.Sites.Find(Job.Id)->Plot().Repair) RaiseLot(Job.Id,Job.Stage,0);
        if (Story.Posted()==Job.Id) LotEvent(*Story.Sites.Find(Job.Id),TEXT("builder_posted"),0,0,Job.Builder);
    }
}

void ACampMode::Haul(ACamper& Player,const FStoryMark& Mark,const FStoryTask& Step)
{
    auto& Sites=Story.Sites;
    auto* Lot=Sites.Lots.FindByPredicate([&](const auto& L){return L.Id==Step.Place.Lot;});
    if (!Lot || &Mark!=Story.Current() || Player.bInWood) return;
    const auto& Plan=FVillagePlan::Get();
    const auto& Plot=Lot->Plot();
    const auto At=Player.GetActorLocation();
    const int32 Seat=Player.Slot;
    const bool Wood=Step.Material==TEXT("wood");
    if (Sites.Loads.IsEmpty()) Sites.Loads.Init(0,8);
    auto& Held=Sites.Loads[Seat-1];
    const int32 Left=Mark.Need-Mark.Score(Seat);
    if (Held)
    {
        if (!Step.Place.Near(At)) { Player.ClientNote(TEXT("Bring your bundle to the gold flag.")); return; }
        const int32 Units=Held;
        Held=0;
        (Wood?Lot->Wood:Lot->Stone)+=Units;
        Lot->Contributors|=CampRules::Roster::Bit(Seat);
        if (Plot.Repair)
        {
            ++Lot->Quarters;
            if (Lot->Quarters==4) Lot->Stage=3;
        }
        LotEvent(*Lot,TEXT("lot_delivery"),Seat,Units,Step.Material);
        if (Plot.Repair && Lot->Stage==3) LotEvent(*Lot,TEXT("lot_stage"),Seat);
        StoryNext.Add(Seat,Clock()+.12);
        StoryAdd(Player,Step,Units);
        return;
    }
    if (FVector::Dist2D(At,Plan.Pile)>Plan.Reach)
    {
        Player.ClientNote(TEXT("Pick up a bundle at the stockpile."));
        return;
    }
    int32& Stock=Wood?Store.Layout.Wood:Store.Layout.Stone;
    // A camper can resume a carried bundle on reload. When someone else needs
    // it at the pile first, return the absent camper's reservation exactly once.
    for (int32 I=0;I<Sites.Loads.Num();++I)
    {
        auto& Other=Sites.Loads[I];
        if (Other && !(Story.Present & (1<<I)) && (Sites.InTransit()==Left || Stock<Plot.Bundle))
        {
            LotEvent(*Lot,TEXT("bundle_returned"),I+1,Other,Step.Material);
            // Pass the already-paid load straight through, even at a full pile.
            Held=Other;
            Other=0;
            break;
        }
    }
    const int32 Count=Held ? Held : FMath::Min3(Stock,Plot.Bundle,Left-Sites.InTransit());
    if (Count<=0 || (Plot.Repair && Count<Plot.Bundle))
    {
        Player.ClientNote(Sites.InTransit()==Left?TEXT("The rest is already on its way."):
            TEXT("Gather some ")+Step.Material+TEXT(" first."));
        return;
    }
    if (!Held) Stock-=Count;
    Held=Count;
    auto* State=GetGameState<ACampState>();
    State->Field=Store.Layout;
    State->Refresh();
    StoryNext.Add(Seat,Clock()+.12);
    LotEvent(*Lot,TEXT("bundle_taken"),Seat,Count,Step.Material);
    StorySync(TEXT("bundle"));
}
