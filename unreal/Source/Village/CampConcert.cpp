#include "CampConcert.h"
#include "TitleMusic.h"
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

// These exported joints are independent deltas from the bind mesh. Soften
// the upper body's heel-strike jolt once at load time. Filter around the
// loop in both directions so the arm swing stays in phase with the steps.
static void SoftenStride(const FString& Name,const TArray<FName>& Joints,TArray<FTransform3f>& Samples)
{
    const bool March=Name==TEXT("VillageMarch0") || Name==TEXT("VillageMarch1");
    if (!March && Name!=TEXT("VillageWalk0") && Name!=TEXT("VillageWalk1")) return;
    constexpr auto Walk=CampWardrobe::Clip(CampWardrobe::Gait::Walk);
    constexpr int32 Period=Walk.Frames, Radius=7;
    const int32 Start=March?0:Walk.First, Count=Joints.Num();
    const int32 End=Start+Period;
    if (Samples.Num()<(End+1)*Count) return;
    for (int32 I=0;I<Count;++I)
        if (!Samples[Start*Count+I].Equals(Samples[End*Count+I],.0001f)) return;
    static const FName Keep[]={TEXT("ThighL"),TEXT("ThighR"),TEXT("ShinL"),TEXT("ShinR"),
        TEXT("FootL"),TEXT("FootR"),TEXT("ToeL"),TEXT("ToeR"),TEXT("Instrument"),TEXT("Bow")};
#if !UE_BUILD_SHIPPING
    const bool Measure=FParse::Param(FCommandLine::Get(),TEXT("StrideProof"));
    auto Soles=[&]()
    {
        uint32 Stamp=0;
        for (int32 I=Start;I<=End;++I)
            for (int32 J=0;J<Count;++J)
                if (MakeArrayView(Keep).Contains(Joints[J]))
                    Stamp=FCrc::MemCrc32(&Samples[I*Count+J],sizeof(FTransform3f),Stamp);
        return Stamp;
    };
    const uint32 Footprint=Measure?Soles():0;
#endif
    FTransform3f Cycle[Period];
    for (int32 Joint=0;Joint<Count;++Joint)
    {
        if (MakeArrayView(Keep).Contains(Joints[Joint])) continue;
        auto At=[&](int32 I)->FTransform3f& { return Samples[(Start+I)*Count+Joint]; };
        for (int32 I=0;I<Period;++I) Cycle[I]=At(I);
        for (int32 I=0;I<Period;++I)
        {
            const auto Centre=Cycle[I].GetRotation();
            FQuat4f Turn(0.f,0.f,0.f,0.f);
            FVector3f Shift=FVector3f::ZeroVector;
            for (int32 J=-Radius;J<=Radius;++J)
            {
                const auto& Key=Cycle[(I+Period+J)%Period];
                const float Weight=float(Radius+1-FMath::Abs(J));
                const auto Q=Key.GetRotation();
                Turn+=Q*((Centre|Q)<0.f?-Weight:Weight);
                Shift+=Key.GetTranslation()*Weight;
            }
            At(I)=FTransform3f(Turn.GetNormalized(),Shift/float((Radius+1)*(Radius+1)));
        }
        At(Period)=At(0);
#if !UE_BUILD_SHIPPING
        if (Measure && Joints[Joint]==TEXT("Head"))
        {
            auto Jolt=[](const auto& Key)
            {
                float Peak=0;
                const FVector3f Crown(0,0,159);
                auto P=[&](int I){ return Key(I%Period).TransformPosition(Crown); };
                for (int I=0;I<Period;++I)
                    Peak=FMath::Max(Peak,(P(I)+P(I+2)-2.f*P(I+1)).Size());
                return Peak;
            };
            CAMP_LOG(Display,TEXT("STRIDE %s head %.4f to %.4f loop %d"),*Name,
                Jolt([&](int I){return Cycle[I];}),Jolt(At),int(At(Period).Equals(At(0))));
        }
#endif
    }
#if !UE_BUILD_SHIPPING
    if (Measure)
        CAMP_LOG(Display,TEXT("STRIDE %s lower body and props unchanged=%d"),*Name,int(Soles()==Footprint));
#endif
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
    if (Rate==60 && Count==33) SoftenStride(Name,Joints,Samples);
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
    // An optional tailoring copy must use exactly the original rig.
    auto TryFit=[&](const FString& Asset,FName Shape)
    {
        const FString FitPath=TEXT("/Game/Firelight/Villagers/")+Asset+TEXT("/")+Asset;
        if (!Mesh || !FPackageName::DoesPackageExist(FitPath)) return false;
        auto* Extra=LoadObject<USkeletalMesh>(nullptr,*(FitPath+TEXT(".")+Asset));
        if (!Extra || Extra->GetSkeleton()!=Mesh->GetSkeleton() || !Extra->FindMorphTarget(Shape)) return false;
        Mesh=Extra;
        return true;
    };
    if (Name==TEXT("Barnaby") && Model==TEXT("VillageHale"))
        TryFit(TEXT("WritingHale"),TEXT("PenGrip"));
    const bool Sleeves=Model==TEXT("VillageBramble") && TryFit(TEXT("TailoredBramble"),TEXT("SleeveFit"));    const bool Pet=Tortoise || Name==TEXT("Baxter") || Name==TEXT("ButtonsBilly") || Name==TEXT("SootTabby")
        || Name==TEXT("MeadowDoe") || Name==TEXT("MeadowBoar");
    const bool Painted=Pet || Name==TEXT("Ox") || Name==TEXT("Wagon") || Model==TEXT("Barnaby");
    auto* Mat=Painted ? CampScenery::Shader(Pet?TEXT("M_Friend"):
        Name==TEXT("Barnaby")?TEXT("M_Welcome"):TEXT("M_Pelt")) :
        LoadObject<UMaterialInterface>(nullptr,TEXT("/Game/Settlers/M_Weave.M_Weave"));
    if (Name==TEXT("VillageEzgi") && FPackageName::DoesPackageExist(TEXT("/Game/Settlers/M_Lamplight")))
        if (auto* Portrait=LoadObject<UMaterialInterface>(nullptr,TEXT("/Game/Settlers/M_Lamplight.M_Lamplight")))
            Mat=Portrait;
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
    if (Sleeves || (Name==TEXT("VillageEzgi") && Mesh->GetMorphTargets().Num()>6))
    {
        auto* Cloth=NewObject<UCampDrape>(&Owner);
        Cloth->SetSkinnedAssetAndUpdate(Mesh);
        if (!Sleeves) Cloth->Fit(FPaths::ProjectContentDir()/TEXT("Firelight/Tracks/VillageEzgiDrape.bin"));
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
            // A quiet line of dialogue should not discard the decoder.
            // Keep only the active voices on their shared clock.
            Wave->VirtualizationMode=EVirtualizationMode::PlayWhenSilent;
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
    if (Owner.GetWorld()->AllowAudioPlayback() && Players[1].Voice)
    {
        if (auto* Song=CampScenery::Sound(TEXT("FirstEmbers")))
        {
            SoloVoice=NewObject<UAudioComponent>(&Owner);
            SoloVoice->bAutoActivate=false;
            Song->VirtualizationMode=EVirtualizationMode::PlayWhenSilent;
            SoloVoice->SetSound(Song);
            SoloVoice->bOverrideAttenuation=true;
            SoloVoice->AttenuationOverrides=Players[1].Voice->AttenuationOverrides;
            SoloVoice->RegisterComponent();
        }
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
using CampBand::Show;
using CampBand::Tune;

// Location is part of the cue. Chopping wood, opening a panel or the
// listener stepping outside do not set the village clock.
Show Program(const FFamilyStory& Story)
{
    if (!Story.Campaign()) return Show::Session;
    if (Story.WaitingForWagon())
        return Story.Done(TEXT("first_load")) && !Story.Done(TEXT("road_stone"))?Show::Quiet:Show::Solo;
    if (Story.Day==4 && Story.Phase==FFamilyStory::Daytime)
    {
        const auto* Mark=Story.Current();
        if (Mark && Mark->Key==TEXT("hear_the_trio")) return Show::Porch;
    }
    if (Story.Music() || Story.Phase==FFamilyStory::Night || Story.Phase==FFamilyStory::Sleep)
        return CampBand::Evening(Story.Day);
    return Show::Quiet;
}

CampBand::Position Position(const ACampState& State,Show Set)
{
    if (Set==Show::Session) return {Tune::Together,State.MusicTime()};
    return CampBand::At(Set,State.StageTime()-State.DuetEpoch);
}

void FireSeat(int I,FVector& At,float& Facing)
{
    At=I==0?FVector(264,-100,0):FVector(264,48,0);
    Facing=I==0?164.f:194.f;
}

void PorchSeat(const FFamilyStory& Story,int I,FVector& At,float& Facing)
{
    const auto& Plan=FVillagePlan::Get();
    auto Hall=Plan.Lots.FindChecked(TEXT("band_house"));
    Hall.Facing+=Plan.Porch*Story.Town.Porch;
    const int Side=I==0?1:I==1?0:-1;
    At=Hall.Local(Hall.Depth*.5+104.-Side*Side*23.,Side*153.,0.);
    Facing=Hall.Facing-Side*16.f;
}

void Fiddle(FCampPerformer& Player,const FCampTake& Idle,double Time,double Clock)
{
    auto& Body=*Player.Body;
    const double Lift=CampBand::Fiddle(Time);
    if (Lift>=1. || !Idle.Count())
    {
        Player.Take.Apply(Body,Time);
        if (Lift<=0.) FCampTake::Stow(Body);
        return;
    }
    Idle.Apply(Body,FMath::Fmod(Clock,Idle.Length()));
    if (Lift<=0.)
    {
        FCampTake::Stow(Body);
        return;
    }
    // Bring bow and fiddle up in her hands. Both takes use absolute
    // joint deltas, so blend in the model's bind space.
    const auto& Rig=Body.GetSkinnedAsset()->GetRefSkeleton();
    const auto& Bind=Rig.GetRefBonePose();
    const auto Inverse=Bind[0].Inverse();
    for (int I=0;I<Player.Take.Count();++I)
    {
        const auto Name=Player.Take.NameOf(I);
        const int Bone=Rig.FindBoneIndex(Name);
        if (Bone<=0 || !Body.BoneSpaceTransforms.IsValidIndex(Bone)) continue;
        const auto Goal=Bind[Bone]*Bind[0]*Player.Take.At(I,Time)*Inverse;
        auto& Now=Body.BoneSpaceTransforms[Bone];
        if (Name==TEXT("Instrument") || Name==TEXT("Bow"))
        {
            const auto Travel=1.-Lift;
            Now=Goal;
            Now.AddToTranslation(Inverse.TransformVector({0.,-9.*Travel,-36.*Travel}));
            Now.SetScale3D(Goal.GetScale3D()*CampBand::Ease((Lift-.055)/.34));
        }
        else Now.BlendWith(Goal,float(Lift));
    }
    Body.MarkRefreshTransformDirty();
}

void PlaceVoice(UAudioComponent* Voice,FVector Feet,bool Porch,float Level)
{
    if (!Voice) return;
    Voice->SetWorldLocation(Feet+FVector(0,0,99));
    Voice->SetVolumeMultiplier(Level);
    // The song on the doorstep leads the player up the lane.
    Voice->AttenuationOverrides.FalloffDistance=Porch?10100.f:3600.f;
}

// Queue all the live parts against a single clock. Compensate a seek
// for the mixer lead, but start a fresh performance on its first sample.
void StartBand(ACampState& Owner,UAudioComponent* FiddleVoice,UAudioComponent* Banjo,
    UAudioComponent* Bass,double Sample,bool Fresh)
{
    UQuartzClockHandle* Clock=nullptr;
    if (FiddleVoice || Bass)
        if (auto* Quartz=UQuartzSubsystem::Get(Owner.GetWorld()); Quartz && Quartz->IsQuartzEnabled())
            Clock=Quartz->CreateNewClock(&Owner,TEXT("VillageFire"),FQuartzClockSettings{});
    FQuartzQuantizationBoundary Beat(EQuartzCommandQuantization::SixteenthNote,1.f,
        EQuarztQuantizationReference::TransportRelative,false);
    if (Clock)
    {
        Clock->StopClock(&Owner,true,Clock);
        const double Lead=Clock->GetDurationOfQuantizationTypeInSeconds(&Owner,Beat.Quantization);
        if (Lead<=0. || Sample+Lead>=CampRules::SongLength) Clock=nullptr;
        else if (!Fresh) Sample+=Lead;
    }
    if (Fresh) Sample=0.;
    for (auto* Voice:{FiddleVoice,Banjo,Bass})
    {
        if (!Voice) continue;
        if (Clock) Voice->PlayQuantized(&Owner,Clock,Beat,{},float(Sample));
        else Voice->Play(float(Sample));
    }
    if (Clock) Clock->StartClock(&Owner,Clock);
}
}

void FCampConcert::Cue(ACampState& Owner)
{
    if (!Owner.Story.Campaign()) return;
    const auto Set=Program(Owner.Story);
    if (Set==LastShow) return;
    LastShow=Set;
    if (Set==Show::Quiet) return;
    // A short count-in lets a connected guest receive the new epoch
    // before the first note. The host needs neither a renderer nor audio.
    Owner.DuetEpoch=Owner.StageTime()+CampBand::Lead;
    Owner.ForceNetUpdate();
    CAMP_LOG(Display,TEXT("BAND cue day=%d set=%d epoch=%.4f"),Owner.Story.Day,int(Set),Owner.DuetEpoch);
}

bool FCampConcert::BassTime(const ACampState& Owner,double& Time,FVector& Feet,float& Facing) const
{
    const auto Set=Program(Owner.Story);
    if (Set==Show::Porch) PorchSeat(Owner.Story,2,Feet,Facing);
    const auto Song=Position(Owner,Set);
    Time=Song.Time;
    return Song.Song==Tune::Together;
}

void FCampConcert::SeatAtHouse(ACampState& Owner,bool Playing)
{
    for (int I=0;I<2;++I)
    {
        if (!Playing)
        {
            if (Chairs[I]) Chairs[I]->SetVisibility(false);
            continue;
        }
        FVector Feet;
        float Facing;
        PorchSeat(Owner.Story,I,Feet,Facing);
        Players[I].Locate(Feet,Facing);
        if (!Chairs[I])
        {
            const bool Real=CampScenery::Model(TEXT("log_bench"))!=nullptr;
            FTransform Seat=Players[I].Body->GetComponentTransform();
            if (!Real)
            {
                Seat.AddToTranslation({0.,0.,22.});
                Seat.SetScale3D({1.21,.38,.44});
            }
            Chairs[I]=CampScenery::Piece(Owner,Real?TEXT("log_bench"):TEXT(""),Seat);
        }
        Chairs[I]->SetVisibility(true);
    }
}

void FCampConcert::Update(ACampState& Owner,float Dt,double Scene)
{
    if (!bReady || (Owner.GetNetMode()==NM_Client && !Owner.bHasTime)) return;
    // A long first asset load is not a settled clock sample.
    Elapsed+=FMath::Min(Dt,.1f);
    const auto& Story=Owner.Story;
    const auto* PC=Owner.GetWorld()->GetFirstPlayerController();
    const auto* Local=PC?Cast<ACamper>(PC->GetPawn()):nullptr;
    const auto Clock=Owner.StageTime();
    const bool Film=Scene>=0;
    const bool Solo=!Film && Story.WaitingForWagon();
    const bool Away=Solo && Story.Done(TEXT("first_load")) && !Story.Done(TEXT("road_stone"));
    const bool Building=!Film && Story.Posted()==TEXT("kitchen");
    const bool Talk=!Film && !Story.Music() && Local && (!Local->Chat.Brief.IsEmpty() || Story.Busy(Local->Slot));
    const auto Set=Film?Show::Film:Program(Story);
    const bool Porch=Set==Show::Porch;
    const bool Campaign=Story.Campaign() && !Film;
    const bool Interlude=Film && (Scene<CampOpening::DuetAt || Scene>=CampOpening::Dawn);
    auto Part=Film?CampBand::Position{Tune::Together,CampRules::FirstPhrase+Scene-CampOpening::DuetAt}:
        Position(Owner,Set);
    // A missing optional solo must not take the whole band with it.
    const bool SoloPart=Part.Song==Tune::Embers;
    if (SoloPart && !SoloVoice && Part.Time>=CampRules::SongLength) Part={};
    const double Sample=Part.Time;
    const bool Playing=Part.Song!=Tune::Break && !Interlude;
    const bool Rest=Talk || !Playing || Away;

    Players[0].Body->SetVisibility(!Solo);
    if (Solo) FCampTake::Stow(*Players[0].Body);
    if (!Film) Players[1].Body->SetVisibility(!Building);
    SeatAtHouse(Owner,Porch);
    if (!Film)
    {
        const auto* Cut=Talk?Story.Window(Local->Slot).Scene:nullptr;
        for (int I=0;I<2;++I)
        {
            const auto* Name=I?TEXT("Bramble"):TEXT("Clem");
            if ((Cut && Cut->Marks.Contains(Name)) || (I==0 && Solo) || (I==1 && Building)) continue;
            auto& Musician=Players[I];
            FVector Feet;
            float Facing;
            FireSeat(I,Feet,Facing);
            if (!Porch)
            {
                const auto Here=Campaign && Rest?Story.Teacher(Name):Feet;
                const bool Working=Away || FVector::DistSquared2D(Here,Feet)>100.*100.;
                if (Working && Standing.Count())
                {
                    // A job at the lanterns is a standing conversation.
                    // A finished job returns the same person to their bench.
                    Musician.Locate(Here,Away?-142:Facing);
                    Standing.Apply(*Musician.Body,FMath::Fmod(Clock,132./60));
                    if (const auto* Mark=Story.Current(); Away && Mark && Mark->Key==TEXT("first_wall") && !Talk)
                    {
                        const auto& Lot=FVillagePlan::Get().Lots[TEXT("cabin")];
                        const double Up=double(Mark->Score(1))/Mark->Need;
                        const auto Rail=Lot.WallLift(Up).TransformPosition({11.5,-74,151});
                        const auto Stance=Rail+FRotator(0,Lot.Facing,0).RotateVector({46.2,0,-Rail.Z});
                        Musician.Locate(Stance,Lot.Facing+180);
                        if (Lift.Length()>0.) Lift.Apply(*Musician.Body,Up*Lift.Length());
                    }
                    FCampTake::Stow(*Musician.Body);
                    continue;
                }
                Musician.Locate(Here,Facing);
            }
            if (Rest || (!I && SoloPart)) Listen(I,Clock);
            else if (!I) Fiddle(Musician,Seated[I],Sample,Clock);
            else
            {
                // Match the spacing and pickup in the solo with the same wrist
                // and fretting motion, leaving the sound at its recorded speed.
                const double Time=SoloPart && SoloVoice?FMath::Max(0.,(Sample-.17)*85./95.+.105):Sample;
                Musician.Take.Apply(*Musician.Body,Time);
            }
        }
    }

    auto& Smith=Owner.StoryScene.Smithy;
    auto* Bass=Smith.Tobin.Voice;
    const bool Trio=Smith.Playing && !Film && !SoloPart && Playing;
    auto Stop=[&]()
    {
        for (auto* Source:{Players[0].Voice,Players[1].Voice,SoloVoice,Bass})
            if (Source) Source->Stop();
        Started=-1;
        Current=Tune::Break;
    };
    if (!Playing || Owner.bWoodView || Building)
    {
        if (Started>=0) Stop();
#if !UE_BUILD_SHIPPING
        // The same fixed-rate capture can review a quiet workplace.
        if (FParse::Param(FCommandLine::Get(),TEXT("WorkshopProof"))) Inspect(Owner);
#endif
        return;
    }

    const double Age=Clock-Owner.DuetEpoch;
    const bool Group=Part.Song==Tune::Together;
    const double Epoch=Film?Owner.Opening.Epoch:Owner.DuetEpoch;
    if (LastEpoch!=Epoch || Current!=Part.Song || WithBass!=Trio)
    {
        if (Started>=0) Stop();
        WithBass=Trio;
        LastEpoch=Epoch;
    }
    // Count the mixer lead inside the network lead, not on top of it.
    if (Campaign && Age<(Group?-.125:0.)) return;
    // Free play resumes a saved position. Let the very first long
    // frame pass before seeking, or it can require a second audible cue.
    if (Set==Show::Session && Started<0 && Elapsed<.32f) return;
    // A late client can receive its first time sample before the models
    // have finished loading. Allow two more host samples before seeking.
    if (!Film && Started<0 && Owner.GetNetMode()==NM_Client && Elapsed<1.35f && Age>1.) return;

    auto* Banjo=SoloPart && SoloVoice?SoloVoice:Players[1].Voice;
    auto* Bow=Group?Players[0].Voice:nullptr;
    const float Gain=Film?float((.831+.071*FMath::SmoothStep(34.5,36.1,Scene))*
        FMath::SmoothStep(CampOpening::DuetAt,CampOpening::DuetAt+.14,Scene)*
        (1.-FMath::SmoothStep(46.,CampOpening::Dawn,Scene))):
        // The title shuffle replaces the duet preview (Nick, 2026-12-27).
        (Talk || (Owner.TitleTunes && Owner.TitleTunes->Active()))?0.f:Owner.BandLevel;
    PlaceVoice(Bow,Players[0].Body->GetComponentLocation(),Porch,Gain);
    PlaceVoice(Banjo,Players[1].Body->GetComponentLocation(),Porch,Gain*(Solo?.69f:1.f));
    if (Trio) PlaceVoice(Bass,Smith.Tobin.Body->GetComponentLocation(),Porch,.4f*Gain);

    const bool Offline=FParse::Param(FCommandLine::Get(),TEXT("DeterministicAudio"))
        || FParse::Param(FCommandLine::Get(),TEXT("NonRealtimeAudio"));
    const double Now=Offline?Owner.GetWorld()->GetTimeSeconds():FPlatformTime::Seconds();
    const double Drift=(Sample-SoundAt)-(Now-Started);
    const bool Missing=!Talk && (Film || Owner.BandLevel>.05f) && Banjo && !Banjo->IsPlaying() && Local &&
        FVector::DistSquared2D(Local->GetActorLocation(),Banjo->GetComponentLocation())<FMath::Square(Porch?9570.:3510.);
    // Ignore a single late packet. Only a persistent error should
    // interrupt the mixer. A new set still cues immediately.
    const bool Out=Missing || FMath::Abs(Drift)>.15;
    if (!Out || Started<0.) CheckAt=-1.;
    else if (CheckAt<0.) CheckAt=Now;
    const bool Correct=Out && CheckAt>=0. && Now-CheckAt>.74 && Now-Started>1.4;
    if (Started<0. || Correct)
    {
        if (Correct)
            CAMP_LOG(Display,TEXT("BAND correction day=%d drift=%.3f missing=%d offline=%d"),
                Story.Day,Drift,int(Missing),int(Offline));
        const bool Fresh=Campaign && Sample<.095;
        StartBand(Owner,Bow,Banjo,Trio?Bass:nullptr,Sample,Fresh);
        Started=Now;
        SoundAt=Fresh && Group && Age<0.?Age:Sample;
        Current=Part.Song;
        CheckAt=-1.;
        CAMP_LOG(Display,TEXT("BAND start day=%d set=%d tune=%d from=%.4f house=%d bass=%d solo=%d"),
            Story.Day,int(Set),int(Current),Fresh?0.:Sample,int(Porch),int(Trio),int(Banjo==SoloVoice && Banjo));
    }
    LastSample=Sample;
#if !UE_BUILD_SHIPPING
    if (FParse::Param(FCommandLine::Get(),TEXT("DuetPeers")) && Elapsed>=Review+1)
    {
        Review=FMath::FloorToInt(Elapsed);
        CAMP_LOG(Display,TEXT("DUET_SYNC epoch=%.4f sample=%.4f timestamp=%.4f"),
            Owner.DuetEpoch,Sample,FPlatformTime::Seconds());
        const auto& Body=*Players[0].Body;
        const int I=Body.GetSkinnedAsset()->GetRefSkeleton().FindBoneIndex(TEXT("Instrument"));
        const double Prop=Body.BoneSpaceTransforms.IsValidIndex(I)?Body.BoneSpaceTransforms[I].GetScale3D().GetMax():-1.;
        const auto P=Body.GetComponentLocation();
        const auto Q=Players[1].Body->GetComponentLocation();
        const auto R=Trio?Smith.Tobin.Body->GetComponentLocation():FVector::ZeroVector;
        const auto Sound=[](UAudioComponent* Voice){return int(Voice && Voice->IsPlaying());};
        CAMP_LOG(Display,TEXT("BAND sample=%.3f set=%d voices=%d%d%d prop=%.3f pitch=%.3f clem=%.1f,%.1f bramble=%.1f,%.1f bass=%.1f,%.1f"),
            Sample,int(Set),Sound(Banjo),Sound(Bow),Sound(Trio?Bass:nullptr),Prop,Banjo?Banjo->PitchMultiplier:0.f,
            P.X,P.Y,Q.X,Q.Y,R.X,R.Y);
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
        int32 Length=390;
        FParse::Value(FCommandLine::Get(),TEXT("MusicFrames="),Length);
        Length=FMath::Clamp(Length,30,1200);
        const int32 Frame=Review++;
        if (Frame==0 && Owner.GetWorld()->AllowAudioPlayback())
            UAudioMixerBlueprintLibrary::StartRecordingOutput(&Owner,Length/30.f+2.f);
        if (Frame>=0 && Frame<Length)
            FScreenshotRequest::RequestScreenshot(Directory/FString::Printf(TEXT("%06d.png"),Frame),true,false);
        if (Frame==Length)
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
