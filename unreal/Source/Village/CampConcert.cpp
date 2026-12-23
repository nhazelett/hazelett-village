#include "CampConcert.h"
#include "CampWardrobe.h"
#include "CampDrape.h"
#include "Misc/Crc.h"
#include "CampScenery.h"
#include "Camp.h"
#include "CampJournal.h"
#include "CampRules.h"
#include "Components/AudioComponent.h"
#include "Components/PoseableMeshComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/SkeletalMesh.h"
#include "Engine/Texture2D.h"
#include "Engine/StaticMesh.h"
#include "Engine/World.h"
#include "GameFramework/PlayerController.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "Misc/FileHelper.h"
#include "Misc/PackageName.h"
#include "Misc/Paths.h"
#include "Sound/SoundWave.h"
#include "Quartz/AudioMixerClockHandle.h"
#include "Quartz/QuartzSubsystem.h"
#include "UObject/Package.h"
#if !UE_BUILD_SHIPPING
#include "AudioMixerBlueprintLibrary.h"
#include "UnrealClient.h"
#endif

static FString CampTakePath(const FString& Name)
{
    return FPaths::ProjectContentDir()/TEXT("Firelight/Tracks")/(Name+TEXT(".hvp"));
}

bool FCampTake::Read(const FString& Name)
{
    const FString Path=CampTakePath(Name);
    TArray<uint8> Data;
    if (!FFileHelper::LoadFileToArray(Data,*Path) || Data.Num()<16 || FMemory::Memcmp(Data.GetData(),"HVP1",4)) return false;
    int32 Count;
    FMemory::Memcpy(&Frames,Data.GetData()+4,4);
    FMemory::Memcpy(&Count,Data.GetData()+8,4);
    FMemory::Memcpy(&Rate,Data.GetData()+12,4);
    if (Count<1 || Count>128 || Frames<2 || Frames>36000 || Rate<1 || Rate>120 ||
        Data.Num()!=16+Count*(32+28*Frames)) return false;
    int32 Offset=16;
    Joints.Reset(Count);
    for (int32 I=0; I<Count; ++I,Offset+=32)
    {
        if (!Data[Offset] || Data[Offset+31]) return false;
        Joints.Add(FName(reinterpret_cast<const ANSICHAR*>(Data.GetData()+Offset)));
    }
    Samples.Reset(Count*Frames);
    for (;Offset<Data.Num();Offset+=28)
    {
        float V[7];
        FMemory::Memcpy(V,Data.GetData()+Offset,28);
        const FQuat4f Q(V[0],V[1],V[2],V[3]);
        const FVector3f D(V[4],V[5],V[6]);
        if (Q.ContainsNaN() || !Q.IsNormalized() || D.ContainsNaN() || D.GetAbsMax()>(Name==TEXT("Stage") ? 3500.f : 1000.f)) return false;
        Samples.Emplace(Q,D);
    }
    SourceKey=Rate==60 && Count==33 ? FCrc::MemCrc32(Data.GetData(),Data.Num()) : 0;
    WalkKey=SourceKey;
    return true;
}

bool FCampTake::ReplaceWalk(const FString& Name)
{
    // This optional take changes the walk alone. Keep the shared idle and
    // other movements even when the installed local pack is older.
    if (!FPaths::FileExists(CampTakePath(Name))) return false;
    const auto Walk=CampWardrobe::Clip(CampWardrobe::Gait::Walk,true);
    const int32 Last=Walk.First+Walk.Frames;
    FCampTake Variant;
    if (Rate!=60 || Last>=Frames || !Variant.Read(Name) || Variant.Rate!=Rate ||
        Variant.Frames!=Frames || Variant.Joints!=Joints) return false;
    const int32 FirstSample=Walk.First*Count(), EndSample=Last*Count();
    for (int32 Joint=0;Joint<Count();++Joint)
        if (!Variant.Samples[FirstSample+Joint].Equals(Variant.Samples[EndSample+Joint],.0001f)) return false;
    for (int32 I=FirstSample;I<EndSample+Count();++I) Samples[I]=Variant.Samples[I];
    WalkKey=Variant.SourceKey;
    return true;
}

FTransform FCampTake::At(int32 Joint,double Seconds) const
{
    if (!Joints.IsValidIndex(Joint) || Frames<2) return FTransform::Identity;
    const float Frame=FMath::Clamp(float(Seconds*Rate),0.f,float(Frames-1));
    const int32 First=FMath::Min(FMath::FloorToInt(Frame),Frames-2);
    FTransform3f Value;
    Value.Blend(Samples[First*Joints.Num()+Joint],Samples[(First+1)*Joints.Num()+Joint],Frame-First);
    return FTransform(Value);
}

void FCampTake::Apply(UPoseableMeshComponent& Model, double Seconds) const
{
    const float Frame=FMath::Clamp(float(Seconds*Rate),0.f,float(Frames-1));
    const int32 First=FMath::Min(FMath::FloorToInt(Frame),Frames-2);
    const auto& Rig=Model.GetSkinnedAsset()->GetRefSkeleton();
    const auto& Bind=Rig.GetRefBonePose();
    // All exported performance joints are direct children of one fixed root.
    const auto RootInverse=Bind[0].Inverse();
    for (int32 I=0; I<Joints.Num(); ++I)
    {
        const int32 Bone=Rig.FindBoneIndex(Joints[I]);
        if (Bone<=0 || !Model.BoneSpaceTransforms.IsValidIndex(Bone)) continue;
        FTransform3f Motion;
        Motion.Blend(Samples[First*Joints.Num()+I],Samples[(First+1)*Joints.Num()+I],Frame-First);
        Model.BoneSpaceTransforms[Bone]=Bind[Bone]*Bind[0]*FTransform(Motion)*RootInverse;
    }
    if (auto* Cloth=Cast<UCampDrape>(&Model))
    {
        const auto Walk=CampWardrobe::Clip(CampWardrobe::Gait::Walk,true);
        const bool InWalk=Frame>=Walk.First && Frame<=Walk.First+Walk.Frames;
        Cloth->Sample(InWalk ? WalkKey : SourceKey,Frame);
    }
    Model.MarkRefreshTransformDirty();
}

void FCampTake::Stow(UPoseableMeshComponent& Model)
{
    // Props have their own rigid joints. The next performance restores
    // their full bind transforms, including scale, in Apply.
    const auto& Rig=Model.GetSkinnedAsset()->GetRefSkeleton();
    for (const auto* Name:{TEXT("Instrument"),TEXT("Bow")})
    {
        const int32 Index=Rig.FindBoneIndex(Name);
        if (Index>0 && Model.BoneSpaceTransforms.IsValidIndex(Index))
            Model.BoneSpaceTransforms[Index].SetScale3D(FVector::ZeroVector);
    }
    Model.MarkRefreshTransformDirty();
}

void FCampPerformer::Locate(FVector At, float Facing)
{
    Body->SetWorldLocationAndRotation(At,FRotator(0,Facing-90,0));
}

bool FCampPerformer::Make(ACampState& Owner,const FString& Name,FVector At,float Facing,const TCHAR* Part)
{
    FString Model=Name;
    if (Name==TEXT("Clem") || Name==TEXT("Bramble"))
    {
        const auto Speaker=Name+TEXT("Speech");
        if (FPackageName::DoesPackageExist(TEXT("/Game/Firelight/")+Speaker+TEXT("/")+Speaker))
            Model=Speaker;
    }
    FString Path=TEXT("/Game/Firelight/")+Model+TEXT("/")+Model;
    const FString Role=Name==TEXT("Barnaby")?TEXT("VillageHale"):
        Name==TEXT("Bramble")?TEXT("VillageBramble"):Name;
    const FString Wardrobe=TEXT("/Game/Firelight/Villagers/")+Role+TEXT("/")+Role;
    if (Role.StartsWith(TEXT("Village")) && FPackageName::DoesPackageExist(Wardrobe))
    {
        Model=Role;
        Path=Wardrobe;
    }
    if (!FPackageName::DoesPackageExist(Path)) return false;
    const bool Tortoise=Name==TEXT("VillageTortoise");
    FString Track=(Name==TEXT("VillageMags") || Tortoise)?Name:
        (Name==TEXT("VillageWren") || Name==TEXT("VillageHazel") || Name==TEXT("VillageEzgi"))?TEXT("VillageWalk0"):
        Name.StartsWith(TEXT("Village"))?TEXT("VillageWalk1"):
        Name==TEXT("Barnaby")?Model:Name;
    if (!Take.Read(Track)) return false;
    WalkCmPerSecond=0.f;
    if (Track==TEXT("VillageWalk0") || Track==TEXT("VillageWalk1"))
        WalkCmPerSecond=CampWardrobe::Clip(CampWardrobe::Gait::Walk,Track==TEXT("VillageWalk0")).Speed;
    if (Name==TEXT("VillageEzgi") && Take.ReplaceWalk(TEXT("VillageWalkEzgi")))
    {
        Track=TEXT("VillageWalkEzgi");
        WalkCmPerSecond=118.f;
    }
    auto* Mesh=LoadObject<USkeletalMesh>(nullptr,*(Path+TEXT(".")+Model));
    const bool Pet=Tortoise || Name==TEXT("Baxter") || Name==TEXT("ButtonsBilly") || Name==TEXT("SootTabby")
        || Name==TEXT("MeadowDoe") || Name==TEXT("MeadowBoar");
    const bool Painted=Pet || Name==TEXT("Ox") || Name==TEXT("Wagon") || Model==TEXT("Barnaby");
    auto* Mat=Painted ? CampScenery::Shader(Pet?TEXT("M_Friend"):
        Name==TEXT("Barnaby")?TEXT("M_Welcome"):TEXT("M_Pelt")) :
        LoadObject<UMaterialInterface>(nullptr,TEXT("/Game/Settlers/M_Weave.M_Weave"));
    if (Model==TEXT("Barnaby"))
        if (auto* Speaking=CampScenery::Shader(TEXT("M_Speaker"))) Mat=Speaking;
    if (!Mesh || !Mesh->GetSkeleton() || !Mat) return false;
    if (Painted)
    {
        const FString Texture=TEXT("/Game/Firelight/Land/T_")+Name+TEXT(".T_")+Name;
        auto* Paint=LoadObject<UTexture2D>(nullptr,*Texture);
        if (!Paint) return false;
        auto* Coat=UMaterialInstanceDynamic::Create(Mat,&Owner);
        Coat->SetTextureParameterValue(TEXT("Albedo"),Paint);
        Mat=Coat;
    }
    if (Name==TEXT("VillageEzgi") && Mesh->GetMorphTargets().Num()>6)
    {
        auto* Cloth=NewObject<UCampDrape>(&Owner);
        Cloth->SetSkinnedAssetAndUpdate(Mesh);
        Cloth->Fit(FPaths::ProjectContentDir()/TEXT("Firelight/Tracks/VillageEzgiDrape.bin"));
        Body=Cloth;
    }
    else
    {
        Body=NewObject<UPoseableMeshComponent>(&Owner);
        Body->SetSkinnedAssetAndUpdate(Mesh);
    }
    Body->SetCollisionEnabled(ECollisionEnabled::NoCollision);
    Body->SetBoundsScale(2.f);
    for (int32 I=0; I<Mesh->GetMaterials().Num(); ++I) Body->SetMaterial(I,Mat);
    Locate(At,Facing);
    Body->RegisterComponent();
    Take.Apply(*Body,0);
    if (Part && Owner.GetWorld()->AllowAudioPlayback())
    {
        const FString Asset=FString::Printf(TEXT("/Game/Firelight/%s.%s"),Part,Part);
        if (auto* Wave=LoadObject<USoundWave>(nullptr,*Asset))
        {
            Voice=NewObject<UAudioComponent>(&Owner);
            Voice->bAutoActivate=false;
            Voice->SetSound(Wave);
            Voice->SetWorldLocation(At+FVector(0,0,99));
            Voice->bOverrideAttenuation=true;
            auto& Settings=Voice->AttenuationOverrides;
            Settings.bSpatialize=true;
            Settings.bAttenuate=true;
            Settings.AttenuationShapeExtents=FVector(580,0,0);
            Settings.FalloffDistance=3600;
            Settings.NonSpatializedRadiusStart=225;
            Settings.NonSpatializedRadiusEnd=90;
            Voice->RegisterComponent();
        }
    }
    if (Model.StartsWith(TEXT("Village")))
        CAMP_LOG(Display,TEXT("VILLAGER %s motion=%s joints=%d"),*Model,*Track,Mesh->GetRefSkeleton().GetNum());
    CAMP_LOG(Display,TEXT("FIRELIGHT cast=%s joints=%d length=%.3f voice=%d"),*Name,
        Mesh->GetRefSkeleton().GetNum(),Take.Length(),int32(Voice!=nullptr));
    return true;
}

void FCampConcert::Begin(ACampState& Owner)
{
    if (!FApp::CanEverRender() || Owner.GetNetMode()==NM_DedicatedServer) return;
    if (!Players[0].Make(Owner,TEXT("Clem"),FVector(264,-100,0),164,TEXT("fiddle")) ||
        !Players[1].Make(Owner,TEXT("Bramble"),FVector(264,48,0),194,TEXT("banjo")))
    {
        for (auto& Player:Players)
            if (Player.Body) Player.Body->SetVisibility(false);
        return;
    }
    auto* Wood=LoadObject<UStaticMesh>(nullptr,TEXT("/Engine/BasicShapes/Cube.Cube"));
    auto* Finish=LoadObject<UMaterialInterface>(nullptr,TEXT("/Engine/BasicShapes/BasicShapeMaterial.BasicShapeMaterial"));
    for (const auto& Player:Players)
    {
        const auto T=Player.Body->GetComponentTransform();
        if (CampScenery::Model(TEXT("log_bench")))
        {
            CampScenery::Piece(Owner,TEXT("log_bench"),T);
            continue;
        }
        auto Plank=[&](FVector P,FVector S,const TCHAR* Hex)
        {
            auto* M=NewObject<UStaticMeshComponent>(&Owner);
            M->SetStaticMesh(Wood);
            M->SetWorldTransform(FTransform(T.GetRotation(),T.TransformPosition(P),S));
            M->SetCollisionEnabled(ECollisionEnabled::NoCollision);
            M->CreateDynamicMaterialInstance(0,Finish)->SetVectorParameterValue(TEXT("Color"),FLinearColor::FromSRGBColor(FColor::FromHex(Hex)));
            M->RegisterComponent();
        };
        for (int32 Sign:{-1,1})
        {
            Plank({0,Sign*10.5,42},{1.36,.202,.085},TEXT("935330"));
            Plank({Sign*48.,0,20},{.092,.335,.4},TEXT("683623"));
        }
        Plank({0,0,18},{1.09,.078,.115},TEXT("714028"));
    }
    Seated[0].Read(TEXT("BenchClem"));
    Seated[1].Read(TEXT("BenchBramble"));
    Standing.Read(TEXT("VillageWalk1"));
    Lift.Read(TEXT("HelpCabin"));
    bReady=true;
}

void FCampConcert::Listen(int32 Index,double Time)
{
    const auto& Sit=Seated[Index];
    auto* Body=Players[Index].Body;
    if (!Body || Sit.Length()<=0) return;
    Sit.Apply(*Body,FMath::Fmod(Time,Sit.Length()));
    FCampTake::Stow(*Body);
}

void FCampConcert::ReturnToFire()
{
    if (!bReady) return;
    Players[0].Locate(FVector(264,-100,0),164);
    Players[1].Locate(FVector(264,48,0),194);
    for (auto& Player:Players)
    {
        Player.Body->SetVisibility(true);
        if (Player.Voice) Player.Voice->SetVolumeMultiplier(1.f);
    }
    Started=-1;
}

namespace
{
void StartBand(ACampState& Owner,FCampPerformer* Duo,UAudioComponent& Bass,double Sample)
{
    // A same-frame Play() is not a same-sample start. Each spatial voice
    // decodes its own first buffer, especially after seeking a saved game.
    UQuartzClockHandle* Clock=nullptr;
    if (auto* Quartz=UQuartzSubsystem::Get(Owner.GetWorld()); Quartz && Quartz->IsQuartzEnabled())
        Clock=Quartz->CreateNewClock(&Owner,TEXT("VillageFire"),FQuartzClockSettings{});
    FQuartzQuantizationBoundary Beat(EQuartzCommandQuantization::SixteenthNote,1.f,
        EQuarztQuantizationReference::TransportRelative,false);
    if (Clock)
    {
        Clock->StopClock(&Owner,true,Clock);
        const float Lead=Clock->GetDurationOfQuantizationTypeInSeconds(&Owner,Beat.Quantization);
        if (Lead>0) Sample=FMath::Fmod(Sample+Lead,CampRules::SongLength);
        else Clock=nullptr;
    }
    Bass.SetVolumeMultiplier(.4f);
    for (auto* Voice:{Duo[0].Voice,Duo[1].Voice,&Bass})
    {
        if (!Voice) continue;
        if (Clock) Voice->PlayQuantized(&Owner,Clock,Beat,{},float(Sample));
        else Voice->Play(float(Sample));
    }
    if (Clock) Clock->StartClock(&Owner,Clock);
}
}

void FCampConcert::Update(ACampState& Owner,float Dt,double Scene)
{
    if (!bReady || (Owner.GetNetMode()==NM_Client && !Owner.bHasTime)) return;
    Elapsed+=Dt;
    const bool Solo=Scene<0 && Owner.Story.WaitingForWagon();
    const bool Away=Solo && Owner.Story.Done(TEXT("first_load")) && !Owner.Story.Done(TEXT("road_stone"));
    if (Scene<0 && Owner.Story.Day==1)
        Players[1].Locate(Owner.Story.Teacher(TEXT("Bramble")),Away?-142:194);
    Players[0].Body->SetVisibility(!Solo);
    const bool Building=Scene<0 && Owner.Story.Posted()==TEXT("kitchen");
    if (Scene<0) Players[1].Body->SetVisibility(!Building);
    const auto Stamp=Owner.Story.Town.Flourish;
    const double Since=Owner.StageTime()-Stamp;
    const bool Turn=Solo && Stamp>=0 && Since>=0 && Since<1.22;
    if (Scene<0)
    {
        if (Players[0].Voice) Players[0].Voice->SetVolumeMultiplier(Solo?0.f:1.f);
        if (Players[1].Voice)
        {
            Players[1].Voice->SetVolumeMultiplier(Building?0.f:Turn?1.f:Solo?.67f:1.f);
            Players[1].Voice->SetPitchMultiplier(Turn?1.17f:1.f);
        }
        if (Turn!=bFlourish) Started=-1;
        bFlourish=Turn;
    }
    else if (Players[1].Voice) Players[1].Voice->SetPitchMultiplier(1.f);
    const double Sample=Turn?CampRules::FirstPhrase+Since*1.17:Scene<0 ? Owner.MusicTime() : CampRules::FirstPhrase+Scene-CampOpening::DuetAt;
    const auto& Story=Owner.Story;
    const auto* PC=Owner.GetWorld()->GetFirstPlayerController();
    const auto* Local=PC?Cast<ACamper>(PC->GetPawn()):nullptr;
    const bool Music=Scene<0 && Story.Music();
    const bool Talk=Scene<0 && !Music && Local && (!Local->Chat.Brief.IsEmpty() || Story.Busy(Local->Slot));
    const bool Rest=Talk || Away || (Scene<0 && !Music && Story.Campaign() && Story.Phase!=FFamilyStory::Night &&
        Story.Phase!=FFamilyStory::Sleep && Story.Phase!=FFamilyStory::Dusk && !Solo);
    const bool Silent=Rest || Owner.bWoodView || (Scene>=0 && (Scene<CampOpening::DuetAt || Scene>=CampOpening::Dawn));
    auto& Smith=Owner.StoryScene.Smithy;
    auto* Bass=Smith.Tobin.Voice;
    const bool Trio=Smith.Playing && Scene<0 && !Silent;
    if (Bass && !Trio && Bass->IsPlaying()) Bass->Stop();
    if (Silent)
    {
        // Someone standing in an introduction is posed by the scene's camera.
        // Seating them here as well would be the pose that gets drawn.
        const auto* Cut=Talk && Standing.Count()?Story.Window(Local->Slot).Scene:nullptr;
        if (Rest) for (int32 I=0;I<2;++I)
            if (!Cut || !Cut->Marks.Contains(I?TEXT("Bramble"):TEXT("Clem"))) Listen(I,Owner.StageTime());
        if (Away && Standing.Count())
        {
            Standing.Apply(*Players[1].Body,FMath::Fmod(Owner.StageTime(),132./60));
            if (const auto* Mark=Story.Current(); Mark && Mark->Key==TEXT("first_wall") && !Talk)
            {
                const auto& Lot=FVillagePlan::Get().Lots[TEXT("cabin")];
                const double Up=double(Mark->Score(1))/Mark->Need;
                const auto Rail=Lot.WallLift(Up).TransformPosition({11.5,-74,151});
                const auto Feet=Rail+FRotator(0,Lot.Facing,0).RotateVector({46.2,0,-Rail.Z});
                Players[1].Locate(Feet,Lot.Facing+180);
                if (Lift.Length()>0.) Lift.Apply(*Players[1].Body,Up*Lift.Length());
            }
            FCampTake::Stow(*Players[1].Body);
        }
        if (Started>=0)
            for (auto& Player:Players) if (Player.Voice) Player.Voice->Stop();
        Started=-1;
        return;
    }
    const bool Offline=FParse::Param(FCommandLine::Get(),TEXT("DeterministicAudio"))
        || FParse::Param(FCommandLine::Get(),TEXT("NonRealtimeAudio"));
    const double Now=Offline ? Owner.GetWorld()->GetTimeSeconds() : FPlatformTime::Seconds();
    const double Drift=Started<0 ? 0. : FMath::UnwindDegrees((Sample-SoundAt-Now+Started)*360./CampRules::SongLength);
    // Seek every voice together on a late join or a clock correction. Continuous
    // playback and the animation both wrap at the original PCM sample count.
    const bool Seek=Started<0 || (Trio && Bass && !Bass->IsPlaying()) || (Now-Started>1. && FMath::Abs(Drift)*CampRules::SongLength/360.>.115);
    for (auto& Player:Players)
    {
        if (Scene<0) Player.Take.Apply(*Player.Body,Sample);
        if (Scene>=0 && Player.Voice)
        {
            const double Gain=(.831+.071*FMath::SmoothStep(34.5,36.1,Scene))*
                FMath::SmoothStep(CampOpening::DuetAt,CampOpening::DuetAt+.14,Scene)*
                (1.-FMath::SmoothStep(46.,CampOpening::Dawn,Scene));
            Player.Voice->SetVolumeMultiplier(Gain);
        }
        if (Seek && Player.Voice && !(Trio && Bass)) Player.Voice->Play(float(Sample));
    }
    if (Seek)
    {
        if (Trio && Bass) StartBand(Owner,Players,*Bass,Sample);
        Started=Now;
        SoundAt=Sample;
    }
    LastSample=Sample;
#if !UE_BUILD_SHIPPING
    if (FParse::Param(FCommandLine::Get(),TEXT("DuetPeers")) && Elapsed>=Review+1)
    {
        ++Review;
        CAMP_LOG(Display,TEXT("DUET_SYNC epoch=%.4f sample=%.4f timestamp=%.4f"),
            Owner.DuetEpoch,Sample,FPlatformTime::Seconds());
    }
    Inspect(Owner);
#endif
}

#if !UE_BUILD_SHIPPING
void FCampConcert::Inspect(ACampState& Owner)
{
    FString Id;
    FString Directory;
    if (FParse::Param(FCommandLine::Get(),TEXT("MusicReview")) &&
        FParse::Value(FCommandLine::Get(),TEXT("MusicDir="),Directory) && ACampMode::TestWorld(Id))
    {
        const int32 Frame=Review++;
        if (Frame==0 && Owner.GetWorld()->AllowAudioPlayback())
            UAudioMixerBlueprintLibrary::StartRecordingOutput(&Owner,15.f);
        if (Frame>=0 && Frame<390)
            FScreenshotRequest::RequestScreenshot(Directory/FString::Printf(TEXT("%06d.png"),Frame),true,false);
        if (Frame==390)
        {
            if (Owner.GetWorld()->AllowAudioPlayback())
                UAudioMixerBlueprintLibrary::StopRecordingOutputToAnyPath(&Owner,EAudioRecordingExportType::WavFile,
                    TEXT("Music"),FPaths::ProjectSavedDir()/TEXT("Tests")/Id);
            UE_LOG(LogTemp,Display,TEXT("MUSIC_REVIEW complete"));
        }
        return;
    }
    if (!FParse::Param(FCommandLine::Get(),TEXT("DuetProof")) || !ACampMode::TestWorld(Id)) return;
    if (Review==0)
    {
        if (Owner.GetWorld()->AllowAudioPlayback()) UAudioMixerBlueprintLibrary::StartRecordingOutput(&Owner,10.f);
        ++Review;
    }
    if (Review<=4 && Elapsed>=Review*1.5f)
    {
        FScreenshotRequest::RequestScreenshot(FString::Printf(TEXT("Duet-%s-%d"),*Id,Review),true,false);
        CAMP_LOG(Display,TEXT("DUET proof frame=%d song=%.3f fiddle=%d banjo=%d"),Review,LastSample,
            int32(Players[0].Voice && Players[0].Voice->IsPlaying()),int32(Players[1].Voice && Players[1].Voice->IsPlaying()));
        ++Review;
    }
    if (Review==5 && Elapsed>7)
    {
        if (Owner.GetWorld()->AllowAudioPlayback())
            UAudioMixerBlueprintLibrary::StopRecordingOutputToAnyPath(&Owner,EAudioRecordingExportType::WavFile,
                TEXT("Duet"),FPaths::ProjectSavedDir()/TEXT("Tests")/Id);
        ++Review;
    }
    if (Elapsed>9) FPlatformMisc::RequestExit(false);
}
#endif
