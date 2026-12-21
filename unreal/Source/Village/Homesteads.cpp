#include "Homesteads.h"
#include "Camp.h"
#include "GameFramework/PlayerState.h"
#include "GameFramework/Controller.h"

namespace
{
using Json=TSharedPtr<FJsonObject>;
using Array=TArray<TSharedPtr<FJsonValue>>;
}

const FHomeSite* FHomesteads::Find(int32 Seat) const
{
    return Homes.FindByPredicate([&](const auto& H){return H.Seat==Seat;});
}

void FHomesteads::Write(const Json& Row) const
{
    Array Sites;
    for (const auto& Home:Homes)
    {
        auto Item=MakeShared<FJsonObject>();
        Item->SetNumberField(TEXT("seat"),Home.Seat);
        Item->SetStringField(TEXT("name"),Home.Name);
        Item->SetNumberField(TEXT("x"),Home.At.X);
        Item->SetNumberField(TEXT("y"),Home.At.Y);
        Item->SetNumberField(TEXT("facing"),Home.Facing);
        Sites.Add(MakeShared<FJsonValueObject>(Item));
    }
    Row->SetArrayField(TEXT("homes"),Sites);
    Row->SetNumberField(TEXT("inspected"),Inspected);
    Row->SetNumberField(TEXT("mayor_x"),Mayor.X);
    Row->SetNumberField(TEXT("mayor_y"),Mayor.Y);
    Row->SetNumberField(TEXT("lean"),Crooked);
    Row->SetNumberField(TEXT("porch"),Porch);
}

bool FHomesteads::Read(const Json& Row)
{
    if (!Row->HasField(TEXT("homes"))) return true;
    const Array* Sites=nullptr;
    if (!Row->TryGetArrayField(TEXT("homes"),Sites) || Sites->Num()>8 ||
        !Row->TryGetNumberField(TEXT("inspected"),Inspected) || Inspected<0 || Inspected>Sites->Num() ||
        !Row->TryGetNumberField(TEXT("mayor_x"),Mayor.X) || !Row->TryGetNumberField(TEXT("mayor_y"),Mayor.Y) ||
        Mayor.ContainsNaN() || Mayor.GetAbsMax()>100000 ||
        !Row->TryGetNumberField(TEXT("lean"),Crooked) || Crooked<0 || Crooked>1000 ||
        !Row->TryGetNumberField(TEXT("porch"),Porch) || FMath::Abs(Porch)>1) return false;
    for (const auto& Value:*Sites)
    {
        const Json* Item=nullptr;
        FHomeSite Home;
        if (!Value->TryGetObject(Item) || !(*Item)->TryGetNumberField(TEXT("seat"),Home.Seat) ||
            Home.Seat<1 || Home.Seat>8 || Find(Home.Seat) ||
            !(*Item)->TryGetStringField(TEXT("name"),Home.Name) || Home.Name.IsEmpty() || Home.Name.Len()>32 ||
            !(*Item)->TryGetNumberField(TEXT("x"),Home.At.X) || !(*Item)->TryGetNumberField(TEXT("y"),Home.At.Y) ||
            Home.At.ContainsNaN() || Home.At.GetAbsMax()>100000 ||
            !(*Item)->TryGetNumberField(TEXT("facing"),Home.Facing) || FMath::Abs(Home.Facing)>181) return false;
        Homes.Add(Home);
    }
    return true;
}

void ACampMode::TownEvent(const TCHAR* Verb,int32 Seat,const FVector& At)
{
    FGatherSite Site;
    Site.Id=Story.Current()?Story.Current()->Key:TEXT("village");
    Site.Point=At;
    auto Data=MakeShared<FJsonObject>();
    Data->SetNumberField(TEXT("lean"),Story.Town.Crooked);
    Data->SetNumberField(TEXT("porch"),Story.Town.Porch);
    Data->SetNumberField(TEXT("front"),Story.Town.Front);
    Data->SetNumberField(TEXT("back"),Story.Town.Back);
    Event(Verb,Seat,TEXT(""),&Site,Data);
}

bool ACampMode::Claim(ACamper& Player)
{
    auto& Town=Story.Town;
    const auto& Plan=FVillagePlan::Get();
    const auto* PS=Player.GetPlayerState();
    if (Town.Find(Player.Slot) || !PS || Player.bInWood) return false;
    auto At=Player.GetActorLocation();
    At.Z=0;
    if (!Plan.OnGround(At,2980,Plan.Spacing*.5))
    {
        Player.ClientNote(TEXT("Leave room for your home inside the treeline."));
        return false;
    }
    if (const auto* Reason=Plan.ClearFor(At,Plan.Spacing*.5,Plan.Spacing*.5))
    {
        Player.ClientNote(Reason);
        return false;
    }
    for (const auto& H:Town.Homes)
        if (FVector::Dist2D(H.At,At)<Plan.Spacing)
        {
            Player.ClientNote(TEXT("Leave your neighbour a little room."));
            return false;
        }
    if (Town.Homes.IsEmpty()) Town.Mayor=Plan.Mayor;
    auto& Site=Town.Homes.AddDefaulted_GetRef();
    Site.At=At;
    Site.Seat=Player.Slot;
    Site.Name=PS->GetPlayerName();
    Site.Facing=FRotator::NormalizeAxis(Player.GetActorRotation().Yaw+180.);
    TownEvent(TEXT("homestead_staked"),Site.Seat,At);
    return true;
}

void ACampMode::TakePost(ACamper& Player,const FStoryTask& Step,int32 Choice)
{
    auto& Town=Story.Town;
    const auto& Plan=FVillagePlan::Get();
    const auto At=Player.GetActorLocation();
    const int32 Seat=Player.Slot;
    if (Player.bInWood || Choice<0 || Choice>2 || Town.Porch) return;
    if (Town.Carrying(Seat))
    {
        if (!Step.Place.Near(At))
        {
            if (Choice) return;
            (Town.Front==Seat?Town.Front:Town.Back)=0;
            TownEvent(TEXT("post_released"),Seat,At);
        }
        else
        {
            if (Town.Front && Town.Back && Choice) return;
            Town.Porch=Choice ? (Choice==1?1:-1) : Town.Front==Seat?1:-1;
            TownEvent(TEXT("porch_set"),Seat,At);
            Town.Front=Town.Back=0;
            StoryAdd(Player,Step,1);
            return;
        }
    }
    else
    {
        if (Choice || (Town.Front && Town.Back)) return;
        const int32 Other=Town.Front?Town.Front:Town.Back;
        FVector Here=Plan.Pile;
        if (Other)
            for (const auto& Pair:Slots)
                if (Pair.Value==Other && Pair.Key->GetPawn()) Here=Pair.Key->GetPawn()->GetActorLocation();
        if (FVector::Dist2D(Here,At)>(Other?Plan.Grip:Plan.Reach))
        {
            Player.ClientNote(Other?TEXT("Catch up to the other end."):TEXT("The post is at the woodpile."));
            return;
        }
        (Town.Front?Town.Back:Town.Front)=Seat;
        Player.ClientNote(Step.Line);
        TownEvent(TEXT("post_taken"),Seat,At);
    }
    StoryNext.Add(Seat,Clock()+.12);
    StorySync(TEXT("post"));
}

void ACampMode::VillageTick(float Dt)
{
    auto& Town=Story.Town;
    const auto& Plan=FVillagePlan::Get();
    ACamper *Front=nullptr,*Back=nullptr;
    if (Town.Front || Town.Back)
    {
        for (const auto& Pair:Slots)
        {
            auto* Pawn=Cast<ACamper>(Pair.Key->GetPawn());
            if (!Pawn || Pawn->Crossing() || Pawn->bInWood) continue;
            if (Pair.Value==Town.Front) Front=Pawn;
            if (Pair.Value==Town.Back) Back=Pawn;
        }
        if (Front && Back && Front->GetDistanceTo(Back)>Plan.Grip) Back=nullptr;
        for (int32* Holder:{&Town.Front,&Town.Back})
            if (*Holder && !(Holder==&Town.Front?Front:Back))
            {
                const int32 Seat=*Holder;
                *Holder=0;
                TownEvent(TEXT("post_released"),Seat,Plan.Pile);
                StorySync(TEXT("post"));
            }
    }
    if (Town.Homes.IsEmpty() || (VisitElapsed+=Dt)<.08f) return;
    const auto* Home=Town.Homes.IsValidIndex(Town.Inspected)?&Town.Homes[Town.Inspected]:nullptr;
    const auto Target=Home?Home->Mailbox()-Home->At.GetSafeNormal2D()*115:Plan.Mayor;
    const auto Before=Town.Mayor;
    Town.Mayor=FMath::VInterpConstantTo(Before,Target,VisitElapsed,Plan.Walk);
    VisitElapsed=0;
    if (Home && Town.Mayor.Equals(Target,1.))
    {
        ++Town.Inspected;
        TownEvent(TEXT("mailbox_admired"),Home->Seat,Home->Mailbox());
        StorySync(TEXT("mailbox"));
    }
    else if (!Before.Equals(Town.Mayor)) StorySync({});
}
