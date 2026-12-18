#include "CampWardrobe.h"
#include "Camp.h"
#include "CampJournal.h"
#include "Camera/CameraComponent.h"
#include "Components/PointLightComponent.h"
#include "GameFramework/SpringArmComponent.h"
#include "CampAnimation.h"
#include "Animation/AnimSequence.h"
#include "Components/SkeletalMeshComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/Canvas.h"
#include "Engine/Engine.h"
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
    const FString Name = FString(Fitting(Id) ? TEXT("travel") : Overalls(Id) ? TEXT("river") : TEXT("wagon"))
        + (IsPortrait(Id) ? TEXT("0") : TEXT("1"));
    return TEXT("/Game/Settlers/") + Name + TEXT("/") + Name;
}

FString PairPath(Look Id)
{
    const FString Name=FString::Printf(TEXT("kit%02d%d"),PairNumber(Id),int(!IsPortrait(Id)));
    return TEXT("/Game/Settlers/") + Name + TEXT("/") + Name;
}

#if !UE_BUILD_SHIPPING
// Extra joints in an isolated coat study animate the hem. The follower
// still needs every original body joint with the same parent and bind pose.
bool FollowsStudy(const USkeletalMesh& Model,const USkeletalMesh& Lower)
{
    const auto& Upper=Model.GetRefSkeleton();
    const auto& Base=Lower.GetRefSkeleton();
    if (Base.GetRawBoneNum()==0 || Upper.GetRawBoneNum()<Base.GetRawBoneNum()) return false;
    for (int32 I=0; I<Base.GetRawBoneNum(); ++I)
    {
        const int32 Other=Upper.FindBoneIndex(Base.GetBoneName(I));
        if (Other==INDEX_NONE || !Base.GetRefBonePose()[I].Equals(Upper.GetRefBonePose()[Other],.001)) return false;
        const int32 P=Base.GetParentIndex(I);
        const int32 Q=Upper.GetParentIndex(Other);
        if ((P==INDEX_NONE)!=(Q==INDEX_NONE) || (P!=INDEX_NONE && Base.GetBoneName(P)!=Upper.GetBoneName(Q))) return false;
    }
    return true;
}
#endif

bool Installed(Look Id)
{
    if (!Valid(Id)) return false;
    const FString Path=ModelPath(Id);
    return FPackageName::DoesPackageExist(Path) && FPackageName::DoesPackageExist(Path+TEXT("_Anim"))
        && FPackageName::DoesPackageExist(TEXT("/Game/Settlers/M_Weave"))
        && (!Fitting(Id) || (FPackageName::DoesPackageExist(PairPath(Id))
            && FPackageName::DoesPackageExist(TEXT("/Game/Settlers/M_Threads"))));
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
    const bool Separate=CampWardrobe::Fitting(LookId);
    if (Installed(LookId))
    {
        FString SurfacePath=Path;
#if !UE_BUILD_SHIPPING
        // Private trials can add animated folds to a verified body rig.
        // The public choice list stays unchanged.
        int32 Trial=0;
        FString WorldId;
        if (Separate && GetNetMode()==NM_Standalone && FParse::Param(FCommandLine::Get(),TEXT("FitReview"))
            && FParse::Value(FCommandLine::Get(),TEXT("FitStudy="),Trial) && Trial>=1 && Trial<=9
            && ACampMode::TestWorld(WorldId))
        {
            const FString Part=FString::Printf(TEXT("Trial%02d%d%d"),CampWardrobe::PairNumber(LookId),
                int(!CampWardrobe::IsPortrait(LookId)),Trial);
            const FString Candidate=TEXT("/Game/Atelier/")+Part+TEXT("/")+Part;
            if (FPackageName::DoesPackageExist(Candidate)) SurfacePath=Candidate;
        }
#endif
        auto* Model = LoadObject<USkeletalMesh>(nullptr,*SurfacePath);
        FString AnimationPath=Path+TEXT("_Anim");
#if !UE_BUILD_SHIPPING
        if (SurfacePath!=Path && FPackageName::DoesPackageExist(SurfacePath+TEXT("_Anim")))
            AnimationPath=SurfacePath+TEXT("_Anim");
#endif
        auto* Motion = LoadObject<UAnimSequence>(nullptr,*AnimationPath);
        auto* Material = LoadObject<UMaterialInterface>(nullptr,TEXT("/Game/Settlers/M_Weave"));
#if !UE_BUILD_SHIPPING
        if (SurfacePath!=Path && FPackageName::DoesPackageExist(TEXT("/Game/Atelier/M_Atelier")))
            Material=LoadObject<UMaterialInterface>(nullptr,TEXT("/Game/Atelier/M_Atelier"));
#endif
        auto* Lower=Separate ? LoadObject<USkeletalMesh>(nullptr,*PairPath(LookId)) : nullptr;
        auto* Finish=Separate ? LoadObject<UMaterialInterface>(nullptr,TEXT("/Game/Settlers/M_Threads")) : nullptr;
        bool Matched=Lower && Model && Model->GetSkeleton()==Lower->GetSkeleton();
#if !UE_BUILD_SHIPPING
        if (SurfacePath!=Path && Model && Lower && !Matched)
        {
            Matched=FollowsStudy(*Model,*Lower);
            CAMP_LOG(Display,TEXT("FIT_STUDY model=%s compatible=%d"),*Model->GetName(),int32(Matched));
        }
#endif
        if (Model && Motion && Material && Model->GetSkeleton()==Motion->GetSkeleton()
            && (!Separate || (Lower && Finish && Matched))
            && Motion->GetPlayLength() >= 442.f/60.f-.001f)
        {
            const bool Changed=Model!=Visual->GetSkeletalMeshAsset();
            if (Changed)
            {
                if (Legwear->GetSkeletalMeshAsset()) Legwear->SetLeaderPoseComponent(nullptr);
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
                if (Separate)
                {
                    Legwear->SetSkeletalMeshAsset(Lower);
                    for (int32 Index=0; Index<Lower->GetMaterials().Num(); ++Index)
                        Legwear->SetMaterial(Index,Finish);
                    // The cuffs and articulated knees follow the same evaluated pose
                    // as the shirt and hands, including during a change of stride.
                    Legwear->SetLeaderPoseComponent(Visual,true);
                }
                if (Changed)
                {
                    // Networking may deliver an outfit after this frame's animation tick.
                    // Evaluate the replacement before displaying either layer.
                    Visual->TickAnimation(0.f,false);
                    Visual->RefreshBoneTransforms();
                    Visual->UpdateBounds();
                    if (Separate) Legwear->UpdateBounds();
                }
                Dressed=true;
                const int32 PocketSection=Visual->GetMaterialIndex(TEXT("Handkerchief"));
                for (int32 Level=0; Level<Model->GetLODNum(); ++Level)
                {
                    Visual->ShowAllMaterialSections(Level);
                    if (PocketSection!=INDEX_NONE && !CampWardrobe::Kerchief(LookId))
                        Visual->ShowMaterialSection(PocketSection,PocketSection,false,Level);
                }
                CAMP_LOG(Display,TEXT("CAMP_DRESSED slot=%d look=%d model=%s pocket=%d show=%d kit=%s"),
                    Slot,int32(LookId),*Model->GetName(),PocketSection,int32(CampWardrobe::Kerchief(LookId)),
                    Lower ? *Lower->GetName() : TEXT("whole"));
            }
        }
    }
    if ((!Dressed || !Separate) && Legwear->GetSkeletalMeshAsset())
    {
        Legwear->SetLeaderPoseComponent(nullptr);
        Legwear->SetSkeletalMeshAsset(nullptr);
    }
    Legwear->SetVisibility(Dressed && Separate);
    if (FitView && IsLocallyControlled()) FrameFit();
    Visual->SetVisibility(Dressed);
    Body->SetVisibility(!Dressed);
    for (auto* Part:GetComponentsByTag(UStaticMeshComponent::StaticClass(),TEXT("PlaceholderHead")))
        CastChecked<UStaticMeshComponent>(Part)->SetVisibility(!Dressed);
}

void ACamper::WardrobeInput(APlayerController* PC)
{
    using namespace CampWardrobe;
    if (!PC || !PC->IsLocalController() || PC->bShowMouseCursor || !Valid(LookId)
        || !FApp::CanEverRender() || FParse::Param(FCommandLine::Get(),TEXT("CampBlocks"))) return;
    if (FitView)
    {
        if (PC->WasInputKeyJustPressed(EKeys::L))
        {
            bFitLight=!bFitLight;
            FrameFit();
        }
        const int32 Wheel = int32(PC->WasInputKeyJustPressed(EKeys::MouseScrollUp))
            - int32(PC->WasInputKeyJustPressed(EKeys::MouseScrollDown));
        if (Wheel)
        {
            FitView=1+(FitView-1+Wheel+5)%5;
            FrameFit();
        }
    }
    const bool Tab=PC->WasInputKeyJustPressed(EKeys::Tab);
    const bool Back=FitView && PC->WasInputKeyJustPressed(EKeys::Left);
    const bool ForwardKey=FitView && PC->WasInputKeyJustPressed(EKeys::Right);
    Look Request=LookId;
    if (Tab || Back || ForwardKey)
    {
        const bool Reverse=Back || (Tab && (PC->IsInputKeyDown(EKeys::LeftShift) || PC->IsInputKeyDown(EKeys::RightShift)));
        for (int32 N=0; N<SetCount; ++N)
        {
            Request=NextPair(Request,Reverse);
            if (Installed(Request)) break;
        }
        if (PairNumber(Request)==PairNumber(LookId)) return;
    }
    else if (PC->WasInputKeyJustPressed(EKeys::P)) Request=CampWardrobe::Character(LookId);
    else if (PC->WasInputKeyJustPressed(EKeys::H)) Request=Pocket(LookId);
    else if (FitView)
    {
        static const FKey Keys[]={EKeys::One,EKeys::Two,EKeys::Three,EKeys::Four,EKeys::Five,
            EKeys::Six,EKeys::Seven,EKeys::Eight,EKeys::Nine,EKeys::Zero};
        for (int32 N=0; N<SetCount; ++N)
            if (N+1!=PairNumber(LookId) && PC->WasInputKeyJustPressed(Keys[N]))
                Request=ForPair(LookId,N+1);
    }
    if (Request!=LookId && Installed(Request)) ServerWear(Request);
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

void ACamper::FrameLight(UCameraComponent* Camera)
{
    const bool Enabled=FitView!=0 && bFitLight && IsLocallyControlled();
    if (!Enabled && !FitLight) return;
    if (!FitLight)
    {
        // A local fill light follows the inspection lens. Channel 1 is
        // exclusive to these two meshes on this machine.
        FitLight=NewObject<UPointLightComponent>(this);
        FitLight->SetupAttachment(Camera);
        FitLight->SetMobility(EComponentMobility::Movable);
        FitLight->SetLightingChannels(false,true,false);
        FitLight->SetCastShadows(false);
        FitLight->SetUseInverseSquaredFalloff(true);
        FitLight->SetIntensityUnits(ELightUnits::Candelas);
        FitLight->SetAttenuationRadius(615.f);
        FitLight->SetSourceRadius(41.f);
        FitLight->SetSpecularScale(.33f);
        FitLight->SetLightColor(FLinearColor(1.f,.96f,.9f));
        FitLight->SetRelativeLocation(FVector(-18,-76,84));
        FitLight->RegisterComponent();
    }
    GetMesh()->SetLightingChannels(true,Enabled,false);
    Legwear->SetLightingChannels(true,Enabled,false);
    FitLight->SetVisibility(Enabled);
    if (!Enabled) return;
    // Scale with distance to keep a consistent shade across lenses.
    FitLight->SetIntensity(FitView==1 ? 19.5f : 11.5f);
}

void ACamper::FrameFit()
{
    auto* Arm=FindComponentByClass<USpringArmComponent>();
    auto* Camera=FindComponentByClass<UCameraComponent>();
    if (!Arm || !Camera) return;
    FrameLight(Camera);
    // The inspection lens can frame just the boot or collar. Do not let
    // the camera distance simplify the detail the player is examining.
    GetMesh()->SetForcedLOD(FitView ? 1 : 0);
    Legwear->SetForcedLOD(FitView ? 1 : 0);
    if (!FitView)
    {
        Arm->TargetArmLength=435;
        Arm->TargetOffset.Z=68;
        Camera->SetFieldOfView(74);
        return;
    }
    // Use a long lens for close views. Heights are measured from the soles.
    AvailablePairs=0;
    for (int32 N=1; N<=CampWardrobe::SetCount; ++N)
        if (Installed(CampWardrobe::ForPair(LookId,N))) AvailablePairs|=1u<<N;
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

void ACampHUD::DrawWardrobe(const ACamper& Local)
{
    using namespace CampWardrobe;
    const Look Id=Local.LookId;
    const int32 Current=PairNumber(Id);
    const FLinearColor Paper(1,.89f,.68f), Gold(1,.64f,.24f);
    const FLinearColor Dark(.012f,.024f,.027f,.93f);
    const auto Accent=FLinearColor::FromSRGBColor(FColor::FromHex(CampRules::Colors[Local.Slot-1]));
    auto* Font=GEngine->GetSmallFont();
    const auto Label=[this,Font](const FString& Text,float X,float Y,float Width,FLinearColor Ink,float Scale=1.f)
    {
        float W,H;
        GetTextSize(Text,W,H,Font,Scale);
        DrawText(Text,Ink,X,Y,Font,W>Width ? Scale*Width/W : Scale);
    };
    if (!Local.FitView)
    {
        const FString Hint=FString(Collection[Current].Name)+
            (Overalls(Id) ? TEXT("    /    V Wardrobe    Tab Outfit    H Pocket") : TEXT("    /    V Wardrobe    Tab Outfit"));
        float W,H;
        GetTextSize(Hint,W,H,Font);
        const float Y=Canvas->SizeY-42;
        W=FMath::Min(W+28,Canvas->SizeX-32.f);
        DrawRect(Dark,16,Y,W,27);
        DrawRect(Accent,16,Y,4,27);
        Label(Hint,29,Y+6,W-19,Paper);
        return;
    }

    const float Scale=FMath::Clamp(Canvas->SizeY/470.f,.80f,1.48f);
    const float Width=FMath::Min(Canvas->SizeX*.292f,223*Scale);
    const float X=Canvas->SizeX-Width-14;
    const float Top=14;
    const float Row=23*Scale;
    const float Height=Row*13+15;
    const int32 Shown=FMath::Clamp(int32((Canvas->SizeY-86)/Row)-3,1,SetCount);
    const int32 Start=FMath::Clamp(Current-Shown/2,1,SetCount-Shown+1);
    DrawRect(Dark,X,Top,Width,FMath::Min(Height,Row*(Shown+3)+15));
    DrawRect(Accent,X,Top,Width,3);
    Label(TEXT("WARDROBE"),X+12,Top+9,Width-24,Gold,Scale*1.06f);
    Label(IsPortrait(Id) ? TEXT("Portrait 07   /   P to switch") : TEXT("Village 09   /   P to switch"),
        X+12,Top+Row+9,Width-24,Paper,Scale);
    const float Y=Top+2*Row+9;
    for (int32 N=Start; N<Start+Shown; ++N)
    {
        const bool Chosen=N==Current;
        const float Line=Y+(N-Start)*Row;
        if (Chosen)
        {
            DrawRect(FLinearColor(.036f,.105f,.09f),X+5,Line,Width-10,Row);
            DrawRect(Gold,X+5,Line,3,Row);
        }
        const bool Present=(Local.AvailablePairs&(1u<<N))!=0;
        const FLinearColor Ink=Present ? (Chosen ? Gold : Paper) : FLinearColor(.37f,.44f,.44f);
        Label(FString::FromInt(N%10),X+13,Line+4*Scale,16*Scale,Ink,Scale);
        Label(Collection[N].Name,X+13+20*Scale,Line+4*Scale,Width-23-20*Scale,Ink,Scale);
    }
    const TCHAR* Detail=Fitting(Id) ? TEXT("Linen shirt + fitted pair") : Overalls(Id) ?
        (Kerchief(Id) ? TEXT("H   Hide handkerchief") : TEXT("H   Show handkerchief")) : TEXT("Rolled linen and canvas");
    Label(Detail,X+12,Y+Shown*Row+5*Scale,Width-24,Gold,Scale);
    static const TCHAR* Views[]={TEXT(""),TEXT("Full view"),TEXT("Collar"),TEXT("Waist"),TEXT("Knees"),TEXT("Boots")};
    const FString Controls=FString(Views[Local.FitView])+TEXT("    /    Wheel Details    Mouse Orbit    ")+
        (Local.bFitLight ? TEXT("L Light off") : TEXT("L Light on"))+TEXT("    Tab Next    V Back");
    float W,H;
    GetTextSize(Controls,W,H,Font,Scale);
    W=FMath::Min(W+24,Canvas->SizeX-32.f);
    DrawRect(Dark,16,Canvas->SizeY-37*Scale,W,27*Scale);
    Label(Controls,28,Canvas->SizeY-31*Scale,W-18,Paper,Scale);
}
