#include "CampWardrobe.h"
#include "Camp.h"
#include "CampJournal.h"
#include "Camera/CameraComponent.h"
#include "GameFramework/SpringArmComponent.h"
#include "CampAnimation.h"
#include "Animation/AnimSequence.h"
#include "Components/SkeletalMeshComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/SkeletalMesh.h"
#include "Engine/World.h"
#include "GameFramework/PlayerController.h"
#include "Materials/MaterialInterface.h"
#include "Misc/PackageName.h"

namespace
{
using namespace CampWardrobe;
FString ModelPath(Look Id)
{
    const FString Name = FString(Overalls(Id) ? TEXT("river") : TEXT("wagon"))
        + (IsPortrait(Id) ? TEXT("0") : TEXT("1"));
    return TEXT("/Game/Settlers/") + Name + TEXT("/") + Name;
}
}

void ACamper::OnRep_Look()
{
    if (!CampRules::ValidSlot(Slot) || !CampWardrobe::Valid(LookId)) return;
    CAMP_LOG(Display,TEXT("CAMP_LOOK slot=%d look=%d"),Slot,int32(LookId));
    if (!FApp::CanEverRender() || FParse::Param(FCommandLine::Get(),TEXT("CampBlocks"))) return;

    // A public checkout contains only the color-coded stand-ins. Never accept
    // an asset reference from the network or a world file.
    const FString Path = ModelPath(LookId);
    auto* Visual = GetMesh();
    bool Dressed = false;
    if (FPackageName::DoesPackageExist(Path) && FPackageName::DoesPackageExist(Path+TEXT("_Anim"))
        && FPackageName::DoesPackageExist(TEXT("/Game/Settlers/M_Weave")))
    {
        auto* Model = LoadObject<USkeletalMesh>(nullptr,*Path);
        auto* Motion = LoadObject<UAnimSequence>(nullptr,*(Path+TEXT("_Anim")));
        auto* Material = LoadObject<UMaterialInterface>(nullptr,TEXT("/Game/Settlers/M_Weave"));
        if (Model && Motion && Material && Model->GetSkeleton()==Motion->GetSkeleton()
            && Motion->GetPlayLength() >= 442.f/60.f-.001f)
        {
            if (Model != Visual->GetSkeletalMeshAsset())
            {
                Visual->SetSkeletalMeshAsset(Model);
                Visual->SetRelativeLocationAndRotation(FVector(0,0,-92),FRotator(0,-90,0));
                CacheInitialMeshOffset(Visual->GetRelativeLocation(),Visual->GetRelativeRotation());
                Visual->SetCollisionEnabled(ECollisionEnabled::NoCollision);
                for (int32 Index=0; Index<Model->GetMaterials().Num(); ++Index)
                    Visual->SetMaterial(Index,Material);
                Visual->SetAnimInstanceClass(UCampAnimation::StaticClass());
            }
            if (auto* Instance=Cast<UCampAnimation>(Visual->GetAnimInstance()))
            {
                Instance->Motion=Motion;
                Instance->bPortraitRig=CampWardrobe::IsPortrait(LookId);
                Dressed=true;
                const int32 PocketSection=Visual->GetMaterialIndex(TEXT("Handkerchief"));
                for (int32 Level=0; Level<Model->GetLODNum(); ++Level)
                {
                    Visual->ShowAllMaterialSections(Level);
                    if (PocketSection!=INDEX_NONE && !CampWardrobe::Kerchief(LookId))
                        Visual->ShowMaterialSection(PocketSection,PocketSection,false,Level);
                }
                CAMP_LOG(Display,TEXT("CAMP_DRESSED slot=%d look=%d model=%s pocket=%d show=%d"),
                    Slot,int32(LookId),*Model->GetName(),PocketSection,int32(CampWardrobe::Kerchief(LookId)));
            }
        }
    }
    if (FitView && IsLocallyControlled()) FrameFit();
    Visual->SetVisibility(Dressed);
    Body->SetVisibility(!Dressed);
    for (auto* Part:GetComponentsByTag(UStaticMeshComponent::StaticClass(),TEXT("PlaceholderHead")))
        CastChecked<UStaticMeshComponent>(Part)->SetVisibility(!Dressed);
}

void ACamper::WardrobeInput(APlayerController* PC)
{
    if (!PC || !PC->IsLocalController() || PC->bShowMouseCursor || !CampWardrobe::Valid(LookId)
        || !GetMesh()->IsVisible() || !GetMesh()->GetSkeletalMeshAsset()) return;
    if (FitView)
    {
        const int32 Wheel = int32(PC->WasInputKeyJustPressed(EKeys::MouseScrollUp))
            - int32(PC->WasInputKeyJustPressed(EKeys::MouseScrollDown));
        if (Wheel)
        {
            FitView=1+(FitView-1+Wheel+5)%5;
            FrameFit();
        }
    }
    if (PC->WasInputKeyJustPressed(EKeys::Tab)) ServerWear(CampWardrobe::Outfit(LookId));
    else if (PC->WasInputKeyJustPressed(EKeys::P)) ServerWear(CampWardrobe::Character(LookId));
    else if (PC->WasInputKeyJustPressed(EKeys::H) && CampWardrobe::Overalls(LookId))
        ServerWear(CampWardrobe::Pocket(LookId));
}

void ACamper::ServerWear_Implementation(uint8 Requested)
{
    if (!CampWardrobe::Valid(Requested) || Requested==LookId || !CampRules::ValidSlot(Slot)) return;
    auto* Mode=GetWorld()->GetAuthGameMode<ACampMode>();
    if (!Mode || !GetController() || GetController()->GetPawn()!=this) return;
    const double Now=GetWorld()->GetTimeSeconds();
    if (Now < NextWardrobeChange) return;
    NextWardrobeChange=Now+.22;
    LookId=Requested;
    OnRep_Look();
    ForceNetUpdate();
    Mode->RecordLook(this);
}

void ACamper::InspectFit()
{
    auto* PC=Cast<APlayerController>(GetController());
    if (!PC || !PC->IsLocalController()) return;
    FitView=FitView ? 0 : 1;
    FrameFit();
    PC->SetControlRotation(FRotator(FitView ? -4 : -13,GetActorRotation().Yaw+(FitView ? 158 : 0),0));
}

void ACamper::FrameFit()
{
    auto* Arm=FindComponentByClass<USpringArmComponent>();
    auto* Camera=FindComponentByClass<UCameraComponent>();
    if (!Arm || !Camera) return;
    if (!FitView)
    {
        Arm->TargetArmLength=435;
        Arm->TargetOffset.Z=68;
        Camera->SetFieldOfView(74);
        return;
    }
    // Use a long lens for close views. Heights are measured from the soles.
    const bool Female=CampWardrobe::IsPortrait(LookId);
    const float Heights[]={0,91,134,99,56,22};
    const float Fields[]={0,221,111,76,92,82};
    int32 Width=16,Height=9;
    if (auto* PC=Cast<APlayerController>(GetController())) PC->GetViewportSize(Width,Height);
    const float Ratio=Height>0 ? float(Width)/Height : 16.f/9.f;
    Arm->TargetArmLength=FitView==1 ? 315 : 235;
    Arm->TargetOffset.Z=Heights[FitView]*(Female ? .95f : 1.f)-92;
    const float FrameWidth=FMath::Max(Fields[FitView]*FMath::Max(Ratio,16.f/9.f),FitView==5 ? 76.f : 110.f);
    Camera->SetFieldOfView(FMath::RadiansToDegrees(2.f*FMath::Atan(FrameWidth/(2*Arm->TargetArmLength))));
}
