#include "Camp.h"
#if !UE_BUILD_SHIPPING
#include "TrailRules.h"
#include "CampFitting.h"
#include "CampWardrobe.h"
#include "SwordGrip.h"
#include "SwordFeedback.h"
#include "AudioMixerBlueprintLibrary.h"
#include "AudioMixerDevice.h"
#include "AudioMixerPlatformNonRealtime.h"
#include "Camera/CameraActor.h"
#include "Camera/CameraComponent.h"
#include "Components/SkeletalMeshComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/GameViewportClient.h"
#include "Engine/SkeletalMesh.h"
#include "Engine/StaticMesh.h"
#include "Engine/World.h"
#include "GameFramework/PlayerController.h"
#include "GameFramework/SpringArmComponent.h"
#include "HAL/FileManager.h"
#include "ImageCore.h"
#include "ImageUtils.h"
#include "Misc/Paths.h"
#include "UnrealClient.h"

void TrackSwordLight(int32 Frame,const FBladeWake* Trail,const FBladeSparks* Effects);

// Player inputs at 60 Hz. This is only entered by a Development test host.
// The camera can move independently, but cannot set a pose, a hit or an outcome.
struct FSwordStudy
{
    TWeakObjectPtr<ACameraActor> Camera;
    FString Folder;
    FDelegateHandle Capture,AfterActors;
    int32 Frame=-120,Finished=-1,Stop=733,Last=-1,Detail=0;
    int32 Answer=-1;
    double Warned=-1.,Due=-1.;
    FVector Follow=FVector::ZeroVector;
    bool Trace=false,Steady=false;
};

namespace
{
void StudyRig(USkeletalMeshComponent& Model)
{
    const auto& Ref=Model.GetSkeletalMeshAsset()->GetRefSkeleton();
    const auto& Bind=Ref.GetRefBonePose();
    for (int32 I=0;I<Bind.Num();++I)
    {
        if (Ref.GetBoneName(I).ToString().StartsWith(TEXT("Drape")) && I>60) continue;
        if (I && Ref.GetParentIndex(I)!=0) continue;
        FTransform At=I?Bind[I]*Bind[0]:Bind[0];
        UE_LOG(LogTemp,Display,TEXT("SWORD_RIG %s %s live=%s"),*Ref.GetBoneName(I).ToString(),
            *At.GetLocation().ToString(),*Model.GetSocketTransform(Ref.GetBoneName(I),RTS_Component).GetLocation().ToString());
    }
}

void TrackBody(ACamper& Hero,UStaticMeshComponent& Edge,UStaticMeshComponent& Guard,int32 Frame,double Now)
{
    const auto* Skin=Hero.GetMesh();
    FString Trace;
    auto Add=[&](FVector V){ Trace+=FString::Printf(TEXT(" %.2f %.2f %.2f"),V.X,V.Y,V.Z); };
    Add(Hero.GetActorLocation());
    static const FName Keys[]={TEXT("Hips"),TEXT("Chest"),TEXT("Head"),TEXT("UpperArmR"),TEXT("ForeArmR"),TEXT("HandR"),
        TEXT("UpperArmL"),TEXT("ForeArmL"),TEXT("HandL"),TEXT("ThighR"),TEXT("ShinR"),TEXT("FootR"),TEXT("ToeR"),
        TEXT("ThighL"),TEXT("ShinL"),TEXT("FootL"),TEXT("ToeL")};
    for (auto Key:Keys) Add(Skin->GetSocketTransform(Key,RTS_Component).GetLocation());
    const auto MetalPose=Edge.GetComponentTransform().GetRelativeTransform(Skin->GetComponentTransform());
    Add(MetalPose.GetLocation());
    Add(MetalPose.TransformPosition({0,0,81.45}));
    Add(Guard.GetRelativeLocation());
    Add(Guard.GetRelativeTransform().GetUnitAxis(EAxis::Y));
    // Measure the rendered socket independently of the aim goals. Include
    // the underside of the rim and pommel as well as the blade tip.
    const auto& Ref=Skin->GetSkeletalMeshAsset()->GetRefSkeleton();
    const auto& Bind=Ref.GetRefBonePose();
    const bool Portrait=CampWardrobe::IsPortrait(Hero.LookId);
    // Vertical components of the evaluated skin transforms. The review
    // can check the bottom of each boot even as the heel and toe separate.
    FString Soles;
    static const FName ShoeKeys[]={TEXT("FootR"),TEXT("ToeR"),TEXT("FootL"),TEXT("ToeL")};
    for (auto Name:ShoeKeys)
    {
        const int32 Id=Ref.FindBoneIndex(Name);
        if (Id<=0) return;
        const auto Map=(Bind[Id]*Bind[0]).Inverse()*Skin->GetSocketTransform(Name,RTS_Component);
        Soles+=FString::Printf(TEXT(" %.6f %.6f %.6f %.5f"),Map.GetScaledAxis(EAxis::X).Z,
            Map.GetScaledAxis(EAxis::Y).Z,Map.GetScaledAxis(EAxis::Z).Z,Map.GetLocation().Z);
    }
    UE_LOG(LogTemp,Display,TEXT("SWORD_SOLE %d %d%s"),Frame,int(Portrait),*Soles);
    FString Grips,Handles;
    for (int Side:{-1,1})
    {
        const FName Name=Side<0 ? TEXT("HandR"):TEXT("HandL");
        const FName Joint=Side<0 ? TEXT("ForeArmR"):TEXT("ForeArmL");
        const int32 Id=Ref.FindBoneIndex(Name);
        if (Id<=0) return;
        const auto Wrist=Skin->GetSocketTransform(Name,RTS_Component);
        const auto Skinning=(Bind[Id]*Bind[0]).Inverse()*Wrist;
        const auto Palm=Skinning.TransformPosition(CampFitting::ClosedPalm(Portrait,Side));
        const auto Finger=Skinning.TransformVectorNoScale(SwordGrip::Axis(Portrait,Side));
        const auto Item=Side<0?MetalPose:Guard.GetRelativeTransform();
        // Recover the hand in weapon space for offline finger/handle checks.
        const auto Relative=Skinning.GetRelativeTransform(Item);
        const auto P=Relative.GetTranslation();
        const auto Q=Relative.GetRotation();
        Handles+=FString::Printf(TEXT(" %.5f %.5f %.5f %.8f %.8f %.8f %.8f"),
            P.X,P.Y,P.Z,Q.X,Q.Y,Q.Z,Q.W);
        const auto Centre=Item.TransformPosition(Side<0?FVector::ZeroVector:SwordGrip::Bar());
        const auto Arm=Wrist.GetLocation()-Skin->GetSocketTransform(Joint,RTS_Component).GetLocation();
        const auto Pad=Palm-Wrist.GetLocation();
        const auto Angle=[](FVector A,FVector B)
        {
            return FMath::RadiansToDegrees(FMath::Acos(A.GetSafeNormal().Dot(B.GetSafeNormal())));
        };
        Grips+=FString::Printf(TEXT(" %.4f %.3f %.3f"),FVector::Dist(Palm,Centre),
            Angle(Finger,Item.GetUnitAxis(EAxis::Z)),Angle(Arm,Pad));
    }
    const auto Disc=Guard.GetRelativeTransform();
    if (Hero.RenderedAction==BladeRules::Riposte)
    {
        const FVector B=Guard.GetComponentLocation();
        const FVector N=Guard.GetComponentTransform().GetUnitAxis(EAxis::Y);
        UE_LOG(LogTemp,Display,TEXT("SWORD_BOSS %d %.3f %.3f %.3f %.5f %.5f %.5f"),
            Frame,B.X,B.Y,B.Z,N.X,N.Y,N.Z);
    }
    const double Rim=Disc.GetLocation().Z-28.*Disc.GetUnitAxis(EAxis::Y).Size2D()-2.;
    const double Pommel=MetalPose.TransformPosition({0,0,-13.55}).Z;
    const auto Shape=SwordGrip::Shape(Skin->GetSkeletalMeshAsset());
    UE_LOG(LogTemp,Display,TEXT("SWORD_GRIP %d%s %.2f %.2f %d %.3f"),Frame,*Grips,Rim,Pommel,
        int(Guard.IsVisible()),Skin->GetMorphTarget(Shape));
    UE_LOG(LogTemp,Display,TEXT("SWORD_HAND %d %s %s %.3f %.3f%s"),Frame,*Shape.ToString(),
        *GetNameSafe(Guard.GetStaticMesh()),Skin->GetMorphTarget(TEXT("CraftGrip")),
        Skin->GetMorphTarget(TEXT("BladeGrip")),*Handles);
    const auto& Metal=Edge.GetComponentTransform();
    const auto Cut=Metal.TransformPosition({0,0,59.46});
    // Measure the evaluated sockets against the actual game or study
    // camera. Local bone coordinates alone cannot detect a clipped dive.
    if (auto* PC=Cast<APlayerController>(Hero.GetController()))
    {
        int Width=0,Height=0;
        PC->GetViewportSize(Width,Height);
        if (Width>0 && Height>0)
        {
            FString Bounds;
            const auto Mark=[&](FVector World)
            {
                FVector2D Pixel;
                const bool Seen=PC->ProjectWorldLocationToScreen(World,Pixel,true);
                Bounds+=FString::Printf(TEXT(" %.4f %.4f"),Seen?Pixel.X/Width:-1.,Seen?Pixel.Y/Height:-1.);
            };
            for (int J:{2,12,16,5}) Mark(Skin->GetSocketLocation(Keys[J]));
            Mark(Metal.TransformPosition({0,0,81.45}));
            UE_LOG(LogTemp,Display,TEXT("SWORD_BOUNDS %d%s"),Frame,*Bounds);
        }
    }
    const auto Sharp=Metal.GetUnitAxis(EAxis::X);
    const auto Flat=Metal.GetUnitAxis(EAxis::Y);
    UE_LOG(LogTemp,Display,TEXT("SWORD_EDGE %d %.3f %.3f %.3f %.5f %.5f %.5f %.5f %.5f %.5f"),
        Frame,Cut.X,Cut.Y,Cut.Z,Sharp.X,Sharp.Y,Sharp.Z,Flat.X,Flat.Y,Flat.Z);
    UE_LOG(LogTemp,Display,TEXT("SWORD_CLOCK %d %d %.6f %.6f"),
        Frame,Hero.RenderedAction,Hero.RenderedTime,Hero.RenderedStart);
    UE_LOG(LogTemp,Display,TEXT("SWORD_FRAME %d %d %.4f %d %.1f %.1f%s"),Frame,Hero.Blade.Action,
        Now-Hero.Blade.Start,int(Edge.IsVisible()),Hero.GetActorRotation().Yaw,Hero.Blade.Energy,*Trace);
}
}

void ACamper::SwordStudy(ACampState& State,APlayerController& PC,const FString& Directory,int32 Shot)
{
    if (!bInWood || State.Pack.Num()!=BladeRules::PackSize) return;
    if (!Study)
    {
        Study=MakeShared<FSwordStudy>();
        auto& S=*Study;
        S.Trace=FParse::Param(FCommandLine::Get(),TEXT("SwordTrace"));
        S.Steady=FParse::Param(FCommandLine::Get(),TEXT("SwordSteady"));
        FParse::Value(FCommandLine::Get(),TEXT("SwordDetail="),S.Detail);
        // Allow the last fragments to settle in both versions of the
        // encounter. The unskipped entrance takes another 270 frames.
        switch (Shot)
        {
        case 3: case 4: case 32: S.Stop=267; break;
        case 5: case 6: S.Stop=337; break;
        case 7: case 8: S.Stop=315; break;
        case 9: case 10: S.Stop=696; break;
        case 11: case 12: S.Stop=505; break;
        case 13: case 14: S.Stop=166; break;
        case 15: case 16: S.Stop=201; break;
        case 17: case 18: case 42: case 44: S.Stop=306; break;
        case 19: S.Stop=930; break;
        case 20: S.Stop=1200; break;
        case 21: case 22: S.Stop=416; break;
        case 23: S.Stop=870; break;
        case 33: case 34: S.Stop=823; break;
        case 24: case 25: S.Stop=376; break;
        case 26: case 27: S.Stop=408; break;
        case 28: case 29: S.Stop=165; break;
        case 30: case 31: S.Stop=396; break;
        case 35: case 36: case 37: S.Stop=145; break;
        case 38: case 40: case 41: case 43: S.Stop=183; break;
        case 39: S.Stop=242; break;
        default: break;
        }
        int32 Finish=0;
        if (FParse::Value(FCommandLine::Get(),TEXT("SwordStop="),Finish)) S.Stop=FMath::Clamp(Finish,1,1200);
        // A worker can finish skinning during the actor tick. Read the
        // final pose once, after all tick groups, on the same frame as
        // the screenshot. Never advance animation just for a measurement.
        if (S.Trace)
            S.AfterActors=FWorldDelegates::OnWorldPostActorTick.AddWeakLambda(this,
                [this](UWorld* World,ELevelTick,float)
                {
                    if (!Study || GetWorld()!=World || Study->Frame<1 || Study->Frame>Study->Stop) return;
                    const auto* Stage=World->GetGameState<ACampState>();
                    if (!Stage || !GetMesh() || !GetMesh()->GetSkeletalMeshAsset() || !BladeMesh || !ShieldMesh) return;
                    if (Study->Frame==1) StudyRig(*GetMesh());
                    TrackBody(*this,*BladeMesh,*ShieldMesh,Study->Frame-1,Stage->StageTime());
                    TrackSwordLight(Study->Frame-1,Wake.Get(),Stage->Sparks.Get());
                });
        if (FParse::Param(FCommandLine::Get(),TEXT("SwordCamera")))
        {
            auto* Cam=GetWorld()->SpawnActor<ACameraActor>();
            PC.bAutoManageActiveCameraTarget=false;
            PC.SetViewTarget(Cam);
            S.Camera=Cam;
        }
        S.Follow=GetActorLocation();
        if (FParse::Value(FCommandLine::Get(),TEXT("SwordFrames="),S.Folder))
        {
            if (!IFileManager::Get().DirectoryExists(*S.Folder) ||
                IFileManager::Get().FileExists(*(S.Folder/TEXT("000000.jpg"))))
            {
                UE_LOG(LogTemp,Error,TEXT("CAMP_FAIL expected a fresh frames directory"));
                FPlatformMisc::RequestExit(false);
                return;
            }
            S.Capture=UGameViewportClient::OnScreenshotCaptured().AddLambda(
                [](int32 Width,int32 Height,const TArray<FColor>& Pixels)
                {
                    const FString Path=FScreenshotRequest::GetFilename();
                    if (IFileManager::Get().FileExists(*Path) ||
                        !FImageUtils::SaveImageByExtension(*Path,FImageView(Pixels.GetData(),Width,Height),95))
                        UE_LOG(LogTemp,Error,TEXT("CAMP_FAIL sword capture"));
                });
        }
    }
    auto& S=*Study;
    const int32 K=S.Frame++;
    // Send the same F7 press and release as an ordinary player. Leave
    // enough preroll for the toggle notice to disappear before filming.
    if (S.Steady && (K==-109 || K==-106)) CameraProof(PC,K==-109);
    if (K==0 && S.Trace) UE_LOG(LogTemp,Display,TEXT("SWORD_CAMERA steady=%d"),int(bSteadyBlade));
    if (S.Finished>=0)
    {
        if (K>S.Finished+60) FPlatformMisc::RequestExit(false);
        return;
    }
    const double Now=State.StageTime();
    const bool Recording=S.Capture.IsValid();
    // The offline mixer otherwise caches the engine startup delta (1/30).
    // Ask for one actual simulation tick before closing the previous frame.
    if (Recording)
        if (auto* Device=GetWorld()->GetAudioDeviceRaw(); Device && Device->IsNonRealtime())
        {
            auto* Platform=static_cast<Audio::FMixerDevice*>(Device)->GetAudioMixerPlatform();
            if (Platform && Platform->IsNonRealtime())
            {
                auto* Mixer=static_cast<Audio::FMixerPlatformNonRealtime*>(Platform);
                Mixer->SetRenderOnRequestOnly(true);
                Mixer->RenderAudio(1./60.);
            }
        }
    if (K==S.Stop)
    {
        if (Recording && GetWorld()->AllowAudioPlayback())
            UAudioMixerBlueprintLibrary::StopRecordingOutputToAnyPath(this,EAudioRecordingExportType::WavFile,
                TEXT("Swordplay"),Directory);
        if (Recording) UGameViewportClient::OnScreenshotCaptured().Remove(S.Capture);
        if (S.AfterActors.IsValid()) FWorldDelegates::OnWorldPostActorTick.Remove(S.AfterActors);
        // Leave the game running while the offline mixer finishes writing.
        // Mark the exact end of the take even if another foe swings during export.
        const int64 Bytes=IFileManager::Get().FileSize(*(Directory/TEXT("events.jsonl")));
        UE_LOG(LogTemp,Display,TEXT("SWORD_REVIEW frames=%d look=%d health=%d pack=%d,%d bytes=%lld"),
            K,LookId,Blade.Life,State.Pack[0].Life,State.Pack[1].Life,Bytes);
        S.Finished=K;
        return;
    }
    const auto Click=[&](){ AttackPress(); AttackRelease(); };
    if (K>=0 && Shot<=2)
    {
        const FRotator Path(-12.,-23.,0.);
        if (!K) PC.SetControlRotation(Path);
        if (K==26 || K==43 || K==60 || K==82) Click();
        if (K==144 || K==162 || K==211) Click();
        if (K==248 || K==447) AttackPress();
        if (K==276 || K==472) AttackRelease();
        if (K==343 || K==424) BeginRun();
        if ((K>=343 && K<366) || (K>=424 && K<449))
            AddMovementInput(Path.Vector().GetSafeNormal2D());
        if (K==365) Click();
        if (K==379 || K==475) EndRun();
        if (K==581 || K==633) RaiseShield();
        if (K==617 || K==639) LowerShield();
        if (K==661) { BeginRun(); EndRun(); }
    }
    if (K>=0 && (Shot==24 || Shot==25))
    {
        // Shift and hold from rest. Catch both recoveries from the
        // rising attack with a defense while the boots are still up.
        if (!K) PC.SetControlRotation(FRotator(-12,0,0));
        if (K==20) BeginRun();
        if (K==20 || K==61 || K==202) AttackPress();
        if (K==46 || K==85 || K==228) AttackRelease();
        if (K==46) EndRun();
        if (K==143 || K==256) Click();
        if (K==167) RaiseShield();
        if (K==183) LowerShield();
        if (K==281) { BeginRun(); EndRun(); }
    }
    if (K>=0 && (Shot==21 || Shot==22))
    {
        // Four cuts, hold through the last sweep, hold again in the
        // air, tap out of the dive. All inputs use the ordinary path.
        if (!K) PC.SetControlRotation(FRotator(-12,0,0));
        if ((K>=21 && K<132) || (K>=265 && K<340)) Forward(1.);
        if (K==44 || K==62 || K==84 || K==104 || K==239 || K==270 || K==291 || K==310) Click();
        if (K==110 || K==156) AttackPress();
        if (K==137 || K==182) AttackRelease();
    }
    if (K>=0 && (Shot==19 || Shot==20 || Shot==23 || Shot==33 || Shot==34))
    {
        const auto& T=State.Pack[0];
        const FVector Target=T.Point-GetActorLocation();
        if (!K) PC.SetControlRotation(FRotator(-10,Target.Rotation().Yaw,0));
        if (K==12) BeginRun();
        if (S.Last<0 && K>=12 && !T.Met) AddMovementInput(Target.GetSafeNormal2D());
        if (T.Phase==BladeRules::Rise && Shot!=20 && Now-T.At>.76) ServerRiseSkip();
        if (S.Last<0 && T.Met && T.Phase!=BladeRules::Rise && !Rising())
            S.Last=K;
        if ((Shot==33 || Shot==34) && S.Last>=0)
        {
            // One shield held early, one just in time. Roll into
            // the long red sweep, cut back and hold for the launch.
            const int N=K-S.Last;
            if (N==6) BladeInput(BladeRules::Focus);
            if (N==13) EndRun();
            if ((Shot==34 || S.Answer<0) && T.Target==Slot &&
                (T.Phase==BladeRules::Tell || T.Phase==BladeRules::Attack))
            {
                const double Left=T.At+T.Strike().Contact()-Now;
                if (Left>0. && Left<(T.Spin?.177:T.Pattern==1?.648:.115) && S.Warned!=T.At)
                {
                    if (T.Spin) { LowerShield(); BeginRun(); EndRun(); }
                    else RaiseShield();
                    S.Warned=T.At;
                    S.Due=Now+Left;
                }
            }
            if (S.Due>0. && (Blade.Response || Now>S.Due+.124))
            {
                LowerShield();
                if (Blade.Response) Click();
                S.Due=-1.;
            }
            if (S.Answer<0 && Blade.Action==BladeRules::ReturnCut) S.Answer=K;
            if (S.Answer>=0)
            {
                const int M=K-S.Answer;
                if (M==2 || M==38) AttackPress();
                if (M==25 || M==64) AttackRelease();
                if (M==134 || M==187 || M==211 || M==232) Click();
            }
        }
        else if (Shot==23 && S.Last>=0)
        {
            const int N=K-S.Last;
            if (N==6) BladeInput(BladeRules::Focus);
            if (N==14) BeginRun();
            if (N>=14 && N<51 && Target.Size2D()>395.) AddMovementInput(Target.GetSafeNormal2D());
            if (N==59) EndRun();
            if (T.Life)
            {
                if (N==31 || N==67 || N==264 || N==314) AttackPress();
                if (N==154 || N==209 || N==229 || N==248 || N==398 || N==448 || N==467 || N==487) Click();
            }
            if (N==57 || N==93 || N==293 || N==341) AttackRelease();
        }
        else if (S.Last>=0 && T.Life)
        {
            const int N=K-S.Last;
            if (N==6) BladeInput(BladeRules::Focus);
            if (N==14 || N==383) BeginRun();
            if (N>=14 && N<51 && Target.Size2D()>395.) AddMovementInput(Target.GetSafeNormal2D());
            if (N>=383 && N<409 && Target.Size2D()>234.) AddMovementInput(Target.GetSafeNormal2D());
            if (N==31 || N==149 || N==388 || N==515) AttackPress();
            if (N==57 || N==179 || N==413 || N==546) AttackRelease();
            if (N==59 || N==416) EndRun();
            if (N==117 || N==135 || N==250 || N==269 || N==289 || N==309 ||
                N==484 || N==504 || N==624 || N==642 || N==661 || N==681) Click();
            if (N==348) { BeginRun(); EndRun(); }
        }
    }
    if (K>=0 && ((Shot>=38 && Shot<=41) || Shot==43))
    {
        // Drive through the last two cuts. Repeat with a charged
        // link, an immediate guard, or on a trail cleared of enemies.
        const auto& A=State.Pack[0];
        if (K==12) BeginWalk();
        if (K>=13 && K<55 && A.Life && FVector::Dist2D(A.Point,GetActorLocation())>144.)
            AddMovementInput((A.Point-GetActorLocation()).GetSafeNormal2D());
        if (K>=87 && K<143) Forward(1.);
        if (K==35 || K==48 || K==68 || K==88) Click();
        if (Shot==39 && K==99) AttackPress();
        if (Shot==39 && K==126) AttackRelease();
        if (Shot==40 && K==118) RaiseShield();
        if (Shot==40 && K==151) LowerShield();
    }
    if (K>=0 && Shot>=35 && Shot<=37)
    {
        // Tap the ordinary sprint button while strafing. Keep the
        // lock through the landing, even when the foe passes behind.
        if (!K) PC.SetControlRotation(FRotator(-12,0,0));
        if (K==5) BladeInput(BladeRules::Focus);
        const auto& Foe=State.Pack[0];
        if (S.Last<0 && Foe.Target==Slot &&
            (Foe.Phase==BladeRules::Tell || Foe.Phase==BladeRules::Attack))
        {
            const double Left=Foe.At+Foe.Strike().Contact()-Now;
            if (Left<.316)
            {
                if (Shot==37) Forward(-1.f);
                else Right(Shot==35?-1.f:1.f);
            }
            if (Left<.161) { BeginRun(); EndRun(); S.Last=K; }
        }
        if (S.Trace)
        {
            const FVector P=GetActorLocation(),To=Foe.Point-P;
            UE_LOG(LogTemp,Display,TEXT("SWORD_TRACK %d %d %.3f %.3f %.3f %.3f %.3f"),
                K,int(Blade.Focus),P.X,P.Y,To.Rotation().Yaw,Blade.Facing,PC.GetControlRotation().Yaw);
        }
    }
    if (K>=0 && ((Shot>=17 && Shot<=18) || Shot==42 || Shot==44))
    {
        // Keep forward held through the four cuts. Start holding the
        // sword on the very same tick as sprint, before acceleration.
        if (!K) PC.SetControlRotation(FRotator(-12,0,0));
        if (K==150) BeginRun();
        if (K>=21 && K<(Shot==18?269:178)) Forward(1.);
        if (K==44 || K==62 || K==84 || K==104) Click();
        if (K==150) AttackPress();
        if (K==179) AttackRelease();
        if (K==184) EndRun();
    }
    if (K>=0 && (Shot==30 || Shot==31))
    {
        // Stay square to the camera heading. Sidestep behind a raised
        // shield, cut back the other way and fight while retreating.
        if (!K) PC.SetControlRotation(FRotator(-12,0,0));
        const float Side=Shot==30?1.f:-1.f;
        if (K==10 || K==199) RaiseShield();
        if (K==80 || K==245) LowerShield();
        if (K>=23 && K<166) Right(K<81?Side:-Side);
        if (K>=212 && K<323) Forward(-1.f);
        if (K==80 || K==100 || K==121 || K==141 ||
            K==245 || K==265 || K==286 || K==306) Click();
    }
    if (K>=0 && (Shot==28 || Shot==29))
    {
        if (!K) PC.SetControlRotation(FRotator(-12,0,0));
        if (K==12) BeginWalk();
        const auto& Foe=State.Pack[0];
        if (S.Last<0 && Foe.Target==Slot && (Foe.Phase==BladeRules::Tell || Foe.Phase==BladeRules::Attack) &&
            Foe.At+Foe.Strike().Contact()-Now<(Shot==28?.497:.182))
        {
            BeginRun();
            EndRun();
            S.Last=K;
        }
    }
    if (K>=0 && Shot>=13 && Shot<=16)
    {
        // The same approach and lunge twice. Once already braced and once
        // with a late catch. Give the riposte a readable preparation.
        if (!K) PC.SetControlRotation(FRotator(-12,0,0));
        if (K==12) BeginWalk();
        if (Shot<=14)
        {
            if (K==29) RaiseShield();
            if (K==136) LowerShield();
        }
        else
        {
            const auto& Foe=State.Pack[0];
            if (S.Last<0 && Foe.Target==Slot && (Foe.Phase==BladeRules::Tell || Foe.Phase==BladeRules::Attack)
                && BladeRules::Accented(Foe.Spin,WarningLeft(Foe,Now)))
            {
                RaiseShield();
                S.Last=K;
            }
            if (S.Last>=0 && K==S.Last+14) LowerShield();
            if (S.Last>=0 && K==S.Last+36) Click();
        }
    }
    if (K>=0 && Shot>=11 && Shot<=12)
    {
        // Look at the actual gait from the front as it slows into guard.
        if (!K) PC.SetControlRotation(FRotator(-12,0,0));
        if (K>=22 && K<66) Forward(1.);
        if (K==92) RaiseShield();
        if (K>=134 && K<182) Forward(1.);
        if (K==203) LowerShield();
        if (K==245) BeginRun();
        if (K>=245 && K<290) Forward(1.);
        if (K==291) EndRun();
        if (K==334) { BeginRun(); EndRun(); }
    }
    if (K>=0 && Shot>=9 && Shot<=10)
    {
        if (!K) PC.SetControlRotation(FRotator(-12,0,0));
        if (K==152 || K==287) RaiseShield();
        if (K==217 || K==293) LowerShield();
        if (K==331) { BeginRun(); EndRun(); }
        if (K==402 || K==423) Click();
    }
    if (K>=0 && Shot>=7 && Shot<=8)
    {
        if (K==12) BeginWalk();
        if (K==16) BeginRun();
        if (K>=16 && K<51) AddMovementInput((State.Pack[0].Point-GetActorLocation()).GetSafeNormal2D());
        if (K==39 || K==94) AttackPress();
        if (K==63 || K==132) AttackRelease();
        if (K==66) EndRun();
        if (K==187 || K==229) Click(); // Continue the rising cut even if the slam cleared the pack.
    }
    if (K>=0 && ((Shot>2 && Shot<=6) || Shot==26 || Shot==27 || Shot==32))
    {
        // The first pair runs its normal encounter. Follow the target we can see.
        const auto& A=State.Pack[0];
        const auto& B=State.Pack[1];
        if (K==12) BeginWalk();
        if (K>=13 && K<55 && A.Life && FVector::Dist2D(A.Point,GetActorLocation())>144.)
            AddMovementInput((A.Point-GetActorLocation()).GetSafeNormal2D());
        if (Shot<=4 || Shot==32)
        {
            if (K==35 || K==48 || K==68 || K==88) Click();
            // Both endings remain available. Hold before recovery
            // for the twist, or pause past the link for Skybreak.
            const int32 HoldAt=Shot==32?127:143;
            if (K==HoldAt) AttackPress();
            if (K==HoldAt+25) AttackRelease();
            if (K==225 && (A.Life || B.Life)) Click();
        }
        else
        {
            const auto& T=A.Life?A:B;
            if (S.Answer<0 && (Shot==26 || Shot==27) &&
                Blade.Action==(Shot==26?BladeRules::Riposte:BladeRules::ReturnCut))
                S.Answer=K;
            if (S.Answer>=0)
            {
                const int N=K-S.Answer;
                if (N==2 || N==38) AttackPress();
                if (N==25 || N==64) AttackRelease();
                if (N==134) Click();
            }
            else if (T.Life && T.Target==Slot && (T.Phase==BladeRules::Tell || T.Phase==BladeRules::Attack))
            {
                const double Left=T.At+T.Strike().Contact()-Now;
                if (Left>0 && Left<(T.Spin?.196:.129) && K-S.Last>22)
                {
                    if (T.Spin) { LowerShield(); BeginRun(); EndRun(); }
                    else RaiseShield();
                    S.Last=K;
                }
            }
            if (Blade.Response && K-S.Last>2) { LowerShield(); Click(); S.Last=K+19; }
        }
    }
    if (auto* Cam=S.Camera.Get())
    {
        const bool Side=(Shot%2)==0;
        const double Progress=FMath::Clamp(double(K)/S.Stop,0.,1.);
        const double Age=Now-Blade.Start;
        const auto Lift=[&](double A,double B,double C,double D)
        {
            return FMath::SmoothStep(A,B,Age)*(1.-FMath::SmoothStep(C,D,Age));
        };
        const double Rise=Blade.Action==BladeRules::Light3?24.*Lift(-.08,.037,.12,.31):
            FMath::Max(246.*SwordFeedback::AirView(Blade.Action,Age,Blade.LinkedFrom),
                .71*BladeRules::Elevation(Blade.Action,Age,Blade.LinkedFrom));
        const FVector Subject=GetActorLocation()+FVector(29,0,16+1.01*Rise);
        S.Follow=FMath::Lerp(S.Follow,Subject,.36);
        const double Travel=FMath::Min(1.,GetVelocity().Size2D()/1020.);
        const double Heading=Shot<=2?-23.:0.;
        const FRotator Aim(-11.-4.*Travel,Heading+(Side?-144.+16.*Progress:-36.-17.*Progress),0);
        // Keep the length of the boom while the study camera is
        // still settling. The near boot lands before the eye catches up.
        const double Boom=FMath::Max(Rise,S.Follow.Z-GetActorLocation().Z-16.);
        Cam->SetActorLocationAndRotation(S.Follow-Aim.Vector()*(429+Travel*51+Boom*1.98),Aim);
        Cam->GetCameraComponent()->FieldOfView=74.f;
        if (S.Detail)
        {
            const bool Boots=S.Detail==2;
            const FRotator Lens(Boots?-11.:-7.,Heading+(Side?-127.:-69.),0.);
            const FVector Local(Boots?3.:18.,Boots?0.:9.,(Boots?-42.:29.)+.87*Rise);
            const FVector Centre=GetActorLocation()+FRotator(0.,Heading,0.).RotateVector(Local);
            Cam->SetActorLocationAndRotation(Centre-Lens.Vector()*(304.+1.04*Rise),Lens);
            Cam->GetCameraComponent()->FieldOfView=Boots?42.f:47.f;
        }
        else if (Shot>=35 && Shot<=37)
        {
            const FRotator Lens(-8.,Shot==37?-90.:0.,0.);
            const auto Centre=S.Follow-FVector(27.,0.,24.);
            Cam->SetActorLocationAndRotation(Centre-Lens.Vector()*434.,Lens);
            Cam->GetCameraComponent()->FieldOfView=57.f;
        }
        else if (Shot>=17)
        {
            const FRotator Lens(-8.,Side?-123.:-63.,0.);
            Cam->SetActorLocationAndRotation(S.Follow-Lens.Vector()*(478.+Travel*92.+Boom*2.09),Lens);
            Cam->GetCameraComponent()->FieldOfView=63.f;
        }
        else if (Shot>=13)
        {
            const FRotator Lens(Side?-16.:-8.,Side?130.-Progress*34.:-52.-Progress*28.,0);
            const FVector AimPoint=GetActorLocation()+FVector(38.,0,8.);
            Cam->SetActorLocationAndRotation(AimPoint-Lens.Vector()*402.,Lens);
            Cam->GetCameraComponent()->FieldOfView=58.f;
        }
        else if (Shot>=11)
        {
            const double Sweep=Side?-61.+Progress*71.:-156.+122.*Progress;
            const FRotator Lens(-6.-2.*Travel,Sweep,0);
            Cam->SetActorLocationAndRotation(S.Follow-Lens.Vector()*(442.+Travel*121.),Lens);
            Cam->GetCameraComponent()->FieldOfView=58.f;
        }
        else if (Shot>=9)
        {
            // Identical game inputs. One moving full-length view and one
            // detail view approaching the iron bar from behind the wrist.
            const double Beat=FMath::Max(K,0)/60.;
            const double Grasp=Side ? 1.-FMath::SmoothStep(4.71,5.45,Beat):0.;
            const double Left=FMath::SmoothStep(1.6,2.78,Beat);
            const FVector Centre=GetActorLocation()+FVector(18.,0,5.);
            const FVector Palm=GetActorLocation()+FVector(21.+Left*15.,30.-57.*Left,
                3.+21.*Left+13.*FMath::SmoothStep(2.37,2.72,Beat));
            const double Yaw=FMath::Lerp(Side?-310.:-131.-123.*Progress,
                FMath::Lerp(-128.-Beat*14.,-252.-Beat*12.,Left),Grasp);
            const FRotator Lens(-4.-Grasp*7.,Yaw,0);
            const FVector Look=FMath::Lerp(FMath::Lerp(Centre,S.Follow,.52),Palm,Grasp);
            const double Range=FMath::Lerp(457.+Travel*89.,182.,Grasp);
            Cam->SetActorLocationAndRotation(Look-Lens.Vector()*Range,Lens);
            Cam->GetCameraComponent()->FieldOfView=float(57.-15.*Grasp);
        }
    }
    if (K<0) return;
    if (Recording && !K && GetWorld()->AllowAudioPlayback())
        UAudioMixerBlueprintLibrary::StartRecordingOutput(this,21.);
    const bool Model=GetMesh() && GetMesh()->GetSkeletalMeshAsset();
    if (S.Trace && Model && BladeMesh && ShieldMesh)
    {
        const auto* Arm=FindComponentByClass<USpringArmComponent>();
        const auto* Lens=FindComponentByClass<UCameraComponent>();
        const auto Rest=SwordFeedback::Lens(BattleFraming,StumpFrame,FlightFrame,StumpSide,StumpDuck);
        if (Shot==19 || Shot==20 || Shot==23 || Shot==33 || Shot==34)
        {
            FVector Eye;
            FRotator Aim;
            PC.GetPlayerViewPoint(Eye,Aim);
            UE_LOG(LogTemp,Display,TEXT("SWORD_EYE %d %.3f %.3f %.3f %.4f %.4f %.3f %.3f"),
                K,Eye.X,Eye.Y,Eye.Z,Aim.Yaw,Aim.Pitch,StumpFrame,StumpSide);
        }
        if (CatchKind==BladeRules::Skip && FMath::Abs(Now-CatchAt)<.00001)
            UE_LOG(LogTemp,Display,TEXT("SWORD_ROLL %d %d"),K,int(Blade.Response==BladeRules::ReturnCut));
        if (Arm && Lens)
            UE_LOG(LogTemp,Display,TEXT("SWORD_VIEW %d %d %.4f %d %.4f %.3f %.3f %.3f %.3f"),
                K,CatchKind,Now-CatchAt,ContactMove,Now-ContactAt,
                Arm->TargetArmLength-Rest.Length,Arm->SocketOffset.Y-Rest.Side,
                Arm->TargetOffset.Z-Rest.Up,Lens->FieldOfView-74.);
    }
    if (Recording)
        FScreenshotRequest::RequestScreenshot(S.Folder/FString::Printf(TEXT("%06d.jpg"),K),true,false);
}
#endif
