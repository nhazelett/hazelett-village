#include "Camp.h"
#include "CampScenery.h"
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
    bool Ring=false;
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
    FImpression Poses[3];
    double Stamp=-1;
    int Write=0;
    TArray<FEdgeSample,TInlineAllocator<26>> History;
    int LastMove=0;
    double LastStart=-1;
    int Cues=0;

    void Sweep(ACamper& Player,const FBladePose& Frame,const FTransform& Sword,double Now)
    {
        const bool Swinging=Swing(Frame.Move);
        const bool SweepNow=Swinging || Frame.Move==Guard;
        const auto& Move=Moves[Frame.Move];
        const auto Origin=Sword.GetLocation();
        const bool Fast=(Frame.Move==Leap && Frame.Time>.172 && Frame.Time<.83) ||
            (Frame.Move==Dash && Frame.Time<.16) || (Frame.Move==ReturnCut && Frame.Time<.172);
        if (Fast && Now-Stamp>=.052)
        {
            Poses[Write].Take(Player,Now);
            Write=(Write+1)%3;
            Stamp=Now;
        }
        const double Separation=FMath::Clamp(double(Frame.Travel)/310.,.0,1.);
        for (auto& P:Poses) P.Fade(Now,(Frame.Move==Leap?.43:.92)*(.46+.54*Separation));
        if (LastMove!=Frame.Move || Frame.Start!=LastStart)
        {
            Cues=0;
            LastMove=Frame.Move;
            if (History.Num() && Now-History.Last().At>.038) History.Reset();
        }
        LastStart=Frame.Start;
        double Power=0;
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
                const double Age=Frame.Time-Move.Contact(N);
                const bool Wide=Frame.Move==Heavy || Frame.Move==Leap || Frame.Move==Light4;
                const double Before=Wide?.163:.103;
                const double Flash=FMath::SmoothStep(-Before,-.018,Age)*(1.-FMath::SmoothStep(.024,Wide?.147:.098,Age));
                Power=FMath::Max(Power,Flash);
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
            const double Fade=Life*FMath::Lerp(P.Power,Q.Power,Mix)*FMath::SmoothStep(0.,.028,T-First);
            const auto Tint=FMath::Lerp(P.Color,Q.Color,float(Mix));
            // Fine white cutting edge, a space, then two much fainter parallel threads.
            constexpr double Along[]={.13,.38,.61,.676,.692,.802,.862,.89,.969,.987,1.004};
            constexpr double Value[]={0.,.013,.042,.017,.118,.046,.133,.062,.20,.85,0.};
            for (int Y=0;Y<Rows;++Y)
            {
                const double D=81.45*(1.-(1.-Along[Y])*(.27+.73*Life));
                const auto Color=FMath::Lerp(Tint,FLinearColor::White,Y==9?.64f:Y==6?.21f:.0f);
                Mesh.Put(X*Rows+Y,Hand+Axis*D,Color,Fade*Value[Y]);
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
    Wake->Sweep(*this,Frame,Frame.Sword*GetMesh()->GetComponentTransform(),Stage->StageTime());
}

void ACamper::HideWake()
{
    if (Wake)
    {
        Wake->History.Reset();
        Wake->Mesh.Hide();
        Wake->LastMove=0;
        for (auto& P:Wake->Poses) P.Hide();
    }
}

namespace
{
// A short hot edge runs across the shield in its impact plane. Only a
// successful parry throws the long rising crescent and the smaller return.
// The contact stays in the world as the player's arm sweeps away.
struct FRimFlash
{
    FLitStrip Mesh;
    FVector Spot=FVector::ZeroVector,Across=FVector::XAxisVector,Up=FVector::ZAxisVector;
    double Birth=-10.;
    bool bParry=false;

    void Begin(FVector P,FVector Normal,double Now,bool Turned)
    {
        Spot=P;
        Birth=Now;
        bParry=Turned;
        Across=Normal.Cross(FVector::UpVector).GetSafeNormal(UE_SMALL_NUMBER,FVector::XAxisVector);
        Up=Across.Cross(Normal);
    }

    void Update(ACampState& State,double Now,bool Seen)
    {
        const double T=(Now-Birth)/(bParry?.286:.166);
        if (!Seen || T<0. || T>=1.)
        {
            Mesh.Hide();
            return;
        }
        constexpr int Bands=2,Steps=49,Width=5;
        if (!Mesh.Create(State,Spot,Bands*Steps*Width)) return;
        const double Ease=1.-FMath::Pow(1.-T,2.7);
        const double Fade=1.-FMath::SmoothStep(.08,1.,T);
        const FVector Out=Up.Cross(Across);
        const FLinearColor Gold(1.f,bParry?.58f:.29f,bParry?.115f:.048f);
        for (int J=0;J<Bands;++J)
        {
            const double Radius=(bParry?17.+84.*Ease:13.+35.*Ease)*(J?.78:1.);
            const double Sweep=bParry?(J?1.64:2.16):2.13;
            const double Phase=bParry?(-1.15+1.37*Ease+(J?.54:0.)):(J?1.41:-1.71);
            const FVector Horizontal=bParry?Across*.85-Out*.53:Across;
            const FVector Vertical=bParry?Up*.96+Out*.28:Up;
            for (int I=0;I<Steps;++I)
            {
                const double U=I/double(Steps-1);
                const double A=Phase+U*Sweep;
                const FVector Ray=Horizontal*FMath::Cos(A)+Vertical*FMath::Sin(A);
                const double Life=FMath::Sin(U*UE_DOUBLE_PI)*Fade;
                const FVector Center=Spot+Ray*Radius+Out*(Radius*(.12+.32*Ease));
                constexpr double Gap[]={-1.,-.26,-.036,.045,.28};
                constexpr double Power[]={0.,.079,.69,.24,0.};
                const double Size=(J?14.:28.)*Life;
                for (int Q=0;Q<Width;++Q)
                {
                    const auto Hue=FMath::Lerp(Gold,FLinearColor::White,Q==2?(bParry?.78f:.43f):.0f);
                    Mesh.Put((J*Steps+I)*Width+Q,Center+Ray*Gap[Q]*Size,Hue,
                        Power[Q]*Life*(bParry?1.:.62)*(J?.63:1.));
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
    FVector Spot=FVector::ZeroVector;
    bool Slam=false;
    double At=-10;

    void Begin(ACampState& State,FVector P,double Now,bool Strong)
    {
        At=Now;
        Spot=P;
        Slam=Strong;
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
        Glow->SetAttenuationRadius(Slam?348:212);
        Glow->SetLightColor(Slam?FLinearColor(1.f,.32f,.042f):FLinearColor(.09f,.81f,.71f));
        Glow->SetVisibility(true);
    }

    void Update(ACampState& State,double Now,bool Seen)
    {
        const double Age=Now-At;
        const double U=Age/(Slam?.478:.32);
        if (!Seen || U<0. || U>=1.)
        {
            Mesh.Hide();
            if (Glow.IsValid() && Glow->IsVisible()) Glow->SetVisibility(false);
            return;
        }
        const double Fade=1.-FMath::SmoothStep(.06,1.,U);
        if (Glow.IsValid()) Glow->SetIntensity((Slam?4260.f:1250.f)*(1.-FMath::SmoothStep(.0,.57,U)));
        constexpr int Rings=2,Sections=76,Points=6;
        if (!Mesh.Create(State,Spot,Rings*Sections*Points)) return;
        const auto Hue=Slam?FLinearColor(1.f,.385f,.039f):FLinearColor(.078f,.86f,.78f);
        for (int J=0;J<Rings;++J)
        {
            const double Radius=13.+(1.-FMath::Pow(1.-U,2.6))*(Slam?198.:106.)*(J==0?1.:.733);
            for (int I=0;I<Sections;++I)
            {
                const double A=2.*UE_DOUBLE_PI*I/Sections;
                const double Wave=.53+.23*FMath::Cos(A*7.+U)+.19*FMath::Sin(A*19.-3.*U);
                const double Life=Fade*(J==0?1.:Wave*Wave)*(Slam?1.:.43);
                const double Spread=Fade*(J==0?34.:47.)*(.82+.36*Wave);
                const FVector Out(FMath::Cos(A),FMath::Sin(A),0);
                const FVector Center=Spot+Out*(Radius+Wave*(J==0?2.:14.));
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
    int Stone=0,Wave=0,Rim=0;
    FShard Pieces[Capacity];
    int Next=0;
    double End=-1;
    void Throw(FVector Position,FVector Forward,double Now,int Count,FLinearColor Hue,bool Halo)
    {
        FRandomStream R(int32(Now*1000)+Count*13);
        for (int I=0;I<Count;++I)
        {
            auto& P=Pieces[Next];
            Next=(Next+1)%Capacity;
            P.Birth=Now;
            P.Start=Position;
            P.Hue=FMath::Lerp(Hue,FLinearColor::White,R.FRandRange(0.f,.74f));
            P.Ring=Halo && I<22;
            if (P.Ring)
            {
                P.Life=.192;
                const double A=2.*UE_DOUBLE_PI*I/22.;
                P.Velocity=FVector(FMath::Cos(A),FMath::Sin(A),0);
                P.Size=1.32;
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
    FVector Center=At+Push*(Slam?134.:0.);
    Center.Z=3.;
    Dirt.Waves[Dirt.Wave].Begin(*this,Center,Now,Slam);
    Dirt.Wave=(Dirt.Wave+1)%3;
    FRandomStream Stream(int32(Now*1000.));
    const TCHAR* Clay[]={TEXT("71442c"),TEXT("8c6039"),TEXT("4d402c"),TEXT("bd8a49")};
    for (int I=0;I<(Slam?22:9);++I)
    {
        auto& P=Dirt.Stones[Dirt.Stone];
        Dirt.Stone=(Dirt.Stone+1)%34;
        if (!P.Piece.IsValid()) P.Piece=CampScenery::Shape(*this,TEXT("Cube"),Center,
            FVector(.01),Clay[I%4],FRotator::ZeroRotator,false);
        const FVector Ray=FRotator(0,Stream.FRandRange(0.,360.),0).Vector();
        P.At=Now;
        P.Size=Stream.FRandRange(.037,.117)*(Slam?1.:.46);
        P.From=Center+Ray*Stream.FRandRange(15.,39.);
        P.Impulse=Ray*Stream.FRandRange(146.,342.)+FVector(0,0,Stream.FRandRange(178.,471.));
        if (!Slam) P.Impulse*=.68;
        P.Life=P.Impulse.Z/920.+.102;
        P.Piece->SetVisibility(true);
        P.Update(Now,true);
    }
    Dirt.End=FMath::Max(Dirt.End,Now+.72);
    Dirt.Throw(Center+FVector(0,0,9),FVector::UpVector,Now,Slam?32:11,
        Slam?FLinearColor(1.f,.44f,.086f):FLinearColor(.12f,.79f,.64f),false);
    if (Slam) CampScenery::Play(*this,TEXT("BoughCrack"),Center,.59f,.64f);
}

void ACampState::Burst(FVector At,uint8 Kind,int32 OwnerSlot,int32 Style)
{
    using namespace BladeRules;
    const bool Slam=Kind==Slash && Style==Heavy;
    if (!Slam && Kind!=Contact && Kind!=Catch && Kind!=Ring && Kind!=Skip && Kind!=Scatter && Kind!=Bruise) return;
    const double Now=StageTime();
    FVector Push=FVector::XAxisVector,Normal=Push;
    const bool Shield=Kind==Ring || Kind==Catch;
    for (TActorIterator<ACamper> It(GetWorld());It;++It)
    {
        if (It->Slot!=OwnerSlot || !It->bInWood) continue;
        Push=FRotator(0,It->Blade.Facing,0).Vector();
        if (Shield)
        {
            Normal=Push;
            At+=Push*67.+FVector(0,0,9);
            if (It->ShieldMesh && It->ShieldMesh->IsVisible() && It->ShieldMesh->GetAttachParent()==It->GetMesh())
            {
                const auto& Disc=It->ShieldMesh->GetComponentTransform();
                Normal=Disc.GetUnitAxis(EAxis::Y);
                At=Disc.GetLocation()+Normal*5.-Disc.GetUnitAxis(EAxis::Z)*13.;
            }
        }
        if (!Slam && Kind!=Scatter) It->BladeImpact(Kind,uint8(Style),Now);
        break;
    }
    if (Slam) { GroundWake(At,Push,Now,true); return; }
    const bool Strong=Kind==Contact && (Style==Heavy || Style==Light4 || Style==Riposte);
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
    if (Shield)
    {
        Sparks->Rims[Sparks->Rim].Begin(At,Normal,Now,Kind==Ring);
        Sparks->Rim=(Sparks->Rim+1)%UE_ARRAY_COUNT(Sparks->Rims);
        const bool bParry=Kind==Ring;
        const FVector Spray=Normal+(bParry?(Normal.Cross(FVector::UpVector)+FVector::UpVector)*2.:FVector::ZeroVector);
        Sparks->Throw(At,Spray,Now,bParry?48:19,bParry?FLinearColor(1,.67f,.13f):FLinearColor(1,.32f,.08f),false);
        return;
    }
    const auto Hue=Kind==Skip?FLinearColor(.11f,.99f,.84f):Kind==Bruise?FLinearColor(.94f,.19f,.09f):
        Kind==Contact && !Strong?Tone(Style):FLinearColor(1.f,.55f,.069f);
    Sparks->Throw(At,Push,Now,Kind==Skip?41:Strong?42:22,Hue,Kind==Skip);
}

void ACampState::UpdateSparks(double Now)
{
    if (!Sparks) return;
    auto& Light=*Sparks;
    for (auto& P:Light.Stones) P.Update(Now,bWoodView);
    for (auto& Flash:Light.Rims) Flash.Update(*this,Now,bWoodView);
    for (auto& Ring:Light.Waves) Ring.Update(*this,Now,bWoodView);
    auto* PC=GetWorld()->GetFirstPlayerController();
    if (!bWoodView || Now>Light.End || !PC || !PC->PlayerCameraManager)
    {
        Light.Mesh.Hide();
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
        FVector Mid,Length,Width;
        if (P.Ring)
        {
            const auto Ray=R*P.Velocity.X+U*P.Velocity.Y;
            const double Radius=25.+64.*(1.-Fade*Fade);
            Mid=P.Start+Ray*Radius;
            Width=Ray*(P.Size*Fade);
            Length=FVector::CrossProduct(F,Ray)*(Radius*.17);
        }
        else
        {
            Mid=P.Start+P.Velocity*T-FVector(0,0,740.*T*T);
            Length=(P.Velocity-FVector(0,0,1480.*T))*(.026*Fade);
            Width=FVector::CrossProduct(F,Length).GetSafeNormal()*(P.Size*Fade);
        }
        Light.Mesh.Put(K,Mid-Length,P.Hue,0.);
        Light.Mesh.Put(K+1,Mid+Width,P.Hue,Fade*Fade);
        Light.Mesh.Put(K+2,Mid+Length,P.Hue,P.Ring?0.:Fade*.38);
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
