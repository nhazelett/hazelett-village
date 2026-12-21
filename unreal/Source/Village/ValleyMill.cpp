#include "ValleyScene.h"
#include "Camp.h"
#include "CampScenery.h"
#include "Components/PointLightComponent.h"

namespace ValeView
{
namespace
{
const FVector Up(0,0,1);
const FColor Dark=Dye(TEXT("472e24")),Timber=Dye(TEXT("79512d")),Oak=Dye(TEXT("a87845")),
    Wheat=Dye(TEXT("ffd584")),Copper=Dye(TEXT("b14e30")),Whitewash=Dye(TEXT("e3c999")),
    Slate=Dye(TEXT("53514e")),Iron=Dye(TEXT("363c3f")),Verdigris=Dye(TEXT("35625c"));
const FColor Stone[]={Dye(TEXT("6e695c")),Dye(TEXT("948573")),Dye(TEXT("aa9f89")),
    Dye(TEXT("77796e")),Dye(TEXT("746759")),Dye(TEXT("666762"))};
const FColor Pine[]={Dye(TEXT("925b37")),Dye(TEXT("c89357")),Dye(TEXT("b58051")),
    Dye(TEXT("b07841")),Dye(TEXT("92663f"))};

void Cog(Mesh& Disk,int Teeth,double Radius,double OffsetY=0.)
{
    const FVector Hub(0,OffsetY,0);
    Disk.Box(Hub,{31,81,31},Iron);
    for(int I=0;I<Teeth;++I)
    {
        const double Angle=I*(360./Teeth);
        const auto D=FRotator(Angle,0,0).Vector(),E=FRotator(Angle+360./Teeth,0,0).Vector();
        Disk.Box(Hub+D*(Radius+3.),{23,23,17},I%3==0?Oak:Timber,FRotator(Angle,0,0));
        Disk.Beam(Hub+D*(Radius-12.),Hub+E*(Radius-12.),23,19,Timber);
        Disk.Beam(Hub+D*(Radius-4.)+FVector(0,11,0),Hub+E*(Radius-4.)+FVector(0,11,0),6,6,Iron);
        if(I%3==0)
        {
            Disk.Beam(Hub,Hub+D*(Radius-12.),17,13,Oak);
            Disk.Box(Hub+D*(Radius-12.)+FVector(0,13,0),{7,9,7},Iron,FRotator(Angle,0,0));
        }
    }
}

void Lantern(ACampState& State,Mesh& M,FVector Pendulum)
{
    M.Box(Pendulum+Up*46,{6,6,69},Iron);
    M.Box(Pendulum,{27,27,38},Wheat);
    for(int S:{-1,1})
    {
        M.Box(Pendulum+Up*S*21.,{38,38,7},Iron);
        for(int T:{-1,1}) M.Box(Pendulum+FVector(14.*S,14.*T,0),{4,4,46},Iron);
    }
    if(!CampScenery::Visible(State))return;
    auto* L=NewObject<UPointLightComponent>(&State);
    L->SetMobility(EComponentMobility::Movable);
    L->SetCastShadows(false);
    L->SetWorldLocation(Pendulum-Up*25.);
    L->SetLightColor({1,.56f,.22f});
    L->SetAttenuationRadius(518);
    L->SetIntensity(5400.f);
    L->MaxDrawDistance=7100.f;
    L->RegisterComponent();
}

void Barrel(Mesh& Props,FVector Foot,double Height,double Width)
{
    constexpr double Bands[]={0.,.15,.49,.85,1.};
    const auto P=[&](double H,double Turn)
    {
        return Foot+Up*Height*H+FRotator(0,Turn,0).Vector()*(Width*(.92+.11*FMath::Sin(H*UE_DOUBLE_PI*.5)));
    };
    for(int I=0;I<16;++I)
    {
        const double A=I*22.5,B=A+22.5;
        for(int J=1;J<5;++J)
        {
            const double L=Bands[J-1],H=Bands[J];
            Props.Quad(P(L,A),P(L,B),P(H,B),P(H,A),Pine[I%5]);
        }
        for(double H:{.14,.47,.85}) Props.Beam(P(H,A),P(H,B),6,7,Iron);
        Props.Quad(P(1.,A),P(1.,B),Foot+Up*Height+FRotator(0,B,0).Vector(),
            Foot+Up*Height+FRotator(0,A,0).Vector(),Oak);
    }
}
}

void Watermill(ACampState& State,FValleyScene& View)
{
    Mesh M,Hit,Wheel,Transfer;
    const XY House=Vale::MillHouse;
    const FVector Home=At(House,Vale::MillBase);
    auto P=[&](double X,double Y,double Z){return Home+FVector(X,Y,Z);};
    Hit.Box(P(0,20,-109),{1130,902,270},Slate);
    M.Box(P(0,20,-115),{1130,906,267},Stone[0]);
    for(int J=0;J<28;++J)
    {
        const double X=-565.+(J+.5)*1130./28.;
        M.Box(P(X,20,21),{40,904,10},Pine[(J*7+J/3)%5]);
        for(double S:{-1.,1.}) M.Box(P(X,20+S*165,26.3),{5,5,1.1},Iron);
    }
    // Keep the camera above both doors. A line of open windows on the
    // western wall gives a clear view of the moving wheel and the bridge.
    M.Box(P(0,20,558),{1095,859,238},Whitewash);
    Hit.Box(P(0,20,539),{1102,871,218},Slate);
    for(int S:{-1,1})
    {
        const double Y=20+S*437.;
        Hit.Box(P(0,Y,234),{1100,29,430},Slate);
        M.Box(P(0,Y,61),{1116,19,94},Whitewash);
        M.Box(P(0,Y,389),{1116,19,114},Whitewash);
        for(int K=-2;K<=2;++K)
        {
            M.Box(P(K*263,Y,337),{26,31,680},Dark);
            for(int J=0;J<3;++J)
                M.Box(P(K*263,Y+S*15.,30.+16.*J),{31,17,7},J==1?Iron:Oak);
        }
        for(int J=0;J<=2;++J) M.Box(P(0,Y,J*324.+22),{1142,42,33},Timber);
        for(int K=-2;K<=1;++K)
        {
            const double X=K*263+131;
            M.Beam(P(X-98,Y,364),P(X+98,Y,618),24,24,Timber);
            M.Beam(P(X+98,Y,364),P(X-98,Y,618),24,24,Timber);
            for(int J:{-1,1})
            {
                M.Box(P(X+J*96,Y,207),{52,19,227},Whitewash);
                M.Box(P(X+J*73,Y,216),{12,33,240},Timber);
                M.Box(P(X+J*103,Y+S*17.,205),{46,11,192},Verdigris);
                for(double H:{143.,264.}) M.Box(P(X+J*103,Y+S*23.,H),{43,7,8},Dark);
            }
            M.Box(P(X,Y,107),{182,52,16},Oak);
            M.Box(P(X,Y,305),{170,37,14},Timber);
            M.Box(P(X,Y,206),{9,12,192},Dark);
            M.Box(P(X,Y,221),{148,12,10},Dark);
            if(S==1)
                for(int J=0;J<3;++J) M.Box(P(X,Y,331+J*6),{171,61,6},Pine[K+2]);
        }
        // The old solid wall is split on both sides of the through lane.
        const double X=S*552.;
        Hit.Box(P(X,20.,406),{35,895,98},Slate);
        M.Box(P(X,20.,403),{32,892,101},Whitewash);
        for(int T:{-1,1})
        {
            const double Across=20.+T*294.;
            Hit.Box(P(X,Across,192),{32,302,359},Slate);
            M.Box(P(X,Across,186),{29,302,343},Whitewash);
            M.Box(P(X,20.+T*155.,211),{53,33,393},Dark);
            M.Box(P(X,20.+T*349.,346),{30,21,667},Dark);
            M.Box(P(X,20.+T*419.,340),{31,28,661},Dark);
            M.Beam(P(X+S*20.,20.+T*410.,303),P(X+S*20.,20.+T*162.,74),17,18,Timber);
            M.Beam(P(X+S*20.,20.+T*411.,418),P(X+S*20.,20.+T*21.,639),17,18,Timber);
            M.Box(P(X+S*23.,20.+T*232.,187),{12,151,317},Timber);
            for(int K=-3;K<=3;++K) M.Box(P(X+S*31.,20.+T*(232.+K*20.),188),{9,19,295},K%2?Oak:Timber);
            for(int J:{73,277})M.Box(P(X+S*38.,20.+T*232.,J),{11,147,21},Dark);
            M.Box(P(X+S*45.,20.+T*277.,182),{13,15,32},Iron);
            M.Box(P(X+S*7.,20.+T*170.,359),{65,39,44},Oak);
            M.Beam(P(X+S*21.,20.+T*139.,289),P(X+S*21.,20.+T*71.,354),21,21,Timber);
        }
        M.Box(P(X,20.,359),{58,879,26},Dark);
        M.Box(P(X,20.,520),{36,41,309},Dark);
        for(int J=0;J<10;++J)
            M.Box(P(X,20.,657+J*43),{40,869.-J*85.,45},J%2?Oak:Timber);
        for(int T:{-1,1}) M.Beam(P(X+S*29,20+T*480,627),P(X+S*29,20,1109),34,33,Whitewash);
        for(int J=0;J<16;++J)
        {
            const double T=J*34.;
            M.Box(P(0,20+S*T,1111-T),{1350.,59.,23.},J%4?Copper:Dye(TEXT("904531")),FRotator(0,0,45*S));
        }
        M.Box(P(0,20+S*528,586),{1380,43,42},Dark);
        // A wheel rosette identifies the doors from the path.
        for(int I=0;I<12;++I)
        {
            const auto A=FVector(0,FMath::Cos(I*UE_DOUBLE_PI/6.),FMath::Sin(I*UE_DOUBLE_PI/6.));
            const auto B=FVector(0,FMath::Cos((I+1)*UE_DOUBLE_PI/6.),FMath::Sin((I+1)*UE_DOUBLE_PI/6.));
            const auto O=P(X+S*38,20.,512.);
            M.Beam(O+A*83.,O+B*83.,19,17,Oak);
            M.Beam(O,O+A*77.,9,11,Wheat);
        }
        M.Box(P(X+S*52,20,512),{29,25,25},Timber);
        Lantern(State,M,P(S*284,79,335));
    }
    M.Box(P(0,20,1112),{1400,58,51},Dark);
    M.Box(P(283,187,997),{112,107,465},Stone[2]);
    M.Box(P(283,187,1221),{143,138,37},Stone[4]);
    // The mill wheel's axle runs east-west. The paddles at the bottom
    // travel south with the current. It has no gameplay timing state.
    const FVector Hub=At({House.X,House.Y-11.5},Vale::Stage(House.X)+2.13);
    // Both paddles and axle are clear of the bank at every wheel angle.
    M.Box(Hub+FVector(0,356,0),{52,883,52},Dark);
    Hit.Box(Hub,{537,170,537},Dark);
    for (int I=0;I<4;++I)
    {
        const double Y=118.+I*177;
        for(double S:{-1.,1.})
        {
            const FVector Foot=Hub+FVector(S*138.,Y,-390);
            M.Box(Foot+Up*187,{29,28,427},Timber);
            M.Beam(Foot+Up*230,Hub+FVector(0,Y,-44),18,25,Oak);
        }
        M.Box(Hub+FVector(0,Y,-40),{368,37,34},Oak);
        M.Box(Hub+FVector(0,Y,8),{99,32,91},Slate);
    }
    for(int I=0;I<33;++I)
        M.Box(Hub+FVector(0,131.+I*18.,-63),{361,17,12},I%3?Oak:Timber);
    Hit.Box(Hub+FVector(0,415,-226),{360,600,342},Slate);
    // A matched pair of visible gears carries the wheel's rotation indoors.
    // Blocking rails and a clear central passage keep footing independent of
    // local animation time. The wheel's axle is a little below the floor.
    M.Box(Hub+FVector(0,813,0),{52,201,52},Dark);
    Cog(Wheel,24,144.,889.);
    Cog(Transfer,14,84.);
    const auto G=Hub+FVector(0,889,231.);
    M.Box(G+FVector(0,-62,0),{27,214,27},Iron);
    for(double S:{-1.,1.})
    {
        M.Box(P(S*109,-357.,219.),{28,31,405},Dark);
        M.Box(P(S*109,-357.,232.),{39,42,28},Oak);
        M.Box(P(S*208,20.,416.),{36,895,51},Timber);
        M.Beam(P(S*208,-410.,260.),P(S*208,-272.,416.),23,29,Oak);
    }
    M.Box(P(0,-357.,237.),{291,37,33},Dark);
    for(int I=0;I<13;++I) M.Box(P(-491.+I*81.,-161,84),{13,14,116},Oak);
    for(double H:{138.,69.}) M.Box(P(0,-161,H),{1006,19,15},Timber);
    Hit.Box(P(0,-287.,181.),{1005,271,323},Dark);
    // Flat workbench, sacks and tied barrels along the far wall.
    for(double X:{-211.,211.})for(double Y:{281.,393.})
        M.Box(P(X,Y,81.),{21,21,121},Timber);
    M.Box(P(0,339.,142.),{474,146,16},Oak);
    Hit.Box(P(0,339.,88.),{474,146,124},Timber);
    for(int I=0;I<7;++I)
        M.Box(P((I-3)*57.,336.,157.),{43,132,14},Pine[I%5]);
    if(CampScenery::Visible(State) && CampScenery::Model(TEXT("burlap_sacks")))
        for(double X:{-107.,53.})
            CampScenery::Piece(State,TEXT("burlap_sacks"),FTransform(FRotator(0,X,0),P(X,325.,162.),FVector(.89)));
    for(double S:{-1.,1.})
    {
        Barrel(M,P(S*341.,347.,26.),152.,67.);
        Barrel(M,P(S*472.,297.,26.),113.,53.);
        Barrel(M,P(S*359.,227.,26.),87.,41.);
        Hit.Box(P(S*397.,299.,97.),{236,216,142},Slate);
        // Gradual, continuous walkable ramp immediately under the stair treads.
        auto Ramp=[&](double T,double Y)
        {
            const XY V={House.X+S*Vale::Blend(Vale::MillEdge,Vale::MillStep,T),Vale::MillMid+Y};
            return At(V,Vale::MillFloor(V));
        };
        const auto A=Ramp(0.,-1.56*S),B=Ramp(1.,-1.56*S),C=Ramp(1.,1.56*S),D=Ramp(0.,1.56*S);
        Hit.Quad(A,B,C,D,Slate);
        for(int I=0;I<8;++I)
        {
            const FVector Center=Ramp((I+.5)/8.,0.);
            M.Box(Center-Up*109,{41,312,218},Stone[I%4]);
            M.Box(Center-Up*4,{42,319,12},Stone[4]);
        }
        for (double Side:{-1.,1.})
        {
            const auto O=Ramp(0.,Side*1.62),End=Ramp(1.,Side*1.62);
            M.Beam(O+Up*88.,End+Up*88.,16,16,Timber);
            M.Beam(O+Up*29.,End+Up*29.,12,14,Oak);
            for(double K:{0.,.5,1.})
            {
                const auto Base=Ramp(K,Side*1.62);
                M.Box(Base+Up*15.,{19,19,170},Dark);
                M.Box(Base+Up*97.,{23,23,11},Oak);
            }
            Hit.Beam(O+Up*45.,End+Up*45.,16,93,Dark);
        }
    }
    View.Pinwheel=Transfer.Build(State,TEXT("MillingGears"),Surface::Paint);
    if(View.Pinwheel)View.Pinwheel->SetWorldLocation(G);
    if (CampScenery::Visible(State))
    {
        for(int K=0;K<4;++K)
        {
            const auto Spot=House+XY{-7.7-.8*(K%2),3.+1.2*(K/2)};
            if(CampScenery::Model(TEXT("burlap_sacks")))
                CampScenery::Piece(State,TEXT("burlap_sacks"),FTransform(FRotator(0,67.-K*25.,0),Land(Spot,-.08),FVector(1.16)));
        }
        if(CampScenery::Model(TEXT("lantern_post")))
            CampScenery::Piece(State,TEXT("lantern_post"),FTransform(FRotator(0,108,0),Land(House+XY{-8.7,-1.85})));
    }
    Wheel.Box({0,0,0},{68,223,68},Oak);
    for(int I=0;I<24;++I)
    {
        const double A=I*15.;
        const FVector D=FRotator(A,0,0).Vector(),E=FRotator(A+15,0,0).Vector();
        for(int S:{-1,1})
        {
            const FVector O(0,S*68.,0);
            Wheel.Beam(O+D*243,O+E*243,20,24,Dark);
            Wheel.Beam(O+D*215,O+E*215,20,20,Oak);
            if(I%3==0)Wheel.Beam(O,O+D*254,21,21,Timber);
        }
        Wheel.Box(D*247,{67.,167.,11.},I%4?Timber:Oak,FRotator(A,0,0));
    }
    View.Wheel=Wheel.Build(State,TEXT("TurningWheel"),Surface::Paint);
    if(View.Wheel)View.Wheel->SetWorldLocation(Hub);
    Hit.Build(State,TEXT("MillFootings"),Surface::Hidden,true);
    M.Build(State,TEXT("Watermill"),Surface::Paint);
}

}
