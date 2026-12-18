#include "Camp.h"
#if !UE_BUILD_SHIPPING

#include "CampWardrobe.h"
#include "Camera/CameraComponent.h"
#include "Components/DirectionalLightComponent.h"
#include "Components/PointLightComponent.h"
#include "Components/SkeletalMeshComponent.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "GameFramework/GameStateBase.h"
#include "GameFramework/PlayerController.h"
#include "GameFramework/SpringArmComponent.h"
#include "RHIStats.h"
#include "UnrealClient.h"

// Keep the cameras and pose timing identical. These changes only live in the
// standalone inspection world. Never change the lighting of a hosted game.
void ACamper::ReviewLighting(int32 Set)
{
    auto* State=GetWorld()->GetGameState();
    if (!State || Set<1 || Set>3) return;
    const bool Dusk=Set==2;
    const bool Warm=Set==3;
    TInlineComponentArray<UDirectionalLightComponent*> Lights(State);
    for (auto* Light:Lights)
    {
        if (Light->CastShadows)
        {
            Light->SetWorldRotation(Dusk ? FRotator(-11,143,0) : FRotator(-36,144,0));
            Light->SetLightColor(Dusk ? FLinearColor(1,.46f,.23f) :
                Warm ? FLinearColor(1,.67f,.41f) : FLinearColor(1,.98f,.95f));
            Light->SetIntensity(Dusk ? 1.8f : Warm ? 2.4f : 4.1f);
        }
        else
        {
            Light->SetWorldRotation(FRotator(-28,-32,0));
            Light->SetLightColor(Dusk ? FLinearColor(.39f,.53f,1) : FLinearColor(.87f,.93f,1));
            Light->SetIntensity(Dusk ? 1.23f : Warm ? 1.06f : 2.25f);
        }
    }
    TInlineComponentArray<UPointLightComponent*> Fire(State);
    for (auto* Light:Fire) Light->SetIntensity(Warm ? 8800.f : Dusk ? 4300.f : 0.f);
}

// Run on each actual owner only after all expected peers are present. Wait for
// host confirmation before continuing so a slow load cannot skip a change.
void ACamper::ExerciseWardrobe()
{
    const double Now=FPlatformTime::Seconds();
    if (RelayStep==0 && Session.Elapsed<1.f) return;
    if (RelayStep>0 && (LookId!=RelayExpected || (FApp::CanEverRender() && PendingOutfit)))
    {
        if (Now-RelayTime>8.)
        {
            UE_LOG(LogTemp,Error,TEXT("CAMP_FAIL wardrobe owner=%d expected=%u actual=%u"),Slot,RelayExpected,LookId);
            Session.bChecked=true;
        }
        return;
    }
    if (RelayStep==CampWardrobe::LastFitting)
    {
        if (Now-RelayTime<1.4) return;
        UE_LOG(LogTemp,Display,TEXT("FIT_RELAY owner=%d changes=%d final=%u"),Slot,RelayStep,LookId);
        Session.bChecked=true;
        return;
    }
    if (Now-RelayTime<.54) return;
    if (FApp::CanEverRender() && FParse::Param(FCommandLine::Get(),TEXT("FitRelayLens")))
    {
        if (RelayStep==0 || RelayStep==12) InspectFit();
        const bool Expect=RelayStep<12;
        if (!FitLight || FitLight->IsVisible()!=Expect || (FitView!=0)!=Expect)
        {
            UE_LOG(LogTemp,Error,TEXT("CAMP_FAIL wardrobe light owner=%d step=%d"),Slot,RelayStep);
            Session.bChecked=true;
            return;
        }
        for (TActorIterator<ACamper> It(GetWorld()); It; ++It)
        {
            if (*It!=this && It->FitLight && It->FitLight->IsVisible())
            {
                UE_LOG(LogTemp,Error,TEXT("CAMP_FAIL remote fitting light"));
                Session.bChecked=true;
                return;
            }
        }
        if (RelayStep==12) UE_LOG(LogTemp,Display,TEXT("FIT_LENS owner=%d restored"),Slot);
    }
    RelayTime=Now;
    RelayExpected=uint8(1+(2*Slot+RelayStep)%CampWardrobe::LastFitting);
    ++RelayStep;
    ServerWear(RelayExpected);
}

// Real mesh components in a fixed arrangement of one or eight stationary
// figures. The seven preview pawns have no controller or player record.
// Capture a screenshot after the measured frames, outside the time sample.
void ACamper::ReviewBudget(int32 Step,int32 Count,const FString& Run)
{
    constexpr int32 Warmup=45;
    constexpr int32 Samples=120;
    constexpr int32 Length=Warmup+Samples+5;
    const int32 Scene=Step/Length;
    const int32 K=Step%Length;
    if (Scene>=18)
    {
        UE_LOG(LogTemp,Display,TEXT("FIT_REVIEW complete"));
        ReviewFrame=-1;
        return;
    }
    if (K==1)
    {
        const int32 Group=Scene%3;
        static constexpr int32 Pairs[]={2,3,4,5,6,7,9,10};
        int32 Dressed=0;
        for (TActorIterator<ACamper> It(GetWorld()); It; ++It)
        {
            if (It->Slot<1 || It->Slot>Count) continue;
            if (It->PendingOutfit) { --ReviewFrame; return; }
            const uint8 Choice=CampWardrobe::ForPair(CampWardrobe::Default(It->Slot),
                Group==0 ? 1 : Group==1 ? 8 : Pairs[It->Slot-1]);
            if (It->LookId==Choice && It->Wearing==Choice && It->GetMesh()->IsVisible() &&
                It->Legwear->IsVisible()==(Group==2)) ++Dressed;
        }
        if (Dressed!=Count)
        {
            UE_LOG(LogTemp,Error,TEXT("CAMP_FAIL incomplete inspection group %d of %d"),Dressed,Count);
            ReviewFrame=-1;
            return;
        }
    }
    if (K==0)
    {
        const FVector Origin(0,580,92.15);
        if (Step==0)
        {
            FitView=0;
            FrameFit();
            SetActorLocationAndRotation(Origin,FRotator::ZeroRotator,false,nullptr,ETeleportType::TeleportPhysics);
            const FVector2D Places[]={{0,0},{0,-112},{0,112},{-139,-216},{-139,216},
                {-212,-66},{-212,66},{-366,0}};
            for (int32 N=1; N<Count; ++N)
            {
                const FVector Where=Origin+FVector(Places[N].X,Places[N].Y,0);
                auto* Figure=GetWorld()->SpawnActor<ACamper>(Where,FRotator::ZeroRotator);
                if (!Figure)
                {
                    UE_LOG(LogTemp,Error,TEXT("CAMP_FAIL preview spawn"));
                    ReviewFrame=-1;
                    return;
                }
                Figure->ReviewFrame=-1;
                Figure->SetReplicates(false);
                Figure->SetSlot(N+1,CampWardrobe::Default(N+1));
            }
        }
        const int32 Group=Scene%3;
        static constexpr int32 Pairs[]={2,3,4,5,6,7,9,10};
        for (TActorIterator<ACamper> It(GetWorld()); It; ++It)
        {
            if (It->Slot<1 || It->Slot>Count) continue;
            const uint8 BodyId=CampWardrobe::Default(It->Slot);
            const uint8 Choice=CampWardrobe::ForPair(BodyId,Group==0 ? 1 : Group==1 ? 8 : Pairs[It->Slot-1]);
            if (It->LookId!=Choice)
            {
                if (*It==this) ServerWear(Choice);
                else It->SetSlot(It->Slot,Choice);
            }
        }
        auto* Arm=FindComponentByClass<USpringArmComponent>();
        auto* Camera=FindComponentByClass<UCameraComponent>();
        if (!Arm || !Camera)
        {
            UE_LOG(LogTemp,Error,TEXT("CAMP_FAIL missing review camera"));
            ReviewFrame=-1;
            return;
        }
        const int32 Distance=(Scene/3)%3;
        const float Metres[]={3.10f,4.35f,11.75f};
        Arm->bDoCollisionTest=false;
        Arm->TargetArmLength=100.f*Metres[Distance];
        Arm->TargetOffset.Z=0;
        Camera->SetFieldOfView(74);
        GetController()->SetControlRotation(FRotator(-10,180,0));
        ReviewLighting(1+Scene/9);
        ReviewTimes.Reset(Samples);
        ReviewDraws=ReviewPrimitives=0;
    }
    if (K==Warmup) ReviewTime=FPlatformTime::Seconds();
    if (K>Warmup && K<=Warmup+Samples)
    {
        const double Now=FPlatformTime::Seconds();
        ReviewTimes.Add(float(1000*(Now-ReviewTime)));
        ReviewTime=Now;
        ReviewDraws+=GNumDrawCallsRHI[0];
        ReviewPrimitives+=GNumPrimitivesDrawnRHI[0];
        if (K==Warmup+Samples)
        {
            ReviewTimes.Sort();
            UE_LOG(LogTemp,Display,TEXT("FIT_LEVEL actor=%d scene=%d look=%d upper=%d lower=%d"),
                Slot,Scene,int32(LookId),GetMesh()->GetPredictedLODLevel(),
                Legwear->IsVisible() ? Legwear->GetPredictedLODLevel() : -1);
            UE_LOG(LogTemp,Display,TEXT("FIT_BUDGET actors=%d scene=%d samples=%d median_ms=%.3f p95_ms=%.3f draws=%lld primitives=%lld"),
                Count,Scene,Samples,ReviewTimes[Samples/2],ReviewTimes[Samples*95/100-1],
                ReviewDraws/Samples,ReviewPrimitives/Samples);
            FScreenshotRequest::RequestScreenshot(FString::Printf(TEXT("Fit_%s_%06d"),*Run,Scene),false,false);
        }
    }
}
#endif
