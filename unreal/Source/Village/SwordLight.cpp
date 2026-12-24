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
constexpr int Columns=37,Rows=15,Capacity=192;

// Sword 1 already has the whole stroke. Higher levels stretch its light
// past the point and scatter more embers within the same fixed pools.
double Flourish(const ACamper& Player)
{
    static const FString Sword(TEXT("sword"));
    const double Extra=FMath::Max(0.,double(Player.Skills.Level(Sword))-1.);
    return Extra/(18.+Extra);
}

struct FLitStrip
{
    TWeakObjectPtr<UProceduralMeshComponent> Component;
    TArray<FVector> Positions,Normals;
    TArray<FColor> Colors;
    bool Checked=false;
    bool Create(AActor& Owner,FVector Center,int N,const TCHAR* Surface=nullptr)
    {
        if (Checked) return Component.IsValid();
        Checked=true;
        auto* Silk=CampScenery::Shader(Surface?Surface:TEXT("M_SwordWake"));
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
        if (Surface) Normals.Init(FVector::UpVector,N);
        Colors.SetNumZeroed(N);
        return true;
    }
    void Begin(const TArray<int32>& Faces)
    {
        Component->CreateMeshSection(0,Positions,Faces,Normals,{},Colors,{},false);
    }
    void Put(int I,FVector P,FLinearColor Tint,double Opacity)
    {
        Positions[I]=P-Component->GetComponentLocation();
        Tint.A=float(FMath::Clamp(Opacity,0.,1.));
        Colors[I]=Tint.ToFColor(false);
    }
    void Push()
    {
        Component->UpdateMeshSection(0,Positions,Normals,{},Colors,{});
        Component->SetVisibility(true);
    }
    void Hide()
    {
        if (Component.IsValid() && Component->IsVisible()) Component->SetVisibility(false);
    }
};

// Split the bark on the light side of the cut. Each flake has two
// tapered ends, a raised strip of fresh wood and a darker outer rind.
// All fragments share one unshadowed section with a fixed vertex count.
struct FWoodFlight
{
    struct FChip
    {
        FVector From=FVector::ZeroVector,Speed=FVector::ZeroVector;
        double At=-10.,Life=0.,Length=0.,Roll=0.;
        bool Leaf=false;
    };
    static constexpr int Count=40, Corners=6;
    FChip Chips[Count];
    int Next=0;
    FLitStrip Mesh;
    double End=-1.;

    void Break(FVector P,FVector Direction,double Now,int Number)
    {
        FRandomStream Wind(int32(Now*1613.)+Next);
        for (int I=0;I<Number;++I)
        {
            auto& C=Chips[Next];
            Next=(Next+1)%Count;
            C.Leaf=I%3==0;
            const auto Out=(Wind.VRand()+Direction*.48).GetSafeNormal2D();
            C.From=P+Out*Wind.FRandRange(8.,32.);
            C.At=Now;
            C.Length=Wind.FRandRange(4.8,12.7)*(I%5==1?1.32:1.);
            C.Roll=Wind.FRandRange(-180.,180.);
            C.Speed=Out*Wind.FRandRange(108.,443.)+FVector(0,0,Wind.FRandRange(169.,418.));
            C.Life=C.Leaf?Wind.FRandRange(.56,.79):Wind.FRandRange(.36,.68);
            End=FMath::Max(End,Now+C.Life);
        }
    }

    void Update(ACampState& State,double Now,bool Visible)
    {
        if (!Visible || Now>End || End<0.)
        {
            Mesh.Hide();
            if (!Visible)
            {
                End=-1.;
                for (auto& C:Chips) C.Life=0.;
            }
            return;
        }
        if (!Mesh.Create(State,Chips[0].From,Count*Corners,TEXT("M_Field"))) return;
        for (int I=0;I<Count;++I)
        {
            const auto& C=Chips[I];
            const double T=Now-C.At;
            const int J=I*Corners;
            if (T<0. || T>=C.Life)
            {
                for (int K=0;K<Corners;++K) Mesh.Positions[J+K]=FVector::ZeroVector;
                continue;
            }
            const double Age=T/C.Life;
            const double Flutter=C.Leaf?FMath::Sin(T*21.+C.Roll):0.;
            const auto Air=C.Speed*(T*(1.-(C.Leaf?.55:.2)*Age));
            auto P=C.From+Air-FVector(0,0,T*T*(C.Leaf?226.:510.));
            P.Z=FMath::Max(P.Z,C.From.Z-61.);
            P+=Air.GetSafeNormal2D().Cross(FVector::UpVector)*(Flutter*Age*32.);
            const auto Tumble=FRotator(C.Roll+T*539.,C.Speed.Rotation().Yaw+156.*T,Flutter*46.+T*590.).Quaternion();
            const double L=C.Length*(1.-FMath::SmoothStep(.57,1.,Age));
            const FVector X=Tumble.GetForwardVector()*L,Y=Tumble.GetRightVector()*(L*(C.Leaf?.43:.214));
            const FVector Z=Tumble.GetUpVector()*(L*(C.Leaf?.062:.13));
            const FLinearColor Skin=C.Leaf?FLinearColor(.105f,.29f,.023f):FLinearColor(.18f,.056f,.014f);
            const FLinearColor Cut=C.Leaf?FLinearColor(.64f,.97f,.08f):FLinearColor(.99f,.62f,.205f);
            Mesh.Put(J,P-X,Skin,0.);
            Mesh.Put(J+1,P+X,Cut,0.);
            Mesh.Put(J+2,P+Y-X*.21,Skin,0.);
            Mesh.Put(J+3,P+Z,Cut,0.);
            Mesh.Put(J+4,P-Y+X*.13,Skin,0.);
            Mesh.Put(J+5,P-Z,Skin,0.);
            for (int K=0;K<Corners;++K)
                Mesh.Normals[J+K]=(Mesh.Positions[J+K]+Mesh.Component->GetComponentLocation()-P).GetSafeNormal();
        }
        if (!Mesh.Component->GetNumSections())
        {
            TArray<int32> Faces;
            for (int I=0;I<Count;++I)
                for (int K=0;K<4;++K)
                {
                    const int A=I*Corners,B=A+2+K,C=A+2+(K+1)%4;
                    Faces.Append({A,B,C,A+1,C,B});
                }
            Mesh.Begin(Faces);
        }
        Mesh.Push();
    }
};

struct FEdgeSample
{
    double At=0;
    FVector Center=FVector::ZeroVector, Direction=FVector::ZAxisVector;
    double Power=0;
    FLinearColor Color=FLinearColor::White;
    double Altitude=0.;
};

struct FShard
{
    double Birth=-10,Life=0,Size=1;
    FVector Start=FVector::ZeroVector,Velocity=FVector::ZeroVector;
    FLinearColor Hue=FLinearColor::White;
    uint8 Wisp=0;
    double Streak=.026;
};

FLinearColor Tone(int Action)
{
    switch (Action)
    {
    case Light4: case Heavy: case Riposte: return {.072f,.26f,1.f};
    case Leap: case ReturnCut: return {.036f,.36f,1.f};
    case Thrust: case Dash: return {.099f,.43f,1.f};
    default: return {.046f,.29f,1.f};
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
    bool Holding=false;
    double Wing=1.;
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
            Holding=false;
            LastMove=Frame.Move;
            SeenAt=Now;
            // Choose one side for a whole spin, even if the chase
            // camera crosses the centre line during the climb.
            Wing=1.;
            if (Frame.Move==Leap || (Frame.Move==Heavy && Frame.LinkedFrom==Leap))
                if (const auto* PC=Player.GetWorld()->GetFirstPlayerController(); PC && PC->PlayerCameraManager)
                    if ((PC->PlayerCameraManager->GetCameraLocation()-Player.GetActorLocation()).Dot(Player.GetActorRightVector())<0.)
                        Wing=-1.;
            if (Frame.Move==Guard || Frame.Move==Dodge || (History.Num() && Now-History.Last().At>.038))
                History.Reset();
            if (Frame.Move==Guard || Frame.Move==Dodge)
            {
                Stamp=-1.;
                for (auto& P:Poses) P.Hide();
            }
        }
        LastStart=Frame.Start;
        const bool Somersault=Frame.Move==Heavy && Frame.LinkedFrom==Leap;
        const bool RiseAgain=Frame.Move==Light1 && Frame.LinkedFrom==Heavy;
        const bool Fast=(Somersault && Frame.Time>.147 && Frame.Time<.516) ||
            (Frame.Move==Leap && Frame.Time>.172 && Frame.Time<Moves[Leap].Third+.076) ||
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
        const double Echo=Frame.Move==Dodge || Frame.Move==ReturnCut?.34:Frame.Move==Leap?.43:Somersault?.41:.92;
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
            // The upward draw gets a stroke of its own before the plunge.
            // It carries no hit, stop, or impact effects.
            if (Frame.Move==Heavy || Frame.Move==Leap)
            {
                const double Draw=Frame.Move==Heavy?.18:.198;
                const double Phase=Frame.Time-Draw;
                const double Shine=FMath::SmoothStep(-.105,-.025,Phase)*(1.-FMath::SmoothStep(.083,.226,Phase));
                if (Shine>Power) { Power=Shine; GlintAge=Phase; }
                if (!(Cues&32) && Phase>-.105)
                {
                    Cues|=32;
                    if (Phase<0.) CampScenery::Play(Player,TEXT("SilkCut"),Origin,.64f,.79f);
                }
            }
            if ((Frame.Move==Leap && (Frame.LinkedFrom==Light4 || Frame.LinkedFrom==Riposte ||
                Frame.LinkedFrom==ReturnCut)) || Somersault)
            {
                // Keep a thin thread from the previous swing to the
                // next windup. It follows the grip through the reversal.
                const double Carry=1.-FMath::SmoothStep(.092,.175,double(Frame.Time));
                Power=FMath::Max(Power,.5*Carry);
            }
            if (Somersault || RiseAgain)
            {
                // Follow the actual blade through the tumbling leap
                // or the short reverse sweep off the ground.
                const double T=Frame.Time;
                const double Swirl=Somersault?
                    FMath::SmoothStep(.132,.255,T)*(1.-FMath::SmoothStep(.524,.62,T)):
                    FMath::SmoothStep(.048,.133,T)*(1.-FMath::SmoothStep(.23,.347,T));
                Power=FMath::Max(Power,.93*Swirl);
                if (Somersault && !(Cues&64) && T>.224)
                {
                    Cues|=64;
                    if (T<.322) CampScenery::Play(Player,TEXT("CrossWind"),Origin,.53f,.86f);
                }
            }
            const double Landing=Frame.Move==Leap?AirPlant:Frame.Move==Light4?.32:Move.First;
            if (Frame.Move==Leap && !(Cues&16) && Frame.Time>=.167)
            {
                Cues|=16;
                if (auto* Stage=Player.GetWorld()->GetGameState<ACampState>())
                    Stage->GroundWake(Player.GetActorLocation(),Player.GetActorForwardVector(),Now,false);
            }
            if (Frame.Move==Light4 && Frame.Kick>=0.)
            {
                // Contact is already audible. Two light steps pick
                // out the boot against the bark and the return to earth.
                if (!(Cues&8) && Frame.Kick>=.071)
                {
                    Cues|=8;
                    if (Frame.Kick<.155) CampScenery::Play(Player,TEXT("SolePlant"),Origin,.5f,.71f);
                }
                if (!(Cues&128) && Frame.Kick>=.261)
                {
                    Cues|=128;
                    CampScenery::Play(Player,TEXT("SolePlant"),Player.GetActorLocation(),.54f,1.06f);
                }
            }
            else if (!(Cues&8) && Frame.Time>=Landing)
            {
                Cues|=8;
                if (Frame.Move==Leap && Frame.Time<AirPlant+.1)
                    if (auto* Stage=Player.GetWorld()->GetGameState<ACampState>())
                        Stage->GroundWake(Player.GetActorLocation(),Player.GetActorForwardVector(),Now,false);
                CampScenery::Play(Player,TEXT("SolePlant"),Player.GetActorLocation(),
                    Frame.Move==Heavy || Frame.Move==Leap?.69f:.28f,Frame.Move==Leap?.78f:1.13f);
            }
        }
        Glint(Player,Sword,Tone(Frame.Move),Power*(Local?1.:.72),GlintAge);
        // Keep the crest where the plunge stopped. The scene, wood
        // fragments and spark pool keep ticking against world time.
        const bool Pause=Frame.Move==Heavy && Player.ContactMove==Heavy &&
            Player.ContactAt>=Frame.Start && Frame.Now-Player.ContactAt<SlamHold &&
            Frame.Time>=SlamContact-.001 && Frame.Time<=SlamContact+.083;
        if (Holding && Pause && History.Num() && Mesh.Component.IsValid() &&
            FVector::DistSquared(Origin,History.Last().Center)<FMath::Square(15.))
        {
            const auto Shift=Origin-History.Last().Center;
            const double Tick=Now-History.Last().At;
            if (Tick>=0. && Tick<.096)
            {
                Mesh.Component->AddWorldOffset(Shift);
                for (auto& Mark:History)
                {
                    Mark.At+=Tick;
                    Mark.Center+=Shift;
                }
                return;
            }
        }
        Holding=Pause;
        if (History.Num() && (Now<History.Last().At || Now-History.Last().At>.16 ||
            FVector::DistSquared(Origin,History.Last().Center)>FMath::Square(190.))) History.Reset();
        const bool Plunge=Frame.Move==Heavy;
        const bool WideCut=Plunge || Frame.Move==Light4 || Frame.Move==Leap;
        // Open a clear window around the boot as it reaches the bark.
        // Keep the full crescent on a miss and on the actual hit frame.
        const double Return=Frame.Move==Light4?FMath::SmoothStep(.017,.101,double(Frame.Kick)):0.;
        const double Span=Frame.Move==Leap?(Frame.ExtraTurns?.127:.185):Plunge?.184:.163-.064*Return;
        while (History.Num()>2 && History[1].At<Now-Span) History.RemoveAt(0,1,EAllowShrinking::No);
        if (History.Num() && History.Last().At==Now) return;
        Power*=1.-.91*Return;
        if (SweepNow && Power>0.)
        {
            const auto Tint=Somersault || RiseAgain ? FMath::Lerp(Tone(Frame.Move),FLinearColor(.14f,.84f,1.f),.35f):Tone(Frame.Move);
            History.Add({Now,Origin,Sword.GetUnitAxis(EAxis::Z),Power,Tint,
                Elevation(Frame.Move,Frame.Time,Frame.LinkedFrom)});
        }
        if (History.IsEmpty() || Now-History.Last().At>=Span)
        {
            History.Reset();
            Mesh.Hide();
            return;
        }
        if (History.Num()<2 || !Mesh.Create(Player,Origin,Rows*Columns)) return;
        const double First=FMath::Max(History[0].At,Now-Span);
        const double Last=History.Last().At;
        // The silk is lofted between actual hand samples. Open its
        // inner hem toward the camera on an edge-on chop or sweep.
        // Keep the leading edge seated against the sharpened steel.
        const double Mastery=Flourish(Player);
        const double Reach=(Somersault?70.:Plunge?51.:WideCut || RiseAgain?38.:25.)+Mastery*34.;
        const bool Point=Frame.Move==Thrust;
        FVector Feather=FVector::ZeroVector;
        const auto Forward=Player.GetActorForwardVector();
        FVector SideLight=FVector::ZeroVector;
        if (const auto* PC=Player.GetWorld()->GetFirstPlayerController(); PC && PC->PlayerCameraManager)
        {
            const auto Sight=(Player.GetActorLocation()-PC->PlayerCameraManager->GetCameraLocation()).GetSafeNormal();
            const double Face=FMath::Abs(Sight.Dot(Player.GetActorForwardVector()));
            if (Somersault && Frame.Time<.61)
            {
                const double Bank=FMath::SmoothStep(.74,.985,FMath::Abs(Sight.GetSafeNormal2D().Dot(Forward)));
                SideLight=Player.GetActorRightVector()*(Wing*.7*Bank*(1.-FMath::SmoothStep(.42,.61,double(Frame.Time))));
                Feather=Player.GetActorRightVector()*(58.*Bank);
            }
            else if (Plunge || Frame.Move==Light3)
                Feather=Player.GetActorRightVector()*((Plunge?66.:47.)*FMath::SmoothStep(.54,.98,Face));
            else if (Frame.Move==Leap)
                SideLight=Player.GetActorRightVector()*(Wing*.69*FMath::SmoothStep(.76,.989,FMath::Abs(Sight.GetSafeNormal2D().Dot(Forward))));
            else
                Feather=FVector::UpVector*((Frame.Move==Light4?41.:29.)*(1.-FMath::SmoothStep(.12,.68,FMath::Abs(Sight.Z))));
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
            auto Hand=FMath::CubicInterp(P.Center,(Q.Center-A.Center)*(Delta/(Q.At-A.At)),
                Q.Center,(Ahead.Center-P.Center)*(Delta/(Ahead.At-P.At)),Mix);
            // Carry some of the trailing light with the flier. A long
            // vertical displacement would turn a curved strike into a pole.
            const double Altitude=FMath::Lerp(P.Altitude,Q.Altitude,Mix);
            Hand.Z+=(History.Last().Altitude-Altitude)*(Plunge?.87:.63);
            const auto Rotation=FQuat::FindBetweenNormals(P.Direction,Q.Direction);
            const auto Axis=FQuat::Slerp(FQuat::Identity,Rotation,Mix).RotateVector(P.Direction);
            const double Life=1.-FMath::SmoothStep(.027,Span,Now-T);
            const double Weight=FMath::Lerp(P.Power,Q.Power,Mix);
            const double Fade=Life*Weight*FMath::SmoothStep(0.,.019,T-First)*(Local?1.:.61);
            const auto Tint=FMath::Lerp(P.Color,Q.Color,float(Mix));
            // A soft wash, two fine filaments and a sharp white rim.
            // Change their separation rather than drawing parallel bands.
            const double Age=Last-T;
            const double Open=FMath::SmoothStep(0.,.046,Age);
            const double Breadth=(.06+.94*Life)*(.65+.35*Open);
            auto Spread=Feather*(Breadth*Open);
            // An end-on thrust travels along its own blade. Fan one
            // coiling thread away from it to show the full extension.
            if (Point)
            {
                const double Angle=.64+Age*24.;
                const auto Ray=Player.GetActorRightVector()*FMath::Sin(Angle)+FVector::UpVector*FMath::Cos(Angle);
                Spread=Ray*((57.+Mastery*18.)*FMath::SmoothStep(.0,.065,Age));
            }
            // Viewed straight down the path, a vertical wheel becomes
            // a line. Let the trailing silk curl out of that plane while
            // the leading point stays attached to the real blade.
            const auto Curl=SideLight*FMath::SmoothStep(0.,.052,Age);
            Hand+=Curl*FMath::Clamp(Forward.Dot(Hand-Player.GetActorLocation()),-80.,80.);
            const auto LitAxis=Axis+Curl*Forward.Dot(Axis);
            const double Arch=Frame.Move==Light1?34.*FMath::Sin(UE_DOUBLE_PI*Age/Span):0.;
            if (Plunge) Hand-=Player.GetActorRightVector()*(58.*FMath::SmoothStep(.015,.131,Age));
            const double Edge=81.45+Reach*FMath::SmoothStep(.0,.045,Age)*(.72+.28*Weight);
            constexpr double Along[Rows]={.18,.33,.49,.54,.565,.61,.715,.758,.78,.87,.928,.959,.982,1.,1.042};
            constexpr double Value[Rows]={0.,.036,.103,.085,.228,.119,.176,.359,.212,.248,.293,.58,.97,.34,0.};
            for (int Y=0;Y<Rows;++Y)
            {
                const double Qs=Along[Y];
                const double D=Edge*(1.-(1.-Qs)*Breadth);
                const float White=Y==12?.89f:Y==11?.44f:Y==7?.29f:Y==4?.14f:.0f;
                const auto Color=FMath::Lerp(Tint,FLinearColor::White,White);
                const auto Offset=Spread*(Point?Qs:1.-Qs)-FVector::UpVector*(Arch*Qs);
                Mesh.Put(X*Rows+Y,Hand+LitAxis*D+Offset,Color,Fade*Value[Y]);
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
    if (!Stage || (!Stage->bWoodView && !UsingPost())) { HideWake(); return; }
    if (!Wake) Wake=MakeShared<FBladeWake>();
    Wake->Sweep(*this,Frame,Frame.Sword*GetMesh()->GetComponentTransform(),GetWorld()->GetTimeSeconds());
}

void ACamper::HideWake()
{
    if (Wake)
    {
        Wake->History.Reset();
        Wake->Holding=false;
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
        const double T=(Now-Birth)/(bParry?.357:.199);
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
        constexpr int Bands=3,Steps=43,Width=9;
        if (!Mesh.Create(State,Spot,Bands*Steps*Width)) return;
        const double Ease=1.-FMath::Pow(1.-T,2.7);
        const double Fade=1.-FMath::SmoothStep(.12,1.,T);
        const FVector Out=Up.Cross(Across);
        const auto Ink=bParry?FLinearColor(.055f,.63f,1.f):FLinearColor(1.f,.38f,.042f);
        const bool Block=Guard.IsValid();
        const double Press=FMath::SmoothStep(0.,.50,T);
        for (int J=0;J<Bands;++J)
        {
            // Two half-rims squeeze onto the face of the oak. On
            // a parry they part upward, the smaller streak following
            // the inside of the deflection. Leave the middle open.
            const double Depth=J==2?.63:J==1?.81:1.;
            const double Radius=Block?(J==2?29.+16.*Ease:54.-23.*Press):
                (bParry?27.+111.*Ease:42.-24.*Press+6.*T)*Depth;
            const double Sweep=Block?(J==2?4.6:2.73):bParry?(J==2?1.47:J==1?2.07:2.46):2.13;
            const double Phase=Block?((J==0?.19:J==1?3.33:-.28)+.36*Ease):
                bParry?(-1.33+1.54*Ease+(J==2?.72:J==1?.24:0.)):(J==1?1.41:-1.71);
            const FVector Horizontal=bParry?Across*.73-Out*.685:Across;
            const FVector Vertical=bParry?Up*.94+Out*.34:Up;
            for (int I=0;I<Steps;++I)
            {
                const double U=I/double(Steps-1);
                const double A=Phase+U*Sweep;
                const FVector Ray=Horizontal*FMath::Cos(A)+Vertical*FMath::Sin(A);
                const double Life=FMath::Sin(U*UE_DOUBLE_PI)*Fade;
                const double Rise=Block?(J==2?5.+27.*Ease:17.-11.*Press):
                    bParry?Radius*(.19+.2*Ease)+U*15.:4.-13.*Press;
                const FVector Center=Spot+Ray*Radius+Out*Rise;
                constexpr double Gap[]={-1.,-.60,-.39,-.27,-.11,-.036,.026,.08,.31};
                constexpr double Power[]={0.,.058,.16,.084,.29,.76,.85,.18,0.};
                const double Size=(Block?24.:J==2?11.:J==1?20.:bParry?36.:17.)*Life;
                const double Intensity=Block?(J==2?.42:.94):bParry?(J==2?.55:J==1?.6:1.):(J==2?0.:.83);
                for (int Q=0;Q<Width;++Q)
                {
                    const auto Hue=FMath::Lerp(Ink,FLinearColor::White,Q==6?.85f:Q==5?.44f:Q==2?.18f:.0f);
                    const auto Open=Out*((1.-FMath::Abs(U*2.-1.))*(Block?-1.12:.35));
                    Mesh.Put((J*Steps+I)*Width+Q,Center+(Ray+Open)*Gap[Q]*Size,Hue,
                        Power[Q]*Life*Intensity);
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
        if (Style==Leap && Edge)
        {
            // The release crosses the gap from the airborne steel to
            // the enemy. A distant proxy may still be on a prior move.
            const auto Point=Edge->GetComponentTransform().TransformPosition({0,0,72.});
            if (FVector::DistSquared(Point,P)<FMath::Square(585.)) From=Point;
        }
    }

    void Update(ACampState& State,double Now,bool Seen)
    {
        const bool Drop=Action==Heavy,SlashAcross=Action==Light4;
        const double Age=Now-Birth;
        const double T=Age/(Drop?.506:SlashAcross?.185:.153);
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
        const double Length=Drop?168.:SlashAcross?142.:112.;
        const FLinearColor Amber(1.f,Drop?.33f:.51f,.047f);
        for (int J=0;J<Strokes;++J)
        {
            const bool Bridge=J==0;
            const double Life=Bridge?1.-FMath::SmoothStep(.018,.097,Age):Fade*(J==2?.53:1.);
            const double Size=Bridge?24.:J==2?12.:Drop?31.:24.;
            const bool Plunging=Bridge && Action==Leap;
            const FVector Axis=Plunging?Right+Through*.42:Bridge?Right*.44+Up*.94:Across;
            for (int I=0;I<Steps;++I)
            {
                const double U=double(I)/(Steps-1),S=2.*U-1.;
                const double Tip=1.-S*S;
                FVector P;
                if (Bridge)
                    P=FMath::Lerp(From,Spot+Through*21.,U)+
                        (Plunging?(Right*18.+Through*23.):Up*3.)*Tip;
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
                    const auto Color=FMath::Lerp(Plunging?Tone(Leap):Amber,FLinearColor::White,(Q==3 || Q==4)?.78f:.06f);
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
    FWoodFlight Chips;
    FPressure Waves[3];
    FRimFlash Rims[3];
    FCleave Cuts[6];
    int Stone=0,Wave=0,Rim=0,Cut=0;
    FShard Pieces[Capacity];
#if !UE_BUILD_SHIPPING
    void CountVisible(int32& Quads,int32& Wisps) const
    {
        const auto& Colors=Mesh.Colors;
        for (int32 I=0;I+3<Colors.Num();I+=4)
            if (Colors[I].A || Colors[I+1].A || Colors[I+2].A || Colors[I+3].A)
            {
                ++Quads;
                if (Pieces[I/4].Wisp) ++Wisps;
            }
    }
#endif
    SwordFeedback::HeavySwing Swings[CampRules::Capacity+1];
    int Next=0;
    double End=-1;
    void Throw(FVector Position,FVector Forward,double Now,int Count,FLinearColor Hue,bool Slip,bool Directed=false,bool Shatter=false,bool Lingering=false)
    {
        FRandomStream R(int32(Now*1000)+Count*13);
        for (int I=0;I<Count;++I)
        {
            auto& P=Pieces[Next];
            Next=(Next+1)%Capacity;
            P.Birth=Now;
            P.Start=Position;
            P.Streak=.026;
            P.Hue=FMath::Lerp(Hue,FLinearColor::White,R.FRandRange(0.f,.74f));
            P.Wisp=Slip && I<44?uint8(I+1):0;
            if (P.Wisp)
            {
                P.Life=I<22?.302:.256;
                P.Velocity=Forward;
                P.Hue=FMath::Lerp(Hue,FLinearColor::White,I<22?.12f:.025f);
            }
            else if (Slip)
            {
                P.Life=R.FRandRange(.14,.29);
                P.Size=R.FRandRange(.76,1.52);
                P.Velocity=(R.VRand()-Forward*.72+FVector::UpVector*.49).GetSafeNormal()*R.FRandRange(210.,640.);
            }
            else if (Lingering && I%5==2)
            {
                // Stagger the spray through contact while the blade is held.
                // Reuse the same fixed pool and leave the first burst dense.
                P.Birth+=R.FRandRange(.112,.369);
                const auto Ray=(R.VRand()+Forward*.19+FVector::UpVector*.57).GetSafeNormal();
                P.Life=R.FRandRange(.142,.216);
                P.Streak=R.FRandRange(.035,.057);
                P.Velocity=Ray*R.FRandRange(717.,1160.);
                P.Size=R.FRandRange(1.48,2.42);
                P.Hue=FLinearColor(1.f,R.FRandRange(.30f,.65f),.034f);
            }
            else if (Shatter && I%4==0)
            {
                // A few hot needles break the silhouette on the first
                // frames. The slower embers continue to arc below them.
                const auto Ray=(R.VRand()+Forward*.34+FVector::UpVector*.41).GetSafeNormal();
                P.Life=R.FRandRange(.105,.196);
                P.Streak=R.FRandRange(.039,.076);
                P.Velocity=Ray*R.FRandRange(929.,1540.);
                P.Size=R.FRandRange(1.8,3.05);
                P.Hue=FLinearColor(1.f,R.FRandRange(.23f,.61f),.024f);
            }
            else if (Shatter && I%3==1)
            {
                const auto Ray=(R.VRand()+Forward*.5+FVector::UpVector*.64).GetSafeNormal();
                P.Hue=FMath::Lerp(Hue,FLinearColor::White,R.FRandRange(.02f,.24f));
                P.Life=R.FRandRange(.38,.64);
                P.Size=R.FRandRange(1.62,2.89);
                P.Velocity=Ray*R.FRandRange(372.,784.);
            }
            else if (Directed)
            {
                // A brief bright fan follows the cut. A few smaller embers
                // break away and drift back down under the same gravity.
                const bool Ember=I%4==0;
                const auto Ray=(R.VRand()*(Ember?.87:.54)+Forward*(Ember?.38:1.)+
                    FVector::UpVector*(Ember?.91:.15)).GetSafeNormal();
                P.Life=Ember?R.FRandRange(.235,.365):R.FRandRange(.078,.166);
                P.Size=Ember?R.FRandRange(.84,1.51):R.FRandRange(1.21,2.48);
                P.Velocity=Ray*(Ember?R.FRandRange(135.,323.):R.FRandRange(431.,925.));
            }
            else
            {
                P.Life=R.FRandRange(.096,.336);
                P.Size=R.FRandRange(.62,1.67);
                auto Ray=(R.VRand()+Forward*.35+FVector::UpVector*.27).GetSafeNormal();
                P.Velocity=Ray*R.FRandRange(245.,970.);
            }
            End=FMath::Max(End,P.Birth+P.Life);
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
    double Mastery=0.;
    FVector Spray=FVector::XAxisVector;
    const bool Shield=Kind==Ring || Kind==Catch;
    for (TActorIterator<ACamper> It(GetWorld());It;++It)
    {
        if (It->Slot!=OwnerSlot || !It->bInWood) continue;
        Local=It->IsLocallyControlled();
        if (Kind==Contact && It->Blade.Attacking()) Mastery=Flourish(**It);
        Push=FRotator(0,It->Blade.Facing,0).Vector();
        if (Kind==Contact)
        {
            // A hit at the centre of a large opaque trunk hides its own
            // sparks. Bring just the light out to the near side.
            for (const auto& Foe:Pack)
                if (Foe.Boss && FVector::DistSquared2D(At,Foe.Point)<FMath::Square(78.))
                {
                    const FVector To=At-It->GetActorLocation();
                    At-=To.GetSafeNormal2D()*FMath::Min(107.,.67*To.Size2D());
                    At.Z+=Style==Leap?84.:57.;
                    break;
                }
        }
        if (Strong || (Kind==Contact && Style==Leap))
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
    const bool Perfect=Kind==Skip && Style>0;
    if (Perfect) CampScenery::Play(*this,TEXT("SilverSlip"),At,.84f,1.f);
#if !UE_BUILD_SHIPPING
    if (Perfect && FParse::Param(FCommandLine::Get(),TEXT("CounterTrace")))
        UE_LOG(LogTemp,Display,TEXT("COUNTER_SLIP %d %d %d"),OwnerSlot,Style,int(Local));
    if (FParse::Param(FCommandLine::Get(),TEXT("SwordBare"))) return;
#endif
    if (!Sparks) Sparks=MakeShared<FBladeSparks>();
    if (CampRules::ValidSlot(OwnerSlot) && Sparks->Swings[OwnerSlot].Observe(Kind,Style,Now))
        GroundWake(At,Push,Now,true);
    if (Shield)
    {
        Sparks->Rims[Sparks->Rim].Begin(At,Normal,Now,Kind==Ring,Block);
        Sparks->Rim=(Sparks->Rim+1)%UE_ARRAY_COUNT(Sparks->Rims);
        Sparks->End=FMath::Max(Sparks->End,Now+.357);
        const bool bParry=Kind==Ring;
        Spray=bParry?Normal*.28+Normal.Cross(FVector::UpVector)*.66+FVector::UpVector:Normal*.36;
        const int Count=bParry?(Local?43:25):(Local?22:13);
        Sparks->Throw(At,Spray,Now,Count,bParry?FLinearColor(.12f,.74f,1.f):FLinearColor(1,.46f,.08f),false,true);
        return;
    }
    if (Jab)
    {
        Sparks->Rims[Sparks->Rim].Begin(Tip,Push,Now,false);
        Sparks->Rim=(Sparks->Rim+1)%UE_ARRAY_COUNT(Sparks->Rims);
    }
    else if (Strong || (Kind==Contact && Style==Leap))
    {
        Sparks->Cuts[Sparks->Cut].Begin(At,Edge,Push,Now,Style);
        Sparks->Cut=(Sparks->Cut+1)%UE_ARRAY_COUNT(Sparks->Cuts);
    }
    const auto Hue=Perfect?FLinearColor(.06f,1.f,.73f):Kind==Skip?FLinearColor(.35f,.53f,.44f):Kind==Bruise?FLinearColor(.94f,.19f,.09f):
        FLinearColor(1.f,Strong?.42f:.59f,.068f);
    const int Extra=FMath::RoundToInt32(Mastery*(Local?19.:8.));
    const int Count=Perfect?(Local?58:48):Kind==Skip?7:Strong?(Local?40:22)+Extra:(Local?21:13)+Extra;
    Sparks->Throw(At,Spray,Now,Count,Hue,Perfect,Kind==Contact,Strong,Strong && Style==Heavy);
    if (Strong && !Jab)
    {
        Sparks->Chips.Break(At,Spray,Now,Local?18:10);
        Sparks->End=FMath::Max(Sparks->End,Sparks->Chips.End);
    }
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
    Light.Chips.Update(*this,Now,bWoodView);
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
            // Two curved leaves peel away from the place the enemy
            // missed. Only the host-confirmed counter window earns
            // this flash. Keep it clear of the rolling silhouette.
            const bool Inner=P.Wisp>22;
            const int Half=(P.Wisp-1)%22;
            // Grow along the actual roll. A camera orbit can turn
            // the ribbon edge-on but cannot reverse the stroke.
            const auto Back=-P.Velocity.GetSafeNormal2D(UE_SMALL_NUMBER,FVector::XAxisVector);
            const auto Side=FVector::UpVector.Cross(Back);
            const double Drift=1.-Fade*Fade;
            const double Length=(Inner?.76:1.)*(93.+94.*Drift);
            const auto Lead=Back*Length+Side*((Inner?-1.:1.)*(46.+23.*Drift))+FVector(0,0,11.);
            const auto Curl=FVector::UpVector*(Inner?-12.-23.*Drift:27.+34.*Drift)+
                Side*(Inner?-22.:31.);
            const auto Strip=[&](int Core,int Rim,double Along)
            {
                const double Shape=4.*Along*(1.-Along);
                const auto Tangent=Lead+Curl*(4.-8.*Along);
                const auto Across=F.Cross(Tangent).GetSafeNormal(UE_SMALL_NUMBER,R)*(Half<11?1.:-1.);
                const auto Center=P.Start+Lead*Along+Curl*Shape+FVector(0,0,25.*Drift-8.);
                const auto Edge=Center+Across*((Half<11?15.:6.)*(Inner?.79:1.)*Shape*Fade);
                Light.Mesh.Put(Core,Center,P.Hue,Shape*Fade*(Inner?.81:1.));
                Light.Mesh.Put(Rim,Edge,P.Hue,0.);
            };
            const int Segment=(P.Wisp-1)%11;
            Strip(K,K+1,Segment/11.);
            Strip(K+3,K+2,(Segment+1)/11.);
            continue;
        }
        const auto Mid=P.Start+P.Velocity*T-FVector(0,0,740.*T*T);
        const auto Length=(P.Velocity-FVector(0,0,1480.*T))*(P.Streak*Fade);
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
#if !UE_BUILD_SHIPPING
    if (FParse::Param(FCommandLine::Get(),TEXT("CounterTrace")) && Light.Mesh.Component->IsVisible())
    {
        int32 Quads=0,Wisps=0;
        Light.CountVisible(Quads,Wisps);
        if (Wisps>0) UE_LOG(LogTemp,Display,TEXT("COUNTER_MESH %d"),Wisps);
    }
#endif
}

#if !UE_BUILD_SHIPPING
// Called by the sword review on the game thread after all actors update.
// Count visible components separately from nontransparent quads in the
// shared mesh. An allocated component is allowed to stay in the pool.
void TrackSwordLight(int32 Frame,const FBladeWake* Trail,const FBladeSparks* Effects)
{
    const auto Shown=[](const auto& Part) { return Part.IsValid() && Part->IsVisible(); };
    int32 Strips=0,Echoes=0,Sheet=0,Quads=0,Wisps=0,Stones=0,Guards=0,Parries=0,Cuts=0,Waves=0,Slams=0,Lamps=0;
    if (Trail && Shown(Trail->Mesh.Component))
    {
        // Width of the rendered wash, measured from a blue thread to
        // the white rim in the same column. Ignore its transparent tail.
        const auto& SheetMesh=Trail->Mesh;
        double Width=0.;
        for (int X=0;X<Columns;++X)
        {
            const int Inner=X*Rows+4,Outer=X*Rows+12;
            if (SheetMesh.Colors[Inner].A<16 || SheetMesh.Colors[Outer].A<68) continue;
            Width=FMath::Max(Width,FVector::Dist(SheetMesh.Positions[Inner],SheetMesh.Positions[Outer]));
        }
        UE_LOG(LogTemp,Display,TEXT("SWORD_WIDTH %d %d %.3f"),Frame,Trail->LastMove,Width);
    }
    if (Trail)
    {
        Strips=Shown(Trail->Mesh.Component)+Shown(Trail->Bevel.Component);
        for (const auto& Pose:Trail->Poses)
            Echoes+=Shown(Pose.Skin)+Shown(Pose.Clothes);
    }
    if (Effects)
    {
        Sheet=Shown(Effects->Mesh.Component);
        if (Sheet) Effects->CountVisible(Quads,Wisps);
        if (Shown(Effects->Chips.Mesh.Component))
        {
            ++Stones;
            int Leaves=0,Bark=0;
            const auto& Flight=Effects->Chips;
            for (int I=0;I<FWoodFlight::Count;++I)
            {
                const int J=I*FWoodFlight::Corners;
                if (FVector::DistSquared(Flight.Mesh.Positions[J],Flight.Mesh.Positions[J+1])<1.) continue;
                if (Flight.Chips[I].Leaf) ++Leaves;
                else ++Bark;
            }
            UE_LOG(LogTemp,Display,TEXT("SWORD_FLAKES %d %d %d"),Frame,Leaves,Bark);
        }
        for (const auto& P:Effects->Stones) Stones+=Shown(P.Piece);
        for (const auto& P:Effects->Rims)
            if (Shown(P.Mesh.Component))
            {
                if (P.bParry) ++Parries;
                else ++Guards;
                // Measure the bright part on the evaluated mesh, in
                // shield space. Exclude the jab and transparent edges.
                if (P.bParry || P.Guard.IsValid())
                {
                    double Range=0.;
                    const FVector Origin=P.Spot-P.Mesh.Component->GetComponentLocation();
                    for (int I=0;I<P.Mesh.Positions.Num();++I)
                        if (P.Mesh.Colors[I].A>=64)
                            Range=FMath::Max(Range,FVector::DistSquared(Origin,P.Mesh.Positions[I]));
                    UE_LOG(LogTemp,Display,TEXT("SWORD_RIM %d %d %.2f"),Frame,int(P.bParry),FMath::Sqrt(Range));
                }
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
