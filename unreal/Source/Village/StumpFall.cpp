#include "StumpFall.h"
#include "Camp.h"
#include "CampScenery.h"
#include "ProceduralMeshComponent.h"

namespace
{
using namespace OldStump;
using StumpMotion::Ease;
const FVector Up=FVector::UpVector;
}

// Reuse two small meshes for all the roots. The opaque one catches
// the same light as the tree. Only sap and the moving edge add light.
bool OldStump::FRootSurface::Begin(AActor& Owner,FVector Base,UMaterialInterface* Bark)
{
    if (!Checked)
    {
        Checked=true;
        auto* Material=Bark?Bark:CampScenery::Shader(TEXT("M_SwordWake"));
        if (!Material) return false;
        auto* Part=NewObject<UProceduralMeshComponent>(&Owner);
        Part->SetCanEverAffectNavigation(false);
        Part->SetCollisionEnabled(ECollisionEnabled::NoCollision);
        Part->SetGenerateOverlapEvents(false);
        Part->SetCastShadow(Bark!=nullptr);
        Part->SetTranslucentSortPriority(2);
        Part->SetMaterial(0,Material);
        Center=Base;
        Part->SetWorldLocation(Center);
        Part->RegisterComponent();
        Mesh=Part;
    }
    if (Mesh.IsValid() && Bark && Mesh->GetMaterial(0)!=Bark) Mesh->SetMaterial(0,Bark);
    At=0;
    return Mesh.IsValid();
}

void OldStump::FRootSurface::Put(FVector Position,FVector Normal,FLinearColor Tint,double Alpha)
{
    Tint.A=float(FMath::Clamp(Alpha,0.,1.));
    if (!Ready)
    {
        Vertices.AddUninitialized();
        Normals.AddUninitialized();
        Colors.AddUninitialized();
    }
    Vertices[At]=Position-Center;
    Normals[At]=Normal;
    Colors[At++]=Tint.ToFColor(false);
}

void OldStump::FRootSurface::Wood(FVector Position,FVector Normal,double U,double V)
{
    if (!Ready) UV.AddUninitialized();
    UV[At]={U,V};
    Put(Position,Normal,FLinearColor::White);
}

void OldStump::FRootSurface::Quad(int A,int B,int C,int D)
{
    if (!Ready) Indices.Append({A,B,C,A,C,D});
}

void OldStump::FRootSurface::End()
{
    check(At==Vertices.Num());
    if (Ready) Mesh->UpdateMeshSection(0,Vertices,Normals,UV,Colors,{});
    else
    {
        Mesh->CreateMeshSection(0,Vertices,Indices,Normals,UV,Colors,{},false);
        Ready=true;
        Indices.Empty();
    }
    if (!Mesh->IsVisible()) Mesh->SetVisibility(true);
}

void OldStump::FRootSurface::Hide()
{
    if (Mesh.IsValid() && Mesh->IsVisible()) Mesh->SetVisibility(false);
}

void OldStump::Leaf(FRootSurface& Bark,FVector P,FVector D,FVector Across,double Length)
{
    const FVector Normal=D.Cross(Across).GetSafeNormal(1.e-6,Up);
    const int K=Bark.At;
    const FVector Mid=P+D*(.47*Length),Edge=Across*(.23*Length);
    Bark.Wood(P,Normal,.232,.448);
    Bark.Wood(Mid-Edge,Normal,.223,.461);
    Bark.Wood(P+D*Length,Normal,.241,.484);
    Bark.Wood(Mid+Edge,Normal,.245,.463);
    Bark.Wood(Mid+Normal*(.091*Length),Normal,.232,.464);
    if (!Bark.Ready)
        for (int I=0;I<4;++I) Bark.Indices.Append({K+4,K+I,K+(I+1)%4});
}

void OldStump::Spark(FRootSurface& Sap,FVector Center,FVector X,FVector Z,FLinearColor Color,double Opacity)
{
    const int K=Sap.At;
    Sap.Put(Center,Up,Color,Opacity);
    for (int J=0;J<10;++J)
    {
        const double A=J*(UE_DOUBLE_PI/5.);
        Sap.Put(Center+X*FMath::Cos(A)+Z*FMath::Sin(A),Up,Color,0.);
        if (!Sap.Ready) Sap.Indices.Append({K,K+1+J,K+1+(J+1)%10});
    }
}

void OldStump::FStumpFall::Observe(ACampState& State,const FThorn& T,const FTransform& Trunk,
    double Now,double Finish)
{
    const int Before=Skin.Lost;
    const int Count=Skin.Observe(T.Life,T.MaxLife());
    if (Before>Skin.Lost)
    {
        Hide();
        Skin.Observe(T.Life,T.MaxLife());
    }
    if (Count)
    {
        for (int I=Before;I<Skin.Lost;++I)
            Chip[I]={Trunk,Now};
        CampScenery::Play(State,TEXT("BoughCrack"),T.Point,.79f,1.17f-.13f*Skin.Lost);
#if !UE_BUILD_SHIPPING
        if (FParse::Param(FCommandLine::Get(),TEXT("SwordTrace")))
            UE_LOG(LogTemp,Display,TEXT("STUMP_SHED %d %d %d %.4f"),T.Life,Before,Skin.Lost,Now);
#endif
    }
    if (!Fallen && !T.Life && Finish>=StumpMotion::Splinter)
    {
        Fallen=true;
        CampScenery::Play(State,TEXT("BoughCrack"),T.Point,.94f,.49f);
        CampScenery::Play(State,TEXT("LeafScatter"),T.Point,.79f,.81f);
#if !UE_BUILD_SHIPPING
        if (FParse::Param(FCommandLine::Get(),TEXT("SwordTrace")))
            UE_LOG(LogTemp,Display,TEXT("STUMP_FALL %.4f %.4f"),Now,Finish);
#endif
    }
}

FVector OldStump::OnFloor(FVector Start,FVector Speed,double Floor,double Age)
{
    // One low bounce off the bed of needles, then the piece settles.
    const double Drop=FMath::Max(0.,Start.Z-Floor);
    const double Hit=(Speed.Z+FMath::Sqrt(Speed.Z*Speed.Z+1960.*Drop))/980.;
    const double T=FMath::Min(Hit,Age),After=FMath::Clamp(Age-Hit,0.,.46);
    const FVector V(Speed.X,Speed.Y,0.);
    const double Upward=.24*(980.*Hit-Speed.Z);
    const double Bounce=FMath::Max(0.,Upward*After-490.*After*After);
    return Start+V*(T+.41*After*(1.-After/.92))+Up*(T*(Speed.Z-490.*T)+Bounce);
}

namespace
{
// Three different places on the same sculpt. Peel off a plate
// above each shoulder and the long knot down the middle of the crown.
FVector Grain(int I,double U)
{
    const double Angle=(I==0?-51.+16.*U:I==1?47.+24.*U:4.-11.*U)+5.*FMath::Sin(8.*U+I);
    const FVector Out=FRotator(0,90.-Angle,0).Vector();
    const double Z=(I==0?18.:I==1?20.:48.)+U*(I==0?42.:I==1?47.:18.);
    const double Radius=I==0?32.+6.*(1.-U)+12.*(1.-Ease(0.,.31,U)):
        I==1?36.+16.*(1.-Ease(.28,.60,U)):27.+5.*(1.-U);
    return Out*Radius+Up*Z;
}

void Split(FRootSurface& Wood,FRootSurface& Glow,const FTransform& Trunk,FVector Base,
    const FChip& Chip,int I,bool Broken,double Scale,double Now)
{
    const double Age=FMath::Clamp(Now-Chip.At,0.,1.46);
    const double Weight=Broken?1.-Ease(.86,1.46,Age):Scale;
    const FTransform& Start=Broken?Chip.From:Trunk;
    const FVector Mid=Start.TransformPosition(Grain(I,.52));
    const FVector Out=(Mid-Start.GetLocation()).GetSafeNormal2D(1.e-5,FVector::ForwardVector);
    const double Sign=I==0?-1.:1.;
    const FVector Across=Up.Cross(Out)*Sign;
    const FVector Velocity=Out*(226.+I*33.)+Across*133.+Up*(262.+I*26.);
    const double Time=Broken?Age:0.;
    const FVector Center=OnFloor(Mid,Velocity,Base.Z+13.,Time);
    const FQuat Spin=FQuat(Across,Time*6.8)*FQuat(Out,Sign*Time*4.2);
    const FLinearColor Honey(1.f,.48f,.048f),Cream(1.f,.82f,.37f);
    const double Sap=Broken?(.081+.54*(1.-Ease(.16,.84,Age)))*Scale:0.;
    constexpr int Rings=12,Faces=7;
    for (int J=0;J<=Rings;++J)
    {
        const double U=J/double(Rings);
        const FVector P=Grain(I,U);
        const FVector Anchor=Start.TransformPosition(P);
        const FVector Core=Center+Spin.RotateVector(Anchor-Mid)*Weight;
        const FVector Axis=Spin.RotateVector(Out);
        const FVector Side=Spin.RotateVector(Across)*Sign;
        const double Tear=FMath::Sin(137.*J+I*31.);
        const double Width=(I==2?16.:25.)*(.78+.13*Tear)*Weight*
            (.066+.934*Ease(0.,.21,U)*(1.-Ease(.72,1.,U)));
        const int K=Wood.At;
        for (int L=0;L<Faces;++L)
        {
            const double A=L*(2.*UE_DOUBLE_PI/Faces);
            const FVector Normal=Side*FMath::Sin(A)+Axis*FMath::Cos(A);
            Wood.Wood(Core+Normal*Width,Normal,.116+.075*L/Faces,.322+.115*U);
            if (J)
            {
                const int N=K+L,R=K+(L+1)%Faces;
                Wood.Quad(N-Faces,N,R,R-Faces);
            }
        }
        // The scar stays with the living tree while the slab turns in the air.
        const FVector Surface=Trunk.TransformPosition(P);
        const FVector Facing=(Surface-Trunk.GetLocation()).GetSafeNormal2D(1.e-5,Out);
        const FVector Tangent=Up.Cross(Facing);
        const FVector Line=Surface+Facing*8.+Tangent*(Tear*5.);
        const double Razor=Scale*(.4+FMath::Sin(U*UE_DOUBLE_PI)*3.);
        const int S=Glow.At;
        for (int L=-2;L<=2;++L)
        {
            Glow.Put(Line+Tangent*(Razor*(L==0?0.:L*FMath::Abs(L))),Facing,
                L==0?Cream:Honey,Sap*(L==0?1.:FMath::Abs(L)==1?.36:0.));
            if (J && L<2) Glow.Quad(S+L-3,S+L+2,S+L+3,S+L-2);
        }
    }
    // Slivers of the same bark follow a shallower arc than the main piece.
    for (int J=0;J<9;++J)
    {
        const FVector Dir=Out.RotateAngleAxis(J*139.,Up);
        const FVector Tip=OnFloor(Mid,Velocity*.61+Dir*167.+Up*(35.*J),Base.Z+6.,Time);
        const double Size=Broken?Weight:0.;
        const FVector D=(Spin.RotateVector(Dir)+Up*.68).GetSafeNormal();
        Leaf(Wood,Tip,D,Spin.RotateVector(Up.Cross(Dir)),(17.+3.*J)*Size);
        Spark(Glow,Tip,Dir*4.,Up*8.,Honey,.48*Size*(1.-Ease(.17,.68,Time)));
    }
}
// A hand-sized wedge of bark, split along the grain.
void Wedge(FRootSurface& Dust,FVector Center,FVector Long,FVector Wide,double Length)
{
    const FVector Normal=Long.Cross(Wide).GetSafeNormal(1.e-5,Up);
    const FVector Tip=Long*Length,Edge=Wide*(Length*.28);
    const int K=Dust.At;
    Dust.Wood(Center-Tip*.66,Normal,.149,.433);
    Dust.Wood(Center-Edge,Normal,.108,.4);
    Dust.Wood(Center+Tip*.41-Edge*.57,Normal,.12,.315);
    Dust.Wood(Center+Tip*.54+Edge*.29,Normal,.143,.31);
    Dust.Wood(Center+Edge,Normal,.174,.38);
    Dust.Wood(Center+Normal*(.26*Length),Normal,.14,.37);
    Dust.Wood(Center-Normal*(.12*Length),-Normal,.18,.39);
    if (!Dust.Ready)
        for (int J=0;J<5;++J)
        {
            const int A=K+J,B=K+(J+1)%5;
            Dust.Indices.Append({K+5,A,B,K+6,B,A});
        }
}
}

void OldStump::FStumpFall::Hide()
{
    Skin={};
    Fallen=false;
    for (auto& Splinter:Chip) Splinter=FChip{};
    Dust.Hide();
    Sun.Hide();
}

void OldStump::FStumpFall::Draw(FRootSurface& Bark,FRootSurface& Sap,const FTransform& Trunk,
    FVector Base,double Spread,double Now) const
{
    for (int I=0;I<3;++I)
        Split(Bark,Sap,Trunk,Base,Chip[I],I,I<Skin.Lost,Spread,Now);
}

void OldStump::FStumpFall::Shower(ACampState& State,FVector Base,UMaterialInterface* Material,double Finish)
{
    // Separate buffers appear only for the finish. Neither the flare nor
    // the long drifting leaves consume draw calls during the fight.
    if (Finish<=0. || !Material || !Sun.Begin(State,Base) || !Dust.Begin(State,Base,Material))
    {
        Sun.Hide();
        Dust.Hide();
        return;
    }
    const double T=(Finish-StumpMotion::Splinter)*StumpMotion::FallTime;
    const double Burst=StumpMotion::Bloom(Finish);
    const double Land=StumpMotion::Collapse(Finish);
    const FVector Heart=Base+Up*(243.-Land*203.);
    const FLinearColor Honey(1,.51f,.065f),Cream(1,.87f,.46f),Lime(.49f,.81f,.11f);
    const FVector Spread(1.,0.,0.),Right(0.,1.,0.);
    for (const auto& X:{Spread,Right})
    {
        Spark(Sun,Heart,X*186.,Up*195.,Honey,.28*Burst);
        Spark(Sun,Heart,X*86.,Up*132.,Cream,.68*Burst);
    }
    // Tapered shafts of sunlight fan out between the plates.
    for (int J=0;J<17;++J)
    {
        const double A=J*137.51+13.*T;
        const FVector Way=FRotator(0,A,0).Vector();
        const FVector Along=(Way+Up*(.25+FMath::Pow(.5+.47*FMath::Cos(31.*J),3.)*3.8)).GetSafeNormal();
        const double Appear=Ease(-.56+.023*J,-.09+.012*J,T);
        const double Grow=Appear*(1.-Ease(.17,.88-.012*J,T));
        const double Alpha=Grow*(.67+.21*FMath::Sin(81.*J+11.*T));
        const double Reach=(333.+.93*(J*317%233))*(.62+.38*Grow);
        const FVector Side=Up.Cross(Way);
        for (const FVector& Axis:{Side,Along.Cross(Side)})
        {
            for (int K=0;K<=6;++K)
            {
                const double U=K/6.;
                const FVector P=Heart+Along*(U*Reach);
                const FVector W=Axis*(3.+U*(9.+5.*(J%5)));
                const double Fade=Alpha*(1.-Ease(.32,1.,U));
                const int O=Sun.At;
                Sun.Put(P-W,Up,Honey,0.);
                Sun.Put(P-W*.31,Up,Honey,.078*Fade);
                Sun.Put(P,Up,Cream,.23*Fade);
                Sun.Put(P+W*.25,Up,Honey,.10*Fade);
                Sun.Put(P+W,Up,Honey,0.);
                if (K)
                    for (int Q=O;Q<O+4;++Q)
                        Sun.Quad(Q-5,Q,Q+1,Q-4);
            }
        }
    }
    // A second release on the low impact sends a ripple through the
    // needles. Each ring fades to nothing well before its outer edge.
    const double Low=Ease(.24,.91,T);
    const double Light=Ease(.19,.36,T)*(1.-Ease(.44,.94,T));
    for (int I=0;I<=84;++I)
    {
        const FVector Way=FRotator(0,360.*I/84.,0).Vector();
        const double Radius=94.+302.*Low+FMath::Sin(I*UE_DOUBLE_PI/7.)*11.;
        const FVector Edge=Base+Way*Radius+Up*(9.+14.*(1.-Low));
        const int K=Sun.At;
        Sun.Put(Edge-Way*92.,Up,Lime,0.);
        Sun.Put(Edge-Way*6.,Up,Honey,.11*Light);
        Sun.Put(Edge,Up,Cream,.26*Light);
        Sun.Put(Edge+Way*15.,Up,Lime,0.);
        if (I)
            for (int J=K;J<K+3;++J) Sun.Quad(J-4,J,J+1,J-3);
    }

    // Chunky bark falls under gravity. Leaves and glowing seeds
    // lift, turn in the wake and settle more slowly over the stumps.
    for (int I=0;I<152;++I)
    {
        const FVector Way=FRotator(0,I*137.508,0).Vector();
        const FVector Across=Up.Cross(Way);
        const bool Wood=I<38,Green=I>=38 && I<84;
        const double Age=FMath::Max(0.,T-(I%8)*.029+(I%5==0?.20:0.));
        const double Fade=Ease(0.,.054,Age)*(1.-Ease(.786+.013*(I%7),.996,Finish));
        const double Spin=5.3*Age+I*44.;
        const double Leap=I*113%223;
        const FVector P=Base+Way*(37.+I*13%83)+Up*(98.+I*107%155);
        const FVector V=Way*(120.+I*71%195)+Up*(138.+Leap);
        if (Wood)
        {
            const FVector Q=OnFloor(P,V,Base.Z+12.,Age);
            const FQuat Rotate=FQuat(Way,2.*Spin)*FQuat(Across,Spin);
            Wedge(Dust,Q,Rotate.RotateVector(Up),Rotate.RotateVector(Across),(19.+I*97%57)*Fade);
            Spark(Sun,Q,Across*7.,Up*22.,Honey,.52*Fade*(1.-Ease(.2,.64,Age)));
            continue;
        }
        const double Drift=1.-FMath::Exp(-1.43*Age);
        const double Z=FMath::Max(0.,Age-.17);
        const FVector Q=P+V*Drift+Across*(Drift*56.*FMath::Sin(Spin))-
            Up*(Z*Z*(Green?149.:101.));
        const double Wind=Fade*Ease(-5.,17.,Q.Z-Base.Z);
        if (Green)
        {
            const FVector Long=(Across*FMath::Sin(Spin)+Up*FMath::Cos(Spin));
            Leaf(Dust,Q,Long,Way,(12.+I*17%15)*Wind);
        }
        const FVector Tip=(V*1.43*(1.-Drift)-Up*(Z*204.)).GetSafeNormal(1.e-6,Up);
        const auto Tint=Green?(I%3?Lime:Honey):I%3?Honey:Cream;
        const double Size=Green?8.:2.+(I%4);
        Spark(Sun,Q,Across*Size,Tip*(Size*1.4+36.*(1.-Drift)),Tint,(Green?.065:.52)*Wind);
        Spark(Sun,Q,Way*(Size*1.2),Up*Size,Tint,(Green?.096:.36)*Wind);
    }
    Dust.End();
    Sun.End();
}
