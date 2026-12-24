#include "Workshop.h"
#include "Camp.h"
#include "CampFitting.h"
#include "CampScenery.h"
#include "LaterDays.h"
#include "SwordGrip.h"
#include "Components/PoseableMeshComponent.h"
#include "Components/SkeletalMeshComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/StaticMesh.h"
#include "Engine/SkeletalMesh.h"
#include "Animation/MorphTarget.h"
#include "Materials/MaterialInstanceDynamic.h"

namespace
{
constexpr double StrikeAt=.68;
const FVector Across(1,0,0), BenchForward(0,1,0), Up(0,0,1);

FQuat Bearing(FVector Shaft,FVector Knuckles)
{
    return FRotationMatrix::MakeFromZX(Shaft,Knuckles).ToQuat();
}

FTransform Around(FQuat Rotation,FVector From,FVector To)
{
    return FTransform(Rotation,To-Rotation.RotateVector(From));
}

// All four joints are siblings. Solve from the *animated* shoulder, with
// the measured grip offset inside the chain and the cuff turning with the wrist.
struct FArm
{
    FTransform Coat, Sleeve, Fist;
    void Fit(FVector Arm,FVector Elbow,FVector Wrist,FVector From,FVector To,FQuat Hand,FVector Pole)
    {
        const double A=(Elbow-Arm).Size(), B=(Wrist-Elbow).Size();
        const FVector Line=(To-From).GetSafeNormal();
        const double Reach=FMath::Clamp((To-From).Size(),FMath::Abs(A-B)+.1,A+B-.06);
        const double Along=(A*A-B*B+Reach*Reach)/(2.*Reach);
        const auto Bend=FVector::VectorPlaneProject(Pole,Line).GetSafeNormal();
        const auto At=From+Line*Along+Bend*FMath::Sqrt(FMath::Max(0.,A*A-Along*Along));
        const auto End=From+Line*Reach;
        const auto Lift=FQuat::FindBetweenNormals((Elbow-Arm).GetSafeNormal(),(At-From).GetSafeNormal());
        const auto Roll=FQuat::FindBetweenNormals(Hand.RotateVector((Wrist-Elbow).GetSafeNormal()),
            (End-At).GetSafeNormal())*Hand;
        Coat=Around(Lift,Arm,From);
        Sleeve=Around(Roll,Elbow,At);
        Fist=Around(Hand,Wrist,End);
    }
};
}

void FBenchPose::Apply(FCompactPose& Pose,bool Portrait,float Weight) const
{
    if (Job==Idle || Weight<=0.f) return;
    const auto& Bones=Pose.GetBoneContainer();
    const FCompactPoseBoneIndex Root(0);
    const auto Base=Bones.GetRefPoseTransform(Root);
    auto Index=[&](FName Name)
    {
        const int32 Id=Bones.GetPoseBoneIndexForBoneName(Name);
        return Id<=0?FCompactPoseBoneIndex(INDEX_NONE):Bones.MakeCompactPoseIndex(FMeshPoseBoneIndex(Id));
    };
    auto Bind=[&](FCompactPoseBoneIndex Id) { return Bones.GetRefPoseTransform(Id)*Base; };
    auto Seat=[&](FCompactPoseBoneIndex Id,const FTransform& Motion)
    {
        if (Id.IsValid()) Pose[Id].BlendWith(Bind(Id)*Motion*Pose[Root].Inverse(),Weight);
    };
    for (int32 Side:{-1,1})
    {
        const bool R=Side<0;
        const auto Top=Index(R?TEXT("UpperArmR"):TEXT("UpperArmL"));
        const auto Middle=Index(R?TEXT("ForeArmR"):TEXT("ForeArmL"));
        const auto End=Index(R?TEXT("HandR"):TEXT("HandL"));
        if (!Top.IsValid() || !Middle.IsValid() || !End.IsValid()) continue;
        const auto Wrist=Bind(End).GetLocation();
        const auto Palm=CampFitting::ClosedPalm(Portrait,Side);
        const auto Shaft=SwordGrip::Axis(Portrait,Side);
        const auto Orient=R?Tool:(Job==Hone?Bearing(-Across,-Up):Bearing(Edge-Left,-Up));
        const auto Hand=Orient*Bearing(Shaft,Palm-Wrist).Inverse();
        const auto Target=(R?Right:Left)-Hand.RotateVector(Palm-Wrist);
        const FVector Pole(Side*.94,-.63,-1.14);
        FArm Arm;
        Arm.Fit(Bind(Top).GetLocation(),Bind(Middle).GetLocation(),Wrist,
            (Pose[Top]*Pose[Root]).GetLocation(),Target,Hand,Pole);
        Seat(Top,Arm.Coat);
        Seat(Middle,Arm.Sleeve);
        Seat(End,Arm.Fist);
        Seat(Index(R?TEXT("CuffR"):TEXT("CuffL")),Arm.Sleeve);
    }
}

double Workshop::Top()
{
    const auto* Iron=CampScenery::Model(TEXT("Ashgrove"));
    return Iron?Iron->GetBoundingBox().Max.Z-2.034:87.5;
}

double Workshop::Stroke(double Time)
{
    const double U=FMath::Frac(Time*1.04);
    return FMath::SmoothStep(.06,.43,U)*(1.-FMath::SmoothStep(.52,1.,U));
}

FVector Workshop::Pin(double Time)
{
    const double Phase=Time*4.68;
    return LaterDays::Grindstone()+FVector(9.*FMath::Cos(Phase),58,71+9.*FMath::Sin(Phase));
}

double FWorkshopHands::Strike(const FSmithBag& Bag,double Time,double Top,bool Portable)
{
    // Fill the gaps between host samples, bounded to a single update.
    // Dropping F or switching recipes must never start a free extra blow.
    const auto* Row=Bag.Recipe();
    const int32 Duration=Row?Row->Millis:FSmithBag::GearMillis;
    const int32 Count=FMath::Max(1,FMath::RoundToInt(Duration/820.));
    if (Recipe!=Bag.Choice || Work<0 || Bag.Work<Work)
    {
        Played=Bag.Work;
        LastStroke=-1;
    }
    if (Work!=Bag.Work || Recipe!=Bag.Choice)
    {
        Received=Time;
        Recipe=Bag.Choice;
        Work=Bag.Work;
    }
    Played=FMath::Max(Played,Work+FMath::Clamp((Time-Received)*1000.,0.,85.));
    const double Beats=Count*FMath::Min(Played/Duration,.99999);
    const double U=FMath::Frac(Beats);
    const double Lift=FMath::SmoothStep(.04,.46,U)*(1.-FMath::SmoothStep(.49,StrikeAt,U));
    const double Bounce=FMath::SmoothStep(.72,.82,U)*(1.-FMath::SmoothStep(.82,.99,U));
    const double Upstroke=Lift+.135*Bounce;
    const double Height=Top+4.;
    const double Arc=FMath::DegreesToRadians(89.*Upstroke);
    const FVector Shaft(0,FMath::Cos(Arc),FMath::Sin(Arc));
    const FVector Face(0,Shaft.Z,-Shaft.Y);
    Pose.Job=FBenchPose::Hammer;
    Pose.Portable=Portable;
    Pose.Cycle=Beats;
    Pose.Pressure=1.-Upstroke;
    Pose.Contact={-15,76,Height};
    Pose.Edge=Pose.Contact+FVector(5,-4,-2);
    Pose.Right=FMath::Lerp(Pose.Contact+FVector(0,-43,8.97),FVector(-27,23,149),Upstroke);
    Pose.Tool=Bearing(Shaft,Face);
    Pose.Left={16,37,Height+5+2.*Lift};
    return .055+.69*Pose.Pressure;
}

double FWorkshopHands::Sharpen(double Time)
{
    // Draw the blade across the crown, unweight the edge between passes.
    const double Wave=Time*4.06;
    const double Draw=FMath::Sin(Wave);
    const double Press=FMath::SmoothStep(-.18,.36,FMath::Cos(Wave));
    const double Lift=(1.-Press)*4.4;
    Pose.Job=FBenchPose::Hone;
    Pose.Portable=false;
    Pose.Cycle=Wave;
    Pose.Pressure=Press;
    Pose.Contact={0,48.5,101.5};
    Pose.Right=Pose.Contact+FVector(-34.+13.*Draw,-2,2.6+Lift);
    Pose.Left=Pose.Right+FVector(54,0,2.7);
    Pose.Edge=Pose.Right+Across*81.45;
    Pose.Tool=Bearing(Across,BenchForward*.90-Up*.44);
    return .18+.24*Press-.09*Draw;
}

void FWorkshopHands::Clear()
{
    for (auto* M:Pieces) M->DestroyComponent();
    Pieces.Reset();
    Pose=FBenchPose{};
    Work=-1;
    LastStroke=-1;
}

void FWorkshopHands::Present(ACamper& Owner,const FBenchPose& P,float Weight)
{
    using namespace CampScenery;
    if (P.Job!=Pose.Job) return;
    const FTransform World=Owner.GetMesh()->GetComponentTransform();
    const bool Anvil=P.Job==FBenchPose::Hammer;
    const double Show=FMath::SmoothStep(.81,.985,double(Weight));
    const double Size=FMath::Max(.001,Show);

    // Reuse this actor's collision-free tools through every stroke. The
    // imported meshes, simple fallbacks and FX all share one frame.
    int32 Next=0;
    auto Bit=[&](const TCHAR* Type,FVector Point,FVector Cm,FQuat Turn,const TCHAR* Color,
        const TCHAR* Asset=TEXT(""),bool Glow=false)
    {
        const bool First=!Pieces.IsValidIndex(Next);
        auto* M=First?Piece(Owner,Asset,World,Type,Color):Pieces[Next];
        if (First)
        {
            Pieces.Add(M);
            M->SetMobility(EComponentMobility::Movable);
            M->AttachToComponent(Owner.GetMesh(),FAttachmentTransformRules::SnapToTargetIncludingScale);
            if (Glow)
            {
                if (auto* Heat=Shader(TEXT("M_Ember"))) M->SetMaterial(0,Heat);
                M->SetCastShadow(false);
            }
        }
        ++Next;
        M->SetVisibility(Show>.01 && Cm.X>0.);
        if (M->IsVisible()) M->SetRelativeTransform(FTransform(Turn,Point,Cm*(.01*Size)));
        return M;
    };
    auto Rod=[&](FVector A,FVector B,double Width,const TCHAR* Color)
    {
        Bit(TEXT("Cylinder"),(A+B)*.5,{Width,Width,(B-A).Size()},
            FRotationMatrix::MakeFromZ(B-A).ToQuat(),Color);
    };
    const auto Straight=FQuat::Identity;
    const double Beat=Anvil?P.Cycle-StrikeAt:P.Cycle/(2.*UE_DOUBLE_PI)+.08;
    const double Since=Beat-FMath::FloorToDouble(Beat);
    const bool Strike=LastStroke>-1 && FMath::FloorToDouble(Beat)>FMath::FloorToDouble(LastStroke);
    if (Strike && Weight>.94f)
    {
        const float Gain=Owner.IsLocallyControlled()?1.f:.28f;
        const FVector Hit=World.TransformPosition(P.Contact);
        if (Anvil) Play(Owner,TEXT("ShieldStars"),Hit,.44f*Gain,.73f+.04f*(int32(P.Cycle)%3));
        else Play(Owner,TEXT("swing_1"),Hit,.31f*Gain,.72f);
    }
    LastStroke=Beat;
    if (Anvil)
    {
        const FVector Shaft=P.Tool.GetAxisZ();
        if (Model(TEXT("SmithHammer")))
            Bit(TEXT("Cube"),P.Right-Shaft*9.*Size,FVector(100),P.Tool,TEXT("714631"),TEXT("SmithHammer"));
        else
        {
            Rod(P.Right-Shaft*9,P.Right+Shaft*44,4.5,TEXT("794526"));
            Bit(TEXT("Cube"),P.Right+Shaft*43,{17.94,8,10},P.Tool,TEXT("596475"));
        }
        const FVector Bar=P.Contact-Up*2.;
        if (P.Portable)
        {
            const double Height=Bar.Z-2.;
            Bit(TEXT("Cylinder"),{Bar.X,Bar.Y,(Height-10)*.5},{41,41,Height-10},Straight,TEXT("77422a"));
            for (double H:{9.,Height-17.})
                Bit(TEXT("Cylinder"),{Bar.X,Bar.Y,H},{42,42,4},Straight,TEXT("442e2b"));
            Bit(TEXT("Cube"),Bar-Up*7.,{42,32,10},Straight,TEXT("4c5463"));
        }
        Bit(TEXT("Cube"),Bar,{19,10,4},Straight,TEXT("f66729"));
        auto* Strip=Bit(TEXT("Cube"),Bar+Up*1.6,{17,9,.9},Straight,TEXT("ffdf89"));
        if (auto* Mat=Cast<UMaterialInstanceDynamic>(Strip->GetMaterial(0)))
        {
            const float Flash=Beat>0?1.f-FMath::SmoothStep(0.f,.29f,float(Since)):0.f;
            Mat->SetVectorParameterValue(TEXT("Color"),FLinearColor(4+4*Flash,1.27+.9*Flash,.12));
        }
        const FVector Jaw=(P.Edge-P.Left).GetSafeNormal();
        const FVector Spread=FVector::CrossProduct(Jaw,Up).GetSafeNormal();
        const FVector Pin=P.Edge-Jaw*9;
        for (int32 I:{-1,1})
        {
            const auto Tip=P.Edge+Spread*(4.*I);
            Rod(P.Left-Jaw*10-Spread*(2.5*I),Pin,1.9,TEXT("402e2c"));
            Rod(Pin,Tip,1.7,TEXT("545265"));
            Rod(Tip,Tip+Jaw*5,2.1,TEXT("623637"));
        }
        Rod(Pin-Up*1.5,Pin+Up*1.5,3.5,TEXT("db9957"));
    }
    else if (Model(TEXT("IronOne")))
        Bit(TEXT("Cube"),P.Right,FVector(100),P.Tool,TEXT("bdcde0"),TEXT("IronOne"));
    else
    {
        Rod(P.Right-Across*10,P.Right+Across*10,4,TEXT("68341f"));
        Bit(TEXT("Cube"),P.Right+Across*45,{6,1.7,71},P.Tool,TEXT("b7c5cf"));
    }

    // Hot scale breaks loose in a single fan. On the wheel the stream is
    // continuous only while the edge is pressed down on the stone.
    for (int32 I=0;I<24;++I)
    {
        const double U=Anvil?Since*(1.88+.24*(I%4)):FMath::Frac(P.Cycle*1.06+.38*I);
        const double A=2.4*I;
        const double Power=Anvil?(Beat>=0 && U<=1.?1.-U:0.):P.Pressure*(1.-U);
        const FVector Speed=Anvil?FVector(54*FMath::Sin(A),48*FMath::Cos(A),44+16*(I%4)):
            FVector(20*FMath::Sin(A),53.+7*(I%4),18.+13.*FMath::Cos(A));
        const double Fall=Anvil?85.:48.;
        const auto At=P.Contact+U*Speed-Up*(Fall*U*U);
        const auto Rotation=FRotationMatrix::MakeFromZ(Speed-Up*(2.*Fall*U)).ToQuat();
        Bit(TEXT("Sphere"),At,FVector(1.12,1.12,4.6+(I%4))*Power,Rotation,
            I%3?TEXT("ffbb53"):TEXT("ff6728"),TEXT(""),I%3!=0);
    }
}

namespace
{
// The villagers use the same standard arm dimensions as the second rig.
FQuat OpenHand(int Side,FVector Fingers,FVector Normal)
{
    return Bearing(Fingers,Normal)*Bearing(FVector(Side*6,3.3,-17.5),
        FVector(-Side*.715,.68,-.16)).Inverse();
}

FVector Place(UPoseableMeshComponent& Body,int Side,FVector Local,FVector Goal,FQuat Hand,
    FVector Pole,double Weight=1.)
{
    const auto& Rig=Body.GetSkinnedAsset()->GetRefSkeleton();
    const auto& Bind=Rig.GetRefBonePose();
    auto& Animated=Body.BoneSpaceTransforms;
    const bool R=Side<0;
    const int32 A=Rig.FindBoneIndex(R?TEXT("UpperArmR"):TEXT("UpperArmL"));
    const int32 B=Rig.FindBoneIndex(R?TEXT("ForeArmR"):TEXT("ForeArmL"));
    const int32 C=Rig.FindBoneIndex(R?TEXT("HandR"):TEXT("HandL"));
    const int32 D=Rig.FindBoneIndex(R?TEXT("CuffR"):TEXT("CuffL"));
    if (A<=0 || B<=0 || C<=0 || !Animated.IsValidIndex(C) || Weight<=0.) return Goal;
    auto Ref=[&](int32 Joint) { return Bind[Joint]*Bind[0]; };
    const auto Wrist=Ref(C).GetLocation();
    const auto Current=Animated[C]*Bind[0];
    const auto Target=FMath::Lerp(Current.GetLocation(),Goal-Hand.RotateVector(Local-Wrist),Weight);
    Hand=FQuat::Slerp(Current.GetRotation()*Ref(C).GetRotation().Inverse(),Hand,Weight);
    const auto From=(Animated[A]*Bind[0]).GetLocation();
    const auto Bend=FMath::Lerp(((Animated[B]*Bind[0]).GetLocation()-From).GetSafeNormal(),Pole,Weight);
    FArm Arm;
    Arm.Fit(Ref(A).GetLocation(),Ref(B).GetLocation(),Wrist,From,Target,Hand,Bend);
    auto Seat=[&](int32 Joint,const FTransform& Motion)
    {
        if (Joint>0 && Animated.IsValidIndex(Joint)) Animated[Joint]=Ref(Joint)*Motion*Bind[0].Inverse();
    };
    Seat(A,Arm.Coat);
    Seat(B,Arm.Sleeve);
    Seat(D,Arm.Sleeve);
    Seat(C,Arm.Fist);
    Body.MarkRefreshTransformDirty();
    return Arm.Fist.TransformPosition(Local);
}
}

void Workshop::Crank(UPoseableMeshComponent& Body,double Time)
{
    const auto Target=Body.GetComponentTransform().InverseTransformPosition(Pin(Time));
    Place(Body,-1,{-47,3,88},Target+Up*3.,OpenHand(-1,{0,.44,-.9},{0,-1,-.4}),{-1,-.5,-.3});
    Place(Body,1,{47,3,88},{17,19,79},OpenHand(1,{-.4,.5,-.8},{-.3,-1,0}),{1,-.6,-.5});
}

void Workshop::Rest(UPoseableMeshComponent& Body,double T,double Weight)
{
    // One hand rides the breathing belly. Let the other hang beside the
    // blanket, with the wrist lower than the elbow and the palms apart.
    const double Breathe=.83*FMath::Sin(2.*UE_DOUBLE_PI*T/3.5);
    Place(Body,1,{47,3,88},{5,5,92.+Breathe},OpenHand(1,{-1,.3,-.23},{0,-.3,-1}),{1,.3,-1},Weight);
    Place(Body,-1,{-47,3,88},{-26,13,70.+.22*Breathe},OpenHand(-1,{.3,1,-.31},{1,0,-.7}),
        {-1,.1,-1},Weight);
}

FVector Workshop::Write(UPoseableMeshComponent& Body,FVector Tip,FVector Axis,const FTransform& Ledger)
{
    // The pressure hand and pen share one contact even on an older art
    // pack. The added morph closes only his fingers, after the lip pose.
    auto* Mesh=Cast<USkeletalMesh>(Body.GetSkinnedAsset());
    int32 Index=INDEX_NONE;
    auto* Shape=Mesh?Mesh->FindMorphTargetAndIndex(TEXT("PenGrip"),Index):nullptr;
    if (Shape && Body.MorphTargetWeights.IsValidIndex(Index))
    {
        Body.ActiveMorphTargets.Add(Shape,Index);
        Body.MorphTargetWeights[Index]=1.f;
    }
    const auto& World=Body.GetComponentTransform();
    const auto Page=Ledger.GetRelativeTransform(World);
    const FVector Palm=Page.TransformPosition({6.8,6.2,0});
    const auto Support=OpenHand(1,Page.TransformVectorNoScale({-.76,0,.65}),-Page.GetUnitAxis(EAxis::Y));
    Place(Body,1,{47.8,3.,86.},Palm,Support,{.65,-.37,-1.});

    const auto End=World.InverseTransformPosition(Tip);
    const auto UpPen=World.InverseTransformVectorNoScale(Axis);
    const FVector Centre(-46.06473,5.35704,87.41709);
    const FVector BindAxis(-.90281,.420667,.089294);
    const FVector Grip=Shape?Centre:FVector(-45.3,6.4,90.);
    const auto Fingers=Shape?Bearing(-UpPen,{.77,.66,-.55})*
        Bearing(BindAxis,Centre-FVector(-43.9,.1,97.1)).Inverse():
        OpenHand(-1,{.6,.52,-.7},{.84,-.4,.25});
    const FVector Want=End+UpPen*8.;
    const FVector Point=Place(Body,-1,Grip,Want,Fingers,{-.78,-.62,-1.});
#if !UE_BUILD_SHIPPING
    if (FParse::Param(FCommandLine::Get(),TEXT("WorkshopProof")))
        UE_LOG(LogTemp,Display,TEXT("WRITING grip=%d miss=%.3f"),int(Shape!=nullptr),(Point-Want).Size());
#endif
    return World.TransformPosition(Point-UpPen*8.);
}
