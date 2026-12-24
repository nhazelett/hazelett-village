#include "LotWork.h"
#include "VillageSquare.h"
#include "Camp.h"
#include "CampJournal.h"
#include "CampScenery.h"
#include "Camera/CameraTypes.h"
#include "Components/MeshComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/World.h"
#include "GameFramework/PlayerController.h"
#include "Materials/MaterialInstanceDynamic.h"

// A short, local overlap between two views of the same lot. Nothing
// here owns the building, the player's input, the clock or collision.
struct FLotReveal
{
    struct FTurn
    {
        double Start=-1.,Queued=0.;
        double Width=0.;
        bool Uncovered=false,Chimed=false;
        TArray<TWeakObjectPtr<UMeshComponent>> Old;
        TArray<TWeakObjectPtr<UStaticMeshComponent>> Dust,Chips;
    };
    TMap<FString,FTurn> Changes;
    FString Shot;
    FVector StartAt=FVector::ZeroVector;
    FRotator Aim=FRotator::ZeroRotator;
    double Side=0.,EaseOut=-1.;
};

namespace
{
constexpr double SwapTime=.36;
constexpr double Duration=2.72;

ACamper* Observer(ACampState& State)
{
    auto* PC=State.GetWorld()->GetFirstPlayerController();
    return PC && PC->IsLocalController()?Cast<ACamper>(PC->GetPawn()):nullptr;
}

bool Watch(const ACamper& Player)
{
    return !Player.bInWood && !Player.InOpening() && !Player.bJournal &&
        !Player.bFence && !Player.HasBowOut() && !Player.InLesson &&
        Player.TalkBlend<=0.f && Player.GetVelocity().Size2D()<29.;
}

void Puff(ACampState& State,const FPlot& Plot,FLotReveal::FTurn& Turn)
{
    auto Make=[&](const TCHAR* Shape,const TCHAR* Dye)
    {
        auto* M=CampScenery::Shape(State,Shape,Plot.Centre,FVector(.01),Dye,FRotator::ZeroRotator,false);
        M->SetMobility(EComponentMobility::Movable);
        M->SetCastShadow(false);
        return M;
    };
    if (auto* Mist=CampScenery::Shader(TEXT("M_HearthWisp")))
        for (int I=0;I<40;++I)
        {
            auto* Part=Make(TEXT("Sphere"),TEXT("d7af82"));
            auto* Mat=Part->CreateDynamicMaterialInstance(0,Mist);
            Mat->SetVectorParameterValue(TEXT("Tint"),FLinearColor(.68f,.46f,.24f)*(.89f+.06f*(I%5)));
            Turn.Dust.Add(Part);
        }
    for (int I=0;I<18;++I)
        Turn.Chips.Add(Make(TEXT("Cube"),I%3?TEXT("eba35a"):TEXT("f5ce85")));
}

void Flourish(const FPlot& Plot,const FLotReveal::FTurn& Turn,double T)
{
    const auto W=Turn.Width,D=Plot.Depth*.5;
    for (int I=0;I<Turn.Dust.Num();++I)
    {
        auto* Mist=Turn.Dust[I].Get();
        if (!Mist) continue;
        const int K=I%8,Row=I/8;
        const auto V=(K-3.5)/3.5;
        const auto Age=T-(.011*K+.025*Row);
        if (Age>1.61 || Age<0.)
        {
            Mist->SetVisibility(false);
            continue;
        }
        Mist->SetVisibility(true);
        const double S=FMath::SmoothStep(0.,.23,Age);
        const double Cloud=1.-FMath::SmoothStep(.22,.92+.19*(I%4),Age);
        const bool Side=Row==4;
        const auto Wave=FMath::Sin(19.*I);
        const auto A=Side?D*V:D+22.+47.*Age+Wave*17.;
        const auto B=Side?-(W+24.+Age*62.):(W+Age*76.)*V*(Row==3?.64:1.)+Wave*14.;
        const auto H=(Side?88.:21.+Row*104.)+Age*(61.+Wave*24.)+Wave*17.;
        Mist->SetWorldLocation(Plot.Local(A,B,H));
        const auto R=(1.72+.61*Age+.27*Wave)*FMath::Max(.02,S);
        Mist->SetWorldScale3D(FVector(1.04,1.24+.18*FMath::Cos(I*3.),1.06)*R);
        auto* Mat=Cast<UMaterialInstanceDynamic>(Mist->GetMaterial(0));
        Mat->SetScalarParameterValue(TEXT("Density"),(.74+.09*Wave)*Cloud*S);
    }
    for (int I=0;I<Turn.Chips.Num();++I)
    {
        auto* Bit=Turn.Chips[I].Get();
        if (!Bit) continue;
        const double Age=T-.18-(I%5)*.047;
        const double H=32.+(I%4)*39.+Age*(179.+19*(I%9))-490.*Age*Age;
        const bool Fly=Age>0 && H>6.;
        Bit->SetVisibility(Fly);
        if (!Fly) continue;
        Bit->SetWorldLocationAndRotation(Plot.Local(D+43.+Age*(161.-4.*I),
            (W+77.*Age)*FMath::Sin(15.3*I),H),FRotator(I*80+Age*533.,I*67+Age*423.,Age*227.));
        Bit->SetWorldScale3D(FVector(.045+.021*(I%5),.024,.015)*FMath::SmoothStep(6.,42.,H));
    }
}

void StartTurn(ACampState& State,const FPlot& Plot,const ACamper* Player,
    FLotReveal& Cue,FLotReveal::FTurn& Turn)
{
    const auto& Id=Plot.Id;
    Turn.Start=State.GetWorld()->GetTimeSeconds();
    Puff(State,Plot,Turn);
    CampScenery::Play(State,TEXT("chop_2"),Plot.Door,.74f,.84f);
    const auto Here=Player->GetActorLocation();
    const auto Offset=FRotator(0,Plot.Facing,0).UnrotateVector(Here-Plot.Centre);
    const auto Toward=(Plot.Centre-Here).GetSafeNormal2D();
    if (Cue.Shot.IsEmpty() && Watch(*Player) && Offset.X>0 &&
        FVector::DotProduct(Toward,Player->GetControlRotation().Vector())>.2 &&
        FVector::DistSquared2D(Here,Plot.Door)<720.*720.)
    {
        Cue.Shot=Id;
        Cue.StartAt=Here;
        Cue.Aim=Player->GetControlRotation();
        Cue.Side=Offset.Y>0.?1.:-1.;
        Cue.EaseOut=-1.;
    }
    CAMP_LOG(Display,TEXT("LOT reveal %s camera=%d"),*Id,int(Cue.Shot==Id));
}

template<typename T> void ClearParts(TArray<TWeakObjectPtr<T>>& Parts)
{
    for (auto& P:Parts) if (P.IsValid()) P->DestroyComponent();
    Parts.Reset();
}
}

void FLotScene::Reveal(ACampState& State,const FString& Id)
{
    // The optional story cue and the automatic stage change may both
    // arrive. Neither a duplicate cue nor the first snapshot should replay it.
    const auto* Prior=Drawn.Find(Id);
    if (!Prior || Prior->Done) return;
    const auto* Lot=State.Story.Sites.Find(Id);
    const auto Now=State.GetWorld()->GetTimeSeconds();
    if (!Lot || !LotWork::Finished(*Lot) || !State.Story.Campaign() ||
        !CampScenery::Visible(State) || LastVisit<0 || Now-LastVisit>.75 ||
        (Raising && Raising->Changes.Contains(Id))) return;
    const auto& Plot=Lot->Plot();
    const auto* Player=Observer(State);
    if (!Player || Player->bInWood || FVector::DistSquared2D(Player->GetActorLocation(),Plot.Centre)>3200.*3200.) return;

    if (!Raising) Raising=MakeShared<FLotReveal>();
    auto& Turn=Raising->Changes.Add(Id);
    Turn.Queued=Now;
    Turn.Width=Plot.Width*.5;
}

bool LotWork::Retain(FLotScene& Scene,const FString& Id,UMeshComponent& Part)
{
    if (Scene.Raising)
        if (auto* Turn=Scene.Raising->Changes.Find(Id); Turn && !Turn->Uncovered)
        {
            Turn->Old.Add(&Part);
            return true;
        }
    return false;
}

void LotWork::Update(ACampState& State,FLotScene& Scene)
{
    const auto Now=State.GetWorld()->GetTimeSeconds();
    const bool Away=Now-Scene.LastVisit>.75;
    Scene.LastVisit=Now;
    if (!Scene.Raising) return;
    auto& Cue=*Scene.Raising;
    for (auto It=Cue.Changes.CreateIterator();It;++It)
    {
        const auto& Id=It.Key();
        const auto& Plot=FVillagePlan::Get().Lots.FindChecked(Id);
        auto& Turn=It.Value();
        // A choice can open the mayor's closing line on the very same
        // tick. Wait out that close-up on this client only. A dedicated
        // construction view can keep its own angle over the same effect.
        bool Skip=Away;
        if (Turn.Start<0.)
        {
            const auto* Player=Observer(State);
            const bool Talking=Player && (State.Story.Busy(Player->Slot) ||
                Player->InLesson || Player->TalkBlend>.01f);
            Skip|=!Player || FVector::DistSquared2D(Player->GetActorLocation(),Plot.Centre)>3200.*3200.;
            if (!Skip && !Talking && Now-Turn.Queued>=.05)
                StartTurn(State,Plot,Player,Cue,Turn);
        }
        const auto T=Skip?Duration:Turn.Start<0.?-1.:Now-Turn.Start;
        if (!Turn.Uncovered)
        {
            Turn.Uncovered=T>=SwapTime;
            const FName Tag(*Id);
            for (auto& Part:Scene.Parts)
                if (Part.IsValid() && Part->ComponentHasTag(Tag))
                    Part->SetVisibility(Turn.Uncovered);
            if (Turn.Uncovered)
            {
                if (T<1.) CampScenery::Play(State,TEXT("earth_2"),Plot.Door,.89f,.73f);
                if (T<Duration) CAMP_LOG(Display,TEXT("LOT settled %s %.3f"),*Id,T);
            }
        }
        // Keep the roof behind the veil while the new mesh reaches the renderer.
        if (T>=SwapTime+.115 && Turn.Old.Num()) ClearParts(Turn.Old);
        if (T<0.) continue;
        if (!Turn.Chimed && T>.76 && T<1.1)
        {
            Turn.Chimed=true;
            CampScenery::Play(State,TEXT("ValeChime"),Plot.Door,.59f,1.08f);
        }
        if (T<1.9) Flourish(Plot,Turn,T);
        else
        {
            ClearParts(Turn.Dust);
            ClearParts(Turn.Chips);
        }
        if (T>=Duration)
        {
            if (Id==Cue.Shot) Cue.Shot.Reset();
            It.RemoveCurrent();
        }
    }
    if (Cue.Changes.IsEmpty()) Scene.Raising.Reset();
}

void LotWork::Frame(ACampState& State,ACamper& Viewer,FMinimalViewInfo& View)
{
    auto& Cue=*State.StoryScene.Village.Raising;
    const auto* Turn=Cue.Changes.Find(Cue.Shot);
    if (!Turn || Turn->Start<0.) return;
    const double T=State.GetWorld()->GetTimeSeconds()-Turn->Start;
    if (T<0. || T>=Duration) return;
    if (Cue.EaseOut<0. && (!Watch(Viewer) || !Viewer.GetControlRotation().Equals(Cue.Aim,5.) ||
        FVector::DistSquared2D(Viewer.GetActorLocation(),Cue.StartAt)>12.*12.))
        Cue.EaseOut=T;
    const double Manual=Cue.EaseOut<0.?1.:1.-FMath::SmoothStep(0.,.21,T-Cue.EaseOut);
    const double Mix=Manual*FMath::SmoothStep(0.,.42,T)*(1.-FMath::SmoothStep(1.96,Duration,T));
    if (Mix<.0001) return;
    if (Mix>.12 && State.Story.Phase==FFamilyStory::Daytime) Viewer.bStoryShot=true;
    const auto& Plot=FVillagePlan::Get().Lots.FindChecked(Cue.Shot);
    const double Drift=FMath::SmoothStep(0.,Duration,T);
    const double W=Turn->Width;
    const double Angle=Cue.Side*(.36-.28*Drift);
    const double H=Cue.Shot==TEXT("kitchen")?165.:W>300.?248.:201.;
    const double Radius=Plot.Depth*.5+FMath::Max(991.,W*4.6)+96.*Drift;
    auto Eye=Plot.Local(Radius*FMath::Cos(Angle),Radius*FMath::Sin(Angle),H+68.+133.*Drift);
    auto Target=Plot.Local(23,0,H-36.+15.*Drift);
    if (Cue.Shot==TEXT("town_hall"))
    {
        // Track up the new aisle, between the market and the cottage.
        Eye=Plot.Local(1690.+120.*Drift,-535.+254.*Drift,548.+286.*Drift);
        Target=Plot.Local(26,0,313.+21.*Drift);
    }
    else if (Cue.Shot==TEXT("pavilion") && VillageSquare::ClearRear(State))
    {
        Eye=Plot.Local(1610.+238.*Drift,408.-420.*Drift,532.+587.*Drift);
        Target=Plot.Local(VillageSquare::Rear*.72,0,377.);
    }
    View.Location=FMath::Lerp(View.Location,Eye,Mix);
    View.Rotation=FQuat::Slerp(View.Rotation.Quaternion(),(Target-Eye).Rotation().Quaternion(),Mix).Rotator();
    View.FOV=FMath::Lerp(View.FOV,64.5f,float(Mix));
}
