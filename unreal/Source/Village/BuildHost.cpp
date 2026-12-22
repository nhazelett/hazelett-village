#include "Building.h"
#include "Camp.h"
#include "CampScenery.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "GameFramework/PlayerController.h"

void ACampState::Publish(const FBuildBook& Book)
{
    Built.Reset(int32(Book.Pieces.size()));
    for (const auto& P:Book.Pieces) Built.Add(FBuiltPiece(P));
    RefreshBuilt();
    ForceNetUpdate();
}

void ACamper::ServerBuild_Implementation(uint8 Action,const FBuiltPiece& Request)
{
    if (InOpening() || Crossing() || bInWood) return;
    if (auto* Host=GetWorld()->GetAuthGameMode<ACampMode>()) Host->Construct(*this,Action,Request.Open());
}

void ACamper::ClientBuild_Implementation(const FString& Line,bool Done)
{
    Builder.Note=Line;
    Builder.Until=GetWorld()->GetTimeSeconds()+(Done?1.2:2.4);
#if !UE_BUILD_SHIPPING
    UE_LOG(LogTemp,Display,TEXT("BUILD_REPLY %d %d %s"),Slot,int(Done),*Line);
#endif
}

void ACampMode::Construct(ACamper& Player,uint8 Action,const Build::Piece& Request)
{
    if (!bReady || !Player.GetController() || Slots.FindRef(Player.GetController())!=Player.Slot ||
        Player.GetController()->GetPawn()!=&Player) return;
    auto* State=GetGameState<ACampState>();
    if (!State) return;
    auto& Pieces=Buildings.Pieces;
    auto& Pile=Store.Layout;
    const auto& Kit=FBuildKit::Get();
    auto Report=[&](const TCHAR* Verb,const Build::Piece& P,TSharedPtr<FJsonObject> Data)
    {
        FGatherSite Site;
        Site.Id=FString::Printf(TEXT("built_%d"),P.Id);
        Site.Point=Works::ToWorld(P.At());
        Data->SetStringField(TEXT("piece"),Kit.Shapes[P.Kind].Id);
        Data->SetStringField(TEXT("pattern"),Kit.Patterns[P.Pattern].Id);
        Event(Verb,Player.Slot,TEXT(""),&Site,Data);
    };
    auto Price=[](int32 Wood,int32 Stone)
    {
        auto Row=MakeShared<FJsonObject>();
        Row->SetNumberField(TEXT("wood"),Wood);
        Row->SetNumberField(TEXT("stone"),Stone);
        return Row;
    };
    FString Said;
    FVector Heard=FVector::ZeroVector;
    if (Action==Works::Place)
    {
        Build::Piece P=Request;
        P.Id=0;
        P.Open=false;
        const FString Reason=Works::Refuse(*State,Player,P);
        if (!Reason.IsEmpty() || Buildings.Next==MAX_int32) { Player.ClientBuild(Reason,false); return; }
        const int32 Wood=Kit.Wood(P.Kind,P.Pattern),Stone=Kit.Stone(P.Kind,P.Pattern);
        P.Id=Buildings.Next++;
        Pile.Wood-=Wood;
        Pile.Stone-=Stone;
        Buildings.Paid.Add(P.Id,FBuildReceipt{FString::Printf(TEXT("local-%d"),Player.Slot),Wood,Stone});
        Pieces.push_back(P);
        Heard=Works::ToWorld(Build::Handle(P));
        if (P.Kind==Build::Floor)
            for (TActorIterator<ACamper> It(GetWorld());It;++It)
            {
                FVector Feet=It->GetActorLocation();
                if (!It->Slot || It->bInWood || !Works::Touches(P,Feet)) continue;
                Feet.Z=FMath::Max(Feet.Z,P.Z*Build::Step+92.);
                It->SetActorLocation(Feet,false,nullptr,ETeleportType::TeleportPhysics);
            }
        auto Data=MakeShared<FJsonObject>();
        Data->SetObjectField(TEXT("object"),Buildings.Record(P));
        Data->SetObjectField(TEXT("paid"),Price(Wood,Stone));
        Data->SetObjectField(TEXT("stockpile"),Price(Pile.Wood,Pile.Stone));
        Report(TEXT("piece_placed"),P,Data);
        if (int32(Pieces.size())>Buildings.Most)
        {
            Buildings.Most=int32(Pieces.size());
            AwardSkill(Player,TEXT("piece_built"));
        }
    }
    else
    {
        const auto* Found=Works::Find(Pieces,Request.Id);
        if (!Found) return;
        const Build::Piece P=*Found;
        const FVector At=Works::ToWorld(Build::Handle(P));
        Heard=At;
        if (Action==Works::Toggle)
        {
            if (!Build::Opens(P.Kind) || FVector::Dist(Player.GetActorLocation(),At)>330.) return;
            Build::Piece Turned=P;
            Turned.Open=!P.Open;
            for (TActorIterator<ACamper> It(GetWorld());It;++It)
                if (It->Slot && !It->bInWood && Works::Touches(Turned,It->GetActorLocation()))
                {
                    Player.ClientBuild(&Player==*It?TEXT("Step back from the door."):TEXT("Someone is in the way."),false);
                    return;
                }
            for (auto& Row:Pieces) if (Row.Id==P.Id) Row.Open=Turned.Open;
            auto Data=MakeShared<FJsonObject>();
            Data->SetObjectField(TEXT("object"),Buildings.Record(Turned));
            Report(P.Kind==Build::Gate?(Turned.Open?TEXT("gate_opened"):TEXT("gate_closed")):
                Turned.Open?TEXT("door_opened"):TEXT("door_closed"),P,Data);
        }
        else if (Action==Works::Remove)
        {
            if (FVector::Dist(Player.GetActorLocation(),At)>Kit.Reach) { Player.ClientBuild(TEXT("Move closer."),false); return; }
            // A door leaves with its doorway. Everything comes back in full.
            TArray<Build::Piece> Taken={P};
            if (P.Kind==Build::Doorway)
                for (const auto& D:Pieces) if (D.Kind==Build::Door && D.X==P.X && D.Y==P.Y && D.Z==P.Z) Taken.Add(D);
            for (const auto& T:Taken)
            {
                const auto R=Buildings.Paid.FindChecked(T.Id);
                if (Pile.Wood>MAX_int32-R.Wood || Pile.Stone>MAX_int32-R.Stone) { Player.ClientBuild(TEXT("The stockpile is full."),false); return; }
                Pile.Wood+=R.Wood;
                Pile.Stone+=R.Stone;
                Buildings.Paid.Remove(T.Id);
                for (size_t I=0;I<Pieces.size();++I) if (Pieces[I].Id==T.Id) { Pieces[I]=Pieces.back(); Pieces.pop_back(); break; }
                auto Data=MakeShared<FJsonObject>();
                Data->SetObjectField(TEXT("object"),MakeShared<FJsonObject>());
                Data->SetObjectField(TEXT("paid"),Price(R.Wood,R.Stone));
                Data->SetObjectField(TEXT("stockpile"),Price(Pile.Wood,Pile.Stone));
                Report(TEXT("piece_removed"),T,Data);
            }
            Said=TEXT("Taken down. You got everything back.");
        }
        else return;
    }
    State->Field=Pile;
    State->Refresh();
    State->Publish(Buildings);
    if (CampScenery::Visible(*State) && Action!=Works::Toggle)
        CampScenery::Play(*State,TEXT("chop_3"),Heard,.42f,Action==Works::Place?1.25f:.8f);
    if (!Said.IsEmpty() || Action==Works::Place) Player.ClientBuild(Said,true);
    // Somebody may place dozens of pieces a minute. Write them together.
    if (!bBuildUnsaved)
    {
        bBuildUnsaved=true;
        GetWorldTimerManager().SetTimer(BuildSaveTimer,this,&ACampMode::BuildSave,4.f,false);
    }
}

void ACampMode::BuildSave() { if (bBuildUnsaved) Save(TEXT("building")); }
