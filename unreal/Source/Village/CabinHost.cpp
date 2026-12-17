#include "Camp.h"
#include "Engine/World.h"
#include "GameFramework/PlayerController.h"
#include "Net/UnrealNetwork.h"

using namespace Timber;

void ACampState::Publish(const FBook& Book)
{
    Buildings.Reset(Book.Pieces.Num());
    for (const auto& P:Book.Pieces) Buildings.Add(P.Pack());
    RefreshCabins();
    ForceNetUpdate();
}
void ACampMode::SecureSpawn(AController* PC)
{
    APawn* Pawn=PC->GetPawn();
    if (!Pawn || Book.Pieces.IsEmpty()) return;
    const FVector From=Pawn->GetActorLocation();
    auto Obstructed=[&](FVector P)
    {
        for (const auto& Piece:Book.Pieces)
            if (Blocks(Piece,P)) return true;
        return false;
    };
    if (!Obstructed(From)) return;
    for (int I=1; I<=8; ++I) for (int J=0;J<12;++J)
    {
        const FVector P=From+FRotator(0,J*30,0).Vector()*(75*I);
        if (!Obstructed(P) && Pawn->TeleportTo(P,Pawn->GetActorRotation())) return;
    }
    Pawn->TeleportTo(FVector(0,165,95),Pawn->GetActorRotation());
}

void ACamper::ServerBuild_Implementation(int32 Action,int32 Kind,int32 Turn,FVector Aim,int32 Target,uint64 Expected)
{
    if (auto* Mode=GetWorld()->GetAuthGameMode<ACampMode>())
        Mode->Construct(this,Action,Kind,Turn,Aim,Target,Expected);
}
void ACamper::BuildReply_Implementation(const FString& Message)
{
    Builder.Message=Message;
    Builder.Until=GetWorld()->GetTimeSeconds()+1.4;
    UE_LOG(LogTemp,Display,TEXT("BUILD_REPLY owner=%d %s"),Slot,*Message);
}

void ACampMode::Construct(ACamper* Player,int32 Action,int32 Kind,int32 Turn,FVector Aim,int32 Target,uint64 Expected)
{
    ACampState* State=GetGameState<ACampState>();
    if (!State || !bReady || !IsValid(Player) || !Player->GetController() ||
        Slots.FindRef(Player->GetController())!=Player->Slot || Player->GetController()->GetPawn()!=Player) return;
    const FString Who=Key(Player->Slot);
    auto Refuse=[&](const FString& S){ Player->BuildReply(S); };
    FPart P;
    FString Verb;
    auto D=MakeShared<FJsonObject>();
    auto& Field=Store.Layout;
    if (Action==Place)
    {
        const auto Plan=Check(*State,*Player,Kind,Turn,Aim,Target);
        if (!Plan.Allowed()) return Refuse(Plan.Hint);
        if (Plan.Piece.Pack()!=Expected || Book.Next==MAX_int32) return Refuse(TEXT("Aim again"));
        P=Plan.Piece;
        P.Id=Book.Next++;
        const auto& Price=Book.Kit.Prices[Kind];
        if (Field.Wood<Price.Wood || Field.Stone<Price.Stone) return Refuse(TEXT("Gather more materials"));
        Field.Wood-=Price.Wood;
        Field.Stone-=Price.Stone;
        Book.Paid.Add(P.Id,FReceipt{Who,Price.Wood,Price.Stone});
        Book.Pieces.Add(P);
        Verb=TEXT("piece_placed");
    }
    else
    {
        const int32 Index=Book.Pieces.IndexOfByPredicate([Target](const FPart& B){return B.Id==Target;});
        if (Index==INDEX_NONE) return Refuse(TEXT("Already removed"));
        P=Book.Pieces[Index];
        if (FVector::Dist(P.At(),Player->GetActorLocation())>(Action==Toggle?300.:Reach))
            return Refuse(TEXT("Move closer"));
        if (Action==BeginPickup)
        {
            Pickups.Add(Who,TPair<int32,double>(Target,Clock()));
            return;
        }
        if (Action==Toggle)
        {
            if (P.Kind!=Door || P.Pack()!=Expected) return;
            P.Open=!P.Open;
            if (Occupied(*State,P)) return Refuse(TEXT("Step away from the door"));
            Book.Pieces[Index]=P;
            Verb=P.Open?TEXT("door_opened"):TEXT("door_closed");
        }
        else if (Action==Remove)
        {
            TPair<int32,double> Hold;
            if (!Pickups.RemoveAndCopyValue(Who,Hold) || Hold.Key!=Target ||
                Clock()-Hold.Value<.55 || Clock()-Hold.Value>4.) return Refuse(TEXT("Hold X to reclaim"));
            const auto& Price=Book.Paid.FindChecked(P.Id);
            if (Field.Wood>MAX_int32-Price.Wood || Field.Stone>MAX_int32-Price.Stone) return;
            auto Paid=MakeShared<FJsonObject>();
            Paid->SetNumberField(TEXT("wood"),Price.Wood);
            Paid->SetNumberField(TEXT("stone"),Price.Stone);
            D->SetObjectField(TEXT("paid"),Paid);
            Field.Wood+=Price.Wood;
            Field.Stone+=Price.Stone;
            Book.Paid.Remove(P.Id);
            Book.Pieces.RemoveAtSwap(Index);
            Verb=TEXT("piece_removed");
        }
        else return;
    }
    FGatherSite Site;
    Site.Id=P.Key();
    Site.Point=P.At();
    D->SetNumberField(TEXT("sector"),Field.Numbers[FClearing::Cell(Site.Point)]);
    D->SetStringField(TEXT("piece"),Book.Kit.Prices[P.Kind].Key);
    D->SetObjectField(TEXT("object"),Action==Remove?MakeShared<FJsonObject>():Book.Record(P));
    if (Action!=Toggle)
    {
        auto Pile=MakeShared<FJsonObject>();
        Pile->SetNumberField(TEXT("wood"),Field.Wood);
        Pile->SetNumberField(TEXT("stone"),Field.Stone);
        D->SetObjectField(TEXT("stockpile"),Pile);
    }
    Event(Verb,Player->Slot,TEXT(""),&Site,D);
    State->Field=Field;
    State->Refresh();
    State->Publish(Book);
    Save(Verb);
    Player->BuildReply(Action==Remove?TEXT("Full refund"):Action==Place?TEXT("Placed"):
        P.Open?TEXT("Door opened"):TEXT("Door closed"));
}
