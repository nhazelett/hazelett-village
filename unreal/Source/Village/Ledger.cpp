#include "Ledger.h"
#include "Workshop.h"
#include "Camp.h"
#include "CampScenery.h"
#include "Components/StaticMeshComponent.h"
#include "Components/PoseableMeshComponent.h"

namespace
{
constexpr int32 Marks=28;

// The same curve drives the pen and the wet ink. Stepping to a frame,
// joining late and replaying the scene all leave exactly the same mark.
FVector Flourish(double U)
{
    const double Line=U*UE_DOUBLE_PI;
    return {18.8-14.7*U+1.3*FMath::Sin(4*Line),.93,
        -4.+(.32+1.85*FMath::Square(1.-U))*FMath::Sin(5*Line)+.48*FMath::Sin(Line)};
}

double Open(double T,double Delay=0.)
{
    return FMath::SmoothStep(92.22+Delay,92.91+Delay,T)*
        (1.-FMath::SmoothStep(97.25-Delay,98.03-Delay,T));
}
}

void MayorLedger::Stage(ACampState& State,TArray<UStaticMeshComponent*>& Pages,
    TArray<UStaticMeshComponent*>& Set)
{
    auto Add=[&](const TCHAR* Color)
    {
        auto* M=CampScenery::Shape(State,TEXT("Cube"),FVector::ZeroVector,
            FVector(.01),Color,FRotator::ZeroRotator,false);
        M->SetMobility(EComponentMobility::Movable);
        Set.Add(M);
        Pages.Add(M);
    };
    for (const TCHAR* Color:{TEXT("eed6a6"),TEXT("78412d"),TEXT("c28b53"),
        TEXT("f7dda1"),TEXT("ffedc3"),TEXT("e8b769"),TEXT("ac3842")}) Add(Color);
    for (int32 I=0;I<5;++I) Add(TEXT("ba8e62"));
    for (int32 I=0;I<Marks;++I) Add(TEXT("382334"));
}

void MayorLedger::Sign(UPoseableMeshComponent& Body,UStaticMeshComponent* Pen,
    UStaticMeshComponent& Book,TArray<UStaticMeshComponent*>& Pages,
    const FTransform& Base,const FTransform& Gesture,double T)
{
    const bool Showing=T>=92.17 && T<98.1;
    if (Pen) Pen->SetVisibility(Showing);
    Book.SetVisibility(Showing);
    if (!Showing)
    {
        if (Pages.Num() && Pages[0]->IsVisible())
            for (auto* M:Pages) M->SetVisibility(false);
        return;
    }

    const auto& Actor=Body.GetComponentTransform();
    const double Amount=Open(T);
    const auto Home=Base.GetRelativeTransform(Actor);
    // Tip the paper into the close-up but keep the original lift, sway
    // and change of subject on the following cut.
    auto P=Home.GetLocation();
    P.X+=1.5;
    P.Y-=4.;
    P.Z+=4.+1.5*Amount;
    const auto Tilt=FQuat(FVector::ForwardVector,-.21*Amount)*Home.GetRotation();
    const auto Bottom=FTransform(Tilt,P)*Actor;
    Book.SetWorldTransform(Bottom);
    const auto Hinge=Bottom.TransformPosition({-11.3,-2.96,0});
    auto Leaf=[&](double Angle)
    {
        return FTransform(Bottom.GetRotation()*FQuat(FVector::UpVector,
            FMath::DegreesToRadians(-Angle)),Hinge);
    };

    int32 I=0;
    auto Put=[&](const FTransform& Parent,FVector Centre,FVector Cm,FQuat R=FQuat::Identity)
    {
        auto* M=Pages[I++];
        M->SetVisibility(Cm.X>.001);
        if (M->IsVisible()) M->SetWorldTransform(FTransform(R,Centre,Cm*.01)*Parent);
    };
    const auto Cover=Leaf(165.*Amount);
    const auto Paper=Leaf(163.*Open(T,.055));
    const auto Top=Leaf(161.*Open(T,.123));
    Put(Bottom,{0,-1.63,0},{21.9,.47,29.2});
    Put(Cover,{11.35,-.43,0},{23.3,.85,30.3});
    Put(Cover,{.29,-.09,0},{.89,1.82,30.6});
    Put(Paper,{11.21,.19,0},{21.7,.42,29.3});
    Put(Top,{11.17,.58,0},{21.5,.59,29.1});
    Put(Top,{11.,.91,10.7},{17.,.08,.34});
    Put(Bottom,{7.,-1.92,-10.9},{1.4,.11,12.});
    for (int32 K=0;K<5;++K)
        Put(Bottom,{-1.5,-1.9,8.-K*2.8},{13.5-(K%3)*1.3,.08,.105});
    const double U=FMath::SmoothStep(93.21,94.39,T);
    for (int32 K=0;K<Marks;++K)
    {
        const double A=double(K)/Marks;
        const double B=FMath::Clamp(U,A,double(K+1)/Marks);
        const auto First=Flourish(A),Last=Flourish(B);
        Put(Top,(First+Last)*.5,{(Last-First).Size(),.091,.24},(Last-First).Rotation().Quaternion());
    }

    if (!Pen) return;
    const double Down=FMath::SmoothStep(92.82,93.21,T)*(1.-FMath::SmoothStep(94.39,94.79,T));
    const auto Rest=Gesture.TransformPosition({0,0,-13.8});
    const auto Start=Actor.TransformPosition({-22,32,137});
    const auto Lift=FMath::Lerp(Start,Rest,FMath::SmoothStep(93.3,94.6,T));
    const auto Nib=FMath::Lerp(Lift,Top.TransformPosition(Flourish(U)),Down);
    const auto Angle=Actor.TransformVectorNoScale({-.49+.08*FMath::Sin(U*24.),-.22,.86}).GetSafeNormal();
    const auto Shaft=FMath::Lerp(Gesture.GetUnitAxis(EAxis::Z),Angle,Down).GetSafeNormal();
    const auto Tip=Workshop::Write(Body,Nib,Shaft,Bottom);
    Pen->SetWorldLocationAndRotation(Tip+Shaft*13.8,FRotationMatrix::MakeFromZ(Shaft).ToQuat());
}
