#include "CampDog.h"
#include "Camp.h"
#include "CampJournal.h"
#include "CampScenery.h"
#include "Components/PoseableMeshComponent.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "GameFramework/PlayerController.h"

double FCampDog::Phase(double Now) const
{
    return FMath::Fmod(FMath::Max(0.,FMath::Max(Now,Resume)-Start),CampDog::Period());
}

double FCampDog::Greeting(double Now) const
{
    return Petter && Now<Resume ? FMath::Max(0.,Now-Resume+CampDog::PetLength) : -1.;
}

CampDog::Frame FCampDog::At(double Now) const
{
    auto Frame=CampDog::Route(Phase(Now));
    if (WithButtons)
    {
        const auto& Spot=CampDog::Stops[2];
        Frame={Spot.X,Spot.Y,Spot.Facing,Spot.Hold,CampDog::Sit};
    }
    const double Time=Greeting(Now);
    if (Time<0) return Frame;
    const double Weight=CampDog::Ease(Time/.72)*CampDog::Ease((CampDog::PetLength-Time)/.78);
    const FVector Towards=FRotator(0,Facing,0).Vector()*(Approach*Weight);
    Frame.X+=Towards.X;
    Frame.Y+=Towards.Y;
    return CampDog::Pet(Frame,Time,Facing,Frame.Action==CampDog::Sit || Frame.Action==CampDog::Nose);
}

bool FCampDog::CanPet(double Now,const FVector& Camper) const
{
    return Now>=Resume && CampDog::InReach(At(Now),Camper.X,Camper.Y,Camper.Z);
}

void FCampDog::Greet(double Now,const FVector& Camper,int32 Slot)
{
    const auto Frame=At(Now);
    const FVector Look=Camper-FVector(Frame.X,Frame.Y,0);
    Facing=Look.Rotation().Yaw;
    Approach=Look.Size2D()-83.;
    Petter=uint8(Slot);
    Start+=CampDog::PetLength;
    Resume=Now+CampDog::PetLength;
}

TSharedPtr<FJsonObject> FCampDog::Snapshot(double Now) const
{
    auto Data=MakeShared<FJsonObject>();
    const double G=Greeting(Now);
    Data->SetNumberField(TEXT("route_seconds"),Phase(Now));
    Data->SetNumberField(TEXT("pet_seconds"),G);
    Data->SetNumberField(TEXT("petter"),G<0 ? 0 : Petter);
    Data->SetNumberField(TEXT("facing"),Facing);
    Data->SetNumberField(TEXT("step_cm"),Approach);
    return Data;
}

bool FCampDog::Restore(const TSharedPtr<FJsonObject>& Data,double Now)
{
    double Route,Time,Yaw,Step;
    int32 Slot;
    if (!Data || !Data->TryGetNumberField(TEXT("route_seconds"),Route) || Route<0 || Route>CampDog::Period() ||
        !Data->TryGetNumberField(TEXT("pet_seconds"),Time) || (Time!=-1 && (Time<0 || Time>CampDog::PetLength)) ||
        !Data->TryGetNumberField(TEXT("petter"),Slot) || Slot<0 || Slot>8 || ((Slot==0)!=(Time<0)) ||
        !Data->TryGetNumberField(TEXT("facing"),Yaw) || FMath::Abs(Yaw)>180.01 ||
        !Data->TryGetNumberField(TEXT("step_cm"),Step) || FMath::Abs(Step)>83.01) return false;
    Petter=uint8(Slot);
    Resume=Slot ? Now+CampDog::PetLength-Time : -1.;
    Start=FMath::Max(Resume,Now)-Route;
    Facing=Yaw;
    Approach=Step;
    return true;
}

void ACamper::VisitBaxter(float Dt)
{
    const auto* State=GetWorld()->GetGameState<ACampState>();
    if (!State || StrokeAt>=0)
    {
        bRubbing=false;
        return;
    }
    const auto& Dog=State->Dog;
    const double Now=State->StageTime();
    const double T=Dog.Greeting(Now);
    if (T>=0 && Slot && Dog.Petter==Slot && AcceptedPet!=Dog.Resume)
    {
        AcceptedPet=Dog.Resume;
        bRubbing=true;
    }
    if (!bRubbing) return;
    // Releasing the greeting on movement gives control back to the camper.
    // The short tail wag can finish independently.
    const auto Frame=Dog.At(Now);
    const auto Goal=FVector(Frame.X,Frame.Y,0)-GetActorLocation();
    if (T<0 || GetVelocity().SizeSquared2D()>225. || GetCharacterMovement()->IsFalling() ||
        (T>1.01 && T<5.72 && FMath::Abs(Goal.Size2D()-83.)>10.))
    {
        StrokeAlpha=FMath::Max(0.f,StrokeAlpha-7.5f*Dt);
        if (!StrokeAlpha || T<0)
        {
            StrokeAlpha=0;
            bRubbing=false;
            WorkPose.Reset();
        }
        return;
    }
    if (HasAuthority() || IsLocallyControlled())
        SetActorRotation(FMath::RInterpConstantTo(GetActorRotation(),
            FRotator(0,Dog.Facing+180.,0),Dt,610.f));
    if (!State->Baxter) return;
    const int I=(CampWardrobe::IsPortrait(LookId) ? 0 : 2)+int(Frame.Action==CampDog::Scratch);
    if (!Greetings[I])
    {
        auto Take=MakeShared<FCampTake>();
        if (!Take->Read(FString::Printf(TEXT("Pet%02d"),I)))
        {
            bRubbing=false;
            return;
        }
        Greetings[I]=Take;
    }
    WorkPose=Greetings[I];
    StrokeTime=T;
    StrokeAlpha=CampDog::Ease((T-.12)/.62)*CampDog::Ease((CampDog::PetLength-T-.05)/.59);
}

void ACamper::ServerPet_Implementation()
{
    if (InOpening() || Crossing() || bInWood) return;
    if (auto* Mode=GetWorld()->GetAuthGameMode<ACampMode>()) Mode->Pet(this);
}

void ACampMode::Pet(ACamper* Pawn)
{
    auto* State=GetGameState<ACampState>();
    if (!State || !bReady || !IsValid(Pawn) || !Pawn->Slot || !Pawn->GetController() ||
        Slots.FindRef(Pawn->GetController())!=Pawn->Slot || Pawn->GetController()->GetPawn()!=Pawn ||
        !Pawn->GetCharacterMovement()->IsMovingOnGround() || Pawn->GetVelocity().Size2D()>20.) return;
    const double Now=State->StageTime();
    const FVector Here=Pawn->GetActorLocation();
    if (Story.CanPetSoot(Here))
    {
        if (ReadyAt.FindRef(Pawn->Slot)>Clock()) return;
        ReadyAt.Add(Pawn->Slot,Clock()+1.);
        Story.Forge.Purr=Now;
        Story.Forge.Petter=Pawn->Slot;
        TownEvent(TEXT("soot_petted"),Pawn->Slot,Story.Soot());
        Pawn->ClientNote(TEXT("Tobin    ")+FForgeRules::Get().Pet);
        StorySync(TEXT("soot"));
        return;
    }
    if (State->Story.Day==1 || !State->Dog.CanPet(Now,Here) || ReadyAt.FindRef(Pawn->Slot)>Clock()) return;
    const auto Frame=State->Dog.At(Now);
    State->Dog.Greet(Now,Here,Pawn->Slot);
    State->ForceNetUpdate();
    Capture(Pawn->GetController(),Pawn->Slot);
    auto Detail=MakeShared<FJsonObject>();
    Detail->SetStringField(TEXT("pose"),State->Dog.At(Now).Action==CampDog::Scratch ?
        TEXT("PettedSitting") : TEXT("PettedStanding"));
    FGatherSite Target;
    Target.Id=TEXT("baxter");
    Target.Point=FVector(Frame.X,Frame.Y,0);
    Event(TEXT("dog_petted"),Pawn->Slot,FString(),&Target,Detail);
    Save(TEXT("baxter"));
}

bool FCampDogView::Make(ACampState& State)
{
    if (!Model.Make(State,TEXT("Baxter"),FVector::ZeroVector,180)) return false;
    const TCHAR* Suffix[]={TEXT(""),TEXT("Walk"),TEXT("Nose"),TEXT("Wag"),
        TEXT("Sit"),TEXT("PetStand"),TEXT("PetSit"),TEXT("Leap")};
    static_assert(UE_ARRAY_COUNT(Suffix)==CampDog::Count);
    Motion[0]=MoveTemp(Model.Take);
    Model.Body->SetVisibility(false);
    for (int I=1; I<CampDog::Count; ++I)
    {
        if (!Motion[I].Read(FString(TEXT("Baxter"))+Suffix[I]) || Motion[I].Count()!=Motion[0].Count()) return false;
        for (int J=0; J<Motion[0].Count(); ++J)
            if (Motion[I].NameOf(J)!=Motion[0].NameOf(J)) return false;
    }
    return true;
}

double FCampDogView::Time(CampDog::Frame Frame) const
{
    const double Length=Motion[Frame.Action].Length();
    if (Frame.Action==CampDog::Sit || Frame.Action==CampDog::Rub ||
        Frame.Action==CampDog::Scratch || Frame.Action==CampDog::Leap)
        return FMath::Min(Frame.Time,Length);
    return FMath::Fmod(Frame.Time,Length);
}

void FCampDogView::Pose(CampDog::Frame Frame,float Dt,double Up,bool Cut)
{
    auto& Body=*Model.Body;
    const double Before=Previous==Frame.Action && !Cut ? PreviousTime : -1.;
    const double T=Frame.Time;
    PreviousTime=T;
    if (Before>=0 && T>Before && T-Before<.4 && Body.GetWorld()->AllowAudioPlayback())
    {
        const FVector Point(Frame.X,Frame.Y,Up+35);
        auto Cue=[&](double At,const TCHAR* Key,float Gain,float Pitch=1.f)
        {
            if (At>Before && At<=T) CampScenery::Play(*Body.GetOwner(),Key,Point,Gain,Pitch);
        };
        if (Frame.Action==CampDog::Walk)
        {
            const double Beat=FMath::FloorToDouble(T);
            Cue(Beat,TEXT("pad1"),.194f);
            Cue(Beat+.29,TEXT("pad2"),.104f,1.06f);
            Cue(Beat+.5,TEXT("pad2"),.172f,.93f);
            Cue(Beat+.79,TEXT("pad1"),.085f,1.13f);
        }
        if (Frame.Action==CampDog::Nose) Cue(1.48,TEXT("sniff"),.149f);
        if (Frame.Action==CampDog::Leap)
        {
            Cue(.93,TEXT("pad2"),.25f,.91f);
            Cue(1.638,TEXT("earth_2"),.395f,1.19f);
            Cue(1.737,TEXT("pad2"),.317f,.86f);
            Cue(2.04,TEXT("ruff"),.34f,1.03f);
        }
        if (Frame.Action==CampDog::Rub || Frame.Action==CampDog::Scratch)
        {
            Cue(1.,TEXT("scruff"),.067f);
            Cue(2.65,TEXT("scruff"),.064f);
            Cue(4.30,TEXT("scruff"),.077f);
        }
    }
    if (Previous!=Frame.Action || Cut || !Body.IsVisible())
    {
        if (Previous!=INDEX_NONE && !Cut && Body.IsVisible())
        {
            From=Body.BoneSpaceTransforms;
            Blend=0;
        }
        else From.Reset();
        Previous=Frame.Action;
        Body.SetVisibility(true);
    }
    Model.Locate({Frame.X,Frame.Y,Up},Frame.Facing);
    Motion[Frame.Action].Apply(Body,Time(Frame));
    if (auto* Eyes=Cast<UMaterialInstanceDynamic>(Body.GetMaterial(0)))
    {
        const double Blink=1.-FMath::SmoothStep(.009,.093,FMath::Abs(FMath::Fmod(T,3.421)-1.154));
        const bool Happy=(Frame.Action==CampDog::Rub || Frame.Action==CampDog::Scratch);
        const double Smile=Happy ? .68*CampDog::Ease(T-1.2)*CampDog::Ease(5.6-T)*(.5+.5*FMath::Cos(4.46*T)) : 0.;
        Eyes->SetScalarParameterValue(TEXT("Lids"),FMath::Max(Blink,Smile));
        // Follow the nearest active camper across the front of the face.
        // The shared route and the actual pet remain entirely host-owned.
        const FRotator View(0,Frame.Facing,0);
        const FVector Head=Body.GetComponentLocation()+View.RotateVector(FVector(29,0,71));
        double Best=FMath::Square(410.);
        FLinearColor Direction(0,0,0);
        if (Frame.Action!=CampDog::Leap && Frame.Action!=CampDog::Walk)
        {
            for (TActorIterator<ACamper> It(Body.GetWorld()); It; ++It)
            {
                if (!It->Slot || It->IsHidden()) continue;
                const FVector To=View.UnrotateVector(It->GetActorLocation()+FVector(0,0,60)-Head);
                if (To.X<5 || To.SizeSquared()>=Best) continue;
                Best=To.SizeSquared();
                const FVector Aim=To.GetSafeNormal();
                Direction=FLinearColor(-.165*Aim.Y,.132*Aim.Z,0);
            }
        }
        Direction.R+=.043f*FMath::Sin(2.6*T);
        Direction.G+=.025f*FMath::Cos(3.13*T);
        Eyes->SetVectorParameterValue(TEXT("Attend"),Direction);
    }
    if (From.Num()==Body.BoneSpaceTransforms.Num())
    {
        Blend+=Dt/.246;
        const auto Mix=CampDog::Ease(Blend);
        for (int I=1; I<From.Num(); ++I)
        {
            Body.BoneSpaceTransforms[I].BlendWith(From[I],1.-Mix);
        }
        if (Blend>=1) From.Reset();
    }
}

void FCampDogView::Update(ACampState& State,float Dt)
{
    const auto* PC=State.GetWorld()->GetFirstPlayerController();
    if (!PC || !PC->GetPawn())
    {
        if (Model.Body->IsVisible()) Model.Body->SetVisibility(false);
        return;
    }
#if !UE_BUILD_SHIPPING
    if (Inspect(State,Dt)) return;
#endif
    const auto& Dog=State.Dog;
    const double Now=State.StageTime();
    auto Frame=Dog.At(Now);
    const double Greet=Dog.Greeting(Now);
    if (Greet>=0 && FMath::Abs(Dog.Approach)>12.)
    {
        const double Tail=CampDog::PetLength-Greet;
        if (Greet<.69 || Tail<.75)
        {
            const double Part=CampDog::Ease(Greet/.72)*CampDog::Ease(Tail/.78);
            Frame.Action=CampDog::Walk;
            Frame.Time=2.+Dog.Approach*Part/CampDog::Stride;
        }
    }
    Pose(Frame,Dt);
}
