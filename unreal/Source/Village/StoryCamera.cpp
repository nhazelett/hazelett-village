#include "Camp.h"
#include "LaterDays.h"
#include "Components/PoseableMeshComponent.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "GameFramework/PlayerController.h"

namespace
{
FCampPerformer* Speaker(ACampState& State,const FString& Name)
{
    auto& Scene=State.StoryScene;
    if (Name==TEXT("Mayor Hale")) return &Scene.OpeningDays.Mayor;
    if (Name==TEXT("Tobin")) return &Scene.Smithy.Tobin;
    if (Name==TEXT("Wren")) return &Scene.Hunting.Wren;
    if (Name==TEXT("Hazel")) return &Scene.Garden.Hazel;
    if (Name==TEXT("Mags")) return &Scene.Kitchen.Mags;
    if (Name==TEXT("Bramble")) return &State.Concert.Players[1];
    if (Name==TEXT("Clem")) return &State.Concert.Players[0];
    return nullptr;
}

int32 Hover(const APlayerController& PC,int32 Count)
{
    int32 W=0,H=0;
    float X=0,Y=0;
    PC.GetViewportSize(W,H);
    if (!PC.GetMousePosition(X,Y) || !W || !H) return INDEX_NONE;
    const float Scale=FMath::Min(W/1000.f,H/650.f);
    const FPickPage Page(Count);
    return Page.Over((X-W*.5)/Scale+Page.Width()*.5,(Y-H*.5)/Scale+Page.Height()*.5);
}
}

FLessonView FFamilyStory::Window(int32 Seat,int32 Archive) const
{
    FLessonView View;
    if (!Campaign() || !CampRules::ValidSlot(Seat)) return View;
    const auto& Book=FStoryBook::Get();
    bool Ending=false;
    if (const auto* Page=Reading(Seat,Ending))
    {
        View.Task=Book.Task(Page->Key);
        const auto& Lines=Ending?View.Task->DoneLines:View.Task->Brief;
        View.Index=(Ending?Page->End(Seat):Page->Line(Seat))-1;
        View.Count=Lines.Num();
        if (Lines.IsValidIndex(View.Index)) View.Speech=&Lines[View.Index];
        return View;
    }
    if (const auto* Mark=Current())
    {
        const auto* Step=Book.Task(Mark->Key);
        if (Step->Illustrated() && HasLesson(*Step) && Seat==1)
        {
            View.Task=Step;
            View.Picking=true;
            View.Count=Step->Options.Num();
            return View;
        }
    }
    if (Archive)
    {
        for (const auto& Mark:Steps)
        {
            if (!Mark.Closed) continue;
            const auto* Task=Book.Task(Mark.Key);
            if (!Task->LastStep || !Task->Card.Exists()) continue;
            if (++View.Count==Archive) View.Task=Task;
        }
        View.Index=Archive-1;
        View.Archive=View.Task!=nullptr;
    }
    return View;
}

void ACamper::ClientTeacher_Implementation(const FString& Name,const FString& Words)
{
    // Friendly visits do not advance a mission or put the village into a shared cutscene.
    Chat.Mission=TEXT("visit");
    Chat.Brief={{Name,Words}};
}

FLessonView ACamper::LessonWindow(const FFamilyStory& S) const
{
    const auto Page=S.Window(Slot,CardIndex);
    // From day 7 a choice opens at the door it belongs to, not before.
    if (Page.Picking && Page.Task->Day>=7 && !Page.Task->Place.Near(GetActorLocation())) return {};
    if (Page.Task || Chat.Brief.IsEmpty()) return Page;
    return {&Chat,&Chat.Brief[0],0,1};
}

bool ACamper::LessonKey(FKey Key,bool Repeat)
{
    const auto* State=GetWorld()->GetGameState<ACampState>();
    const auto* PC=Cast<APlayerController>(GetController());
    if (!State || !PC || !IsLocallyControlled() || InOpening() || Crossing() || bTakingNote || FitView ||
        !State->Story.Campaign() || (PC->bShowMouseCursor && !InLesson)) return false;
    const auto& S=State->Story;
    const auto Page=LessonWindow(S);
    if (!Page.Task)
    {
        if (bJournal && Key==EKeys::L)
        {
            if (!Repeat) CardIndex=S.Window(Slot,1).Count;
            return true;
        }
        return false;
    }
    if (Repeat) return true;
    const bool Left=Key==EKeys::Left || Key==EKeys::A;
    const bool Right=Key==EKeys::Right || Key==EKeys::D;
    const bool Click=Key==EKeys::LeftMouseButton;
    const bool Accept=Key==EKeys::F || Key==EKeys::SpaceBar || Key==EKeys::Enter || Click;
    if (Page.Task==&Chat)
    {
        if (Accept || Key==EKeys::Escape) Chat.Brief.Reset();
    }
    else if (Page.Archive)
    {
        if (Left || Right) CardIndex=(Page.Index+(Left?-1:1)+Page.Count)%Page.Count+1;
        else if (Key==EKeys::J) Journal();
        else if (Accept || Key==EKeys::L || Key==EKeys::Escape) CardIndex=0;
    }
    else if (Page.Picking)
    {
        const FPickPage Grid(Page.Count);
        const bool Up=Key==EKeys::Up || Key==EKeys::W,Down=Key==EKeys::Down || Key==EKeys::S;
        if (Left || Right) DesignIndex=(DesignIndex+(Left?-1:1)+Page.Count)%Page.Count;
        if (Up || Down) DesignIndex=FMath::Clamp(DesignIndex+(Up?-1:1)*Grid.Across,0,Page.Count-1);
        if (Left || Right || Up || Down || Key==EKeys::Escape) SureOf=0;
        if (Accept)
        {
            const int32 Which=Click?Hover(*PC,Page.Count):DesignIndex;
            if (Which<0) SureOf=0;
            // A choice that lasts is asked twice. The first yes only holds it.
            else if (!Page.Task->Confirm.IsEmpty() && SureOf!=Which+1)
            {
                DesignIndex=Which;
                SureOf=Which+1;
            }
            else LessonInput(false,Which+1);
        }
    }
    else if (Accept || Key==EKeys::Escape) LessonInput(Key==EKeys::Escape);
    return true;
}

void ACamper::LessonTick()
{
    auto* PC=Cast<APlayerController>(GetController());
    const auto* State=GetWorld()->GetGameState<ACampState>();
    if (!PC || !State || bTakingNote) return;
    const auto Page=LessonWindow(State->Story);
    const bool Pause=Page.Task && !InOpening() && !Crossing();
    if (Page.Picking)
    {
        float X=0,Y=0;
        if (PC->GetMousePosition(X,Y) && !LessonCursor.Equals(FVector2D(X,Y),1.))
        {
            LessonCursor=FVector2D(X,Y);
            const int32 Index=Hover(*PC,Page.Count);
            if (Index>=0 && Index!=DesignIndex) { DesignIndex=Index; SureOf=0; }
        }
    }
    if (Pause!=InLesson)
    {
        if (Pause && PC->bShowMouseCursor) return;
        InLesson=Pause;
        PC->SetIgnoreMoveInput(Pause);
        PC->SetIgnoreLookInput(Pause);
        PC->bShowMouseCursor=Pause;
        PC->FlushPressedKeys();
        if (Pause)
        {
            StopJumping();
            GetCharacterMovement()->StopMovementImmediately();
            EndWalk();
            EndRun();
            CancelBladeInput();
            Locked.Reset();
            if (!Page.Archive) { bJournal=false; bFence=false; }
            PC->SetInputMode(FInputModeGameAndUI().SetHideCursorDuringCapture(false)
                .SetLockMouseToViewportBehavior(EMouseLockMode::DoNotLock));
        }
        else
        {
            PC->SetInputMode(FInputModeGameOnly());
            DesignIndex=0;
            SureOf=0;
        }
    }
}

bool ACamper::LessonCamera(ACampState& State,float Dt,FMinimalViewInfo& View)
{
    const auto Page=LessonWindow(State.Story);
    const FString Who=Page.Speech?Page.Speech->Speaker:FString();
    auto* CastMember=Speaker(State,Who);
    const bool Visitor=LaterDays::Visitor(Who);
    const bool Speak=Visitor || (CastMember && CastMember->Body);
    if (Who!=LastVoice)
    {
        if (auto* Prior=Speaker(State,LastVoice); Prior && Prior->Body)
        {
            Prior->Say({},0);
            if (LastVoice==TEXT("Bramble")) Prior->Locate(State.Story.Teacher(LastVoice),194);
            if (LastVoice==TEXT("Clem")) Prior->Locate(FVector(264,-100,0),164);
        }
        LastVoice=Who;
        LastSpeech.Reset();
        if (Speak) TalkBlend=0;
    }
    TalkBlend=FMath::Clamp(TalkBlend+Dt*(Speak?2.15f:-3.1f),0.f,1.f);
    if (!Speak && TalkBlend<=0) return false;
    const double Now=State.StageTime();
    if (Speak)
    {
        const auto& Line=Page.Speech->Line;
        if (LastSpeech!=Line) { LastSpeech=Line; SaidAt=Now; }
        const FVector At=Visitor?LaterDays::Spot(Who,State.Story):CastMember->Body->GetComponentLocation();
        FVector Forward=(GetActorLocation()-At).GetSafeNormal2D();
        const bool Remote=FVector::Dist2D(At,GetActorLocation())>545.;
        if (Forward.IsNearlyZero() || Remote)
        {
            float Angle=175.f;
            if (Who==TEXT("Tobin") || Who==TEXT("Mags")) Angle=85.f;
            if (Who==TEXT("Wren")) Angle=-92.f;
            if (Who==TEXT("Mayor Hale")) Angle=12.f;
            if (Visitor) Angle=115.f;
            Forward=FRotator(0,Angle,0).Vector();
        }
        const FVector Right(-Forward.Y,Forward.X,0);
        double Scale=1.;
        FVector Head=At+FVector(0,0,157);
        if (Visitor) State.StoryScene.Later.Face(Who,Forward.Rotation().Yaw,Now);
        else
        {
            auto& SpeakerMesh=*CastMember->Body;
            CastMember->Locate(At,Forward.Rotation().Yaw);
            CastMember->Say(Line,Now-SaidAt);
            if (Who==TEXT("Bramble") || Who==TEXT("Clem")) FCampTake::Stow(SpeakerMesh);
            Scale=SpeakerMesh.GetComponentScale().Z;
            Head=SpeakerMesh.GetBoneLocationByName(TEXT("Head"),EBoneSpaces::WorldSpace);
            if (Head.Z-At.Z<85*Scale || Head.Z-At.Z>210*Scale || FVector::Dist2D(At,Head)>80*Scale)
                Head=At+FVector(0,0,Scale*((Who==TEXT("Bramble") || Who==TEXT("Clem"))?120:155));
        }
        if (Who==TEXT("Mags")) Head.Z+=6;
        const FVector Aim=Head+FVector(0,0,-6*Scale)+Right*9*Scale;
        const FVector Eye=Head+(Forward*(Who==TEXT("Mags")?201.:174.)+Right*36+FVector(0,0,11))*Scale;
        if (TalkBlend<.2f || FVector::Dist(TalkTarget,Aim)>70.) { TalkTarget=Aim; TalkEye=Eye; }
        else
        {
            TalkTarget=FMath::VInterpTo(TalkTarget,Aim,Dt,4.f);
            TalkEye=FMath::VInterpTo(TalkEye,Eye,Dt,4.f);
        }
    }
    const double T=FMath::SmoothStep(0.,1.,double(TalkBlend));
    const bool Cut=FVector::Dist2D(TalkTarget,GetActorLocation())>545.;
    const FVector From=Cut?TalkEye+(TalkEye-TalkTarget)*.7:View.Location;
    View.Location=FMath::Lerp(From,TalkEye,T);
    const auto Facing=(TalkTarget-View.Location).Rotation();
    View.Rotation=Cut?Facing:FQuat::Slerp(View.Rotation.Quaternion(),Facing.Quaternion(),T).Rotator();
    View.FOV=FMath::Lerp(View.FOV,47.f,float(T));
    if (T>.18)
    {
        auto* PC=CastChecked<APlayerController>(GetController());
        for (TActorIterator<ACamper> It(GetWorld());It;++It)
            if (!PC->HiddenActors.Contains(*It))
            {
                PC->HiddenActors.Add(*It);
                ShotHidden.Add(*It);
            }
    }
    return true;
}
