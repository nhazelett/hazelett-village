#include "Camp.h"
#include "CampScenery.h"
#include "CampJournal.h"
#include "Camera/CameraActor.h"
#include "Camera/CameraComponent.h"
#include "Camera/PlayerCameraManager.h"
#include "Components/AudioComponent.h"
#include "Components/PointLightComponent.h"
#include "Components/PoseableMeshComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "GameFramework/PlayerController.h"
#include "Sound/SoundWave.h"
#include "Materials/MaterialInstanceDynamic.h"

namespace
{
double Progress(double T,double A,double B)
{
    return FMath::SmoothStep(A,B,T);
}

void PlayBaxter(FCampDogView& Dog,double T,float Dt,bool Cut)
{
    using namespace CampDog;
    // He pushes off the front step and lands just inside the road.
    const double U=FMath::Clamp((T-59.82)/.65,0.,1.);
    const double Height=104.*(1.-U)+.5*980.*.65*.65*U*(1.-U);
    Frame P={-20.-153.*U,717.-97.*U,-147.6,FMath::Max(0.,T-58.82),Leap};
    if (T<58.82) P={-20.,717.,-147.6,FMath::Max(T-51.,0.),Idle};
    else if (T>61.24)
    {
        const double A=Progress(T,61.25,61.79);
        const double S=FMath::Clamp(T-61.59,0.,4.85);
        const double D=S<.36 ? S*S/.72 : (S>4.49 ? 4.49-FMath::Square(4.85-S)/.72 : S-.18);
        const double V=D/4.49;
        const double X=-173.-64.*FMath::Sin(V*PI)+43.*V;
        const double Y=620.-491.*V;
        const double Yaw=FMath::RadiansToDegrees(FMath::Atan2(-491.,43.-64.*PI*FMath::Cos(V*PI)));
        P={X,Y,FMath::Lerp(-147.6,Yaw,A),518.*V/Stride,Walk};
        if (T>66.36)
        {
            const double Look=Progress(T,67.24,68.2)-Progress(T,70.66,71.61);
            const double Face=FMath::Lerp(Yaw,-107.,Progress(T,66.36,67.07))+91.*Look;
            P={X,Y,Face,T-66.36,Wag};
            if (T>71.8) P={X,Y,-107.,T-71.8,Sit};
        }
    }
    Dog.Pose(P,Dt,Height,Cut);
}
}

bool FCampChapter::Begin(ACampState& State)
{
    using namespace CampScenery;
    if (!State.Concert.Players[0].Body || !State.Concert.Players[1].Body || !State.Baxter ||
        !Stage.Read(TEXT("Stage")) || (!Clem.Read(TEXT("ClemEntrance")) && !Clem.Read(TEXT("ClemIntro"))) || !Bramble.Read(TEXT("BrambleIntro")) ||
        !Walking.Read(TEXT("OxWalk")) || Stage.Length()<FCampOpening::Length ||
        Clem.Length()<FCampOpening::Length || Bramble.Length()<FCampOpening::Length ||
        !HasSubjects(State.Story.Campaign())) return false;
    for (const auto* Name:{TEXT("Cart"),TEXT("Harness"),TEXT("Ox"),TEXT("Intervals"),TEXT("Clem"),
        TEXT("Hale"),TEXT("Book"),TEXT("Expression"),TEXT("Speech")})
        if (Stage.Find(Name)<0) return false;
    if (!Cart.Make(State,TEXT("Wagon"),FVector::ZeroVector,0) ||
        !Mayor.Make(State,TEXT("Barnaby"),FVector::ZeroVector,0) ||
        !Ox.Make(State,TEXT("Ox"),FVector::ZeroVector,0))
    {
        Props(false);
        return false;
    }
    auto Add=[&](const TCHAR* KeyName,FVector P=FVector::ZeroVector,double Facing=90.,double Size=1.)
    {
        auto* M=Piece(State,KeyName,FTransform(FRotator(0,Facing-90.,0),P,FVector(Size)));
        Set.Add(M);
        return M;
    };
    Harness=Add(TEXT("Harness"));
    if (Model(TEXT("OpenWagon")) && Model(TEXT("TiedBack")))
    {
        OpenCart=Add(TEXT("OpenWagon"));
        DayHarness=Add(TEXT("TiedBack"));
    }
    // The original take still supplies the writing hand's movement.
    if (Stage.Find(TEXT("Turnip"))>=0 && Model(TEXT("LedgerPen")))
        Pen=Add(TEXT("LedgerPen"));
    Book=Add(TEXT("TownBook"));
    if (!State.Story.Campaign())
    {
        Add(TEXT("home_townsfolk_log"),{-945,-248,-3},25,1.31);
        Add(TEXT("Picket"),{-632,-592,-1},177,.77);
        Add(TEXT("garden_bed"),{-518,-47,-2},6,1.4);
        Add(TEXT("VegRows"),{-518,-47,40},6,1.31);
    }
    Add(TEXT("burlap_sacks"),{-608,-331,0},-16,.94);
    Add(TEXT("BasketTop"),{-610,-330,49},21);
    auto Light=[&](FVector P,FLinearColor Hue,float Intensity,float Reach)
    {
        auto* L=NewObject<UPointLightComponent>(&State);
        L->SetMobility(EComponentMobility::Movable);
        L->SetCastShadows(false);
        L->SetWorldLocation(P);
        L->SetLightColor(Hue);
        L->SetAttenuationRadius(Reach);
        L->SetIntensity(Intensity);
        L->RegisterComponent();
        Lights.Add(L);
        return L;
    };
    Key=Light({0,0,300},{1,.621f,.282f},3200,488);
    Glow=Light({0,0,300},{1,.53f,.21f},1840,390);
    Light({-514,-211,221},{1,.41f,.098f},3700,482);
    if (State.GetWorld()->AllowAudioPlayback())
    {
        if (auto* Wave=CampScenery::Sound(TEXT("Homecoming")))
        {
            Road=NewObject<UAudioComponent>(&State);
            Road->bAutoActivate=false;
            Road->bAllowSpatialization=false;
            Road->SetSound(Wave);
            Road->RegisterComponent();
        }
    }
    Camera=State.GetWorld()->SpawnActor<ACameraActor>();
    Props(false);
    if (!Camera) return false;
    auto* Lens=Camera->GetCameraComponent();
    Lens->bConstrainAspectRatio=false;
    Lens->PostProcessSettings.bOverride_MotionBlurAmount=true;
    Lens->PostProcessSettings.MotionBlurAmount=.114f;
    Lens->PostProcessSettings.bOverride_VignetteIntensity=true;
    Lens->PostProcessSettings.VignetteIntensity=.31f;
    CAMP_LOG(Display,TEXT("OPENING ready duration=%.1f sound=%d"),Stage.Length(),int(Road!=nullptr));
    return true;
}

void FCampChapter::Props(bool Visible)
{
    for (auto* M:{Cart.Body,Mayor.Body,Ox.Body}) if (M) M->SetVisibility(Visible);
    for (auto* M:Set) M->SetVisibility(Visible);
    for (auto* L:Lights) L->SetVisibility(Visible);
}

void FCampChapter::Actors(ACampState& State,double T,float Dt,bool Cut)
{
    auto Pose=[&](const TCHAR* Role){ return Stage.At(Stage.Find(Role),T); };
    // The morning wagon has a lowered step and the pennants tied above
    // the doorway. Switch sets behind the overnight fade, including on seek.
    const bool Parked=OpenCart && DayHarness && T>=50.91;
    if (OpenCart && DayHarness)
    {
        OpenCart->SetVisibility(Parked);
        DayHarness->SetVisibility(Parked);
        OpenCart->SetWorldTransform(Pose(TEXT("Cart")));
        DayHarness->SetWorldTransform(Pose(TEXT("Harness")));
        Cart.Body->SetVisibility(!Parked);
        Harness->SetVisibility(!Parked);
    }
    Cart.Body->SetWorldTransform(Pose(TEXT("Cart")));
    Cart.Take.Apply(*Cart.Body,T);
    Harness->SetWorldTransform(Pose(TEXT("Harness")));
    FTransform Steer=Pose(TEXT("Ox"));
    Steer.SetScale3D(FVector(1.91/1.63));
    Ox.Body->SetWorldTransform(Steer);
    const FVector Clock=Pose(TEXT("Intervals")).GetLocation()*.01;
    if (T<9.) Walking.Apply(*Ox.Body,FMath::Frac(Clock.Y));
    else Ox.Take.Apply(*Ox.Body,FMath::Fmod(T-9.,Ox.Take.Length()));
    auto& Players=State.Concert.Players;
    State.Concert.Update(State,Dt,T);
    // Clear the front lantern and the harness before landing on the road.
    auto Entrance=Pose(TEXT("Clem"));
    const double Hop=Progress(T,9.74,10.24)*(1.-Progress(T,10.42,10.83));
    Entrance.AddToTranslation(FVector(0,-41.*Hop,16.*Hop));
    Players[0].Body->SetWorldTransform(Entrance);
    Clem.Apply(*Players[0].Body,T);
    Bramble.Apply(*Players[1].Body,T);
    if (T<25.68) State.Concert.Listen(1,T);
    else if (T>=CampOpening::Dawn)
        for (int32 I=0;I<2;++I) State.Concert.Listen(I,T);
    const double Step=Parked ? 29.*Progress(T,54.08,54.5)*(1.-Progress(T,55.25,55.94)) : 0.;
    auto Rise=Pose(TEXT("Hale"));
    Rise.AddToTranslation(FVector(0,0,Step));
    Mayor.Body->SetWorldTransform(Rise);
    Mayor.Take.Apply(*Mayor.Body,T);
    const float Speaking=Dialogue(State,T);
    if (auto* Eyes=Cast<UMaterialInstanceDynamic>(Mayor.Body->GetMaterial(0)))
    {
        const auto Face=Pose(TEXT("Expression")).GetLocation()*.01;
        Eyes->SetVectorParameterValue(TEXT("Expression"),FLinearColor(Face.X,Face.Y,Face.Z));
        Eyes->SetScalarParameterValue(TEXT("Speaking"),Speaking<0 ? Pose(TEXT("Speech")).GetLocation().X*.01 : Speaking);
    }
    const bool Writing=T>=92.17 && T<98.1;
    if (Pen) Pen->SetVisibility(Writing);
    Book->SetVisibility(Writing);
    if (Writing)
    {
        if (Pen) Pen->SetWorldTransform(Pose(TEXT("Turnip")));
        Book->SetWorldTransform(Pose(TEXT("Book")));
    }
    const bool DogHere=T>=51.;
    if (DogHere) PlayBaxter(*State.Baxter,T,Dt,Cut);
    State.Baxter->Model.Body->SetVisibility(DogHere);
    const float Dark=1.-Progress(T,48.87,51.46);
    State.SetNight(Dark);
    const FVector C=Players[0].Body->GetComponentLocation();
    const FVector H=Mayor.Body->GetComponentLocation();
    Glow->SetWorldLocation(Cart.Body->GetComponentLocation()+FVector(151,-27,200));
    Glow->SetIntensity(2570.*Dark);
    Key->SetWorldLocation((T<49 ? C : H)+FVector(46,-151,226));
    Key->SetIntensity(T<29. ? 2920. : (T<50. ? 1302. : 268.));
}

void FCampChapter::Sound(ACampState& State,double T)
{
    if (!Road || (T<=0. && Started<0)) return;
    const double Now=FParse::Param(FCommandLine::Get(),TEXT("DeterministicAudio"))
        ? State.GetWorld()->GetTimeSeconds() : FPlatformTime::Seconds();
    if (Started<0 || (Now-Started>1. && FMath::Abs(T-SoundAt-Now+Started)>.17))
    {
        Road->Play(float(T));
        Started=Now;
        SoundAt=T;
    }
}

void FCampChapter::Show(ACampState& State,APlayerController& PC,double At,float Dt)
{
    // A joining client's ClientRestart can clear both locks after the first
    // film frame. Restore only missing locks so F8 and the menu can come and go
    // without leaving an extra lock behind when the player skips.
    if (!Watching || !PC.IsMoveInputIgnored()) PC.SetIgnoreMoveInput(true);
    if (!Watching || !PC.IsLookInputIgnored()) PC.SetIgnoreLookInput(true);
    if (!Watching)
    {
        FormerView=PC.GetViewTarget();
        PC.SetViewTarget(Camera);
        Props(true);
        // A resumed film or late join can arrive before the street has had
        // its first ordinary gameplay frame. Build the saved lots for them too.
        if (State.Story.Campaign()) State.StoryScene.Refresh(State);
        State.StoryScene.OpeningDays.HideCast(true);
        auto& Smithy=State.StoryScene.Smithy;
        if (Smithy.Tobin.Body) Smithy.Tobin.Body->SetVisibility(false);
        if (Smithy.Bass) Smithy.Bass->SetVisibility(false);
        if (Smithy.Tobin.Voice) Smithy.Tobin.Voice->Stop();
        Smithy.Playing=false;
        Watching=true;
    }
    // This is local to the viewing camera. Guests who skip keep playing together.
    for (TActorIterator<ACamper> It(State.GetWorld());It;++It)
    {
        if (PC.HiddenActors.Contains(*It)) continue;
        PC.HiddenActors.Add(*It);
        Hidden.Add(*It);
    }
    Time=At;
    Actors(State,At,Dt,LastTime<0 || FMath::Abs(At-LastTime)>.3);
    Frame(State,PC,At);
    Sound(State,At);
    LastTime=At;
}

void FCampChapter::End(ACampState& State,APlayerController& PC)
{
    if (Road) Road->Stop();
    LastTime=Started=-1;
    Shot=INDEX_NONE;
    Props(false);
    State.SetNight(0);
    Dialogue(State,-1.);
    State.Concert.ReturnToFire();
    State.StoryScene.OpeningDays.HideCast(false);
    if (auto* Smith=State.StoryScene.Smithy.Tobin.Body) Smith->SetVisibility(true);
    for (auto A:Hidden) if (A.IsValid()) PC.HiddenActors.Remove(A.Get());
    Hidden.Reset();
    PC.SetIgnoreMoveInput(false);
    PC.SetIgnoreLookInput(false);
    PC.SetViewTarget(FormerView.IsValid()?FormerView.Get():PC.GetPawn());
    if (auto* Manager=PC.PlayerCameraManager.Get())
    {
        Manager->SetGameCameraCutThisFrame();
        // Carry the last shot's fade over the cut to the player's own camera.
        const float Black=FMath::SmoothStep(126.8,128.86,Time);
        if (Black>0.f) Manager->StartCameraFade(Black,0.f,.55f,FLinearColor::Black,false,false);
    }
    Watching=false;
}
