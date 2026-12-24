#include "VillageSkills.h"
#include "Camp.h"
#include "Spells.h"
#include "TrailRules.h"
#include "Engine/World.h"
#include "GameFramework/PlayerState.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"
#include "Serialization/JsonSerializer.h"

const FSkillBook& FSkillBook::Get()
{
    static const FSkillBook Book=[](){
        FSkillBook Result;
        Result.Valid=Result.Load();
        return Result;
    }();
    return Book;
}

const FSkillDefinition* FSkillBook::Find(const FString& Id) const
{
    return Skills.FindByPredicate([&](const auto& Row){ return Row.Id==Id; });
}

bool FSkillBook::Load()
{
    using Object=TSharedPtr<FJsonObject>;
    using List=TArray<TSharedPtr<FJsonValue>>;
    FString Text;
    Object Data;
    const Object *XP=nullptr, *Work=nullptr;
    const List* Pages=nullptr;
    double Format=0;
    if (!FFileHelper::LoadFileToString(Text,*(FPaths::ProjectDir()/TEXT("World/skills.json"))) ||
        !FJsonSerializer::Deserialize(TJsonReaderFactory<>::Create(Text),Data) || !Data ||
        !Data->TryGetNumberField(TEXT("format"),Format) || Format!=1 ||
        !Data->TryGetObjectField(TEXT("xp"),XP) || !Data->TryGetObjectField(TEXT("actions"),Work) ||
        !Data->TryGetArrayField(TEXT("skills"),Pages) || Pages->IsEmpty()) return false;
    auto Read=[&](const TCHAR* Key,double& Out){
        return (*XP)->TryGetNumberField(Key,Out) && Out>0 && Out<=1.e6;
    };
    if (!Read(TEXT("first"),First) || !Read(TEXT("step"),Step) || !Read(TEXT("maximum"),Maximum) ||
        First>Maximum || !Read(TEXT("normal"),Normal) || !Read(TEXT("tier_gain"),TierGain) ||
        !Read(TEXT("specialty"),Specialty) || !Read(TEXT("fresh_below"),FreshBelow) || FreshBelow>1 ||
        !Read(TEXT("fresh"),Fresh) || !Read(TEXT("mentor"),Mentor) || Mentor<1 ||
        !Read(TEXT("mentor_gap"),MentorGap) || !Read(TEXT("mentor_metres"),MentorMetres) ||
        !Read(TEXT("mentor_seconds"),MentorSeconds) || !Read(TEXT("bonus_midpoint"),Midpoint)) return false;
    const Object* Power=nullptr;
    if (!Data->TryGetObjectField(TEXT("sword_power"),Power) ||
        !(*Power)->TryGetNumberField(TEXT("per_level"),PowerPerLevel) || !(PowerPerLevel>=0 && PowerPerLevel<=1) ||
        !(*Power)->TryGetNumberField(TEXT("until"),PowerUntil) || !(PowerUntil>=1 && PowerUntil<=1000) ||
        !(*Power)->TryGetNumberField(TEXT("after"),PowerAfter) || !(PowerAfter>=0 && PowerAfter<=1)) return false;
    TSet<FString> Keys;
    for (const auto& Value:*Pages)
    {
        const Object* Row=nullptr;
        const List* Milestones=nullptr;
        FSkillDefinition Skill;
        if (!Value->TryGetObject(Row) || !(*Row)->TryGetStringField(TEXT("id"),Skill.Id) ||
            Skill.Id.IsEmpty() || Find(Skill.Id) || !(*Row)->TryGetStringField(TEXT("name"),Skill.Name) ||
            !(*Row)->TryGetStringField(TEXT("group"),Skill.Group) ||
            !(*Row)->TryGetStringField(TEXT("owner"),Skill.Owner) ||
            !(*Row)->TryGetStringField(TEXT("ceiling"),Skill.Ceiling) ||
            !(*Row)->TryGetArrayField(TEXT("unlocks"),Milestones)) return false;
        int32 Previous=0;
        for (const auto& Entry:*Milestones)
        {
            FSkillUnlock Item;
            const Object* Fields=nullptr;
            if (!Entry->TryGetObject(Fields) || !(*Fields)->TryGetNumberField(TEXT("level"),Item.Level) ||
                Item.Level<=Previous || !(*Fields)->TryGetStringField(TEXT("id"),Item.Id) ||
                Item.Id.IsEmpty() || Keys.Contains(Item.Id) ||
                !(*Fields)->TryGetStringField(TEXT("name"),Item.Name) || Item.Name.IsEmpty()) return false;
            Keys.Add(Item.Id);
            if ((*Fields)->HasField(TEXT("opens")) &&
                !(*Fields)->TryGetStringArrayField(TEXT("opens"),Item.Opens)) return false;
            for (const auto& Key:Item.Opens)
            {
                if (Key.IsEmpty() || Keys.Contains(Key)) return false;
                Keys.Add(Key);
            }
            Previous=Item.Level;
            Skill.Unlocks.Add(MoveTemp(Item));
        }
        Skills.Add(MoveTemp(Skill));
    }
    for (const auto& Pair:(*Work)->Values)
    {
        const Object* Entry=nullptr;
        FSkillAction Action;
        if (!Pair.Value->TryGetObject(Entry) || !(*Entry)->TryGetStringField(TEXT("skill"),Action.Skill) ||
            !Find(Action.Skill) || !(*Entry)->TryGetNumberField(TEXT("units"),Action.Units) ||
            !(Action.Units>0 && Action.Units<=1000)) return false;
        Actions.Add(FString(Pair.Key.ToView()),MoveTemp(Action));
    }
    if (Actions.IsEmpty() || !Workshop.Load(Data) || !Keys.Contains(TEXT("fence"))) return false;
    for (const auto& Def:Skills)
        if (!Def.Unlocks.IsEmpty() && !Workshop.Teachers.Contains(Def.Owner)) return false;
    return true;
}

namespace
{
struct FOath { const TCHAR *Id, *Trade, *Title; };
constexpr FOath Oaths[]={
    {TEXT("farmer"),TEXT("farming"),TEXT("Farmer")},
    {TEXT("builder"),TEXT("building"),TEXT("Builder")},
    {TEXT("hunter"),TEXT("hunting"),TEXT("Hunter")},
    {TEXT("miner"),TEXT("mining"),TEXT("Miner")},
    {TEXT("smith"),TEXT("smithing"),TEXT("Smith")},
    {TEXT("cook"),TEXT("cooking"),TEXT("Cook")},
    {TEXT("clothier"),TEXT("tailoring"),TEXT("Clothier")},
};
}

const TCHAR* FVillageSkills::TradeOf(const FString& Oath)
{
    for (const auto& Row:Oaths) if (Oath==Row.Id) return Row.Trade;
    return nullptr;
}

const TCHAR* FVillageSkills::Title() const
{
    for (const auto& Row:Oaths) if (Specialty==Row.Trade) return Row.Title;
    return TEXT("");
}

// Vitals load before the rest of the row, so the limit is read on its own.
int32 FVillageSkills::HeartIn(const TSharedPtr<FJsonObject>& Player)
{
    double N=0;
    if (!Player || !Player->TryGetNumberField(TEXT("bonus_health"),N)) return 0;
    return N>=0 && N<=100 && N==FMath::FloorToDouble(N)?int32(N):0;
}

bool FVillageSkills::Restore(const TSharedPtr<FJsonObject>& Player)
{
    Heart=HeartIn(Player);
    Hazels=0;
    KeenUntil=0;
    School.Reset();
    if (Player && Player->HasField(TEXT("bonus_health")) &&
        (!Player->HasTypedField<EJson::Number>(TEXT("bonus_health")) ||
         Player->GetNumberField(TEXT("bonus_health"))!=Heart)) return false;
    if (Player && Player->HasField(TEXT("hazels")) &&
        (!Player->TryGetNumberField(TEXT("hazels"),Hazels) || Hazels<0)) return false;
    if (Player && Player->HasField(TEXT("keen_until")) &&
        (!Player->TryGetNumberField(TEXT("keen_until"),KeenUntil) || !(KeenUntil>=0 && KeenUntil<1.e12))) return false;
    if (Player && Player->HasField(TEXT("school")) &&
        (!Player->TryGetStringField(TEXT("school"),School) ||
         (!School.IsEmpty() && !Spells::Find(School)))) return false;
    const TSharedPtr<FJsonObject>* Map=nullptr;
    if (Player && Player->HasField(TEXT("skills")) && !Player->TryGetObjectField(TEXT("skills"),Map)) return false;
    Specialty.Reset();
    if (Player && Player->HasField(TEXT("specialty")) &&
        !Player->TryGetStringField(TEXT("specialty"),Specialty)) return false;
    Pending.Reset();
    if (Player && Player->HasField(TEXT("pending_unlocks")) &&
        !Player->TryGetStringArrayField(TEXT("pending_unlocks"),Pending)) return false;
    Trees=Rocks=0;
    WoodCarry=StoneCarry=0;
    const TSharedPtr<FJsonObject>* Records=nullptr;
    if (Player && Player->HasField(TEXT("records")) &&
        (!Player->TryGetObjectField(TEXT("records"),Records) ||
         !(*Records)->TryGetNumberField(TEXT("trees_felled"),Trees) || Trees<0 ||
         !(*Records)->TryGetNumberField(TEXT("rocks_mined"),Rocks) || Rocks<0 ||
         !(*Records)->TryGetNumberField(TEXT("wood_carry"),WoodCarry) || !(WoodCarry>=0 && WoodCarry<1) ||
         !(*Records)->TryGetNumberField(TEXT("stone_carry"),StoneCarry) || !(StoneCarry>=0 && StoneCarry<1))) return false;
    LocalTrees=Trees;
    LocalRocks=Rocks;
    if (Records && (*Records)->HasField(TEXT("village_trees")) &&
        (!(*Records)->TryGetNumberField(TEXT("village_trees"),LocalTrees) || LocalTrees<0)) return false;
    if (Records && (*Records)->HasField(TEXT("village_rocks")) &&
        (!(*Records)->TryGetNumberField(TEXT("village_rocks"),LocalRocks) || LocalRocks<0)) return false;
    Rows.Reset();
    const auto& Book=FSkillBook::Get();
    for (const auto& Skill:Book.Skills)
    {
        auto& Rank=Rows.AddDefaulted_GetRef();
        Rank.Id=Skill.Id;
        if (!Map || !(*Map)->HasField(Skill.Id)) continue;
        const TSharedPtr<FJsonObject>* Saved=nullptr;
        double LevelNumber=0;
        if (!(*Map)->TryGetObjectField(Skill.Id,Saved) ||
            !(*Saved)->TryGetNumberField(TEXT("level"),LevelNumber) ||
            !(LevelNumber>=1 && LevelNumber<9007199254740992. && LevelNumber==FMath::FloorToDouble(LevelNumber)) ||
            !(*Saved)->TryGetNumberField(TEXT("xp"),Rank.XP) ||
            !(Rank.XP>=0 && Rank.XP<Book.Cost(int64(LevelNumber)))) return false;
        Rank.Level=int64(LevelNumber);
    }
    return Book.Valid;
}

void FVillageSkills::Write(const TSharedPtr<FJsonObject>& Player) const
{
    const TSharedPtr<FJsonObject>* Old=nullptr;
    auto Map=Player->TryGetObjectField(TEXT("skills"),Old)?*Old:MakeShared<FJsonObject>();
    for (const auto& Rank:Rows)
    {
        auto Saved=MakeShared<FJsonObject>();
        Saved->SetNumberField(TEXT("level"),double(Rank.Level));
        Saved->SetNumberField(TEXT("xp"),Rank.XP);
        Map->SetObjectField(Rank.Id,Saved);
    }
    Player->SetObjectField(TEXT("skills"),Map);
    Player->SetStringField(TEXT("specialty"),Specialty);
    Player->SetNumberField(TEXT("bonus_health"),Heart);
    Player->SetNumberField(TEXT("hazels"),Hazels);
    Player->SetNumberField(TEXT("keen_until"),KeenUntil);
    Player->SetStringField(TEXT("school"),School);
    TArray<TSharedPtr<FJsonValue>> Queue;
    for (const auto& Item:Pending) Queue.Add(MakeShared<FJsonValueString>(Item));
    Player->SetArrayField(TEXT("pending_unlocks"),Queue);
    auto Records=MakeShared<FJsonObject>();
    Records->SetNumberField(TEXT("trees_felled"),double(Trees));
    Records->SetNumberField(TEXT("rocks_mined"),double(Rocks));
    if (LocalTrees!=Trees) Records->SetNumberField(TEXT("village_trees"),double(LocalTrees));
    if (LocalRocks!=Rocks) Records->SetNumberField(TEXT("village_rocks"),double(LocalRocks));
    Records->SetNumberField(TEXT("wood_carry"),WoodCarry);
    Records->SetNumberField(TEXT("stone_carry"),StoneCarry);
    Player->SetObjectField(TEXT("records"),Records);
}

const FSkillRank* FVillageSkills::Find(const FString& Id) const
{
    return Rows.FindByPredicate([&](const auto& Row){ return Row.Id==Id; });
}

int64 FVillageSkills::Level(const FString& Id) const
{
    const auto* Rank=Find(Id);
    return Rank?Rank->Level:1;
}

int64 FVillageSkills::Total() const
{
    int64 Sum=0;
    for (const auto& Rank:Rows) Sum+=Rank.Level;
    return Sum;
}

// No network call accepts an XP value or a level. Only resolved actions enter here.
void ACampMode::AwardSkill(ACamper& Worker,const FString& ActionId,int32 Tier)
{
    const auto& Book=FSkillBook::Get();
    const auto* Action=Book.Actions.Find(ActionId);
    if (!bReady || !Action || Tier<1 || !Worker.GetController() ||
        Slots.FindRef(Worker.GetController())!=Worker.Slot || Worker.GetController()->GetPawn()!=&Worker) return;
    const auto& Id=Action->Skill;
    const int64 Before=Worker.Skills.Level(Id);
    double Amount=Action->Units*Book.Normal*(1.+Book.TierGain*(Tier-1));
    if (Worker.Skills.Specialty==Id) Amount*=Book.Specialty;
    double Sum=0;
    for (const auto& Pair:Players->Values)
    {
        const auto& Map=Pair.Value->AsObject()->GetObjectField(TEXT("skills"));
        Sum+=Map->GetObjectField(Id)->GetNumberField(TEXT("level"));
    }
    if (Before*Players->Values.Num()<Sum*Book.FreshBelow) Amount*=Book.Fresh;

    // If a partner finishes second, credit the first camper's matching work
    // exactly once as well. Proximity alone earns nothing.
    const double Now=Clock();
    const FVector Here=Worker.GetActorLocation();
    bool Together=false;
    for (const auto& Pair:Slots)
    {
        auto* Friend=Cast<ACamper>(Pair.Key->GetPawn());
        if (!Friend || Friend==&Worker || Friend->bInWood!=Worker.bInWood) continue;
        auto* Work=Friend->RecentWork.Find(Id);
        if (!Work || Now-Work->Time>Book.MentorSeconds || FMath::Abs(Work->Level-Before)<Book.MentorGap ||
            FVector::Dist(Here,Work->Location)>Book.MentorMetres*100 ||
            FVector::Dist(Here,Friend->GetActorLocation())>Book.MentorMetres*100) continue;
        Together=true;
        if (Work->PendingBonus>0)
        {
            CreditSkill(*Friend,Id,Work->PendingBonus);
            Work->PendingBonus=0;
        }
    }
    Worker.RecentWork.Add(Id,FRecentWork{Now,Together?0.:Amount*(Book.Mentor-1.),Before,Here});
    CreditSkill(Worker,Id,Together?Amount*Book.Mentor:Amount);
}

void ACampMode::CreditSkill(ACamper& Worker,const FString& Id,double Amount)
{
    auto* Rank=Worker.Skills.Rows.FindByPredicate([&](const auto& Row){ return Row.Id==Id; });
    if (!Rank) return;
    const auto& Book=FSkillBook::Get();
    Rank->XP+=Amount;
    while (Rank->XP>=Book.Cost(Rank->Level))
    {
        Rank->XP-=Book.Cost(Rank->Level);
        ++Rank->Level;
        FGatherSite Site;
        Site.Id=Id;
        Site.Point=Worker.GetActorLocation()-FVector(Worker.bInWood?TrailRules::Offset:0.,0,0);
        auto Details=MakeShared<FJsonObject>();
        Details->SetNumberField(TEXT("level"),double(Rank->Level));
        Event(TEXT("skill_level_up"),Worker.Slot,TEXT(""),&Site,Details);
        const auto& Skill=*Book.Find(Id);
        Worker.LevelUp(Skill.Name,Rank->Level,Worker.GetPlayerState()->GetPlayerName());
        for (const auto& Unlock:Skill.Unlocks)
        {
            if (Unlock.Level!=Rank->Level) continue;
            Worker.Skills.Pending.AddUnique(Unlock.Id);
            Site.Id=Unlock.Id;
            Details->SetStringField(TEXT("skill"),Id);
            Event(TEXT("unlock_earned"),Worker.Slot,TEXT(""),&Site,Details);
        }
    }
    Worker.ForceNetUpdate();
    Capture(Worker.GetController(),Worker.Slot);
}
