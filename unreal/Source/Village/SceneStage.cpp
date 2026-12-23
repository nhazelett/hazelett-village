#include "SceneStage.h"
#include "Camp.h"
#include "LaterDays.h"
#include "TrailRig.h"
#include "Components/PoseableMeshComponent.h"
#include "Engine/SkeletalMesh.h"
#include "Misc/Paths.h"

namespace
{
struct FSeat { const TCHAR* Who; const TCHAR* Vehicle; FVector At; };
// In the vehicle's own frame, facing the way it travels.
const FSeat Seats[]={
    {TEXT("Ezgi"),TEXT("wagon"),{-7,108,38}},
    {TEXT("The Balloonist"),TEXT("balloon"),{0,0,8}},
    // The deck inside the tower door, once the tortoise has lain down.
    {TEXT("Ambrose"),TEXT("tortoise"),{-54.2,-63.6,190}},
    {TEXT("Mags"),TEXT("cart"),{-211,48,0}}};

// Over the rim of the basket and down onto the grass.
constexpr double ClimbLength=4;
const FVector ClimbShift(124.5,0,-8);

bool Aboard(const FSceneActor& Actor,const TCHAR* What)
{
    return Actor.Vehicle && !FCString::Strcmp(Actor.Vehicle,What);
}

double Height(const FString& Name)
{
    static const TMap<FString,double> Tall={{TEXT("wagon"),150.},{TEXT("balloon"),330.},{TEXT("cart"),110.},
        {TEXT("tortoise"),230.},{TEXT("goat"),52.},{TEXT("owl"),8.},{TEXT("Mags"),186.},{TEXT("Tobin"),132.},{TEXT("Ezgi"),133.},
        {TEXT("Ambrose"),158.}};
    return Tall.FindRef(Name,151.);
}

const TCHAR* Suffix(const FString& Name)
{
    return Name==TEXT("Wren") || Name==TEXT("Hazel") || Name==TEXT("Ezgi")?TEXT("0"):TEXT("1");
}

// A clip made for one person wins over the one everybody of that build shares.
const FCampTake* Clip(const FString& Name,const FString& Act)
{
    static TMap<FString,FCampTake> Known;
    FString Own=Name;
    Own.Split(TEXT(" "),nullptr,&Own);
    for (const FString& Track:{TEXT("Scene")+Act+Own,TEXT("Scene")+Act+Suffix(Name)})
    {
        auto* Take=Known.Find(Track);
        if (!Take)
        {
            Take=&Known.Add(Track);
            const FString File=FPaths::ProjectContentDir()/TEXT("Firelight/Tracks")/(Track+TEXT(".hvp"));
            if (!FPaths::FileExists(File) || !Take->Read(Track)) *Take=FCampTake();
        }
        // Mags has a build of her own. Nobody else's motion fits her.
        if (Take->Count() && (Name!=TEXT("Mags") || Track.EndsWith(Own))) return Take;
    }
    return nullptr;
}

bool Loops(const FString& Act)
{
    return Act==TEXT("Talk") || Act==TEXT("Excited") || Act==TEXT("Listen") || Act==TEXT("Hail");
}

double Span(const FString& Act)
{
    static const TMap<FString,double> Seconds={{TEXT("Wave"),2.4},{TEXT("Point"),2.6},{TEXT("Laugh"),2.6},
        {TEXT("Shrug"),1.7},{TEXT("LookUp"),3.4},{TEXT("LookDown"),3.4},{TEXT("Greet"),2.5},{TEXT("Crouch"),3.4},{TEXT("Soil"),3.4}};
    return Seconds.FindRef(Act,3.);
}
}

bool FSceneStage::Prop(const FString& Name)
{
    return Name==TEXT("wagon") || Name==TEXT("balloon") || Name==TEXT("cart") || Name==TEXT("tortoise") ||
        Name==TEXT("goat") || Name==TEXT("owl");
}

bool FSceneActor::Steady() const
{
    // Mags keeps both paws on the bar and her face to the cart.
    return Busy>0 || Aboard(*this,TEXT("balloon")) || Aboard(*this,TEXT("tortoise")) || Aboard(*this,TEXT("cart"));
}

bool FSceneActor::Hidden() const { return Aboard(*this,TEXT("tortoise")) && Act!=TEXT("Lean"); }

FVector FSceneStage::Subject(const FString& Name,const FVector& Otherwise) const
{
    const auto* Actor=Find(*Name);
    FVector At=Actor?Actor->At:Otherwise;
    // The camera follows somebody climbing, not the place they started from.
    if (Actor && Actor->Busy>0)
        At+=FRotator(0,Actor->Yaw,0).RotateVector(ClimbShift)*FMath::SmoothStep(.45,3.3,ClimbLength-Actor->Busy);
    return At+FVector(0,0,Height(Name));
}

void FSceneStage::Land(FSceneActor& Actor)
{
    Actor.At+=FRotator(0,Actor.Yaw,0).RotateVector(ClimbShift);
    Actor.Busy=0;
    Actor.Act.Reset();
    // The last pose already stands where the next one starts.
    Actor.From.Reset();
    Actor.Shown.Reset();
}

void FSceneStage::Enter(const FCutscene& Film,int32 Index,double Now,bool Fresh)
{
    if (Fresh)
    {
        Actors.Reset();
        for (const auto& Mark:Film.Marks) Actors.Add(Mark.Key).At=Mark.Value;
        for (const auto& Seat:Seats)
            if (Actors.Contains(Seat.Vehicle) && !Actors.Contains(Seat.Who)) Actors.Add(Seat.Who).Vehicle=Seat.Vehicle;
        for (auto& Pair:Actors)
        {
            // Everyone starts out facing the way they will go first.
            for (const auto& Line:Film.Lines)
                if (const auto* Way=Line.Moves.Find(Pair.Key))
                {
                    Pair.Value.Yaw=float(((*Way)[0]-Pair.Value.At).Rotation().Yaw);
                    break;
                }
            // A village opened in the middle of a film picks up from here.
            for (int32 I=0;I<Index;++I)
            {
                if (const auto* Act=Film.Lines[I].Acts.Find(Pair.Key); Act && *Act==TEXT("Lie")) Pair.Value.Down=true;
                if (const auto* Way=Film.Lines[I].Moves.Find(Pair.Key))
                {
                    const FVector Before=Way->Num()>1?(*Way)[Way->Num()-2]:Pair.Value.At;
                    Pair.Value.Yaw=float((Way->Last()-Before).Rotation().Yaw);
                    Pair.Value.At=Way->Last();
                    Pair.Value.Vehicle=nullptr;
                }
            }
        }
    }
    const auto& Line=Film.Lines[Index];
    for (auto& Pair:Actors) if (Pair.Value.Busy>0) Land(Pair.Value);
    // Somebody without a mark walks in from the first point of their path.
    for (const auto& Way:Line.Moves)
    {
        auto& Actor=Actors.FindOrAdd(Way.Key);
        if (!Film.Marks.Contains(Way.Key) && !Actor.Vehicle && Actor.At.IsZero() && Actor.Path.IsEmpty())
            Actor.At=Way.Value[0];
        // Down the stairs and round to the front happens between two shots.
        if (Aboard(Actor,TEXT("tortoise"))) Actor.At=Way.Value[0];
        const bool Climbs=Aboard(Actor,TEXT("balloon")) && Line.Acts.FindRef(Way.Key)==TEXT("Climb") && Clip(Way.Key,TEXT("Climb"));
        Actor.Vehicle=nullptr;
        const auto* Pace=Line.Pace.Find(Way.Key);
        Actor.Pace=Pace?*Pace:Prop(Way.Key)?220.:158.;
        // Somebody still on the way hurries, so the next line finds them close.
        if (Actor.Path.Num()) Actor.Pace*=1.5;
        if (Climbs)
        {
            Actor.Busy=ClimbLength;
            Actor.Path={Way.Value.Last()};
        }
        else Actor.Path.Append(Way.Value);
    }
    for (auto& Pair:Actors)
    {
        const auto* Act=Line.Acts.Find(Pair.Key);
        Pair.Value.Act=Act?*Act:FString();
        Pair.Value.ActAt=Now;
        if (Pair.Value.Act==TEXT("Lie")) Pair.Value.Down=true;
    }
    BeatAt=Now;
}

void FSceneStage::Advance(double Dt)
{
    for (auto& Pair:Actors)
    {
        auto& Actor=Pair.Value;
        if (Actor.Busy>0)
        {
            Actor.Moving=false;
            Actor.Busy-=Dt;
            if (Actor.Busy<=0) Land(Actor);
            continue;
        }
        Actor.Moving=!Actor.Path.IsEmpty();
        if (!Actor.Moving) { Actor.Speed=0; continue; }
        const bool Heavy=Prop(Pair.Key) && Pair.Key!=TEXT("goat") && Pair.Key!=TEXT("owl");
        double Left=FVector::Distance(Actor.At,Actor.Path[0]);
        for (int32 I=1;I<Actor.Path.Num();++I) Left+=FVector::Distance(Actor.Path[I-1],Actor.Path[I]);
        // Wheels and balloons take a while to start and to stop.
        const double Pull=Heavy?95.:520.;
        const double Wanted=FMath::Min(Actor.Pace,FMath::Sqrt(2*Pull*Left)+9.);
        Actor.Speed=FMath::FInterpConstantTo(Actor.Speed,Wanted,Dt,Wanted<Actor.Speed?2000.:Pull);
        double Step=Actor.Speed*Dt;
        while (Actor.Path.Num() && Step>0)
        {
            const FVector Way=Actor.Path[0]-Actor.At;
            const double Leg=Way.Size();
            const double Here=FMath::Min(Leg,Step);
            if (Way.SizeSquared2D()>1.)
                Actor.Yaw=float(FRotator::NormalizeAxis(Actor.Yaw+FMath::FindDeltaAngleDegrees(double(Actor.Yaw),Way.Rotation().Yaw)*
                    (1.-FMath::Exp(-(Heavy?2.1:7.)*Dt))));
            if (Leg>0) Actor.At+=Way*(Here/Leg);
            Actor.Travelled+=Here;
            Step-=Here;
            if (Leg-Here<.5) Actor.Path.RemoveAt(0);
        }
    }
    for (auto& Pair:Actors)
    {
        auto& Rider=Pair.Value;
        const auto* Under=Rider.Vehicle?Actors.Find(Rider.Vehicle):nullptr;
        if (!Under) continue;
        for (const auto& Seat:Seats)
            if (Pair.Key==Seat.Who) Rider.At=Under->At+FRotator(0,Under->Yaw,0).RotateVector(Seat.At);
        // A balloon doesn't turn with the wind, and the tower door is on one side.
        Rider.Yaw=Aboard(Rider,TEXT("balloon"))?LaterDays::BasketYaw:
            Under->Yaw-(Aboard(Rider,TEXT("tortoise"))?90.f:0.f);
        Rider.Moving=Under->Moving;
        Rider.Travelled=Under->Travelled;
    }
}

void FSceneStage::Update(ACampState& State)
{
    const double Now=State.StageTime();
    const auto Page=State.Story.Window(1);
    if (!Page.Scene)
    {
        Playing=nullptr;
        Actors.Reset();
        Beat=-1;
        return;
    }
    if (Playing!=Page.Scene || Page.Index!=Beat)
    {
        const bool Fresh=Playing!=Page.Scene || Page.Index!=Beat+1;
        // A line clicked through early still ends with everybody in place, so
        // the next shot never catches them halfway across the grass.
        if (!Fresh)
            for (double Left=Playing->Lines[Beat].Length()-(Now-BeatAt);Left>0;Left-=.05) Advance(FMath::Min(Left,.05));
        Playing=Page.Scene;
        Beat=Page.Index;
        if (Fresh) Clock=Now;
        Enter(*Playing,Beat,Now,Fresh);
    }
    Advance(FMath::Clamp(Now-Clock,0.,.1));
    Clock=Now;
}

bool FSceneStage::Shaking(const FString& Name) const
{
    const auto* Self=Actors.Find(Name);
    if (!Self || Self->Vehicle) return false;
    for (const auto& Pair:Actors)
        if (Pair.Key!=Name && !Pair.Value.Vehicle && !Pair.Value.Moving && Pair.Value.Act==TEXT("Greet") &&
            FMath::Abs(FVector::Dist2D(Pair.Value.At,Self->At)-120.)<9.) return true;
    return false;
}

void FSceneStage::Pose(ACampState& State,const FString& Name,FCampPerformer& Person,double Now,bool Talking)
{
    auto* Actor=Actors.Find(Name);
    if (!Actor || !Person.Body) return;
    auto& Model=*Person.Body;
    Actor->Placed=Model.GetComponentTransform();
    const bool Band=Name==TEXT("Bramble") || Name==TEXT("Clem");
    const bool Cook=Name==TEXT("Mags");
    const auto& Take=Band?State.Concert.Standing:Person.Take;
    if (!Take.Count()) return;
    const bool Walk=Actor->Moving && (!Actor->Vehicle || Cook);
    const FString Usual=Talking?TEXT("Talk"):TEXT("Listen");
    FString Act=Actor->Act.IsEmpty()?Usual:Actor->Act;
    // The handshake was made for two. Alone, it's a hand to the chest and a bow.
    const auto* Motion=Walk || (Act==TEXT("Greet") && !Shaking(Name))?nullptr:Clip(Name,Act);
    double Age=Actor->Busy>0?ClimbLength-Actor->Busy:Now-Actor->ActAt;
    if (!Loops(Act) && Age>(Motion?Motion->Length():Span(Act)))
    {
        Act=Usual;
        Motion=Clip(Name,Act);
    }
    const FString Doing=Walk?TEXT("Walk"):Act;
    if (Doing!=Actor->Doing)
    {
        Actor->Doing=Doing;
        Actor->From=Actor->Shown;
        Actor->Changed=Now;
    }
    const double Scale=Model.GetComponentScale().Z;
    const double Still=FMath::Fmod(Now+FMath::Abs(Actor->ActAt)*.37+Name.Len()*.41,132./60);
    if (Walk && Cook) Take.Apply(Model,178.+FMath::Fmod(Actor->Travelled/112.,1.));
    else if (Walk)
    {
        // Step at the pace the walk was made for, so the feet don't slide.
        const double Stride=Band || Person.WalkCmPerSecond<=0.f?154.:Person.WalkCmPerSecond;
        Take.Apply(Model,140./60+FMath::Fmod(Actor->Travelled/(Stride*Scale),59./60));
    }
    else if (Motion) Motion->Apply(Model,Loops(Act)?FMath::Fmod(Age,Motion->Length()):Age);
    else
    {
        if (Cook) Take.Apply(Model,171.+FMath::Fmod(Now,4.));
        else if (Name==TEXT("Wren")) Take.Apply(Model,1.01+.07*FMath::Sin(Now*2));
        else Take.Apply(Model,Still);
        Gesture::Play(Model,Act,Age,Now,1.f);
    }
    if (Band) FCampTake::Stow(Model);
    auto& Bones=Model.BoneSpaceTransforms;
    const double Mix=FMath::SmoothStep(0.,.34,Now-Actor->Changed);
    if (Mix<1. && Actor->From.Num()==Bones.Num())
    {
        for (int32 I=1;I<Bones.Num();++I) Bones[I].BlendWith(Actor->From[I],float(1.-Mix));
        Model.MarkRefreshTransformDirty();
    }
    Actor->Shown=Bones;
    // The camera poses people after everything has ticked. Left for the next
    // tick, the village's own idle would be back before anybody saw this.
    Model.RefreshBoneTransforms();
}

const FSceneStage::FStroll& FSceneStage::Stroll(const TCHAR* Name,const FVector& Goal,float Facing,double Now,bool Jump)
{
    auto& Person=Strolls.FindOrAdd(Name);
    const double Dt=Now-Person.Last;
    const auto Way=Goal-Person.At;
    // Too far to watch, first seen, or needed on camera this moment.
    if (Person.Last<0 || Dt<0 || Dt>1. || Jump || Way.Size()>2600.)
    {
        Person.At=Goal;
        Person.Walking=false;
    }
    else
    {
        const double Step=Dt*235.;
        Person.Walking=Way.Size()>FMath::Max(4.,Step);
        Person.At=Person.Walking?Person.At+Way.GetSafeNormal()*Step:Goal;
    }
    const float Turn=Person.Walking?float(Way.Rotation().Yaw):Facing;
    Person.Yaw=Person.Last<0 || Jump?Turn:float(FRotator::NormalizeAxis(Person.Yaw+
        FMath::FindDeltaAngleDegrees(Person.Yaw,Turn)*float(1.-FMath::Exp(-7.*FMath::Clamp(Dt,0.,1.)))));
    Person.Last=Now;
    return Person;
}

void FSceneStage::Attend(ACampState& State,const TCHAR* Name,FCampPerformer& Person,float Facing)
{
    const auto& Story=State.Story;
    const FVector Goal=Story.Teacher(Name);
    const double Now=State.StageTime();
    if (const auto* Mark=Story.Current())
        if (const auto* Task=FStoryBook::Get().Task(Mark->Key); Task && Task->Giver==Name && Task->Stand.Num())
            Facing=float((Task->Place.Point-Goal).Rotation().Yaw);
    const auto& Step=Stroll(Name,Goal,Facing,Now,Story.Window(1).Task!=nullptr);
    Person.Locate(Step.At,Step.Yaw);
    const auto& Take=Name==FString(TEXT("Clem"))?State.Concert.Standing:Person.Take;
    const double Scale=Person.Body->GetComponentScale().Z;
    const double Stride=Person.WalkCmPerSecond>0.f?Person.WalkCmPerSecond:154.;
    Take.Apply(*Person.Body,Step.Walking?140./60+FMath::Fmod(Now*235./(Stride*Scale),59./60):FMath::Fmod(Now,132./60));
}

namespace
{
// The villagers' joints all hang from one root, so a gesture turns each
// group about the shoulder, the elbow or the neck in the model's own space:
// +Y ahead, +X to their left, +Z up.
struct FPuppet
{
    UPoseableMeshComponent& Model;
    const FReferenceSkeleton& Rig;
    explicit FPuppet(UPoseableMeshComponent& M):Model(M),Rig(M.GetSkinnedAsset()->GetRefSkeleton()) {}
    int32 Index(FName Name) const
    {
        const int32 I=Rig.FindBoneIndex(Name);
        return I>0 && Model.BoneSpaceTransforms.IsValidIndex(I)?I:INDEX_NONE;
    }
    FVector At(int32 I) const { return (Model.BoneSpaceTransforms[I]*Model.BoneSpaceTransforms[0]).GetLocation(); }
    FVector Bind(int32 I) const { return (Rig.GetRefBonePose()[I]*Rig.GetRefBonePose()[0]).GetLocation(); }
    void Turn(int32 I,const FTransform& Map)
    {
        const auto Root=Model.BoneSpaceTransforms[0];
        Model.BoneSpaceTransforms[I]=Model.BoneSpaceTransforms[I]*Root*Map*Root.Inverse();
    }
    // Bring one hand to a point measured from its shoulder.
    void Reach(int32 Side,const FVector& Offset,const FVector& Elbow,double Weight)
    {
        const auto& L=ValleyRig::SideAt(Side);
        const int32 Upper=Index(L.Upper),Lower=Index(L.Lower),Hand=Index(L.Hand);
        if (Weight<=0 || Upper<0 || Lower<0 || Hand<0) return;
        const FVector A=At(Upper),B=At(Lower),C=At(Hand);
        const FVector Goal=FMath::Lerp(C,A+Offset,Weight);
        const FVector Pole=FMath::Lerp((B-A).GetSafeNormal(),Elbow,Weight);
        const ValleyRig::FJoint Arm(A,Goal,Pole,(B-A).Size(),(C-B).Size(),.6);
        Turn(Upper,ValleyRig::Aim(A,B,A,Arm.Mid));
        const auto Fore=ValleyRig::Aim(B,C,Arm.Mid,Arm.End);
        for (const FName Name:{L.Lower,L.Cuff,L.Hand})
            if (const int32 I=Index(Name); I>0) Turn(I,Fore);
    }
    // Pitch above zero looks up. Everything from the neck up goes with it.
    void Look(double Pitch,double Yaw,double Roll)
    {
        const int32 Neck=Index(TEXT("Neck")),Head=Index(TEXT("Head"));
        const int32 Left=Index(TEXT("UpperArmL")),Right=Index(TEXT("UpperArmR"));
        if (Head<0) return;
        const FVector P=At(Neck>0?Neck:Head);
        const double Base=Bind(Neck>0?Neck:Head).Z;
        const FQuat Q=ValleyRig::Arc(FVector::UpVector,Yaw)*ValleyRig::Arc(FVector::ForwardVector,Pitch)*
            ValleyRig::Arc(FVector::RightVector,Roll);
        const double Shoulder=Left>0 && Right>0?FMath::Abs(Bind(Left).X-Bind(Right).X)*.5-3.:14.;
        for (int32 I=1;I<Rig.GetNum();++I)
        {
            const FName Name=Rig.GetBoneName(I);
            const auto Rest=Bind(I);
            if (I==Neck || Rest.Z<=Base+1. || FMath::Abs(Rest.X)>=Shoulder ||
                Name==TEXT("Instrument") || Name==TEXT("Bow")) continue;
            Turn(I,ValleyRig::Pivot(Q,P,P));
        }
        if (Neck>0) Turn(Neck,ValleyRig::Pivot(FQuat::Slerp(FQuat::Identity,Q,.45),P,P));
    }
};
}

void Gesture::Play(UPoseableMeshComponent& Model,const FString& Act,double Age,double Now,float Weight)
{
    FPuppet Body(Model);
    const double In=ValleyRig::Ease(0.,.42,Age);
    const FVector Down(0,-.55,-.8);
    auto Both=[&](FVector P,FVector Pole,double W)
    {
        for (int32 I=0;I<2;++I)
        {
            const double S=ValleyRig::SideAt(I).Side;
            Body.Reach(I,{P.X*S,P.Y,P.Z},{Pole.X*S,Pole.Y,Pole.Z},W*Weight);
        }
    };
    auto Right=[&](FVector P,FVector Pole,double W)
    {
        Body.Reach(1,{-P.X,P.Y,P.Z},{-Pole.X,Pole.Y,Pole.Z},W*Weight);
    };
    if (Act==TEXT("Talk"))
    {
        // One hand makes the point, then the other, then both rest a moment.
        const double Turn=FMath::Fmod(Age,5.4);
        for (int32 I=0;I<2;++I)
        {
            const double S=ValleyRig::SideAt(I).Side;
            const double From=I?.15:2.6;
            const double Up=ValleyRig::Ease(From,From+.55,Turn)*(1.-ValleyRig::Ease(From+1.75,From+2.5,Turn));
            Body.Reach(I,{S*(9.+5.*FMath::Sin(Age*2.3+I)),29.,-24.+6.*FMath::Sin(Age*4.1+I)},
                {S*.55,-.5,-.75},Up*.92*Weight);
        }
        Body.Look(2.6*FMath::Sin(Age*2.6)*Weight,5.*FMath::Sin(Age*1.1)*Weight,2.*FMath::Sin(Age*1.7)*Weight);
    }
    else if (Act==TEXT("Excited"))
    {
        const double Beat=FMath::Abs(FMath::Sin(Age*4.6));
        Both({19.+7.*Beat,23.,-6.+22.*Beat},{.9,-.4,-.4},In*.95);
        Body.Look((7.+4.*Beat)*In*Weight,6.*FMath::Sin(Age*2.3)*Weight,0);
    }
    else if (Act==TEXT("Wave"))
    {
        const double W=In*(1.-ValleyRig::Ease(1.95,2.4,Age));
        Right({24.+11.*FMath::Sin(Age*9.5),13.,37.},{.9,-.3,-.35},W);
        Body.Look(5.*W*Weight,0,-4.*W*Weight);
    }
    else if (Act==TEXT("Point"))
    {
        const double W=In*(1.-ValleyRig::Ease(2.05,2.6,Age));
        Right({6.,56.,4.},{.7,-.1,-.7},W);
        Body.Look(2.*W*Weight,0,0);
    }
    else if (Act==TEXT("Laugh"))
    {
        const double W=In*(1.-ValleyRig::Ease(2.,2.6,Age));
        Both({-5.,23.,-37.+2.5*FMath::Sin(Age*15.)},{.8,-.5,-.4},W);
        Body.Look((13.+4.*FMath::Sin(Age*15.))*W*Weight,0,0);
    }
    else if (Act==TEXT("Shrug"))
    {
        const double W=In*(1.-ValleyRig::Ease(1.15,1.7,Age));
        Both({27.,25.,-21.},{.5,-.6,-.8},W);
        Body.Look(3.*W*Weight,0,8.*W*Weight);
    }
    else if (Act==TEXT("Greet"))
    {
        // Hand to the chest, a small bow, then the hand held out.
        const double Bow=In*(1.-ValleyRig::Ease(1.1,1.7,Age));
        const double Out=ValleyRig::Ease(1.1,1.6,Age)*(1.-ValleyRig::Ease(2.,2.5,Age));
        Right(FMath::Lerp(FVector(-15.,17.,-16.),FVector(12.,41.,-17.),Out),Down,FMath::Max(Bow,Out));
        Body.Look(-17.*Bow*Weight,0,0);
    }
    // Without a motion of their own, a crouch or a handful of soil is a look at the ground.
    else if (Act==TEXT("LookUp") || Act==TEXT("LookDown") || Act==TEXT("Crouch") || Act==TEXT("Soil"))
    {
        const double W=In*(1.-ValleyRig::Ease(2.8,3.4,Age));
        Body.Look((Act==TEXT("LookUp")?25.:-24.)*W*Weight,9.*FMath::Sin(Age*1.3)*W*Weight,0);
    }
    else
        Body.Look(2.2*FMath::Sin(Now*1.35)*Weight,4.*FMath::Sin(Now*.63)*Weight,2.4*FMath::Sin(Now*.47)*Weight);
    Model.MarkRefreshTransformDirty();
}
