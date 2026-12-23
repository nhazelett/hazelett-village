#include "Camp.h"
#include "WheatFields.h"
#include "Engine/World.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "GameFramework/PlayerState.h"

namespace
{
FString NameFor(const ACamper& P)
{
    if (auto* PS=P.GetPlayerState()) return PS->GetPlayerName().Left(64);
    return FString::Printf(TEXT("Player %d"),P.Slot);
}
void RemoveFrom(FPantry& Bag,int32 Index,int32 Count)
{
    if ((Bag.Goods[Index].Count-=Count)==0) Bag.Goods.RemoveAt(Index);
}
void RestoreLand(FFamilyFarm& F,const FGardenBed& Bed)
{
    const auto& R=FFarmRules::Get();
    if (!F.Patches.ContainsByPredicate([&](const auto& A){return FVector::Dist2D(A.At,Bed.At)<R.Square*.5;}))
    {
        auto& Patch=F.Patches.AddDefaulted_GetRef();
        Patch.At=Bed.At;
        Patch.Side=Bed.Side;
        Patch.Planted=F.Day;
        Patch.Owner=Bed.Owner;
    }
}
void CopyTo(FPantry& Bag,const FBagItem& Item,int32 Count)
{
    Bag.Store(Item.Item,Count,Item.Fine,Item.Maker,Item.Origin,Item.Mark);
}
}

void ACampMode::FarmEvent(const TCHAR* Verb,int32 Seat,const FVector& At,const FGardenBed* Bed,
    const FString& Item,int32 Count,bool Delivery)
{
    FGatherSite Site;
    Site.Id=Bed ? FString::Printf(TEXT("bed_%d"),Bed->Id) : Item;
    Site.Point=At;
    const auto Data=MakeShared<FJsonObject>();
    if (Bed)
    {
        Data->SetNumberField(TEXT("bed"),Bed->Id);
        Data->SetNumberField(TEXT("owner"),Bed->Owner);
        Data->SetNumberField(TEXT("size"),Bed->Side);
        if (Seat) Data->SetNumberField(TEXT("by"),Seat);
        if (Bed->Crop)
            Data->SetStringField(TEXT("crop"),Bed->Crop<0?TEXT("mystery"):FFarmRules::Get().Crops[Bed->Crop-1].Id);
        if (Bed->Grown())
        {
            Data->SetNumberField(TEXT("grams"),Bed->Grams);
            Data->SetStringField(TEXT("quality"),Garden::Grade(Bed->Best));
        }
        if (FCString::Strcmp(Verb,TEXT("crop_harvested"))==0)
        {
            Data->SetNumberField(TEXT("harvester"),Seat);
            Data->SetBoolField(TEXT("delivery"),Delivery);
        }
    }
    if (!Item.IsEmpty()) Data->SetStringField(TEXT("item"),Item);
    if (Count>0) Data->SetNumberField(TEXT("amount"),Count);
    Event(Verb,Seat,TEXT(""),&Site,Data);
}

// Helping someone who went home must count for that bed's owner, even
// without a pawn. The actor and their XP still belong to the helper.
void ACampMode::PersonalStep(int32 Seat,const TCHAR* Key)
{
    auto* Mark=Story.Steps.FindByPredicate([&](const auto& M){return M.Key==Key;});
    if (!Mark || !Mark->Owed(Seat) || !Story.Working(Mark,Seat)) return;
    const auto* Step=FStoryBook::Get().Task(Key);
    Mark->Counts[Mark->Index(Seat)]=1;
    BuildForLesson(*Step,1,1);
    StoryEvent(TEXT("step_done"),Seat,Mark->Key,Step,1);
    if (!Mark->Closed) StoryAdvance(Seat);
}

void ACampMode::FarmGrowth()
{
    const auto& R=FFarmRules::Get();
    auto& F=Story.Farm;
    FRandomStream Dice(FMath::Rand());
    if (!F.Winner && Story.Done(TEXT("mend_hat")))
    {
        TArray<int32> Choices;
        for (const auto& B:F.Beds)
            if (B.Mystery && B.Watered) Choices.Add(B.Owner);
        if (!Choices.IsEmpty()) F.Winner=Choices[Dice.RandHelper(Choices.Num())];
    }
    for (auto& Bed:F.Beds)
    {
        if (!Bed.Watered || Bed.Grown()) continue;
        if (Bed.Mystery ? !F.Winner : F.Day-Bed.Planted+1.e-9<R.Crops[Bed.Crop-1].Days) continue;
        const int32 Kind=Bed.Mystery?1+(F.Rotation+Bed.Owner-1)%Garden::Mysteries:Bed.Crop;
        Bed.Ripen(Kind,F.Winner==Bed.Owner,Dice);
        FarmEvent(TEXT("crop_grown"),0,Bed.At,&Bed,{},Bed.Plants);
    }
    for (auto& Patch:F.Patches)
        if (!Patch.Healed && Patch.Spread(F.Day)>=1.)
        {
            Patch.Healed=true;
            FarmEvent(TEXT("land_healed"),Patch.Owner,Patch.At,nullptr,TEXT("garden"));
        }
}

void ACampMode::FarmMorning()
{
    auto& F=Story.Farm;
    ++F.Day;
    F.Reaped.Reset();
    if (!F.HatBack && Story.Done(TEXT("mend_hat")))
    {
        F.HatBack=true;
        FarmEvent(TEXT("hat_returned"),0,FStoryBook::Get().Task(TEXT("raise_crow"))->Place.Point,nullptr,TEXT("straw_hat"));
    }
    F.FreeStart=FDateTime::UtcNow().ToUnixTimestamp();
    FarmGrowth();
}

void ACampMode::FarmTick(ACampState& State)
{
    auto& F=Story.Farm;
    const auto& R=FFarmRules::Get();
    if (!Story.HasHunt() || !R.Valid) return;
    if (!F.Started())
    {
        F.Rotation=FMath::RandHelper(Garden::Mysteries);
        F.Picked.Init(-1,R.Bushes.Num());
        F.People.SetNum(8);
        for (auto& Person:F.People) Person.Best.Init(0,R.Crops.Num());
    }
    if (F.Arrived<0)
    {
        F.Arrived=State.StageTime();
        StorySync({});
    }
    // Hazel's beds are built before anybody gets there. A camper who missed
    // the lesson finds one waiting when they come back.
    const auto* Lesson=Story.Find(TEXT("sow_pouch"));
    bool Ready=false;
    for (const auto& Pair:Slots)
    {
        const int32 Seat=Pair.Value;
        const auto* Player=Pair.Key?Cast<ACamper>(Pair.Key->GetPawn()):nullptr;
        if (!Player || !F.People.IsValidIndex(Seat-1) || F.People[Seat-1].FirstBed ||
            !((Story.Day==5 && !Story.Finished) || (Lesson && Lesson->Owed(Seat)))) continue;
        if (const auto* Bed=F.Prepare(Store.Layout,Seat))
        {
            F.People[Seat-1].Name=NameFor(*Player);
            FarmEvent(TEXT("bed_ready"),Seat,Bed->At,Bed);
            Ready=true;
        }
    }
    if (Ready) StorySync(TEXT("garden_bed"));
    ProjectMorning(State);
    // Only completed campaigns run in free time. Each story sleep has
    // already counted its morning, even if the next page ships later.
    if (Story.Finished && F.FreeStart)
    {
        const int64 Now=FDateTime::UtcNow().ToUnixTimestamp();
        if (Now>F.FreeStart)
        {
            const double Before=F.Day;
            F.Day+=(Now-F.FreeStart)/double(R.DaySeconds);
            F.FreeStart=Now;
            bool Change=FMath::FloorToInt(F.Day)!=FMath::FloorToInt(Before);
            if (Change) F.Reaped.Reset();
            for (const auto& Bed:F.Beds)
                if (!Bed.Mystery && Bed.Watered && !Bed.Grown() &&
                    F.Day-Bed.Planted+1.e-9>=R.Crops[Bed.Crop-1].Days) Change=true;
            if (Change) { FarmGrowth(); StorySync(TEXT("garden_day")); }
        }
    }
    if (F.Reveal>=0 && State.StageTime()-F.Reveal>=R.ScoutSeconds)
    {
        F.Reveal=-1;
        StorySync({});
    }
}

void ACampMode::Tend(ACamper& Player,FGardenBed& Bed,uint8 Action,int32 Option)
{
    const auto& R=FFarmRules::Get();
    auto& F=Story.Farm;
    const int32 OwnerSeat=Bed.Owner, Seat=Player.Slot;
    const bool Help=Seat!=OwnerSeat;
    auto& Person=F.People[OwnerSeat-1];
    auto& Bag=Story.Hunt.Players[OwnerSeat-1].Bag;
    auto Owes=[&](const TCHAR* Key)
    {
        const auto* M=Story.Find(Key);
        return M && M->Owed(OwnerSeat);
    };
    const bool Lesson=Bed.Mystery || (Bed.Id==Person.FirstBed && !Person.Harvest);
    auto Say=[&](const TCHAR* Key)
    {
        const auto& Line=FStoryBook::Get().Task(Key)->Line;
        if (!Line.IsEmpty()) Player.ClientNote(TEXT("Hazel    ")+Line);
    };
    if (Action==Garden::Sow)
    {
        if (Help || Bed.Plants) return;
        if (Lesson)
        {
            const auto* Pouch=Story.Find(TEXT("seed_pouch"));
            if (Option || !Owes(TEXT("sow_pouch")) || (Pouch && Pouch->Owed(Seat))) return;
            Bed.Mystery=true;
            Bed.Crop=-1;
            Bed.Plants=1;
            // The empty pouch stays in the bag. A visiting camper who missed
            // Bramble's evening gets his spare packet at the field.
            Bag.Store(TEXT("Bramble's pouch"),1,false,Person.Name,TEXT("garden"));
            for (int32 I=0;I<R.Crops.Num();++I)
                if (R.Crops[I].Seeds) Bag.Store(R.Seed(I+1),R.Crops[I].Seeds);
            Say(TEXT("sow_pouch"));
        }
        else
        {
            if (!Story.Done(TEXT("mend_hat")) || Option<1 || Option>R.Crops.Num()) return;
            const int32 Pick=Bag.Goods.IndexOfByPredicate([&](const auto& Item){ return Item.Item==R.Seed(Option); });
            if (Pick==INDEX_NONE) return;
            Bed.Crop=Option;
            Bed.Plants=FMath::Min(Bed.Side*Bed.Side,Bag.Goods[Pick].Count);
            RemoveFrom(Bag,Pick,Bed.Plants);
        }
        Bed.Planted=F.Day;
        Bed.Bonus=FSkillBook::Get().Bonus(Player.Skills.Level(TEXT("farming")));
        RestoreLand(F,Bed);
        FarmEvent(TEXT("crop_planted"),Seat,Bed.At,&Bed,{},Bed.Plants);
        AwardSkill(Player,TEXT("crop_planted"));
        if (Lesson) PersonalStep(OwnerSeat,TEXT("sow_pouch"));
    }
    else if (Action==Garden::Water || Action==Garden::Pull)
    {
        const bool Pull=Action==Garden::Pull;
        if (!Bed.Plants || (Pull ? !Bed.Grown() : Bed.Watered) ||
            (Lesson && !Owes(Pull ? TEXT("pull_roots") : TEXT("first_splash")))) return;
        const FString Crop=Bed.Crop<0 ? TEXT("mystery seed") : R.Crops[Bed.Crop-1].Plural;
        if (Help)
        {
            const FString Note=NameFor(Player)+(Pull?TEXT(" harvested your "):TEXT(" watered your "))+Crop+TEXT(".");
            if (Person.Feed.Num()>=8) Person.Feed.RemoveAt(0);
            Person.Feed.Add(Note);
            for (const auto& Pair:Slots)
                if (Pair.Value==OwnerSeat)
                    if (auto* P=Cast<ACamper>(Pair.Key->GetPawn())) P->ClientNote(Note);
        }
        if (!Pull)
        {
            Bed.Watered=true;
            Player.Pour(Bed.At,GetWorld()->GetTimeSeconds());
            FarmEvent(TEXT("bed_watered"),Seat,Bed.At,&Bed);
            if (Lesson) { PersonalStep(OwnerSeat,TEXT("first_splash")); Say(TEXT("first_splash")); }
            FarmGrowth();
        }
        else
        {
            const auto& Kind=R.Crops[Bed.Crop-1];
            const bool Crate=!(Story.Present&CampRules::Roster::Bit(OwnerSeat)) || F.Room(Bag)<Bed.Amount;
            auto& To=Crate?Person.Delivery:Bag;
            // Keep mixed beds in their real grades. Extra vegetables are
            // distributed across the plants, never all promoted to the best.
            for (int32 I=0;I<Bed.Grades.Num();++I)
            {
                const int32 Grade=Bed.Grades[I];
                const int32 Quantity=Bed.Amount/Bed.Plants+int32(I<Bed.Amount%Bed.Plants);
                To.Store(Kind.Name,Quantity,Grade==Garden::Fine,Person.Name,Garden::Grade(Grade));
            }
            FarmEvent(TEXT("crop_harvested"),Seat,Bed.At,&Bed,{},Bed.Amount,Crate);
            int32& Best=Person.Best[Bed.Crop-1];
            if (Bed.Grams>Best)
            {
                const int32 Holder=F.Record(Bed.Crop);
                const bool VillageBest=!Holder || Bed.Grams>F.People[Holder-1].Best[Bed.Crop-1];
                Best=Bed.Grams;
                FarmEvent(TEXT("record_set"),OwnerSeat,Bed.At,&Bed,VillageBest?TEXT("village"):TEXT("personal"));
            }
            Player.ClientNote(FString::Printf(TEXT("%s %s    %d g    /    %s%s"),Garden::Grade(Bed.Best),*Kind.Name,
                Bed.Grams,*Person.Name,Crate?TEXT("    Delivery crate"):TEXT("    Bag")));
            if (Lesson)
            {
                Person.Harvest=Bed.Crop;
                Person.Quality=Bed.Best;
                PersonalStep(OwnerSeat,TEXT("pull_roots"));
            }
            Bed.Clear();
        }
        AwardSkill(Player,Help ? TEXT("farm_help") : Pull ? TEXT("crop_harvested") : TEXT("bed_watered"));
    }
    else return;
    StorySync(TEXT("garden"));
}

void ACampMode::FarmInput(ACamper& Player,uint8 Action,int32 Id,int32 Option)
{
    auto* PC=Player.GetController();
    const int32 Seat=Player.Slot;
    if (!bReady || !PC || Seat<1 || Seat>8 || Slots.FindRef(PC)!=Seat || PC->GetPawn()!=&Player ||
        !Story.HasFarm() || !(Story.Present&CampRules::Roster::Bit(Seat)) || Player.bInWood || Player.InOpening() ||
        Player.Crossing() || Player.Blade.Down() || Player.Blade.Attacking() || Story.Phase==FFamilyStory::Sleep ||
        !Player.GetCharacterMovement()->IsMovingOnGround() || Clock()<GardenNext.FindRef(Seat)) return;
    const auto& R=FFarmRules::Get();
    auto& F=Story.Farm;
    auto& P=F.People[Seat-1];
    auto& Bag=Story.Hunt.Players[Seat-1].Bag;
    const auto* Mark=Story.Focus(Seat);
    if (Mark && !Story.Working(Mark,Seat)) return;
    const auto* Step=Mark && Mark->Owed(Seat) ? FStoryBook::Get().Task(Mark->Key) : nullptr;
    const auto Here=Player.GetActorLocation();
    auto Nearby=[&](FVector At){return FVector::Dist2D(At,Here)<=R.Reach && FMath::Abs(Here.Z-92.-At.Z)<125.;};
    const float Facing=FRotator::NormalizeAxis(Player.GetControlRotation().Yaw);
    const bool Open=Story.Done(TEXT("show_harvest"));
    auto* Bed=F.Beds.FindByPredicate([Id](const auto& B){return B.Id==Id;});
    GardenNext.Add(Seat,Clock()+.12);
    if (Action==Garden::Place || Action==Garden::Move)
    {
        // Building beds comes after Hazel's lesson.
        if (!Open || (Action==Garden::Move && (!Bed || Bed->Owner!=Seat))) return;
        if (Action==Garden::Place && (Id || (!P.FirstBed && !Story.Finished) || F.LastId>=MAX_int32-1)) return;
        // Keep a first bed available for returning and brand new campers.
        int32 Reserve=0;
        if (!Story.Finished) for (const auto& Grower:F.People) if (!Grower.FirstBed) ++Reserve;
        if (!Bed && F.Beds.Num()+Reserve>=R.BedLimit)
        {
            Player.ClientNote(TEXT("Pack up an empty garden first."));
            return;
        }
        const int32 Side=Bed?Bed->Side:Option;
        const auto* Size=R.Size(Side);
        if (!Size || Size->Building>Player.Skills.Level(TEXT("building"))) return;
        const auto At=R.Ahead(Here,Facing,Side,Store.Layout.bOpen);
        if (!Nearby(At) || !F.Space(Store.Layout,At,Facing,Side,Id))
        {
            const auto* Reason=FVillagePlan::Get().ClearFor(At,Side*R.Square*.5,Side*R.Square*.5,Facing);
            Player.ClientNote(Reason?Reason:Store.Layout.bOpen?
                TEXT("Try level, dry ground clear of roads, trees and other gardens."):TEXT("Try clear ground away from other gardens."));
            return;
        }
        if (!Bed)
        {
            Bed=&F.Beds.AddDefaulted_GetRef();
            Bed->Id=++F.LastId;
            Bed->Owner=Seat;
            Bed->Side=Side;
            P.Name=NameFor(Player);
        }
        Bed->At=At;
        Bed->Facing=Facing;
        if (Bed->Plants) RestoreLand(F,*Bed);
        FarmEvent(Id ? TEXT("bed_moved") : TEXT("bed_placed"),Seat,At,Bed);
    }
    else if (Action==Garden::Pack)
    {
        if (!Bed || Bed->Owner!=Seat || !Nearby(Bed->At) || Bed->Plants ||
            (P.FirstBed==Id && !P.Harvest)) return;
        FarmEvent(TEXT("bed_packed"),Seat,Bed->At,Bed);
        F.Beds.RemoveAt(int32(Bed-F.Beds.GetData()));
    }
    else if (Action==Garden::Sow || Action==Garden::Water || Action==Garden::Pull)
    {
        if (Bed && Nearby(Bed->At)) Tend(Player,*Bed,Action,Option);
        return;
    }
    else if (Action==Garden::Claim || Action==Garden::Donate)
    {
        const bool Claiming=Action==Garden::Claim;
        const auto At=Claiming?Garden::Delivery(Story,Seat):FVillagePlan::Get().Basket;
        auto& From=Claiming?P.Delivery:Bag;
        auto& To=Claiming?Bag:Story.Hunt.Stock;
        if ((!Claiming && !Story.Done(TEXT("show_harvest"))) || !Nearby(At) || !From.Goods.IsValidIndex(Option)) return;
        const auto& Item=From.Goods[Option];
        if (!R.Index(Item.Item)) return;
        const int32 Count=Claiming?FMath::Min(F.Room(Bag),Item.Count):1;
        if (!Count) { Player.ClientNote(TEXT("Share some vegetables at the fire to make room.")); return; }
        CopyTo(To,Item,Count);
        FarmEvent(Claiming?TEXT("produce_collected"):TEXT("produce_shared"),Seat,At,nullptr,Item.Item,Count);
        Player.ClientNote((Claiming?TEXT("Back in your bag    "):TEXT("Shared at the fire    "))+Item.Item);
        RemoveFrom(From,Option,Count);
    }
    else if (Action==Garden::Reap)
    {
        const auto* Field=Grain::Find(Id);
        const auto* State=GetGameState<ACampState>();
        if (!Field || Option || !State || Garden::RipeWheat(Story,State->Works,Here,Store.Layout.bOpen)!=Id) return;
        const auto Centre=Field->At(Id-Field->Id(0));
        const auto& Crop=R.Crops[Garden::Wheat-1];
        const bool Crate=F.Room(Bag)<Crop.Amount;
        F.Reaped.Add(Id);
        (Crate?P.Delivery:Bag).Store(Crop.Name,Crop.Amount,false,NameFor(Player),Garden::Grade(Garden::Normal));
        Bag.Store(R.Seed(Garden::Wheat),R.SeedsPerFind);
        FGatherSite Site;
        Site.Id=FString::Printf(TEXT("wheat_%d"),Id);
        Site.Point={Centre.X*100.,Centre.Y*100.,Field->Key==1?0.:Vale::Ground(Centre)*100.};
        auto Data=MakeShared<FJsonObject>();
        Data->SetStringField(TEXT("crop"),Crop.Id);
        Data->SetNumberField(TEXT("amount"),Crop.Amount);
        Data->SetNumberField(TEXT("seeds"),R.SeedsPerFind);
        Data->SetBoolField(TEXT("delivery"),Crate);
        Event(TEXT("wheat_harvested"),Seat,TEXT(""),&Site,Data);
        AwardSkill(Player,TEXT("crop_harvested"));
        const auto Seeds=FString::Printf(TEXT("+%d %s"),R.SeedsPerFind,*R.Seed(Garden::Wheat));
        if (Crate)
        {
            Player.ClientNote(TEXT("Your bag is full. The wheat went to the delivery crate."));
            Player.ClientNote(Seeds);
        }
        else Player.ClientNote(TEXT("Wheat added to your bag   ")+Seeds);
    }
    else if (Action==Garden::Pick)
    {
        if (!Story.Done(TEXT("show_harvest")) || !F.Picked.IsValidIndex(Id) ||
            (!Store.Layout.bOpen && !R.Bushes.IsValidIndex(Id)) ||
            !Nearby(R.Bush(Id)) || F.Picked[Id]>=FMath::FloorToInt(F.Day)) return;
        F.Picked[Id]=FMath::FloorToInt(F.Day);
        Bag.Store(TEXT("Wild berries"),1);
        auto Find=FString(TEXT("Wild berries"));
        if (FMath::FRand()<R.SeedChance)
        {
            TArray<int32> Packets;
            for (int32 I=0;I<R.Crops.Num();++I) if (R.Crops[I].Seeds) Packets.Add(I+1);
            const auto Seed=R.Seed(Packets[FMath::RandHelper(Packets.Num())]);
            Bag.Store(Seed,R.SeedsPerFind);
            FarmEvent(TEXT("seeds_found"),Seat,R.Bush(Id),nullptr,Seed,R.SeedsPerFind);
            Find+=TEXT("   +   ")+Seed;
        }
        Player.ClientNote(Find);
        FarmEvent(TEXT("bush_picked"),Seat,R.Bush(Id),nullptr,TEXT("wild_berries"),1);
        AwardSkill(Player,TEXT("bush_picked"));
    }
    else
    {
        if (!Step || Step->Day!=5 || !Step->Place.Near(Here)) return;
        if (Action==Garden::Raise && Step->Key==TEXT("raise_crow"))
        {
            FarmEvent(TEXT("scarecrow_built"),Seat,Step->Place.Point,nullptr,TEXT("scarecrow"));
            if (!Step->Line.IsEmpty()) Player.ClientNote(TEXT("Hazel    ")+Step->Line);
        }
        else if (Action==Garden::Dress && Step->Key==TEXT("dress_crow"))
        {
            const auto Items=Garden::Gifts(Story,Seat);
            if (P.Gift.Count || !Items.IsValidIndex(Option)) return;
            P.Gift=Items[Option];
            P.Gift.Count=1;
            if (Bag.Goods.IsValidIndex(Option)) RemoveFrom(Bag,Option,1);
            else --Story.Forge.Open(Seat).Geodes;
            FarmEvent(TEXT("scarecrow_dressed"),Seat,Step->Place.Point,nullptr,P.Gift.Item,1);
            if (Mark->Remaining(Story.Present)==1 && !Mark->Closed)
                for (const auto& Pair:Slots)
                    if (auto* Friend=Cast<ACamper>(Pair.Key->GetPawn()))
                        Friend->ClientNote(TEXT("Hazel    ")+Step->Line);
        }
        else if (Action==Garden::Hat && Step->Key==TEXT("mend_hat"))
        {
            if (F.Nibble>=0 && Story.Hunt.Now-F.Nibble<R.ChewSeconds) return;
            FarmEvent(TEXT("hat_made"),Seat,Step->Place.Point,nullptr,TEXT("straw_hat"));
        }
        else if (Action==Garden::Carry && Step->Key==TEXT("show_harvest") && P.Harvest && F.Winner)
        {
            if (!F.People[F.Winner-1].Harvest) { Player.ClientNote(TEXT("Bring the big one too.")); return; }
            F.Trophy=F.People[F.Winner-1].Harvest;
            FarmEvent(TEXT("harvest_shown"),Seat,Step->Place.Point,nullptr,R.Crops[P.Harvest-1].Id);
            if (!Step->Line.IsEmpty()) Player.ClientNote(TEXT("Hazel    ")+Step->Line);
        }
        else return;
        PersonalStep(Seat,*Step->Key);
    }
    StorySync(TEXT("farm"));
}
