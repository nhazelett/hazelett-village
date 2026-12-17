#include "Camp.h"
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
        FParse::Value(FCommandLine::Get(),TEXT("CampPeers="),Expected);
#endif
}
void ACamper::Tick(float DeltaSeconds)
{
    Super::Tick(DeltaSeconds);
    if (auto* PC=Cast<APlayerController>(GetController()); PC && PC->IsLocalController() && PC->WasInputKeyJustPressed(EKeys::V))
        Camp::Orbit(this);
    if (GetNetMode()==NM_Standalone && IsLocallyControlled() && GetMesh()->GetSkeletalMeshAsset())
        if (auto* PC=Cast<APlayerController>(GetController()); PC && PC->WasInputKeyJustPressed(EKeys::Tab))
            PreviewOutfit(GetMesh()->GetSkeletalMeshAsset()->GetName()==TEXT("portrait07") ? 2 : 1);
#if !UE_BUILD_SHIPPING
    if (!IsLocallyControlled() || Expected<2 || Expected>8 || Slot==0 || bChecked) return;
    uint32 Seen=0;
    ACamper* Second=nullptr;
    for (TActorIterator<ACamper> It(GetWorld()); It; ++It)
    {
        if (It->Slot>=1 && It->Slot<=Expected) Seen|=1u<<(It->Slot-1);
        if (It->Slot==2) Second=*It;
    }
    if (Seen!=(1u<<Expected)-1 || !Second) return;
    Elapsed+=DeltaSeconds;
    const bool bReload=FParse::Param(FCommandLine::Get(),TEXT("CampReload"));
    if (Slot==2 && !bReload && Elapsed>=3.f && Elapsed<3.75f)
        AddMovementInput(FRotator(0,-69,0).Vector());
    if (Elapsed>=7.f)
    {
        const double Distance=Second->GetActorLocation().Size2D();
        if (Distance<350 && Distance>63 && FMath::Abs(Second->GetActorLocation().Z-92)<8)
        {
            if (auto* Mode=GetWorld()->GetAuthGameMode<ACampMode>()) Mode->Save(TEXT("test"));
            UE_LOG(LogTemp,Display,TEXT("CAMP_PASS owner=%d peers=%d reload=%d second=%s"),Slot,Expected,int(bReload),*Second->GetActorLocation().ToString());
            bChecked=true;
            if (FParse::Param(FCommandLine::Get(),TEXT("CampTimed")))
            {
                FTimerHandle Complete;
                GetWorldTimerManager().SetTimer(Complete, FTimerDelegate::CreateLambda([]() {
                    FPlatformMisc::RequestExit(false);
                }), HasAuthority() ? 12.f : 8.f, false);
            }
        }
        else if (Elapsed>15.f)
        {
            UE_LOG(LogTemp,Error,TEXT("CAMP_FAIL second=%s"),*Second->GetActorLocation().ToString());
            bChecked=true;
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
    Input->BindAction("Leave",IE_Pressed,this,&ACamper::Leave);
}
void ACamper::Forward(float V) { AddMovementInput(FRotator(0,GetControlRotation().Yaw,0).Vector(),V); }
void ACamper::Right(float V) { AddMovementInput(FRotator(0,GetControlRotation().Yaw+90,0).Vector(),V); }
void ACamper::BeginRun() { GetCharacterMovement()->MaxWalkSpeed=CampRules::SprintCm; ServerRun(true); }
void ACamper::EndRun() { GetCharacterMovement()->MaxWalkSpeed=CampRules::WalkCm; ServerRun(false); }
void ACamper::ServerRun_Implementation(bool bRun) { GetCharacterMovement()->MaxWalkSpeed=bRun ? CampRules::SprintCm : CampRules::WalkCm; }
void ACamper::Leave()
{
    if (auto* Mode=GetWorld()->GetAuthGameMode<ACampMode>()) Mode->Save(TEXT("quit"));
    if (auto* PC=Cast<APlayerController>(GetController())) PC->ConsoleCommand(TEXT("quit"));
}

void ACampHUD::DrawHUD()
{
    Super::DrawHUD();
    if (!Canvas || !PlayerOwner) return;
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
    DrawRect(FLinearColor(.02f,.035f,.04f,.83f),16,16,232,54);
    DrawText(TEXT("HAZELETT VILLAGE   /   CAMPFIRE"),FLinearColor(1,.77f,.42f),28,24);
    DrawText(FString::Printf(TEXT("%s    %d / 8   |   V view   |   Esc exit"),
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
    UE_LOG(LogTemp,Display,TEXT("Camp clearing ready"));
}
