#include "Camp.h"
#include "CampJournal.h"
#include "CampRules.h"
#include "CampWardrobe.h"
#include "Components/SkeletalMeshComponent.h"
#include "Materials/MaterialInterface.h"
#include "UnrealClient.h"
#include "Camera/CameraComponent.h"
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

ACamper::ACamper()
{
    GetCapsuleComponent()->InitCapsuleSize(40,90);
    GetCharacterMovement()->MaxWalkSpeed = CampRules::WalkCm;
    GetCharacterMovement()->JumpZVelocity = CampRules::JumpCm;
    GetCharacterMovement()->GravityScale = static_cast<float>(CampRules::GravityCm/980.);
    GetCharacterMovement()->bOrientRotationToMovement = true;
    GetCharacterMovement()->RotationRate = FRotator(0,600,0);
    bUseControllerRotationYaw = false;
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
    TickWardrobe();
#if !UE_BUILD_SHIPPING
    if (ReviewFrame>=0) ReviewFit();
#endif
    TrackPeers();
    if (auto* PC=Cast<APlayerController>(GetController()); PC && PC->IsLocalController() && !PC->bShowMouseCursor && PC->WasInputKeyJustPressed(EKeys::V))
        InspectFit();
    WardrobeInput(Cast<APlayerController>(GetController()));
#if !UE_BUILD_SHIPPING
    if (!IsLocallyControlled() || Session.Expected<2 || Session.Expected>8 || Slot==0 || Session.bChecked) return;
    uint32 Seen=0;
    ACamper* Second=nullptr;
    for (TActorIterator<ACamper> It(GetWorld()); It; ++It)
    {
        if (It->Slot>=1 && It->Slot<=Session.Expected) Seen|=1u<<(It->Slot-1);
        if (It->Slot==2) Second=*It;
    }
    if (Seen!=(1u<<Session.Expected)-1 || !Second) return;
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
    Input->BindAxis("Forward",this,&ACamper::Forward);
    Input->BindAxis("Right",this,&ACamper::Right);
    Input->BindAxis("Turn",this,&APawn::AddControllerYawInput);
    Input->BindAxis("Look",this,&APawn::AddControllerPitchInput);
    Input->BindAction("Run",IE_Pressed,this,&ACamper::BeginRun);
    Input->BindAction("Run",IE_Released,this,&ACamper::EndRun);
    Input->BindAction("Jump",IE_Pressed,this,&ACharacter::Jump);
    Input->BindAction("Jump",IE_Released,this,&ACharacter::StopJumping);
}
void ACamper::Forward(float V) { AddMovementInput(FRotator(0,GetControlRotation().Yaw,0).Vector(),V); }
void ACamper::Right(float V) { AddMovementInput(FRotator(0,GetControlRotation().Yaw+90,0).Vector(),V); }
void ACamper::BeginRun() { GetCharacterMovement()->MaxWalkSpeed=CampRules::SprintCm; ServerRun(true); }
void ACamper::EndRun() { GetCharacterMovement()->MaxWalkSpeed=CampRules::WalkCm; ServerRun(false); }
void ACamper::ServerRun_Implementation(bool bRun) { GetCharacterMovement()->MaxWalkSpeed=bRun ? CampRules::SprintCm : CampRules::WalkCm; }
void ACampHUD::DrawHUD()
{
    Super::DrawHUD();
    if (!Canvas || !PlayerOwner || Panel || !PlayerOwner->GetPawn()) return;
    int Count=0;
    for (TActorIterator<ACamper> It(GetWorld()); It; ++It)
    {
        if (!It->Slot) continue;
        ++Count;
        FVector2D Where;
        if (It->GetController()!=PlayerOwner && It->GetPlayerState() && PlayerOwner->ProjectWorldLocationToScreen(It->GetActorLocation()+FVector(0,0,112),Where))
        {
            const FString Label = It->GetPlayerState()->GetPlayerName();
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
        if (Local->Slot>0 && Local->GetMesh()->IsVisible() && Local->GetMesh()->GetSkeletalMeshAsset())
        {
            DrawWardrobe(*Local);
        }
        const auto& Notices=Local->GetSession().Notices;
        float Y=78.f;
        for (const auto& Notice: Notices)
        {
            const float Alpha=FMath::Clamp(float((Notice.Until-FPlatformTime::Seconds())*2.),0.f,1.f);
            FLinearColor Color=FLinearColor::FromSRGBColor(FColor::FromHex(CampRules::Colors[Notice.Slot-1]));
            Color.A=Alpha;
            DrawRect(FLinearColor(.02f,.035f,.04f,.92f*Alpha),16,Y,232,30);
            DrawRect(Color,16,Y,4,30);
            DrawText(FString::Printf(TEXT("Player %d %s"),Notice.Slot,
                Notice.bReturned ? TEXT("returned") : TEXT("left")),FLinearColor(1,1,1,Alpha),28,Y+7);
            Y+=34.f;
        }
    }
    DrawRect(FLinearColor(.02f,.035f,.04f,.83f),16,16,232,54);
    DrawText(TEXT("HAZELETT VILLAGE   /   CAMPFIRE"),FLinearColor(1,.77f,.42f),28,24);
    DrawText(FString::Printf(TEXT("%s    %d / 8   |   V view   |   Esc menu"),
        GetNetMode()==NM_Client ? TEXT("Guest") : TEXT("Host"),Count),FLinearColor::White,28,45);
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
    Concert.Update(*this,Dt);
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
    auto* Cube=LoadObject<UStaticMesh>(nullptr,TEXT("/Engine/BasicShapes/Cube.Cube"));
    auto* Cone=LoadObject<UStaticMesh>(nullptr,TEXT("/Engine/BasicShapes/Cone.Cone"));
    auto* Ball=LoadObject<UStaticMesh>(nullptr,TEXT("/Engine/BasicShapes/Sphere.Sphere"));
    int32 ShapeId=0;
    auto Shape=[this,&ShapeId](UStaticMesh* Asset,FVector P,FVector S,const TCHAR* Color,bool Solid=true)
    {
        const FName Label(*FString::Printf(TEXT("ClearingPart_%03d"),ShapeId++));
        auto* Mesh=NewObject<UStaticMeshComponent>(this,Label);
        Mesh->SetNetAddressable();
        Mesh->SetMobility(EComponentMobility::Static);
        Mesh->SetStaticMesh(Asset);
        Mesh->SetWorldLocation(P);
        Mesh->SetWorldScale3D(S);
        Mesh->SetCollisionProfileName(Solid ? TEXT("BlockAll") : TEXT("NoCollision"));
        Camp::Tint(Mesh,Color);
        Mesh->RegisterComponent();
        return Mesh;
    };
    Shape(Cube,{0,0,-60},{60,60,1.2},TEXT("#719450"));
    auto* Disc=LoadObject<UStaticMesh>(nullptr,TEXT("/Engine/BasicShapes/Cylinder.Cylinder"));
    Shape(Disc,{0,0,-2},{11.4,10.5,.05},TEXT("#ae8b5e"),false);
    Shape(Disc,{0,0,-1.4},{3.1,3.1,.05},TEXT("#584331"),false);
    FRandomStream R(7432);
    for (int32 I=0; I<60; ++I)
    {
        const double A=I*2*PI/60;
        const FVector Dir(FMath::Cos(A),FMath::Sin(A),0);
        FVector P=Dir*R.FRandRange(2540,2880);
        const double H=R.FRandRange(4.0,8.3);
        Shape(Cube,P+FVector(0,0,105),{.72,.72,2.1},TEXT("#623f30"));
        Shape(Cone,P+FVector(0,0,110+H*50),{3.8,3.8,H},I%2?TEXT("#204d43"):TEXT("#306555"),false);
        Shape(Cone,P+FVector(0,0,155+H*73),{2.8,2.8,H*.83},TEXT("#3d7651"),false);
        if (I%5==0) Shape(Ball,Dir*R.FRandRange(1300,2140),{2.9,2.1,2.5},TEXT("#847c78"));
        if (I%5==1) Shape(Ball,Dir*91,{.42,.42,.42},TEXT("#796b5c"));
    }
    for (int I=0; I<4; ++I)
    {
        FVector P=FRotator(0,I*90,0).Vector()*31;
        Shape(Cone,P+FVector(0,0,44),{.54,.57,.94},TEXT("#ff5514"),false);
    }
    Shape(Cone,{0,0,69},{.67,.67,1.4},TEXT("#ffbc33"),false);
    for (int I=0; I<4; ++I)
    {
        FVector D=FRotator(0,I*90,0).Vector();
        Shape(Cube,D*2990+FVector(0,0,400),I%2?FVector(60,.2,8):FVector(.2,60,8),TEXT("#14362b"))->SetHiddenInGame(true);
    }
    for (int I=0; I<110; ++I)
    {
        const FVector D=FRotator(0,R.FRandRange(0,360),0).Vector();
        FVector P=D*R.FRandRange(650,2600);
        const double H=R.FRandRange(.25,.9);
        Shape(Ball,P-FVector(0,0,6),{H*2,H*1.6,H},I%2?TEXT("#50753a"):TEXT("#637c39"),false);
        if (I%3==0) Shape(Ball,P+FVector(18,14,H*39),{.14,.14,.14},TEXT("#ffc95c"),false);
    }
    auto* Sky=NewObject<USkyAtmosphereComponent>(this);
    Sky->RegisterComponent();
    auto* Sun=NewObject<UDirectionalLightComponent>(this);
    Sun->SetMobility(EComponentMobility::Movable);
    Sun->SetWorldRotation(FRotator(-29,-42,0));
    Sun->SetLightColor(FLinearColor(1,.80f,.57f));
    Sun->SetIntensity(4.1f);
    Sun->SetAtmosphereSunLight(true);
    Sun->SetForwardShadingPriority(2);
    Sun->RegisterComponent();
    auto* Fill=NewObject<UDirectionalLightComponent>(this);
    Fill->SetMobility(EComponentMobility::Movable);
    Fill->SetWorldRotation(FRotator(-33,126,0));
    Fill->SetCastShadows(false);
    Fill->SetLightColor(FLinearColor(.84f,.91f,1));
    Fill->SetIntensity(2.25f);
    Fill->SetAtmosphereSunLight(false);
    Fill->RegisterComponent();
    auto* Fire=NewObject<UPointLightComponent>(this);
    Fire->SetMobility(EComponentMobility::Movable);
    Fire->SetWorldLocation(FVector(0,0,145));
    Fire->SetLightColor(FLinearColor(1,.28f,.045f));
    Fire->SetIntensity(3850);
    Fire->SetAttenuationRadius(830);
    Fire->RegisterComponent();
    Concert.Begin(*this);
    CAMP_LOG(Display,TEXT("Camp clearing ready"));
}
