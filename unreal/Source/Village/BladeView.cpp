#include "Camp.h"
#include "CampScenery.h"
#include "SwordGrip.h"
#include "Components/SkeletalMeshComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/SkeletalMesh.h"
#include "Engine/World.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "Materials/MaterialInstanceDynamic.h"

FName SwordGrip::Shape(const USkeletalMesh* Mesh)
{
    static const FName Sword(TEXT("BladeGrip")),Tool(TEXT("CraftGrip"));
    if (!Mesh) return NAME_None;
    if (Mesh->FindMorphTarget(Sword)) return Sword;
    return Mesh->FindMorphTarget(Tool)?Tool:NAME_None;
}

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
    if (!WithBlade() && !HasBowOut() && !BladeMesh) return;
    if (!CampScenery::Visible(*this)) return;
    auto* Model=GetMesh()->GetSkeletalMeshAsset();
    const bool Rigged=Model && GetMesh()->IsVisible();
    const bool Show=WithBlade() && !Blade.Down() && !Blade.Helping;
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
        // The pommel, wrap and steel share a material. Keep a quiet rim
        // here. The reflections on the two cutting edges move separately.
        if (auto* Mat=Cast<UMaterialInstanceDynamic>(BladeMesh->GetMaterial(0)))
            Mat->SetVectorParameterValue(TEXT("Edge"),FLinearColor(.054f,.066f,.078f));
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
    }
    // A remote camper can spawn behind the viewer. The character default
    // skips bone evaluation there, leaving the weapons hidden until the
    // camera turns. Seat them once, then follow every pose in a forest view.
    const auto* Stage=GetWorld()->GetGameState<ACampState>();
    const bool Follow=Rigged && WithBlade() && ((Stage && (Stage->bWoodView || UsingPost())) || (Show && !BladeMesh->IsVisible()));
    auto& TickOption=GetMesh()->VisibilityBasedAnimTickOption;
    if (Follow && !PreviousPoseTick.IsSet())
    {
        PreviousPoseTick=TickOption;
        TickOption=EVisibilityBasedAnimTickOption::AlwaysTickPoseAndRefreshBones;
    }
    else if (!Follow && PreviousPoseTick.IsSet())
    {
        TickOption=PreviousPoseTick.GetValue();
        PreviousPoseTick.Reset();
    }
    if (Rigged && (Show || HasBowOut()) && ActiveBladeGrip.IsNone())
    {
        ActiveBladeGrip=SwordGrip::Shape(Model);
        if (!ActiveBladeGrip.IsNone()) GetMesh()->SetMorphTarget(ActiveBladeGrip,1.f);
    }
    else if ((!Rigged || (!Show && !HasBowOut())) && !ActiveBladeGrip.IsNone())
    {
        GetMesh()->SetMorphTarget(ActiveBladeGrip,0.f);
        ActiveBladeGrip=NAME_None;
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
    if (Pose.Archery)
    {
        BowGrip=Pose.Shield;
        StringGrip=Pose.Sword.GetTranslation();
        return;
    }
    if (!BladeMesh || !WithBlade() || Pose.Down || Pose.Aid ||
        BladeMesh->GetAttachParent()!=GetMesh()) return;
    // A component rotating in mesh space loses roll near +/-90 degrees
    // of pitch. Let the actual wrist drive every cut through that pole.
    static const FName RightHand(TEXT("HandR"));
    if (BladeMesh->GetAttachSocketName()!=RightHand)
        BladeMesh->AttachToComponent(GetMesh(),FAttachmentTransformRules::SnapToTargetIncludingScale,RightHand);
    BladeMesh->SetRelativeTransform(Pose.SwordInHand);
    ShieldMesh->SetRelativeTransform(Pose.Shield);
    BladeMesh->SetVisibility(true);
    ShieldMesh->SetVisibility(true);
    UpdateWake(Pose);
    if (auto* Mat=Cast<UMaterialInstanceDynamic>(ShieldMesh->GetMaterial(0)))
    {
        const float Ready=Pose.Move==BladeRules::Guard?(Pose.GuardAge<BladeRules::Parry?.78f:.13f):0.f;
        // A held block absorbs the gold lunge. Only a confirmed parry
        // changes colour, following the shield through its upward sweep.
        const FLinearColor Gold(2.f,1.35f,.36f);
        FLinearColor Rim=Gold*Ready;
        if (Pose.Reaction==BladeRules::Ring)
            Rim=FMath::Lerp(FLinearColor(.37f,3.4f,4.5f),Rim,FMath::SmoothStep(.048f,.25f,Pose.CatchAge));
        else if (Pose.Reaction==BladeRules::Catch)
            Rim=Gold*FMath::Max(Ready,.63f*(1.f-FMath::SmoothStep(.02f,.155f,Pose.CatchAge)));
        Mat->SetVectorParameterValue(TEXT("Edge"),Rim);
    }
}
