#pragma once

// Survey coordinates are metres north (+Unreal X) and east (+Unreal Y) of
// the fire. This pure model also drives the trail guide and native tests.
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <vector>

namespace Vale
{
struct XY
{
    double X=0, Y=0;
    constexpr XY operator+(XY B) const {return {X+B.X,Y+B.Y};}
    constexpr XY operator-(XY B) const {return {X-B.X,Y-B.Y};}
    constexpr XY operator*(double S) const {return {X*S,Y*S};}
    constexpr double Dot(XY B) const {return X*B.X+Y*B.Y;}
    constexpr double Sq() const {return Dot(*this);}
    double Len() const {return std::sqrt(Sq());}
    double Box() const {return std::max(std::abs(X),std::abs(Y));}
    constexpr XY Turn() const {return {-Y,X};}
};

constexpr double Sat(double U){return std::clamp(U,0.,1.);}
constexpr double Smooth(double A,double B,double V)
{
    const double U=Sat((V-A)/(B-A));
    return U*U*(3.-2.*U);
}
constexpr double Blend(double A,double B,double T){return A+(B-A)*T;}
constexpr double Square(double T){return T*T;}

// The glen and Market Street share one level foundation. Keep the join on
// the exact two-metre grid, including the west side of the village.
constexpr double GlenWest=-114., GlenEast=32., GlenSide=32.;
constexpr bool InsideGlen(XY P,double Pad=0.)
{
    return P.X>=GlenWest-Pad && P.X<GlenEast+Pad && P.Y>=-GlenSide-Pad && P.Y<GlenSide+Pad;
}

// The final strips form a distant skyline. No radial movement clamp.
// Two-metre spacing by camp and on the main circuits, four on the high
// ground and eight beyond the crest. Neighbours always share their edge.
constexpr int Half=384, Count=Half*2, Patch=32;
constexpr double Axis(int I)
{
    const int D=I<Half?Half-I:I-Half;
    return (I<Half?-1.:1.)*(D<=192?2.*D:D<=352?384.+4.*(D-192):1024.+8.*(D-352));
}
constexpr double Cell(double M)
{
    const double D=M<0?-M:M;
    return Half+(M<0?-1.:1.)*(D<=384?D*.5:D<=1024?192+(D-384)*.25:352+(D-1024)*.125);
}
constexpr double Extent=Axis(Count);
inline double Hash(int I,int J)
{
    uint32_t N=uint32_t(I)*0x9e3779b1u ^ uint32_t(J)*0x6e624eb7u ^ 0x1925fb2du;
    N=(N^(N>>16))*0x7feb352du;
    N=(N^(N>>15))*0x846ca68bu;
    return double(N^(N>>16))*(2./4294967296.)-1.;
}
inline double Noise(XY P,double Scale)
{
    P=P*(1./Scale);
    const int X=int(std::floor(P.X)),Y=int(std::floor(P.Y));
    const double A=Smooth(0,1,P.X-X),B=Smooth(0,1,P.Y-Y);
    return Blend(Blend(Hash(X,Y),Hash(X+1,Y),A),Blend(Hash(X,Y+1),Hash(X+1,Y+1),A),B);
}
inline double Hill(XY P,double X,double Y,double A,double B,double Slant=0.)
{
    const double G=Square((P.X-X)/A)+Square((P.Y-Y-(P.X-X)*Slant)/B);
    return G>9?0.:std::exp(-G);
}

template<size_t N>
constexpr double Course(double S,const XY (&Knots)[N])
{
    if(S<=Knots[0].X) return Knots[0].Y;
    for(size_t K=1;K<N;++K)
    {
        if(S>Knots[K].X) continue;
        const XY A=Knots[K-1],B=Knots[K];
        return Blend(A.Y,B.Y,Smooth(A.X,B.X,S));
    }
    return Knots[N-1].Y;
}

constexpr double River(double X)
{
    constexpr XY R[]={{-1280,110},{-835,104},{-720,173},{-570,248},{-460,287},{-365,231},
        {-276,211},{-195,264},{-85,223},{0,195},{42,198},{124,230},{193,205},
        {228,217},{320,288},{408,280},{492,344},{620,287},{725,264},{807,340},{1280,308}};
    return Course(X,R);
}
constexpr double Creek(int Id,double Y)
{
    // The three mouths meet the main stem at exact knots on both curves.
    constexpr XY Rill[]={{-1280,616},{-800,520},{-677,455},{-544,367},{-397,330},{-292,317},
        {-205,279},{-108,243},{0,216},{90,244},{162,217},{194,228},{217,228}};
    constexpr XY Reed[]={{-1280,-542},{-818,-394},{-589,-352},{-461,-317},{-378,-282},
        {-275,-289},{-140,-211},{-70,-227},{0,-215},{98,-259},{156,-248},{188,-276},{211,-276}};
    constexpr XY Fox[]={{287,-460},{310,-460},{387,-431},{449,-461},{557,-482},{662,-574},{785,-547},{1280,-660}};
    return Id==1?Course(Y,Rill):Id==2?Course(Y,Reed):Course(Y,Fox);
}
// Signed distance upstream in the four catchments. Their stepped sources
// are part of the same water surface as the creeks and the main stem.
struct Spring
{
    double Foot,Drop,Top,Second,End;
    constexpr double Lift(double U) const
    {
        return Drop*Smooth(Foot,Foot+8.,U)+Second*Smooth(Top,Top+8.,U);
    }
};
constexpr Spring Springs[]={{816.,13.6,836.,8.2,864.},
    {796.,4.55,808.,6.25,842.},{816.,3.2,836.,1.15,863.},{808.,8.7,832.,4.8,858.}};
constexpr double Outflow=-867.;
constexpr XY SourcePoint(int Id,double U)
{
    const double Y=Id==3?U:-U;
    return Id==0?XY{U,River(U)}:XY{Creek(Id,Y),Y};
}
inline bool InGorge(XY P)
{
    if(P.Box()<756.)return false;
    for(int C=0;C<4;++C)
        if((P-SourcePoint(C,Springs[C].Foot+11.)).Box()<46.)return true;
    return (P-SourcePoint(0,-849.)).Box()<42.;
}
constexpr double Stage(double X)
{
    return .019*(X-42.)-3.25+13.*Smooth(416,902,X)+Springs[0].Lift(X);
}
constexpr double MouthX(int C){return C==1?228.:C==2?-276.:-460.;}
constexpr double MouthY(int C){return C==1?217.:C==2?211.:287.;}
constexpr double Upstream(int C,double Y){return (C==3?-1.:1.)*(MouthY(C)-Y);}

struct Pool { XY Center; double North,East; int Branch; };
constexpr Pool Ponds[]={
    {{330,-397},43,63,1},{{-282,-378},34,50,2},{{-482,557},48,56,3},
    {{630,-142},58,95,0},{{-617,-197},59,100,0}
};
constexpr double StreamStage(int C,double Y)
{
    const Pool& Lake=Ponds[C-1];
    const double D=Upstream(C,Y), Center=Upstream(C,Lake.Center.Y);
    const double Edge=Lake.East+14.;
    // Remove the stretch through the pond from the downhill profile so both
    // ends of each lake share one water level. The stream continues above it.
    const double Run=D-std::clamp(D-Center+Edge,0.,2.*Edge);
    return Stage(MouthX(C))+(C==1?.028:C==2?.02:.033)*Run+
        (C==1?22.:14.)*Smooth(Center+Edge,Center+Edge+290.,D)+Springs[C].Lift(C==3?Y:-Y);
}
constexpr double PoolStage(int I)
{
    return I<3 ? StreamStage(I+1,Ponds[I].Center.Y) : I==3 ? 30. : -9.;
}
enum Span {Stone,Mill,OakFoot,ReedFoot,FoxFoot,HighFoot,LowFoot,TarnFoot,WillowFoot,SprayFoot,BirchFoot};
struct Bridge
{
    XY Center,Along;
    double HalfLength,Width,Level,Rise;
    Span Type;
    double Deck(double D) const {return Level+Rise*(1.-Square(std::clamp(D/HalfLength,-1.,1.)));}
};
constexpr Bridge Crossings[]={
    {{42,198},{0,1},19,5.3,Stage(42)+1.07,1.68,Stone},
    {{320,288},{0,1},17,4.4,Stage(320)+.91,.68,Mill},
    {{216,0},{1,0},10,3.6,StreamStage(1,0)+.64,.27,OakFoot},
    {{-211,-140},{1,0},10,3.4,StreamStage(2,-140)+.62,.24,ReedFoot},
    {{-431,387},{1,0},11,3.6,StreamStage(3,387)+.65,.38,FoxFoot},
    {{620,287},{0,1},19,3.6,Stage(620)+.96,.4,HighFoot},
    {{-720,173},{0,1},22,3.8,Stage(-720)+1.06,.47,LowFoot},
    {{Creek(1,-280),-280},{1,0},11,3.3,StreamStage(1,-280)+.71,.43,TarnFoot},
    {{Creek(2,-488),-488},{1,0},12,3.4,StreamStage(2,-488)+.79,.4,WillowFoot},
    {{Creek(3,772),772},{1,0},13,3.85,StreamStage(3,772)+.95,.43,SprayFoot},
    {{Creek(1,-681),-681},{1,0},13,3.6,StreamStage(1,-681)+.97,.51,BirchFoot}
};
constexpr XY Fords[]={{-195,264},{-570,248},{279,-205},{-352,-589}};
constexpr XY Oak={92,364}, Beacon={432,525}, MillHouse={342,304}, Cairns={-314,-534};
constexpr XY StoneRing={-306,-552}, WindWell={309,761}, SaltRack={-708,199};
constexpr double WindFace=-128.;
inline bool WindWellClearing(XY P){return (P-WindWell).Len()<47.+5.*Noise(P,15.);}
constexpr XY Hearth={0,0};
constexpr XY ReedHide={-553,-208}, HideTurn={-546,-208};

struct Water
{
    double Bank=1e4, Level=-300, Depth=.6;
    XY Flow;
    int CourseId=-1;
    double Width=1.;
    bool Lake=false;
};
inline Water WaterAt(XY P)
{
    const double Width=10.4+2.7*Smooth(-100,-700,P.X)-2.15*Smooth(100,700,P.X)+
        1.1*std::sin(P.X*.069)+.67*std::sin(P.X*.133);
    const double R=std::abs(P.Y-River(P.X));
    Water W{R-Width,Stage(P.X),1.12,{-1.,.5*(River(P.X-1)-River(P.X+1))},0,Width,false};
    for(int C=1;C<=3;++C)
    {
        const double D=Upstream(C,P.Y);
        if(D < -1 || std::abs(P.X-MouthX(C))>538) continue;
        double Across=std::abs(P.X-Creek(C,P.Y));
        // On diagonal runs measure across the current. Using map X alone
        // left a dry triangle in the narrow reach above Fox Pond.
        if(Across<32.)
        {
            const double Tangent=.5*(Creek(C,P.Y+1.)-Creek(C,P.Y-1.));
            const double Perpendicular=Across/std::sqrt(1.+Tangent*Tangent);
            Across=Blend(Perpendicular,Across,Smooth(10.,32.,Across));
        }
        const double Size=3.7+.57*std::cos(P.Y*.059)+.32*std::sin(P.Y*.177)+
            1.64*Smooth(420,700,D)+1.3*Smooth(60,0,D);
        const double B=Across-Size;
        if (B>W.Bank) continue;
        const double S=C==3?-1.:1.;
        W={B,Blend(Stage(P.X),StreamStage(C,P.Y),Smooth(6,23,D)),.55,
            {S*.5*(Creek(C,P.Y+1)-Creek(C,P.Y-1)),S},C,Size,false};
    }
    for(int I=0;I<5;++I)
    {
        const auto& L=Ponds[I];
        const XY Q=P-L.Center;
        if(Q.Box()>334.) continue;
        const double B=(std::sqrt(Square(Q.X/L.North)+Square(Q.Y/L.East))-1.)*L.North+
            4.*Noise(P,26.)+1.2*Noise(P,9.);
        if(B<W.Bank)
            W={B,PoolStage(I),1.32,{.036,.084},L.Branch,L.North,true};
    }
    if(!W.Lake && P.Box()>707.)
    {
        const auto& SpringLine=Springs[W.CourseId];
        const double U=W.CourseId?P.Y*(W.CourseId==3?1.:-1.):P.X;
        // A wider apron under the cataract and a short cleft at its source.
        const double Bowl=(W.CourseId?.49:.36)*W.Width*Smooth(28.,4.,std::abs(U-SpringLine.Foot+6.));
        W.Bank=std::max(W.Bank-Bowl,U-SpringLine.End);
        W.Width+=Bowl;
        if(!W.CourseId) W.Bank=std::max(W.Bank,Outflow-U);
        const double Rush=Smooth(SpringLine.Foot-19.,SpringLine.Foot+2.,U)*
            Smooth(SpringLine.Top+19.,SpringLine.Top+3.,U);
        W.Flow=W.Flow*(1.+4.8*Rush);
    }
    for(XY G:Fords)
    {
        const double Along=std::abs(W.CourseId==0?P.X-G.X:P.Y-G.Y);
        if((P-G).Box()<28.) W.Depth=Blend(.105,W.Depth,Smooth(3.6,12.,Along));
    }
    return W;
}

inline double Scarps(XY P,XY Q)
{
    const double R=std::pow(std::pow(std::abs(P.X)*.001,6)+std::pow(std::abs(P.Y)*.001,6),1./6.)*1000.;
    return R+45.*Noise(Q,159)+18.*Noise(P,58);
}

// Give each direction a different profile from the valley floor. These
// last folds are past the scarp, where the riverbeds have already ended.
// Cut them after softening the valleys to keep the crests sharp.
inline double Skyline(XY P)
{
    if(P.Box()<=923.)return 0.;
    const XY Q={.8*P.X-.6*P.Y,.6*P.X+.8*P.Y};
    const double Edge=Scarps(P,Q);
    if(Edge<=944.)return 0.;
    const double Rise=Smooth(944.,1012.,Edge)*Smooth(923.,963.,P.Box());
    const XY Cut=P+XY{25.*Noise(Q,68.),15.*Noise(P,52.)};
    const auto Rock=[&](double N,double E,double A,double B,double Slant)
    {
        const XY D=Cut-XY{N,E};
        const double X=std::abs(D.X/A),Y=std::abs((D.Y-Slant*D.X)/B);
        return Sat(1.-std::max(X,Y)-.39*std::min(X,Y));
    };
    // A cleft between the snowy north peaks. A single high horn to the
    // east rises above the oak. Broader steps descend to the southern gap.
    const double North=std::max(103.*Rock(1107.,96.,136.,123.,-.5),74.*Rock(1115.,258.,166.,154.,.43))
        +66.*Rock(1066.,-644.,149.,95.,-.61)+35.*Rock(1145.,-784.,117.,130.,.6);
    const double East=std::max(128.*Rock(287.,1116.,179.,139.,-.55),57.*Rock(419.,1093.,105.,138.,.44))
        +47.*Rock(-187.,1129.,126.,113.,.24)+24.*Rock(-381.,1055.,169.,154.,-.52);
    const double West=44.*Rock(420.,-1080.,119.,140.,.17)+69.*Rock(164.,-1168.,186.,147.,-.48)
        +35.*Rock(-566.,-1110.,266.,120.,.16);
    const double Seat=Rock(-1090.,-409.,186.,367.,-.38);
    const double South=31.*Smooth(.05,.24,Seat)+24.*Smooth(.37,.53,Seat)+25.*Smooth(.69,.81,Seat)
        +39.*Rock(-1140.,513.,172.,260.,.53);
    // Vary the spacing and run of buttresses along each face. The
    // shallow angle of the morning light picks out their snow channels.
    const double Facing=Smooth(-140.,140.,std::abs(P.X)-std::abs(P.Y));
    const XY Bias{Cut.X*(1.-.66*Facing)+Cut.Y*.13,Cut.Y*(.34+.66*Facing)-Cut.X*.19};
    const double Spine=1.-std::abs(Noise(Bias,65.));
    const double Spurs=1.-std::abs(Noise(Bias+Q*.17,32.));
    const double Pits=Noise(Q,52.)+Noise(P,23.)*.56+.24*Noise(Q,11.);
    const double CutStone=26.*Square(Spine)+16.*Spurs+10.*Pits-18.;
    const double Shield=North+East+West+South;
    const double Shoulders=Smooth(906.,1052.,Edge)*(17.*Noise(Cut,166.)+5.);
    return Rise*(Shield+CutStone*(.65+.35*Smooth(19.,74.,Shield))+Shoulders);
}

// Keep the exact elevations of the former workshop square. All of its
// accepted old floor sockets still sit at zero, including corner sites.
inline double Height(XY P,const Water& W)
{
    if(P.Box()<=112. || InsideGlen(P,3.)) return 0.;
    const double X=P.X,Y=P.Y;
    const XY Q={.8*X-.6*Y,.6*X+.8*Y};
    double H=.016*X-.003*Y+7.*Noise(Q,156)+3.2*Noise(P,63)+.84*Noise(Q,24)+.23*Noise(P,8.);
    H+=44.*Hill(P,444,525,118,137,.36)+19.*Hill(P,66,381,80,79,-.27)
        +38.*Hill(P,547,-279,138,232,.4)+34.*Hill(P,697,-65,142,241,-.35)
        +30.*Hill(P,128,-555,114,151,.4)+22.*Hill(P,-311,-539,87,86,.2)
        +23.*Hill(P,-335,625,125,231,-.58)+20.*Hill(P,-721,-438,114,247,-.3)
        +19.*Hill(P,-424,23,98,146,.34)+12.*Hill(P,-182,333,94,91)
        +26.*Hill(P,236,787,197,96,-.19)+33.*Hill(P,758,639,110,241,.08);
    H+=Smooth(415,824,P.Box())*(13.+15.*Noise(Q,117)+4.*Noise(P,38));
    H*=Smooth(112,184,P.Box());
    if(W.Bank<120.)
    {
        // A continuous, shallow shelf slopes into a real bed under the water.
        const double Bed=-W.Depth*Smooth(.05,-std::min(7.6,.94*W.Width),W.Bank);
        const double S=std::max(0.,W.Bank);
        const double Shelf=W.Level+Bed+.198*std::min(6.,S)+.096*std::max(0.,S-6.);
        H=Blend(Shelf,H,Smooth(5,120,S));
        H*=Smooth(112,141,P.Box());
    }
    for(const Bridge& B:Crossings)
    {
        const XY Delta=P-B.Center;
        if(Delta.Box()>B.HalfLength+18.)continue;
        const double Run=std::abs(Delta.Dot(B.Along))-B.HalfLength;
        const double Side=std::abs(Delta.Dot(B.Along.Turn()));
        const double Influence=Smooth(-5,-1,Run)*Smooth(16,4,Run)*Smooth(B.Width+7,B.Width*.55,Side);
        H=Blend(H,B.Level-.055,Influence);
    }
    for(XY G:Fords)
    {
        if((P-G).Box()>32.)continue;
        const double Along=std::abs(W.CourseId==0?P.X-G.X:P.Y-G.Y);
        const double Strip=Smooth(10,3,Along)*Smooth(29,15,(P-G).Box());
        H=Blend(H,W.Level-.105+.166*std::clamp(W.Bank+.72,0.,9.),Strip);
    }
    // Shape distinct, traversable headlands with naturally steep outer scarps.
    const double Edge=Scarps(P,Q);
    const auto BeforeRim=H;
    H+=Smooth(777.,907.,Edge)*(21.+9.*Noise(Q,64));
    if(Edge>861.)
    {
        // Wind-scoured ribs in the high country. A short scarp protects the
        // edge of the mesh. The skyline above it follows independent ridges.
        const double North=Smooth(-740.,830.,X);
        const XY Fold=Q+XY{32.*Noise(Q,89.),24.*Noise(P,65.)};
        const double Spine=1.-std::abs(Noise(Fold,118.));
        const double Fracture=1.-std::abs(Noise(P+Fold*.34,63.));
        const double Bones=9.*Noise(Q,35.)+5.*Noise(P,18.)+2.8*Noise(Q,11.);
        const double Ribs=Spine*Spine*(21.+47.*Fracture)+Bones;
        const double Crags=167.*Hill(P,1110,181,131,147,-.53)
            +112.*Hill(P,991,-622,125,81,.38)+71.*Hill(P,1173,-397,142,161,.63)
            +78.*Hill(P,343,-1102,167,96,-.52)+53.*Hill(P,-576,-1107,147,164,-.45)
            +108.*Hill(P,-254,1123,103,165,-.48)+88.*Hill(P,580,1088,143,145,.21);
        const double Ridge=27.+39.*North+42.*Noise(Fold,161.)+49.*Spine+29.*Fracture;
        H+=Smooth(861.,946.,Edge)*(.37*Ribs+13.*Noise(P,88.))
            +Smooth(904.,932.,Edge)*(63.+8.*Noise(Q,135.))
            +Smooth(908.,1136.,Edge)*(.53*Ridge+.51*Ribs+.61*Crags)
            +Smooth(1126.,1271.,Edge)*(12.*Noise(P,47.)-27.);
    }
    // The creeks cut through foothills to a stone spring. Let the bed and
    // banks run all the way through the outflow arch before meeting rock.
    if (P.Box()>707. && W.Bank<78.)
    {
        const double Incision=Smooth(707.,750.,P.Box())*Smooth(78.,12.,W.Bank);
        H=Blend(H,BeforeRim,Incision);
    }
    return H;
}
inline double Height(XY P){return Height(P,WaterAt(P));}
}
