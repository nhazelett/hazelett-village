#include "Camp.h"
#include "CampJournal.h"
#include "TrailRules.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "GameFramework/PlayerController.h"
#include "TimerManager.h"

bool ACamper::AtMarker() const
{
    const auto P=GetActorLocation();
    return FVillagePlan::Trail().Near({P.X,P.Y,P.Z},bInWood);
}

void ACamper::Interact()
{
    const auto* PC=Cast<APlayerController>(GetController());
    if (!PC || PC->bShowMouseCursor || FitView || bJournal || Crossing() || InOpening() || Building()) return;
    if (const int32 Door=Locked.IsEmpty() && !bFence?NearDoor():0)
    {
        FBuiltPiece Request;
        Request.Id=Door;
        ServerBuild(Works::Toggle,Request);
        return;
    }
    if (bInWood && FindFriend()) { BladeInput(BladeRules::Help); return; }
    if (const uint8 Use=DeepUse())
    {
        Locked.Reset();
        ServerDeep(Use,DeepLevel());
    }
    else if (AtMarker() && !Blade.Down())
    {
        Locked.Reset();
        ServerTrail(bInWood);
    }
    else if (!bInWood && (!Locked.IsEmpty() || !GardenPress(false))) GatherPress();
}

void ACamper::ServerTrail_Implementation(bool FromWood)
{
    // An owner can ask to use the marker they see. No destination coordinates,
    // player identity or permission to cross are supplied by the client.
    const FVector P=GetActorLocation();
    if (!Slot || !GetController() || GetController()->GetPawn()!=this || Blade.Down() ||
        Blade.Attacking() || Blade.Action==BladeRules::Dodge ||
        !FVillagePlan::Trail().MayTravel({P.X,P.Y,P.Z},bInWood,FromWood,Crossing(),InOpening(),
            GetCharacterMovement()->IsMovingOnGround())) return;
    const auto* State=GetWorld()->GetGameState<ACampState>();
    if (!State || (!bInWood && !State->Story.TrailOpen(Slot))) return;
    BeginCrossing(bInWood?DeepWay::Village:DeepWay::Glade);
}

void ACamper::BeginCrossing(uint8 To)
{
    bCrossing=true;
    Destination=To;
    LeaveFight();
    GetCharacterMovement()->StopMovementImmediately();
    GetCharacterMovement()->DisableMovement();
    ClientTrailStart(To);
    GetWorldTimerManager().SetTimer(TrailTimer,this,&ACamper::CrossTrail,float(TrailRules::Cover),false);
}

void ACamper::ClientTrailStart_Implementation(uint8 To)
{
    const bool ToWood=To!=DeepWay::Village;
    Destination=To;
    TrailTime=0;
    bBoundForWood=ToWood;
    bArrived=false;
    Locked.Reset();
    StopJumping();
    GetCharacterMovement()->StopMovementImmediately();
    CAMP_LOG(Display,TEXT("TRAIL_CARD owner=%d to=%d"),Slot,int(ToWood));
#if !UE_BUILD_SHIPPING
    ++TrailCards;
#endif
}

void ACamper::CrossTrail()
{
    auto* Host=GetWorld()->GetAuthGameMode<ACampMode>();
    if (!Host || !GetController() || GetController()->GetPawn()!=this) return;
    const bool Dest=Destination!=DeepWay::Village;
    const bool Deep=Destination>DeepWay::Glade;
    const bool Was=bInWood;
    const auto* State=GetWorld()->GetGameState<ACampState>();
    const FRotator Facing(0,Destination==DeepWay::Back?180.:Dest?0.:-90.,0);
    for (int N=0;N<15;++N)
    {
        auto Landing=FVillagePlan::Trail().Landing(Dest,N);
        const FVector Point=Deep && State?DeepLanding(Destination,State->Deep.Seed,N):FVector(Landing.X,Landing.Y,Landing.Z);
        bool Free=true;
        for (TActorIterator<ACamper> It(GetWorld()); It; ++It)
            if (*It!=this && FVector::DistSquared2D(It->GetActorLocation(),Point)<FMath::Square(92.))
                { Free=false; break; }
        if (!Free || !TeleportTo(Point,Facing)) continue;
        bInWood=Dest;
        if (!Dest) FreshBlade();
        GetController()->SetControlRotation(FRotator(-9,Facing.Yaw,0));
        ForceNetUpdate();
        if (Was!=Dest) Host->RecordAction(this,Dest?TEXT("area_entered"):TEXT("area_left"));
        if (!Dest) Host->StoryCredit(*this,TEXT("use"),TEXT("return_trail"));
        Host->Save(TEXT("trail"));
        break;
    }
    ClientTrailEnd(bInWood,GetActorLocation(),float(GetActorRotation().Yaw));
    GetWorldTimerManager().SetTimer(TrailTimer,FTimerDelegate::CreateWeakLambda(this,[this](){
        bCrossing=false;
        GetCharacterMovement()->SetMovementMode(MOVE_Walking);
        ForceNetUpdate();
    }),float(TrailRules::Crossing-TrailRules::Cover),false);
}

void ACamper::ClientTrailEnd_Implementation(bool Wood,FVector Spot,float Yaw)
{
    // Autonomous proxies predict normal walking. Put the owner on the same
    // landing during the cover, even when there is no pending walking input.
    if (!HasAuthority()) SetActorLocationAndRotation(Spot,FRotator(0,Yaw,0),false,nullptr,ETeleportType::TeleportPhysics);
    if (GetController()) GetController()->SetControlRotation(FRotator(-9,Yaw,0));
    bBoundForWood=Wood;
    bArrived=true;
}

void ACamper::TrailTick(float Dt)
{
    if (TrailTime<0) return;
    TrailTime+=Dt;
    if (!bArrived || bBoundForWood!=bInWood)
        TrailTime=FMath::Min(TrailTime,float(TrailRules::Crossing-TrailRules::Reveal));
    if (TrailTime>=TrailRules::Crossing)
    {
        TrailTime=-1;
        CAMP_LOG(Display,TEXT("TRAIL_READY owner=%d wood=%d"),Slot,int(bInWood));
    }
}
