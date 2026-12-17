#include "Camp.h"
#include "CampMovement.h"
#include "HAL/FileManager.h"
#include "Misc/Paths.h"
#include "Engine/NetDriver.h"
#include "CampRules.h"
#include "Animation/AnimSequence.h"
#include "Components/SkeletalMeshComponent.h"
#include "Engine/SkeletalMesh.h"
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

    static void Orbit(ACamper* Player)
    {
        auto* Arm = Player->FindComponentByClass<USpringArmComponent>();
        auto* PC = Cast<APlayerController>(Player->GetController());
        if (!Arm || !PC) return;
        const bool Inspect = Arm->TargetArmLength > 400;
        Arm->TargetArmLength = Inspect ? 276 : 435;
        Arm->TargetOffset.Z = Inspect ? 4 : 68;
        PC->SetControlRotation(FRotator(Inspect ? -4 : -13,Player->GetActorRotation().Yaw + (Inspect ? 158 : 0),0));
    }

    static void Tint(UStaticMeshComponent* Mesh, const TCHAR* Hex)
    {
        if (UMaterialInstanceDynamic* Material = Mesh->CreateDynamicMaterialInstance(0,LoadObject<UMaterialInterface>(nullptr,
                TEXT("/Engine/BasicShapes/BasicShapeMaterial.BasicShapeMaterial"))))
            Material->SetVectorParameterValue(TEXT("Color"), FLinearColor::FromSRGBColor(FColor::FromHex(Hex)));
    }
}

ACamper::ACamper(const FObjectInitializer& ObjectInitializer)
    : Super(ObjectInitializer.SetDefaultSubobjectClass<UCampMovement>(ACharacter::CharacterMovementComponentName))
{
    GetCapsuleComponent()->InitCapsuleSize(40,90);
    GetCharacterMovement()->MaxWalkSpeed = CampRules::WalkCm;
    GetCharacterMovement()->JumpZVelocity = CampRules::JumpCm;
    GetCharacterMovement()->GravityScale = static_cast<float>(CampRules::GravityCm/980.);
    GetCharacterMovement()->bOrientRotationToMovement = true;
    GetCharacterMovement()->RotationRate = FRotator(0,600,0);
    // UE blends remote visual offsets toward the latest server state. Collision and saves use the authoritative capsule.
    GetCharacterMovement()->NetworkSmoothingMode=ENetworkSmoothingMode::Exponential;
    GetCharacterMovement()->NetworkSimulatedSmoothLocationTime=.09f;
    GetCharacterMovement()->ListenServerNetworkSimulatedSmoothLocationTime=.08f;
    GetCharacterMovement()->NetworkMaxSmoothUpdateDistance=175.f;
    GetCharacterMovement()->NetworkNoSmoothUpdateDistance=300.f;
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
    Body = CreateDefaultSubobject<UStaticMeshComponent>(TEXT("Coat"));
    Body->SetupAttachment(GetMesh());
    Body->SetStaticMesh(Cylinder.Object);
    Body->SetCollisionEnabled(ECollisionEnabled::NoCollision);
    Body->SetRelativeLocation(FVector(0,0,-24));
    Body->SetRelativeScale3D(FVector(.72,.72,1.32));
    auto* Head = CreateDefaultSubobject<UStaticMeshComponent>(TEXT("Head"));
    Head->SetupAttachment(GetMesh());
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
}
void ACamper::SetSlot(int32 InSlot)
{
    check(HasAuthority());
    Slot = InSlot;
    OnRep_Slot();
    ForceNetUpdate();
}
void ACamper::OnRep_Slot()
{
    if (Slot >= 1 && Slot <= 8)
    {
        Camp::Tint(Body, CampRules::Colors[Slot-1]);
#if !UE_BUILD_SHIPPING
        PreviewOutfit(Slot);
#endif
        UE_LOG(LogTemp, Display, TEXT("Camp avatar slot=%d %s"), Slot, *GetActorLocation().ToString());
    }
}
void ACamper::PreviewOutfit(int32 Number)
{
#if !UE_BUILD_SHIPPING
    // This private costume preview is optional and never changes the replicated capsule.
    if (FParse::Param(FCommandLine::Get(),TEXT("CampOutfits")))
    {
        const FString Id = Number%2 ? TEXT("portrait07") : TEXT("village09");
        const FString Base = TEXT("/Game/Grove/")+Id+TEXT("/")+Id;
        USkeletalMesh* Model=LoadObject<USkeletalMesh>(nullptr,*Base);
        if (Model && Model==GetMesh()->GetSkeletalMeshAsset()) return;
        UAnimSequence* Clip=LoadObject<UAnimSequence>(nullptr,*(Base+TEXT("_Anim")));
        UMaterialInterface* Pigment=LoadObject<UMaterialInterface>(nullptr,TEXT("/Game/Grove/M_Pigment.M_Pigment"));
        if (Model && Clip && Pigment)
        {
            GetMesh()->SetSkeletalMeshAsset(Model);
            GetMesh()->SetRelativeLocationAndRotation(FVector(0,0,-90),FRotator(0,-90,0));
            // Remote proxies restore this transform during network smoothing.
            CacheInitialMeshOffset(GetMesh()->GetRelativeLocation(),GetMesh()->GetRelativeRotation());
            GetMesh()->SetCollisionEnabled(ECollisionEnabled::NoCollision);
            GetMesh()->SetMaterial(0,Pigment);
            GetMesh()->PlayAnimation(Clip,true);
            GetMesh()->SetPosition(0.1f,false);
            Body->SetVisibility(false);
            for (auto* Part:GetComponentsByTag(UStaticMeshComponent::StaticClass(),TEXT("PlaceholderHead")))
                CastChecked<UStaticMeshComponent>(Part)->SetVisibility(false);
            UE_LOG(LogTemp,Display,TEXT("Outfit preview loaded %s"),*Id);
        }
    }
#endif
}

void ACamper::UnPossessed()
{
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
            if (IsLocallyControlled()) Camp::Orbit(this);
        }),8.f,false);
        GetWorldTimerManager().SetTimer(Preview,FTimerDelegate::CreateWeakLambda(this,[this]() {
            if (IsLocallyControlled()) FScreenshotRequest::RequestScreenshot(TEXT("Outfit"),false,true);
        }),12.f,false);
        if (GetNetMode()==NM_Standalone)
        {
            FTimerHandle Change, Other;
            GetWorldTimerManager().SetTimer(Change,FTimerDelegate::CreateWeakLambda(this,[this]() {
                PreviewOutfit(2);
            }),13.f,false);
            GetWorldTimerManager().SetTimer(Other,FTimerDelegate::CreateWeakLambda(this,[this]() {
                FScreenshotRequest::RequestScreenshot(TEXT("Outfit"),false,true);
            }),18.f,false);
        }
    }
#endif
#if !UE_BUILD_SHIPPING
    int32 TestId=0;
    if (FParse::Value(FCommandLine::Get(),TEXT("CampTest="),TestId) && TestId>0)
    {
        FParse::Value(FCommandLine::Get(),TEXT("CampPeers="),Session.Expected);
        Session.bImpaired=FParse::Param(FCommandLine::Get(),TEXT("CampImpaired"));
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
            UE_LOG(LogTemp,Display,TEXT("CAMP_NOTICE owner=%d slot=%d state=%s peers=%d"),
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
        UE_LOG(LogTemp,Display,TEXT("CAMP_STATS owner=%d role=%s peers=%d slots=0x%02x fps=%.1f ping_ms=%.1f"),
            Slot,GetNetMode()==NM_Client?TEXT("guest"):(GetNetMode()==NM_Standalone?TEXT("solo"):TEXT("host")),
            Count,Present,Session.Frames/Duration,State?State->GetPingInMilliseconds():0.f);
        if (GetNetMode()==NM_Client)
        {
            if (auto* Driver=GetWorld()->GetNetDriver())
                CastChecked<UCampMovement>(GetCharacterMovement())->SampleLink(Slot,0,
                    Driver->ServerConnection,State?State->GetPingInMilliseconds():0.f);
        }
        else if (HasAuthority())
        {
            for (TActorIterator<ACamper> It(GetWorld()); It; ++It)
            {
                if (It->IsLocallyControlled() || !It->GetPlayerState()) continue;
                CastChecked<UCampMovement>(It->GetCharacterMovement())->SampleLink(Slot,It->Slot,
                    It->GetNetConnection(),It->GetPlayerState()->GetPingInMilliseconds());
            }
        }
        Session.Frames=0;
        Session.SampleStart=Now;
    }
}

void ACamper::Tick(float DeltaSeconds)
{
    Super::Tick(DeltaSeconds);
    TrackPeers();
    if (IsLocallyControlled())
    {
        BuildTick(DeltaSeconds);
        if (!Builder.Active) GatherTick(DeltaSeconds);
    }
    if (auto* PC=Cast<APlayerController>(GetController()); PC && PC->IsLocalController() && !PC->bShowMouseCursor && PC->WasInputKeyJustPressed(EKeys::V))
        Camp::Orbit(this);
    if (GetNetMode()==NM_Standalone && IsLocallyControlled() && GetMesh()->GetSkeletalMeshAsset())
        if (auto* PC=Cast<APlayerController>(GetController()); PC && PC->WasInputKeyJustPressed(EKeys::Tab))
            PreviewOutfit(GetMesh()->GetSkeletalMeshAsset()->GetName()==TEXT("portrait07") ? 2 : 1);
#if !UE_BUILD_SHIPPING
    if (Session.Expected && (FParse::Param(FCommandLine::Get(),TEXT("GatherProof")) ||
        FParse::Param(FCommandLine::Get(),TEXT("BuildProof")))) return;
    if (!IsLocallyControlled() || Session.Expected<2 || Session.Expected>8 || Slot==0 || Session.bChecked) return;
    uint32 Seen=0;
    ACamper* Second=nullptr;
    for (TActorIterator<ACamper> It(GetWorld()); It; ++It)
    {
        if (It->Slot>=1 && It->Slot<=Session.Expected) Seen|=1u<<(It->Slot-1);
        if (It->Slot==2) Second=*It;
    }
    if (Seen!=(1u<<Session.Expected)-1 || !Second) return;
    // The last pawn can replicate well before that guest has begun play.
    // Only the isolated latency test waits for the local launcher's start signal.
    if (Session.bImpaired && Session.Elapsed==0 && FParse::Param(FCommandLine::Get(),TEXT("CampBarrier")))
    {
        if (Session.StartSignal.IsEmpty())
        {
            int32 TestId=0;
            if (!FParse::Value(FCommandLine::Get(),TEXT("CampTest="),TestId) || TestId<=0) return;
            Session.StartSignal=FPaths::ProjectSavedDir()/TEXT("Tests")/FString::FromInt(TestId)/TEXT("route.start");
            UE_LOG(LogTemp,Display,TEXT("CAMP_READY owner=%d peers=%d"),Slot,Session.Expected);
        }
        if (!IFileManager::Get().FileExists(*Session.StartSignal)) return;
    }
    Session.Elapsed+=DeltaSeconds;
    const bool bReload=FParse::Param(FCommandLine::Get(),TEXT("CampReload"));
    const bool bExercise=Session.bImpaired && !bReload;
    const float T=Session.Elapsed;
    if (bExercise)
    {
        // The original radial path now runs into stone-07. Keep the same timed
        // sprint and distance checks on the unobstructed lane east of the fire.
        const FVector ReturnDirection(0,-1,0);
        const FVector Visual=Second->Body->GetComponentLocation();
        if (T>=2.f)
        {
            Session.PeakRadius=FMath::Max(Session.PeakRadius,Visual.Size2D());
            if (Session.Samples++) Session.MaxStep=FMath::Max(Session.MaxStep,
                FVector::Dist2D(Visual,Session.LastVisual));
            Session.LastVisual=Visual;
        }
        if (Slot==2)
        {
            CastChecked<UCampMovement>(GetCharacterMovement())->bSprint=
                (T>=3.5f && T<5.f) || (T>=7.f && T<8.5f);
            if (T>=3.f && T<5.f) AddMovementInput(ReturnDirection,-1);
            if (T>=7.f && T<9.75f) AddMovementInput(ReturnDirection);
        }
    }
    else if (Slot==2 && !bReload && T>=3.f && T<3.75f)
        AddMovementInput(FRotator(0,-69,0).Vector());
    if (T>=(bExercise?13.f:7.f))
    {
        const double Distance=Second->GetActorLocation().Size2D();
        if (Distance<350 && Distance>63 && FMath::Abs(Second->GetActorLocation().Z-92)<8)
        {
            if (bExercise)
                UE_LOG(LogTemp,Display,TEXT("CAMP_ROUTE owner=%d samples=%d max_step_cm=%.2f peak_radius_cm=%.1f"),
                    Slot,Session.Samples,Session.MaxStep,Session.PeakRadius);
            if (auto* Mode=GetWorld()->GetAuthGameMode<ACampMode>()) Mode->Save(TEXT("test"));
            UE_LOG(LogTemp,Display,TEXT("CAMP_PASS owner=%d peers=%d reload=%d second=%s"),Slot,Session.Expected,int(bReload),*Second->GetActorLocation().ToString());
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
            UE_LOG(LogTemp,Error,TEXT("CAMP_FAIL second=%s"),*Second->GetActorLocation().ToString());
            Session.bChecked=true;
        }
    }
#endif
}
void ACamper::SetupPlayerInputComponent(UInputComponent* Input)
{
    Super::SetupPlayerInputComponent(Input);
    if (!FParse::Param(FCommandLine::Get(),TEXT("GatherProof")))
    {
        Input->BindKey(EKeys::E,IE_Pressed,this,&ACamper::UseNearby);
        Input->BindKey(EKeys::B,IE_Pressed,this,&ACamper::BuildMenu);
        Input->BindKey(EKeys::LeftMouseButton,IE_Pressed,this,&ACamper::BuildClick);
    }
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
void ACamper::BeginRun() { CastChecked<UCampMovement>(GetCharacterMovement())->bSprint=true; }
void ACamper::EndRun() { CastChecked<UCampMovement>(GetCharacterMovement())->bSprint=false; }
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
            DrawRect(FLinearColor(.02f,.035f,.04f,.84f),Where.X-W/2-7,Where.Y-3,W+14,H+6);
            DrawText(Label,FLinearColor::FromSRGBColor(FColor::FromHex(CampRules::Colors[It->Slot-1])),Where.X-W/2,Where.Y,GEngine->GetSmallFont());
        }
    }
    if (GetNetMode()==NM_Standalone && FParse::Param(FCommandLine::Get(),TEXT("CampOutfits")))
    {
        DrawRect(FLinearColor(.02f,.035f,.04f,.83f),16,16,264,54);
        DrawText(TEXT("HAZELETT VILLAGE   /   CAMPFIRE"),FLinearColor(1,.77f,.42f),28,24);
        DrawText(TEXT("V  View    |    Tab  Outfit    |    Esc  Exit"),FLinearColor::White,28,45);
        return;
    }
    if (const ACamper* Local=Cast<ACamper>(PlayerOwner->GetPawn()))
    {
        if (auto* GS=GetWorld()->GetGameState<ACampState>()) DrawGather(*GS,*Local);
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
    Shape(Cube,{0,0,-60},{220,220,1.2},TEXT("#719450"));
    auto* Disc=LoadObject<UStaticMesh>(nullptr,TEXT("/Engine/BasicShapes/Cylinder.Cylinder"));
    Shape(Disc,{0,0,-2},{11.4,10.5,.05},TEXT("#ae8b5e"),false);
    Shape(Disc,{0,0,-1.4},{3.1,3.1,.05},TEXT("#584331"),false);
    FRandomStream R(7432);
    for (int I=0; I<12; ++I)
        Shape(Ball,FRotator(0,I*30,0).Vector()*91,{.42,.42,.42},TEXT("#796b5c"));
    for (int I=0; I<4; ++I)
    {
        FVector P=FRotator(0,I*90,0).Vector()*31;
        Shape(Cone,P+FVector(0,0,44),{.54,.57,.94},TEXT("#ff5514"),false);
    }
    Shape(Cone,{0,0,69},{.67,.67,1.4},TEXT("#ffbc33"),false);
    for (int I=0; I<4; ++I)
    {
        FVector D=FRotator(0,I*90,0).Vector();
        Shape(Cube,D*10990+FVector(0,0,400),I%2?FVector(220,.2,8):FVector(.2,220,8),TEXT("#14362b"))->SetHiddenInGame(true);
    }
    for (int I=0; I<110; ++I)
    {
        const FVector D=FRotator(0,R.FRandRange(0,360),0).Vector();
        FVector P=D*R.FRandRange(650,2600);
        const double H=R.FRandRange(.25,.9);
        Shape(Ball,P-FVector(0,0,6),{H*2,H*1.6,H},I%2?TEXT("#50753a"):TEXT("#637c39"),false);
        if (I%3==0) Shape(Ball,P+FVector(18,14,H*39),{.14,.14,.14},TEXT("#ffc95c"),false);
    }
    // The outer meadows are buildable now. Continue the view past their
    // collision edge without introducing new sockets, obstacles or save data.
    Shape(Cube,{0,0,-163},{580,580,3},TEXT("#668545"),false)->SetCastShadow(false);
    FRandomStream Hills(67313);
    for (int Side=0;Side<4;++Side)
    {
        const FVector D=FRotator(0,Side*90.,0).Vector();
        const FVector T(-D.Y,D.X,0);
        for (int I=-5;I<=5;++I)
        {
            const FVector Far=D*Hills.FRandRange(18300,21000)+T*(I*3850.);
            Shape(Ball,Far-FVector(0,0,700),{119,119,Hills.FRandRange(62,98)},
                I%2?TEXT("#698f89"):TEXT("#5c7d79"),false)->SetCastShadow(false);
            const FVector Near=D*Hills.FRandRange(14700,15600)+T*(I*2800.+600.);
            Shape(Ball,Near-FVector(0,0,450),{72,72,Hills.FRandRange(25,43)},
                I%2?TEXT("#658451"):TEXT("#6e924e"),false)->SetCastShadow(false);
        }
        for (int I=-14;I<=14;++I)
        {
            const double H=Hills.FRandRange(5,14);
            const FVector Tree=D*Hills.FRandRange(11400,12600)+T*(I*825.+Hills.FRandRange(-225,225));
            Shape(Cone,Tree+FVector(0,0,H*45),{H*.58,H*.58,H},
                I%3?TEXT("#295c43"):TEXT("#3a6747"),false)->SetCastShadow(false);
        }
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
    Refresh();
    RefreshCabins();
    UE_LOG(LogTemp,Display,TEXT("Camp clearing ready"));
}
