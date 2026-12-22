#include "Camp.h"
#include "CampScenery.h"
#include "TrailRules.h"
#include "Valley.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/Canvas.h"
#include "Engine/Engine.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "GameFramework/PlayerController.h"
#include "GameFramework/CharacterMovementComponent.h"

FCampFence FCampFence::Aim(const ACamper& Player)
{
    const double Grid=FSkillBook::Get().Workshop.Span;
    const auto Direction=FRotator(0,Player.GetControlRotation().Yaw,0).Vector();
    const auto Center=Player.GetActorLocation()+Direction*Grid*.83;
    FCampFence Piece;
    Piece.X=FMath::RoundToInt(Center.X/Grid);
    Piece.Y=FMath::RoundToInt(Center.Y/Grid);
    Piece.AlongY=FMath::Abs(Direction.X)>=FMath::Abs(Direction.Y);
    return Piece;
}

FVector FCampFence::Point() const
{
    return FVector(X,Y,0)*double(FSkillBook::Get().Workshop.Span);
}

FVector FCampFence::Along() const
{
    return (AlongY?FVector::RightVector:FVector::ForwardVector)*FSkillBook::Get().Workshop.Span*.5;
}

bool FCampFence::Valid() const
{
    const auto& Rules=FSkillBook::Get().Workshop;
    const auto P=Point();
    return FVillagePlan::Get().OnGround(P,Rules.Edge) && P.Size2D()>=Rules.Ring;
}

FString FCampFence::Id() const
{
    return FString::Printf(TEXT("fence_%d_%d"),X,Y);
}

TSharedPtr<FJsonObject> FCampFence::Snapshot() const
{
    auto Row=MakeShared<FJsonObject>();
    Row->SetNumberField(TEXT("x"),X);
    Row->SetNumberField(TEXT("y"),Y);
    Row->SetBoolField(TEXT("along_y"),AlongY);
    Row->SetNumberField(TEXT("builder"),Builder);
    Row->SetNumberField(TEXT("wood"),Paid);
    return Row;
}

int32 FTradeLedger::Find(const FCampFence& Site) const
{
    return Fences.IndexOfByPredicate([&](const auto& Item){ return Site.X==Item.X && Site.Y==Item.Y; });
}

namespace
{
FString CheckFence(const ACamper& Player,const FCampFence& Site,const FTradeLedger& Trades,
    const FClearing& Field,bool Take)
{
    const auto& Rules=FSkillBook::Get().Workshop;
    const FString Gate=Player.Skills.Gate(TEXT("fence"));
    if (!Gate.IsEmpty()) return Gate;
    const auto P=Site.Point();
    const auto Half=Site.Along();
    if (!Site.Valid()) return TEXT("Keep the fire and trail clear.");
    if (FVector::Dist2D(Player.GetActorLocation(),P)>Rules.Reach) return TEXT("Move closer.");
    const int32 Index=Trades.Find(Site);
    if (Take)
    {
        if (Index==INDEX_NONE || Trades.Fences[Index].Builder!=Player.Slot) return TEXT("Pick up your own fence.");
        if (Field.Wood>MAX_int32-Trades.Fences[Index].Paid) return TEXT("The woodpile is full.");
        return {};
    }
    // Fences placed before the trail moved can still be loaded and reclaimed.
    const auto& Map=FVillagePlan::Get();
    if (!Map.OnGround(P,2980,Rules.Span*.5+8.)) return TEXT("Leave room by the treeline.");
    if (const auto* Reason=Map.ClearFor(P,FMath::Abs(Half.X)+7,FMath::Abs(Half.Y)+7)) return Reason;
    if (Index!=INDEX_NONE || Trades.Fences.Num()>=Rules.Limit) return TEXT("No room for a fence here.");
    if (Field.Wood<Rules.Wood) return FString::Printf(TEXT("Gather %d wood first."),Rules.Wood);
    if (const auto* State=Player.GetWorld()->GetGameState<ACampState>())
        for (const auto& Lot:State->Story.Sites.Lots)
        {
            const auto* Plot=FVillagePlan::Get().Lots.Find(Lot.Id);
            if (!Plot) continue;
            const FVector Delta=FRotator(0,-Plot->Facing,0).RotateVector(P-Plot->Centre);
            const FVector Extent=FRotator(0,-Plot->Facing,0).RotateVector(Half).GetAbs();
            if (FMath::Abs(Delta.X)<=Plot->Depth*.5+Extent.X+12 &&
                FMath::Abs(Delta.Y)<=Plot->Width*.5+Extent.Y+12) return TEXT("Leave the work site clear.");
        }
    for (const auto& S:Field.Sites)
    {
        if (S.Loose()) continue;
        const double Gap=(S.Tree()?40.:95.)*S.DisplayScale()+10.;
        if (FMath::PointDistToSegment(S.Point,P-Half,P+Half)<Gap) return TEXT("Leave room to gather here.");
    }
    for (TActorIterator<ACamper> It(Player.GetWorld());It;++It)
    {
        FVector Feet=It->GetActorLocation();
        Feet.Z=0;
        if (FMath::PointDistToSegment(Feet,P-Half,P+Half)<60.) return TEXT("Someone is standing there.");
    }
    return {};
}
}

void ACamper::FencePress()
{
    if (InOpening() || Crossing() || bInWood || FitView) return;
    if (bJournal) Journal();
    const auto* State=GetWorld()->GetGameState<ACampState>();
    if (!State) return;
    if (Building()) { BuildClose(); return; }
    // Past the village the same key opens the whole workshop.
    if (!bFence && State->Field.bOpen && !Vale::InsideGlen({GetActorLocation().X*.01,GetActorLocation().Y*.01}))
    {
        BuildOpen();
        return;
    }
    if (!bFence)
    {
        const auto Reason=Skills.Gate(TEXT("fence"));
        if (!Reason.IsEmpty()) { ClientNote(Reason); return; }
        bFence=true;
        Locked.Reset();
        return;
    }
    const auto Piece=FCampFence::Aim(*this);
    const bool Take=State->Trade.Find(Piece)!=INDEX_NONE;
    ServerFence(Piece,Take);
    bFence=false;
}

void ACamper::ServerFence_Implementation(const FCampFence& Request,bool Take)
{
    if (InOpening() || Crossing() || bInWood || !GetCharacterMovement()->IsMovingOnGround()) return;
    if (auto* Host=GetWorld()->GetAuthGameMode<ACampMode>()) Host->Fence(*this,Request,Take);
}

void ACampMode::Fence(ACamper& Player,const FCampFence& Request,bool Take)
{
    if (!bReady || !Player.GetController() || Slots.FindRef(Player.GetController())!=Player.Slot ||
        Player.GetController()->GetPawn()!=&Player) return;
    auto* State=GetGameState<ACampState>();
    if (!State) return;
    const FString Reason=CheckFence(Player,Request,Trade,Store.Layout,Take);
    if (!Reason.IsEmpty()) { Player.ClientNote(Reason); return; }
    FCampFence Piece=Request;
    if (Take)
    {
        const int32 Index=Trade.Find(Request);
        Piece=Trade.Fences[Index];
        Trade.Fences.RemoveAt(Index);
        Store.Layout.Wood+=Piece.Paid;
    }
    else
    {
        Piece.Builder=Player.Slot;
        Piece.Paid=FSkillBook::Get().Workshop.Wood;
        Store.Layout.Wood-=Piece.Paid;
        Trade.Fences.Add(Piece);
    }
    State->Field=Store.Layout;
    State->Trade=Trade;
    State->Refresh();
    State->RefreshFences();
    State->ForceNetUpdate();
    FGatherSite Site;
    Site.Id=Piece.Id();
    Site.Point=Piece.Point();
    auto Info=MakeShared<FJsonObject>();
    Info->SetStringField(TEXT("piece"),TEXT("fence"));
    Info->SetObjectField(TEXT("object"),Take?MakeShared<FJsonObject>():Piece.Snapshot());
    Info->SetNumberField(TEXT("sector"),Store.Layout.Sectors[FClearing::MeadowCell(Site.Point)]);
    auto Price=MakeShared<FJsonObject>();
    Price->SetNumberField(TEXT("wood"),Piece.Paid);
    Info->SetObjectField(TEXT("paid"),Price);
    Info->SetObjectField(TEXT("stockpile"),Store.Snapshot(Clock())->GetObjectField(TEXT("stockpile")));
    Event(Take?TEXT("piece_removed"):TEXT("piece_placed"),Player.Slot,TEXT(""),&Site,Info);
    Save(TEXT("fence"));
}

void ACampHUD::DrawFence(const ACamper& Camper)
{
    const auto* State=GetWorld()->GetGameState<ACampState>();
    auto Piece=FCampFence::Aim(Camper);
    const int32 Index=State->Trade.Find(Piece);
    const bool Take=Index!=INDEX_NONE;
    if (Take) Piece=State->Trade.Fences[Index];
    const auto Reason=CheckFence(Camper,Piece,State->Trade,State->Field,Take);
    const auto Tint=Reason.IsEmpty()?FLinearColor(.31f,1,.71f):FLinearColor(1,.34f,.22f);
    const auto P=Piece.Point(),Along=Piece.Along();
    auto Edge=[&](FVector From,FVector To){
        FVector2D A,B;
        if (PlayerOwner->ProjectWorldLocationToScreen(From,A) && PlayerOwner->ProjectWorldLocationToScreen(To,B))
            DrawLine(A.X,A.Y,B.X,B.Y,Tint,4);
    };
    for (int S:{-1,1}) Edge(P+Along*S,P+Along*S+FVector(0,0,110));
    for (int Z:{35,83}) Edge(P-Along+FVector(0,0,Z),P+Along+FVector(0,0,Z));
    FString Hint=Reason.IsEmpty()?(Take?TEXT("B   Pick up fence"):
        FString::Printf(TEXT("B   Place fence   /   %d wood"),FSkillBook::Get().Workshop.Wood)):Reason;
    Hint+=TEXT("      Esc   Cancel");
    if (State->Field.bOpen) Hint+=TEXT("      Past the village, B opens the whole workshop");
    float W,H;
    GetTextSize(Hint,W,H,GEngine->GetSmallFont(),1.15f);
    DrawRect(FLinearColor(.02f,.04f,.04f,.96f),Canvas->SizeX*.5f-W*.5f-14,Canvas->SizeY-68,W+28,H+18);
    DrawText(Hint,Tint,Canvas->SizeX*.5f-W*.5f,Canvas->SizeY-59,GEngine->GetSmallFont(),1.15f);
}

void ACampState::RefreshFences()
{
    if (HasActorBegunPlay() || IsActorBeginningPlay()) FenceView.Refresh(*this);
}

void FFenceView::Refresh(ACampState& State)
{
    TArray<FString> Next;
    for (const auto& Fence:State.Trade.Fences)
        Next.Add(Fence.Id()+(Fence.AlongY?TEXT("y"):TEXT("x")));
    if (Next==Drawn) return;
    Drawn=MoveTemp(Next);
    for (auto& Part:Parts) if (Part.IsValid()) Part->DestroyComponent();
    Parts.Reset();
    for (const auto& Piece:State.Trade.Fences)
    {
        const auto P=Piece.Point(),Along=Piece.Along();
        Parts.Add(CampScenery::Block(State,NAME_None,TEXT("Cube"),P+FVector(0,0,49),
            Along.GetAbs()*.02+FVector(.08,.08,.98)));
        if (!CampScenery::Visible(State)) continue;
        for (int S:{-1,1})
        {
            const auto Foot=P+Along*S*.94;
            Parts.Add(CampScenery::Shape(State,TEXT("Cube"),Foot+FVector(0,0,54),{.13,.13,1.08},TEXT("895635")));
            Parts.Add(CampScenery::Shape(State,TEXT("Cube"),Foot+FVector(0,0,109),{.16,.16,.055},TEXT("c98a4b")));
        }
        for (int Z:{35,83})
            Parts.Add(CampScenery::Shape(State,TEXT("Cube"),P+FVector(0,0,Z),
                Along.GetAbs()*.018+FVector(.08,.08,.16),TEXT("ba7741")));
    }
}
