#include "ValleyMovement.h"
#include "Camp.h"
#include "ValleyPaths.h"
#include "Engine/World.h"

using namespace ValleyTravel;

FWater::FWater(const FVector& Position)
{
    const Vale::XY At{Position.X*.01,Position.Y*.01};
    if (At.Box()<111. || At.Box()>=Vale::Extent) return;
    const auto& Mesh=Vale::Land();
    if (Mesh.Sample(At,&Vale::Vertex::Bank)>=0.) return;
    Surface=Mesh.Sample(At,&Vale::Vertex::WaterZ)*100.;
    Depth=Surface-Mesh.Sample(At)*100.;
    Wet=Depth>2.;
}

bool UValleyMovement::InValley() const
{
    const auto* Owner=Cast<ACamper>(CharacterOwner);
    if (!Owner || Owner->bInWood || !UpdatedComponent || !Owner->Slot || Owner->Crossing()) return false;
    const auto* Map=Owner->GetWorld()->GetGameState<ACampState>();
    return Map && Map->Field.bOpen && !Map->Opening.Watching(Owner->Slot);
}

float UValleyMovement::GetMaxSpeed() const
{
    if (Paddling()) return MaxWalkSpeed>400?254.f:MaxWalkSpeed<200?136.f:199.f;
    if (IsMovingOnGround() && InValley())
    {
        const auto P=UpdatedComponent->GetComponentLocation();
        const FWater At(P);
        if (At.Wet && P.Z<At.Surface+69.)
        {
            const double Limit=FMath::Lerp(650.,167.,FMath::SmoothStep(22.,86.,At.Surface-P.Z+92.));
            return FMath::Min(float(Limit),Super::GetMaxSpeed());
        }
    }
    return Super::GetMaxSpeed();
}

void UValleyMovement::OnMovementModeChanged(EMovementMode Previous,uint8 Custom)
{
    Super::OnMovementModeChanged(Previous,Custom);
    if (!HasValidData() || !CharacterOwner->HasAuthority()) return;
    const bool WasSwimming=Previous==MOVE_Custom && Custom==ValleyTravel::Swim;
    if (Paddling()==WasSwimming) return;
    if (auto* Player=Cast<ACamper>(CharacterOwner))
    {
        if (auto* Host=GetWorld()->GetAuthGameMode<ACampMode>())
            Host->RecordAction(Player,Paddling()?TEXT("player_swimming"):TEXT("player_left_water"));
        Player->ForceNetUpdate();
    }
}

void UValleyMovement::UpdateCharacterStateBeforeMovement(float Seconds)
{
    Super::UpdateCharacterStateBeforeMovement(Seconds);
    if (!HasValidData() || CharacterOwner->GetLocalRole()==ROLE_SimulatedProxy ||
        (!IsMovingOnGround() && !IsFalling()) || !InValley()) return;
    // The surface alone is insufficient. The boot and the bed must both
    // be submerged. This keeps bridges, piers and fords walkable.
    const auto Position=UpdatedComponent->GetComponentLocation();
    const FWater Water(Position);
    if (Water.Wet && Water.Depth>96. && Position.Z<=Water.Surface+4. && Velocity.Z<=0.)
    {
        SetMovementMode(MOVE_Custom,ValleyTravel::Swim);
        Velocity.Z=0;
    }
}

void UValleyMovement::PhysCustom(float Seconds,int32 Iterations)
{
    if (Seconds<MIN_TICK_TIME || !HasValidData()) return;
    if (CharacterOwner->GetLocalRole()==ROLE_SimulatedProxy)
    {
        // Interpolate replicated positions without treating a remote pawn's
        // absence of local input as a request to drop.
        FHitResult Hit;
        SafeMoveUpdatedComponent(Velocity*Seconds,UpdatedComponent->GetComponentQuat(),true,Hit);
        return;
    }
    if (Paddling()) Paddle(Seconds,Iterations);
    else Super::PhysCustom(Seconds,Iterations);
}

void UValleyMovement::Shore(float Seconds,int32 Iterations)
{
    Velocity.Z=0.;
    FFindFloorResult Bed;
    FindFloor(UpdatedComponent->GetComponentLocation(),Bed,false);
    SetMovementMode(Bed.IsWalkableFloor() && Bed.FloorDist<12.?MOVE_Walking:MOVE_Falling);
    if (Seconds>=MIN_TICK_TIME) StartNewPhysics(Seconds,Iterations+1);
}
void UValleyMovement::Paddle(float Seconds,int32 Iterations)
{
    const auto Start=UpdatedComponent->GetComponentLocation();
    const FWater Water(Start);
    if (!InValley() || !Water.Wet || Water.Depth<86. || Start.Z>Water.Surface+25.)
    {
        Shore(Seconds,Iterations);
        return;
    }
    const double Want=FMath::Clamp(Acceleration.Size2D()/FMath::Max(1.f,GetMaxAcceleration()),0.,1.);
    const auto Target=Acceleration.GetSafeNormal2D()*(Want*GetMaxSpeed());
    const double Rate=Want>.01?4.65:3.75;
    const auto Current=FVector(Velocity.X,Velocity.Y,0.);
    auto Swum=FMath::Lerp(Current,Target,1.-FMath::Exp(-Rate*Seconds));
    if (Swum.Size2D()<1.) Swum=FVector::ZeroVector;
    const FWater Next(Start+Swum*Seconds);
    const double Surface=Next.Wet?Next.Surface:Water.Surface;
    // Modest damped vertical following, independent of the visual stroke.
    // Keep the full capsule and sweep it for the entire stroke and exit.
    const double Lift=FMath::Clamp((Surface+2.-Start.Z)*(1.-FMath::Exp(-13.*Seconds)),-145.*Seconds,145.*Seconds);
    const FVector Delta=Swum*Seconds+FVector(0,0,Lift);
    FHitResult Hit;
    SafeMoveUpdatedComponent(Delta,UpdatedComponent->GetComponentQuat(),true,Hit);
    if (Hit.IsValidBlockingHit())
    {
        if (IsWalkable(Hit) && (Next.Depth<93. || Hit.ImpactPoint.Z>Surface-89.))
        {
            Velocity=Swum;
            Shore(Seconds*(1.-Hit.Time),Iterations);
            return;
        }
        SlideAlongSurface(Delta,1.-Hit.Time,Hit.Normal,Hit,true);
    }
    Velocity=(UpdatedComponent->GetComponentLocation()-Start)/Seconds;
    Velocity.Z=0.;
}
