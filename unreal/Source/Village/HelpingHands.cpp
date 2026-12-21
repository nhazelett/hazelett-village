#include "Camp.h"
#include "CampScenery.h"
#include "Components/SkeletalMeshComponent.h"
#include "Engine/SkeletalMesh.h"
#include "Engine/World.h"

namespace
{
struct FStance
{
    FString Clip;
    FVector Feet, Eye, Focus;
    double Yaw=0, Frame=0;

    // World-space contacts use the same pivots as the moving props. The
    // two fitted rigs have different reaches, accounted for in their takes.
    bool Prepare(const FFamilyStory& Story,double Time,bool Portrait)
    {
        const auto* Mark=Story.Current();
        if (!Mark || !(Story.Hands&1)) return false;
        const auto* Task=FStoryBook::Get().Task(Mark->Key);
        if (!Task || Task->Kind!=TEXT("together")) return false;
        const double Done=double(Mark->Score(1))/Mark->Need;
        const auto& Plan=FVillagePlan::Get();
        if (Mark->Key==TEXT("push_cart"))
        {
            Clip=TEXT("Cart");
            const auto At=Task->Place.Point+FVector(-159-143*Done,-174,0);
            Feet=At+FVector(162+(Portrait?53.4:59.9),58,0);
            Yaw=180;
            Frame=Done;
            Eye=At+FVector(472,440,191);
            Focus=At+FVector(118,-35,108);
            return true;
        }
        const auto* Plot=Plan.Lots.Find(Task->Place.Lot);
        if (!Plot) return false;
        Yaw=Plot->Facing+180.;
        const double D=Plot->Depth*.5;
        if (Mark->Key==TEXT("first_wall"))
        {
            Clip=TEXT("Cabin");
            Feet=Plot->WallLift(Done).TransformPosition({11.5,74,151})+
                FRotator(0,Plot->Facing,0).RotateVector({Portrait?41.6:46.2,0,0});
            Feet.Z=0;
            Frame=Done;
            Eye=Plot->Local(D+411,424,192);
            Focus=Plot->Local(D+82,5,92);
        }
        else if (Mark->Key==TEXT("steady_wall"))
        {
            Clip=TEXT("Hale");
            Feet=Plot->Local(D+11.5+(Portrait?45.:55.),-52,0);
            Frame=FMath::Clamp(Story.Town.Crooked*.001*Plan.Lean/12.,0.,1.);
            Eye=Plot->Local(D+428,-302,182);
            Focus=Plot->Local(D+50,30,103);
        }
        else if (Mark->Key==TEXT("bellows"))
        {
            Clip=TEXT("Pump");
            Feet=Plot->Local(286+(Portrait?45.6:48.9),-5,0);
            Frame=.5+.5*FMath::Cos(Time*7.);
            Eye=Plot->Local(604,382,206);
            Focus=Plot->Local(305,37,98);
        }
        else return false;
        return true;
    }
};
}

void ACamper::LendHands(float Dt)
{
    if (Slot!=1 || !IsLocallyControlled() || !CampScenery::Visible(*this)) return;
    const auto* State=GetWorld()->GetGameState<ACampState>();
    if (!State || (!State->Story.Hands && HelpBlend<=0)) return;
    auto* MeshPart=GetMesh();
    auto* Model=MeshPart->GetSkeletalMeshAsset();
    const bool Portrait=CampWardrobe::IsPortrait(LookId);
    FStance Stand;
    bool Active=Model && !bInWood && !InOpening() && !FitView && StrokeAt<0 &&
        Stand.Prepare(State->Story,State->StageTime(),Portrait);
    if (Active)
    {
        const FString Take=TEXT("Support")+Stand.Clip+(Portrait?TEXT("0"):TEXT("1"));
        if (HelpClip!=Take)
        {
            HelpClip=Take;
            HelpPose=MakeShared<FCampTake>();
            if (!HelpPose->Read(Take)) HelpPose.Reset();
        }
        Active=HelpPose && HelpPose->Length()>0.;
        if (Active)
        {
            HelpFrame=Stand.Frame*HelpPose->Length();
            HelpStand=FTransform(FRotator(0,Stand.Yaw-90,0),Stand.Feet);
            HelpEye=Stand.Eye;
            HelpFocus=Stand.Focus;
        }
    }
    if (!Active && HelpBlend<=0) return;
    HelpBlend=FMath::Clamp(HelpBlend+Dt*(Active?3.25f:-4.5f),0.f,1.f);
    const float Weight=FMath::SmoothStep(0.f,1.f,HelpBlend);
    // Pose the rendered character only. Interaction bounds, collision,
    // saved position and the player's own view direction never move.
    const FTransform Standing(FRotator(0,-90,0),FVector(0,0,-92));
    const FTransform Goal=HelpStand.GetRelativeTransform(GetActorTransform());
    FTransform Display;
    Display.Blend(Standing,Goal,Weight);
    MeshPart->SetRelativeLocationAndRotation(Display.GetTranslation(),Display.GetRotation());
    if (Model && !bGripClosed && Model->FindMorphTarget(TEXT("CraftGrip")))
        MeshPart->SetMorphTarget(TEXT("CraftGrip"),Weight);
}

bool ACamper::WorkshopCamera(FMinimalViewInfo& Out) const
{
    if (HelpBlend<=0) return false;
    const float Weight=FMath::SmoothStep(0.f,1.f,HelpBlend);
    Out.Location=FMath::Lerp(Out.Location,HelpEye,Weight);
    const auto Aim=(HelpFocus-HelpEye).Rotation().Quaternion();
    Out.Rotation=FQuat::Slerp(Out.Rotation.Quaternion(),Aim,Weight).Rotator();
    Out.FOV=FMath::Lerp(Out.FOV,51.f,Weight);
    return true;
}
