#include "Camp.h"
#include "CampScenery.h"
#include "Components/SkeletalMeshComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/World.h"
#include "Engine/SkeletalMesh.h"

void ACamper::Swing_Implementation(FVector Target,bool Tree,float Scale,float Height,double Start)
{
    const auto* State=GetWorld()->GetGameState<ACampState>();
    if (!State) return;
    const bool Same=Tree==bAxe && Start-StrokeAt<.91;
    if (!Same) StrokeBegan=Start;
    bWhistle=false;
    StrokeAt=Start;
    WorkYaw=(Target-GetActorLocation()).Rotation().Yaw;
    bAxe=Tree;
    if (!CampScenery::Visible(*this)) return;
    const int32 BodyId=CampWardrobe::IsPortrait(LookId)?0:1;
    // Each calibrated take is a bank of 42-frame swings spaced 2 cm
    // apart in height. The server picks the same target for every view.
    const int Bank=BodyId*2+int(!Tree);
    const int Count=Tree?25:49;
    const int First=Tree?56:60;
    constexpr int Frames=42;
    constexpr double Rate=60.;
    if (StrokeBank!=Bank)
    {
        auto Poses=MakeShared<FCampTake>();
        const FString Name=FString(Tree?TEXT("Chop"):TEXT("Mine"))+FString::FromInt(BodyId);
        auto Load=[&](const FString& Key)
        {
            return Poses->Read(Key) && FMath::Abs((Count*Frames-1)/Rate-Poses->Length())<.0001;
        };
        if (Load(TEXT("Power")+Name) || Load(Name))
        {
            WorkPose=MoveTemp(Poses);
            StrokeBank=Bank;
        }
        else StrokeBank=INDEX_NONE;
    }
    StrokeOffset=0;
    if (StrokeBank!=INDEX_NONE)
    {
        const int Clip=FMath::Clamp(FMath::RoundToInt((Height-First)*.5f),0,Count-1);
        StrokeOffset=Clip*Frames/Rate;
    }
    else
    {
        const int32 Size=Tree?(Scale<.93?0:Scale>1.18?2:1):(Scale<.85?0:Scale>1.28?2:1);
        const int32 Id=BodyId*6+(Tree?0:3)+Size;
        if (!ToolPoses[Id])
        {
            auto Pose=MakeShared<FCampTake>();
            if (Pose->Read(FString::Printf(TEXT("Stroke%02d"),Id)) && FMath::Abs(Pose->Length()-.68333)<.01)
                ToolPoses[Id]=Pose;
        }
        WorkPose=ToolPoses[Id];
    }
    const TCHAR* Prop=Tree?TEXT("felling_axe"):TEXT("iron_pick");
    if (!Implement)
    {
        Implement=NewObject<UStaticMeshComponent>(this);
        Implement->SetupAttachment(GetMesh());
        Implement->SetCollisionProfileName(TEXT("NoCollision"));
        Implement->SetVisibility(false);
        Implement->RegisterComponent();
    }
    if (!Same || !Implement->GetStaticMesh()) CampScenery::Dress(*Implement,Prop);
}

void ACamper::AnimateTool(float Dt)
{
    auto* State=GetWorld()->GetGameState<ACampState>();
    if (!State || StrokeAt<0) return;
    const double Now=State->StageTime();
    const double Elapsed=FMath::Max(0.,Now-StrokeAt);
    // A trailing gather animation must release both hands before DressBlade.
    if (bInWood || Elapsed>.96)
    {
        StrokeAlpha=0;
        StrokeAt=-100;
        if (bGripClosed)
        {
            GetMesh()->SetMorphTarget(TEXT("CraftGrip"),0.f);
            bGripClosed=false;
        }
        if (Implement) Implement->SetVisibility(false);
        return;
    }
    if (Elapsed<.56 && (HasAuthority() || IsLocallyControlled()))
        SetActorRotation(FMath::RInterpConstantTo(GetActorRotation(),FRotator(0,WorkYaw,0),Dt,1020.f));
    if (!bWhistle && Elapsed>.196)
    {
        bWhistle=true;
        if (Elapsed<.34) CampScenery::Play(*this,TEXT("swing_1"),GetActorLocation(),.42f,bAxe?.91f:1.04f);
    }
    if (!Implement || !WorkPose) return;
    StrokeTime=FMath::Min(Elapsed,41./60.);
    StrokeAlpha=FMath::SmoothStep(0.,.148,Now-StrokeBegan)*(1.-FMath::SmoothStep(.733,.94,Elapsed));
    auto* Model=GetMesh()->GetSkeletalMeshAsset();
    if (Model && Model->FindMorphTarget(TEXT("CraftGrip")))
    {
        GetMesh()->SetMorphTarget(TEXT("CraftGrip"),StrokeAlpha);
        bGripClosed=true;
    }
}

void ACamper::ToolFrame(const FCampTake& Take,FTransform Pose,float Weight)
{
    if (!Implement || &Take!=WorkPose.Get() || StrokeAt<0 || HelpBlend>0) return;
    const double Reveal=FMath::SmoothStep(.65f,.945f,Weight);
    Implement->SetVisibility(Reveal>.02);
    // Grow the shaft about the left hand, never around the butt of the tool.
    Pose.AddToTranslation(Pose.GetUnitAxis(EAxis::X)*10.6*(1.-Reveal));
    Pose.SetScale3D(FVector(FMath::Max(.002,Reveal)));
    Implement->SetRelativeTransform(Pose);
}
