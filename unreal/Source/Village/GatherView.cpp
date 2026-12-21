#include "Camp.h"
#include "CampScenery.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/World.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "GameFramework/PlayerController.h"
#include "Camera/PlayerCameraManager.h"

namespace
{
using namespace CampScenery;
using FPart=UStaticMeshComponent;

struct FTimber
{
    FPart* Solid=nullptr;
    FPart* Body=nullptr;
    FPart* Roots=nullptr;
    FPart* Cap=nullptr;
    FPart* End=nullptr;
    FPart* Litter=nullptr;
    FPart* Mined=nullptr;
    bool bOutcrop=false;
    FTransform Rest=FTransform::Identity;
    FVector Away=FVector::ForwardVector;
    float Age=10;
    bool bFalling=false;
    bool bObstructing=false;

    void SightLine(bool Blocked)
    {
        if (bObstructing==Blocked) return;
        bObstructing=Blocked;
        for (auto* Part:{Body,Roots,Cap,Mined})
            if (Part) Part->SetHiddenInGame(Blocked,true);
    }
};

struct FChip
{
    FPart* Part;
    FVector At,Velocity,Size;
    double Spin,Time,Life;
};

const TCHAR* TreeType(int32 Variant)
{
    static const TCHAR* Types[]={TEXT("Crown0"),TEXT("Crown1"),TEXT("Crown2")};
    return Types[Variant%3];
}

const TCHAR* StoneType(int32 I)
{
    static const TCHAR* Types[]={TEXT("rock_slate"),TEXT("rock_crag"),TEXT("boulder"),TEXT("rock_stack")};
    return Types[I%4];
}

void SetupSite(ACampState& State,const FGatherSite& S,int32 I,FTimber& Art)
{
    const float K=S.DisplayScale();
    const auto At=S.Point;
    const auto R=FRotator(0,-FMath::RadiansToDegrees(S.Yaw),0);
    if (S.Kind==TEXT("crate"))
        Block(State,FName(*FString::Printf(TEXT("Stack_%03d"),I)),TEXT("Cylinder"),At+FVector(0,0,51),{.693,.693,1.02});
    if (S.Tree() || S.Rock())
    {
        const auto Name=FName(*FString::Printf(TEXT("Resource_%03d"),I));
        const FVector Size=S.Tree()?FVector(.59,.59,2.8):FVector(1.43,1.43,1.03);
        Art.Solid=Block(State,Name,TEXT("Cylinder"),At+FVector(0,0,Size.Z*50*K),Size*K);
        Art.Solid->CanCharacterStepUpOn=ECB_No;
    }
    if (!Visible(State)) return;
    if (S.Tree())
    {
        const auto Hinge=At+FVector(0,0,73*K);
        if (Model(TreeType(S.Variant)))
        {
            const auto Id=FString::FromInt(S.Variant);
            Art.Roots=Piece(State,TEXT("Roots")+Id,FTransform(R,At,FVector(K)));
            Art.Cap=Piece(State,TEXT("Grain")+Id,FTransform(R,Hinge,FVector(K)));
            Art.Body=Piece(State,TreeType(S.Variant),FTransform(R,Hinge,FVector(K)));
            Art.End=Piece(State,TEXT("Grain")+Id,FTransform(R,Hinge-FVector(0,0,.4),FVector(K)));
            Art.End->AttachToComponent(Art.Body,FAttachmentTransformRules::KeepWorldTransform);
            Art.Litter=Piece(State,TEXT("Shavings"),FTransform(R,At,FVector(K)));
        }
        else
        {
            Shape(State,TEXT("Cylinder"),At+FVector(0,0,36*K),FVector(.58,.58,.73)*K,TEXT("6f452d"));
            Art.Body=Shape(State,TEXT("Cylinder"),Hinge+FVector(0,0,120*K),FVector(.53,.53,2.4)*K,TEXT("83492b"));
            for (int J=0;J<3;++J)
            {
                auto* Crown=Shape(State,TEXT("Cone"),Hinge+FVector(0,0,(234+J*99)*K),
                    FVector(3.4-J*.59,3.4-J*.59,3.3)*K,J==1?TEXT("326845"):TEXT("215546"));
                Crown->AttachToComponent(Art.Body,FAttachmentTransformRules::KeepWorldTransform);
            }
        }
    }
    if (S.Rock())
    {
        Art.bOutcrop=FForgeRules::Get().Outcrop.Contains(S.Id) && Model(TEXT("IronVein"));
        const TCHAR* Stone=StoneType(I);
        Art.Body=Model(Stone)?Piece(State,Stone,FTransform(R,At-FVector(0,0,8*K),FVector(K))):
            Shape(State,TEXT("Sphere"),At+FVector(0,0,38*K),FVector(1.74,1.62,1.48)*K,TEXT("787973"),R);
        if (Model(TEXT("Shingle"))) Art.Litter=Piece(State,TEXT("Shingle"),FTransform(R,At,FVector(1.24*K)));
    }
    if (S.Loose())
    {
        if (S.Wood())
        {
            Art.Body=Shape(State,TEXT("Cylinder"),At+FVector(0,0,5),{.089,.089,.83},TEXT("914b27"),FRotator(87,R.Yaw,0));
            auto* Fork=Shape(State,TEXT("Cylinder"),At+R.RotateVector({9,6,8}),{.053,.053,.38},
                TEXT("ae6f3d"),FRotator(71,R.Yaw+36,0));
            Fork->AttachToComponent(Art.Body,FAttachmentTransformRules::KeepWorldTransform);
        }
        else Art.Body=Model(TEXT("rock_crag"))?Piece(State,TEXT("rock_crag"),FTransform(R,At,FVector(.167))):
            Shape(State,TEXT("Sphere"),At+FVector(0,0,7),{.32,.26,.28},TEXT("8f8981"),R);
    }
    if (S.Kind==TEXT("crate") && Model(TEXT("firewood_stack")))
        Art.Body=Piece(State,TEXT("firewood_stack"),FTransform(R,At));
    if (Art.Body) Art.Rest=Art.Body->GetComponentTransform();
}
}

struct FClearingView
{
    TArray<FTimber> Sites;
    TArray<FChip> Chips;
    ACampState& State;
    FRandomStream Dice{17114};

    explicit FClearingView(ACampState& In):State(In)
    {
        Sites.SetNum(State.Field.Sites.Num());
        for (int I=0;I<Sites.Num();++I) SetupSite(State,State.Field.Sites[I],I,Sites[I]);
    }

    void Sync()
    {
        for (int32 I=0;I<Sites.Num();++I)
        {
            const auto& S=State.Field.Sites[I];
            auto& Art=Sites[I];
            const bool Live=S.Damage>=0;
            if (Art.Solid && S.Tree())
            {
                const double Height=(Live?280.:72.)*S.Size;
                Art.Solid->SetWorldLocation(S.Point+FVector(0,0,Height*.5));
                Art.Solid->SetWorldScale3D(FVector(.59*S.Size,.59*S.Size,Height*.01));
            }
            else if (Art.Solid)
                Art.Solid->SetCollisionEnabled(Live?ECollisionEnabled::QueryOnly:ECollisionEnabled::NoCollision);
            if (!Art.Body) continue;
            if (S.Damage==0) Art.bFalling=false;
            Art.Body->SetVisibility(Live || Art.bFalling,true);
            if (Art.Litter) Art.Litter->SetVisibility(S.Damage!=0);
            if (Art.Mined) Art.Mined->SetVisibility(!Live);
            if (S.Tree() && Art.Roots)
            {
                Art.Cap->SetVisibility(!Live);
                Art.End->SetVisibility(Art.bFalling);
                const FVector Direction=FRotator(0,S.Cut*11.25,0).Vector();
                const float Depth=Live ? float(S.Damage)/S.Strength() : 0;
                for (auto* Trunk:{Art.Roots,Art.Body})
                    if (auto* Bark=Cast<UMaterialInstanceDynamic>(Trunk->GetMaterial(0)))
                    {
                        Bark->SetVectorParameterValue(TEXT("Hinge"),FLinearColor(
                            float(S.Point.X),float(S.Point.Y),73.f*S.Size,S.Size));
                        Bark->SetVectorParameterValue(TEXT("Strike"),FLinearColor(
                            float(Direction.X)*Depth,float(Direction.Y)*Depth,0,1));
                    }
            }
            if (S.Rock())
                if (auto* Patina=Cast<UMaterialInstanceDynamic>(Art.Body->GetMaterial(0)))
                    Patina->SetScalarParameterValue(TEXT("Damage"),FMath::Clamp(.333f*S.Damage,0.f,1.f));
            if (Live && !Art.bFalling)
            {
                auto Scale=Art.Rest.GetScale3D();
                Art.Body->SetWorldTransform(FTransform(Art.Rest.GetRotation(),Art.Rest.GetTranslation(),Scale));
            }
        }
    }

    void Burst(FVector At,FVector Dir,bool Wood,int32 Count,bool Heavy)
    {
        if (!Visible(State)) return;
        auto R=[&](double A,double B){return Dice.FRandRange(A,B);};
        for (int J=0;J<Count && Chips.Num()<160;++J)
        {
            const double H=R(.031,.11)*(Heavy && !Wood?2.77:1.);
            const auto Extent=Wood?FVector(H,H*.43,H*.175):FVector(H,H*.713,H*.645);
            const TCHAR* Tint=Wood?(J%3?TEXT("dfab62"):TEXT("9b592d")):(J%3?TEXT("797474"):TEXT("ada296"));
            auto* Chunk=(!Wood && Model(TEXT("rock_crag")))?
                Piece(State,TEXT("rock_crag"),FTransform(FQuat::Identity,At,Extent)):
                Shape(State,TEXT("Cube"),At,Extent,Tint,FRotator::ZeroRotator,false);
            const auto V=Dir*R(19,136)+FVector(R(-143,143),R(-143,143),R(72,Heavy?352:230));
            Chips.Add({Chunk,At,V,Extent,R(-672,672),0,R(.68,1.28)});
        }
    }

    void Impact(int32 Index,FVector Origin,bool bFinish)
    {
        if (!Sites.IsValidIndex(Index)) return;
        const auto& S=State.Field.Sites[Index];
        auto& A=Sites[Index];
        const FVector D=(S.Point-Origin).GetSafeNormal2D();
        const auto Contact=S.Loose()?FWorkContact{0.,14.,0.}:S.Contact(Index,Origin);
        const FVector Hit=S.Point+FVector(0,0,Contact.Height)-D*Contact.Radius;
        const auto Key=FString::Printf(TEXT("%s_%d"),S.Wood()?TEXT("chop"):TEXT("strike"),Dice.RandRange(1,4));
        Play(State,Key,Hit,S.Loose()?.16f:.72f,S.Loose()?1.52f:Dice.FRandRange(.95,1.04));
        if (S.Loose()) return;
        Burst(Hit,-D,S.Tree(),bFinish?23:9,bFinish);
        A.Age=0;
        A.Away=D.IsNearlyZero()?FVector::ForwardVector:D;
        if (!bFinish) return;
        Play(State,S.Tree()?TEXT("tree_fall_1"):TEXT("rock_break_1"),Hit,.74f,Dice.FRandRange(.946,1.03));
        if (S.Tree() && A.Body)
        {
            A.bFalling=true;
            A.Body->SetVisibility(true,true);
        }
    }

    void Tick(float Dt)
    {
        // Only the local view should give way to the orbit camera. Leave
        // visibility, collision, the state of a cut and falling trees alone.
        const auto* PC=State.GetWorld()->GetFirstPlayerController();
        const auto* Pawn=PC && PC->IsLocalController() ? Cast<ACamper>(PC->GetPawn()) : nullptr;
        const bool Orbit=Pawn && PC->PlayerCameraManager && PC->GetViewTarget()==Pawn;
        const FVector Eye=Orbit ? PC->PlayerCameraManager->GetCameraLocation() : FVector::ZeroVector;
        const FVector Line=Orbit ? Pawn->GetActorLocation()-Eye : FVector::ZeroVector;
        const double Length=Line.SizeSquared2D();
        // During the shoulder shot at Wren's trail the lantern can sit
        // between the player and the guide even when the post clears the pawn.
        const bool TrailLesson=Orbit && State.Story.HasHunt() && !Pawn->bInWood &&
            FVector::DistSquared2D(Pawn->GetActorLocation(),FHuntRules::Wren())<FMath::Square(680.);
        for (auto* Lamp : State.Lanterns)
        {
            if (!Lamp) continue;
            const FVector To=Lamp->GetComponentLocation()-Eye;
            const double T=Length>1. ? (To.X*Line.X+To.Y*Line.Y)/Length : -1.;
            const FVector Gap=To-Line*FMath::Max(0.,T);
            const double Clearance=(Lamp->bHiddenInGame ? 78. : 58.)+(TrailLesson?91.:0.);
            const bool Hide=T>-.13 && T<.94 && Gap.SizeSquared2D()<Clearance*Clearance && -Gap.Z<286.;
            if (Hide!=bool(Lamp->bHiddenInGame)) Lamp->SetHiddenInGame(Hide);
        }
        for (int I=0;I<Sites.Num();++I)
        {
            auto& A=Sites[I];
            if (!A.Body) continue;
            const auto& S=State.Field.Sites[I];
            // The forge can arrive after the clearing or after replication of
            // the rocks. Reuse the striking surface, chips and camera handling.
            if (A.bOutcrop && State.Story.HasForge())
            {
                A.bOutcrop=false;
                if (Dress(*A.Body,TEXT("IronVein")))
                {
                    A.Rest.SetTranslation(S.Point);
                    A.Body->SetWorldTransform(A.Rest);
                    if (Model(TEXT("HewnStone")))
                    {
                        A.Mined=Piece(State,TEXT("HewnStone"),A.Rest);
                        A.Mined->SetVisibility(S.Damage<0);
                        A.Mined->SetHiddenInGame(A.bObstructing);
                    }
                    if (auto* Patina=Cast<UMaterialInstanceDynamic>(A.Body->GetMaterial(0)))
                        Patina->SetScalarParameterValue(TEXT("Damage"),FMath::Clamp(.333f*S.Damage,0.f,1.f));
                }
            }
            bool Cover=false;
            if (Length>1600 && !A.bFalling && (S.Tree() || S.Rock() || S.Kind==TEXT("crate")))
            {
                const FVector To=S.Point-Eye;
                const double T=(To.X*Line.X+To.Y*Line.Y)/Length;
                if (T>-.08 && T<.95)
                {
                    const FVector Gap=To-Line*FMath::Max(0.,T);
                    const double Radius=(S.Tree()?35.:S.Rock()?67.:61.)*S.DisplayScale()+(A.bObstructing ? 24.:13.);
                    const double Height=S.Tree() ? (S.Damage<0 ? 73. : 780.)*S.Size : S.Rock() ? 117.*S.DisplayScale() : 140.;
                    Cover=Gap.SizeSquared2D()<Radius*Radius && -Gap.Z<Height+24.;
                }
            }
            A.SightLine(Cover);
            if (A.Age>=3.4) continue;
            const double Before=A.Age;
            A.Age+=Dt;
            const double T=A.Age;
            const auto Axis=FVector::CrossProduct(FVector::UpVector,A.Away);
            double Angle=FMath::Exp(-T*11)*FMath::Sin(29*T)*.054;
            const FVector Pivot=S.Point+FVector(0,0,S.Tree()?73*S.Size:0);
            auto Scale=A.Rest.GetScale3D();
            if (A.bFalling)
            {
                // The butt stays at the hinge. Gravity takes over after the
                // initial bend, followed by one bounce on the lowest limbs.
                constexpr double Ground=1.44;
                double X=FMath::Clamp(T/Ground,0.,1.);
                Angle+=1.483*(.093*X+.907*X*X*X);
                if (T>=Ground)
                {
                    const double U=T-Ground;
                    Angle-=FMath::Abs(FMath::Sin(U*11.4))*.21*FMath::Exp(-U*6.);
                    if (Before<Ground)
                    {
                        const auto P=S.Point+A.Away*348*S.Size+FVector(0,0,39);
                        Burst(P,A.Away,true,26,true);
                        Play(State,TEXT("chop_3"),P,.48f,.57f);
                    }
                }
                Scale*=1.-.994*FMath::SmoothStep(2.35,3.3,T);
                if (T>=3.31)
                {
                    A.bFalling=false;
                    A.Body->SetVisibility(false,true);
                    A.Age=10;
                    continue;
                }
            }
            else if (T>.47) { Angle=0; A.Age=10; }
            const FQuat Turn(Axis,Angle);
            const FVector P=Pivot+Turn.RotateVector(A.Rest.GetLocation()-Pivot);
            A.Body->SetWorldTransform(FTransform(Turn*A.Rest.GetRotation(),P,Scale));
        }
        for (int I=Chips.Num()-1;I>=0;--I)
        {
            auto& C=Chips[I];
            C.Time+=Dt;
            if (C.Time>=C.Life)
            {
                C.Part->DestroyComponent();
                Chips.RemoveAtSwap(I);
                continue;
            }
            C.Velocity.Z-=981*Dt;
            C.At+=C.Velocity*Dt;
            if (C.At.Z<2)
            {
                C.At.Z=2;
                C.Velocity*=.53;
                C.Velocity.Z*=-.59;
                C.Spin*=.45;
            }
            const double Y=C.Spin*C.Time;
            C.Part->SetWorldTransform(FTransform(FRotator(Y,Y*.6,0),C.At,
                C.Size*(1.-FMath::SmoothStep(.69,1.,C.Time/C.Life))));
        }
    }
};

void ACampState::Refresh()
{
    if (Field.Sites.IsEmpty() || (!HasActorBegunPlay() && !IsActorBeginningPlay())) return;
    if (HasAuthority()) Harvest.Update(Field);
    if (!Clearing) Clearing=MakeShared<FClearingView>(*this);
    if (Clearing->Sites.Num()==Field.Sites.Num()) Clearing->Sync();
}
void ACampState::TickClearing(float Dt)
{
    if (Clearing) Clearing->Tick(Dt);
}
void ACampState::Impact_Implementation(int32 Index,int32 PlayerSlot,FVector Origin,bool bFinish)
{
    if (Clearing) Clearing->Impact(Index,Origin,bFinish);
}
