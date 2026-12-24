#include "StumpRoots.h"
#include "StumpMotion.h"
#include "Camp.h"
#include "CampScenery.h"
#include "Components/PointLightComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "GameFramework/PlayerController.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "StumpFall.h"

namespace
{
using StumpMotion::Ease;
using namespace OldStump;

const FVector Up=FVector::UpVector;

struct FRootArm
{
    FVector Shoulder,Elbow,Wrist,Tip;

    FVector Along(double T) const
    {
        const double U=1.-T;
        return Shoulder*(U*U*U)+Elbow*(3.*U*U*T)+Wrist*(3.*T*T*U)+Tip*(T*T*T);
    }

    void Blend(const FRootArm& Other,double Alpha)
    {
        Shoulder=FMath::Lerp(Shoulder,Other.Shoulder,Alpha);
        Elbow=FMath::Lerp(Elbow,Other.Elbow,Alpha);
        Wrist=FMath::Lerp(Wrist,Other.Wrist,Alpha);
        Tip=FMath::Lerp(Tip,Other.Tip,Alpha);
    }
};

struct FRootPose
{
    FTransform Trunk=FTransform::Identity;
    FRootArm Arms[2]{};
    double Spread=0;

    void Blend(const FRootPose& Other,double Alpha)
    {
        Trunk.BlendWith(Other.Trunk,float(Alpha));
        for (int I=0;I<2;++I) Arms[I].Blend(Other.Arms[I],Alpha);
        Spread=FMath::Lerp(Spread,Other.Spread,Alpha);
    }
};

// Keep the stump rooted even when the camper is high over the clearing.
// The striking limb follows its airborne target independently.
FRootPose Pose(const FThorn& T,const OldStump::Frame& F,const StumpMotion::Stroke& A,
    FVector Reach,double Parry,double Kick,double Bridge,double Carry)
{
    const double Now=F.Now,Age=Now-T.At;
    const FVector D=FRotator(0,F.Yaw,0).Vector(),Side=Up.Cross(D);
    const double Sway=FMath::Sin(Now*2.7);
    const double Step=F.Speed*FMath::Sin(F.Stride*.33);
    const double Wound=(1.-Ease(.02,.27,Now-T.Hurt))*(1.-FMath::Abs(Step)*.27);
    const double Sweep=T.Spin?A.Pass:0.;
    const double Brace=T.Spin?.29*A.Pull:A.Pull;
    const double Smash=T.Spin?.26*A.Drop:A.Drop;
    const double Sink=StumpMotion::Collapse(F.Finish),Bloom=StumpMotion::Bloom(F.Finish);
    const double Size=1.-Ease(.408,.752,F.Finish);
    // Non-uniform growth keeps the face well behind the melee line.
    const double Scale=.61+.39*F.Rise;
    const double Breath=T.Buried()?0.:1.4*Sway;
    const double Nod=Breath-15.*Bloom+38.*Sink-8.*Bridge-11.*Brace+10.*Smash+6.*A.Land-12.*Parry-
        5.2*Wound-5.*Kick-7.*F.Roar+4.5*F.Strain*FMath::Sin(5.*Age);
    const FRotator R(4.*Step-5.*Parry-7.*A.Pull+5.*A.Drop-6.*Sweep,
        F.Yaw-90.-24.*Sink+30.*Sweep+8.*Brace-5.*Smash+4.*Step,Nod);
    const FVector Shift(3.8*F.Strain*FMath::Sin(43.*Now),3.8*F.Strain*FMath::Sin(37.*Now+1.),
        -7.+28.*Bloom-177.*Sink+166.*Bridge-119.*(1.-F.Rise)+7.*FMath::Abs(Step)+F.Roar*13.-6.*A.Land);
    const FVector Base=F.Base-D*(76.+12.*Bridge+19.*Brace+(F.Blow==BladeRules::Heavy?18.:10.)*Kick+10.*Parry)+Shift;
    const FVector Stretch(3.47,3.26,5.67+.075*Breath-.23*Brace-.4*A.Land+.21*F.Roar);
    FRootPose P;
    P.Trunk=FTransform(R,Base,Stretch*(Scale*Size));
    P.Spread=Size*Ease(.06,.77,F.Rise);
    for (int I=0;I<2;++I)
    {
        const double Sign=I?1.:-1.;
        const FVector Across=Side*Sign;
        auto& Arm=P.Arms[I];
        auto At=[&](double X,double Y,double Z)
        {
            return Base+(D*X+Across*Y+Up*Z)*Size;
        };
        // The two roots drag on opposite strides, lifting one at a time.
        const double Lift=FMath::Max(0.,Step*Sign);
        const double Lag=F.Speed*FMath::Cos(.33*F.Stride)*Sign;
        const double Uncurl=F.Roar*54.+F.Strain*20.+142.*Bloom;
        Arm.Shoulder=P.Trunk.TransformPosition({-17.*Sign,3.,36.});
        Arm.Elbow=At(-39.+17.*Lag,216.,215.+Sway*8.+Uncurl);
        Arm.Wrist=At((I?24.:83.)+Lag*31.,201.+Sway*6.,52.+Lift*49.+Uncurl);
        Arm.Tip=At((I?65.:128.)+Lag*37.,172.+Sign*12.,9.+Lift*55.+F.Roar*117.+198.*Bloom);

        if (!I && T.Spin)
        {
            // Lift the other arm well clear before the lash arrives.
            const double LiftHand=Ease(0.,.77,A.Reach);
            Arm.Blend({Arm.Shoulder,At(-96.,167.,172.),
                At(-121.,177.,164.),At(-87.,133.,141.)},LiftHand);
        }
        if (!I && !T.Spin)
        {
            // A knotted fist hangs over one shoulder, then falls
            // toward the shield. A parry throws it out to the side.
            FRootArm Club{Arm.Shoulder,At(-70.,200.,332.),At(-17.,238.,425.),At(78.,158.,438.)};
            const double U=FMath::Clamp(A.Drop/FMath::Max(.001,A.Reach),0.,1.);
            const FVector End=F.Base+(Reach+Up*(4.-20.*A.Land))*Size;
            const FVector Bow=Up*(88.*U*(1.-U));
            Club.Elbow=FMath::Lerp(Club.Elbow,At(70.,210.,195.+.24*Reach.Z),U);
            Club.Wrist=FMath::Lerp(Club.Wrist,End+(Across*45.+Up*82.)*Size,U)+Bow;
            Club.Tip=FMath::Lerp(Club.Tip,End,U)+Bow;
            Club.Tip+=(Across*211.+Up*164.-D*82.)*(Parry*Size);
            Club.Wrist+=(Across*130.+Up*93.)*(Parry*Size);
            Arm.Blend(Club,A.Reach);
        }
        if (I && T.Spin)
        {
            // A low horizontal sweep. The elbow leads the end of
            // the lash. Its widest part crosses the target on the beat.
            const FVector Way=Reach.GetSafeNormal2D();
            // Retract on the far side without swinging back through the camper.
            const double Azimuth=159.*A.Pass/FMath::Max(.0001,A.Reach)+138.*Carry;
            const FVector Out=Way.RotateAngleAxis(Azimuth,Up);
            const FVector Bend=Way.RotateAngleAxis(Azimuth+25.,Up);
            const double Fan=FMath::Square(A.Pass);
            const double High=FMath::Lerp(Reach.Z,116.,Fan)+144.*Carry;
            const FVector End=F.Base+(Out*(247.+103.*Fan-105.*Carry)+Up*High)*Size;
            FRootArm Lash{Arm.Shoulder,At(-18.,171.,213.+35.*A.Pull),
                F.Base+(Bend*(213.+36.*Fan)+Up*(High+17.))*Size,End};
            Arm.Blend(Lash,A.Reach);
        }
        // Grow with the root ball during the two heaves.
        for (auto* Joint:{&Arm.Elbow,&Arm.Wrist,&Arm.Tip})
            *Joint=FMath::Lerp(Arm.Shoulder,*Joint,P.Spread);
    }
    return P;
}

// Parallel transport around each bend keeps the flutes in the bark
// continuous when an arm points straight up. Build the strip once.
void Root(FRootSurface& Bark,FRootSurface& Sap,const FRootArm& Arm,
    double Radius,double Bud,int Seed,FLinearColor Tint,double Hot,bool Main=false)
{
    const int Cuts=Main?18:8,Sides=Main?14:7;
    FVector Normal=Up;
    for (int I=0;I<=Cuts;++I)
    {
        const double T=I/double(Cuts);
        const FVector Axis=(Arm.Along(T+.012)-Arm.Along(T-.012)).GetSafeNormal(1.e-5,FVector::ForwardVector);
        Normal=(Normal-Axis*Normal.Dot(Axis)).GetSafeNormal();
        if (Normal.IsNearlyZero()) Normal=Axis.Cross(FVector::RightVector).GetSafeNormal(1.e-5,Up);
        const FVector Binormal=Axis.Cross(Normal);
        const double Coil=.17*FMath::Sin(14.*T+Seed)+T*.72;
        const double Twist=FMath::Sin(Seed+T*15.);
        const double Knob=Ease(.44,.76,T)*(1.-Ease(.77,1.,T));
        const double R=Radius*(1.-.64*T+Bud*Knob)*(1.-.982*Ease(.84,1.,T));
        const FVector P=Arm.Along(T)+(Normal*Twist+Binormal*FMath::Cos(12.*T+Seed))*(.12*R);
        const int Start=Bark.At;
        for (int J=0;J<Sides;++J)
        {
            const double A=J*(2.*UE_DOUBLE_PI/Sides)+Coil;
            const FVector N=Normal*FMath::Cos(A)+Binormal*FMath::Sin(A);
            const double Ridge=1.+.085*FMath::Cos(3.*A+Seed)+.072*FMath::Cos(7.*A)-.087*(J%2);
            // Mirror a continuous band of moss, bark and long grain
            // from the original sculpt. No seam down the inner elbow.
            const double U=.096+.099*FMath::Abs(J*2./Sides-1.);
            const double V=.314+.13*T+.009*FMath::Sin(A+Seed);
            Bark.Wood(P+N*(R*Ridge),N,U,V);
            if (I && !Bark.Ready)
            {
                const int A0=Start+J,A1=Start+(J+1)%Sides;
                Bark.Quad(A0-Sides,A0,A1,A1-Sides);
            }
        }
        // Thin veins travel along just the active limb.
        for (int J=0;J<(Main?4:2);++J)
        {
            double A=Coil+1.61*J+Seed+.14*FMath::Sin(18.*T+J);
            const FVector N=Normal*FMath::Cos(A)+Binormal*FMath::Sin(A);
            const FVector Edge=N.Cross(Axis)*(R*(Main?.096:.15));
            const int K=Sap.At,Prev=K-(Main?8:4);
            for (double S:{-1.,1.})
                Sap.Put(P+N*(R*1.12)+Edge*S,N,Tint,Hot*(.57+.39*FMath::Sin(8.*T+J)));
            if (I) Sap.Quad(Prev,K,K+1,Prev+1);
        }
    }
}

void Bough(FRootSurface& Bark,FRootSurface& Sap,const FRootArm& Arm,int I,
    double Scale,double Time,FLinearColor Tint,double Hot,FVector Base,const FStumpFall& Fall,
    FRootArm* Snapped)
{
    Root(Bark,Sap,Arm,(I?29.:36.)*Scale,I?.03:.56,I*7+1,Tint,Hot,true);
    const FVector Finger=(Arm.Tip-Arm.Wrist).GetSafeNormal(1.e-5,Up);
    const FVector Side=Finger.Cross(Up).GetSafeNormal(1.e-5,FVector::RightVector);
    const FVector Back=Side.Cross(Finger);
    for (int J=-1;J<=1;++J)
    {
        // Two forked claws and a central knot on the club. Long
        // rootlets stream back along the outside of the other limb.
        const double Length=I?49.:29.;
        const double Width=I?29.:42.;
        const FVector Off=(Side*(J*Width)+Back*(J?-8.:30.))*Scale;
        const FVector End=Arm.Tip+Off*.63+Finger*(Scale*(J?Length:Length*.78));
        FRootArm Twig{Arm.Along(.52),Arm.Along(.7)+Off,
            Arm.Tip+Off+Finger*(Length*.41*Scale)+Back*(17.*Scale),End};
        // The middle knot stays on the attacking hand. Its three
        // outer tines can split off, each with its own spin and bounce.
        const int Index=J<0?I:!I && J>0?2:3;
        double Strength=Scale;
        if (Index<Fall.Skin.Lost)
        {
            const auto& Split=Fall.Chip[Index];
            const double Age=FMath::Clamp(Time-Split.At,0.,1.32);
            Strength=1.-Ease(.58,1.32,Age);
            if (Strength>0.)
            {
                if (Time==Split.At) Snapped[Index]=Twig;
                Twig=Snapped[Index];
                const FVector Mid=Twig.Along(.54);
                const FVector Axis=(Mid-Base).GetSafeNormal2D(1.e-5,FVector::ForwardVector);
                const FVector Out=Axis.RotateAngleAxis(J*37.,Up);
                const FVector From=OnFloor(Mid,Out*226.+Up*(191.+Index*54.),Base.Z+9.,Age);
                const FQuat Spin=FQuat(Up,Age*6.9)*FQuat(Out,Age*J*5.85);
                for (auto* Point:{&Twig.Shoulder,&Twig.Elbow,&Twig.Wrist,&Twig.Tip})
                {
                    *Point=From+Spin.RotateVector(*Point-Mid)*Strength;
                    Point->Z=FMath::Max(Base.Z-2.,Point->Z);
                }
            }
            else Twig={Arm.Shoulder,Arm.Shoulder,Arm.Shoulder,Arm.Shoulder};
        }
        Root(Bark,Sap,Twig,Strength*(I?10.:15.),.14,J+5,Tint,Index<Fall.Skin.Lost?0.:Hot*.67);
    }

    // Clusters grow on the outside of the elbow. Flex the tips in
    // the breeze without sliding the attachment along the wood.
    for (int J=0;J<3;++J)
    {
        const FVector Here=Arm.Along(.22+J*.157);
        const FVector Dir=(Arm.Along(.36+J*.157)-Here).GetSafeNormal(1.e-6,Up);
        const FVector Out=Dir.Cross(FVector::ForwardVector).GetSafeNormal(1.e-5,FVector::RightVector);
        const FVector Across=Out.RotateAngleAxis(J*103.+I*31.,Dir);
        const FVector Start=Here+Up*16.*Scale;
        const FVector Tip=Start+(Across*31.+Up*40.+Dir*18.)*Scale;
        const FRootArm Twig{Here,Start,Tip-Dir*20.*Scale,Tip};
        Root(Bark,Sap,Twig,7.6*Scale,.0,8+I+J,Tint,0.);
        for (int K=0;K<7;++K)
        {
            const double Bend=FMath::Sin(5.*Time+K*4.+J*.7)*.19;
            const FVector Fan=FRotator(0,K*139.+I*25.+J*73.,0).Vector();
            const FVector LeafDir=(Fan+Up*(.84-.27*K+Bend)+Dir*.27).GetSafeNormal();
            Leaf(Bark,Twig.Along(.66+K*.052),LeafDir,Up.Cross(Fan),(28.+K*1.3)*Scale);
        }
    }
}

void Eyes(FRootSurface& Sap,const FTransform& Trunk,double Wake,double Hot,bool Red)
{
    const FVector X=Trunk.GetUnitAxis(EAxis::X),Z=Trunk.GetUnitAxis(EAxis::Z);
    const FLinearColor Amber(1,.38f,.034f),Rose(1,.055f,.012f);
    const FLinearColor Hue=FMath::Lerp(Amber,Rose,Red?float(Hot):0.f);
    for (const auto& Socket:{FVector(-13.1,28.74,42.46),FVector(8.63,30.94,44.)})
    {
        const FVector P=Trunk.TransformPosition(Socket);
        Spark(Sap,P,X*7.6,Z*5.1,Hue,Wake*(.17+.43*Hot));
        Spark(Sap,P,X*24.,Z*14.,Hue,Wake*(.042+.083*Hot));
    }
}

// A fifth of a second of the actual rendered weapon path. A held
// pose stops feeding the wake and the loose light carries on past it.
struct FBranchPath
{
    struct Sample
    {
        FVector Tip,Edge;
        double Time=-10.;
    };
    static constexpr int Capacity=48;
    Sample History[Capacity];
    int Next=0,Count=0,Hand=-1;

    void Clear() { Count=Next=0; }

    void Draw(FRootSurface& Light,const FRootArm& Arm,int I,FVector Side,double Now,
        double Beat,FLinearColor Tint,double Strength)
    {
        if (Hand!=I || (Count && Now-History[(Next+Capacity-1)%Capacity].Time>.18)) Clear();
        Hand=I;
        const FVector Edge=I?Up:(Side*.56+(Arm.Tip-Arm.Wrist).GetSafeNormal()).GetSafeNormal(1.e-5,Up);
        History[Next]={Arm.Tip,Edge,Now};
        Next=(Next+1)%Capacity;
        Count=FMath::Min(Capacity,Count+1);
        const auto Recent=[&](int K)->const Sample& {return History[(Next-1-K+Capacity)%Capacity];};
        const double Fade=Ease(-.316,-.128,Beat)*(1.-Ease(.038,.393,Beat))*Strength;
        const FLinearColor Ember=I?FLinearColor(1,.104f,.037f):FLinearColor(1,.54f,.071f);
        constexpr int Segments=20;
        int Pick=0;
        for (int J=0;J<=Segments;++J)
        {
            const double U=J/double(Segments),Time=Now-U*.216;
            while (Pick+1<Count && Recent(Pick+1).Time>Time) ++Pick;
            const auto& A=Recent(Pick);
            const auto& B=Recent(FMath::Min(Pick+1,Count-1));
            const double Mix=FMath::Clamp((A.Time-Time)/FMath::Max(.0001,A.Time-B.Time),0.,1.);
            const FVector P=FMath::Lerp(A.Tip,B.Tip,Mix);
            const FVector Rim=FMath::Lerp(A.Edge,B.Edge,Mix)*(I?43.:52.)*(1.-.88*U);
            const double Alpha=(1.-Ease(.03,1.,U))*Fade;
            const int K=Light.At;
            Light.Put(P-Rim,Up,Tint,0.);
            Light.Put(P+Rim*.2,Up,Tint,.167*Alpha);
            Light.Put(P+Rim*.66,Up,Ember,.48*Alpha);
            Light.Put(P+Rim*.71,Up,FLinearColor(1,.83f,.34f),.78*Alpha);
            Light.Put(P+Rim*.78,Up,Ember,.39*Alpha);
            Light.Put(P+Rim,Up,Tint,0.);
            if (J)
                for (int L=K;L<K+5;++L)
                    Light.Quad(L-12,L,L+1,L-11);
            // Three short filaments peel off the bright edge.
            for (int L=0;L<3;++L)
            {
                const FVector Drift=Up*(U*U*(54.+31.*L));
                const FVector Q=P+Drift+Rim*(1.09-.64*L+.18*FMath::Sin(U*6.+L));
                const int F=Light.At;
                Light.Put(Q-Rim*.026,Up,Ember,Alpha*.37);
                Light.Put(Q+Rim*.026,Up,Tint,Alpha*.33);
                if (J) Light.Quad(F-12,F,F+1,F-11);
            }
        }
    }
};
}

struct FStumpRoots
{
    OldStump::FRootSurface Bark,Sap;
    OldStump::FStumpFall Fall;
    FRootArm Snapped[3]{};
    FRootPose Previous,Caught;
    FBranchPath Path;
    FVector Reach=FVector::ZeroVector;
    double Struck=-10.,SwingAt=-10.,DuckAt=-10.,AlignAt=-10.,RunYaw=0.;
    bool Seen=false,Swung=false,Landed=false;
};

void OldStump::Hide(TSharedPtr<FStumpRoots>& Rig)
{
    if (!Rig) return;
    Rig->Bark.Hide();
    Rig->Sap.Hide();
    Rig->Path.Clear();
    Rig->Fall.Hide();
    Rig->Seen=false;
    Rig->DuckAt=-10.;
    Rig->Swung=Rig->Landed=true;
}

FVector OldStump::Draw(TSharedPtr<FStumpRoots>& Rig,ACampState& State,const FThorn& T,
    UStaticMeshComponent& Model,UPointLightComponent& Lamp,const Frame& F)
{
    using namespace BladeRules;
#if !UE_BUILD_SHIPPING
    const double DrawStart=FPlatformTime::Seconds();
#endif
    if (!Rig) Rig=MakeShared<FStumpRoots>();
    auto& Tree=*Rig;
    const double Now=F.Now,Time=FMath::Max(0.,Now-T.At);
    const FVector Way=FRotator(0,F.Yaw,0).Vector(),Side=Up.Cross(Way);
    const bool Answer=T.Phase==Stunned;
    const bool Striking=T.Phase==Tell || T.Phase==Attack || T.Phase==Hop;
    const auto& Move=T.Strike();
    const double Beat=Striking?Time-Move.Contact():Answer?Time:10.;
    const double Parried=Answer?Ease(0.,.142,Time)*(1.-Ease(.16,.47,Time)):0.;
    const auto A=StumpMotion::Swing(T.Spin,Beat+Move.Contact());
    const double Since=Now-F.Struck;
    const double Kick=Ease(F.Pause,F.Pause+.074,Since)*(1.-Ease(F.Pause+.074,F.Pause+.264,Since));
    const double Hurt=1.-Ease(.017,.204,Now-T.Hurt);
    const bool Active=T.Life && (Striking || Answer);
    const int Main=T.Spin?1:0;
    if (!Tree.Seen || (Striking && Tree.SwingAt!=T.At))
    {
        Tree.Reach=Way*(Main?231.:159.)+Up*(Main?74.:103.);
        Tree.SwingAt=T.At;
        // No attack sound on late join.
        Tree.Swung=Beat>-.08;
        Tree.Landed=Beat>.064;
    }
    if (Striking && T.Target && Beat<.018)
    {
        for (TActorIterator<ACamper> It(State.GetWorld());It;++It)
        {
            if (It->Slot!=T.Target || !It->bInWood) continue;
            const FVector To=It->GetActorLocation()-F.Base;
            // Reach at the scheduled beat, including a camper who
            // started a launch after the warning. Keep the roll lane low.
            const double At=T.At+Move.Contact()-It->Blade.Start;
            const double High=FMath::Clamp(Elevation(It->Blade.Action,At,It->Blade.LinkedFrom)*.84,0.,274.);
            if (It->Blade.Action==Dodge && Now-Tree.DuckAt>.75)
            {
                const FVector Run=FRotator(0,It->Blade.Facing,0).Vector();
                const double Ahead=-To.Dot(Run);
                if (Ahead>10. && Ahead<300. && FMath::Abs(To.Dot(Up.Cross(Run)))<105.)
                {
                    Tree.DuckAt=It->Blade.Start;
                // The host holds the old bearing through recovery.
                // Hand the gaze back once it has picked a new one.
                Tree.AlignAt=FMath::Max(Now+.65,T.At+Move.Length()+.058);
                    Tree.RunYaw=Run.Rotation().Yaw;
                }
            }
            const bool Passing=Now-Tree.DuckAt<.72;
            const FVector Axis=Passing?Way:To.GetSafeNormal2D(1.e-5,Way);
            const double Shield=It->Blade.Action==Guard?Ease(0.,.10,Now-It->Blade.Start):0.;
            const double Span=Main?231.:FMath::Clamp(To.Size2D()-38.-38.*Shield,72.,165.);
            Tree.Reach=Axis*Span+Up*((Main?65.:104.+24.*Shield)+High);
            break;
        }
    }
    if (Active && !Tree.Swung && Beat>=-.207)
    {
        Tree.Swung=true;
        if (Beat<-.06) CampScenery::Play(State,TEXT("BladeWind"),F.Base+Up*125.,.74f,Main?.54f:.68f);
    }
    if (Active && !Tree.Landed && Beat>=0.)
    {
        Tree.Landed=true;
        if (Beat<.099 && !Answer)
            CampScenery::Play(State,Main?TEXT("LeafScatter"):TEXT("BoughCrack"),F.Base+Tree.Reach,.82f,Main?.64f:.69f);
    }
    // As the camper rolls underneath, the two back roots brace
    // the trunk. The striking hand still sweeps at ground level.
    const double Under=Now-Tree.DuckAt;
    const double Bridge=T.Life?Ease(0.,.136,Under)*(1.-Ease(.438,.806,Under)):0.;
    auto Turning=F;
    // Carry the sweep right around on the planted root. By the time
    // the camper comes out the other side, the face is there to meet it.
    if (T.Life && Under>=0. && Now<Tree.AlignAt+.24)
    {
        const double Follow=Tree.RunYaw+180.*(1.-Ease(.128,.57,Under));
        const double Blend=Ease(.04,.182,Under)*(1.-Ease(Tree.AlignAt,Tree.AlignAt+.24,Now));
        Turning.Yaw+=FMath::UnwindDegrees(Follow-F.Yaw)*Blend;
    }
    // Finish high over the far shoulder. Leave the camper a clean
    // line to answer as soon as their boots touch down.
    const double Carry=Under<1.4 && Striking?Ease(.12,.394,Beat):0.;
    FRootPose P=Pose(T,Turning,A,Tree.Reach,Parried,Kick,Bridge,Carry);
    if (Tree.Seen && Tree.Struck!=F.Struck)
    {
        Tree.Caught=Tree.Previous;
        Tree.Struck=F.Struck;
    }
    if (Tree.Seen && Since>=0. && F.Pause>0. && Since<F.Pause+.092)
        P.Blend(Tree.Caught,1.-Ease(F.Pause,F.Pause+.092,Since));
    Tree.Previous=P;
    Tree.Seen=true;
    const auto& Body=P.Trunk;
    Model.SetWorldTransform(Body);
    Tree.Fall.Observe(State,T,Body,Now,F.Finish);
    Tree.Fall.Shower(State,F.Base-Way*72.,Model.GetMaterial(0),F.Finish);
    const double Bloom=StumpMotion::Bloom(F.Finish);
    const FVector Face=Body.TransformPosition({0.,32.,39.});
    const FLinearColor Gold(1,.43f,.024f),Red(1,.026f,.007f);
    const auto Tint=Main?Red:Gold;
    const double Hot=Active && !Answer?FMath::Clamp(A.Glow+.17*A.Land,0.,1.):0.;
    const double Wake=Ease(.28,.94,F.Rise)*(1.-Ease(.0,.77,F.Finish));
    const FLinearColor Sunlight(1.,.72f,.41f);
    Lamp.SetWorldLocation(Face+Way*125.+Up*35.-Side*38.);
    if (Lamp.AttenuationRadius!=431.f) Lamp.SetAttenuationRadius(431.f);
    Lamp.SetLightColor(FMath::Lerp(FMath::Lerp(Sunlight,Tint,float(.72*Hot)),Gold,float(Bloom)));
    Lamp.SetIntensity(float(Wake*(2880.+F.Roar*2500.+Hot*3820.+Hurt*1150.+Bloom*6320.)));
    if (auto* Mat=Cast<UMaterialInstanceDynamic>(Model.GetMaterial(0)))
    {
        const auto Rim=Gold*float(.57*Bloom)+Tint*float(Hot*.39)+FLinearColor(.74f,1.f,1.5f)*float(.45*Hurt+.19*Parried)+
            FLinearColor(.55f,.81f,.24f)*float(.052*Wake+.15*F.Roar);
        Mat->SetVectorParameterValue(TEXT("Edge"),Rim);
    }
    auto& Bark=Tree.Bark;
    auto& Sap=Tree.Sap;
    if (P.Spread>.001 && Model.GetMaterial(0) && Bark.Begin(State,F.Base,Model.GetMaterial(0)) && Sap.Begin(State,F.Base))
    {
        for (int I=0;I<2;++I)
        {
            Bough(Bark,Sap,P.Arms[I],I,1.16*P.Spread,Now,Tint,Hot*(I==Main?.68:.06),
                F.Base,Tree.Fall,Tree.Snapped);
            const double Sign=I?1.:-1.;
            const FVector Hip=Body.TransformPosition({-14.*Sign,-16.,34.});
            auto Brace=[&](double Back,double Wide,double High)
            {
                const FVector Across=FRotator(0,Turning.Yaw,0).Vector();
                const FVector Joint=F.Base-Across*Back+Up.Cross(Across)*(Wide*Sign)+Up*High;
                return FMath::Lerp(Hip,Joint,P.Spread);
            };
            const FRootArm Leg{Hip,Brace(146.,108.,155.+Bridge*137.),
                Brace(96.,113.,12.),Brace(167.,123.,-4.)};
            Root(Bark,Sap,Leg,42.*P.Spread,.21,17+I,Tint,.09*Hot);
        }
        Tree.Fall.Draw(Bark,Sap,Body,F.Base,P.Spread,Now);
        Eyes(Sap,Body,Wake,Hot,T.Spin);
        Tree.Path.Draw(Sap,P.Arms[Main],Main,Side,Now,Beat,Tint,Active && !Answer?1.:0.);
        Bark.End();
        Sap.End();
    }
    else
    {
        Bark.Hide();
        Sap.Hide();
        Tree.Path.Clear();
    }
    const FVector Top=Body.TransformPosition({0.,0.,80.});
    const FVector Crown=Top+Up*35.;
#if !UE_BUILD_SHIPPING
    if (FParse::Param(FCommandLine::Get(),TEXT("SwordTrace")))
    {
        UE_LOG(LogTemp,Display,TEXT("STUMP_COST %.4f %d %d %.4f %.4f"),
            (FPlatformTime::Seconds()-DrawStart)*1000.,Tree.Fall.Skin.Lost,
            F.Finish>0.?Tree.Fall.Dust.At+Tree.Fall.Sun.At:0,F.Finish,Body.GetScale3D().Z);
        // Project the shoulder line, crown and feet independently.
        // A health label can stay on screen and still hide a clipped arm.
        auto* PC=State.GetWorld()->GetFirstPlayerController();
        int W=0,H=0;
        if (PC) PC->GetViewportSize(W,H);
        if (W>0 && H>0)
        {
            FString Bounds;
            auto Mark=[&](FVector Point)
            {
                FVector2D Pixel;
                const bool Seen=PC->ProjectWorldLocationToScreen(Point,Pixel,true);
                Bounds+=FString::Printf(TEXT(" %.4f %.4f"),Seen?Pixel.X/W:-1.,Seen?Pixel.Y/H:-1.);
            };
            for (FVector Point:{Crown,Face,Body.GetLocation(),P.Arms[0].Tip,P.Arms[1].Tip,
                Body.TransformPosition({-35.,0.,52.}),Body.TransformPosition({35.,0.,52.})}) Mark(Point);
            const auto Edge=P.Arms[Main].Tip-F.Base;
            const auto Goal=Tree.Reach.GetSafeNormal2D();
            UE_LOG(LogTemp,Display,TEXT("STUMP_POSE %.4f %d %d %d %.4f %.1f %.1f %.1f %.1f %.1f %d%s"),
                Now,T.Phase,T.Life,int(T.Spin),Beat,Edge.Dot(Goal),Edge.Dot(Up.Cross(Goal)),Edge.Z,
                Tree.Reach.Size2D(),Tree.Reach.Z,Bark.At+Sap.At,*Bounds);
        }
    }
#endif
    return Crown;
}
