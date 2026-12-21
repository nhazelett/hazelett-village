#include "ValleyScene.h"
#include "Camp.h"
#include "CampScenery.h"

namespace ValeView
{
namespace
{
const FVector Up(0,0,1);
const FColor Bark=Dye(TEXT("50352b")),Heart=Dye(TEXT("855130")),Light=Dye(TEXT("bb8851")),
    Iron=Dye(TEXT("384841")),Pine=Dye(TEXT("325956")),Pale=Dye(TEXT("e7c689")),
    Copper=Dye(TEXT("b86d36")),Gold=Dye(TEXT("ffd575")),Clay=Dye(TEXT("af4a31"));
const FColor Boards[]={Dye(TEXT("ab7548")),Dye(TEXT("95623d")),Dye(TEXT("b68150")),
    Dye(TEXT("885d3e")),Dye(TEXT("a87b59")),Dye(TEXT("8b6d54"))};

void SkyBell(Mesh& Art,Mesh& Hit,FVector Root)
{
    // Four open faces let the player stand underneath and frame the shoreline.
    const auto P=[&](double X,double Y,double Z){return Root+FVector(X,Y,Z);};
    for (int I=0;I<4;++I)
    {
        const FRotator Turn(0,90*I,0);
        const FVector N=Turn.Vector(),R=Turn.RotateVector(FVector::RightVector);
        const FVector Foot=Root+N*174.+R*174.;
        Hit.Box(Foot+Up*165,{26,26,330},Heart);
        Art.Box(Foot+Up*165,{24,24,330},Heart);
        Art.Box(Foot+Up*14,{36,36,27},Iron);
        Art.Box(Foot+Up*299,{31,31,17},Copper);
        Art.Box(Root+N*174.+Up*322,{29,419,27},Bark,Turn);
        for(int S:{-1,1})
            Art.Beam(Root+N*174.+R*S*171.+Up*216.,Root+N*174.+R*S*77.+Up*316.,17,21,Light);
        // Layered copper eaves, with four slightly lifted corners.
        for (int K=0;K<15;++K)
        {
            const double U=K/15.,D=227.-K*14.;
            const double H=342.+178.*U*U+12.*U;
            Art.Box(Root+N*D+Up*H,{24.,D*2.+14.,13.+22.*U},K%4==0?Iron:Pine,Turn);
            Art.Box(Root+(N+R)*D+Up*(H+9.),{21,21,27},Copper,Turn);
        }
        Art.Box(Root+N*233.+Up*337.,{24,481,22},Light,Turn);
    }
    Art.Box(P(0,0,540),{65,65,56},Pine);
    Art.Box(P(0,0,583),{21,21,95},Copper);
    Art.Box(P(0,0,637),{27,27,27},Gold,FRotator(45,0,0));
    Art.Box(P(0,0,324),{389,25,24},Bark);
    Art.Box(P(0,0,300),{17,17,53},Iron);
    const double Radii[]={49.,52.,52.,45.,38.,35.,31.,25.,10.};
    for (int J=0;J<8;++J)
        for(int K=0;K<16;++K)
        {
            const FVector N=FRotator(0,K*22.5,0).Vector(),R=FRotator(0,(K+1)*22.5,0).Vector();
            const auto A=P(0,0,221.+J*9.);
            Art.Quad(A+N*Radii[J],A+R*Radii[J],A+R*Radii[J+1]+Up*9.,A+N*Radii[J+1]+Up*9.,
                J==1||J==6?Gold:Copper);
        }
    Art.Box(P(0,0,225),{12,12,54},Bark);
    Art.Box(P(0,0,211),{23,23,23},Gold,FRotator(45,0,0));
}

void Dock(ACampState& State,const Vale::Jetty& J)
{
    const bool Sky=J.Pool==3,Fox=J.Pool==2;
    Mesh Art,Hit;
    const double L=J.Length*100.,W=J.HalfWidth*100.;
    const FVector Dir(double(J.Direction),0,0),Side(0,double(J.Direction),0);
    auto P=[&](double D,double Y,double Height=0.)
    {
        return At(J.Start,J.Deck(.01*D))+Dir*D+Side*Y+Up*Height;
    };
    FRandomStream Rand(88277+J.Pool*357);
    const int Count=FMath::RoundToInt(L/32.);
    for(int K=0;K<Count;++K)
    {
        const double A=L*K/Count,B=L*(K+1)/Count,D=(A+B)*.5;
        Hit.Quad(P(A,-W),P(B,-W),P(B,W),P(A,W),Heart);
        const FRotator Tilt=(P(B,0)-P(A,0)).Rotation();
        Art.Box(P(D,0,-7.),{FVector::Dist(P(A,0),P(B,0))-1.,W*2.+6.,14},Boards[Rand.RandRange(Fox?2:0,Sky?2:5)],Tilt);
        for(double S:{-1.,1.}) Art.Box(P(D,S*(W-44.),1.),{3,3,2},Iron);
    }
    const int Segments=FMath::CeilToInt(L/223.);
    for (double S:{-1.,1.})
    {
        const double Y=S*(W-10);
        for(int I=0;I<=Segments;++I)
        {
            const double D=L*I/Segments;
            const FVector Base=P(D,Y);
            Art.Box(Base-Up*104.,{22,22,425},Bark);
            Art.Box(Base+Up*109.,{32,32,13},Sky?Copper:Light);
            for(int Ring=0;Ring<3;++Ring)Art.Box(Base+Up*(71+Ring*5.),{26,26,4.5},Ring==1?Light:Pale);
            if(I==Segments)continue;
            const auto Next=P(L*(I+1)/Segments,Y);
            Art.Beam(Base-Up*21,Next-Up*21,24,31,Bark);
            Art.Beam(Base+Up*94,Next+Up*94,15,14,Heart);
            Art.Beam(Base+Up*45,Next+Up*45,9,11,Light);
            Hit.Beam(Base+Up*47,Next+Up*47,18,97,Heart);
            if(Fox && I%2==1) Art.Beam(Base+Up*13,Next+Up*92,7,12,Iron);
        }
    }
    const auto Edge=P(L-10.,0,0);
    Art.Box(Edge+Up*91.,{19,W*2,14},Heart);
    Art.Box(Edge+Up*41.,{13,W*2,11},Light);
    Hit.Box(Edge+Up*47.,{17,W*2,98},Heart);
    if(Sky) SkyBell(Art,Hit,P(L-211,0));
    else if (Fox)
    {
        const FVector Pole=P(L-41,W-22);
        Art.Box(Pole+Up*178,{16,16,372},Bark);
        Art.Box(Pole+Up*364,{24,24,19},Gold);
        for(int I=0;I<12;++I)
        {
            const FVector R=Pole+Up*317.-FVector(14.*FMath::Sin(I*.7),16.*I,I*2.);
            Art.Box(R,{6,20,79.-6.*I},I==2?Pale:Clay,FRotator(0,18.*FMath::Cos(I*.7),0));
        }
        // Fishing net strung on the outside rail, above the water.
        for (int I=0;I<20;++I)
        {
            const double X=L-453.+I*19.;
            for(double S:{1.,-1.})
                Art.Beam(P(X,-W-3,87),P(X+S*53.,-W-9,-47),1.7,2.3,Pale);
        }
    }
    else
    {
        // Pairs of copper rests clasp the side rail. The cane tapers
        // toward the line, and the cork sits on the actual pond surface.
        for(int K=0;K<3;++K)
        {
            const double D=L-360.+K*68.;
            const auto Rest=P(D,W-10.,105.);
            const auto Butt=Rest-Dir*3.-Side*31.-Up*20.;
            Art.Box(Rest-Up*9.,{17,19,6},Copper);
            for(double S:{-1.,1.})
                Art.Box(Rest+Dir*(S*5.),{3,7,15},Iron);
            Art.Beam(Butt,Rest,4.7,4.7,Bark);
            for(double Ring:{.03,.13,.8,.88})
            {
                const auto A=Butt+(Rest-Butt)*Ring;
                Art.Beam(A,A+(Rest-Butt)*.05,5.7,5.7,Copper);
            }
            const auto Hub=Butt+(Rest-Butt)*.57-Up*6.;
            Art.Beam(Hub-Dir*6.,Hub+Dir*6.,3,3,Iron);
            for(int Lug=0;Lug<8;Lug++)
            {
                const double T=UE_DOUBLE_PI*Lug/4.;
                const FVector Arm=Up*FMath::Cos(T)+Side*FMath::Sin(T);
                Art.Box(Hub+Arm*4.,{6.3,3,3.5},Lug%2?Copper:Iron);
            }
            auto Tip=Rest;
            for(int Segment=1;Segment<=7;++Segment)
            {
                const double T=Segment/7.;
                const double Lift=(122.+K*15.)*T-49.*T*T;
                const auto Next=Rest+Side*((192.+K*16.)*T)+Dir*((K-1)*23.*T)+Up*Lift;
                const double Width=3.65-T*2.43;
                Art.Beam(Tip,Next,Width,Width,Light);
                if(Segment%2)Art.Beam(Next,Next+(Tip-Next)*.074,Width+1.1,Width+1.1,Clay);
                Tip=Next;
            }
            FVector Cork=Tip+Side*(7.+K);
            Cork.Z=100.*Vale::Land().Sample({Cork.X*.01,Cork.Y*.01},&Vale::Vertex::WaterZ);
            const auto Sag=(Tip+Cork)*.5+Dir*(3.+K)-Up*11.;
            Art.Beam(Tip,Sag,.43,.43,Pale);
            Art.Beam(Sag,Cork+Up*10.,.43,.43,Pale);
            Art.Box(Cork+Up*2.,{7,7,8},Clay,FRotator(0,45,0));
            Art.Box(Cork+Up*7.,{7,7,3},Pale,FRotator(0,45,0));
            Art.Box(Cork+Up*10.,{3,3,5},Copper);
        }
        BeaconLight(State,P(L-61,-W+5),90.);
    }
    Hit.Build(State,*FString::Printf(TEXT("PierWalk_%d"),J.Pool),Surface::Hidden,true);
    Art.Build(State,*FString::Printf(TEXT("Landing_%d"),J.Pool),Surface::Paint);
}

// Thin, folded leaves with two faces. No transparent cards or per-blade ticks.
void Blade(Mesh& M,FVector Base,FVector Tip,FVector R,FVector Bow,FColor Tint)
{
    const FVector Mid=(Base+Tip)*.5+Bow;
    M.Quad(Base-R*.4,Mid-R,Mid+R,Base+R*.4,Tint);
    M.Quad(Base+R*.4,Mid+R,Mid-R,Base-R*.4,Tint);
    M.Quad(Mid-R,Tip-R*.06,Tip+R*.06,Mid+R,Tint);
    M.Quad(Mid+R,Tip+R*.06,Tip-R*.06,Mid-R,Tint);
}

void ReedBeds(ACampState& State,int Id)
{
    const auto& L=Vale::Ponds[Id];
    const auto& Atlas=Vale::Land();
    FRandomStream Rand(38891-Id*594);
    const FColor Leaf[]={Dye(TEXT("51723a")),Dye(TEXT("5e8136")),Dye(TEXT("96a548")),
        Dye(TEXT("9e9853")),Dye(TEXT("728d5c"))};
    const FColor Bloom=Id%2==0?Dye(TEXT("ffe4b2")):Dye(TEXT("ebc3cf"));
    Mesh Rush;
    const int Tufts=FMath::RoundToInt((L.North+L.East)*.55);
    for(int I=0;I<Tufts;++I)
    {
        const double Angle=(I+double(Rand.FRand()))*2.*UE_DOUBLE_PI/Tufts;
        const XY Normal={FMath::Cos(Angle),FMath::Sin(Angle)};
        XY Center=L.Center+XY{Normal.X*L.North,Normal.Y*L.East};
        // Find the actual irregular shelf. Leave tributaries and dock ramps open.
        for(int K=0;K<4;++K)
            Center=Center-Normal*FMath::Clamp(Atlas.Sample(Center,&Vale::Vertex::Bank),-2.,2.);
        if(FMath::Abs(Atlas.Sample(Center,&Vale::Vertex::Bank))>.65 ||
            Vale::PathEdge(Center)<2.5 || Vale::OnPier(Center,2.8)) continue;
        const double Height=Rand.FRandRange(61.f,163.f);
        const int Size=Rand.RandRange(5,13);
        for(int J=0;J<Size;++J)
        {
            const XY Q=Center+XY{Rand.FRandRange(-1.35f,1.35f),Rand.FRandRange(-1.35f,1.35f)};
            const FVector P=Land(Q,-.09),D=FRotator(0,Rand.FRand()*360.,0).Vector();
            const auto R=FVector::CrossProduct(D,Up);
            const double H=Height*Rand.FRandRange(.7f,1.2f);
            Blade(Rush,P,P+Up*H+D*39.,R*6.,Up*20.,Leaf[J%5]);
            Blade(Rush,P,P+Up*H*.88-R*37.,D*5.,Up*10.,Leaf[(J+3)%5]);
            if (J%3==0)
            {
                const FVector Stem=P+Up*H*1.12+D*11.;
                Rush.Beam(P,Stem,2.2,2.2,Leaf[2]);
                Rush.Beam(Stem-Up*15.,Stem+Up*5.,6.,6.,J%2?Bark:Heart);
            }
        }
        if (I%2!=0 || Id==3)continue;
        for(int J=0;J<7;++J)
        {
            const XY Q=Center-Normal*Rand.FRandRange(2.1f,6.9f)+Normal.Turn()*Rand.FRandRange(-1.9f,1.9f);
            if (Atlas.Sample(Q,&Vale::Vertex::Bank)>-1.2 || Vale::OnPier(Q,1.5))continue;
            const FVector P=At(Q,Atlas.Sample(Q,&Vale::Vertex::WaterZ)+.044+.006*J);
            const double Radius=Rand.FRandRange(15.f,32.f);
            for(int K=0;K<7;++K)
            {
                const auto D=FRotator(0,(K+I)*45.,0).Vector(),E=FRotator(0,(K+1+I)*45.,0).Vector();
                Rush.Quad(P+D*1.,P+D*Radius,P+E*Radius,P+E*1.,Leaf[(I+J)%2]);
                if(J==0)
                    Blade(Rush,P,P+D*11.+Up*13.,FVector::CrossProduct(Up,D)*4.5,D*3.,Bloom);
            }
            if(J==0) Rush.Box(P+Up*6.,{8,8,8},Gold);
        }
    }
    if (auto* Patch=Rush.Build(State,*FString::Printf(TEXT("Reeds_%d"),Id),Surface::Paint,false,false))
        Patch->SetCullDistance(17300.f);
}


// Follow the local channel edge rather than a strip at a fixed offset. A few
// cattails lean out over the water. The exposed cobbles stay below a boot.
// Short batches keep invisible bends out of the view.
void Banks(ACampState& State)
{
    const auto& Atlas=Vale::Land();
    const FColor Reed[]={Dye(TEXT("476237")),Dye(TEXT("66863d")),Dye(TEXT("adab49")),
        Dye(TEXT("c39a50")),Dye(TEXT("738040"))};
    const FColor Gravel[]={Dye(TEXT("77766a")),Dye(TEXT("927c6b")),Dye(TEXT("56595c")),
        Dye(TEXT("847c67")),Dye(TEXT("615a53"))};
    const FColor Iris[]={Dye(TEXT("edc95f")),Dye(TEXT("8369b0")),Dye(TEXT("96a2e4")),Dye(TEXT("ebeab6"))};
    FRandomStream R(543199);
    for(int C=0;C<=3;++C)
    {
        const double Start=C==3?Vale::MouthY(3):-893.;
        const double End=C==1||C==2?Vale::MouthY(C):890.;
        for(double Lo=Start;Lo<End;Lo+=134.)
        {
            Mesh Rush;
            for(double T=Lo+1.;T<FMath::Min(Lo+134.,End);T+=R.FRandRange(4.f,13.f))for(double Side:{-1.,1.})
            {
                const XY Bed=C==0?XY{T,Vale::River(T)}:XY{Vale::Creek(C,T),T};
                if(Vale::OnBridge(Bed,12.) || (Bed-Vale::MillHouse).Len()<28.)continue;
                const XY Normal=C==0?XY{0.,Side}:XY{Side,0.};
                const XY Along=Normal.Turn();
                XY Edge=Bed+Normal*Vale::WaterAt(Bed).Width;
                const auto W=Vale::WaterAt(Edge);
                if(W.Lake || W.CourseId!=C || Vale::OnPier(Edge,6.) ||
                   Vale::PathEdge(Edge)<4. || Vale::OnBridge(Edge,7.))continue;
                const double D=Atlas.Sample(Edge,&Vale::Vertex::Bank);
                if(FMath::Abs(D)>1.32)continue;
                Edge=Edge-Normal*D;
                const double G=Vale::Noise(Edge,38.)+.45*R.FRand();
                const int RockCount=G<.13?R.RandRange(4,10):R.RandRange(1,4);
                for(int I=0;I<RockCount;++I)
                {
                    const XY Q=Edge+Along*R.FRandRange(-2.9f,2.9f)+Normal*R.FRandRange(-.78f,1.01f);
                    const auto P=Land(Q,-.1);
                    const double L=R.FRandRange(16.f,69.f),H=R.FRandRange(13.f,29.f);
                    const auto Top=P+Up*(H-2.7);
                    const double Spin=R.FRand()*360.;
                    const FColor Tint=Gravel[I%5];
                    auto AtAngle=[&](int J)
                    {
                        const auto V=FRotator(0,Spin+60.*J,0).Vector();
                        return FVector(V.X*L,V.Y*L*.69,0.);
                    };
                    for(int J=0;J<6;++J)
                    {
                        const FVector A=AtAngle(J),B=AtAngle(J+1);
                        Rush.Quad(P+A,P+B,Top+B*.63,Top+A*.63,Tint);
                    }
                    const auto Q0=AtAngle(0)*.63,Q1=AtAngle(1)*.63,Q2=AtAngle(2)*.63;
                    Rush.Quad(Top+Q0,Top+Q1,Top+Q2,Top-Q0,Tint);
                    Rush.Quad(Top-Q0,Top-Q1,Top-Q2,Top+Q0,Tint);
                }
                if(G<.02 || R.FRand()<.18f)continue;
                const double Tall=C==2?123.:C==0?73.:87.;
                const int Count=R.RandRange(5,13);
                for(int I=0;I<Count;++I)
                {
                    const XY Q=Edge+Along*R.FRandRange(-2.6f,2.6f)+Normal*R.FRandRange(-.31f,.78f);
                    const auto P=Land(Q,-.078),N=FRotator(0,R.FRand()*360.,0).Vector();
                    const auto Right=FVector::CrossProduct(Up,N);
                    const double Height=Tall*R.FRandRange(.66f,1.29f);
                    const auto Tip=P+Up*Height+N*18.;
                    Blade(Rush,P,Tip-N*51.,Right*5.4,Up*14.,Reed[I%5]);
                    Blade(Rush,P,Tip*.77+P*.23+Right*31.,N*5.2,Up*21.,Reed[(I+C)%5]);
                    if(I%4==1)
                    {
                        Rush.Beam(P,Tip,2.8,2.8,Reed[0]);
                        if(C==2 || (C==0 && I<6))
                            Rush.Beam(Tip-Up*12.,Tip+Up*7.,6.,6.,Bark);
                        else
                        {
                            const auto Flower=Iris[(C+I/4)%4];
                            for(int J=0;J<4;++J)
                            {
                                const auto Out=FRotator(0,90.*J+I,0).Vector();
                                Blade(Rush,Tip,Tip+Out*11.+Up*6.,FVector::CrossProduct(Up,Out)*5.,Up*5.,Flower);
                            }
                        }
                    }
                }
            }
            if(auto* M=Rush.Build(State,*FString::Printf(TEXT("PebbleBank_%d_%d"),C,int(Lo)),Surface::Paint,false,false))
                M->SetCullDistance(16200.f);
        }
    }
}

void Willow(ACampState& State)
{
    Mesh Art,Hit;
    FRandomStream Rand(321978);
    const FVector Root=Land({-323.,-375.7});
    const FVector Bend=Root+FVector(88,18,391);
    const FColor Leaf[]={Dye(TEXT("738d38")),Dye(TEXT("538037")),Dye(TEXT("a0b440")),
        Dye(TEXT("78974c")),Dye(TEXT("97a95c"))};
    Hit.Beam(Root-Up*100.,Bend,197,181,Bark);
    for(int I=0;I<12;++I)
    {
        const double Angle=I*30.;
        const auto R=FRotator(0,Angle,0);
        const FVector N=R.Vector(),E=R.RotateVector(FVector::RightVector);
        const FVector Foot=Root+N*74.,Join=Bend+N*62.;
        Art.Beam(Foot-Up*91.,Join,55,68,I%3?Bark:Heart);
        Art.Beam(Foot+N*165.-Up*38.,Join-Up*233.,51,61,Bark);
        const FVector Twig=Bend+N*Rand.FRandRange(245.f,402.f)+Up*Rand.FRandRange(110.f,457.f);
        const FVector Fork=Join*.55+Twig*.45+Up*91.;
        Art.Beam(Join-Up*11.,Fork,67,76,Heart);
        Art.Beam(Fork,Twig,43,43,Bark);
        for(int J=0;J<9;++J)
        {
            const auto Bud=Twig+N*Rand.FRandRange(-83.f,91.f)+E*Rand.FRandRange(-118.f,118.f)+Up*Rand.FRandRange(-60.f,60.f);
            Art.Beam(Twig,Bud,26,21,Heart);
            const auto Tint=Leaf[(I+J)%5];
            const auto Start=Bud+N*85.+Up*38.;
            Blade(Art,Bud-N*114.,Start,E*105.,Up*82.,Tint);
            Blade(Art,Bud-E*93.,Start+E*97.,N*89.,Up*71.,Leaf[J%5]);
            const auto End=Start-Up*Rand.FRandRange(132.f,392.f)+N*40.+E*17.;
            Blade(Art,Start,End,E*15.,N*33.,Tint);
            for(int K=0;K<14;++K)
            {
                const double T=K/14.;
                const auto Base=FMath::Lerp(Start,End,T)+N*(16.*FMath::Sin(T*UE_DOUBLE_PI*.5));
                const double Fall=61.+28.*FMath::Cos(K*1.4+J*3.);
                const double Out=16.+14.*FMath::Sin(K*1.17+J*.38);
                Blade(Art,Base,Base+E*(K%2?Out:-Out)-Up*Fall,(E+N*FMath::Sin(K*.44))*8.,N*13.,Leaf[(I+K)%5]);
            }
        }
    }
    Hit.Build(State,TEXT("WillowBole"),Surface::Hidden,true);
    Art.Build(State,TEXT("WeepingWillow"),Surface::Paint);
}

void Blind(ACampState& State)
{
    // Looking south over the fen, with an open back onto the path.
    const FVector Root=Land(Vale::ReedHide);
    const auto P=[&](double X,double Y,double Z){return Root+FVector(X,Y,Z);};
    Mesh Wattle,Hit;
    for(double S:{-1.,1.})
    {
        for(double X:{-129.,127.})
        {
            Wattle.Box(P(X,S*198.,96.),{21,21,401},Bark);
            Wattle.Box(P(X,S*198.,254.),{33,33,14},Pale);
        }
        Wattle.Beam(P(-129.,S*198.,256.),P(127.,S*198.,294.),22.,21.,Heart);
        Wattle.Beam(P(-129.,S*198.,61.),P(127.,S*198.,61.),14.,14.,Heart);
        Wattle.Box(P(11.,S*162.,43.),{167,46,13},Light);
        for(double X:{-58.,81.}) Wattle.Box(P(X,S*162.,4.),{21,31,83},Bark);
        Hit.Box(P(3.,S*176.,24.),{275,65,56},Bark);
        Hit.Box(P(-129.,S*198.,157.),{23,23,302},Heart);
        Hit.Box(P(127.,S*198.,157.),{23,23,302},Heart);
    }
    for (int K=0;K<36;++K)
    {
        const double Y=K*11.-193.;
        Wattle.Box(P(-129.,Y,11.),{10,11,181},Boards[K%6]);
        Wattle.Box(P(-129.,Y,229.),{8,11,62},Light);
        for (double Z:{38.,49.,94.,209.})
            Wattle.Box(P(-129.+(K%2?5.:-5.),Y,Z),{6,17,6},Pale);
    }
    Hit.Box(P(-129.,0.,13.),{14,392,176},Light);
    Hit.Box(P(-129.,0.,232.),{12,392,64},Light);
    for(int I=0;I<56;++I)
        Wattle.Beam(P(-172.-I%5*5.,I*8.-220.,263.),P(164.,I*8.-220.,308.),10,17,
            I%3==0?Light:Dye(TEXT("a18d4f")));
    Wattle.Beam(P(93.,-218.,308.),P(93.,218.,308.),22,22,Bark);
    Hit.Build(State,TEXT("FenPosts"),Surface::Hidden,true);
    Wattle.Build(State,TEXT("ReedHide"),Surface::Paint);
}
}

void Shorelines(ACampState& State)
{
    for (const auto& Pier:Vale::Piers) Dock(State,Pier);
    Willow(State);
    Blind(State);
    if(CampScenery::Visible(State))
    {
        Banks(State);
        for (int Id=0;Id<5;++Id) ReedBeds(State,Id);
    }
}
}
