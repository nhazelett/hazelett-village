#include "Camp.h"
#include "Engine/World.h"
#include "GameFramework/PlayerController.h"

bool ACamper::HasBowOut() const
{
    if (HelpBlend>0 || Paddling()) return false;
    const auto* S=GetWorld()?GetWorld()->GetGameState<ACampState>():nullptr;
    return S && S->Story.HasHunt() && S->Story.Hunt.For(Slot).Drawn;
}

bool ACamper::UsingPost() const
{
    if (bInWood || !Slot) return false;
    const auto* S=GetWorld()?GetWorld()->GetGameState<ACampState>():nullptr;
    if (!S || !S->Story.HasHunt()) return false;
    const auto& Player=S->Story.Hunt.For(Slot);
    return !Player.Owner.IsEmpty() && !Player.Drawn &&
        FVector::DistSquared2D(FHuntRules::Post(),GetActorLocation())<=FMath::Square(FHuntRules::Get().Radius);
}

bool ACamper::WithBlade() const { return bInWood?!HasBowOut():UsingPost(); }

void ACamper::ToggleBow() { SendHunt(HuntAction::Equip); }
// C starts a round with Wren. At the anvil it changes the name on the blade.
void ACamper::DrawTrial()
{
    const auto* State=GetWorld()->GetGameState<ACampState>();
    const auto* Anvil=FStoryBook::Get().Task(TEXT("tool_heads"));
    if (State && State->Story.HasHunt() && !bInWood && Anvil && Anvil->Place.Near(GetActorLocation()) &&
        !State->Story.Hunt.For(Slot).Contest) NameSword();
    else SendHunt(HuntAction::Enter);
}
void ACamper::SendHunt(uint8 Action,const FString& Name)
{
    const auto* State=GetWorld()->GetGameState<ACampState>();
    const auto* PC=Cast<APlayerController>(GetController());
    if (!PC || PC->bShowMouseCursor || FitView || bJournal || bFence || InOpening() || Crossing() ||
        !State || !State->Story.HasHunt()) return;
    ServerHunt(Action,PC->GetControlRotation(),Name);
}

void ACamper::ServerHunt_Implementation(uint8 Action,FRotator Aim,const FString& Name)
{
    if (auto* Mode=GetWorld()->GetAuthGameMode<ACampMode>()) Mode->HuntInput(*this,Action,Aim,Name);
}

void ACampMode::HuntShot(ACamper& Player,FRotator Aim,double Now)
{
    auto& H=Story.Hunt;
    auto& A=H.Players[Player.Slot-1];
    const auto& R=FHuntRules::Get();
    const auto P=Player.GetActorLocation();
    Aim.Roll=0;
    const FVector Direction=Aim.Vector();
    // This point lies on the centre line of the over-shoulder camera at
    // every zoom. Start at the shoulder so the lens cannot shoot around cover.
    const FVector Sight=P+FVector(0,0,68)+FRotator(0,Aim.Yaw,0).Vector().RotateAngleAxis(90,FVector::UpVector)*R.Shoulder;
    A.LastArrow=Now;
    A.ArrowFrom=P+Aim.RotateVector(FVector(48,12,38));
    A.ArrowTo=Sight+Direction*R.Range;
    Player.SetActorRotation(FRotator(0,Aim.Yaw,0));
    Player.Blade.Waiting=false;
    HuntEvent(TEXT("bow_fired"),Player,TEXT("bow"),A.ArrowFrom);
    auto Hit=[&](const FVector& Centre,double Radius,double Limit)
    {
        const FVector Offset=Centre-Sight;
        const double Depth=Offset|Direction;
        return Depth>0 && Depth<=Limit && (Offset-Depth*Direction).SizeSquared()<=FMath::Square(Radius) &&
            !GetWorld()->LineTraceTestByObjectType(A.ArrowFrom,Centre,FCollisionObjectQueryParams(ECC_WorldStatic));
    };
    if (A.Contest)
    {
        FVector Bull;
        float Lift=0;
        const int32 Index=A.Target(Now,Bull,Lift);
        if (Index>=0 && Lift>.5f && Hit(Bull,R.Ring,R.Range))
        {
            const auto& Trial=R.Trial;
            A.ArrowTo=Bull;
            A.LastTarget=Index;
            A.Points+=Trial.Hit;
            ++A.Rounds;
            HuntEvent(TEXT("target_hit"),Player,Trial.Id,Bull,{},A.Rounds);
            if (A.Rounds>=Trial.Rounds)
            {
                A.Points+=FMath::FloorToInt(Trial.Seconds-(Now-A.Start))*Trial.TimeBonus;
                FinishTrial(Player);
                return;
            }
        }
        StorySync({});
        return;
    }
    FWildlife* Quarry=nullptr;
    double Best=R.Range;
    for (auto& Animal:H.Animals)
    {
        const auto& K=Animal.Kind();
        if (!H.Visible(Animal,Story) || Animal.Lesson() || !K.Shots || K.Wood!=Player.bInWood) continue;
        const auto Body=Animal.At(Now)+FVector(0,0,K.Height*.49);
        if (!Hit(Body,K.Height*.27+R.Aim,Best)) continue;
        A.ArrowTo=Body;
        Best=(Body-Sight)|Direction;
        Quarry=&Animal;
    }
    if (!Quarry) { StorySync({}); return; }
    auto& Animal=*Quarry;
    const auto& Kind=Animal.Kind();
    const FVector Here=Animal.At(Now);
    ++Animal.Wounds;
    HuntEvent(TEXT("animal_hit"),Player,Animal.Id,Here,{},Animal.Wounds);
    if (Animal.Wounds<Kind.Shots)
    {
        if (!Animal.Away)
        {
            Animal.Away=true;
            Animal.Changed=Animal.Spooked=Now;
            Animal.Reset=Now+R.Return;
            HuntEvent(TEXT("animal_bolted"),Player,Animal.Id,Here,TEXT("arrow"));
        }
        StorySync(TEXT("bolt"));
        return;
    }
    Animal.Gone=true;
    Animal.Away=false;
    Animal.Wounds=0;
    Animal.Reset=Now+R.Rest;
    ++Animal.Taken;
    // Meat and the ordinary hide go to everyone. Individual trophies retain
    // the exact markings, place and catcher even after the next spawn.
    const int32 Helpings=FMath::RandRange(1,Kind.Shots+1);
    H.Stock.Store(Kind.Meat,Helpings,Animal.Fine);
    H.Stock.Store(Kind.Plain,1,Animal.Fine);
    const bool Special=Animal.Fine || FMath::FRand()<R.Rare;
    if (Special) A.Bag.Store(Kind.Special,1,Animal.Fine,A.Owner,Kind.Place,Animal.Mark);
    auto Data=MakeShared<FJsonObject>();
    Data->SetBoolField(TEXT("fine"),Animal.Fine);
    Data->SetNumberField(TEXT("mark"),Animal.Mark);
    Data->SetNumberField(TEXT("amount"),Helpings);
    Data->SetStringField(TEXT("meat"),Kind.Meat);
    Data->SetStringField(TEXT("material"),Kind.Plain);
    if (Special) Data->SetStringField(TEXT("trophy"),Kind.Special);
    FGatherSite Site;
    Site.Id=Kind.Id;
    Data->SetStringField(TEXT("area"),Kind.Wood?TEXT("whisperwood"):TEXT("village"));
    Site.Point=Here-FVector(Kind.Wood?TrailRules::Offset:0.,0,0);
    Event(TEXT("creature_taken"),Player.Slot,TEXT(""),&Site,Data);
    AwardSkill(Player,TEXT("creature_taken"),Kind.Shots);
    Player.ClientNote(FString::Printf(TEXT("%s%s x%d + %s to camp%s"),
        Animal.Fine?TEXT("Fine "):TEXT(""),*Kind.Meat,Helpings,*Kind.Plain,
        Special?*(TEXT("    /    ")+Kind.Special+TEXT(" in your bag")):TEXT("")));
    StorySync(TEXT("hunt"));
}
