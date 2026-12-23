#include "Camp.h"
#include "LaterDays.h"
#include "Components/PoseableMeshComponent.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "GameFramework/PlayerController.h"
#include "Misc/CommandLine.h"
#include "Misc/Parse.h"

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
    if (auto* Guest=Scene.Later.Guests.Find(Name); Guest && Guest->Body) return Guest;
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
    if (const auto* Mark=Showing(Seat))
        if (const auto* Cut=Film(*Mark); Cut && Cut->Lines.IsValidIndex(Mark->Scene-1))
        {
            View.Task=Book.Task(Mark->Key);
            View.Scene=Cut;
            View.Index=Mark->Scene-1;
            View.Count=Cut->Lines.Num();
            View.Speech=&Cut->Lines[View.Index];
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
    return {&Chat,&Chat.Brief[0],nullptr,0,1};
}

bool ACamper::Alighting(const ACampState& State,const FLessonView& Page) const
{
    if (!Page.Speech || Page.Scene || Page.Speech->Speaker!=TEXT("Ezgi")) return false;
    const auto& Later=State.StoryScene.Later;
    // The words can arrive a moment before the step itself has started.
    const bool Next=Later.Waiting && Later.StepDown.Count() && Later.Guests.Contains(TEXT("Ezgi")) &&
        State.Story.Day==7 && State.Story.Done(TEXT("stones_c"));
    return Next || Later.Stepping(State.StageTime());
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
    // Nobody can skip a line they haven't been shown yet.
    if (Repeat || Alighting(*State,Page)) return true;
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
    // A film plays by itself. A key only moves it along sooner.
    if (!Page.Scene || !Pause) FilmBeat=INDEX_NONE;
    else if (FilmBeat!=Page.Index) { FilmBeat=Page.Index; FilmAt=State->StageTime(); }
    else if (State->StageTime()-FilmAt>=Page.Speech->Length()+(Page.Index+1==Page.Count?.5:0.)) LessonInput();
    // The first sword gets its name the moment it is picked up.
    const auto* Focus=State->Story.Focus(Slot);
    if (!bAskedName && !Pause && !InLesson && Focus && Focus->Key==TEXT("spin_post"))
    {
#if !UE_BUILD_SHIPPING
        bAskedName=FParse::Param(FCommandLine::Get(),TEXT("TrailPeers")) &&
            !FParse::Param(FCommandLine::Get(),TEXT("NameSword"));
#endif
        const auto& Archer=State->Story.Hunt.For(Slot);
        if (!bAskedName && !Archer.Owner.IsEmpty() && Archer.Sword.IsEmpty())
        {
            NameSword();
            bAskedName=SwordEditor.IsValid();
        }
    }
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

void ACamper::HideForShot()
{
    auto* PC=CastChecked<APlayerController>(GetController());
    for (TActorIterator<ACamper> It(GetWorld());It;++It)
        if (!PC->HiddenActors.Contains(*It))
        {
            PC->HiddenActors.Add(*It);
            ShotHidden.Add(*It);
        }
}

namespace
{
// A smooth path through as many as four points, starting and stopping gently.
FVector Glide(const TArray<FVector>& Points,double U)
{
    U=FMath::Clamp(U,0.,1.);
    U=.35*U+.65*FMath::SmoothStep(0.,1.,U);
    TArray<FVector,TInlineAllocator<4>> P(Points);
    for (int32 N=P.Num()-1;N>0;--N)
        for (int32 I=0;I<N;++I) P[I]=FMath::Lerp(P[I],P[I+1],U);
    return P[0];
}
}

// A new face in the village gets a proper entrance. People walk, wagons roll
// and the camera travels with them, then it cuts to whoever is talking.
bool ACamper::SceneCamera(ACampState& State,const FLessonView& Page,FMinimalViewInfo& View)
{
    const auto& Story=State.Story;
    const auto& Cut=*Page.Scene;
    const auto& Line=*Page.Speech;
    const auto& Stage=State.StoryScene.Stage;
    const double Now=State.StageTime();
    const bool Music=Line.Shot==TEXT("music");
    if (SceneBeat!=Page.Index)
    {
        SceneBeat=Page.Index;
        SceneAt=Now;
        SceneAim=FVector2D::ZeroVector;
        for (const auto& Name:SceneCast)
            if (auto* Person=Speaker(State,Name); Person && Person->Body) Person->Say({},0);
        SceneCast.Reset();
        for (const auto& Row:Cut.Lines) if (!Row.Speaker.IsEmpty()) SceneCast.AddUnique(Row.Speaker);
        for (const auto& Row:Cut.Marks) if (!FSceneStage::Prop(Row.Key)) SceneCast.AddUnique(Row.Key);
        LastVoice.Reset();
        LastSpeech.Reset();
        TalkBlend=0;
    }
    auto Spot=[&](const FString& Name)
    {
        const auto* Actor=Stage.Find(*Name);
        return Actor?Actor->At:Story.Teacher(Name)*FVector(1,1,0);
    };
    FVector Middle=FVector::ZeroVector;
    for (const auto& Name:SceneCast) Middle+=Spot(Name)/SceneCast.Num();
    double Spread=0;
    for (const auto& Name:SceneCast) Spread=FMath::Max(Spread,FVector::Dist2D(Middle,Spot(Name)));
    const FVector Front=FRotator(0,Cut.View,0).Vector();
    const FVector Here=Line.Speaker.IsEmpty()?Middle:Spot(Line.Speaker);
    // Whoever spoke last is the one being answered.
    FVector Listener=Middle;
    for (int32 I=Page.Index-1;I>=0;--I)
        if (!Cut.Lines[I].Speaker.IsEmpty() && Cut.Lines[I].Speaker!=Line.Speaker)
        {
            Listener=Spot(Cut.Lines[I].Speaker);
            break;
        }
    FVector Forward=((Listener-Here).GetSafeNormal2D()+Front*.62).GetSafeNormal2D();
    if (Forward.IsNearlyZero()) Forward=Front;
    FVector Head=Here+FVector(0,0,155);
    double Scale=1;
    for (const auto& Name:SceneCast)
    {
        const bool Talking=Name==Line.Speaker;
        const auto* Actor=Stage.Find(*Name);
        const FVector At=Spot(Name);
        // Listeners stay half open to the camera, so the first shot shows their faces.
        const auto* Thing=Line.Facing.Find(Name);
        const FVector Toward=Thing?*Thing-At:Line.Speaker.IsEmpty()?(Middle-At).GetSafeNormal2D()+Front*.7:
            Talking?Forward:(Here-At).GetSafeNormal2D()+Front*.7;
        const bool Going=Actor && Actor->Moving;
        const bool Steady=Actor && Actor->Steady();
        const float Yaw=Going || Steady?Actor->Yaw:float(Toward.Rotation().Yaw);
        auto* Person=Speaker(State,Name);
        if (LaterDays::Visitor(Name) && !Person)
        {
            State.StoryScene.Later.Face(Name,Yaw,Now);
            continue;
        }
        if (!Person || !Person->Body) continue;
        auto& Model=*Person->Body;
        if (Actor && Actor->Hidden())
        {
            if (Model.IsVisible()) Model.SetVisibility(false);
            continue;
        }
        const bool Band=Name==TEXT("Bramble") || Name==TEXT("Clem");
        if (Actor && !Music)
        {
            if (!Model.IsVisible()) Model.SetVisibility(true);
            // Turn on the spot instead of snapping round between lines.
            float& Faced=SceneFacing.FindOrAdd(Name,Yaw);
            if ((Now-SceneAt<.05 && !Page.Index) || Steady) Faced=Yaw;
            Faced=float(FRotator::NormalizeAxis(Faced+FMath::FindDeltaAngleDegrees(Faced,Yaw)*
                float(1.-FMath::Exp(-7.*FMath::Clamp(Now-SceneClock,0.,.1)))));
            Person->Locate(At,Faced);
            State.StoryScene.Stage.Pose(State,Name,*Person,Now,Talking);
        }
        // The two on the bench stay where they are.
        else if (Talking && Band)
            Forward=FRotator(0,Model.GetComponentRotation().Yaw+90,0).Vector();
        if (!Talking) continue;
        if (!Music) Person->Say(Line.Line,Now-SceneAt);
        const FVector Foot=Model.GetComponentLocation();
        Scale=Model.GetComponentScale().Z;
        Head=Model.GetBoneLocationByName(TEXT("Head"),EBoneSpaces::WorldSpace);
        if (Head.Z-Foot.Z<85*Scale || Head.Z-Foot.Z>210*Scale || FVector::Dist2D(Foot,Head)>80*Scale)
            Head=Foot+FVector(0,0,Scale*(Band && !Actor?120:155));
        // Follow the person, not every nod, or the whole village sways behind them.
        const FVector Rise=Head-Foot;
        if (SceneAim.IsZero()) SceneHead=Rise;
        else SceneHead=FMath::Lerp(SceneHead,Rise,1.-FMath::Exp(-1.6*FMath::Clamp(Now-SceneClock,0.,.1)));
        Head=Foot+SceneHead;
    }
    SceneClock=Now;
    const double Age=Now-SceneAt;
    const double Push=FMath::Min(Age*7.,46.);
    FVector Eye,Target;
    if (Line.Camera.Exists())
    {
        const auto& Shot=Line.Camera;
        const double U=Age/FMath::Max(.5,Line.Length());
        Eye=Glide(Shot.Eye,U);
        auto Watch=[&](const FSceneShot::FSubject& S)
        {
            return S.Name.IsEmpty()?S.Point:Stage.Subject(S.Name,Story.Teacher(S.Name)*FVector(1,1,0));
        };
        Target=Watch(Shot.Look[0]);
        if (Shot.Look.Num()>1) Target=FMath::Lerp(Target,Watch(Shot.Look[1]),FMath::SmoothStep(.12,.88,U));
        View.FOV=Shot.Lens;
    }
    else if (!Page.Index || !Line.Shot.IsEmpty())
    {
        Eye=Middle+Front*(Spread+392-Push)+FVector(-Front.Y,Front.X,0)*62+FVector(0,0,186);
        Target=Middle+FVector(0,0,113);
        View.FOV=52;
        // Step well back when something big is overhead. The people stay above the words.
        if (Line.Shot==TEXT("tall"))
        {
            Eye+=Front*580-FVector(0,0,16);
            Target.Z=247;
            View.FOV=72;
        }
    }
    else
    {
        FVector Side(-Forward.Y,Forward.X,0);
        if ((Side|Front)<0) Side*=-1;
        // Leave room above Mags for her horns and above Ambrose for his hat.
        const bool Tall=Line.Speaker==TEXT("Mags") || Line.Speaker==TEXT("Ambrose");
        if (Tall) Head.Z+=9;
        // Drift past the speaker a little, never the same way twice running.
        const double Drift=(Page.Index%2?1:-1)*FMath::Min(Age*3.4,21.);
        const double Reach=Tall?228:196;
        if (SceneAim.IsZero())
        {
            // Pick the first angle for this line that nobody else stands in.
            auto Ends=[&](const FString& Name)
            {
                const auto* Actor=Stage.Find(*Name);
                return FVector(FVector2D(Actor && Actor->Path.Num()?Actor->Path.Last():Spot(Name)),0);
            };
            const FVector From=Ends(Line.Speaker);
            double Best=-1;
            for (const FVector2D& Turn:{FVector2D(.89,.45),FVector2D(.7,.71),FVector2D(.45,.89)})
                for (int32 Way:{1,-1})
                {
                    const FVector Seat=From+(Forward*Turn.X+Side*(Turn.Y*Way))*Reach*Scale;
                    double Gap=10000;
                    for (const auto& Name:SceneCast)
                        if (Name!=Line.Speaker) Gap=FMath::Min(Gap,FMath::PointDistToSegment(Ends(Name),Seat,From));
                    if (Best<0 || (Best<45 && Gap>Best+4))
                    {
                        Best=Gap;
                        SceneAim=FVector2D(Turn.X,Turn.Y*Way);
                    }
                }
        }
        Eye=Head+((Forward*SceneAim.X+Side*SceneAim.Y)*(Reach-Push*.35)+Side*Drift+FVector(0,0,9))*Scale;
        Target=Head+(Side*-11+FVector(0,0,-10))*Scale;
        View.FOV=46;
    }
    View.Location=Eye;
    View.Rotation=(Target-Eye).Rotation();
    HideForShot();
    return true;
}

bool ACamper::LessonCamera(ACampState& State,float Dt,FMinimalViewInfo& View)
{
    const auto Page=LessonWindow(State.Story);
    if (Page.Scene) return SceneCamera(State,Page,View);
    if (SceneBeat!=INDEX_NONE)
    {
        for (const auto& Name:SceneCast)
        {
            auto* Person=Speaker(State,Name);
            if (!Person || !Person->Body) continue;
            Person->Say({},0);
            if (Name==TEXT("Bramble")) Person->Locate(State.Story.Teacher(Name),194);
            if (Name==TEXT("Clem")) Person->Locate(State.Story.Teacher(Name),164);
        }
        SceneCast.Reset();
        SceneFacing.Reset();
        SceneBeat=INDEX_NONE;
    }
    // Ezgi's first step onto the ground gets a shot of its own. The words wait.
    if (Alighting(State,Page))
    {
        if (!bAlighting) UE_LOG(LogTemp,Display,TEXT("STEP_DOWN %d"),Slot);
        bAlighting=true;
        const FVector Step=LaterDays::Spot(TEXT("Ezgi"),State.Story);
        View.Location=FVector(Step.X+157,Step.Y+300,112);
        View.Rotation=(FVector(Step.X,Step.Y-28,92)-View.Location).Rotation();
        View.FOV=56;
        HideForShot();
        return true;
    }
    const bool Landed=bAlighting;
    bAlighting=false;
    const FString Who=Page.Speech?Page.Speech->Speaker:FString();
    auto* CastMember=Speaker(State,Who);
    const bool Visitor=LaterDays::Visitor(Who) && !CastMember;
    const bool Speak=Visitor || (CastMember && CastMember->Body);
    if (Who!=LastVoice)
    {
        if (auto* Prior=Speaker(State,LastVoice); Prior && Prior->Body)
        {
            Prior->Say({},0);
            if (LastVoice==TEXT("Bramble")) Prior->Locate(State.Story.Teacher(LastVoice),194);
            if (LastVoice==TEXT("Clem")) Prior->Locate(State.Story.Teacher(LastVoice),164);
        }
        LastVoice=Who;
        LastSpeech.Reset();
        if (Speak) TalkBlend=0;
    }
    // From the wide shot, cut straight to the face.
    if (Landed && Speak) TalkBlend=1;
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
            if (LaterDays::Visitor(Who)) Angle=115.f;
            Forward=FRotator(0,Angle,0).Vector();
        }
        // Until her cart is out of the mud its roof is right beside Mags.
        // Whichever way she is met, look at her from the clear side.
        if (Who==TEXT("Mags") && !State.Story.Done(TEXT("push_cart")))
            Forward=FRotator(0,FMath::Clamp(FRotator::NormalizeAxis(Forward.Rotation().Yaw),-55.,55.),0).Vector();
        const FVector Right(-Forward.Y,Forward.X,0);
        double Scale=1.;
        FVector Head=At+FVector(0,0,157);
        if (Visitor) State.StoryScene.Later.Face(Who,Forward.Rotation().Yaw,Now);
        else
        {
            auto& SpeakerMesh=*CastMember->Body;
            CastMember->Locate(At,Forward.Rotation().Yaw);
            if (Who!=TEXT("Bramble") && Who!=TEXT("Clem")) Gesture::Play(SpeakerMesh,TEXT("Talk"),Now-SaidAt,Now,TalkBlend);
            CastMember->Say(Line,Now-SaidAt);
            if (Who==TEXT("Bramble") || Who==TEXT("Clem")) FCampTake::Stow(SpeakerMesh);
            SpeakerMesh.RefreshBoneTransforms();
            Scale=SpeakerMesh.GetComponentScale().Z;
            Head=SpeakerMesh.GetBoneLocationByName(TEXT("Head"),EBoneSpaces::WorldSpace);
            if (Head.Z-At.Z<85*Scale || Head.Z-At.Z>210*Scale || FVector::Dist2D(At,Head)>80*Scale)
                Head=At+FVector(0,0,Scale*((Who==TEXT("Bramble") || Who==TEXT("Clem"))?120:155));
        }
        if (Who==TEXT("Mags")) Head.Z+=9;
        const FVector Aim=Head+FVector(0,0,-6*Scale)+Right*9*Scale;
        // Up on the stage, stay close and low so the roof never cuts across a face.
        const bool Raised=At.Z>60.;
        const FVector Eye=Head+(Forward*(Raised?142.:Who==TEXT("Mags")?201.:174.)+Right*36+FVector(0,0,Raised?-16.:11.))*Scale;
        if (Landed || TalkBlend<.2f || FVector::Dist(TalkTarget,Aim)>70.) { TalkTarget=Aim; TalkEye=Eye; }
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
    if (T>.18) HideForShot();
    return true;
}
