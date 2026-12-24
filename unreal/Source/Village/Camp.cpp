#include "Camp.h"
#include "LaterDays.h"
#include "ValleyMovement.h"
#include "CampStride.h"
#include "CampScenery.h"
#include "CampJournal.h"
#include "CampRules.h"
#include "CampWardrobe.h"
#include "Components/SkeletalMeshComponent.h"
#include "Materials/MaterialInterface.h"
#include "UnrealClient.h"
#include "Camera/CameraComponent.h"
#include "Curves/CurveFloat.h"
#include "Components/CapsuleComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Components/InputComponent.h"
#include "Components/DirectionalLightComponent.h"
#include "Components/PointLightComponent.h"
#include "Components/SkyAtmosphereComponent.h"
#include "Engine/Canvas.h"
#include "Engine/Engine.h"
#include "Engine/StaticMesh.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "TimerManager.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "GameFramework/PlayerController.h"
#include "GameFramework/PlayerState.h"
#include "GameFramework/SpringArmComponent.h"
#include "Kismet/GameplayStatics.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "Net/UnrealNetwork.h"
#include "UObject/ConstructorHelpers.h"

namespace Camp
{

    static void Tint(UStaticMeshComponent* Mesh, const TCHAR* Hex)
    {
        if (UMaterialInstanceDynamic* Material = Mesh->CreateDynamicMaterialInstance(0,LoadObject<UMaterialInterface>(nullptr,
                TEXT("/Engine/BasicShapes/BasicShapeMaterial.BasicShapeMaterial"))))
            Material->SetVectorParameterValue(TEXT("Color"), FLinearColor::FromSRGBColor(FColor::FromHex(Hex)));
    }
}

bool ACamper::Paddling() const
{
    const auto* Movement=Cast<UValleyMovement>(GetCharacterMovement());
    return Movement && Movement->Paddling();
}

ACamper::ACamper(const FObjectInitializer& Initializer)
    : Super(Initializer.SetDefaultSubobjectClass<UValleyMovement>(ACharacter::CharacterMovementComponentName))
{
    GetCapsuleComponent()->InitCapsuleSize(40,90);
    GetCharacterMovement()->MaxWalkSpeed = CampRules::WalkCm;
    // Sample normalized distance so frame rate cannot stretch a roll.
    // The class defaults give every peer the same named curves.
    const auto Travel=[this](FName Name,float Exit)
    {
        auto* Curve=CreateDefaultSubobject<UCurveFloat>(Name);
        FRichCurveKey Push(0.f,0.f,.55f,.55f,RCIM_Cubic),Land(1.f,1.f,Exit,Exit,RCIM_Cubic);
        Push.TangentMode=Land.TangentMode=RCTM_User;
        Curve->FloatCurve.SetKeys({Push,Land});
        return Curve;
    };
    RollStop=Travel(TEXT("RollStop"),0.f);
    // Match the exit tangent to the speed of the first ordinary stride.
    RollThrough=Travel(TEXT("RollThrough"),float(CampRules::WalkCm*RollTravelTime/BladeRules::Moves[BladeRules::Dodge].Step));
    // The boot meets the opponent before it leaves it. Sample the
    // distance curve on the movement clock, including on network peers.
    KickOff=CreateDefaultSubobject<UCurveFloat>(TEXT("KickOff"));
    FRichCurveKey KickTouch(0.f,0.f,0.f,0.f,RCIM_Cubic),KickPush(.235f,0.f,0.f,0.f,RCIM_Cubic),
        KickAir(.532f,.59f,1.7f,1.7f,RCIM_Cubic),KickLand(1.f,1.f,0.f,0.f,RCIM_Cubic);
    for (auto* Key:{&KickTouch,&KickPush,&KickAir,&KickLand}) Key->TangentMode=RCTM_User;
    KickOff->FloatCurve.SetKeys({KickTouch,KickPush,KickAir,KickLand});
    GetCharacterMovement()->JumpZVelocity = CampRules::JumpCm;
    GetCharacterMovement()->GravityScale = static_cast<float>(CampRules::GravityCm/980.);
    GetCharacterMovement()->bOrientRotationToMovement = true;
    GetCharacterMovement()->RotationRate = FRotator(0,600,0);
    bUseControllerRotationYaw = false;
    // Roster presence must survive crossing the normal spatial cull distance.
    bAlwaysRelevant=true;
    auto* Arm = CreateDefaultSubobject<USpringArmComponent>(TEXT("Orbit"));
    Arm->SetupAttachment(RootComponent);
    Arm->TargetArmLength = 435;
    Arm->TargetOffset.Z = 68;
    Arm->bUsePawnControlRotation = true;
    auto* Camera = CreateDefaultSubobject<UCameraComponent>(TEXT("Eyes"));
    Camera->SetupAttachment(Arm, USpringArmComponent::SocketName);
    Camera->FieldOfView = 74;

    static ConstructorHelpers::FObjectFinder<UStaticMesh> Cylinder(TEXT("/Engine/BasicShapes/Cylinder.Cylinder"));
    static ConstructorHelpers::FObjectFinder<UStaticMesh> Sphere(TEXT("/Engine/BasicShapes/Sphere.Sphere"));
    Legwear = CreateDefaultSubobject<USkeletalMeshComponent>(TEXT("Legwear"));
    Legwear->SetupAttachment(GetMesh());
    Legwear->SetCollisionEnabled(ECollisionEnabled::NoCollision);
    Legwear->SetVisibility(false);
    Body = CreateDefaultSubobject<UStaticMeshComponent>(TEXT("Coat"));
    Body->SetupAttachment(RootComponent);
    Body->SetStaticMesh(Cylinder.Object);
    Body->SetCollisionEnabled(ECollisionEnabled::NoCollision);
    Body->SetRelativeLocation(FVector(0,0,-24));
    Body->SetRelativeScale3D(FVector(.72,.72,1.32));
    auto* Head = CreateDefaultSubobject<UStaticMeshComponent>(TEXT("Head"));
    Head->SetupAttachment(RootComponent);
    Head->ComponentTags.Add(TEXT("PlaceholderHead"));
    Head->SetStaticMesh(Sphere.Object);
    Head->SetCollisionEnabled(ECollisionEnabled::NoCollision);
    Head->SetRelativeLocation(FVector(0,0,63));
    Head->SetRelativeScale3D(FVector(.54));
}
void ACamper::GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const
{
    Super::GetLifetimeReplicatedProps(OutLifetimeProps);
    DOREPLIFETIME(ACamper, Slot);
    DOREPLIFETIME(ACamper, LookId);
    DOREPLIFETIME(ACamper, bInWood);
    DOREPLIFETIME(ACamper, Blade);
    DOREPLIFETIME(ACamper, Skills);
}
void ACamper::SetSlot(int32 InSlot, uint8 InitialLook)
{
    check(HasAuthority());
    Slot = InSlot;
    LookId = InitialLook;
    OnRep_Slot();
    ForceNetUpdate();
}
void ACamper::OnRep_Slot()
{
    if (Slot >= 1 && Slot <= 8)
    {
        Camp::Tint(Body, CampRules::Colors[Slot-1]);
        OnRep_Look();
        CAMP_LOG(Display, TEXT("Camp avatar slot=%d %s"), Slot, *GetActorLocation().ToString());
    }
}

void ACamper::UnPossessed()
{
    WearQueue.Target=LastInputLook=0;
    OutfitCache.Reset();
    if (FitView)
    {
        FitView=0;
        FrameFit();
    }
    if (HasAuthority() && Slot)
        if (auto* Mode=GetWorld()->GetAuthGameMode<ACampMode>()) Mode->Save(TEXT("unpossess"));
    Super::UnPossessed();
}

void ACamper::BeginPlay()
{
    Super::BeginPlay();
    if (Slot) OnRep_Slot();
#if !UE_BUILD_SHIPPING
    if (FParse::Param(FCommandLine::Get(),TEXT("CampProof")))
    {
        FTimerHandle Shot;
        GetWorldTimerManager().SetTimer(Shot,FTimerDelegate::CreateWeakLambda(this,[this]() {
            if (!IsLocallyControlled()) return;
            FScreenshotRequest::RequestScreenshot(TEXT("Campfire"),true,true);
        }),6.f,false);
        FTimerHandle Look, Preview;
        GetWorldTimerManager().SetTimer(Look,FTimerDelegate::CreateWeakLambda(this,[this]() {
            if (IsLocallyControlled()) InspectFit();
        }),8.f,false);
        GetWorldTimerManager().SetTimer(Preview,FTimerDelegate::CreateWeakLambda(this,[this]() {
            if (IsLocallyControlled()) FScreenshotRequest::RequestScreenshot(TEXT("Outfit"),false,true);
        }),10.f,false);
    }
    FString TestId;
    if (ACampMode::TestWorld(TestId))
    {
        FParse::Value(FCommandLine::Get(),TEXT("CampPeers="),Session.Expected);
        if (GetNetMode()==NM_Standalone && FParse::Param(FCommandLine::Get(),TEXT("FitReview"))
            && !FParse::Param(FCommandLine::Get(),TEXT("FitManual")))
            ReviewFrame=0;
    }
#endif
}
void ACamper::TrackPeers()
{
    if (!IsLocallyControlled() || !CampRules::ValidSlot(Slot)) return;
    const double Now=FPlatformTime::Seconds();
    if (Session.SampleStart==0) Session.SampleStart=Now;
    ++Session.Frames;
    if (Now<Session.NextScan) return;
    Session.NextScan=Now+.1;
    Session.Feed.RemoveAll([Now](const auto& Item){return Item.Until<=Now;});
    Session.Notices.RemoveAll([Now](const FCampSession::FNotice& Item){return Item.Until<=Now;});
    unsigned Present=0;
    int32 Count=0;
    for (TActorIterator<ACamper> It(GetWorld()); It; ++It)
    {
        const unsigned Bit=CampRules::Roster::Bit(It->Slot);
        if (Bit && !(Present & Bit)) ++Count;
        Present|=Bit;
    }
    const auto Delta=Session.Roster.Sample(Present);
    if (Delta.Left || Delta.Returned)
    {
        for (int32 Id=1; Id<=CampRules::Capacity; ++Id)
        {
            const unsigned Bit=CampRules::Roster::Bit(Id);
            if (Id==Slot || !((Delta.Left|Delta.Returned)&Bit)) continue;
            const bool bBack=(Delta.Returned&Bit)!=0;
            Session.Notices.RemoveAll([Id](const FCampSession::FNotice& Item){return Item.Slot==Id;});
            Session.Notices.Add(FCampSession::FNotice{Id,bBack,Now+5.0});
            CAMP_LOG(Display,TEXT("CAMP_NOTICE owner=%d slot=%d state=%s peers=%d"),
                Slot,Id,bBack?TEXT("returned"):TEXT("left"),Count);
#if !UE_BUILD_SHIPPING
            if (Session.Expected && FParse::Param(FCommandLine::Get(),TEXT("CampNoticeProof")))
                FScreenshotRequest::RequestScreenshot(bBack?TEXT("CampReturn"):TEXT("CampLeft"),true,true);
#endif
        }
    }
    const double Duration=Now-Session.SampleStart;
    if (Duration>=10.)
    {
        const APlayerState* State=GetPlayerState();
        CAMP_LOG(Display,TEXT("CAMP_STATS owner=%d role=%s peers=%d slots=0x%02x fps=%.1f ping_ms=%.1f"),
            Slot,GetNetMode()==NM_Client?TEXT("guest"):(GetNetMode()==NM_Standalone?TEXT("solo"):TEXT("host")),
            Count,Present,Session.Frames/Duration,State?State->GetPingInMilliseconds():0.f);
        Session.Frames=0;
        Session.SampleStart=Now;
    }
}

void ACamper::Tick(float DeltaSeconds)
{
    Super::Tick(DeltaSeconds);
    if (HasAuthority() || IsLocallyControlled()) AdjustPace();
    TickWardrobe();
    ShowBundle();
    const bool Audience=IsLocallyControlled() && InOpening();
    if (IsLocallyControlled())
    {
        LessonTick();
        RiseTick();
        TrailTick(DeltaSeconds);
        const auto* State=GetWorld()->GetGameState<ACampState>();
        if (bInWood || BattleFraming>0 || BowFrame>0 || StudyFrame>0 || (State && State->Story.HasHunt()))
            AimAtTarget(DeltaSeconds);
    }
    if (Audience || Crossing() || bInWood || FitView) bFence=false;
    if (IsLocallyControlled()) BuildTick(DeltaSeconds);
    if (Audience || Crossing() || bInWood || bFence || Paddling() || HasBowOut() || UsingPost()) Locked.Reset();
    else if (IsLocallyControlled()) GatherTick(DeltaSeconds);
    AnimateTool(DeltaSeconds);
    LendHands(DeltaSeconds);
    DressBlade();
    VisitBaxter(DeltaSeconds);
#if !UE_BUILD_SHIPPING
    if (ReviewFrame>=0) ReviewFit();
#endif
    TrackPeers();
#if !UE_BUILD_SHIPPING
    if (FParse::Param(FCommandLine::Get(),TEXT("TrailPeers")))
    {
        if (IsLocallyControlled() && Slot) TrailProof(DeltaSeconds);
        if (IsLocallyControlled() && Slot) DeepPilot(DeltaSeconds);
        if (IsLocallyControlled() && Slot) BuildPilot(DeltaSeconds);
        return;
    }
    if (FParse::Param(FCommandLine::Get(),TEXT("IntroPeers")))
    {
        if (IsLocallyControlled() && Slot) OpeningProof(DeltaSeconds);
        return;
    }
#endif
    if (Audience || Crossing() || bInWood) return;
    if (auto* PC=Cast<APlayerController>(GetController()); PC && PC->IsLocalController() && !PC->bShowMouseCursor && PC->WasInputKeyJustPressed(EKeys::V))
        InspectFit();
    WardrobeInput(Cast<APlayerController>(GetController()));
#if !UE_BUILD_SHIPPING
    if (!IsLocallyControlled() || Session.Expected<2 || Session.Expected>8 || Slot==0 || Session.bChecked) return;
    if (FParse::Param(FCommandLine::Get(),TEXT("GatherProof"))) return;
    if (FParse::Param(FCommandLine::Get(),TEXT("DogPeers")))
    {
        DogProof(DeltaSeconds);
        return;
    }
    uint32 Seen=0;
    ACamper* Second=nullptr;
    for (TActorIterator<ACamper> It(GetWorld()); It; ++It)
    {
        if (It->Slot>=1 && It->Slot<=Session.Expected) Seen|=1u<<(It->Slot-1);
        if (It->Slot==2) Second=*It;
    }
    if (Seen!=(1u<<Session.Expected)-1 || !Second) return;
    if (FParse::Param(FCommandLine::Get(),TEXT("StrideProof")))
    {
        ReviewPace(Second,DeltaSeconds);
        return;
    }
    Session.Elapsed+=DeltaSeconds;
    if (FParse::Param(FCommandLine::Get(),TEXT("FitRelay")))
    {
        ExerciseWardrobe();
        return;
    }
    if (FParse::Param(FCommandLine::Get(),TEXT("WardrobeProof")) && !bSentWardrobeTest &&
        Session.Elapsed>=1 && !FParse::Param(FCommandLine::Get(),TEXT("CampReload")))
    {
        // Exercise owner RPCs and the same whitelist used in a manual session.
        static constexpr uint8 Choices[] = {4,3,5,6,2,1,6,5};
        bSentWardrobeTest=true;
        ServerWear(255);
        if (FParse::Param(FCommandLine::Get(),TEXT("PairProof")))
        {
            static constexpr int32 Sets[]={2,3,4,5,6,7,9,10};
            auto TestBody=CampWardrobe::Default(Slot);
            if (FParse::Param(FCommandLine::Get(),TEXT("SwapFits"))) TestBody=CampWardrobe::Character(TestBody);
            ServerWear(CampWardrobe::ForPair(TestBody,Sets[Slot-1]));
        }
        else ServerWear(Choices[Slot-1]);
    }
    const bool bReload=FParse::Param(FCommandLine::Get(),TEXT("CampReload"));
    if (Slot==2 && !bReload && Session.Elapsed>=3.f && Session.Elapsed<3.75f)
        AddMovementInput(FRotator(0,-69,0).Vector());
    if (Session.Elapsed>=7.f)
    {
        const double Distance=Second->GetActorLocation().Size2D();
        if (Distance<350 && Distance>63 && FMath::Abs(Second->GetActorLocation().Z-92)<8)
        {
            if (auto* Mode=GetWorld()->GetAuthGameMode<ACampMode>()) Mode->Save(TEXT("test"));
            CAMP_LOG(Display,TEXT("CAMP_PASS owner=%d peers=%d reload=%d second=%s"),Slot,Session.Expected,int(bReload),*Second->GetActorLocation().ToString());
            if (FParse::Param(FCommandLine::Get(),TEXT("WardrobeProof")))
            {
                FString Looks;
                for (int32 Id=1; Id<=Session.Expected; ++Id)
                    for (TActorIterator<ACamper> It(GetWorld()); It; ++It)
                        if (It->Slot==Id)
                        {
                            if (Id>1 && FParse::Param(FCommandLine::Get(),TEXT("PairProof"))) Looks+=TEXT(",");
                            Looks.AppendInt(It->LookId);
                        }
                CAMP_LOG(Display,TEXT("WARDROBE_SYNC owner=%d ids=%s"),Slot,*Looks);
            }
            Session.bChecked=true;
            if (FParse::Param(FCommandLine::Get(),TEXT("CampTimed")))
            {
                FTimerHandle Complete;
                GetWorldTimerManager().SetTimer(Complete, FTimerDelegate::CreateLambda([]() {
                    FPlatformMisc::RequestExit(false);
                }), HasAuthority() ? 12.f : 8.f, false);
            }
        }
        else if (Session.Elapsed>15.f)
        {
            CAMP_LOG(Error,TEXT("CAMP_FAIL second=%s"),*Second->GetActorLocation().ToString());
            Session.bChecked=true;
        }
    }
#endif
}
void ACamper::SetupPlayerInputComponent(UInputComponent* Input)
{
    Super::SetupPlayerInputComponent(Input);
    Input->BindKey(EKeys::F,IE_Pressed,this,&ACamper::StoryDown);
    Input->BindKey(EKeys::F,IE_Released,this,&ACamper::StoryUp);
    Input->BindKey(EKeys::One,IE_Pressed,this,&ACamper::PickOne);
    Input->BindKey(EKeys::Two,IE_Pressed,this,&ACamper::PickTwo);
    Input->BindKey(EKeys::Three,IE_Pressed,this,&ACamper::PickThree);
    Input->BindKey(EKeys::Four,IE_Pressed,this,&ACamper::PickFour);
    Input->BindKey(EKeys::Z,IE_Pressed,this,&ACamper::GardenSize);
    Input->BindKey(EKeys::T,IE_Pressed,this,&ACamper::GardenChoice);
    Input->BindKey(EKeys::U,IE_Pressed,this,&ACamper::GardenMove);
    Input->BindKey(EKeys::Y,IE_Pressed,this,&ACamper::GardenPack);
    Input->BindKey(EKeys::B,IE_Pressed,this,&ACamper::FencePress);
    Input->BindKey(EKeys::G,IE_Pressed,this,&ACamper::VisitTeacher);
    Input->BindKey(EKeys::K,IE_Pressed,this,&ACamper::TurnPage);
    Input->BindKey(EKeys::Q,IE_Pressed,this,&ACamper::ToggleBow);
    Input->BindKey(EKeys::C,IE_Pressed,this,&ACamper::DrawTrial);
    Input->BindKey(EKeys::P,IE_Pressed,this,&ACamper::Recipes);
    Input->BindKey(EKeys::J,IE_Pressed,this,&ACamper::Journal);
    Input->BindKey(EKeys::E,IE_Pressed,this,&ACamper::Interact);
    Input->BindKey(EKeys::E,IE_Released,this,&ACamper::ReleaseHelp);
    Input->BindKey(EKeys::LeftMouseButton,IE_Pressed,this,&ACamper::AttackPress);
    Input->BindKey(EKeys::LeftMouseButton,IE_Released,this,&ACamper::AttackRelease);
    Input->BindKey(EKeys::RightMouseButton,IE_Pressed,this,&ACamper::RaiseShield);
    Input->BindKey(EKeys::RightMouseButton,IE_Released,this,&ACamper::LowerShield);
    Input->BindKey(EKeys::R,IE_Released,this,&ACamper::ReleaseRise);
    Input->BindAxis("Forward",this,&ACamper::Forward);
    Input->BindAxis("Right",this,&ACamper::Right);
    Input->BindAxis("Turn",this,&APawn::AddControllerYawInput);
    Input->BindAxis("Look",this,&APawn::AddControllerPitchInput);
    Input->BindKey(EKeys::LeftControl,IE_Pressed,this,&ACamper::BeginWalk);
    Input->BindKey(EKeys::LeftControl,IE_Released,this,&ACamper::EndWalk);
    Input->BindAction("Run",IE_Pressed,this,&ACamper::BeginRun);
    Input->BindAction("Run",IE_Released,this,&ACamper::EndRun);
    Input->BindKey(EKeys::X,IE_Pressed,this,&ACamper::SkipOpening);
    Input->BindKey(EKeys::R,IE_Pressed,this,&ACamper::ReplayOpening);
    Input->BindAction("Jump",IE_Pressed,this,&ACamper::JumpPress);
    Input->BindAction("Jump",IE_Released,this,&ACharacter::StopJumping);
}
void ACamper::Forward(float V) { if (V && !Crossing() && !Blade.Down() && !InOpening()) AddMovementInput(FRotator(0,MoveHeading(),0).Vector(),V); }
void ACamper::Right(float V) { if (V && !Crossing() && !Blade.Down() && !InOpening()) AddMovementInput(FRotator(0,MoveHeading()+90,0).Vector(),V); }
void ACamper::BeginWalk()
{
    if (InOpening()) return;
    if (bInWood && !HasBowOut()) { BladeInput(BladeRules::Focus); return; }
    bWalking=true;
    ChoosePace();
}
void ACamper::EndWalk() { bWalking=false; ChoosePace(); }
void ACamper::BeginRun()
{
    if (InOpening() || Crossing() || Blade.Down()) return;
    if (WithBlade()) ShiftAt=GetWorld()->GetTimeSeconds();
    bRunning=true;
    ChoosePace();
}
void ACamper::EndRun()
{
    bRunning=false;
    ChoosePace();
    if (WithBlade() && ShiftAt>=0 && GetWorld()->GetTimeSeconds()-ShiftAt<.24)
        BladeInput(BladeRules::Roll);
    ShiftAt=-1;
}

namespace
{
float PaceLimit(uint8 Pace)
{
    return float(Pace==1 ? CampStride::StrollCm : Pace==2 ? CampRules::SprintCm : CampRules::WalkCm);
}
}
void ACamper::AdjustPace()
{
    const auto* State=GetWorld()->GetGameState<ACampState>();
    const auto* Town=State?&State->Story.Town:nullptr;
    float Speed=PaceLimit(RequestedPace);
    if (Town && Town->Carrying(Slot))
    {
        const auto& Plan=FVillagePlan::Get();
        Speed=Town->Front && Town->Back?Plan.Pair:Plan.Solo;
    }
    // Ezgi's first stones start the village paths.
    else if (State && !bInWood && State->Story.Done(TEXT("stones_c")) &&
        FVillagePlan::Get().Inside(GetActorLocation())) Speed*=float(LaterDays::PathPace);
    GetCharacterMovement()->MaxWalkSpeed=Speed;
}
void ACamper::ChoosePace()
{
    const uint8 Pace=bRunning ? 2 : bWalking ? 1 : 0;
    if (!HasAuthority()) { RequestedPace=Pace; AdjustPace(); }
    ServerPace(Pace);
}
void ACamper::ServerPace_Implementation(uint8 Pace)
{
    if (Pace>2 || RequestedPace==Pace) return;
    RequestedPace=Pace;
    AdjustPace();
    if (auto* Mode=GetWorld()->GetAuthGameMode<ACampMode>())
        Mode->RecordAction(this,Pace==1 ? TEXT("pace_walk") : Pace==2 ? TEXT("pace_run") : TEXT("pace_jog"));
}
void ACamper::OnJumped_Implementation()
{
    Super::OnJumped_Implementation();
    if (HasAuthority())
        if (auto* Mode=GetWorld()->GetAuthGameMode<ACampMode>()) Mode->RecordAction(this,TEXT("player_jumped"));
}
void ACampHUD::DrawHUD()
{
    Super::DrawHUD();
#if !UE_BUILD_SHIPPING
    if (FParse::Param(FCommandLine::Get(),TEXT("SwordCamera")) &&
        PlayerOwner && PlayerOwner->GetPawn() && FParse::Param(FCommandLine::Get(),TEXT("TrailPeers")))
    {
        FString Id;
        if (ACampMode::TestWorld(Id)) return;
    }
#endif
    if (!Canvas || !PlayerOwner || Panel || !PlayerOwner->GetPawn()) return;
    const auto* Stage=GetWorld()->GetGameState<ACampState>();
    if (Stage && Stage->Chapter && Stage->Chapter->Watching)
    {
        DrawOpening(Stage->Chapter->Time);
        return;
    }
    const auto* Viewer=Cast<ACamper>(PlayerOwner->GetPawn());
    if (!Viewer) return;
    if (Viewer->TrailTime>=0) { DrawCrossing(*Viewer); return; }
    if (const auto* Foe=Viewer->Rising(); Foe && Stage) { DrawRise(*Stage,*Viewer,*Foe); return; }
    if (Stage && DrawLesson(*Stage,*Viewer)) return;
    if (Viewer->bJournal && !Viewer->FitView)
    {
        if (Viewer->TradePage==ACamper::RecipePage && Stage) DrawKitchen(*Stage,*Viewer);
        else if (Viewer->TradePage==ACamper::GardenPage && Stage) DrawFarm(*Stage,*Viewer);
        else if (Viewer->TradePage<0 && Stage) DrawBestiary(*Stage,*Viewer);
        else if (Viewer->TradePage) DrawTrades(*Viewer);
        else DrawSkills(*Viewer);
        return;
    }
    if (Stage && !Viewer->bInWood && !Viewer->FitView && !PlayerOwner->bShowMouseCursor &&
        PlayerOwner->IsInputKeyDown(EKeys::M))
    {
        if (Stage->Field.bOpen && (!FVillagePlan::Get().OnGround(Viewer->GetActorLocation(),2990) ||
            PlayerOwner->IsInputKeyDown(EKeys::LeftShift) || PlayerOwner->IsInputKeyDown(EKeys::RightShift)))
            DrawValleyMap(*Stage,*Viewer);
        else DrawVillageMap(*Stage,*Viewer);
        return;
    }
    if (Viewer->bStoryShot && Stage)
    {
        const auto& Caption=Viewer->ShotCaption;
        if (!Caption.IsEmpty())
        {
            const float W=Canvas->SizeX,H=Canvas->SizeY,Z=FMath::Min(W/944.f,H/590.f);
            float Width,Height;
            GetTextSize(Caption,Width,Height,GEngine->GetSmallFont(),1.27f*Z);
            DrawRect({.012f,.037f,.041f,.94f},(W-Width)*.5f-20*Z,H-64*Z,Width+40*Z,Height+19*Z);
            DrawText(Caption,{1,.94f,.8f},(W-Width)*.5f,H-55*Z,GEngine->GetSmallFont(),1.27f*Z);
        }
        return;
    }
    // The pattern board has the screen to itself.
    if (Stage && Viewer->Building() && Viewer->Builder.Menu) { DrawBuildMenu(*Stage,*Viewer); return; }
    int Count=0,Together=0;
    for (TActorIterator<ACamper> It(GetWorld()); It; ++It)
    {
        if (!It->Slot) continue;
        ++Count;
        if (It->bInWood!=Viewer->bInWood) continue;
        ++Together;
        FVector2D Where;
        if (It->GetController()!=PlayerOwner && It->GetPlayerState() && PlayerOwner->ProjectWorldLocationToScreen(It->GetActorLocation()+FVector(0,0,112),Where))
        {
            FString Label=It->GetPlayerState()->GetPlayerName();
            if (!It->Skills.Specialty.IsEmpty()) Label+=FString::Printf(TEXT("  the %s"),It->Skills.Title());
            Label+=FString::Printf(TEXT("  |  Lv %lld"),It->Skills.Total());
            float W=0,H=0;
            GetTextSize(Label,W,H,GEngine->GetSmallFont(),1.f);
            // Anchor the bottom of the plate above the projected crown in small windows too.
            Where.Y-=H+5;
            DrawRect(FLinearColor(.02f,.035f,.04f,.84f),Where.X-W/2-7,Where.Y-3,W+14,H+6);
            const auto Tint=FLinearColor::FromSRGBColor(FColor::FromHex(CampRules::Colors[It->Slot-1]));
            DrawText(Label,FMath::Lerp(Tint,FLinearColor::White,.28f),Where.X-W/2,Where.Y,GEngine->GetSmallFont());
        }
    }
    if (const ACamper* Local=Cast<ACamper>(PlayerOwner->GetPawn()))
    {
        if (Stage && !Local->FitView && !Local->bInWood)
        {
            DrawGather(*Stage,*Local);
            if (Local->bFence && !Local->Building()) DrawFence(*Local);
            DrawBuilder(*Stage,*Local);
        }
        if (!Local->FitView) DrawTrail(*Local,Together,Count);
        if (Local->bInWood && Stage) DrawCombat(*Stage,*Local);
        if ((!Stage || !Stage->Story.Campaign() || Local->FitView) && !Local->bInWood && Local->Slot>0 &&
            Local->GetMesh()->IsVisible() && Local->GetMesh()->GetSkeletalMeshAsset())
        {
            DrawWardrobe(*Local);
        }
        QuestFoot=Count>Together && !Local->bInWood?95.f:72.f;
        if (Stage && Stage->Story.Day && !Local->FitView && !Local->InOpening())
        {
            DrawStory(*Stage,*Local);
            if (Stage->Story.HasKitchen() && !Local->bFence) DrawKitchen(*Stage,*Local);
            if (Stage->Story.HasHunt() && !Local->bFence) DrawHunt(*Stage,*Local);
            if (Stage->Story.HasFarm() && !Local->bInWood && !Local->bFence) DrawFarm(*Stage,*Local);
            DrawProjects(*Stage,*Local);
        }
        if (!Local->FitView) DrawPickups(*Local);
        if (!Local->FitView)
            DrawMessages(*Local,QuestFoot+10.f,Canvas->SizeY-(Local->bInWood?155.f:96.f));
    }
    if (Stage && Stage->Story.Campaign() && !Viewer->FitView)
    {
        FString Nav;
        if (Stage->Story.Finished && GetNetMode()!=NM_Standalone)
        {
            Nav=FString::Printf(TEXT("%s   %d / 8      "),GetNetMode()==NM_Client?TEXT("Guest"):TEXT("Host"),Count);
            if (!Viewer->bInWood && Together<Count) Nav+=FString::Printf(TEXT("%d in Whisperwood      "),Count-Together);
        }
        if (!Viewer->bInWood) Nav+=TEXT("M   Map      V   Clothes      ");
        Nav+=TEXT("J   Journal      Esc   Menu");
        float W,H;
        GetTextSize(Nav,W,H,GEngine->GetSmallFont(),1.f);
        const float Size=FMath::Clamp((Canvas->SizeX-290.f)/FMath::Max(W,1.f),.5f,1.f);
        DrawRect(FLinearColor(.031f,.013f,.006f,.91f),16,16,W*Size+24,33);
        DrawText(Nav,FLinearColor(1,.84f,.55f),28,32-H*Size*.5f,GEngine->GetSmallFont(),Size);
        return;
    }
    DrawRect(FLinearColor(.02f,.035f,.04f,.83f),16,16,284,54);
    DrawText(Viewer->InDeep()?TEXT("WHISPERWOOD   /   THE DEEP WOOD"):Viewer->bInWood?TEXT("WHISPERWOOD   /   WREN'S TRAIL"):TEXT("HAZELETT VILLAGE   /   M  map"),FLinearColor(1,.77f,.42f),28,24);
    DrawText(FString::Printf(TEXT("%s   %d / 8   |   %s   |   J journal   |   Esc"),
        GetNetMode()==NM_Client ? TEXT("Guest") : TEXT("Host"),Count,
        Viewer->bInWood?TEXT("Ctrl lock"):TEXT("V view")),FLinearColor::White,28,45);
}

// The same deterministic collision geometry is built on the host and each peer.
ACampState::ACampState()
{
    PrimaryActorTick.bCanEverTick=true;
    PrimaryActorTick.bStartWithTickEnabled=true;
    ServerWorldTimeSecondsUpdateFrequency=.5f;
}

void ACampState::GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const
{
    Super::GetLifetimeReplicatedProps(OutLifetimeProps);
    DOREPLIFETIME(ACampState,DuetEpoch);
    DOREPLIFETIME(ACampState,ValleyEpoch);
    DOREPLIFETIME(ACampState,Opening);
    DOREPLIFETIME(ACampState,Harvest);
    DOREPLIFETIME(ACampState,Trade);
    DOREPLIFETIME(ACampState,Built);
    DOREPLIFETIME(ACampState,Story);
    DOREPLIFETIME(ACampState,Dog);
    DOREPLIFETIME(ACampState,Pack);
    DOREPLIFETIME(ACampState,Deep);
}

void ACampState::OnRep_ReplicatedWorldTimeSecondsDouble()
{
    Super::OnRep_ReplicatedWorldTimeSecondsDouble();
    // A long asset load during join should not bias the entire performance.
    // Keep game time untouched. Smooth small corrections on the stage only.
    const double Delta=ReplicatedWorldTimeSecondsDouble-GetWorld()->GetTimeSeconds();
    PerformanceDelta=(!bHasTime || FMath::Abs(PerformanceDelta-Delta)>.09)
        ? Delta : FMath::Lerp(PerformanceDelta,Delta,.34);
    bHasTime=true;
}

double ACampState::StageTime() const
{
    return bHasTime ? GetWorld()->GetTimeSeconds()+PerformanceDelta : GetServerWorldTimeSeconds();
}

double ACampState::MusicTime() const
{
    return CampRules::Phrase(StageTime(),DuetEpoch);
}

void ACampState::Tick(float Dt)
{
    Super::Tick(Dt);
    TickClearing(Dt);
    if (auto* Mode=GetWorld()->GetAuthGameMode<ACampMode>()) Mode->AdvanceOpening(*this);
    UpdateTrail(Dt);
    UpdateDeep(Dt);
    if (auto* Mode=GetWorld()->GetAuthGameMode<ACampMode>()) Mode->StoryTick(*this,Dt);
    Dog.WithButtons=Story.Day==5 && (Story.Phase==FFamilyStory::Night || Story.Phase==FFamilyStory::Sleep);
    if (HasAuthority()) Concert.Cue(*this);
    if (Story.Day && !Opening.Active()) StoryScene.Stage.Update(*this);
    if (Story.Day && !bWoodView && !Opening.Active()) StoryScene.Refresh(*this);
    if (Story.HasHunt() && !Opening.Active()) StoryScene.Hunting.Show(*this);
    if (Story.Day>=9) LaterDays::Floor(*this);
    if (Story.Day) StoryScene.Village.Harden(*this);
    if (Story.Projects.Rows.Num()) StoryScene.Projects.Show(*this);
    if (Story.Day>=7 && Story.Campaign() && !Opening.Active()) StoryScene.Later.Show(*this,Dt);
    if (Story.HasKitchen() && !Opening.Active()) StoryScene.Kitchen.Warmth(*this);
    if (auto* Host=GetWorld()->GetAuthGameMode<ACampMode>(); Host && Pack.Num()==BladeRules::PackSize)
    {
        Host->DeepTick(*this);
        Thorns.Update(*this,*Host,StageTime(),Dt);
    }
    if (bWoodView || Glade) ShowThorns(Dt);
    if (!ShowOpening(Dt))
    {
        Concert.Update(*this,Dt);
        if (Story.HasHunt() && !bWoodView) StoryScene.Hunting.WalkHome(*this);
        if (Baxter && Story.Day!=1) Baxter->Update(*this,Dt);
    }
    Weather(Dt);
}

void ACampState::BeginPlay()
{
    Super::BeginPlay();
#if !UE_BUILD_SHIPPING
    int32 TestID=0;
    if (FParse::Value(FCommandLine::Get(),TEXT("CampTest="),TestID) && TestID>0 &&
        FParse::Param(FCommandLine::Get(),TEXT("CampTimed")))
    {
        FTimerHandle Timeout;
        GetWorldTimerManager().SetTimer(Timeout, FTimerDelegate::CreateLambda([]() {
            FPlatformMisc::RequestExit(false);
        }), 360.f, false);
    }
#endif
    // GameState derives from AInfo, which is hidden in game by default.
    SetActorHiddenInGame(false);
    Plant();
    PlantTrail();
    if (HasAuthority()) Refresh();
    else ReceiveHarvest();
    Concert.Begin(*this);
    RefreshFences();
    RefreshBuilt();
    if (CampScenery::Visible(*this))
    {
        Baxter=MakeShared<FCampDogView>();
        if (!Baxter->Make(*this)) Baxter.Reset();
    }
    CAMP_LOG(Display,TEXT("Camp clearing ready"));
}
