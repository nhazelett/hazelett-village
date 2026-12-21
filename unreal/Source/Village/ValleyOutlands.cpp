#include "ValleyScene.h"
#include "ValleyFalls.h"
#include "Camp.h"
#include "CampScenery.h"
#include "Engine/World.h"
#include "Materials/MaterialInstanceDynamic.h"

namespace ValeView
{
namespace
{
const FVector Up(0,0,1);
const FColor Charcoal=Dye(TEXT("373638")),Deep=Dye(TEXT("4b3529")),Pale=Dye(TEXT("f6d691")),
    Copper=Dye(TEXT("ac582e")),Sage=Dye(TEXT("47615e")),Oak=Dye(TEXT("8f5f35")),Ash=Dye(TEXT("bd8d50")),
    Gold=Dye(TEXT("fcb447")),Cloth=Dye(TEXT("f2e1b9")),Burgundy=Dye(TEXT("9a3428"));
const FColor Grit[]={Dye(TEXT("605e64")),Dye(TEXT("7d7368")),Dye(TEXT("a29688")),Dye(TEXT("81796c")),
    Dye(TEXT("807572")),Dye(TEXT("756963")),Dye(TEXT("605a54"))};
const FColor Lichen[]={Dye(TEXT("647340")),Dye(TEXT("849251")),Dye(TEXT("667143")),Dye(TEXT("72794f"))};

void Face(Mesh& M,FVector A,FVector B,FVector C,FColor Tint)
{
    const FVector Normal=FVector::CrossProduct(B-A,C-A).GetSafeNormal();
    const int J=M.Add(A,Normal,Tint,{0,0});
    M.Add(B,Normal,Tint,{1,0});
    M.Add(C,Normal,Tint,{.5,1});
    M.Indices.Append({J,J+2,J+1});
}

// Each stone is split obliquely, then chipped back from the break. The solid
// shell and the visible faces use the same points even at the narrow end.
void Hew(Mesh& M,FVector Foot,FVector Along,FVector Across,FVector Height,FRandomStream& R,bool Moss)
{
    const FVector N=Height.GetSafeNormal();
    const FVector Drift=Across*R.FRandRange(-.34f,.34f)+Along*R.FRandRange(-.16f,.16f);
    const FVector Center=Foot+Height+Drift;
    const double Split=R.FRandRange(.41f,.72f);
    const double Lean=R.FRandRange(-.31f,.18f),Toe=R.FRandRange(-.23f,.24f);
    const double Roll=R.FRandRange(-.26f,.18f);
    FVector A[5][8];
    const int Hue=R.RandRange(1,4);
    const bool Capped=Moss && R.FRand()<.73f;
    for(int J=0;J<8;++J)
    {
        const double T=45.*J+22.5+R.FRandRange(-7.f,7.f);
        const auto D=FRotator(0,T,0).Vector();
        const FVector Rim=(Along*D.X+Across*D.Y)*R.FRandRange(.9f,1.11f);
        const double Tilt=FMath::Min(Along.Size()*.45,Height.Size()*.17)*(D.Y*Toe+D.X*Lean);
        const FVector Mid=Foot+Height*Split+Drift*Split+N*Tilt*1.8;
        A[0][J]=Foot+Rim*1.04;
        A[1][J]=Mid+Rim*R.FRandRange(.87f,1.03f);
        A[2][J]=A[1][J]+N*FMath::Min(Height.Size()*.039,6.)-Rim*.093;
        A[3][J]=Center-Height*.084+N*Tilt+Rim*(.90+D.Y*Roll);
        A[4][J]=Center+N*Tilt+Rim*R.FRandRange(.51f,.78f);
    }
    for(int J=0;J<8;++J)
    {
        const int K=(J+1)%8;
        for(int L=0;L<4;++L)
        {
            FColor Dye0=Grit[Hue+R.RandRange(-1,1)];
            if(L==1)Dye0=Grit[6];
            if(L==3 && Capped)Dye0=Lichen[J%4];
            Face(M,A[L][J],A[L][K],A[L+1][K],Dye0);
            Face(M,A[L][J],A[L+1][K],A[L+1][J],L==2 && J%3==0?Grit[Hue]:Dye0);
        }
        Face(M,A[4][J],A[4][K],Center+N*2.,Capped?Lichen[J%4]:Grit[Hue+1]);
        Face(M,A[0][K],A[0][J],Foot,Grit[0]);
    }
}

// Wetness follows the true river and stepped pool elevations, even
// halfway along a face. The stone shell remains the collision geometry.
void Outcrop(ACampState& State,Mesh& Rock,FName Name)
{
    UMaterialInterface* Vein=nullptr;
    if(CampScenery::Visible(State))Vein=CampScenery::Shader(TEXT("M_ValeStrata"));
    if(Vein)
    {
        Rock.Trail.Reserve(Rock.Points.Num());
        const auto& Atlas=Vale::Land();
        for(int I=0;I<Rock.Points.Num();I++)
        {
            const FVector M=Rock.Points[I]*.01;
            const XY P{M.X,M.Y};
            Rock.Detail[I]={M.Z-Atlas.Sample(P,&Vale::Vertex::WaterZ),Rock.Normals[I].Z};
            Rock.Trail.Emplace(Atlas.Sample(P,&Vale::Vertex::Bank),0.);
        }
    }
    if(auto* FaceMesh=Rock.Build(State,Name,Surface::Paint,true,true);FaceMesh && Vein)
        FaceMesh->SetMaterial(0,Vein);
}

void Ring(ACampState& State)
{
    Mesh Rock,Brass;
    FRandomStream R(71356);
    // The long axis through the opening looks down over Reed Creek.
    const XY Center=Vale::StoneRing;
    const FVector Hearth=Land(Center);
    constexpr double Tops[]={475,501,140,310,548,551,104,336,671,679,372};
    FVector Heads[11];
    for(int I=0;I<11;++I)
    {
        const FRotator Turn(0,I*360./11.+R.FRandRange(-2.5f,2.5f),0);
        const auto D=Turn.Vector(),Side=FVector::CrossProduct(Up,D);
        const auto P=Center+XY{D.X,D.Y}*8.7;
        const FVector Foot=Land(P,-.55),Head=FVector(Foot.X,Foot.Y,Hearth.Z+Tops[I]);
        Hew(Rock,Foot,D*R.FRandRange(63.f,95.f),Side*R.FRandRange(87.f,119.f),Head-Foot,R,true);
        Heads[I]=Head;
        for(int J=0;J<4;++J)
        {
            const double S=R.FRandRange(.68f,1.43f);
            const auto Offset=D*R.FRandRange(-92.f,92.f)+Side*R.FRandRange(-120.f,120.f);
            const auto Pad=Land(P+XY{Offset.X*.01,Offset.Y*.01},-.23);
            Hew(Rock,Pad,D*43.*S,Side*53.*S,Up*R.FRandRange(33.f,88.f),R,true);
        }
    }
    for(int I:{0,4,8})
    {
        const auto A=Heads[I],B=Heads[I+1],Mid=(A+B)*.5,Tangent=(B-A).GetSafeNormal2D();
        const auto Normal=FVector::CrossProduct(Tangent,Up);
        Hew(Rock,Mid-Up*27.,Normal*91.,(B-A)*.81,Up*103.,R,true);
        // Bronze sun discs suspended inside the broad openings, above reach.
        const auto Hub=Mid-Up*110.;
        Brass.Beam(Hub+Up*42.,Mid+Up*35.,5,5,Charcoal);
        for(int J=0;J<24;++J)
        {
            auto Disc=[&](double U)
            {
                return Hub+Tangent*(59.*FMath::Cos(U))+Up*(59.*FMath::Sin(U));
            };
            const auto Edge=Disc(UE_DOUBLE_PI*J/12.),Next=Disc(UE_DOUBLE_PI*(J+1)/12.);
            Brass.Beam(Edge,Next,9,9,J%3?Copper:Pale);
            if(J%3==0)Brass.Beam(Hub+(Edge-Hub)*.48,Edge,4.,4.,Copper);
        }
        Brass.Box(Hub,{36,36,36},Gold,FRotator(45,Normal.Rotation().Yaw,45));
        Brass.Box(Hub,{29,29,29},Pale,FRotator(0,Normal.Rotation().Yaw,0));
        for(double S:{-1.,1.})
        {
            const FVector Top=Mid+Tangent*S*128.;
            Brass.Beam(Top,Top-Up*78.,4,4,Charcoal);
            Brass.Box(Top-Up*92.,{16.,16.,46.},Copper);
            Brass.Box(Top-Up*118.,{22.,22.,6.},Pale);
        }
    }
    for(int I=0;I<5;++I)
    {
        const double Radius=148.-I*20.;
        const FVector D=FRotator(0,47+I*71.,0).Vector();
        Hew(Rock,Hearth+Up*(I*28.-15.),D*Radius,FVector::CrossProduct(Up,D)*Radius*.89,Up*39.,R,I<3);
    }
    Outcrop(State,Rock,TEXT("CairnCircle"));
    Brass.Build(State,TEXT("CairnSuns"),Surface::Paint);
}

void WindWell(ACampState& State,FValleyScene& View)
{
    // A wind-driven well on Sunward Downs. Open between the braced feet,
    // with the bottom of the blades safely above the sloping pasture.
    const FVector Origin=Land(Vale::WindWell);
    const FRotator R(0,Vale::WindFace,0);
    const FVector D=R.Vector(),Side=FVector::CrossProduct(Up,D);
    auto P=[&](double X,double Y,double Z){return Origin+D*X+Side*Y+Up*Z;};
    Mesh Tower,Hit,Fan;
    auto Beam=[&](FVector A,FVector B,double Size,FColor Wood)
    {
        Tower.Beam(A,B,Size,Size,Wood);
        Hit.Beam(A,B,Size,Size,Wood);
    };
    for(int I=0;I<4;++I)
    {
        const FRotator A(0,Vale::WindFace+90.*I,0);
        const auto N=A.Vector(),Across=FVector::CrossProduct(Up,N);
        auto Edge=[&](double H,double S){return Origin+Up*H+(N+Across*S)*(254.-.182*H);};
        const FVector Corner=Edge(0,1);
        const double Floor=Land({Corner.X*.01,Corner.Y*.01}).Z-Origin.Z;
        for(int J=0;J<5;++J)
            Tower.Box(Corner+Up*(Floor+25.*J-18.),{84.-J*6,84.-J*6,26},Grit[(J+I)%6],A);
        Hit.Box(Corner+Up*(Floor+16.),{81,81,158},Deep,A);
        Beam(Edge(Floor+64.,1),Edge(985,1),39.,Deep);
        for(double H:{305.,584.,839.})
        {
            const double L=H==305.?61.:H-271.;
            Tower.Beam(Edge(H,-1),Edge(H,1),33.,39.,Oak);
            Tower.Beam(Edge(H+31,-1),Edge(H+31,1),14.,16.,Ash);
            for(double S:{-1.,1.})
            {
                if(H==305.)
                {
                    Beam(Edge(179.,S),Edge(308.,S*.5),23,Oak);
                    continue;
                }
                Tower.Beam(Edge(L,S),Edge(H,-S),21.,18.,Oak);
                Tower.Box(Edge(H,S),{47,48,54},Sage,A);
                Tower.Box(Edge(H+17,S),{49,50,9},Pale,A);
            }
        }
        for(int J=0;J<11;++J)
        {
            const double Offset=137.-11.8*J;
            Tower.Box(Origin+N*Offset+Up*(982.+J*10.5),{32.,2.*Offset+23.,15.},
                J==0?Sage:(J%3==0?Copper:Burgundy),A);
        }
        // Circular stone lining round the draw shaft.
        for(int J=0;J<4;++J)
            for(int K=0;K<4;++K)
            {
                const FRotator Heading(0,A.Yaw+22.5*K+11.25*(J%2),0);
                Tower.Box(Origin+Heading.Vector()*62.+Up*(J*23.-6.),{45,28,24},Grit[(I+2*J+K)%6],Heading);
            }
    }
    Hit.Box(Origin+Up*22.,{146,146,108},Deep,R);
    Tower.Box(Origin+Up*492.,{21,22,995},Charcoal,R);
    Tower.Box(Origin+Up*949.,{229,216,85},Sage,R);
    Tower.Box(Origin+Up*1115.,{24,24,113},Copper,R);
    Tower.Box(Origin+Up*1178.,{34,34,34},Gold,FRotator(45,R.Yaw,0));
    Tower.Box(Origin+Up*1136.-D*72.,{115,11,39},Burgundy,R);
    Tower.Box(Origin+Up*1136.-D*103.,{15,13,43},Cloth,R);
    const auto Hub=P(195.,0.,926.);
    Tower.Beam(P(-264,0,926),Hub,35,35,Charcoal);
    Tower.Beam(P(0,0,838),P(-214,0,926),15,15,Oak);
    Tower.Box(P(-249,0,923),{139,18,116},Cloth,R);
    Tower.Box(P(-282,0,923),{34,22,120},Burgundy,R);
    Tower.Beam(P(-328,0,926),P(-150,0,926),27,10,Oak);
    // A segmented, metal-bound wooden trough sits off to one side.
    const auto T=P(80,321,0);
    const auto Bed=Land({T.X*.01,T.Y*.01});
    for(double S:{-1.,1.})
    {
        Tower.Box(Bed+Side*S*41.+Up*29.,{282,14,62},Oak,R);
        Tower.Box(Bed+D*S*133.+Up*29.,{14,71,62},Ash,R);
        Tower.Box(Bed+Side*S*41.+Up*63.,{285,17,9},Ash,R);
        Tower.Box(Bed+D*S*108.+Up*19.,{17,102,102},Deep,R);
    }
    Tower.Box(Bed+Up*44.,{252,71,7},Dye(TEXT("427786")),R);
    Hit.Box(Bed+Up*19.,{280,96,91},Deep,R);
    Hit.Build(State,TEXT("DownsPosts"),Surface::Hidden,true);
    Tower.Build(State,TEXT("SunwardWindWell"),Surface::Paint);
    if(!CampScenery::Visible(State))return;
    for(int I=0;I<4;++I)
    {
        const auto N=FRotator(0,0,I*90.).RotateVector(Up);
        const auto Y=FVector::CrossProduct(N,FVector::ForwardVector);
        Fan.Beam(N*12.,N*558.,21,22,Deep);
        Fan.Beam(N*167.+Y*67.,N*536.+Y*157.,13,16,Oak);
        for(int J=0;J<14;++J)
        {
            const double L=169.+27.*J,Width=68.+6.35*J;
            const auto A=N*L,End=A+Y*Width;
            const auto Rake=FVector::ForwardVector*(Width*.19);
            Fan.Beam(A-N*2.,End+Rake,9,11,Ash);
            const FColor Tint=J==11||J==12||J==1?Burgundy:J%3==0?Pale:Cloth;
            const auto B=End+Rake,C=B+N*26.+Y*6.,G=A+N*26.;
            Fan.Quad(A,B,C,G,Tint);
            Fan.Quad(G,C,B,A,Tint);
        }
        Fan.Beam(N*555.-Y*12.,N*555.+Y*163.+FVector(27,0,0),15,18,Deep);
    }
    Fan.Box(FVector(0,0,0),{61,89,89},Copper,FRotator(0,0,45));
    Fan.Box(FVector(31,0,0),{25,62,62},Sage);
    Fan.Box(FVector(49,0,0),{21,32,32},Pale,FRotator(0,0,45));
    View.WindWheel=Fan.Build(State,TEXT("DownsSails"),Surface::Paint);
    if(View.WindWheel)View.WindWheel->SetWorldLocationAndRotation(Hub,R);
}

void SaltFlats(ACampState& State)
{
    Mesh Loft,Hit;
    const FVector Base=Land(Vale::SaltRack);
    // A net loft and an upturned clinker-built skiff at the mouth of the
    // valley. The bright withies are visible through both bridge portals.
    const auto P=[&](double X,double Y,double Z){return Base+FVector(X,Y,Z);};
    auto Post=[&](double X,double Y,double H)
    {
        const auto Root=P(X,Y,-141.),Top=P(X,Y,H);
        Loft.Beam(Root,Top,21,21,Deep);
        Hit.Beam(Root,Top,23,23,Deep);
        Loft.Box(Top,{31,31,24},Pale);
        Loft.Box(Top+Up*24.,{21,21,28},Copper,FRotator(45,0,0));
        for(double Z:{42.,52.,125.,134.,289.,298.})
            Loft.Box(P(X,Y,Z),{25,25,6},Ash);
    };
    for(double X:{-252.,12.,278.})Post(X,0.,X>0?366.:693.);
    Loft.Beam(P(-252,0,308),P(278,0,308),24,21,Oak);
    Loft.Beam(P(-252,0,113),P(278,0,113),16,12,Sage);
    for(int I=0;I<2;++I)
    {
        const auto Net=[&](double J,double K)
        {
            const double X=J/24.,Z=K/10.,Sag=4.*X*(1.-X);
            return P(-252+264.*I+X*265.,(I==0?-1.:1.)*(12.+23.*Sag*Z),300.-(133.+24.*I)*Z-43.*Sag);
        };
        for(int K=0;K<10;++K)
            for(int J=0;J<24;++J)
            {
                const auto A=Net(J,K),B=Net(J+1,K+1);
                Loft.Beam(A,B,1.4,1.4,Sage);
                Loft.Beam(Net(J+1,K),Net(J,K+1),1.4,1.4,Deep);
                if(K==0 && J%3==1)
                {
                    Loft.Box(A,{14,15,23},J%2?Copper:Cloth,FRotator(13,J*58.,11));
                    Loft.Box(A,{16,16,6},Gold);
                }
                if(K==9 && J%4==1)Loft.Box(B,{11,11,15},Charcoal);
            }
    }
    Hit.Box(P(13,0,132),{532,37,372},Oak);
    for(int I=0;I<3;++I)
    {
        const auto A=P(-250.,0.,643.-I*76.),B=A+FVector(0,187.-I*26.,-19.-11*I);
        const auto C=A-Up*57.;
        Face(Loft,A,B,C,I==1?Pale:Burgundy);
        Face(Loft,C,B,A,I==1?Pale:Burgundy);
    }
    // Boards converge at both stems. The keel and garboard stay continuous.
    for(int K=0;K<16;++K)
    {
        auto Hull=[&](int Edge,int Band,int S)
        {
            const double U=(Edge-8.)/8.,V=Band/6.,Full=1.-U*U;
            return P(41.+U*259.,167.+S*(3.+Full*(82.-58.*V*V)),-16.+33.*U*U+V*(78.-23.*V));
        };
        for(int S:{-1,1})for(int J=0;J<6;++J)
        {
            const auto A=Hull(K,J,S),B=Hull(K+1,J,S),C=Hull(K+1,J+1,S),D=Hull(K,J+1,S);
            const auto Color=J==0?Sage:J==1?Cloth:J==2?Copper:J%2?Oak:Ash;
            if(S>0)Loft.Quad(A,D,C,B,Color);
            else Loft.Quad(A,B,C,D,Color);
        }
        Loft.Quad(Hull(K,6,-1),Hull(K+1,6,-1),Hull(K+1,6,1),Hull(K,6,1),Oak);
        const auto Mid=[&](int J){return (Hull(J,6,-1)+Hull(J,6,1))*.5;};
        Loft.Beam(Mid(K),Mid(K+1),13.,14.,Deep);
        Hit.Box(Mid(K)+FVector(16,0,-49.),{34.,FMath::Max(27.,(Hull(K,0,1)-Hull(K,0,-1)).Size()-17.),91.},Deep);
    }
    for(double X:{-79.,165.}) Loft.Box(P(X,167,-3),{18,201,39},Deep);
    Loft.Build(State,TEXT("SaltNetLoft"),Surface::Paint);
    Hit.Build(State,TEXT("SaltLoftPosts"),Surface::Hidden,true);
}

// Short rails by the turns frame the paths. Leave several metres around
// junctions, bridge heads and the former village construction square.
void Fields(ACampState& State)
{
    Mesh Art,Hit;
    FRandomStream Rand(14211);
    auto Fence=[&](XY A,XY B,int Count)
    {
        const auto Q=Axis(B-A).Rotation();
        FVector Prev;
        for(int I=0;I<=Count;++I)
        {
            const XY P=A+(B-A)*(double(I)/Count);
            const auto Foot=Land(P);
            const double Height=Rand.FRandRange(89.f,107.f);
            Art.Box(Foot+Up*(Height*.5-11.),{16.,18.,Height+27.},I%2?Deep:Oak,Q);
            Art.Box(Foot+Up*(Height-1.),{16,18,6},Ash,Q);
            Hit.Box(Foot+Up*37,{17,18,131},Deep,Q);
            if(I>0)
            {
                Art.Beam(Prev+Up*79.,Foot+Up*79.,14,17,Oak);
                Art.Beam(Prev+Up*38.,Foot+Up*38.,12,13,Ash);
                Hit.Beam(Prev+Up*36.,Foot+Up*36.,14,98,Deep);
                if(I%5==1) Art.Beam(Prev+Up*38.,Foot+Up*79.,9,11,Deep);
            }
            Prev=Foot;
        }
    };
    Fence({-189.2,239.},{-185.,226.},5);
    Fence({-185.,226.},{-177.,217.},4);
    Fence({-182.,206.},{-173.,195.},5);
    Fence({-151.,185.},{-143.,170.},6);
    Fence({-155.,140.},{-149.,126.},5);
    Fence({4.,-243.},{6.,-224.},7);
    Fence({8.,-214.},{10.,-196.},6);
    Fence({10.,-196.},{3.,-193.},3);
    Fence({-2.,-193.},{-12.,-195.},4);
    // Sheaves tied with coarse rope. Small knots of three are far enough
    // apart to be read as landmarks through the flowers at either approach.
    for(XY Root: {XY{-184.,198.},XY{-195.,208.},XY{-153.,121.},XY{-175.,172.},
        XY{-208.,226.},XY{24.,-153.},XY{21.,-163.},XY{520.,-131.},XY{514.,-145.}})
    {
        for(int I=0;I<3;++I)
        {
            const auto D=FRotator(0,120.*I+31.,0).Vector();
            const XY Here=Root+XY{D.X,D.Y}*(I==2?1.8:1.02);
            if(Vale::PathEdge(Here)<3.2)continue;
            const auto C=Land(Here);
            const double H=Rand.FRandRange(99.f,159.f);
            Hit.Box(C+Up*(H*.36),{67.,68.,H*.95},Deep);
            for(int J=0;J<15;++J)
            {
                const auto N=FRotator(0,24.*J,0).Vector();
                const auto Side=FVector::CrossProduct(Up,N);
                const auto Waist=C+N*17.+Up*(H*.67);
                Art.Beam(C+N*54.-Up*14.,Waist,23,17,J%3?Ash:Gold);
                Art.Beam(Waist,C+N*31.+Up*(H+Rand.FRandRange(-8.f,8.f)),17.,14.,J%4?Gold:Pale);
                Art.Beam(Waist+N*7.-Side*6.,Waist+N*7.+Side*6.,9,14,Burgundy);
            }
        }
    }
    Art.Build(State,TEXT("HarvestStooks"),Surface::Paint);
    Hit.Build(State,TEXT("SplitRails"),Surface::Hidden,true);
}

// The spray rises above the river and merges into it at the bottom.
// Preserve the surveyed surface and collision used for swimming.
void Breakers(ACampState& State,int C)
{
    if(!CampScenery::Visible(State) || !State.Valley)return;
    auto& Spray=State.Valley->Rapids;
    if(!Spray)
    {
        auto* Layer=CampScenery::Shader(TEXT("M_ValeFalls"));
        if(!Layer)return;
        Spray=UMaterialInstanceDynamic::Create(Layer,&State);
    }
    Mesh Ribbons;
    for(bool Upper:{false,true})
    {
        const Vale::Cataract Face(C,Upper);
        const auto Side=Face.Upstream.Turn();
        const auto Down=Axis(Face.Upstream)*-1.;
        for(int K=0;K<Face.Strips;K++)
        {
            const auto Feather=Face.Strand(K);
            const int Start=Ribbons.Points.Num();
            constexpr int Steps=22,Columns=5;
            for(int I=0;I<=Steps;I++)
            {
                const double T=double(I)/Steps;
                const auto P=Feather.Point(T);
                const double Span=Feather.Half(T);
                const auto Normal=(Up+Down*(Face.Rise/Feather.Run*(.086+1.828*T))).GetSafeNormal();
                for(int J=0;J<Columns;J++)
                {
                    const double S=J*.5-1.;
                    const double Fold=(1.-S*S)*Span*(.362+.196*FMath::Sin(Feather.Seed+13.*T));
                    const FVector V=At(P+Side*(S*Span),Feather.Height(T))+Normal*(Fold*100.);
                    Ribbons.Add(V,Normal,FColor::White,{S,T},{Feather.Seed,Feather.Seconds()});
                    if(!J || !I)continue;
                    const int B=Start+Columns*I+J,A=B-Columns;
                    Ribbons.Indices.Append({A-1,B-1,B,A-1,B,A});
                }
            }
        }
    }
    if(auto* Sheet=Ribbons.Build(State,*FString::Printf(TEXT("Falls%d"),C),Surface::Water,false,false))
    {
        Sheet->SetMaterial(0,Spray);
        Sheet->SetTranslucentSortPriority(1);
    }
}

// Water is continuous through the two ledges of each source. These split
// rocks sit on the banks and leave the spillway, plunge pool and trail open.
void Headwaters(ACampState& State)
{
    for(int C=0;C<4;++C)
    {
        Mesh Rock;
        Breakers(State,C);
        FRandomStream R(90186+C*2813);
        const auto& Spring=Vale::Springs[C];
        const XY Aim=C==0?XY{1,0}:C==3?XY{0,1}:XY{0,-1};
        const auto D=Axis(Aim),N=Axis(Aim.Turn());
        const double Height[]={9.3,5.5,2.8,7.3};
        for (double Sign:{1.,-1.})
        {
            for(double U=Spring.Foot-8.;U<=Spring.End+5.;U+=R.FRandRange(3.7f,6.2f))
            {
                const XY Q=Vale::SourcePoint(C,U);
                const auto Water=Vale::WaterAt(Q);
                const double H=Water.Level;
                const bool Base=U<Spring.Foot;
                const double W=(C?5.9:9.8)+R.FRandRange(-.7f,1.4f)+(Base?2.:0.);
                const double Mass=Height[C]*R.FRandRange(.35f,1.37f)*(Base?.35:1.);
                for(int Course=0;Course<3;++Course)
                {
                    const double Breadth=R.FRandRange(2.34f,3.3f)+Course*.74;
                    const XY Place=Q+Aim.Turn()*(Sign*(W+Course*5.4+1.18));
                    if(Vale::PathEdge(Place)<Breadth+1.23)continue;
                    const double Rise=Mass*(.89+Course*.54)+.15*Course;
                    const double Cut=3.+((U>=Spring.Foot && U<Spring.Top+10.)?Spring.Drop:.5);
                    const double Root=FMath::Min(H-Cut,Vale::Ground(Place)-3.9);
                    const FVector Foot=At(Place,Root);
                    Hew(Rock,Foot,D*(256.+R.FRandRange(-47.f,128.f)),N*(Breadth*100.),Up*((Rise+H-Root)*100.),R,C==1 || C==2);
                }
            }
        }
        // A fractured top lip with water rising from the shadow beneath.
        const XY Cap=Vale::SourcePoint(C,Spring.End);
        const double Z=Vale::WaterAt(Cap).Level;
        for(int J=-5;J<=5;++J)
        {
            const double Offset=J*3.5;
            const XY Site=Cap+Aim.Turn()*Offset+Aim*(2.4+R.FRandRange(-1.1f,.6f));
            const double Lift=Height[C]+5.+R.FRandRange(0.f,5.7f);
            Hew(Rock,At(Site,Z-3),D*401.,N*283.,Up*(100.*Lift),R,true);
        }
        for(int J=0;J<22;++J)
        {
            const double U=Spring.Foot+R.FRandRange(-18.f,9.f);
            const double S=J%2?1.:-1.;
            const XY Point=Vale::SourcePoint(C,U)+Aim.Turn()*(S*R.FRandRange(C?2.5f:5.2f,C?7.3f:10.5f));
            if(Vale::PathEdge(Point)<2.3)continue;
            const double Datum=Vale::Land().Sample(Point,&Vale::Vertex::WaterZ);
            Hew(Rock,At(Point,Datum-1.55),D*R.FRandRange(52.f,187.f),N*R.FRandRange(47.f,119.f),
                Up*R.FRandRange(175.f,267.f),R,C!=0);
        }
        Outcrop(State,Rock,*FString::Printf(TEXT("SpringRock%d"),C));
        if(CampScenery::Visible(State) && State.GetWorld()->AllowAudioPlayback())
        {
            const XY Q=Vale::SourcePoint(C,Spring.Foot);
            CampScenery::Loop(State,TEXT("ValeFalls"),At(Q,Vale::WaterAt(Q).Level+1.7),
                C==0?.39f:C==2?.18f:.289f,1420.f,C==0?9620.f:6620.f);
        }
    }
}

void StoneGate(ACampState& State)
{
    Mesh Rock;
    FRandomStream R(74218);
    const XY Water=Vale::SourcePoint(0,-840.);
    const double Bed=Vale::Stage(Water.X);
    const auto Point=[&](double In,double Side,double High)
    {
        return At(Water+XY{-In,Side},Bed+High);
    };
    const FVector Along(1,0,0),Across(0,1,0);
    // An eroded sandstone vault. The river and both banks continue
    // beneath the lip, with a clear way back out on either side.
    constexpr int Rings=9,Steps=20;
    FVector Inner[Rings+1][Steps+1],Outer[Rings+1][Steps+1];
    for(int K=0;K<=Rings;++K)
    {
        for(int J=0;J<=Steps;++J)
        {
            const double T=(-.07+J*1.14/Steps)*UE_DOUBLE_PI;
            const double In=K*4.4+R.FRandRange(-1.1f,1.42f);
            const double W=15.7-K*.52+R.FRandRange(-.44f,.54f);
            const double H=10.74-.43*K+R.FRandRange(-1.3f,.7f);
            Inner[K][J]=Point(In,W*FMath::Cos(T),H*FMath::Sin(T)-.62);
            Outer[K][J]=Point(In-.88,(23.+R.FRandRange(-.7f,1.7f))*FMath::Cos(T),
                (21.+R.FRandRange(-1.5f,1.5f))*FMath::Sin(T)-.81);
        }
    }
    for(int K=0;K<=Rings;++K)for(int J=0;J<Steps;++J)
    {
        if(K==0)
            Rock.Quad(Inner[K][J],Outer[K][J],Outer[K][J+1],Inner[K][J+1],Grit[R.RandRange(0,4)]);
        if(K==Rings)
        {
            Rock.Quad(Outer[K][J],Inner[K][J],Inner[K][J+1],Outer[K][J+1],Grit[0]);
            continue;
        }
        Rock.Quad(Inner[K][J],Inner[K][J+1],Inner[K+1][J+1],Inner[K+1][J],K>4?Charcoal:Grit[0]);
        Rock.Quad(Outer[K][J+1],Outer[K][J],Outer[K+1][J],Outer[K+1][J+1],Grit[R.RandRange(2,6)]);
    }
    for(int K=0;K<11;++K)
    {
        for(double S:{-1.,1.})
        {
            for(int H=0;H<3;++H)
            {
                const double X=-3.+4.2*K+R.FRandRange(-1.f,2.f);
                const double Y=S*(19.3+5.1*H+R.FRandRange(-.81f,1.2f));
                const double Top=20.-5.*H+R.FRandRange(-2.f,4.f);
                Hew(Rock,Point(X,Y,-4.),Along*410.,Across*453.,Up*(Top*100.),R,true);
            }
        }
    }
    for (int J=-5;J<=5;++J)
    {
        Hew(Rock,Point(26.+R.FRandRange(-1.f,1.f),J*2.7,-4.),Along*320.,Across*305.,
            Up*R.FRandRange(1600.f,2450.f),R,false);
        Hew(Rock,Point(R.FRandRange(-1.f,5.1f),J*2.73,11.+R.FRandRange(-.65f,.6f)),
            Along*549.,Across*328.,Up*R.FRandRange(518.f,1383.f),R,true);
    }
    Outcrop(State,Rock,TEXT("RiverGate"));
}
}

void Outlands(ACampState& State,FValleyScene& View)
{
    Ring(State);
    WindWell(State,View);
    SaltFlats(State);
    Fields(State);
    Headwaters(State);
    StoneGate(State);
}
}
