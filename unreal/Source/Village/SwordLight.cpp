#include "Camp.h"
#include "CampRules.h"
#include "CampScenery.h"
#include "SwordFeedback.h"
#include "Camera/PlayerCameraManager.h"
#include "Components/SkeletalMeshComponent.h"
#include "Components/PoseableMeshComponent.h"
#include "Components/PointLightComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "GameFramework/PlayerController.h"
#include "Materials/MaterialInterface.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "ProceduralMeshComponent.h"

// Transient world-space geometry. Nothing in this file can hit another actor,
// change the server clock or place a marker in a save.
namespace
{
using namespace BladeRules;
constexpr int Columns=37,Rows=11,Capacity=192;

struct FLitStrip
{
    TWeakObjectPtr<UProceduralMeshComponent> Component;
    TArray<FVector> Positions;
    TArray<FColor> Colors;
    bool Checked=false;
    bool Create(AActor& Owner,FVector Center,int N)
    {
        if (Checked) return Component.IsValid();
        Checked=true;
        auto* Silk=CampScenery::Shader(TEXT("M_SwordWake"));
        if (!Silk) return false;
        auto* Model=NewObject<UProceduralMeshComponent>(&Owner);
        Model->SetCanEverAffectNavigation(false);
        Model->SetCollisionEnabled(ECollisionEnabled::NoCollision);
        Model->SetGenerateOverlapEvents(false);
        Model->SetCastShadow(false);
        Model->SetWorldLocation(Center);
        Model->SetTranslucentSortPriority(4);
        Model->SetMaterial(0,Silk);
        Model->RegisterComponent();
        Component=Model;
        Positions.SetNumZeroed(N);
        Colors.SetNumZeroed(N);
        return true;
    }
    void Begin(const TArray<int32>& Faces)
    {
        Component->CreateMeshSection(0,Positions,Faces,{},{},Colors,{},false);
    }
    void Put(int I,FVector P,FLinearColor Tint,double Opacity)
    {
        Positions[I]=P-Component->GetComponentLocation();
        Tint.A=float(FMath::Clamp(Opacity,0.,1.));
        Colors[I]=Tint.ToFColor(false);
    }
    void Push()
    {
        Component->UpdateMeshSection(0,Positions,{},{},Colors,{});
        Component->SetVisibility(true);
    }
    void Hide()
    {
        if (Component.IsValid() && Component->IsVisible()) Component->SetVisibility(false);
    }
};

struct FEdgeSample
{
    double At=0;
    FVector Center=FVector::ZeroVector, Direction=FVector::ZAxisVector;
    double Power=0;
    FLinearColor Color=FLinearColor::White;
};

struct FShard
{
    double Birth=-10,Life=0,Size=1;
    FVector Start=FVector::ZeroVector,Velocity=FVector::ZeroVector;
    FLinearColor Hue=FLinearColor::White;
    uint8 Wisp=0;
};

FLinearColor Tone(int Action)
{
    switch (Action)
    {
    case Light4: case Heavy: case Riposte: return {1,.54f,.14f};
    case Leap: case ReturnCut: return {.12f,.94f,.82f};
    case Thrust: case Dash: return {.65f,.81f,1};
    default: return {.34f,.79f,.88f};
    }
}

void Quad(TArray<int32>& Faces,int A,int B,int C,int D)
{
    Faces.Append({A,B,C,A,C,D});
}
}

// A short-lived skinned impression records the actual outfit, pose and
// position at takeoff. It cannot tick animation, block movement or cast.
struct FImpression
{
    TWeakObjectPtr<UPoseableMeshComponent> Skin;
    TWeakObjectPtr<USkeletalMeshComponent> Clothes;
    TWeakObjectPtr<UMaterialInstanceDynamic> Tint;
    double Birth=-10;
    void Take(ACamper& Player,double Now)
    {
        auto* Model=Player.GetMesh();
        if (!Model || !Model->GetSkinnedAsset()) return;
        if (!Skin.IsValid())
        {
            auto* Coat=CampScenery::Shader(TEXT("M_SwordEcho"));
            if (!Coat) return;
            auto* Ghost=NewObject<UPoseableMeshComponent>(&Player);
            Ghost->SetCanEverAffectNavigation(false);
            Ghost->SetCollisionEnabled(ECollisionEnabled::NoCollision);
            Ghost->SetGenerateOverlapEvents(false);
            Ghost->SetCastShadow(false);
            Ghost->SetVisibility(false);
            Ghost->SetTranslucentSortPriority(1);
            Ghost->RegisterComponent();
            Ghost->SetComponentTickEnabled(false);
            Skin=Ghost;
            Tint=UMaterialInstanceDynamic::Create(Coat,Ghost);
        }
        if (!Tint.IsValid()) return;
        if (Skin->GetSkinnedAsset()!=Model->GetSkinnedAsset())
        {
            Skin->SetSkinnedAssetAndUpdate(Model->GetSkinnedAsset());
            for (int32 I=0;I<Skin->GetNumMaterials();++I) Skin->SetMaterial(I,Tint.Get());
        }
        // Some outfits have separate articulated trousers using a leader
        // pose. Follow the captured bones, never the live character.
        USkeletalMeshComponent* Lower=nullptr;
        for (USceneComponent* Child:Model->GetAttachChildren())
            if (auto* Part=Cast<USkeletalMeshComponent>(Child);
                Part && Part->IsVisible() && Part->GetSkinnedAsset() && Part->GetBaseComponent()==Model)
                Lower=Part;
        if (Lower && !Clothes.IsValid())
        {
            auto* Garment=NewObject<USkeletalMeshComponent>(&Player);
            Garment->SetCanEverAffectNavigation(false);
            Garment->SetCollisionEnabled(ECollisionEnabled::NoCollision);
            Garment->SetGenerateOverlapEvents(false);
            Garment->SetCastShadow(false);
            Garment->SetVisibility(false);
            Garment->SetupAttachment(Skin.Get());
            Garment->RegisterComponent();
            Garment->SetComponentTickEnabled(false);
            Clothes=Garment;
        }
        if (Clothes.IsValid() && Clothes->GetSkinnedAsset()!=(Lower?Lower->GetSkinnedAsset():nullptr))
        {
            Clothes->SetLeaderPoseComponent(nullptr);
            Clothes->SetSkinnedAssetAndUpdate(Lower?Lower->GetSkinnedAsset():nullptr);
            for (int32 I=0;I<Clothes->GetNumMaterials();++I) Clothes->SetMaterial(I,Tint.Get());
            if (Lower) Clothes->SetLeaderPoseComponent(Skin.Get(),true);
        }
        Skin->SetWorldTransform(Model->GetComponentTransform());
        Skin->CopyPoseFromSkeletalComponent(Model);
        Skin->RefreshBoneTransforms(nullptr);
        Skin->MarkRenderDynamicDataDirty();
        Birth=Now;
    }
    void Fade(double Now,double Alpha)
    {
        if (!Skin.IsValid() || !Tint.IsValid()) return;
        const double Age=Now-Birth;
        const double W=Alpha*FMath::SmoothStep(.014,.048,Age)*(1.-FMath::SmoothStep(.05,.167,Age));
        if (W<.001)
        {
            if (Skin->IsVisible()) Skin->SetVisibility(false,true);
            return;
        }
        Tint->SetVectorParameterValue(TEXT("Afterglow"),FLinearColor(.095f,.75f,.89f)*float(.38*W));
        Skin->SetVisibility(true,true);
    }
    void Hide()
    {
        Birth=-10;
        if (Skin.IsValid()) Skin->SetVisibility(false,true);
    }
};

struct FBladeWake
{
    FLitStrip Mesh;
    FLitStrip Bevel;
    FImpression Poses[3];
    double Stamp=-1;
    int Write=0;
    TArray<FEdgeSample,TInlineAllocator<26>> History;
    int LastMove=0;
    double LastStart=-1,SeenAt=-1;
    int Cues=0;

    // The tip can be travelling sideways or down even with a fixed aim.
    // A remote proxy still winding up must not supply a stale direction.
    FVector CutDirection(int Style,double Now,FVector Fallback) const
    {
        if (Style!=LastMove || History.Num()<2) return Fallback;
        const auto& A=History.Last(1);
        const auto& B=History.Last();
        if (A.At<SeenAt || Now<B.At || Now-B.At>.072 || B.At-A.At>.055)
            return Fallback;
        const FVector Step=B.Center-A.Center+(B.Direction-A.Direction)*76.;
        return Step.GetSafeNormal(4.,Fallback);
    }

    // Follow the four bevels of IronOne from just past its crossguard
    // to its point. The light travels outwards without flashing the grip.
    void Glint(ACamper& Player,const FTransform& Sword,FLinearColor Hue,double Power,double Age)
    {
        constexpr int Steps=19,Width=5,Count=4*Width*Steps;
        if (Power<.012) { Bevel.Hide(); return; }
        if (!Bevel.Create(Player,Sword.GetLocation(),Count)) return;
        const double Peak=FMath::Clamp(.58+Age*5.7,-.15,1.29);
        for (int I=0;I<Steps;++I)
        {
            const double U=double(I)/(Steps-1);
            const double Z=15.+U*66.45;
            const double Taper=1.-FMath::Pow(FMath::Max(0.,(Z-68.)/13.45),1.42);
            const double W=(2.94-.62*U)*Taper;
            const double H=(1.21-.22*U)*Taper;
            const double Shine=1.-FMath::SmoothStep(.025,.24,FMath::Abs(Peak-U));
            const double Gain=Power*FMath::SmoothStep(0.,.11,U)*(.51+.49*Shine);
            for (int Face=0;Face<4;++Face)
            {
                const double X=(Face&1)?-W:W,Y=(Face&2)?-H:H;
                constexpr double Across[]={0.,.63,.91,1.06,1.86};
                constexpr double Depth[]={1.,.85,.55,.22,0.};
                constexpr double Alpha[]={.035,.11,.69,.49,0.};
                for (int J=0;J<Width;++J)
                {
                    const auto P=Sword.TransformPosition({X*Across[J],Y*Depth[J],Z});
                    const auto Color=FMath::Lerp(Hue,FLinearColor::White,J==2?.91f:.18f);
                    Bevel.Put((Face*Steps+I)*Width+J,P,Color,Gain*Alpha[J]);
                }
            }
        }
        if (!Bevel.Component->GetNumSections())
        {
            TArray<int32> Faces;
            for (int Face=0;Face<4;++Face)
                for (int I=1;I<Steps;++I)
                    for (int J=1;J<Width;++J)
                    {
                        const int K=(Face*Steps+I)*Width+J;
                        Quad(Faces,K-Width-1,K-1,K,K-Width);
                    }
            Bevel.Begin(Faces);
        }
        Bevel.Push();
    }

    void Sweep(ACamper& Player,const FBladePose& Frame,const FTransform& Sword,double Now)
    {
        const bool Swinging=Swing(Frame.Move);
        const bool SweepNow=Swinging || Frame.Move==Guard;
        const auto& Move=Moves[Frame.Move];
        const auto Origin=Sword.GetLocation();
        if (LastMove!=Frame.Move || Frame.Start!=LastStart)
        {
            Cues=0;
            LastMove=Frame.Move;
            SeenAt=Now;
            if (Frame.Move==Guard || Frame.Move==Dodge || (History.Num() && Now-History.Last().At>.038))
                History.Reset();
            if (Frame.Move==Guard || Frame.Move==Dodge)
            {
                Stamp=-1.;
                for (auto& P:Poses) P.Hide();
            }
        }
        LastStart=Frame.Start;
        const bool Fast=(Frame.Move==Leap && Frame.Time>.172 && Frame.Time<.83) ||
            (Frame.Move==Dash && Frame.Time<.16);
        // A single impression of the pivot leaves the attacking arm clear.
        const bool Pivot=Frame.Move==ReturnCut && Frame.Time>=.047 && Frame.Time<.132;
        const bool Tuck=Frame.Move==Dodge && Frame.Time>=.105 && Frame.Time<.31;
        const bool Local=Player.IsLocallyControlled();
        if ((Fast || Pivot || (Tuck && Local)) && Now-Stamp>=(Pivot || Tuck?.119:.052))
        {
            Poses[Write].Take(Player,Now);
            Write=(Write+1)%3;
            Stamp=Now;
        }
        const double Separation=FMath::Clamp(double(Frame.Travel)/310.,.0,1.);
        const double Echo=Frame.Move==Dodge || Frame.Move==ReturnCut?.34:Frame.Move==Leap?.43:.92;
        for (auto& P:Poses) P.Fade(Now,Echo*(.46+.54*Separation)*(Local?1.:.52));
        double Power=0,GlintAge=0;
        // The small sounds are movement cues. Keep the ringing metal and
        // bright sparks exclusive to a confirmed shield or dodge contact.
        if (Frame.Move==Guard || Frame.Move==Dodge)
        {
            const bool Rolling=Frame.Move==Dodge;
            const auto Cue=[&](int Bit,double At,const TCHAR* Sound,float Gain,float Pitch)
            {
                if (Cues&Bit || Frame.Time<At) return;
                Cues|=Bit;
                if (Frame.Time<At+.115)
                    CampScenery::Play(Player,Sound,Player.GetActorLocation(),Gain,Pitch);
            };
            Cue(1,0.,TEXT("CrossWind"),Rolling?.24f:.13f,Rolling?.72f:1.18f);
            Cue(2,Rolling?.17:.105,TEXT("SolePlant"),Rolling?.36f:.23f,Rolling?.66f:1.07f);
            if (Rolling) Cue(4,.417,TEXT("SolePlant"),.46f,.93f);
        }
        if (Swinging)
        {
            for (int N=0;N<3 && Move.Contact(N)>0;++N)
            {
                if (Frame.Move==Riposte && N==0) continue; // Shield boss first.
                const double Age=Frame.Time-Move.Contact(N);
                const bool Wide=Frame.Move==Heavy || Frame.Move==Leap || Frame.Move==Light4;
                const double Before=Wide?.163:.103;
                const double Tail=Frame.Move==Leap?.147:Wide?.213:Frame.Move==Riposte?.115:.144;
                const double Flash=FMath::SmoothStep(-Before,-.018,Age)*(1.-FMath::SmoothStep(.024,Tail,Age));
                if (Flash>Power) { Power=Flash; GlintAge=Age; }
                if (!(Cues&(1<<N)) && Age>=-Before)
                {
                    Cues|=1<<N;
                    if (Age>.05) continue;
                    const TCHAR* S=Wide?TEXT("FalconDive"):Frame.Move==Light2 || Frame.Move==ReturnCut?TEXT("CrossWind"):TEXT("SilkCut");
                    CampScenery::Play(Player,S,Origin,Wide?.79f:.65f,1.f+(Frame.Move%3)*.048f);
                }
            }
            const double Landing=Frame.Move==Leap?.924:Frame.Move==Heavy?.42:Frame.Move==Light4?.32:Move.First;
            if (Frame.Move==Leap && !(Cues&16) && Frame.Time>=.167)
            {
                Cues|=16;
                if (auto* Stage=Player.GetWorld()->GetGameState<ACampState>())
                    Stage->GroundWake(Player.GetActorLocation(),Player.GetActorForwardVector(),Now,false);
            }
            if (!(Cues&8) && Frame.Time>=Landing)
            {
                Cues|=8;
                if (Frame.Move==Leap && Frame.Time<1.02)
                    if (auto* Stage=Player.GetWorld()->GetGameState<ACampState>())
                        Stage->GroundWake(Player.GetActorLocation(),Player.GetActorForwardVector(),Now,false);
                CampScenery::Play(Player,TEXT("SolePlant"),Player.GetActorLocation(),
                    Frame.Move==Heavy || Frame.Move==Leap?.69f:.28f,Frame.Move==Leap?.78f:1.13f);
            }
        }
        Glint(Player,Sword,Tone(Frame.Move),Power*(Local?1.:.72),GlintAge);
        if (History.Num() && (Now<History.Last().At || Now-History.Last().At>.16 ||
            FVector::DistSquared(Origin,History.Last().Center)>FMath::Square(190.))) History.Reset();
        const double Span=Frame.Move==Leap?.101:Frame.Move==Heavy?.151:.123;
        while (History.Num()>2 && History[1].At<Now-Span) History.RemoveAt(0,1,EAllowShrinking::No);
        if (History.Num() && History.Last().At==Now) return;
        if (SweepNow && Power>0.)
            History.Add({Now,Origin,Sword.GetUnitAxis(EAxis::Z),Power,Tone(Frame.Move)});
        if (History.IsEmpty() || Now-History.Last().At>=Span)
        {
            History.Reset();
            Mesh.Hide();
            return;
        }
        if (History.Num()<2 || !Mesh.Create(Player,Origin,Rows*Columns)) return;
        const double First=FMath::Max(History[0].At,Now-Span);
        const double Last=History.Last().At;
        // Sample in seconds so the wake keeps the same length at 30, 60 and 120 Hz.
        // From directly behind, the descending wake is almost edge-on.
        // Give only the older light some breadth, leaving the live edge and
        // the entire path of the tip exactly on the sword.
        FVector Feather=FVector::ZeroVector;
        if (Local && Frame.Move==Heavy)
            if (const auto* PC=Player.GetWorld()->GetFirstPlayerController(); PC && PC->PlayerCameraManager)
            {
                const auto Sight=(Player.GetActorLocation()-PC->PlayerCameraManager->GetCameraLocation()).GetSafeNormal2D();
                const double Face=Sight.Dot(Player.GetActorForwardVector());
                Feather=Player.GetActorRightVector()*(23.0*FMath::SmoothStep(.88,.997,Face));
            }
        int B=1;
        for (int X=0;X<Columns;++X)
        {
            const double T=FMath::Lerp(First,Last,double(X)/(Columns-1));
            while (B<History.Num()-1 && History[B].At<T) ++B;
            const auto& P=History[B-1];
            const auto& Q=History[B];
            const double Mix=FMath::Clamp((T-P.At)/(Q.At-P.At),0.,1.);
            // Curve the hand path as well as the blade direction to keep
            // low frame rates from drawing straight chords through the body.
            const auto& A=History[FMath::Max(0,B-2)];
            const auto& Ahead=History[FMath::Min(History.Num()-1,B+1)];
            const double Delta=Q.At-P.At;
            const auto Hand=FMath::CubicInterp(P.Center,(Q.Center-A.Center)*(Delta/(Q.At-A.At)),
                Q.Center,(Ahead.Center-P.Center)*(Delta/(Ahead.At-P.At)),Mix);
            const auto Rotation=FQuat::FindBetweenNormals(P.Direction,Q.Direction);
            const auto Axis=FQuat::Slerp(FQuat::Identity,Rotation,Mix).RotateVector(P.Direction);
            const double Life=1.-FMath::SmoothStep(.0,Span,Now-T);
            const double Fade=Life*FMath::Lerp(P.Power,Q.Power,Mix)*FMath::SmoothStep(0.,.028,T-First)*(Local?1.:.62);
            const auto Tint=FMath::Lerp(P.Color,Q.Color,float(Mix));
            // Taper the tail to the blade's point. A narrow glint stays on
            // the steel while a softer, split thread follows the bevel.
            const double Breadth=(.12+.88*Life*Life)*(.54+.46*FMath::SmoothStep(0.,.032,Last-T));
            const auto Spread=Feather*(Breadth*FMath::SmoothStep(0.,.031,Last-T));
            constexpr double Along[]={.166,.36,.56,.638,.668,.785,.836,.893,.961,.987,1.};
            constexpr double Value[]={0.,.014,.036,.013,.126,.034,.107,.038,.18,.77,0.};
            for (int Y=0;Y<Rows;++Y)
            {
                const double D=81.45*(1.-(1.-Along[Y])*Breadth);
                const auto Color=FMath::Lerp(Tint,FLinearColor::White,Y==9?.64f:Y==6?.21f:.0f);
                Mesh.Put(X*Rows+Y,Hand+Axis*D+Spread*(1.-Along[Y]),Color,Fade*Value[Y]);
            }
        }
        if (!Mesh.Component->GetNumSections())
        {
            TArray<int32> Indices;
            for (int X=1;X<Columns;++X)
                for (int Y=1;Y<Rows;++Y)
                {
                    const int I=X*Rows+Y;
                    Quad(Indices,I-Rows-1,I-1,I,I-Rows);
                }
            Mesh.Begin(Indices);
        }
        Mesh.Push();
    }
};

void ACamper::UpdateWake(const FBladePose& Frame)
{
#if !UE_BUILD_SHIPPING
    if (FParse::Param(FCommandLine::Get(),TEXT("SwordBare"))) { HideWake(); return; }
#endif
    auto* Stage=GetWorld()->GetGameState<ACampState>();
    if (!Stage || !Stage->bWoodView) { HideWake(); return; }
    if (!Wake) Wake=MakeShared<FBladeWake>();
    Wake->Sweep(*this,Frame,Frame.Sword*GetMesh()->GetComponentTransform(),GetWorld()->GetTimeSeconds());
}

void ACamper::HideWake()
{
    if (Wake)
    {
        Wake->History.Reset();
        Wake->Mesh.Hide();
        Wake->Bevel.Hide();
        Wake->LastMove=0;
        Wake->LastStart=-1.;
        Wake->Stamp=-1.;
        Wake->Cues=0;
        for (auto& P:Wake->Poses) P.Hide();
    }
}

namespace
{
// The shorter amber rings sink into the shield. Only a confirmed parry
// lifts the silver-blue crescent away from the rim and opens a counter.
struct FRimFlash
{
    FLitStrip Mesh;
    FVector Spot=FVector::ZeroVector,Across=FVector::XAxisVector,Up=FVector::ZAxisVector;
    double Birth=-10.;
    bool bParry=false;
    TWeakObjectPtr<UStaticMeshComponent> Guard;

    void Orient(FVector Normal)
    {
        Across=Normal.Cross(FVector::UpVector).GetSafeNormal(UE_SMALL_NUMBER,FVector::XAxisVector);
        Up=Across.Cross(Normal);
    }

    void Begin(FVector P,FVector Normal,double Now,bool Turned,UStaticMeshComponent* Block=nullptr)
    {
        Spot=P;
        Birth=Now;
        bParry=Turned;
        Guard=Block;
        Orient(Normal);
    }

    void Update(ACampState& State,double Now,bool Seen)
    {
        const double T=(Now-Birth)/(bParry?.286:.166);
        if (!Seen || T<0. || T>=1.)
        {
            Mesh.Hide();
            return;
        }
        // A block drives the 28 cm rim back almost its own radius. Compress
        // onto the moving shield. The parry and the jab break free of it.
        if (!Guard.IsExplicitlyNull())
        {
            if (!Guard.IsValid() || !Guard->IsVisible())
            {
                Birth=-10.;
                Mesh.Hide();
                return;
            }
            Spot=Guard->GetComponentLocation();
            Orient(Guard->GetComponentTransform().GetUnitAxis(EAxis::Y));
        }
        constexpr int Bands=2,Steps=49,Width=5;
        if (!Mesh.Create(State,Spot,Bands*Steps*Width)) return;
        const double Ease=1.-FMath::Pow(1.-T,2.7);
        const double Fade=1.-FMath::SmoothStep(.08,1.,T);
        const FVector Out=Up.Cross(Across);
        const auto Ink=bParry?FLinearColor(.074f,.67f,1.f):FLinearColor(1.f,.43f,.085f);
        const bool Block=Guard.IsValid();
        const double Press=FMath::SmoothStep(0.,.54,T);
        for (int J=0;J<Bands;++J)
        {
            const double Radius=Block?42.-13.*Press:(bParry?19.+72.*Ease:34.-19.*Press+6.*T)*(J?.73:1.);
            const double Sweep=Block?1.91:bParry?(J?1.64:2.16):2.13;
            const double Phase=Block?(J?-2.33:.81):bParry?(-1.15+1.37*Ease+(J?.54:0.)):(J?1.41:-1.71);
            const FVector Horizontal=bParry?Across*.85-Out*.53:Across;
            const FVector Vertical=bParry?Up*.96+Out*.28:Up;
            for (int I=0;I<Steps;++I)
            {
                const double U=I/double(Steps-1);
                const double A=Phase+U*Sweep;
                const FVector Ray=Horizontal*FMath::Cos(A)+Vertical*FMath::Sin(A);
                const double Life=FMath::Sin(U*UE_DOUBLE_PI)*Fade;
                const double Rise=Block?11.-9.*Press:bParry?Radius*(.12+.26*Ease):4.-13.*Press;
                const FVector Center=Spot+Ray*Radius+Out*Rise;
                constexpr double Gap[]={-1.,-.26,-.036,.045,.28};
                constexpr double Power[]={0.,.079,.69,.24,0.};
                const double Size=(Block?20.:J?12.:bParry?25.:17.)*Life;
                for (int Q=0;Q<Width;++Q)
                {
                    const auto Hue=FMath::Lerp(Ink,FLinearColor::White,Q==2?(bParry?.49f:.32f):.0f);
                    Mesh.Put((J*Steps+I)*Width+Q,Center+Ray*Gap[Q]*Size,Hue,
                        Power[Q]*Life*(Block?(J?.83:1.):(bParry?1.:.78)*(J?.45:1.)));
                }
            }
        }
        if (!Mesh.Component->GetNumSections())
        {
            TArray<int32> Faces;
            for (int J=0;J<Bands;++J)
                for (int I=1;I<Steps;++I)
                    for (int Q=1;Q<Width;++Q)
                    {
                        const int A=(J*Steps+I)*Width+Q;
                        Quad(Faces,A-Width-1,A-Width,A,A-1);
                    }
            Mesh.Begin(Faces);
        }
        Mesh.Push();
    }
};

// Two transient strokes meet at the host-confirmed impact point. One
// follows the blade out to the edge of its reach. The other crosses the
// Thornling in the plane of the cut. Keep them anchored in the world.
struct FCleave
{
    FLitStrip Mesh;
    TWeakObjectPtr<UStaticMeshComponent> Blade;
    FVector Spot=FVector::ZeroVector,From=FVector::ZeroVector,Through=FVector::XAxisVector;
    double Birth=-10.;
    int Action=Ready;

    void Begin(FVector P,UStaticMeshComponent* Edge,FVector Facing,double Now,int Style)
    {
        Spot=P;
        Birth=Now;
        Through=Facing.GetSafeNormal2D(UE_SMALL_NUMBER,FVector::XAxisVector);
        Action=Style;
        Blade=Edge;
        From=P-Through*54.+FVector::UpVector*(Style==Heavy?58.:12.);
    }

    void Update(ACampState& State,double Now,bool Seen)
    {
        const bool Drop=Action==Heavy,SlashAcross=Action==Light4;
        const double Age=Now-Birth;
        const double T=Age/(Drop?.217:SlashAcross?.185:.153);
        if (!Seen || T<0. || T>=1.)
        {
            Mesh.Hide();
            return;
        }
        constexpr int Strokes=3,Steps=29,Width=7;
        if (!Mesh.Create(State,Spot,Strokes*Steps*Width)) return;
        // Follow the last part of the blade only during the hit pause.
        // A distant observer can still be seeing the previous windup.
        if (Age<=ContactHold(Action) && Blade.IsValid() && Blade->IsVisible())
        {
            const auto Edge=Blade->GetComponentTransform().TransformPosition({0,0,67.});
            const auto Gap=Spot-Edge;
            if (Gap.SizeSquared()<FMath::Square(157.) && Gap.Dot(Through)>-9.) From=Edge;
        }
        const FVector Up=FVector::UpVector,Right=Up.Cross(Through);
        const double Ease=1.-FMath::Pow(1.-T,3.3);
        const double Fade=1.-FMath::SmoothStep(.095,1.,T);
        const double Grow=.62+.38*Ease;
        const auto Cut=Drop?Through*.36-Up+Right*.16:
            SlashAcross?-Right+Through*.24-Up*.16:Through-Right*.12+Up*.092;
        const FVector Across=Drop?Through*.82+Right*.61+Up*.25:Up+Right*.26;
        const double Length=Drop?124.:SlashAcross?142.:112.;
        const FLinearColor Amber(1.f,Drop?.33f:.51f,.047f);
        for (int J=0;J<Strokes;++J)
        {
            const bool Bridge=J==0;
            const double Life=Bridge?1.-FMath::SmoothStep(.018,.097,Age):Fade*(J==2?.53:1.);
            const double Size=Bridge?24.:J==2?12.:Drop?31.:24.;
            const FVector Axis=Bridge?Right*.44+Up*.94:Across;
            for (int I=0;I<Steps;++I)
            {
                const double U=double(I)/(Steps-1),S=2.*U-1.;
                const double Tip=1.-S*S;
                FVector P;
                if (Bridge)
                    P=FMath::Lerp(From,Spot+Through*21.,U)+Up*(3.*Tip);
                else
                {
                    const double D=(S+(J==2?.19:.04)*Ease)*Grow;
                    const double Twist=J==2?-11.-Ease*18.:0.;
                    P=Spot+Cut*(D*Length*(J==2?.77:1.))+Across*Twist;
                    if (SlashAcross) P-=Through*(42.*D*D);
                    if (Drop) P.Z=FMath::Max(P.Z,3.);
                }
                const double Shape=Tip*Tip*Life;
                // White centre, thin gold thread and a softer trailing edge.
                constexpr double Spread[]={-1.,-.28,-.09,-.028,.03,.17,.61};
                constexpr double Alpha[]={0.,.063,.24,.92,.66,.074,0.};
                for (int Q=0;Q<Width;++Q)
                {
                    const auto Color=FMath::Lerp(Amber,FLinearColor::White,(Q==3 || Q==4)?.78f:.06f);
                    Mesh.Put((J*Steps+I)*Width+Q,P+Axis*(Spread[Q]*Size*Tip*Fade),Color,Alpha[Q]*Shape);
                }
            }
        }
        if (!Mesh.Component->GetNumSections())
        {
            TArray<int32> Faces;
            for (int J=0;J<Strokes;++J)
                for (int I=1;I<Steps;++I)
                    for (int Q=1;Q<Width;++Q)
                    {
                        const int A=(J*Steps+I)*Width+Q;
                        Quad(Faces,A-Width-1,A-Width,A,A-1);
                    }
            Mesh.Begin(Faces);
        }
        Mesh.Push();
#if !UE_BUILD_SHIPPING
        if (FParse::Param(FCommandLine::Get(),TEXT("BladeWeight")) && Mesh.Component->IsVisible())
            UE_LOG(LogTemp,Display,TEXT("SWORD_CLEAVE %d %.4f"),Action,Age);
#endif
    }
};

struct FStone
{
    TWeakObjectPtr<UStaticMeshComponent> Piece;
    FVector From=FVector::ZeroVector,Impulse=FVector::ZeroVector;
    double At=-10,Life=.5,Size=0;
    void Update(double Now,bool Seen)
    {
        if (!Piece.IsValid() || !Piece->IsVisible()) return;
        const double Age=Now-At,Part=Age/Life;
        if (Part>=1. || !Seen || Age<0.)
        {
            Piece->SetVisibility(false);
            return;
        }
        const double Z=Impulse.Z*Age-920.*Age*Age;
        const FVector Spot=From+FVector(Impulse.X*Age,Impulse.Y*Age,FMath::Max(0.,Z));
        const double Radius=Size*(1.-FMath::SmoothStep(.54,1.,Part));
        const FRotator Angle(Part*413.,Impulse.Rotation().Yaw+Part*211.,Part*180.);
        Piece->SetWorldTransform(FTransform(Angle,Spot,FVector(1.,.61,.37)*Radius));
    }
};

// An expanding wave skims the floor with a fine leading edge. Broken
// streaks, a second crest and a short pool of local light stay below the
// action. No screen-space overlay and no new gameplay collision.
struct FPressure
{
    FLitStrip Mesh;
    TWeakObjectPtr<UPointLightComponent> Glow;
    FVector Spot=FVector::ZeroVector,Front=FVector::XAxisVector;
    bool Slam=false;
    double At=-10;

    void Begin(ACampState& State,FVector P,FVector Push,double Now,bool Strong)
    {
        At=Now;
        Spot=P;
        Slam=Strong;
        Front=Push.GetSafeNormal2D(UE_SMALL_NUMBER,FVector::XAxisVector);
        if (!Glow.IsValid())
        {
            auto* Light=NewObject<UPointLightComponent>(&State);
            Light->SetMobility(EComponentMobility::Movable);
            Light->SetCastShadows(false);
            Light->SetIntensity(0);
            Light->RegisterComponent();
            Glow=Light;
        }
        Glow->SetWorldLocation(Spot+FVector(0,0,57));
        Glow->SetAttenuationRadius(Slam?286:196);
        Glow->SetLightColor(Slam?FLinearColor(1.f,.32f,.042f):FLinearColor(.09f,.81f,.71f));
        Glow->SetVisibility(true);
    }

    void Update(ACampState& State,double Now,bool Seen)
    {
        const double Age=Now-At;
        const double U=Age/(Slam?.412:.32);
        if (!Seen || U<0. || U>=1.)
        {
            Mesh.Hide();
            if (Glow.IsValid() && Glow->IsVisible()) Glow->SetVisibility(false);
            return;
        }
        const double Fade=1.-FMath::SmoothStep(.06,1.,U);
        if (Glow.IsValid()) Glow->SetIntensity((Slam?2580.f:980.f)*(1.-FMath::SmoothStep(.0,.55,U)));
        constexpr int Rings=2,Sections=76,Points=6;
        if (!Mesh.Create(State,Spot,Rings*Sections*Points)) return;
        const auto Hue=Slam?FLinearColor(1.f,.385f,.039f):FLinearColor(.078f,.86f,.78f);
        for (int J=0;J<Rings;++J)
        {
            const double Radius=13.+(1.-FMath::Pow(1.-U,2.6))*(Slam?165.:106.)*(J==0?1.:.733);
            for (int I=0;I<Sections;++I)
            {
                const double A=2.*UE_DOUBLE_PI*I/Sections;
                const double Wave=.53+.23*FMath::Cos(A*7.+U)+.19*FMath::Sin(A*19.-3.*U);
                const FVector Out(FMath::Cos(A),FMath::Sin(A),0);
                const double Reach=Slam?.83+.17*Front.Dot(Out):1.;
                const double Life=Fade*(J==0?1.:Wave*Wave)*(Slam?Reach:.36);
                const double Spread=Fade*(J==0?26.:38.)*(.82+.36*Wave);
                const FVector Center=Spot+Out*(Radius*Reach+Wave*(J==0?2.:14.));
                constexpr double Gap[]={-1.,-.46,-.16,-.04,.03,.19};
                constexpr double Power[]={0.,.036,.078,.43,.12,0.};
                for (int Q=0;Q<Points;++Q)
                {
                    const FVector P=Center+Out*(Gap[Q]*Spread)+FVector(0,0,J==0?1.2:Wave*7.);
                    const FLinearColor Ink=FMath::Lerp(Hue,FLinearColor::White,Q==3?.46f:0.f);
                    Mesh.Put((J*Sections+I)*Points+Q,P,Ink,Power[Q]*Life);
                }
            }
        }
        if (!Mesh.Component->GetNumSections())
        {
            TArray<int32> Faces;
            for (int J=0;J<Rings;++J)
                for (int I=0;I<Sections;++I)
                    for (int Q=1;Q<Points;++Q)
                    {
                        const int A=(J*Sections+I)*Points+Q;
                        const int B=(J*Sections+(I+1)%Sections)*Points+Q;
                        Quad(Faces,A-1,A,B,B-1);
                    }
            Mesh.Begin(Faces);
        }
        Mesh.Push();
    }
};
}

struct FBladeSparks
{
    FLitStrip Mesh;
    FStone Stones[34];
    FPressure Waves[3];
    FRimFlash Rims[3];
    FCleave Cuts[6];
    int Stone=0,Wave=0,Rim=0,Cut=0;
    FShard Pieces[Capacity];
    SwordFeedback::HeavySwing Swings[CampRules::Capacity+1];
    int Next=0;
    double End=-1;
    void Throw(FVector Position,FVector Forward,double Now,int Count,FLinearColor Hue,bool Slip,bool Directed=false)
    {
        FRandomStream R(int32(Now*1000)+Count*13);
        for (int I=0;I<Count;++I)
        {
            auto& P=Pieces[Next];
            Next=(Next+1)%Capacity;
            P.Birth=Now;
            P.Start=Position;
            P.Hue=FMath::Lerp(Hue,FLinearColor::White,R.FRandRange(0.f,.74f));
            P.Wisp=Slip && I<22?uint8(I+1):0;
            if (P.Wisp)
            {
                P.Life=.218;
                P.Velocity=Forward;
                P.Hue=FMath::Lerp(Hue,FLinearColor::White,.18f);
            }
            else if (Slip)
            {
                P.Life=R.FRandRange(.14,.29);
                P.Size=R.FRandRange(.76,1.52);
                P.Velocity=(R.VRand()-Forward*.72+FVector::UpVector*.49).GetSafeNormal()*R.FRandRange(210.,640.);
            }
            else if (Directed)
            {
                // A brief bright fan follows the cut. A few smaller embers
                // break away and drift back down under the same gravity.
                const bool Ember=I%4==0;
                const auto Ray=(R.VRand()*(Ember?.87:.54)+Forward*(Ember?.38:1.)+
                    FVector::UpVector*(Ember?.91:.15)).GetSafeNormal();
                P.Life=Ember?R.FRandRange(.235,.365):R.FRandRange(.078,.166);
                P.Size=Ember?R.FRandRange(.53,.98):R.FRandRange(.87,1.55);
                P.Velocity=Ray*(Ember?R.FRandRange(135.,323.):R.FRandRange(431.,925.));
            }
            else
            {
                P.Life=R.FRandRange(.096,.336);
                P.Size=R.FRandRange(.62,1.67);
                auto Ray=(R.VRand()+Forward*.35+FVector::UpVector*.27).GetSafeNormal();
                P.Velocity=Ray*R.FRandRange(245.,970.);
            }
            End=FMath::Max(End,Now+P.Life);
        }
    }
};

void ACampState::GroundWake(FVector At,FVector Push,double Now,bool Slam)
{
    if (!bWoodView || !CampScenery::Visible(*this)) return;
#if !UE_BUILD_SHIPPING
    if (FParse::Param(FCommandLine::Get(),TEXT("SwordBare"))) return;
#endif
    if (!Sparks) Sparks=MakeShared<FBladeSparks>();
    auto& Dirt=*Sparks;
    FVector Center=At;
    Center.Z=3.;
    Dirt.Waves[Dirt.Wave].Begin(*this,Center,Push,Now,Slam);
    Dirt.Wave=(Dirt.Wave+1)%3;
    FRandomStream Stream(int32(Now*1000.));
    const TCHAR* Clay[]={TEXT("71442c"),TEXT("8c6039"),TEXT("4d402c"),TEXT("bd8a49")};
    for (int I=0;I<(Slam?14:7);++I)
    {
        auto& P=Dirt.Stones[Dirt.Stone];
        Dirt.Stone=(Dirt.Stone+1)%34;
        if (!P.Piece.IsValid()) P.Piece=CampScenery::Shape(*this,TEXT("Cube"),Center,
            FVector(.01),Clay[I%4],FRotator::ZeroRotator,false);
        const FVector Ray=FRotator(0,Stream.FRandRange(0.,360.),0).Vector();
        P.At=Now;
        P.Size=Stream.FRandRange(.029,.083)*(Slam?1.:.46);
        P.From=Center+Ray*Stream.FRandRange(15.,39.);
        P.Impulse=Ray*Stream.FRandRange(146.,342.)+FVector(0,0,Stream.FRandRange(172.,352.));
        if (!Slam) P.Impulse*=.68;
        P.Life=P.Impulse.Z/920.+.102;
        P.Piece->SetVisibility(true);
        P.Update(Now,true);
    }
    Dirt.End=FMath::Max(Dirt.End,Now+.72);
    Dirt.Throw(Center+FVector(0,0,9),FVector::UpVector,Now,Slam?15:7,
        Slam?FLinearColor(1.f,.44f,.086f):FLinearColor(.12f,.79f,.64f),false);
}

void ACampState::Burst(FVector At,uint8 Kind,int32 OwnerSlot,int32 Style)
{
    using namespace BladeRules;
    // A network time adjustment must not replay a fading spark or echo.
    // Once dispatched, effects age against the same clock as UpdateSparks.
    const double Now=GetWorld()->GetTimeSeconds();
    if (Kind==Slash)
    {
        if (!CampRules::ValidSlot(OwnerSlot) || (!Sparks && Style!=Heavy)) return;
        if (!Sparks) Sparks=MakeShared<FBladeSparks>();
        Sparks->Swings[OwnerSlot].Observe(Kind,Style,Now);
        return;
    }
    if (Kind!=Contact && Kind!=Catch && Kind!=Ring && Kind!=Skip && Kind!=Scatter && Kind!=Bruise) return;
    FVector Push=FVector::XAxisVector,Normal=Push;
    FVector Tip=At-FVector(43,0,-14);
    UStaticMeshComponent* Edge=nullptr;
    UStaticMeshComponent* Block=nullptr;
    const bool Strong=Kind==Contact && (Style==Heavy || Style==Light4 || Style==Riposte);
    bool Jab=false,Local=false;
    FVector Spray=FVector::XAxisVector;
    const bool Shield=Kind==Ring || Kind==Catch;
    for (TActorIterator<ACamper> It(GetWorld());It;++It)
    {
        if (It->Slot!=OwnerSlot || !It->bInWood) continue;
        Local=It->IsLocallyControlled();
        Push=FRotator(0,It->Blade.Facing,0).Vector();
        if (Strong)
        {
            Push=(At-It->GetActorLocation()).GetSafeNormal2D(UE_SMALL_NUMBER,Push);
            Tip=At-Push*43.+FVector(0,0,14);
            // The first beat of a riposte is delivered with the boss.
            Jab=Style==Riposte && It->Blade.Action==Riposte &&
                StageTime()-It->Blade.Start<.5*(Moves[Riposte].First+Moves[Riposte].Second);
            if (Jab && It->ShieldMesh && It->ShieldMesh->IsVisible())
            {
                const auto& Disc=It->ShieldMesh->GetComponentTransform();
                Tip=Disc.GetLocation()+Disc.GetUnitAxis(EAxis::Y)*5.;
            }
            else if (!Jab && It->BladeMesh && It->BladeMesh->IsVisible() && It->BladeMesh->GetAttachParent()==It->GetMesh())
                Edge=It->BladeMesh.Get();
        }
        if (Shield)
        {
            Normal=Push;
            At+=Push*67.+FVector(0,0,9);
            if (It->ShieldMesh && It->ShieldMesh->IsVisible() && It->ShieldMesh->GetAttachParent()==It->GetMesh())
            {
                const auto& Disc=It->ShieldMesh->GetComponentTransform();
                Normal=Disc.GetUnitAxis(EAxis::Y);
                if (Kind==Catch) Block=It->ShieldMesh.Get();
                At=Disc.GetLocation()+Normal*5.-Disc.GetUnitAxis(EAxis::Z)*13.;
            }
        }
        Spray=Push;
        if (Kind==Contact && !Jab && It->Wake)
            Spray=It->Wake->CutDirection(Style,Now,Push);
        if (Kind!=Scatter) It->BladeImpact(Kind,uint8(Style),StageTime());
        break;
    }
    if (Strong) CampScenery::Play(*this,TEXT("BoughCrack"),At,.84f,Style==Heavy?.83f:1.f);
    if (Kind==Ring)
    {
        CampScenery::Play(*this,TEXT("OakGuard"),At,.52f,.78f);
        CampScenery::Play(*this,TEXT("ShieldStars"),At,.79f,1.f);
    }
    if (Kind==Skip) CampScenery::Play(*this,TEXT("SilverSlip"),At,.84f,1.f);
#if !UE_BUILD_SHIPPING
    if (FParse::Param(FCommandLine::Get(),TEXT("SwordBare"))) return;
#endif
    if (!Sparks) Sparks=MakeShared<FBladeSparks>();
    if (CampRules::ValidSlot(OwnerSlot) && Sparks->Swings[OwnerSlot].Observe(Kind,Style,Now))
        GroundWake(At,Push,Now,true);
    if (Shield)
    {
        Sparks->Rims[Sparks->Rim].Begin(At,Normal,Now,Kind==Ring,Block);
        Sparks->Rim=(Sparks->Rim+1)%UE_ARRAY_COUNT(Sparks->Rims);
        Sparks->End=FMath::Max(Sparks->End,Now+.286);
        const bool bParry=Kind==Ring;
        Spray=bParry?Normal*.28+Normal.Cross(FVector::UpVector)*.66+FVector::UpVector:Normal*.36;
        const int Count=bParry?(Local?29:18):(Local?14:9);
        Sparks->Throw(At,Spray,Now,Count,bParry?FLinearColor(.12f,.74f,1.f):FLinearColor(1,.46f,.08f),false,true);
        return;
    }
    if (Jab)
    {
        Sparks->Rims[Sparks->Rim].Begin(Tip,Push,Now,false);
        Sparks->Rim=(Sparks->Rim+1)%UE_ARRAY_COUNT(Sparks->Rims);
    }
    else if (Strong)
    {
        Sparks->Cuts[Sparks->Cut].Begin(At,Edge,Push,Now,Style);
        Sparks->Cut=(Sparks->Cut+1)%UE_ARRAY_COUNT(Sparks->Cuts);
    }
    const auto Hue=Kind==Skip?FLinearColor(.11f,.99f,.84f):Kind==Bruise?FLinearColor(.94f,.19f,.09f):
        Kind==Contact && !Strong?Tone(Style):FLinearColor(1.f,.55f,.069f);
    const int Count=Kind==Skip?(Local?30:26):Strong?(Local?32:19):(Local?17:11);
    Sparks->Throw(At,Spray,Now,Count,Hue,Kind==Skip,Kind==Contact);
}

void ACampState::UpdateSparks(double Now)
{
    if (!Sparks) return;
    auto& Light=*Sparks;
    if (!bWoodView)
        for (auto& Strike:Light.Swings) Strike.Released=-1.;
    if (Light.End<0.) return;
    if (!bWoodView)
    {
        // Do not revive a hit on a return to the clearing or a clock reset.
        Light.End=-1.;
        for (auto& P:Light.Pieces) P.Life=0.;
        for (auto& Flash:Light.Rims) Flash.Birth=-10.;
        for (auto& Cut:Light.Cuts) Cut.Birth=-10.;
        for (auto& Wave:Light.Waves) Wave.At=-10.;
    }
    for (auto& P:Light.Stones) P.Update(Now,bWoodView);
    for (auto& Flash:Light.Rims) Flash.Update(*this,Now,bWoodView);
    for (auto& Cut:Light.Cuts) Cut.Update(*this,Now,bWoodView);
    for (auto& Ring:Light.Waves) Ring.Update(*this,Now,bWoodView);
    auto* PC=GetWorld()->GetFirstPlayerController();
    if (!bWoodView || Now>Light.End || !PC || !PC->PlayerCameraManager)
    {
        Light.Mesh.Hide();
        if (Now>Light.End) Light.End=-1.;
        return;
    }
    const auto View=PC->PlayerCameraManager->GetCameraRotation().Quaternion();
    const FVector F=View.GetForwardVector(),R=View.GetRightVector(),U=View.GetUpVector();
    if (!Light.Mesh.Create(*this,Light.Pieces[0].Start,4*Capacity)) return;
    for (int I=0;I<Capacity;++I)
    {
        const int K=I*4;
        const auto& P=Light.Pieces[I];
        const double T=Now-P.Birth;
        if (T>=P.Life || T<0)
        {
            for (int L=0;L<4;++L) Light.Mesh.Colors[K+L]=FColor::Transparent;
            continue;
        }
        const double Fade=1.-T/P.Life;
        if (P.Wisp)
        {
            // A glancing dodge sheds one mint stroke away from the roll.
            // Join both halves at a bright vein, thinning toward each end.
            const auto Back=(F*FVector::DotProduct(F,P.Velocity)-P.Velocity).GetSafeNormal(.015,-R);
            const auto Across=F.Cross(Back)*(P.Wisp<=11?1.:-1.);
            // Bend sideways in a head-on view to keep the stroke from folding over itself.
            const auto Lift=FMath::Abs(Back.Dot(U))>.68?R:U;
            const double Drift=1.-Fade*Fade;
            const auto Strip=[&](int Core,int Rim,double Along)
            {
                const double Shape=4.*Along*(1.-Along);
                const auto Center=P.Start+Back*(Along*(48.+50.*Drift)+17.*Drift)+
                    Lift*(Shape*(14.+17.*Drift))+U*(Drift*16.);
                const auto Edge=Center+Across*((P.Wisp<=11?7.5:4.)*Shape*Fade);
                Light.Mesh.Put(Core,Center,P.Hue,Shape*Fade*Fade);
                Light.Mesh.Put(Rim,Edge,P.Hue,0.);
            };
            const int Segment=(P.Wisp-1)%11;
            Strip(K,K+1,Segment/11.);
            Strip(K+3,K+2,(Segment+1)/11.);
            continue;
        }
        const auto Mid=P.Start+P.Velocity*T-FVector(0,0,740.*T*T);
        const auto Length=(P.Velocity-FVector(0,0,1480.*T))*(.026*Fade);
        const auto Width=FVector::CrossProduct(F,Length).GetSafeNormal()*(P.Size*Fade);
        Light.Mesh.Put(K,Mid-Length,P.Hue,0.);
        Light.Mesh.Put(K+1,Mid+Width,P.Hue,Fade*Fade);
        Light.Mesh.Put(K+2,Mid+Length,P.Hue,Fade*.38);
        Light.Mesh.Put(K+3,Mid-Width,P.Hue,Fade*Fade);
    }
    if (!Light.Mesh.Component->GetNumSections())
    {
        TArray<int32> Faces;
        for (int K=0;K<4*Capacity;K+=4) Quad(Faces,K,K+1,K+2,K+3);
        Light.Mesh.Begin(Faces);
    }
    Light.Mesh.Push();
}

#if !UE_BUILD_SHIPPING
// Called by the sword review on the game thread after all actors update.
// Count visible components separately from nontransparent quads in the
// shared mesh. An allocated component is allowed to stay in the pool.
void TrackSwordLight(int32 Frame,const FBladeWake* Trail,const FBladeSparks* Effects)
{
    const auto Shown=[](const auto& Part) { return Part.IsValid() && Part->IsVisible(); };
    int32 Strips=0,Echoes=0,Sheet=0,Quads=0,Wisps=0,Stones=0,Guards=0,Parries=0,Cuts=0,Waves=0,Slams=0,Lamps=0;
    if (Trail)
    {
        Strips=Shown(Trail->Mesh.Component)+Shown(Trail->Bevel.Component);
        for (const auto& Pose:Trail->Poses)
            Echoes+=Shown(Pose.Skin)+Shown(Pose.Clothes);
    }
    if (Effects)
    {
        Sheet=Shown(Effects->Mesh.Component);
        if (Sheet)
        {
            const auto& Colors=Effects->Mesh.Colors;
            for (int32 I=0;I+3<Colors.Num();I+=4)
                if (Colors[I].A || Colors[I+1].A || Colors[I+2].A || Colors[I+3].A)
                {
                    ++Quads;
                    if (Effects->Pieces[I/4].Wisp) ++Wisps;
                }
        }
        for (const auto& P:Effects->Stones) Stones+=Shown(P.Piece);
        for (const auto& P:Effects->Rims)
            if (Shown(P.Mesh.Component))
            {
                if (P.bParry) ++Parries;
                else ++Guards;
            }
        for (const auto& P:Effects->Cuts) Cuts+=Shown(P.Mesh.Component);
        for (const auto& P:Effects->Waves)
        {
            Lamps+=Shown(P.Glow);
            if (Shown(P.Mesh.Component))
            {
                ++Waves;
                if (P.Slam) ++Slams;
            }
        }
    }
    UE_LOG(LogTemp,Display,TEXT("SWORD_LIGHT %d %d %d %d %d %d %d %d %d %d %d %d %d"),
        Frame,Strips,Echoes,Sheet,Quads,Wisps,Stones,Guards,Parries,Cuts,Waves,Slams,Lamps);
}
#endif
