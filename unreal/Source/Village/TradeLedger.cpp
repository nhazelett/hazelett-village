#include "TradeLedger.h"
#include "Camp.h"
#include "CampRules.h"
#include "Engine/World.h"
#include "GameFramework/PlayerController.h"

using FTradeObject=TSharedPtr<FJsonObject>;

bool FWorkshopRules::Load(const FTradeObject& Data)
{
    const FTradeObject *Rules=nullptr,*People=nullptr;
    if (!Data->TryGetObjectField(TEXT("workshop"),Rules) ||
        !(*Rules)->TryGetNumberField(TEXT("talk_cm"),Talk) ||
        !(*Rules)->TryGetNumberField(TEXT("fence_wood"),Wood) ||
        !(*Rules)->TryGetNumberField(TEXT("fence_cm"),Span) ||
        !(*Rules)->TryGetNumberField(TEXT("reach_cm"),Reach) ||
        !(*Rules)->TryGetNumberField(TEXT("keep_clear_cm"),Ring) ||
        !(*Rules)->TryGetNumberField(TEXT("edge_cm"),Edge) ||
        !(*Rules)->TryGetNumberField(TEXT("limit"),Limit) ||
        !(*Rules)->TryGetNumberField(TEXT("yield_ceiling"),Ceiling) ||
        !(Talk>0 && Wood>0 && Span>0 && Reach>Span && Ring>=0 && Edge>Ring &&
          Limit>0 && Limit<=1024 && Edge<=2850 && Ceiling>=1 && Ceiling<=10) ||
        !Data->TryGetObjectField(TEXT("teachers"),People)) return false;
    for (const auto& Pair:(*People)->Values)
    {
        const FTradeObject* Row=nullptr;
        const TArray<TSharedPtr<FJsonValue>>* Coords=nullptr;
        FTeacherNote Teacher;
        if (!Pair.Value->TryGetObject(Row) || !(*Row)->TryGetStringField(TEXT("name"),Teacher.Name) ||
            !(*Row)->TryGetStringField(TEXT("line"),Teacher.Line)) return false;
        if ((*Row)->HasField(TEXT("at_cm")))
        {
            FVector P;
            if (!(*Row)->TryGetArrayField(TEXT("at_cm"),Coords) || Coords->Num()!=3 ||
                !(*Coords)[0]->TryGetNumber(P.X) || !(*Coords)[1]->TryGetNumber(P.Y) ||
                !(*Coords)[2]->TryGetNumber(P.Z) || P.ContainsNaN()) return false;
            Teacher.At=P;
        }
        Teachers.Add(FString(Pair.Key.ToView()),MoveTemp(Teacher));
    }
    return true;
}

const FSkillUnlock* FSkillBook::Unlock(const FString& Key,const FSkillDefinition*& Skill) const
{
    for (const auto& Def:Skills)
        for (const auto& Item:Def.Unlocks)
            if (Item.Id==Key || Item.Opens.Contains(Key)) { Skill=&Def; return &Item; }
    Skill=nullptr;
    return nullptr;
}

FString FVillageSkills::Gate(const FString& Key) const
{
    if (Key.IsEmpty()) return {};
    const FSkillDefinition* Def=nullptr;
    const auto* Item=FSkillBook::Get().Unlock(Key,Def);
    if (!Item) return TEXT("That isn't available here.");
    if (Level(Def->Id)>=Item->Level) return {};
    return FString::Printf(TEXT("Needs %s level %d"),*Def->Name,Item->Level);
}

int32 FVillageSkills::Yield(bool Tree,int32 Base)
{
    // Bank fractional pieces on the worker. Repeated small cuts count too.
    const auto& Book=FSkillBook::Get();
    double& Remainder=Tree?WoodCarry:StoneCarry;
    const double Extra=Base*(Book.Workshop.Ceiling-1)*Book.Bonus(Level(Tree?TEXT("building"):TEXT("mining")));
    Remainder+=Extra;
    const int32 Whole=FMath::FloorToInt(Remainder);
    Remainder-=Whole;
    return Base+Whole;
}

FString FVillageSkills::Waiting(const FVector& Here,const FFamilyStory& Story) const
{
    const auto& Book=FSkillBook::Get();
    for (const auto& Key:Pending)
    {
        const FSkillDefinition* Skill=nullptr;
        if (!Book.Unlock(Key,Skill) || !Gate(Key).IsEmpty()) continue;
        const auto* Teacher=Book.Workshop.Teachers.Find(Skill->Owner);
        if (!Teacher) continue;
        auto At=Teacher->At;
        if (Skill->Owner==TEXT("bramble") && Story.Campaign()) At=Story.Teacher(Teacher->Name);
        if (Skill->Owner==TEXT("hazel") && Story.HasFarm()) At=Story.Teacher(Teacher->Name);
        if (Skill->Owner==TEXT("wren") && Story.HasHunt() && Story.Done(TEXT("feather_map")) &&
            Story.Phase!=FFamilyStory::Night) At=Story.Teacher(Teacher->Name);
        if (Skill->Owner==TEXT("mags") && Story.HasKitchen() && Story.Done(TEXT("stall_3")))
            At=Story.Phase==FFamilyStory::Night?FKitchenRules::Get().SupperTable.At():
                FVillagePlan::Get().Lots[TEXT("kitchen")].Local(218,-214,0);
        if (Skill->Owner==TEXT("tobin") && Story.HasForge())
        {
            const auto& Rules=FForgeRules::Get();
            const auto& D=Rules.Smith;
            At=Story.Phase==FFamilyStory::Night ? Rules.Stage : Story.Sites.Find(TEXT("forge"))->Plot().Local(D.X,D.Y,D.Z);
        }
        if (At && FVector::Dist2D(At.GetValue(),Here)<=Book.Workshop.Talk) return Skill->Owner;
    }
    return {};
}

void ACamper::VisitTeacher()
{
    if (!InOpening() && !Crossing() && !bInWood && !FitView && !bJournal && !InLesson &&
        !bTakingNote && Chat.Brief.IsEmpty() && !UsingPost() && !HasBowOut()) ServerVisitTeacher();
}

void ACamper::ServerVisitTeacher_Implementation()
{
    if (InOpening() || Crossing() || bInWood) return;
    if (auto* Host=GetWorld()->GetAuthGameMode<ACampMode>()) Host->MentionUnlock(*this);
}

void ACampMode::MentionUnlock(ACamper& Player)
{
    if (!bReady || !Player.GetController() || Slots.FindRef(Player.GetController())!=Player.Slot) return;
    if (Story.Window(Player.Slot).Task) return;
    const auto& Book=FSkillBook::Get();
    const auto Speaker=Player.Skills.Waiting(Player.GetActorLocation(),Story);
    if (Speaker.IsEmpty())
    {
        const auto* Visit=Story.Revisit(Player.GetActorLocation());
        if (!Visit) return;
        Player.ClientTeacher(Visit->Giver,Visit->Card.Closing);
        FGatherSite Site;
        Site.Id=Visit->Mission;
        Site.Point=Story.Teacher(Visit->Giver);
        auto Details=MakeShared<FJsonObject>();
        Details->SetStringField(TEXT("giver"),Visit->Giver);
        Event(TEXT("villager_spoken"),Player.Slot,TEXT(""),&Site,Details);
        return;
    }
    const auto& Teacher=Book.Workshop.Teachers[Speaker];
    for (int32 I=0;I<Player.Skills.Pending.Num();++I)
    {
        const FSkillDefinition* Def=nullptr;
        const auto* Item=Book.Unlock(Player.Skills.Pending[I],Def);
        if (!Item || Def->Owner!=Speaker || !Player.Skills.Gate(Item->Id).IsEmpty()) continue;
        const auto Words=Teacher.Line.Replace(TEXT("{item}"),*Item->Name);
        if (Story.Campaign()) Player.ClientTeacher(Teacher.Name,Words);
        else Player.ClientNote(Teacher.Name+TEXT("   ")+Words);
        Player.Skills.Pending.RemoveAt(I);
        Player.ForceNetUpdate();
        FGatherSite Site;
        Site.Id=Speaker;
        Site.Point=Player.GetActorLocation();
        auto Details=MakeShared<FJsonObject>();
        Details->SetStringField(TEXT("unlock"),Item->Id);
        Event(TEXT("unlock_mentioned"),Player.Slot,TEXT(""),&Site,Details);
        Save(TEXT("visit"));
        return;
    }
}

void ACamper::ClientNote_Implementation(const FString& Line)
{
    if (Session.Feed.Num()>=5) Session.Feed.RemoveAt(0);
    Session.Feed.Add({Line,FPlatformTime::Seconds()+6.,true});
#if !UE_BUILD_SHIPPING
    UE_LOG(LogTemp,Display,TEXT("TRADE_NOTE %d %s"),Slot,*Line);
#endif
}

bool FFamilyRecord::Add(int32 Slot,int64 Personal)
{
    ++Total;
    if (Best>=Personal) return false;
    Best=Personal;
    Leader=Slot;
    return true;
}

void FFamilyRecord::Write(const FTradeObject& Parent,const TCHAR* Key) const
{
    auto Row=MakeShared<FJsonObject>();
    Row->SetNumberField(TEXT("total"),double(Total));
    Row->SetNumberField(TEXT("best"),double(Best));
    Row->SetNumberField(TEXT("leader"),Leader);
    Parent->SetObjectField(Key,Row);
}

bool FFamilyRecord::Restore(const FTradeObject& Parent,const TCHAR* Key)
{
    const FTradeObject* Row=nullptr;
    return Parent->TryGetObjectField(Key,Row) && (*Row)->TryGetNumberField(TEXT("total"),Total) &&
        (*Row)->TryGetNumberField(TEXT("best"),Best) && (*Row)->TryGetNumberField(TEXT("leader"),Leader) &&
        Total>=Best && Best>=0 && (Best?CampRules::ValidSlot(Leader):!Leader && !Total);
}

void ACampMode::CountHarvest(ACamper& Worker,bool Tree)
{
    auto& Counter=Tree?Trade.Trees:Trade.Rocks;
    const int64 Personal=Tree?++Worker.Skills.Trees:++Worker.Skills.Rocks;
    const int64 Here=Tree?++Worker.Skills.LocalTrees:++Worker.Skills.LocalRocks;
    const bool Best=Counter.Add(Worker.Slot,Here);
    if (auto* State=GetGameState<ACampState>())
    {
        State->Trade.Trees=Trade.Trees;
        State->Trade.Rocks=Trade.Rocks;
    }
    FGatherSite Site;
    Site.Id=Tree?TEXT("trees_felled"):TEXT("rocks_mined");
    Site.Point=Worker.GetActorLocation();
    auto Info=MakeShared<FJsonObject>();
    Info->SetNumberField(TEXT("personal"),double(Personal));
    Info->SetNumberField(TEXT("family_total"),double(Counter.Total));
    Info->SetBoolField(TEXT("family_best"),Best);
    Event(TEXT("record_set"),Worker.Slot,TEXT(""),&Site,Info);
}

FTradeObject FTradeLedger::Snapshot() const
{
    auto State=MakeShared<FJsonObject>();
    Trees.Write(State,TEXT("trees_felled"));
    Rocks.Write(State,TEXT("rocks_mined"));
    TArray<TSharedPtr<FJsonValue>> Objects;
    for (const auto& Fence:Fences) Objects.Add(MakeShared<FJsonValueObject>(Fence.Snapshot()));
    State->SetArrayField(TEXT("fences"),Objects);
    return State;
}

bool FTradeLedger::Restore(const FTradeObject& Root)
{
    *this=FTradeLedger();
    if (!Root->HasField(TEXT("trade"))) return true;
    const FTradeObject* State=nullptr;
    const TArray<TSharedPtr<FJsonValue>>* Objects=nullptr;
    if (!Root->TryGetObjectField(TEXT("trade"),State) || !Trees.Restore(*State,TEXT("trees_felled")) ||
        !Rocks.Restore(*State,TEXT("rocks_mined")) || !(*State)->TryGetArrayField(TEXT("fences"),Objects) ||
        Objects->Num()>FSkillBook::Get().Workshop.Limit) return false;
    for (const auto& Value:*Objects)
    {
        const FTradeObject* Obj=nullptr;
        FCampFence Piece;
        if (!Value->TryGetObject(Obj) || !(*Obj)->TryGetNumberField(TEXT("x"),Piece.X) ||
            !(*Obj)->TryGetNumberField(TEXT("y"),Piece.Y) || !(*Obj)->TryGetBoolField(TEXT("along_y"),Piece.AlongY) ||
            !(*Obj)->TryGetNumberField(TEXT("builder"),Piece.Builder) || !CampRules::ValidSlot(Piece.Builder) ||
            !(*Obj)->TryGetNumberField(TEXT("wood"),Piece.Paid) || Piece.Paid<=0 ||
            !Piece.Valid() || Find(Piece)!=INDEX_NONE) return false;
        Fences.Add(Piece);
    }
    return true;
}
