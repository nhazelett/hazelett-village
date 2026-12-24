#include "LotWork.h"
#include "VillageSquare.h"

#include "Camp.h"
#include "CampJournal.h"
#include "CampScenery.h"
#include "Components/StaticMeshComponent.h"
#include "Materials/MaterialInterface.h"
#include "ProceduralMeshComponent.h"

namespace
{
// The material and four texture channels are the same ones as on
// the finished exteriors. Each assembly takes a single mesh section.
enum ESurface : uint8 { Grain, End, Rock, Plaster, Tile, Fabric, Steel, Glass };
struct FFinish
{
    FColor Dye;
    ESurface Kind;
    FFinish(uint32 RGB,ESurface Type=Grain) : Dye((RGB>>16)&255,(RGB>>8)&255,RGB&255),Kind(Type) {}
    FFinish Shade(double Gain) const
    {
        auto Ink=*this;
        for (auto* C:{&Ink.Dye.R,&Ink.Dye.G,&Ink.Dye.B})
            *C=uint8(FMath::Clamp(FMath::RoundToInt(*C*Gain),0,255));
        return Ink;
    }
};

const FFinish Oak(0x82472b),Brown(0x563124),Pine(0xb27543),Honey(0xe4ac64),Ring(0xd19a5a,End),
    Slate(0x655e63,Rock),Stone(0x91827a,Rock),Iron(0x424456,Steel),Edge(0xa5bac0,Steel),
    Brass(0xe09b44,Steel),Twine(0xd19a5e,Fabric),Cream(0xffdda3,Fabric),
    Linen(0x367e81,Fabric),Deep(0x29565b,Fabric),Brick(0xa85537,Rock),Light(0xda852e,Glass);
const FVector Along(1,0,0),AcrossPlot(0,1,0),Upward(0,0,1);

struct FJoinery
{
    TArray<FVector> Points,Normals;
    TArray<FVector2D> UV,RG,BK,Zero;
    TArray<FColor> Pigment;
    TArray<FProcMeshTangent> Tangents;
    TArray<int32> Index;

    void Face(FVector A,FVector B,FVector C,FVector D,FFinish Paint,bool Triangle=false)
    {
        const FVector U=B-A,V=D-A;
        const auto N=(U^V).GetSafeNormal();
        if (N.IsNearlyZero()) return;
        const int32 First=Points.Num();
        const auto Axis=U.GetSafeNormal();
        const auto Across=N^Axis;
        const auto Base=FLinearColor::FromSRGBColor(Paint.Dye).ToFColor(false);
        auto Corner=[&](FVector P)
        {
            Points.Add(P);
            Normals.Add(N);
            UV.Emplace(((P-A)|Axis)*.01,((P-A)|Across)*.01);
            RG.Emplace(Paint.Dye.R/255.,Paint.Dye.G/255.);
            BK.Emplace(Paint.Dye.B/255.,(32.*int(Paint.Kind)+16.)/255.);
            Zero.Emplace(0.,0.);
            Pigment.Add(Base);
            Tangents.Emplace(Axis,false);
        };
        Corner(A);Corner(B);
        if (!Triangle) Corner(C);
        Corner(D);
        Index.Append({First,First+2,First+1});
        if (!Triangle) Index.Append({First,First+3,First+2});
    }
    void Triangle(FVector A,FVector B,FVector C,FFinish Paint)
    {
        Face(A,B,C,C,Paint,true);
    }
    // Eight-sided stock catches a stripe of light on the planed edges.
    void Beam(FVector A,FVector B,double Width,double Thick,FFinish Paint,double Roll=0.)
    {
        if (Width<=0. || Thick<=0. || FVector::DistSquared(A,B)<.01) return;
        FRotator Dir=(B-A).Rotation();
        Dir.Roll+=Roll;
        const auto U=Dir.RotateVector(AcrossPlot);
        const auto V=Dir.RotateVector(Upward);
        const double H=.5*Width,K=.5*Thick;
        const double Trim=FMath::Min(1.15,.22*FMath::Min(H,K));
        FVector P[]={(H-Trim)*U-K*V,H*U-(K-Trim)*V,H*U+(K-Trim)*V,(H-Trim)*U+K*V,
            -(H-Trim)*U+K*V,-H*U+(K-Trim)*V,-H*U-(K-Trim)*V,-(H-Trim)*U-K*V};
        auto Cut=Paint;
        if (Cut.Kind==Grain) Cut.Kind=End;
        for (int32 I=0;I<8;++I)
        {
            const auto J=(I+1)%8;
            Face(B+P[I],A+P[I],A+P[J],B+P[J],I%2?Paint:Paint.Shade(1.09));
            Triangle(B,B+P[I],B+P[J],Cut);
            Triangle(A,A+P[J],A+P[I],Cut);
        }
    }
    void Box(FVector P,FVector Size,FFinish C,double Yaw=0.)
    {
        const auto V=FRotator(0.,Yaw,0.).Vector()*(Size.X*.5);
        Beam(P-V,P+V,Size.Y,Size.Z,C);
    }
    void Pole(FVector A,FVector B,double Radius,FFinish Paint,int32 Sides=8,double Tip=1.)
    {
        const auto Rot=(B-A).Rotation();
        auto Offset=[&](int32 I)
        {
            const double T=I*(2.*PI/Sides);
            return Rot.RotateVector({0,Radius*FMath::Cos(T),Radius*FMath::Sin(T)});
        };
        for (int32 I=0;I<Sides;++I)
        {
            const auto V=Offset(I),W=Offset(I+1);
            Face(B+V*Tip,A+V,A+W,B+W*Tip,I%3?Paint:Paint.Shade(.94));
            if (Tip>0.) Triangle(B,B+V*Tip,B+W*Tip,Paint.Kind==Grain?Ring:Paint);
            Triangle(A,A+W,A+V,Paint.Kind==Grain?Ring:Paint);
        }
    }
    void Cord(FVector A,FVector B,double Sag,double Radius,FFinish Color)
    {
        FVector Last=A;
        for (int32 I=1;I<=8;++I)
        {
            const double T=I*.125;
            const auto Next=FMath::Lerp(A,B,T)-Upward*(4.*T*(1.-T)*Sag);
            Pole(Last,Next,Radius,Color,5);
            Last=Next;
        }
    }
    UProceduralMeshComponent* Make(ACampState& State,const FTransform& Where,const FString& Lot)
    {
        if (Index.IsEmpty()) return nullptr;
        auto* Part=NewObject<UProceduralMeshComponent>(&State);
        Part->SetCanEverAffectNavigation(false);
        Part->SetGenerateOverlapEvents(false);
        Part->SetCollisionProfileName(TEXT("NoCollision"));
        Part->SetMobility(EComponentMobility::Movable);
        Part->SetWorldTransform(Where);
        Part->ComponentTags.Emplace(*Lot);
        auto* Skin=CampScenery::Shader(TEXT("M_Build"));
        if (!Skin) Skin=CampScenery::Shader(TEXT("M_Field"));
        if (Skin) Part->SetMaterial(0,Skin);
        Part->CreateMeshSection(0,Points,Index,Normals,UV,RG,BK,Zero,Pigment,Tangents,false);
        Part->RegisterComponent();
        return Part;
    }
};


void Sawbench(FJoinery& J,FVector O)
{
    auto P=[&](double A,double B,double H){return O+FVector(A,B,H);};
    for (double Side:{-1.,1.})
    {
        for (double Leg:{-1.,1.})
            J.Beam(P(27*Leg,37*Side,0),P(13*Leg,35*Side,75),10,10,Oak);
        J.Beam(P(-25,38*Side,26),P(25,38*Side,26),12,7,Pine);
        J.Box(P(0,35*Side,70),{57,11,12},Brown);
    }
    J.Beam(P(0,-43,26),P(0,43,26),10,9,Pine);
    for (int I=-1;I<=1;++I) J.Beam(P(I*21,-53,81),P(I*21,53,81),20,11,I?Pine:Honey);
    // A hand saw with a thick back and individual teeth. The heel
    // rests just over the near edge of the bench.
    J.Face(P(-11,-46,87),P(1,-46,87),P(-1,26,87),P(-9,26,87),Edge);
    J.Beam(P(-10,-47,88),P(-9,25,88),2,2,Iron);
    for (int I=0;I<15;++I)
    {
        const auto A=P(1.-.13*I,I*4.7-45,87);
        J.Triangle(A,A+Along*2.+AcrossPlot*3.,A+AcrossPlot*5.,Edge);
    }
    for (double H:{-13.,3.}) J.Box(P(H,33,89),{5,19,5},Oak);
    for (double V:{25.,41.}) J.Box(P(-5,V,89),{21,5,5},Brown);
    for (double H:{-12.,2.}) J.Pole(P(H,26,91),P(H,26,92),1.5,Brass);
    J.Pole(P(22,-37,91),P(10,8,91),2.8,Honey);
    J.Beam(P(0,2,93),P(24,9,93),13,13,Brown);
    J.Beam(P(1,2,93),P(5,3,93),14,14,Brass);
    for (int I=0;I<4;++I)
    {
        const auto A=P(12.+3*I,26+I,87.6);
        J.Pole(A,A+AcrossPlot*(9.+I%3),.65,Iron,5);
        J.Pole(A,A-AcrossPlot,1.3,Iron,6);
    }
}

void Stack(FJoinery& J,FVector O)
{
    // Cross sticks leave an air gap under the freshly sawn stock.
    for (double V:{-65.,65.}) J.Box(O+Along*V+Upward*4.,{12,78,9},Brown);
    for (int Row=0;Row<3;++Row)
        for (int I=-1;I<=1;++I)
        {
            const auto A=O+AcrossPlot*(I*18)+Upward*(17.+17*Row);
            const double L=88.+3*I-2*Row;
            if (Row==2 && I==1) continue;
            J.Beam(A-Along*L,A+Along*L,17,16,((Row+I)%2?Pine:Honey));
        }
    for (double H:{-58.,58.})
        for (double L:{0.,3.})
        {
            const auto A=O+Along*(L+H);
            J.Beam(A+FVector(0,-28,58),A+FVector(0,8,58),2.5,2.5,Twine);
            J.Beam(A+FVector(0,8,58),A+FVector(0,28,40),2.5,2.5,Twine);
            for (double V:{-28.,28.})
                J.Beam(A+FVector(0,V,7),A+FVector(0,V,V>0?41.:59.),2.5,2.5,Twine);
        }
    for (int I=0;I<3;++I)
    {
        const auto A=O+FVector(0,47+22*(I%2)+11*(I/2),11+I/2*19);
        J.Pole(A-Along*84.,A+Along*(93.-8.*I),11,I?Oak:Brown,9);
    }
}

void Scaffold(FJoinery& J,double D,double W,double High)
{
    // Two decks, guard rails, a ladder leaning out from the near edge.
    const double Near=D+18,Far=-D-9;
    const double Inner=-W+4,Outer=Inner-61;
    auto Rung=[&](double T,double Side){return FVector(Near+64.-T*55.,Inner-30.+Side*19.,T*(High+35.));};
    for (double Side:{-1.,1.}) J.Pole(Rung(0.,Side),Rung(1.,Side),4.2,Oak);
    const int Steps=FMath::RoundToInt(High/26.);
    for (int I=0;I<Steps;++I)
    {
        const double T=(I+.73)/(Steps+1.);
        J.Pole(Rung(T,-1.),Rung(T,1.),3,Honey);
    }
    for (double H:{High*.47,High})
    {
        for (int I=0;I<3;++I)
            J.Beam({Far-12,Inner-10.-20*I,H},{Near+5,Inner-10.-20*I,H},19,7,I?Pine:Honey);
        J.Pole({Far-8,Outer-6,H+51},{Near+7,Outer-6,H+51},3.5,Pine);
    }
    for (double A:{Near,0.,Far})
    {
        for (double B:{Inner,Outer})
        {
            J.Pole({A,B,0},{A,B,High+62.+3.*FMath::Sin(A)},6.5,Oak);
            for (double H:{High*.47-7,High-7,High+51})
            {
                J.Pole({A,B,H-5},{A,B,H+5},7.6,Twine);
                J.Pole({A,B,H-1.2},{A,B,H+1.2},8.1,Pine);
            }
            J.Box({A,B,7},{23,23,15},Slate);
        }
        for (double H:{High*.47-7,High-7}) J.Pole({A,Inner+12,H},{A,Outer-12,H},5,Pine);
    }
    for (double A:{Near,Far})
    {
        J.Beam({A,Outer-8,18},{0,Outer-8,High*.47-6},7,9,Honey);
        J.Beam({A,Outer-8,High-4},{0,Outer-8,High*.47-6},7,9,Oak);
    }
}

// A pulled canvas with a stitched hem. Woven stripes are geometry, so
// they follow the sag across a shelter and down the edge of a counter.
void Shade(FJoinery& J,FVector Left,FVector Right,double Run,double Dip,int N,
    FFinish Stripe,bool Frill)
{
    auto Pin=[&](double U,double V)
    {
        return FMath::Lerp(Left,Right,V)+Along*(U*Run)
            -Upward*(Dip*U+FMath::Sin(PI*U)*(12.+1.7*FMath::Sin(V*PI*N))+
                4.*FMath::Sin(PI*V)+1.3*(1.-FMath::Cos(2.*PI*V*N)));
    };
    auto Panel=[&](FVector A,FVector B,FVector C,FVector D,FFinish Cloth)
    {
        J.Face(A,B,C,D,Cloth);
        J.Face(D,C,B,A,Cloth.Shade(.92));
    };
    for (int I=0;I<N;++I)
    {
        const auto Cloth=(I%2==0 || (!Frill && I!=1 && I!=N-2))?Stripe:Cream;
        for (int EdgeI=0;EdgeI<4;++EdgeI)
        {
            const auto V=(I+EdgeI*.25)/N,To=V+.25/N;
            for (int K=0;K<5;++K)
            {
                const auto U=K*.2;
                Panel(Pin(U,V),Pin(U+.2,V),Pin(U+.2,To),Pin(U,To),Cloth);
            }
            auto Hem=[&](double A)
            {
                return Pin(1.,A)+Along*3.-Upward*(Frill?16.+10.*FMath::Sin(A*N*PI)*FMath::Sin(A*N*PI):13.);
            };
            auto A=Hem(V),B=Hem(To);
            Panel(Pin(1.,V),A,B,Pin(1.,To),Cloth);
            Panel(A,A-Upward*2.,B-Upward*2.,B,Twine);
        }
    }
}

void Pennants(FJoinery& J,FVector A,FVector B)
{
    J.Cord(A,B,19.,1.2,Twine);
    const int32 Count=FMath::Max(2,FMath::RoundToInt((A-B).Size()/39.));
    auto Knot=[&](double T){return FMath::Lerp(A,B,T)-Upward*(76.*T*(1.-T));};
    for (int I=0;I<Count;++I)
    {
        const auto Dye=I%3==0?Linen:I%3==1?Cream:FFinish(0xc95d36,Fabric);
        const auto Left=Knot((I+.16)/Count),Right=Knot((I+.84)/Count);
        const auto Tip=(Left+Right)*.5+FVector(6.*FMath::Sin(I*7.),4,-31);
        J.Triangle(Left,Right,Tip,Dye);
        J.Triangle(Right,Left,Tip,Dye);
    }
}

void Rafters(FJoinery& J,double D,double W,double H,bool Mask,bool Cracked,FFinish Roof=FFinish(0x476270,Tile))
{
    // Tusk tenons through the wall plates. Bargeboards kick out at
    // the eaves and cross above the ridge like a pair of antlers.
    const double Rise=FMath::Min(177.,W*.79);
    for (double S:{-1.,1.})
    {
        J.Beam({-D-28,S*W,H},{D+28,S*W,H},22,18,Brown);
        for (int I=-3;I<=3;++I)
        {
            const double A=I*(D+15.)/3.;
            const auto Tone=I%3?Pine:Oak;
            J.Beam({A,-S*14,H+Rise+9},{A,S*(W+33),H-18},16,16,Tone);
            if (FMath::Abs(I)!=3) continue;
            J.Beam({A,0,H+Rise},{A,S*W*.64,H+15},12,12,Honey);
            J.Beam({A,0,H+Rise},{A,0,H},19,17,Brown);
            J.Beam({A,S*(W-82),H+44},{A,S*(W+54),H-8},15,14,Tone);
        }
    }
    J.Beam({-D-27,0,H+Rise},{D+27,0,H+Rise},25,21,Brown);
    if (!Mask) return;
    const int32 Count=FMath::RoundToInt((D+39)/14.);
    const double Width=(D+39.)*2/Count;
    for (double S:{-1.,1.})
    {
        const auto EdgeAt=[&](double A,double U)
        {
            return FVector(A,S*(W+46.)*U,H+Rise+21.-(Rise+22.)*U-13.*FMath::Sin(PI*U));
        };
        for (int K=0;K<10;++K)
        {
            const double T=K*.1;
            const auto A=EdgeAt(-D-34.,T)-Upward*6.;
            const auto B=EdgeAt(D+34.,T)-Upward*6.;
            const auto C=EdgeAt(D+34.,T+.1)-Upward*6.;
            const auto E=EdgeAt(-D-34.,T+.1)-Upward*6.;
            J.Face(A,B,C,E,Brown);
            J.Face(E,C,B,A,Brown);
            for (int I=0;I<Count+K%2;++I)
            {
                const int GrainId=I*31+K*17+int(S);
                if (Cracked && (GrainId%17==2 || GrainId%13==5 || (K>6 && I>=Count-1 && S<0))) continue;
                const auto L=FMath::Max(0.,I-.5*(K%2));
                const auto R=FMath::Min(double(Count),I+1.-.5*(K%2));
                const double Centre=(L+R)*Width*.5-(D+39.);
                const auto Ink=Roof.Shade(1.+.12*FMath::Cos(91.*I+133.*K));
                const double Lift=4.+1.1*FMath::Cos(3.8*GrainId);
                J.Beam(EdgeAt(Centre,T),EdgeAt(Centre,T+.113)+Upward*Lift,(R-L)*Width-.5,7.5,Ink);
                if (Cracked && GrainId%7==1)
                {
                    const auto Sprout=EdgeAt(Centre,T+.106)+Upward*8.;
                    J.Pole(Sprout,Sprout+Upward*4.,9.,FFinish(0x6c7531,Fabric),7,.5);
                    J.Pole(Sprout-Along*11.,Sprout-Along*11.+Upward*3.,5.,FFinish(0x555e30,Fabric),6,.35);
                }
            }
            // Follow the shingle course with split curved verge boards.
            for (double G:{-1.,1.})
            {
                const double At=G*(D+37.);
                J.Beam(EdgeAt(At,T-.008),EdgeAt(At,T+.109),16.,20.,Oak);
                J.Beam(EdgeAt(At+G*8.,T-.003),EdgeAt(At+G*8.,T+.104),2.8,4.2,Cracked?Pine:Honey);
                if (K%3==0)
                {
                    const auto Pin=EdgeAt(At+G*8.,T+.05);
                    J.Pole(Pin,Pin+Along*(G*4.),3.8,Cracked?Iron:Brass,8);
                }
            }
        }
    }
    const auto Crown=FVector(D+54.,0,H+Rise+26.);
    J.Pole(Crown-Along*(D*2+108),Crown,13.,Oak,10);
    J.Pole(Crown,Crown+Along*4.,11.3,Cracked?Pine:Brass,10);
    J.Pole(Crown+Along*4.,Crown+Along*6.,6.4,Ring,8);
    J.Pole(Crown+Along*6.,Crown+Along*8.,3.,Brown,8);
}

void Trestle(FJoinery& J,double D,double W,int Stage,bool Market,bool Staff)
{
    const bool High=Stage>=2;
    const double H=Market?216.:234.;
    const double Left=-W+21;
    for (double S:{-1.,1.})
    {
        J.Box({0,W*S,8},{2*D+8.,20,16},Oak);
        J.Beam({D*S,-W,8},{D*S,W,8},19,15,Honey);
        for (double A:{-D,D})
        {
            const double Top=Stage?H+19.:(A<0?140.:76.);
            J.Box({A,S*W,Top*.5},{17,17,Top},Oak);
            J.Pole({A,S*W,Top-18},{A,S*W,Top-8},12,Twine);
            J.Pole({A,S*W,Top},{A,S*W,Top+3},6,Ring);
            if (Stage)
            {
                J.Beam({A,S*W,144},{A,S*(W-71),H},12,14,Pine);
                J.Pole({A-12,S*W,H-76},{A+12,S*W,H-76},3.2,Ring);
            }
        }
        if (!Stage)
        {
            J.Cord({-D,W*S,112},{D,W*S,61},23.,1.75,Twine);
            continue;
        }
        J.Beam({-D-11,W*S,H},{D+11,W*S,H},20,19,Oak);
        J.Beam({D*S,-W-10,H},{D*S,W+10,H},20,19,Pine);
        for (double A:{-D,-D*.5,0.,D*.5,D})
        {
            J.Box({A,W*S,H*.5},{14,12,H-14},Pine);
            if(A==D) continue;
            J.Beam({A,W*S-10.,21},{A+D*.5,W*S-10.,H-18},9,12,Brown);
        }
        if (!Market)
            for (int I=0;I<(High?10:4);++I)
            {
                J.Beam({-D,S*(W+10),28.+I*20},{D,S*(W+10),28.+I*20},6,19,
                    I%3?Pine:Honey);
                J.Beam({-D+8.,S*W,28.+I*20},{-D+8.,0,28.+I*20},8,19,Oak);
            }
    }
    if (High && !Market) Rafters(J,D,W,H,false,false);
    if (!Stage) Pennants(J,{-D,-W,123},{-D,W,123});
    if (High) Pennants(J,{D+16,-W,H+1},{D+16,W,H+1});
    Scaffold(J,D,W,High?231.:Stage?184.:127.);
    Stack(J,{D*.3,W-83,0});
    Sawbench(J,Staff?FVector(D+53,W*.74,0):FVector(D+36,W+7,0));

    const double Roof=High?H+134:Stage?H+27.:164.;
    const double Lip=High?H+29:Stage?191.:114.;
    // The shade runs over one corner, leaving the lifting wall clear.
    const double Back=Stage?-D+13:-D-19;
    const double Front=Stage?D*.2:D*.09;
    const double Right=Stage?W*.34:W*.26;
    for (double U:{Left,Right})
    {
        J.Pole({Back,U,2},{Back,U,Roof+9},4.5,Pine);
        J.Pole({Front,U,2},{Front,U,Lip+13},4.5,Oak);
        J.Pole({Front,U,Lip-9},{Front,U,Lip+5},5.7,Twine);
    }
    J.Pole({Back,Left-9,Roof},{Back,Right+9,Roof},5.5,Brown);
    J.Pole({Front,Left-9,Lip},{Front,Right+9,Lip},5.5,Brown);
    Shade(J,{Back,Left,Roof+6},{Back,Right,Roof+6},Front-Back,Roof-Lip,7,Linen,false);
    // Loose laid floorboards, with a couple still waiting in the rack.
    if (Stage)
        for(int I=0;I<9;++I)
            J.Beam({-D+12.,Left+I*20,10.},{D-10.,Left+I*20,10.},19,9,I%3?Pine:Oak);
    for(int I=0;I<3;++I)
        J.Beam({-D+84.,W-31.-I*25,1},{-D+3.,W-22.-I*25,Stage?179.:107.},20,5,I%2?Pine:Honey);
}

void Rosette(FJoinery& J,FVector Where,double R,FFinish Wood,FFinish Pane)
{
    auto P=[&](double I,double Radius)
    {
        return Where+AcrossPlot*(Radius*FMath::Sin(PI*I/10.))+Upward*(Radius*FMath::Cos(PI*I/10.));
    };
    J.Pole(Where-Along*6.,Where+Along*2.,R+7.,Wood,20);
    J.Pole(Where+Along*2.,Where+Along*3.,R,Pane,20);
    for (int I=0;I<20;++I)
    {
        J.Beam(P(I,R+1.)+Along*4.,P(I+1,R+1.)+Along*4.,3.3,3.,Brass);
        if (!(I%5)) J.Beam(P(I,R)+Along*4.,P(I+5,R)+Along*4.,3.6,3.,Wood);
        if (I==2 || I==7) J.Beam(P(I,R)+Along*4.,P(I+10,R)+Along*4.,3.,3.,Wood);
    }
    J.Pole(Where+Along*4.,Where+Along*8.,4.5,Brass,8);
}

void Lamp(FJoinery& J,FVector Q)
{
    J.Pole(Q-Upward*15.,Q+Upward*15.,11.,Light,6);
    for (double S:{-1.,1.})
    {
        J.Pole(Q+Upward*(14.*S),Q+Upward*(17.*S),14.,Iron);
        J.Pole(Q+Upward*(17.*S),Q+Upward*(23.*S),13.,Brass,6,.29);
        for (double T:{-1.,1.})
        {
            const auto C=Q+Along*(S*7.8)+AcrossPlot*(T*7.8);
            J.Pole(C-Upward*15.,C+Upward*15.,1.3,Iron,5);
        }
    }
    J.Pole(Q+Upward*22.,Q+Upward*36.,1.5,Iron);
}

void Posies(FJoinery& J,FVector O,bool Dry)
{
    const FFinish Leaf(Dry?0x775636:0x567e32,Fabric),Petal(Dry?0x986342:0xf7b63f,Fabric);
    for (int I=0;I<9;++I)
    {
        const auto Bud=O+FVector(11.*FMath::Sin(I*39.),(I-4)*7.,13.+6.*FMath::Sin(I*6.9));
        J.Pole(Bud-Upward*21.,Bud,1.3,Leaf,5,.64);
        for (int K=0;K<4;++K)
        {
            const auto Arm=FRotator(0,90*K+I*15,0).Vector();
            J.Pole(Bud-Upward*12.,Bud+Arm*13.-Upward*6.,4.,Leaf.Shade(.88+.12*K),5,.1);
            if (!Dry) J.Pole(Bud+Arm*2.,Bud+Arm*6.+Upward*1.,2.9,I%2?Cream:Petal,5,.82);
        }
        J.Pole(Bud,Bud+Upward*4.,3.,Dry?Brown:Brick,6,.85);
    }
}

void Brickwork(FJoinery& J,FVector O,double Wide,double DeepX,int Rows,FFinish Ink)
{
    for (int I=0;I<Rows;++I)
    {
        const int Blocks=(I%2)?3:2;
        const auto L=Wide/Blocks;
        for (int K=0;K<Blocks;++K)
        {
            const auto P=O+AcrossPlot*(L*(K+.5)-Wide*.5)+Upward*(I*18.+9.);
            J.Box(P,{DeepX+(I*3+K)%4,L-.82,17.6},Ink.Shade(.96+.11*FMath::Cos(12.7*K+47.*I)));
        }
    }
}

void Hearth(FJoinery& J,double D,double W,int Mended)
{
    // The original stack stays at the smoke outlet. Under the roof is
    // the old, cold hearth, complete with its firebox and cracked arch.
    Brickwork(J,{-106,-79,0},77.,75.,24,Slate);
    J.Box({-106,-79,429},{94,92,13},Brown);
    J.Box({-106,-79,439},{88,86,11},Stone);
    J.Box({-106,-79,445},{69,64,3},Iron);
    const double U=D-95,V=-W*.46;
    const auto P=[&](double A,double B,double H){return FVector(U+A,V+B,H);};
    Brickwork(J,P(0,0,4),153.,118.,4,Slate);
    J.Box(P(1,0,79),{127,171,12},Stone);
    J.Box(P(-39,0,146),{29,147,128},FFinish(0x2f2830,Rock));
    J.Box(P(0,0,86),{75,112,5},Iron);
    for (double S:{-1.,1.})
        Brickwork(J,P(0,S*64,85),29.,100.,5,Slate);
    auto Crown=[&](double Angle)
    {
        return P(37,64.*FMath::Sin(Angle),151.+49.*FMath::Cos(Angle));
    };
    for (int I=-4;I<=4;++I)
        if (I!=2 || Mended>0)
            J.Beam(Crown((I-.52)*.39),Crown((I+.52)*.39),52.,26.,I==0?Brick:Stone);
    J.Box(P(-9,0,206),{101,162,14},Slate);
    for (int I=0;I<6;++I)
        J.Box(P(-14.-I*4,0,222.+I*16.),{96.-I*5.,137.-I*9.,17.},I%2?Brown:Slate);
    for (int I=0;I<6;++I)
        J.Pole(P(-4,-41+15*I,86),P(1,-41+15*I,96.+I%3*6),14.,Iron,6,.48);
    for (double B:{V-66,V+66})
    {
        J.Pole({D-22,B,212},{D-22,B,162},1.5,Iron);
        J.Pole({D-22,B,162},{D-18,B+5,140},2.5,Brown);
    }
    if (!Mended)
        for (int I=0;I<5;++I)
            J.Box({D-9.+I*8,-65.+I*21.,7.+I%2*7.},{27,18,19},I%2?Stone.Shade(.78):Stone,51.*I);
    if (Mended>=2) Scaffold(J,D*.75,W,169.);
}

void Window(FJoinery& J,FVector At,FVector Out,double Width,FFinish Frame,bool Old)
{
    const auto Side=Upward^Out;
    auto P=[&](double A,double B,double H){return At+Out*A+Side*B+Upward*H;};
    for (double S:{-1.,1.})
    {
        J.Beam(P(2,S*Width,-49),P(2,S*Width,49),9,9,Frame);
        J.Beam(P(4,-Width-6,44*S),P(4,Width+6,44*S),12,11,Frame);
    }
    const FFinish Pane=Old?FFinish(0x201b17,Glass):Light;
    const double L=Width-4;
    J.Face(P(1,-L,-41),P(1,L,-41),P(1,L,41),P(1,-L,41),Pane);
    for (int I=-2;I<=2;++I)
    {
        const double A=-1.+FMath::Max(0.,I*.5);
        const double B=1.+FMath::Min(0.,I*.5);
        for (double S:{-1.,1.})
            J.Beam(P(4,A*L,(A-.5*I)*39.*S),P(4,B*L,(B-.5*I)*39.*S),2.7,2.7,Brown);
    }
    J.Beam(P(8,-Width-11,-51),P(8,Width+11,-51),31,9,Honey);
    if (Old)
    {
        for (int I=0;I<4;++I) J.Beam(P(11,-L+14.*I,-37+3*I),P(11,-L-9+14.*I,34+4*I),6,13,
            I%2?FFinish(0x466358):FFinish(0x385647));
        J.Beam(P(17,-Width-5,-20),P(17,Width,11),6,11,Oak);
    }
}

void Ivy(FJoinery& J,FVector Root,int Count,bool Dry)
{
    auto Last=Root;
    for (int I=1;I<=Count;++I)
    {
        const auto Knot=Root+FVector(3.+FMath::Sin(8.3*I)*4.,FMath::Sin(I*.48)*12.,-I*9.);
        J.Pole(Last,Knot,1.7,Dry?Brown:FFinish(0x404c28),5);
        const double S=I%2?-1.:1.;
        const auto Tip=Knot+FVector(14.,S*(14.+5.*FMath::Cos(7.*I)),-20.);
        const auto Fold=FMath::Lerp(Knot,Tip,.41)+Along*6.;
        const auto Arm=FVector(0,8.,S*8.);
        const FFinish Green=FFinish(Dry?0x72722e:0x67953c,Fabric).Shade(.96+.23*FMath::Sin(6.91*I));
        for(double K:{-1.,1.})
        {
            const auto L=Fold+Arm*K-Along*4.;
            const auto Color=Green.Shade(1.+.1*K);
            J.Triangle(Knot,L,Fold,Color);
            J.Triangle(Knot,Fold,L,Color);
            J.Triangle(Fold,L,Tip,Color);
            J.Triangle(Fold,Tip,L,Color);
        }
        if (!Dry && I%4==2)
        {
            J.Pole(Knot+Along*5.,Knot+Along*15.,4.8,Cream,6,.94);
            J.Pole(Knot+Along*15.,Knot+Along*17.,2.5,Light,6);
        }
        Last=Knot;
    }
}

void Lodge(FJoinery& J,double D,double W,bool Old,int Mended,FFinish Roof)
{
    const FFinish Frame=Old?FFinish(0x573b2f):FFinish(0x673320);
    const FFinish Lime(Mended>=2?0xc89f6b:Old?0x907c63:0xf5ce8b,Plaster);
    const double H=243.,G=FMath::Min(177.,W*.79);
    // Individually laid foundation courses and pegged uprights.
    for (double S:{-1.,1.})
    {
        for (int I=0;I<10;++I)
        {
            J.Box({D*(.2*I-.9),W*S,16},{.2*D-1,32,32},I%2?Slate:Stone);
            J.Box({D*S,W*(.2*I-.9),16},{33,.2*W-1,32},I%2?Stone:Stone.Shade(.80));
        }
        J.Box({0,W*S,133},{2.*D,15,203},Lime);
        for (double K:{-D,0.,D})
        {
            J.Box({K,W*S,137},{23,24,227},Frame);
            for(double N:{53.,209.})
                J.Pole({K-13,W*S,N},{K+13,W*S,N},3.7,Ring);
        }
        for(double K:{-D*.5,D*.5})
            Window(J,{K,(W+7)*S,142},AcrossPlot*S,38.,Frame,Old);
        J.Box({0,S*W,42},{2*D+33,23,17},Frame);
        J.Beam({-D,W*S,157},{-D+76.,W*S,H},13,16,Frame);
        J.Box({D*S,0,H},{19,2*W+27,23},Frame);
        const double E=S*D;
        J.Triangle({E,-W*S,H-1},{E,W*S,H-1},{E,0,H+G},Lime);
        if (S<0) J.Box({E,0,134},{13,2*W,214},Lime);
        // Raking braces underneath the decorated gable.
        for (double A:{-1.,1.})
            J.Beam({E+S*8.,A*W*.57,H},{E+S*8.,A*W*.12,H+G*.7},13,14,Frame);
    }
    const auto DoorY=Old?W*.43:0.;
    const double A=Old?-15.:-W;
    J.Box({D,(A+W)*.5,137},{14,W-A,209},Lime);
    if (Old)
    {
        Hearth(J,D,W,Mended);
        J.Box({D-8,-6,124},{26,23,242},Frame);
    }
    else
    {
        Brickwork(J,{-D*.59,-W*.58,244},64.,63.,12,Brick);
        J.Box({-D*.59,-W*.58,462},{74,75,16},Slate);
        J.Box({-D*.59,-W*.58,477},{62,66,17},Brick);
    }
    for (double S:{-1.,1.})
    {
        const double B=Old?W*.79:S*W*.63;
        if (!Old || S>0)
        {
            Window(J,{D+7.,B,142},Along,Old?27.:39.,Frame,Old && Mended<3);
            J.Box({D+26,B,79},{31,82,22},Pine);
            J.Box({D+26,B,89},{34,85,5},Frame);
            Posies(J,{D+28,B,90},Old);
        }
    }
    auto Q=[&](double A0,double B,double N){return FVector(D+A0,DoorY+B,N);};
    const auto Door=Old?FFinish(0x46584b):FFinish(0x217377);
    for (int I=-4;I<=4;++I)
    {
        const auto Height=158.+FMath::Sqrt(51.*51.-I*I*121.);
        J.Box(Q(13.,I*11.,(Height+14.)*.5),{10,10.7,Height-14.},Door.Shade(1.+.05*(I%3)));
    }
    for (double S:{-1.,1.})
    {
        J.Box(Q(13,S*56,90),{21,15,167},Frame);
        J.Box(Q(14,S*56,45),{26,25,57},Slate);
        J.Box(Q(16,S*56,76),{27,28,9},Stone);
        const auto N=109.+S*44.;
        J.Beam(Q(20,-50,N),Q(20,6,N),5,7,Iron);
        for (int K:{-41,-26,-9}) J.Pole(Q(22,K,N),Q(25,K,N),2.,Brass,6);
    }
    auto Arch=[&](double Angle){return Q(13,56.*FMath::Sin(Angle),158.+56.*FMath::Cos(Angle));};
    for (int I=-5;I<=5;++I)
    {
        const double T=PI/11.;
        J.Beam(Arch((I-.51)*T),Arch((I+.51)*T),22.,16.,!I?Honey:Frame);
    }
    J.Pole(Q(17,32,111),Q(31,32,111),6.7,Old?Iron:Brass);
    J.Box(Q(17,0,14),{68,128,24},Slate);
    J.Box(Q(53,0,6),{31,147,12},Stone);
    if (Old)
    {
        if (Mended<2)
        {
            J.Beam(Q(29,-57,123),Q(29,49,55),7,16,Oak);
            J.Beam(Q(28,-54,89),Q(28,54,135),6,17,Pine);
        }
        J.Pole({D+9,-W*.5,273},{D+70,-W*.5,273},4.8,Oak);
        for (int I:{-1,1}) J.Pole({D+54,-W*.5+I*27.,266},{D+54,-W*.5+I*27.,212},1.6,Iron);
        J.Beam({D+54,-W*.5-40,226},{D+54,-W*.5+40,214},8,42,Frame);
        for (int I:{-1,1}) J.Pole({D+54,-W*.5,267},{D+54,-W*.5+I*27.,267},2.,Iron);
        // Worn gilt silhouette of an anvil on the hanging board.
        J.Beam({D+60,-W*.5-24,232},{D+60,-W*.5+21,226},3,10,Twine);
        J.Box({D+61,-W*.5+3,221},{4,18,12},Twine);
        J.Beam({D+60,-W*.5-12,217},{D+60,-W*.5+18,213},3,6,Twine);
    }
    else
    {
        Rosette(J,{D+27,0,H+57},30.,Frame,Light);
        for (double B:{-74.,74.})
        {
            J.Beam({D,B,221},{D+48,B,221},6.,8.,Frame);
            Lamp(J,{D+42,B,184});
        }
    }
    for(double S:{-1.,1.})
    {
        const double C=Old?W-8.:W-11.;
        Ivy(J,{D+19.,S*C,H+10.},Old?(S>0.?22:13):S>0.?12:5,Old);
        if (Old && S>0.) Ivy(J,{D+16.,S*(C-23.),H+31.},14,true);
    }
    Rafters(J,D,W,H,true,Old && Mended<3,Roof);
}

void Market(FJoinery& J,double D,double W,const FHouseLook* Look)
{
    const auto Tint=[](const FString& Hex,ESurface Type)
    {
        FFinish Ink(0,Type);
        Ink.Dye=FColor::FromHex(Hex);
        return Ink;
    };
    const auto Stripe=Look?Tint(Look->Roof,Fabric):Linen;
    const auto Frame=Look?Tint(Look->Trim,Grain):Brown;
    const auto Pale=Look?Tint(Look->Wall,Grain):Honey;
    const bool Berries=Look && Look->Id==TEXT("berry");
    const bool Garden=Look && Look->Id==TEXT("sage");
    const auto Head=Garden?307.:Berries?313.:294.;
    const double Front=D+23,Back=-D*.83;
    for (double S:{-1.,1.})
    {
        const double V=S*(W-23.);
        for (double A:{Front,Back})
        {
            J.Box({A,V,24.},{29,29,52},Slate);
            J.Box({A,V,52.},{32,32,10},Stone);
            J.Pole({A,V,55},{A,V,267},9,Frame);
            J.Pole({A,V,241},{A,V,257},13.,Pale);
            J.Pole({A,V,191},{A,V,197},10.5,Brass);
            J.Pole({A,V,78},{A,V,87},10.5,Stripe);
            J.Pole({A,V,262},{A,V,277},10,Brass,7,.1);
            J.Beam({A,V,182},{A,V-S*62.,241},10.,13.,Pine);
        }
        J.Beam({Back,V,238},{Front+63.,V,238},14,12,Frame);
        J.Beam({Back,V,243},{-7,V,Head},11,16,Pale);
        J.Beam({-7,V,Head},{Front+63,V,242},11,16,Pale);
        J.Beam({Front,V,166},{Front+52,V,235},9,11,Pine);
        J.Box({Front-27,V-S*6,67},{64,48,13},Pale);
        J.Box({Front-27,V-S*6,35},{56,38,59},Pine);
        for (int I:{0,1}) J.Box({Front-27,V-S*6,17.+38.*I},{61,42,6},Frame);
        Posies(J,{Front-24,V,76},false);
        // Side returns leave the whole front of the shelf accessible.
        for(int I=0;I<4;++I)
            J.Beam({Back+6,V,16.+17*I},{Front-22,V,16.+17*I},8,16,I%2?Pine:Pale);
        J.Box({1,V,78},{2*D-29.,32,11},Frame);
        Lamp(J,{Front+45.,V,201});
        for(int I=0;I<5;++I)
        {
            const auto B=FVector(Back+47+36*I,V,210.+8.*FMath::Sin(I*8.));
            J.Pole(B,B+Upward*(237.-B.Z),1.6,Twine,5);
            for (double K:{-1.,1.})
                J.Pole(B,B+Along*(K*7.)-Upward*28.,3.,FFinish(0x73924b,Fabric),6,1.74);
            J.Pole(B,B-Upward*17.,4.,Garden?FFinish(0x8da951,Fabric):Berries?FFinish(0x922b37):Honey,6,1.87);
        }
    }
    J.Beam({-7,-W-14,Head},{-7,W+14,Head},15,11,Pine);
    J.Beam({Front,-W,236},{Front,W,236},12,11,Frame);
    J.Beam({Back,-W,247},{Back,W,247},14,15,Frame);
    // One high spar, a short back and a deep scalloped canopy. The
    // choice sets its dye, cut, fruit, trims and rear display.
    const int Stripes=Garden?9:Berries?13:11;
    Shade(J,{-7,-W,Head+7},{-7,W,Head+7},Front+83,Head-244.,Stripes,Stripe,true);
    Shade(J,{-7,-W,Head+7},{-7,W,Head+7},Back-9,Head-238.,Stripes,Stripe,false);
    for (int I=0;I<5;++I)
        J.Beam({Back,-W+22,12.+16*I},{Back,W-22,12.+16*I},13,15,I%2?Pine:Honey);
    J.Box({Back,0,91},{62,2.*W-29,12},Frame);
    J.Box({Back,0,154},{41,2.*W-29,9},Pale);
    const FFinish Harvest(Berries?0xb94452:Garden?0x8ba94a:0xe39639,Plaster);
    for(int I=-2;I<=2;++I)
    {
        const auto O=FVector(Back,I*61,98);
        J.Box(O,{42,58,6},Pine);
        for (double S:{-1.,1.})
        {
            J.Box(O+AcrossPlot*(S*28.)+Upward*10.,{45,5,20},Pine);
            J.Box(O+Along*(S*20.)+Upward*8.,{5,57,17},Honey);
            J.Box(O+Along*(S*20.)+Upward*7.,{7,19,5},Frame);
        }
        for(int K=-1;K<=1;++K)
            for (double S:{-1.,1.})
            {
                const FVector C=O+FVector(S*8.,K*16.,15.+2.*FMath::Cos(K*14.+I));
                auto Color=I==0?Harvest:I<0?FFinish(0xb74227,Plaster):FFinish(0x7a963a,Plaster);
                J.Pole(C-Upward*7.,C,6.,Color,7,1.41);
                J.Pole(C,C+Upward*9.,8.5,Color,7,.74);
                J.Pole(C+Upward*7.,C+Upward*12.+Along*4.,1.5,Brown,5);
            }
        const auto Bottle=O+Upward*61.;
        J.Pole(Bottle,Bottle+Upward*21.,12.,I%2?Stripe:Brick,9,1.23);
        J.Pole(Bottle+Upward*21.,Bottle+Upward*29.,15.,I%2?Stripe:Brick,9,.5);
        J.Pole(Bottle+Upward*29.,Bottle+Upward*35.,8.,Cream);
        if (Garden) Posies(J,Bottle+Upward*35.,false);
    }
    // Brass medallion with a little sheaf above the counter.
    const auto Crest=FVector(Front+80.,0,252.);
    J.Pole(Crest-Along*9.,Crest,34.,Frame,20);
    J.Pole(Crest, Crest+Along*2.,30.,Brass,20);
    J.Pole(Crest+Along*2.,Crest+Along*4.,27.,Stripe.Shade(.84),20);
    for (int I=-1;I<=1;++I)
    {
        const auto A=Crest+FVector(5,0,-19),B=Crest+FVector(5,I*14,I?11:22);
        J.Pole(A,B,1.7,Cream,6);
        for (int K=0;K<5;++K)
        {
            const auto L=FMath::Lerp(A,B,.28+K*.123);
            J.Pole(L,L+FVector(0,K%2?5.:-5.,7.),3.,Cream,5,.43);
        }
    }
}

} // namespace

bool LotWork::Draw(ACampState& State,FLotScene& Scene,const FLotState& Lot,const FPlot& Plot,const FHouseLook* Look)
{
    const bool Stall=Lot.Id==TEXT("kitchen");
    const bool Forge=Lot.Id==TEXT("forge");
    const bool Done=Lot.Stage==3;
    // Artist-built final choices stay intact. The food counter alone
    // trades a second cottage silhouette for an open canvas market.
    if (Done && !Stall && Look && CampScenery::Model(TEXT("VillageLot_")+Look->Id)) return false;
    if (!CampScenery::Shader(TEXT("M_Build"))) return false;
    FJoinery J;
    const auto D=Plot.Depth*.5,W=Plot.Width*.5;
    if (Done && Stall) Market(J,D,W,Look);
    else if (Forge)
    {
        Lodge(J,D,W,true,Lot.Quarters,FFinish(Lot.Quarters<3?0x645b58:0x586675,Tile));
        Scene.Exteriors.Add(Lot.Id);
    }
    else if (Done && Lot.Id!=TEXT("pavilion"))
    {
        auto Roof=FFinish(0x37757d,Tile);
        if (const auto* Vote=State.Story.Find(TEXT("pick_shingles")); Vote && Lot.Id==TEXT("cabin"))
        {
            int32 Votes=0;
            for (int32 Pick:Vote->Picks) Votes+=(Pick==2)-(Pick==1);
            if (Votes>0) Roof=FFinish(0x555479,Tile);
        }
        Lodge(J,D,W,false,0,Roof);
    }
    else if (!Done) Trestle(J,D,W,Lot.Stage,Stall,State.Story.Posted()==Lot.Id);
    else return false;
    const auto Where=FTransform(FRotator(0,Plot.Facing,0),Plot.Centre);
    auto* Model=J.Make(State,Where,Lot.Id);
    if (!Model) return false;
    Scene.Parts.Add(Model);
    CAMP_LOG(Display,TEXT("LOT work %s stage=%d triangles=%d"),*Lot.Id,Lot.Stage,J.Index.Num()/3);
    return true;
}

// A landing for the ceremony, with the same stone rim and plank
// walk whether or not the painted pavilion is installed.
void LotWork::Stage(ACampState& State,FLotScene& Scene,const FPlot& Plot)
{
    namespace V=VillageSquare;
    FJoinery J;
    const FFinish Grey(0x737578,Rock),Paver(0x998976,Rock),Gilt(0xd99a4b,Steel);
    const FFinish Cedar(0x79442b),Blue(0x285061,Fabric),Ruby(0x9f3837,Fabric);
    const FVector C(V::Front,0,0);
    const double H=LaterDays::Stage;
    auto Disk=[&](double Z,double Top,double R,FFinish Paint)
    {
        J.Pole(C+Upward*Z,C+Upward*Top,R,Paint,32);
    };
    // Chamfered foot, granite courses, coping and concentric brass bands.
    Disk(-4,25,368,Grey.Shade(.66));
    Disk(25,92,354,Grey.Shade(.91));
    Disk(34,41,358,Paver);
    Disk(89,104,363,Grey.Shade(.68));
    Disk(103,111,370,Paver);
    Disk(111,112,341,Gilt);
    Disk(112,113,335,Grey);
    Disk(113,113.4,210,Brass);
    Disk(113.4,114,202,Grey.Shade(.83));
    // Dress the exposed courses as individual wedges with a bevel
    // on the top and bottom. The dark core shows through the joints.
    auto Course=[&](double R0,double R1,double Z0,double Z1,int Count,double Phase,FFinish Paint)
    {
        const double Step=360./Count;
        for (int I=0;I<Count;++I)
        {
            const auto Colour=Paint.Shade(.91+.025*((7*I+3)%9));
            const FVector A=FRotator(0,I*Step+Phase+.11,0).Vector();
            const FVector B=FRotator(0,(I+1)*Step+Phase-.11,0).Vector();
            auto U=[&](double R,double Z){ return C+A*R+Upward*Z; };
            auto Vt=[&](double R,double Z){ return C+B*R+Upward*Z; };
            const double Bevel=FMath::Min(1.95,(Z1-Z0)*.26);
            J.Face(U(R1-Bevel,Z0),Vt(R1-Bevel,Z0),Vt(R1,Z0+Bevel),U(R1,Z0+Bevel),Colour.Shade(.87));
            J.Face(U(R1,Z0+Bevel),Vt(R1,Z0+Bevel),Vt(R1,Z1-Bevel),U(R1,Z1-Bevel),Colour);
            J.Face(U(R1,Z1-Bevel),Vt(R1,Z1-Bevel),Vt(R1-Bevel,Z1),U(R1-Bevel,Z1),Colour.Shade(1.2));
            J.Face(U(R0,Z1),U(R1-Bevel,Z1),Vt(R1-Bevel,Z1),Vt(R0,Z1),Colour);
            J.Face(U(R0,Z0),U(R1,Z0),U(R1,Z1),U(R0,Z1),Colour.Shade(.7));
            J.Face(Vt(R0,Z0),Vt(R0,Z1),Vt(R1,Z1),Vt(R1,Z0),Colour.Shade(.7));
        }
    };
    Course(335,372,2,26,32,0,Grey);
    Course(345,361,27,58,32,5.625,Grey.Shade(.82));
    Course(345,361,59,90,32,0,Grey.Shade(.86));
    Course(341,367,91,102,32,5.625,Grey);
    Course(338,373,103,111.5,32,0,Paver);
    Course(214,330,109,113.25,32,0,Grey.Shade(.88));
    for (int I=1;I<16;++I)
    {
        const auto Turn=FRotator(0,I*22.5,0);
        const auto N=Turn.Vector(),Across=Turn.RotateVector(AcrossPlot);
        const auto Base=C+N*361.+Upward*59.;
        const auto Tip=Base+N*8.;
        J.Pole(Base-N*2.,Tip,11.,Slate.Shade(.7),8);
        J.Pole(Tip,Tip+N*1.6,9.,Gilt,8);
        J.Pole(Tip+N*1.6,Tip+N*3.,6.,Deep,8,.68);
        for (double S:{-1.,1.})
        {
            J.Beam(Base+Across*9.*S,Base+Across*28.*S-Upward*7.,2.6,3.6,Gilt);
            J.Beam(Base+Across*9.*S,Base+Across*28.*S+Upward*7.,2.6,3.6,Gilt);
        }
    }
    // Turn a hammered star into a mark the whole group can stand on.
    for (int I=0;I<16;++I)
    {
        const auto Angle=FRotator(0,22.5*I,0);
        const auto U=Angle.Vector(),Vt=Angle.RotateVector(AcrossPlot);
        const auto Centre=C+Upward*114.4;
        const auto Tip=Centre+U*(I%2?117.:187.);
        J.Triangle(Centre,Tip,Centre+U*48.+Vt*9.,Gilt);
        J.Triangle(Centre,Centre+U*48.-Vt*9.,Tip,Honey.Shade(.8));
        const auto Band=C+U*260.+Upward*113.3;
        J.Triangle(Band-U*23.,Band+U*23.,Band+Vt*10.,Gilt);
        J.Triangle(Band-U*23.,Band-Vt*10.,Band+U*23.,Brass);
    }
    Disk(114.55,115,38,Gilt);
    Disk(115,115.5,29,Deep);
    // Seven shallow treads laid across the existing continuous ramp.
    for (int I=0;I<7;++I)
    {
        const double X=V::StepX+V::Run*(.5-(I+.5)/7.);
        const double Rise=H*(I+1)/7.;
        J.Box({X,0,Rise*.5-2.},{V::Run/7.+2,221,Rise+3},Grey.Shade(.74));
        J.Box({X+2.,0,Rise-4.},{V::Run/7.+4,223,8},Paver);
        J.Box({X+14.,0,Rise-5.},{2,215,2},Gilt);
    }
    for (double S:{-1.,1.})
    {
        J.Beam({V::StepX-80,S*125,114},{V::StepX+90,S*125,2},31,52,Grey);
        J.Beam({V::StepX-82,S*125,141},{V::StepX+90,S*125,27},35,7,Paver);
        J.Box({535,S*125,33},{43,44,66},Slate);
        J.Box({535,S*125,67},{48,48,11},Gilt);
        J.Box({535,S*125,74},{51,51,10},Grey);
        // Lantern posts at the bottom of the steps, with a gilt
        // cornice, panes under the cap and a small amber finial.
        J.Box({535,S*125,93},{29,29,31},Light);
        for (double A:{-1.,1.}) for (double B:{-1.,1.})
            J.Box({535+A*14.,S*125+B*14.,93},{4,4,32},Iron);
        J.Box({535,S*125,111},{39,39,6},Gilt);
        J.Pole({535,S*125,114},{535,S*125,136},26.,Deep,8,.27);
        J.Pole({535,S*125,135},{535,S*125,144},6.,Brass,8,.32);
        J.Beam({V::StepX-82,S*125,145},{V::StepX+85,S*125,36},14,3.,Gilt);
        J.Beam({V::StepX-82,S*125,117},{V::StepX+77,S*125,17},28,32.,Slate);

    }

    // The first and last planks are let into the two stone floors.
    J.Box({-525,0,52},{585,389,104},Cedar.Shade(.64));
    for (int I=0;I<24;++I)
    {
        const auto X=-232.-I*22.;
        J.Box({X,0,106.},{21.4,V::WalkWidth,17},Cedar.Shade(.98+.1*(I*7%5)));
        for (const double S:{-1.,1.})
            J.Pole({X,S*177.,114.6},{X,S*177.,116},2.2,Gilt,6);
    }
    for (const double S:{-1.,1.})
    {
        const auto Y=S*199.;
        J.Box({-498,Y,91},{485,13,52},Cedar);
        J.Box({-498,Y,114},{485,17,6},Honey);
        FVector EndPost=FVector::ZeroVector;
        for (int I=0;I<4;++I)
        {
            const FVector P(-262.-I*145.,Y,0);
            J.Box(P+Upward*93.,{19,19,186},Cedar);
            J.Box(P+Upward*152.,{23,23,9},Gilt);
            J.Box(P+Upward*190.,{25,25,12},Honey);
            J.Box(P+Upward*123.,{27,27,17},Brown);
            J.Box(P+Upward*129.,{29,29,4},Gilt);
            J.Box(P+Upward*198.,{27,27,4},Brass);
            J.Pole(P+Upward*200.,P+Upward*213.,7.,Gilt,8,1.65);
            J.Pole(P+Upward*213.,P+Upward*221.,13.,Brown,8,.84);
            J.Pole(P+Upward*221.,P+Upward*228.,11.,Gilt,8,.12);
            if (I) J.Beam(P+Upward*150.,EndPost+Upward*150.,7.,7.,Oak);
            if (I)
            {
                const FVector A=P+Upward*174.,B=EndPost+Upward*174.;
                J.Cord(A,B,17.,2.1,Twine);
                for (int L=0;L<5;++L)
                {
                    const double U=.16+.17*L;
                    const auto M=FMath::Lerp(A,B,U)-Upward*(68.*U*(1.-U));
                    const auto Dye=(L+I)%2?Ruby:Blue;
                    const auto Tip=M-Upward*(L%2?32.:42.);
                    J.Triangle(M-Along*10.,M+Along*10.,Tip,Dye);
                    J.Triangle(M+Along*10.,M-Along*10.,Tip,Dye);
                }
            }
            EndPost=P;
        }
    }

    if (CampScenery::Model(TEXT("NamingPavilion")))
    {
        // Scale about the floor. The deck stays flush with the walk
        // and the eaves rise above the smithy.
        auto* Roof=CampScenery::Piece(State,TEXT("NamingPavilion"),FTransform(FRotator(0,Plot.Facing-90,0),
            V::Orchestra(Plot)+FVector(0,0,H*(1.-V::High)),FVector(1.75*V::Across,1.75*V::Along,1.35*V::High)));
        Roof->ComponentTags.Add(FName(*Plot.Id));
        Scene.Parts.Add(Roof);
    }
    else
    {
        const auto Rear=FVector(V::Rear,V::Side,0);
        const FRotator Axis(0,Plot.Facing,0);
        auto Piece=[&](const TCHAR* Shape,double Z,FVector Size,const TCHAR* Dye)
        {
            auto* Part=CampScenery::Shape(State,Shape,Plot.Local(Rear.X,Rear.Y,Z),Size*.01,Dye,Axis);
            Part->ComponentTags.Add(FName(*Plot.Id));
            Scene.Parts.Add(Part);
        };
        Piece(TEXT("Cylinder"),H*.5,{V::Along*740,V::Across*740,H},TEXT("77706e"));
        Piece(TEXT("Cone"),803,{V::Along*847,V::Across*847,415},TEXT("984e34"));
        for (int I=0;I<8;++I)
        {
            const auto U=FRotator(0,22.5+I*45.,0).Vector()*FVector(V::Along,V::Across,1.);
            const auto B=Rear+U*310.;
            J.Pole(B+Upward*110.,B+Upward*612.,24,Cedar);
            J.Pole(B+Upward*110.,B+Upward*187.,39,Grey);
            J.Pole(B+Upward*185.,B+Upward*196.,34,Brass);
            J.Pole(B+Upward*561.,B+Upward*612.,32,Gilt);
        }
    }
    if (auto* Model=J.Make(State,FTransform(FRotator(0,Plot.Facing,0),Plot.Centre),Plot.Id))
        Scene.Parts.Add(Model);
}

void LotWork::Sill(ACampState& State,USceneComponent& Pivot,bool Nailing,TArray<TWeakObjectPtr<USceneComponent>>& Parts)
{
    FJoinery J;
    for (double S:{-1.,1.})
    {
        J.Beam({0,-118,S*92},{0,118,S*92},16,13,S<0?Brown:Oak);
        for (double B:{S*106.,S*43.})
        {
            J.Box({0,B,0},{15,15,186},Pine);
            J.Box({0,B,98},{11,11,12},Honey);
            for (double K:{-1.,1.}) J.Pole({6,B,K*89},{11,B,K*89},3.5,Ring);
        }
        J.Beam({0,S*105,-65},{0,S*42,73},13,9,Oak);
        J.Beam({0,S*105,48},{0,S*62,94},12,9,Brown);
        for(int I=-1;I<=1;++I) J.Box({-9,S*75+I*19,-54},{6,18,67},I?Pine:Honey);
        for (double B:{-86.,70.}) J.Box({0,S*44,B},{17,20,9},Brown);
    }
    J.Beam({0,-47,69},{0,47,69},17,12,Oak);
    J.Beam({0,-47,-37},{0,47,-37},19,10,Brown);
    const double Lift=Nailing?22.:52.;
    J.Beam({11.5,-111,Lift},{11.5,111,Lift},9,9,Brown);
    for(double S:{-1.,1.})
    {
        J.Pole({11.5,S*11,Lift},{11.5,S*30,Lift},6.,Twine,8);
        for (double B:{43.,106.})
        {
            J.Box({16,S*B,Lift},{6,10,16},Iron);
            J.Pole({19,S*B,Lift},{21,S*B,Lift},2.3,Brass);
        }
    }
    auto* Wall=J.Make(State,Pivot.GetComponentTransform(),TEXT("Hinge"));
    if (!Wall) return;
    Wall->AttachToComponent(&Pivot,FAttachmentTransformRules::SnapToTargetNotIncludingScale);
    Parts.Add(Wall);
}
