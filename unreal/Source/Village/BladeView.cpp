#include "Camp.h"
#include "CampScenery.h"
#include "Components/SkeletalMeshComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/SkeletalMesh.h"
#include "Engine/World.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "Materials/MaterialInstanceDynamic.h"

void ACamper::DressBlade()
{
    if (bWasDown!=Blade.Down())
    {
        bWasDown=Blade.Down();
        if (IsLocallyControlled() && !HasAuthority())
        {
            if (bWasDown) GetCharacterMovement()->DisableMovement();
            else GetCharacterMovement()->SetMovementMode(MOVE_Walking);
        }
    }
    if (!bInWood && !BladeMesh) return;
    if (!CampScenery::Visible(*this)) return;
    auto* Model=GetMesh()->GetSkeletalMeshAsset();
    const bool Rigged=Model && GetMesh()->IsVisible();
    const bool Show=bInWood && !Blade.Down() && !Blade.Helping;
    if (!BladeMesh)
    {
        const auto Make=[&](const TCHAR* Name,const TCHAR* Shape,const TCHAR* Color)
        {
            auto* Piece=CampScenery::Piece(*this,Name,GetActorTransform(),Shape,Color);
            Piece->AttachToComponent(Rigged?static_cast<USceneComponent*>(GetMesh()):GetRootComponent(),
                FAttachmentTransformRules::SnapToTargetNotIncludingScale);
            Piece->SetVisibility(false);
            return Piece;
        };
        BladeMesh=Make(TEXT("IronOne"),TEXT("Cube"),TEXT("e0f8ff"));
        ShieldMesh=Make(TEXT("RoundGuard"),TEXT("Cylinder"),TEXT("a56a3a"));
    }
    // Joining directly in the forest can replicate the area before wardrobe
    // streaming finishes. Never feed a mesh-space grip into a capsule parent.
    auto* Parent=Rigged?static_cast<USceneComponent*>(GetMesh()):GetRootComponent();
    if (BladeMesh->GetAttachParent()!=Parent)
    {
        for (auto* Item:{BladeMesh.Get(),ShieldMesh.Get()})
        {
            Item->SetVisibility(false);
            Item->AttachToComponent(Parent,FAttachmentTransformRules::SnapToTargetIncludingScale);
        }
        bBladeGrip=false;
    }
    if (Rigged && bBladeGrip!=Show && Model->FindMorphTarget(TEXT("CraftGrip")))
    {
        GetMesh()->SetMorphTarget(TEXT("CraftGrip"),Show?1.f:0.f);
        bBladeGrip=Show;
    }
    if (!Show || !Rigged)
    {
        HideWake();
        BladeMesh->SetVisibility(Show);
        ShieldMesh->SetVisibility(Show);
        if (Show)
        {
            const bool Cut=Blade.Attacking();
            BladeMesh->SetRelativeLocationAndRotation(FVector(27,39,16),FRotator(Cut?-95:-56,0,0));
            ShieldMesh->SetRelativeLocationAndRotation(FVector(31,-38,15),FRotator(0,-105,0));
            if (!CampScenery::Model(TEXT("IronOne"))) BladeMesh->SetRelativeScale3D({.07,.035,.95});
            if (!CampScenery::Model(TEXT("RoundGuard"))) ShieldMesh->SetRelativeTransform(
                FTransform(FRotator(90,0,0),{31,-38,15},{.55,.55,.11}));
        }
    }
}

void ACamper::WeaponFrame(const FBladePose& Pose)
{
#if !UE_BUILD_SHIPPING
    RenderedAction=Pose.Move;
    RenderedTime=Pose.Time;
    RenderedStart=Pose.Start;
#endif
    if (!BladeMesh || !bInWood || Pose.Down || Pose.Aid ||
        BladeMesh->GetAttachParent()!=GetMesh()) return;
    BladeMesh->SetRelativeTransform(Pose.Sword);
    ShieldMesh->SetRelativeTransform(Pose.Shield);
    BladeMesh->SetVisibility(true);
    ShieldMesh->SetVisibility(true);
    UpdateWake(Pose);
    const bool Strike=BladeRules::Swing(Pose.Move);
    double Glint=0.;
    if (Strike)
    {
        const auto& Move=BladeRules::Moves[Pose.Move];
        for (int K=0;K<3;++K)
            Glint=FMath::Max(Glint,1.-FMath::SmoothStep(.025,.165,FMath::Abs(Move.Contact(K)-Pose.Time)));
    }
    if (auto* Mat=Cast<UMaterialInstanceDynamic>(BladeMesh->GetMaterial(0)))
        Mat->SetVectorParameterValue(TEXT("Edge"),FLinearColor(1.8f,2.2f,2.6f)*float(.03+Glint));
    if (auto* Mat=Cast<UMaterialInstanceDynamic>(ShieldMesh->GetMaterial(0)))
    {
        const float Ready=Pose.Move==BladeRules::Guard?(Pose.GuardAge<BladeRules::Parry?.78f:.13f):0.f;
        const float Flare=Pose.Reaction==BladeRules::Ring?2.47f:Pose.Reaction==BladeRules::Catch?.83f:0.f;
        const float Impact=Flare*(1.f-FMath::SmoothStep(.035f,.24f,Pose.CatchAge));
        Mat->SetVectorParameterValue(TEXT("Edge"),FLinearColor(2.f,1.35f,.36f)*FMath::Max(Ready,Impact));
    }
}
