#include "Camp.h"
#include "CampScenery.h"
#include "Workshop.h"
#include "LaterDays.h"
#include "EngineUtils.h"
#include "GameFramework/PlayerController.h"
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
    bool Prepare(ACamper& Player,const FFamilyStory& Story,double Time,bool Portrait)
    {
        const int32 Seat=Player.Slot;
        const auto& Bag=Story.Forge.Bag(Seat);
        const auto& Plan=FVillagePlan::Get();
        const auto* Mark=Story.Current();
        const bool Helping=Mark && (Story.Hands&(1<<(Seat-1)));
        const bool Hone=Helping && Mark->Key==TEXT("sharpen");
        if (Bag.Holding || Hone)
        {
            auto& Tools=Player.Workshop;
            if (Tools && (Tools->Pose.Job==FBenchPose::Hone)!=Hone)
            {
                Tools->Clear();
                Tools.Reset();
            }
            Clip=TEXT("Pump");
            if (!Tools)
            {
                Tools=MakeShared<FWorkshopHands>();
                // Keep the first worker at the fixed anvil. Give subsequent
                // hammers their own stake rather than piling the meshes up.
                if (Bag.Holding)
                {
                    uint32 Used=0;
                    for (TActorIterator<ACamper> It(Player.GetWorld());It;++It)
                        if (*It!=&Player && It->Workshop && It->Workshop->Pose.Job==FBenchPose::Hammer)
                            Used|=1u<<It->Workshop->Station;
                    while (Used&(1u<<Tools->Station)) ++Tools->Station;
                }
            }
            if (Bag.Holding)
            {
                const auto& Plot=Plan.Lots.FindChecked(TEXT("forge"));
                // Each smith has the hero anvil in their own close-up.
                // Bystanders see the line of helpers working in parallel.
                const int32 N=Player.IsLocallyControlled()?0:Tools->Station;
                const double X=N?441.+186.*((N-1)/4):278.;
                const double Y=N?-168.+110.*((N-1)%4):-93.;
                Feet=Plot.Local(X+76,Y+15,0);
                Yaw=Plot.Facing+180.;
                Eye=Plot.Local(X+229,Y-304,180);
                Focus=Plot.Local(X+36,Y,119);
                Frame=Tools->Strike(Bag,Time,Workshop::Top(),N!=0);
            }
            else
            {
                const auto P=LaterDays::Grindstone();
                Feet=P+FVector(48.5,0,0);
                Yaw=180;
                Eye=P+FVector(-284,109,199);
                Focus=P+FVector(12,22,99);
                Frame=Tools->Sharpen(Time);
            }
            return true;
        }
        if (!Helping || (Mark->Key!=TEXT("bellows") && (Seat!=1 || !Player.IsLocallyControlled()))) return false;
        const auto* Task=FStoryBook::Get().Task(Mark->Key);
        if (!Task || Task->Kind!=TEXT("together")) return false;
        const double Done=double(Mark->Score(1))/Mark->Need;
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
            Frame=Workshop::Stroke(Time);
            Eye=Plot->Local(531,-214,223);
            Focus=Plot->Local(283,56,99);
        }
        else return false;
        return true;
    }
};
}

void ACamper::LendHands(float Dt)
{
    if (Slot<1 || !CampScenery::Visible(*this)) return;
    const auto* State=GetWorld()->GetGameState<ACampState>();
    if (!State || (!State->Story.Hands && HelpBlend<=0 && !State->Story.Forge.Bag(Slot).Holding)) return;
    // A shared bellows or grindstone has one working position opposite
    // Tobin. Show the operator in the local shot, or the first helper to
    // a bystander. No camera changes for the bystander.
    bool OnHandle=true;
    if (State->Story.Hands && !IsLocallyControlled())
    {
        const int32 Mask=State->Story.Hands;
        OnHandle=(Mask&-Mask)==(1<<(Slot-1));
        if (OnHandle)
            if (const auto* Local=Cast<ACamper>(GetWorld()->GetFirstPlayerController() ?
                GetWorld()->GetFirstPlayerController()->GetPawn() : nullptr))
                OnHandle=Local->Slot<=0 || !(Mask&(1<<(Local->Slot-1)));
    }
    auto* MeshPart=GetMesh();
    auto* Model=MeshPart->GetSkeletalMeshAsset();
    const bool Portrait=CampWardrobe::IsPortrait(LookId);
    FStance Stand;
    bool Active=Model && !bInWood && !InOpening() && !FitView && StrokeAt<0 &&
        (OnHandle || State->Story.Forge.Bag(Slot).Holding) &&
        Stand.Prepare(*this,State->Story,State->StageTime(),Portrait);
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
    if (!Active && HelpBlend<=0)
    {
        if (Workshop) { Workshop->Clear(); Workshop.Reset(); }
        return;
    }
    HelpBlend=FMath::Clamp(HelpBlend+Dt*(Active?3.25f:-4.5f),0.f,1.f);
    const float Weight=FMath::SmoothStep(0.f,1.f,HelpBlend);
    // Pose the rendered character only. Interaction bounds, collision,
    // saved position and the player's own view direction never move.
    const FTransform Standing(FRotator(0,-90,0),FVector(0,0,-92));
    const FTransform Goal=HelpStand.GetRelativeTransform(GetActorTransform());
    FTransform Display;
    Display.Blend(Standing,Goal,Weight);
    MeshPart->SetRelativeLocationAndRotation(Display.GetTranslation(),Display.GetRotation());
    if (Workshop && Weight<=0) { Workshop->Clear(); Workshop.Reset(); }
    if (Model && !bGripClosed && Model->FindMorphTarget(TEXT("CraftGrip")))
        MeshPart->SetMorphTarget(TEXT("CraftGrip"),Workshop?FMath::SmoothStep(.14f,.79f,Weight):Weight);
}

bool ACamper::WorkshopCamera(FMinimalViewInfo& Out)
{
    if (HelpBlend<=0) return false;
    const float Weight=FMath::SmoothStep(0.f,1.f,HelpBlend);
    // A second worker may be standing between the lens and the tool.
    // Use the same per-view hide list as the pet shot. CalcCamera clears
    // it before the next frame, even on an interruption or teleport.
    if (Weight>.08f && HelpClip.StartsWith(TEXT("SupportPump")))
        if (auto* PC=Cast<APlayerController>(GetController()))
            for (TActorIterator<ACamper> It(GetWorld());It;++It)
            {
                if (*It==this || PC->HiddenActors.Contains(*It)) continue;
                const auto At=It->GetMesh()->GetComponentLocation();
                if (FVector::DistSquared2D(At,HelpFocus)>FMath::Square(510.)) continue;
                PC->HiddenActors.Add(*It);
                ShotHidden.Add(*It);
            }
    Out.Location=FMath::Lerp(Out.Location,HelpEye,Weight);
    const auto Aim=(HelpFocus-HelpEye).Rotation().Quaternion();
    Out.Rotation=FQuat::Slerp(Out.Rotation.Quaternion(),Aim,Weight).Rotator();
    Out.FOV=FMath::Lerp(Out.FOV,51.f,Weight);
    return true;
}
