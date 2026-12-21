#include "ValleyScene.h"
#include "ValleyLookout.h"
#include "ValleyGuides.h"
#include "Camp.h"
#include "CampScenery.h"
#include "Components/TextRenderComponent.h"
#include "Materials/MaterialInterface.h"

namespace ValeView
{
namespace
{
const FColor Slate=Dye(TEXT("545767")),Dark=Dye(TEXT("473528")),Timber=Dye(TEXT("79512d")),
    Oak=Dye(TEXT("a87845")),Wheat=Dye(TEXT("ffd584")),Copper=Dye(TEXT("b14e30")),
    Whitewash=Dye(TEXT("e3c999")),Moss=Dye(TEXT("647343")),Sea=Dye(TEXT("245659"));
const FColor Stone[]={Dye(TEXT("6e695c")),Dye(TEXT("948573")),Dye(TEXT("aa9f89")),
    Dye(TEXT("77796e")),Dye(TEXT("746759")),Dye(TEXT("666762"))};
const FVector Up(0,0,1);

void Gallery(Mesh& M,Mesh& Hit)
{
    using namespace Lookout;
    auto Rail=[&](FVector A,FVector B,bool Upright)
    {
        Hit.Beam(A+Up*49,B+Up*49,16.,105.,Timber);
        M.Beam(A+Up*98,B+Up*98,14,14,Oak);
        M.Beam(A+Up*46,B+Up*46,8,10,Timber);
        if (Upright)
        {
            M.Box(A+Up*46,{14,14,126},Timber);
            M.Box(A+Up*109,{19,19,7},Wheat);
        }
    };
    for (int I=0;I<Steps;++I)
    {
        const FVector A=Tread(I,Inner),B=Tread(I+1,Inner);
        const FVector D=Tread(I,Outer),C=Tread(I+1,Outer);
        // Smooth sloping collision under the separate ashlar treads keeps
        // character motion and the follow camera steady around the curve.
        Hit.Quad(A,B,C,D,Slate);
        M.Quad(A+Up*14.5,B,C,D+Up*14.5,Stone[(I*3+1)%5]);
        M.Quad(D,A,A+Up*15,D+Up*15,Stone[0]);
        M.Beam(A+Up*15,D+Up*15,5,3,Stone[4]);
        for (int S=0;S<2;++S)
        {
            const double R=S?Outer:Inner;
            const FVector X=S?D:B,Y=S?C:A;
            const int Courses=I/3+4;
            Hit.Quad(X,Y,Y-Up*1000,X-Up*1000,Slate);
            for (int J=0;J<Courses;++J)
            {
                const FVector U=X-Up*(45.*J-15.),V=Y-Up*(45.*J-15.);
                M.Quad(U,V,V-Up*45,U-Up*45,Stone[(I+2*J)%6]);
                M.Quad(U-Up*45,V-Up*45,V,U,Stone[(I+2*J)%6]);
            }
            Rail(Tread(I,R),Tread(I+1,R),I%3==0);
        }
    }
    const FVector Top=Landing();
    M.Box(Top-Up*18,{266,218,35},Stone[2]);
    Hit.Box(Top-Up*18,{266,218,36},Slate);
    for(int I=0;I<6;++I)
        M.Box(Top+FVector(-111.+I*44.4,0,-3),{43,218,6},I%2?Oak:Timber);
    // Cantilever over the open arch. Leave enough headroom for arrivals
    // underneath, with railings on every side except the stair opening.
    for(double S:{-1.,1.})
    {
        Rail(Top+FVector(-133,S*109,0),Top+FVector(0,S*109,0),true);
        Rail(Top+FVector(0,S*109,0),Top+FVector(133,S*109,0),true);
        M.Beam(Top+FVector(-127,S*86,-38),Top+FVector(107,S*86,-213),28,32,Timber);
        M.Box(Top+FVector(108,S*86,-319),{33,33,630},Timber);
    }
    Rail(Top+FVector(-133,-109,0),Top+FVector(-133,109,0),true);
    const FVector Nose=Top-FVector(139,0,0);
    M.Box(Nose+Up*62,{27,41,111},Timber);
    M.Box(Nose+Up*120,{36,61,8},Wheat,FRotator(-12.,0,0));
    // Recess the final riser against the platform and cap its exposed end.
    const FVector A=Tread(Steps,Inner),B=Tread(Steps,Outer);
    Hit.Quad(A,B,B-Up*840,A-Up*840,Slate);
    M.Quad(A,B,B-Up*770,A-Up*770,Stone[2]);
    M.Quad(B,A,A-Up*770,B-Up*770,Stone[2]);
}

void Watchtower(ACampState& State)
{
    const FVector Origin=Land(Vale::Beacon);
    Mesh M,Hit;
    FRandomStream R(11276);
    // A broken ring of ashlar. The gap points back to the orchard below.
    // The tallest surviving pier carries a forked orange pennant.
    constexpr int Pillars=20;
    const int CourseCount[Pillars]={28,32,31,34,28,24,20,17,12,8,6,3,1,0,0,0,3,9,16,26};
    for(int I=0;I<Pillars;++I)
    {
        const FRotator A(0,I*18.,0);
        const FVector D=A.Vector(),Across=A.RotateVector(FVector::RightVector);
        const FVector Base=Origin+D*493.;
        const double Max=CourseCount[I]*56.;
        if(Max<1.)continue;
        Hit.Box(Base+Up*(Max*.5-85),{119,154,Max+170},Stone[0],A);
        for(int J=-3;J<CourseCount[I];++J)
        {
            const bool Arch=(I==1 || I==5 || I==19) && (J>=13 && J<=17);
            if(Arch)continue;
            const bool Band=(J==1 || J==12 || J==19 || J==26);
            const FVector C=Base+Up*(J*56+27.5)+D*R.FRandRange(-3,3);
            const int N=R.RandRange(0,5);
            M.Box(C,{Band?148.:120.,R.FRandRange(157.,166.),55.},Band?Stone[2]:Stone[N],A);
            if(J<7 && R.FRand()<.4f)
                M.Box(C+D*61+Across*R.FRandRange(-26.,39.)+Up*19,{12.,88.,19.},Moss,A);
        }
        if(I%3==0)
        {
            M.Box(Base+Up*Max,{149,174,21},Stone[0],A);
            M.Box(Base+Up*(Max+41),{105,96,72},Stone[1],A);
        }
    }
    const FVector High=Origin+FRotator(0,54.,0).Vector()*493.+Up*1904;
    M.Box(High+Up*300,{26,26,695},Timber);
    M.Box(High+Up*638,{46,46,46},Wheat,FRotator(45,10,0));
    for(int I=0;I<14;++I)
    {
        const double Z=202.-FMath::Max(0,I-8)*24.;
        const FVector P=High+FVector(-16.-32.*I,37.*FMath::Sin(I*.56),542.-I*4.);
        const FRotator Bend(-4, -28.*FMath::Cos(I*.56),0);
        M.Box(P+Up*(100.-Z*.5),{40.,6.,Z},I==1||I==11?Wheat:Copper,Bend);
        M.Box(P-Up*(100.-Z*.5),{40.,6.,Z*.62},Copper,Bend);
    }
    // Collapsed outwork and a low wall frame the view back down the hill.
    for(int I=0;I<21;++I)
    {
        const FRotator R0(0,102.+I*4.8,0);
        const auto D=R0.Vector();
        const XY Where=Vale::Beacon+XY{D.X,D.Y}*14.;
        if(Vale::PathEdge(Where)<2.6)continue;
        const FVector Base=Land(Where);
        const int H=R.RandRange(1,4);
        for(int J=0;J<H;++J)M.Box(Base+Up*(34.*J+8),{62,119,34},Stone[R.RandRange(0,5)],R0);
        Hit.Box(Base+Up*(H*17.-10.),{62,119,34.*H},Stone[1],R0);
    }
    Gallery(M,Hit);
    M.Build(State,TEXT("BeaconRuin"),Surface::Paint);
    Hit.Build(State,TEXT("BeaconWalls"),Surface::Hidden,true);
}

// Little hooded lanterns repeat the silhouette of the signal on the
// ruin. They sit outside the tread and have no movement or build collision.
void RoadLamps(Mesh& Masonry,Mesh& Glass)
{
    for(const auto& Turn:Vale::TrailLamps)
    {
        const auto Ground=Land(Turn.Foot());
        const auto Face=Axis(Turn.Tangent()).Rotation();
        const auto Hue=Turn.Road==Vale::WatchHill?Copper:Sea;
        const double Offset=Turn.Road==Vale::WatchHill && Turn.Step<12?38.:0.;
        Masonry.Box(Ground+Up*6.,{44,46,41},Stone[3],Face);
        Masonry.Box(Ground+Up*(39.+Offset*.5),{30,32,36.+Offset},Stone[0],Face);
        // At the oak, the road continues beyond the trunk before turning.
        // The split pennant can be seen edge-on or against the grass.
        if(Turn.Road==Vale::WatchHill && (Turn.Step==6 || Turn.Step==11))
        {
            const auto Outward=Face.RotateVector(FVector::RightVector)*Turn.Side;
            const auto Post=Ground+Outward*32.;
            Masonry.Box(Post+Up*143.,{12,12,332},Timber,Face);
            Masonry.Box(Post+Up*310.,{17,17,17},Wheat,FRotator(45,Face.Yaw,0));
            Masonry.Box(Post+Up*284.+Outward*46.,{10,134,10},Oak,Face);
            for(int I=0;I<8;++I)
            {
                const double Length=97.+FMath::Abs(I-3.5)*10.;
                const auto Center=Post+Outward*(18.+11.*I)+Face.Vector()*FMath::Sin(I*.86)*4.;
                Masonry.Box(Center+Up*(281.-Length*.5),{6,12,Length},I==1?Wheat:Copper,Face);
                Masonry.Box(Center+Up*(281.-Length),{7,12,9},Wheat,Face);
            }
        }
        const auto Seat=Ground+Up*(65.+Offset);
        Masonry.Box(Seat-Up*11.,{32,34,18},Hue,Face);
        Masonry.Box(Seat-Up*4.,{36,38,5},Wheat,Face);
        Masonry.Box(Seat,{38,40,5},Dark,Face);
        Glass.Box(Seat+Up*13.,{22,22,24},Wheat,Face);
        for(int Side:{-1,1})for(int Hand:{-1,1})
            Masonry.Box(Seat+Face.RotateVector({Side*11.,Hand*11.,13.}),{4,4,25},Dark,Face);
        Masonry.Box(Seat+Up*26.,{33,33,6},Hue,Face);
        Masonry.Box(Seat+Up*32.,{21,21,7},Dark,Face);
        Masonry.Box(Seat+Up*36.,{12,12,5},Oak,Face);
    }
}

// Two iron fire baskets mounted on the broken outer piers. The opening
// towards the oak and the interior of the ring stair stay unobstructed.
void WatchLights(Mesh& Timberwork,Mesh& Glass)
{
    const auto Center=Land(Vale::Beacon);
    for(int Side:{6,19})
    {
        const FRotator R(0,Side*18.,0.);
        const auto Foot=Center+R.Vector()*493.+Up*(Side==6?1197.:1456.);
        Timberwork.Box(Foot+Up*11.,{125,125,24},Slate,R);
        Timberwork.Box(Foot+Up*28.,{141,141,15},Copper,R);
        Glass.Box(Foot+Up*108.,{112,112,148},Wheat,R);
        for(double A:{-56.,56.})for(double B:{-56.,56.})
            Timberwork.Box(Foot+R.RotateVector({A,B,109.}),{13,13,163},Dark,R);
        for(double Z:{59.,139.})
            Timberwork.Box(Foot+Up*Z,{125.,125.,9.},Copper,R);
        Timberwork.Box(Foot+Up*190.,{142,142,19},Dark,R);
        Timberwork.Box(Foot+Up*212.,{99,99,32},Copper,R);
        Timberwork.Box(Foot+Up*236.,{58,58,20},Slate,R);
    }
}

// The long arm points along the path. Seen end-on, its tip and tail
// can look the same. Paint the two broad faces below it from the point
// of view of someone on the trail. A flame over an arrow means home.
// The bent arrow points back over the traveller's shoulder.
void TrailBadge(Mesh& M,FVector P,FRotator R,FColor Honey)
{
    const auto Ahead=R.Vector();
    const auto Across=FVector::CrossProduct(Up,Ahead);
    M.Box(P+Up*85.,{22,59,74},Dark,R);
    for(double H:{48.,122.})
        M.Box(P+Up*H,{24,61,4},Oak,R);
    for(int Side:{-1,1})
    {
        const auto Out=Ahead*Side;
        const auto Right=Across*(-Side);
        auto Origin=P+Out*11.36;
        auto Point=[&](double X,double Z){return Origin+Right*X+Up*Z;};
        auto Fill=[&](FVector2D A,FVector2D B,FVector2D C,FColor Tint)
        {
            const auto X=Point(A.X,A.Y),Y=Point(B.X,B.Y),Z=Point(C.X,C.Y);
            const int32 I=M.Add(X,Out,Tint,{0,0});
            M.Add(Y,Out,Tint,{1,0});
            M.Add(Z,Out,Tint,{1,1});
            if(((B.X-A.X)*(C.Y-A.Y)-(B.Y-A.Y)*(C.X-A.X))>0.)
                M.Indices.Append({I,I+1,I+2});
            else M.Indices.Append({I,I+2,I+1});
        };
        auto Stroke=[&](FVector2D A,FVector2D B,double Width,FColor Ink)
        {
            const auto D=(B-A).GetSafeNormal();
            const FVector2D E(-D.Y*Width*.5,D.X*Width*.5);
            Fill(A-E,A+E,B+E,Ink);
            Fill(B+E,B-E,A-E,Ink);
        };
        // A small fire over two split logs, in the same colours as
        // the long boards. No text component or light per stake.
        const FVector2D Ember(0,105);
        const FVector2D Flame[]={{-7,100},{-12,105},{-11,113},{-6,108},
            {-5,113},{1,120},{2,115},{7,110},{10,114},{12,105},{7,100}};
        for(int I=0;I<UE_ARRAY_COUNT(Flame);++I)
            Fill(Ember,Flame[I],Flame[(I+1)%UE_ARRAY_COUNT(Flame)],Honey);
        Stroke({-14,92},{14,97},3.2,Wheat);
        Stroke({14,92},{-14,97},3.2,Wheat);
        Origin+=Out*.15;
        Fill({-5,100},{-2,112},{5,100},Wheat);
        Fill({-2,100},{6,108},{5,100},Wheat);
        if(Side<0)
        {
            Stroke({0,54},{0,75},9.,Wheat);
            Fill({-18,70},{0,89},{18,70},Wheat);
        }
        else
        {
            Stroke({15,54},{15,77},8.,Wheat);
            Stroke({16.2,74},{8,84},8.,Wheat);
            Stroke({-5,84},{10,84},8.,Wheat);
            Stroke({-2,84},{-11.5,75},8.,Wheat);
            Stroke({-10,67},{-10,77},8.,Wheat);
            Fill({-25,69},{-10,53},{5,69},Wheat);
        }
    }
}

void Blazes(ACampState& State)
{
    if(!CampScenery::Visible(State))return;
    Mesh Trail,Glass;
    RoadLamps(Trail,Glass);
    WatchLights(Trail,Glass);
    for(const auto& Sign:Vale::Boards())
    {
        const auto P=Land(Sign.Site,3.32);
        Glass.Box(P,{23,23,32},Wheat,FRotator(0,45.,0));
        Trail.Box(P+Up*19.,{31,31,7},Dark,FRotator(0,45.,0));
        Trail.Box(P+Up*27.,{15,15,15},Oak,FRotator(45,45,0));
        Trail.Box(P-Up*19.,{31,31,7},Dark,FRotator(0,45.,0));
    }
    if(auto* Pane=Glass.Build(State,TEXT("TrailLight"),Surface::Paint,false,false))
        if(auto* Glow=CampScenery::Shader(TEXT("M_ValeLamp"))) Pane->SetMaterial(0,Glow);
    const FColor Honey=Dye(TEXT("ffb430")),Board=Dye(TEXT("6c4828"));
    for(const auto& Mark:Vale::Waymarks().Markers)
    {
        const auto R=Axis(Mark.Home).Rotation();
        const FVector P=Land(Mark.Foot),N=R.Vector();
        // The gold point, like the long village boards, follows a trail
        // to the next junction. These short painted stakes never block feet.
        Trail.Box(P+Up*73,{17,16,188},Timber,R);
        Trail.Box(P+Up*166,{24,21,8},Dark,R);
        Trail.Box(P+Up*172,{17,14,5},Honey,R);
        TrailBadge(Trail,P,R,Honey);
        const auto C=P+Up*144.+N*17.;
        Trail.Box(C,{82,16,30},Board,R);
        Trail.Box(C+N*3.,{57,18,10},Honey,R);
        Trail.Box(C+N*41.,{26,20,26},Honey,FRotator(45,R.Yaw,0));
        for(int S:{-1,1})
            Trail.Box(C+N*22.+Up*S*7.,{31,21,8},Wheat,FRotator(-S*28.,R.Yaw,0));
    }
    if(auto* Paint=Trail.Build(State,TEXT("Homeward"),Surface::Paint,false,false))
        if(auto* Material=CampScenery::Shader(TEXT("M_ValeWaypost"))) Paint->SetMaterial(0,Material);
}

void Sign(ACampState& State,int Id,const Vale::Board& Pole)
{
    const FVector Base=Land(Pole.Site);
    Mesh Wood;
    Wood.Box(Base+Up*146,{18,18,334},Dark);
    Wood.Box(Base+Up*304,{27,27,11},Oak);
    Wood.Box(Base+Up*325,{21,21,25},Wheat,FRotator(45,15,0));
    const TCHAR* StoneName=TEXT("rock_slate");
    const bool Show=CampScenery::Visible(State);
    if(Show && CampScenery::Model(StoneName))
        CampScenery::Piece(State,StoneName,FTransform(FRotator(0,197*Id,0),Base-Up*11,FVector(.72,.71,.39)));
    const FColor Red=Dye(TEXT("9a3926")),Gold=Dye(TEXT("975a19")),Pine=Dye(TEXT("344931"));
    auto* Letters=Show?CampScenery::Shader(TEXT("M_ValeInk")):nullptr;
    double Height=267;
    for(const auto& Finger:Pole.Arms)
    {
        const bool Home=Finger.Tint==Vale::Hue::Home;
        const auto Tint=Home?Gold:Finger.Tint==Vale::Hue::Water?Sea:Finger.Tint==Vale::Hue::Heights?Red:Pine;
        const FRotator Heading=Axis(Finger.Aim-Pole.Site).Rotation();
        const auto D=Heading.Vector();
        const FVector Right=Heading.RotateVector(FVector::RightVector);
        const FVector C=Base+Up*Height+D*109;
        Wood.Box(C,{206,11,49},Timber,Heading);
        Wood.Box(C,{200,13,45},Tint,Heading);
        Wood.Box(C+D*109,{34,10,34},Tint,FRotator(45,Heading.Yaw,0));
        for(double S:{1.,-1.})
        {
            Wood.Box(C+D*109.+Up*7.*S,{22,13,6},Wheat,FRotator(-S*38.,Heading.Yaw,0));
            if(Home) Wood.Box(C+Up*21.*S,{209,15,4},Wheat,Heading);
            if(!Show) continue;
            auto* Type=NewObject<UTextRenderComponent>(&State);
            Type->SetWorldLocationAndRotation(C+Right*S*7.5,(Right*S).Rotation());
            Type->SetHorizontalAlignment(EHorizTextAligment::EHTA_Center);
            Type->SetVerticalAlignment(EVerticalTextAligment::EVRTA_TextCenter);
            Type->SetText(FText::FromString(UTF8_TO_TCHAR(Finger.Destination)));
            const int32 Count=FCStringAnsi::Strlen(Finger.Destination);
            Type->SetWorldSize(Count>11?28.f:Count>8?32.f:36.f);
            if(Letters) Type->SetTextMaterial(Letters);
            Type->SetTextRenderColor({255,242,205});
            Type->SetCastShadow(false);
            Type->SetCullDistance(5500.f);
            Type->RegisterComponent();
        }
        Height-=55;
    }
    auto* Post=Wood.Build(State,*FString::Printf(TEXT("Waypost_%d"),Id),Surface::Paint,true);
    if(Show && Post)
        if(auto* Material=CampScenery::Shader(TEXT("M_ValeWaypost"))) Post->SetMaterial(0,Material);
}

void Wayposts(ACampState& State)
{
    int N=0;
    for(const auto& Pole:Vale::Boards()) Sign(State,N++,Pole);
    Blazes(State);
}

void Smoke(ACampState& State)
{
    if (!CampScenery::Visible(State)) return;
    auto* Fumes=CampScenery::Shader(TEXT("M_HearthSmoke"));
    if (!Fumes) return;
    Mesh Vapor;
    for (int Ribbon=0;Ribbon<3;++Ribbon)
    {
        const FVector Side=FRotator(0,60.*Ribbon,0).Vector();
        for (int I=0;I<=18;++I)
        {
            const double T=double(I)/18.;
            const FVector Core(15.+425.*T*T,-29.+1240.*T*T,136.+4180.*T);
            const double Spread=68.+925.*T;
            const int J=Vapor.Add(Core-Side*Spread,Up,FColor::White,{0.,T});
            Vapor.Add(Core+Side*Spread,Up,FColor::White,{1.,T});
            if(I) Vapor.Indices.Append({J-2,J,J+1,J-2,J+1,J-1});
        }
    }
    if (auto* Plume=Vapor.Build(State,TEXT("HearthSmoke"),Surface::Paint,false,false))
        Plume->SetMaterial(0,Fumes);
}

}

void Landmarks(ACampState& State,FValleyScene& View)
{
    Smoke(State);
    Watchtower(State);
    Watermill(State,View);
    Outlands(State,View);
    Wayposts(State);
}
}
