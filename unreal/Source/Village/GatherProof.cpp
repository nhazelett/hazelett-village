#include "Camp.h"
#include "CampFitting.h"
#if !UE_BUILD_SHIPPING
#include "Engine/World.h"
#include "Components/SkeletalMeshComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/SkeletalMesh.h"
#include "EngineUtils.h"
#include "GameFramework/SpringArmComponent.h"
#include "HAL/FileManager.h"
#include "Misc/Paths.h"
#include "UnrealClient.h"
#include "AudioMixerBlueprintLibrary.h"
#include "GameFramework/PlayerController.h"

void ACamper::GatherProof(float Dt)
{
    int32 TestId=0;
    if (!Slot || !FParse::Value(FCommandLine::Get(),TEXT("CampTest="),TestId) || TestId<=0) return;
    auto* GS=GetWorld()->GetGameState<ACampState>();
    if (!GS || GS->Field.Sites.IsEmpty()) return;
    const FClearing& F=GS->Field;
    const int Tree=F.Find(TEXT("clearing-pine-east"));
    const int Rock=F.Find(TEXT("stone-02"));
    if (Tree<0 || Rock<0) return;
    const TCHAR* Targets[]={TEXT("clearing-pine-east"),TEXT("clearing-pine-east"),TEXT("stone-02"),TEXT("stone-02"),
        TEXT("stick-01"),TEXT("pebble-03"),TEXT("stick-02"),TEXT("pebble-04")};
    const FString Target=Targets[Slot-1];
    const bool Reload=FParse::Param(FCommandLine::Get(),TEXT("GatherReload"));
    const bool Film=FParse::Param(FCommandLine::Get(),TEXT("GatherFilm"));
    if (!ProofStep)
    {
        int Peers=0;
        for (TActorIterator<ACamper> It(GetWorld());It;++It) if (It->Slot) ++Peers;
        if (Peers!=Session.Expected) return;
        ProofStep=1;
        UE_LOG(LogTemp,Display,TEXT("GATHER_READY owner=%d count=%d sites=%d"),Slot,Peers,F.Sites.Num());
    }
    if (ProofStep==1)
    {
        const FString Start=FPaths::ProjectSavedDir()/TEXT("Tests")/FString::FromInt(TestId)/TEXT("gather.start");
        if (!IFileManager::Get().FileExists(*Start)) return;
        ProofStep=2;
        if (!Reload && !Film) ServerGather(TEXT("clearing-pine-west"));
    }
    ProofTime+=Dt;
    if (Film && Slot==1)
    {
        if (Implement && Implement->IsVisible() && GetMesh()->GetSkeletalMeshAsset() &&
            Implement->GetRelativeScale3D().X>.999 && StrokeAlpha>.99)
        {
            const auto& Bones=GetMesh()->GetSkeletalMeshAsset()->GetRefSkeleton().GetRefBonePose();
            const auto& Transforms=GetMesh()->GetComponentSpaceTransforms();
            auto Offset=[&](const TCHAR* Name,double Side)
            {
                const int Index=GetMesh()->GetBoneIndex(Name);
                if (Index<=0 || !Transforms.IsValidIndex(Index)) return -1.;
                const auto Local=(Bones[Index]*Bones[0]).InverseTransformPosition(CampFitting::ClosedPalm(CampWardrobe::IsPortrait(LookId),Side));
                const auto Point=Implement->GetRelativeTransform().InverseTransformPosition(Transforms[Index].TransformPosition(Local));
                return FMath::Sqrt(Point.Y*Point.Y+Point.Z*Point.Z);
            };
            if (StrokeTime>=.29 && StrokeTime<=.46)
            {
                const int SiteIndex=bAxe?Tree:Rock;
                const auto& Site=F.Sites[SiteIndex];
                const auto Patch=Site.Contact(SiteIndex,GetActorLocation());
                const auto Approach=(Site.Point-GetActorLocation()).GetSafeNormal2D();
                const FVector Face=Site.Point+FVector(0,0,Patch.Height)-Approach*Patch.Radius;
                const FVector Edge=bAxe?FVector(94.4,0,18.7):FVector(88.08,0,-33.87);
                const FVector Error=Implement->GetComponentTransform().TransformPosition(Edge)-Face;
                UE_LOG(LogTemp,Display,TEXT("GATHER_CONTACT look=%d axe=%d bank=%d at=%.3f target=%.2f range_cm=%.2f forward_cm=%.2f up_cm=%.2f lateral_cm=%.2f"),
                    LookId,int(bAxe),StrokeBank,StrokeTime,Patch.Height,FVector::Dist2D(Site.Point,GetActorLocation())-Patch.Stance,
                    FVector::DotProduct(Approach,Error),Error.Z,FVector::CrossProduct(Approach,Error).Z);
            }
            UE_LOG(LogTemp,Display,TEXT("GATHER_GRIP look=%d axe=%d at=%.3f left_cm=%.3f right_cm=%.3f flex=%.2f"),
                LookId,int(bAxe),StrokeTime,Offset(TEXT("HandL"),1),Offset(TEXT("HandR"),-1),GetMesh()->GetMorphTarget(TEXT("CraftGrip")));
        }
        if (auto* Arm=FindComponentByClass<USpringArmComponent>())
        {
            const float Wind=FMath::SmoothStep(3.55f,5.01f,ProofTime)-FMath::SmoothStep(5.09f,6.48f,ProofTime);
            Arm->TargetArmLength=409+302*Wind;
            Arm->TargetOffset.Z=42+76*Wind;
            Arm->TargetOffset.X=82-167*FMath::SmoothStep(4.5f,6.25f,ProofTime);
        }
        GetController()->SetControlRotation(FRotator(-6.,-81.-FMath::Min(ProofTime,10.f)*1.75,0));
        if (ProofStep==3 && ProofTime>5.4f)
        {
            GatherPress();
            ProofStep=4;
        }
        FString Dir;
        if (FParse::Value(FCommandLine::Get(),TEXT("GatherFilmDir="),Dir) && ProofTime>.35f &&
            ProofTime>=.35f+FilmFrame/30.f && FilmFrame<300 && !FScreenshotRequest::IsScreenshotRequested())
        {
            if (FilmFrame==0 && GetWorld()->AllowAudioPlayback())
                UAudioMixerBlueprintLibrary::StartRecordingOutput(this,11.f);
            FScreenshotRequest::RequestScreenshot(Dir/FString::Printf(TEXT("%06d.png"),FilmFrame),true,false);
            ++FilmFrame;
        }
        else if (FilmFrame==300)
        {
            if (GetWorld()->AllowAudioPlayback())
                UAudioMixerBlueprintLibrary::StopRecordingOutputToAnyPath(this,EAudioRecordingExportType::WavFile,
                    TEXT("Harvest"),FPaths::ProjectSavedDir()/TEXT("Tests")/FString::FromInt(TestId));
            ++FilmFrame;
            UE_LOG(LogTemp,Display,TEXT("GATHER_FRAMES requested"));
        }
    }
    if (!Reload && ProofStep==2 && ProofTime>.7 && FParse::Param(FCommandLine::Get(),TEXT("GatherOnce")))
    {
        if (Slot==1 || Slot==3) ServerGather(Target);
        ProofStep=4;
    }
    if (!Reload && ProofStep==2 && ProofTime>(Film?1.5:.7))
    {
        const int I=F.Nearest(GetActorLocation());
        if (I>=0) UE_LOG(LogTemp,Display,TEXT("GATHER_FOCUS owner=%d id=%s"),Slot,*F.Sites[I].Id);
        GatherPress();
        if (!Film && Slot==2)
        {
            GatherPress();
            check(Locked.IsEmpty());
            GatherPress();
        }
        ProofStep=3;
    }
    if (!Reload && ProofStep==3 && !Film && ProofTime>.81)
    {
        if (Slot<=4) ServerGather(Target);
        ProofStep=4;
    }
    if (!Session.bChecked && ProofTime>(Reload?.6:3.9))
    {
        Session.bChecked=true;
        UE_LOG(LogTemp,Display,TEXT("GATHER_SYNC owner=%d wood=%d stone=%d pine=%d rock=%d"),
            Slot,F.Wood,F.Stone,F.Sites[Tree].Damage,F.Sites[Rock].Damage);
    }
    if (Reload && ProofStep==2 && F.Sites[Tree].Damage==0 && F.Sites[Rock].Damage==0)
    {
        UE_LOG(LogTemp,Display,TEXT("GATHER_GROWN owner=%d wood=%d stone=%d"),Slot,F.Wood,F.Stone);
        ProofStep=3;
    }
}
#endif
