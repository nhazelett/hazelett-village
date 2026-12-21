#pragma once
#include "Valley.h"

// The names label continuous, hand-routed stretches between decision points.
// Sample the same splines for the material mask, planting clearances, route
// tests, and the overhead guide. Portals play no part in these paths.
namespace Vale
{
enum Route {EastLane, Orchard, WatchHill, MillBrow, MillRoad, PineWay, NorthLane,
    RiverWalk, FordWay, SouthLane, Quarry, ReedLane, BlueLane, WestLane,
    PineRill, TarnTrack, SkyPass, Wolds, FoxRun, FoxLane, FenRoad, ReedMoor,
    Barrow, BarrowWay, Delta, Swifts, LongField, HillCut, BrookWalk, WillowWay,
    MillYard, TarnLanding, SkyLanding, WillowSpur, FoxLanding, AlderBlind, BeaconStair,
    HazelFalls, RillSteps, ReedSpring, SpraySide, StoneGate, HazelHeights, Snowberry, MoorCut, CountRoutes};
struct Track
{
    const char* Name;
    double Width;
    std::vector<XY> Knots;
    std::vector<XY> Points;
    double Length=0;

    Track(const char* Label,double HalfWidth,std::initializer_list<XY> Line,bool HasSpans=true)
        :Name(Label),Width(HalfWidth),Knots(Line)
    {
        Points.push_back(Knots.front());
        for(size_t K=1;K<Knots.size();++K)
        {
            const XY A=Knots[K-1],B=Knots[K],D=B-A;
            const XY T0=(K>1 ? B-Knots[K-2] : D*2.)*.5;
            const XY T1=(K+1<Knots.size()?Knots[K+1]-A:D*2.)*.5;
            const int Steps=int(D.Len()/4.)+1;
            for(int J=1;J<=Steps;++J)
            {
                const double U=double(J)/Steps;
                XY P=A+D*(U*U*(3.-2.*U))+T0*(U*Square(1.-U))-T1*(U*U*(1.-U));
                // The road has to meet the centre of both abutments. Tangents
                // from the hillside must never bow out into the bridge rails.
                if (HasSpans) for (const auto& Span:Crossings)
                {
                    const XY Delta=P-Span.Center;
                    const double Run=std::abs(Delta.Dot(Span.Along))-Span.HalfLength;
                    const XY Across=Span.Along.Turn();
                    const double Side=Delta.Dot(Across);
                    P=P-Across*(Side*Smooth(14.,2.,Run)*Smooth(11.,6.,std::abs(Side)));
                }
                Length+=(P-Points.back()).Len();
                Points.push_back(P);
            }
        }
    }
};
inline const std::array<Track,CountRoutes>& Paths()
{
    // The first metres follow the cart tracks, through the gap beside Wren.
    static const std::array<Track,CountRoutes> Network={{
        {"Lantern Lane",2.35,{{0,4},{0,11},{-.3,16},{.22,20},{-.42,24},{0,32},{4,60},{15,91},
            {13,128},{31,158},{42,173},{42,181},{42,198},{42,216},{42,225},{46,242}}},
        {"Apple Rise",2.25,{{46,242},{52,269},{73,305},{78,333},{76,359}}},
        {"Beacon Walk",2.1,{{76,359},{80,389},{128,422},{171,419},{213,436},{265,486},
            {313,487},{354,518},{402,533},{426,513}}},
        {"Mill Brow",2.2,{{426,513},{434,483},{402,440},{394,411},{349,382},{320,338},{320,321}}},
        {"Wheelwright Bridge",2.45,{{320,321},{320,307},{320,288},{320,265},{310,242},{331,207},{324,178}}},
        {"Pinehollow",2.15,{{324,178},{301,150},{299,111},{272,86},{263,48},{253,23},{238,2},{232,0}}},
        {"Rill Bridge",2.2,{{232,0},{225,0},{216,0},{206,0},{194,0},{176,9},{147,5},{112,-9},{77,-6},
            {57,4},{39,5},{28,5},{22,4.6},{16,3},{10,2},{5.2,3.5}}},
        {"Kingfisher Bank",1.85,{{46,242},{4,239},{-51,252},{-104,271},{-149,308},{-184,310},{-195,296}}},
        {"Pebble Ford",2.3,{{-195,296},{-195,282},{-195,264},{-195,244},{-190,224},{-156,182},
            {-152,146},{-122,118},{-92,121},{-59,103},{-24,78},{4,60}}},
        {"Hearthmeadow",1.95,{{-152,146},{-119,79},{-97,57},{-69,42},{-43,23},{-28,15},
            {-23,11.4},{-16,8},{-12,6},{-6,4},{-4,2}}},
        {"Greenstone Road",2.15,{{194,0},{183,-61},{209,-111},{230,-166},{251,-205},{279,-205},{307,-205},
            {326,-259},{363,-283}}},
        {"Rushlight Bridge",2.1,{{-123,-129},{-171,-142},{-191,-140},{-211,-140},{-229,-140},{-252,-167},
            {-285,-176},{-326,-226},{-351,-278},{-347,-367},{-369,-434},{-370,-471},{-349,-488},{-321,-488},{-299,-488},{-294,-511},{-323,-529}}},
        {"Bluebell Way",1.85,{{-123,-129},{-101,-171},{-120,-215},{-111,-272},{-78,-337},{-35,-363},{-4,-359}}},
        {"The Old Orchard",2.25,{{-4,-359},{22,-305},{10,-242},{18,-186},{0,-154},{-19,-126},{-27,-82},
            {-9,-49},{-1,-31},{-2,-26},{-3,-19},{-.8,-12},{-2,-5}}},
        {"Hazel Ridge",2.12,{{-4,-359},{23,-402},{70,-424},{128,-483},{185,-468},{233,-481},{269,-477}}},
        {"Heron Tarn",1.86,{{269,-477},{249,-426},{260,-373},{260,-322},{279,-280},{309,-280},{341,-280},{363,-283},{421,-282},
            {478,-259},{521,-220},{555,-142},{552,-103},{607,-19},{615,39}}},
        {"High Bridge",1.93,{{615,39},{581,110},{600,218},{620,255},{620,287},{620,318},{641,369},
            {626,433},{573,468},{526,453},{468,477},{426,513}}},
        {"Sunward Downs",1.96,{{426,513},{421,517},{420,530},{429,541},{446,550},{469,588},{501,665},{449,734},{362,763},{285,731},{191,773},
            {129,735},{84,631},{114,550},{78,484},{80,389}}},
        {"Foxglove Crags",1.88,{{84,631},{9,644},{-41,686},{-135,651},{-242,680},{-309,637},
            {-370,611},{-408,563},{-398,504},{-420,452},{-413,403}}},
        {"Fox Brook",1.98,{{-413,403},{-419,387},{-431,387},{-451,387},{-498,411},{-536,387},
            {-562,318},{-570,277},{-570,248},{-570,216},{-546,151},{-586,71},{-607,-37},{-572,-102}}},
        // Keep the through lane uphill of the reed screen. A short spur
        // runs straight through the open back, between its two benches.
        {"Alder Fen",2.,{{-572,-102},{-535,-148},HideTurn,{-552,-235},{-527,-298},{-478,-328},
            {-411,-355},{-347,-367}}},
        {"Reed Moor",1.8,{{-323,-529},{-318,-578},{-329,-589},{-352,-589},{-374,-589},
            {-416,-609},{-502,-623},{-592,-577},{-639,-514},{-678,-406},{-663,-307},{-705,-212}}},
        {"Old Cairns",1.95,{{-323,-529},{-257,-558},{-212,-632},{-139,-678},{-50,-661},
            {26,-706},{84,-694},{136,-670},{164,-614},{156,-551},{128,-483}}},
        {"Barrow Pass",1.74,{{136,-670},{264,-708},{306,-672},{287,-583},{269,-477}}},
        {"Salt Bridge",1.94,{{-705,-212},{-763,-136},{-728,-46},{-746,43},{-720,137},{-720,173},
            {-720,208},{-742,300},{-712,416},{-654,466},{-607,568},{-611,637},{-667,710},{-606,775},{-572,772},{-547,772},{-526,772},
            {-497,759},{-412,695},{-370,611}}},
        {"Swifts' Run",1.86,{{-413,403},{-354,377},{-305,386},{-243,342},{-195,296}}},
        {"Long Field",2.,{{-123,-129},{-99,-100},{-91,-46},{-67,8},{-69,42}}},
        {"Orchard Cut",1.7,{{76,359},{4,349},{-48,368},{-131,344},{-184,310}}},
        {"Pine Bank",1.84,{{42,173},{94,174},{157,144},{167,93},{197,59},{194,0}}},
        {"Willow Path",1.82,{{-4,-359},{-27,-449},{-78,-472},{-169,-448},{-220,-433},{-257,-558}}},
        {"Mill Yard",1.41,{{320,307},{324,307.8},{328,306.8},{331,304.5},{333.1,304.2},
            {336.35,304.2},{342,304.2},{347.65,304.2},{350.9,304.2},{354,304.2},{360,307.3},
            {365,316},{362,331},{355,348},{355,367},{349,382}},false},
        {"Heron Landing",1.38,{{260,-373},{264,-377},{267,-385},{274,-394},{278,-397},{282,-397},{289,-397},{296,-397}},false},
        {"Sky Bell",1.43,{{555,-142},{559,-143},{562,-144},{565,-144},{573,-144},{581,-144}},false},
        {"Willow Grove",1.45,{{-347,-367},{-341,-371},{-337,-378},{-331,-383},{-321,-383}},false},
        {"Fox Landing",1.41,{{-408,563},{-414,558},{-420,555},{-427,555},{-435,555},{-442,555}},false},
        {"Alder Blind",1.31,{HideTurn,{-549,-208},{-550.7,-208},ReedHide},false},
        {"Beacon Stair",1.44,{{426,513},{428,515.8},{429.95,518.45},{430.55,520.28},{430.46,521.97},{430,522.7}},false},
        {"Hazel Falls",1.65,{{600,218},{646,220},{683,197},{722,224},{744,255},{762,278},{772,289},{787,310},{796,318},{805,324}}},
        {"Rill Steps",1.63,{{306,-672},{336,-634},{372,-639},{401,-687},{431,-722},{453,-746},{481,-759},{500,-776},{506,-782}}},
        {"Reed Spring",1.61,{{-416,-609},{-433,-661},{-435,-731},{-413,-771},{-406,-799}}},
        {"Spray Bridge",1.54,{{-572,772},{-569,781},{-562,788},{-558,796}}},
        {"Stone Gate",1.94,{{-720,137},{-749,129},{-770,104},{-785,92},{-805,82},{-824,81}}},
        {"Hazel Heights",1.91,{{401,-687},{428,-681},{455,-681},{480,-681},{500,-681},{497,-647},{482,-609},{492,-584},{526,-598},{581,-629},{636,-579},{625,-485},{672,-413},{636,-381},{536,-336},{478,-259}}},
        {"Snowberry Hill",1.76,{{615,39},{673,17},{703,34},{752,17},{783,66},{742,137},{704,157},{683,197}}},
        {"Moorland Cut",1.55,{{-435,-731},{-512,-750},{-571,-717},{-605,-662},{-592,-577}}}
    }};
    return Network;
}
struct Segment {XY P,D; double InvSq,Width;};
class TrailIndex
{
    static constexpr int Bins=80;
    std::array<std::vector<Segment>,Bins*Bins> Cells;
    static int Bin(double V){return std::clamp(int((V+Extent)/32.),0,Bins-1);}
public:
    TrailIndex()
    {
        for(const auto& Path:Paths())
            for(size_t I=1;I<Path.Points.size();++I)
            {
                const XY P=Path.Points[I-1],Q=Path.Points[I];
                const XY D=Q-P;
                const double Width=Path.Width+.62*Smooth(350,430,P.Box());
                for(int X=Bin(std::min(P.X,Q.X)-14);X<=Bin(std::max(P.X,Q.X)+14);++X)
                    for(int Y=Bin(std::min(P.Y,Q.Y)-14);Y<=Bin(std::max(P.Y,Q.Y)+14);++Y)
                        Cells[X*Bins+Y].push_back({P,D,1./D.Sq(),Width});
            }
    }
    double Distance(XY P,XY* Across) const
    {
        double Edge=9.;
        for(const Segment& S:Cells[Bin(P.X)*Bins+Bin(P.Y)])
        {
            const XY V=P-S.P;
            const XY R=V-S.D*Sat(V.Dot(S.D)*S.InvSq);
            if(R.Sq()<Square(Edge+S.Width))
            {
                Edge=std::sqrt(R.Sq())-S.Width;
                if(Across) *Across=R*(1./S.Width);
            }
        }
        return Edge;
    }
};
inline double PathEdge(XY P,XY* Across=nullptr)
{
    static const TrailIndex Grid;
    return Grid.Distance(P,Across);
}

struct Biome
{
    double Pines,Leaves,Gold;
};
inline Biome Cover(XY P)
{
    const double F=Noise(P,53)*.17+.12*Noise(P,21);
    const double Pine=Hill(P,282,84,94,144,-.3)+Hill(P,241,456,117,63,.42)+
        Hill(P,549,-378,218,177,-.4)+Hill(P,-458,52,126,165,.34)+
        Hill(P,465,706,226,111)+Hill(P,-631,-528,156,213);
    const double Leaf=Hill(P,30,-310,172,124,.34)+Hill(P,-275,-383,121,227,-.35)+
        Hill(P,-323,402,114,125,.2)+Hill(P,-89,591,177,107,.54)+
        Hill(P,321,-564,121,101)+Hill(P,-656,391,118,112);
    const double Fray=Smooth(665,823,P.Box())*.73;
    const double Wild=Smooth(96,141,P.Box());
    return {Wild*Smooth(.13,.72,Pine+F+Fray),Wild*Smooth(.15,.7,Leaf-F),
        Sat(.33+.38*Noise(P,139)+.47*Hill(P,-120,61,89,207)+.55*Hill(P,59,362,147,101))};
}
inline bool OnBridge(XY P,double Margin=0.)
{
    for(const auto& B:Crossings)
    {
        const XY R=P-B.Center;
        if(std::abs(R.Dot(B.Along))<B.HalfLength+Margin &&
            std::abs(R.Dot(B.Along.Turn()))<B.Width*.5+Margin) return true;
    }
    return false;
}

// Use exactly the triangles the capsule walks on for placement and rejoin.
struct Vertex
{
    float Z,Path,Bank,WaterZ,FlowX,FlowY,Conifer,Orchard,Gold;
};
class Atlas
{
    std::vector<Vertex> V;
    static int Index(int I,int J){return I*(Count+1)+J;}
public:
    Atlas():V((Count+1)*(Count+1))
    {
        for(int I=0;I<=Count;++I)for(int J=0;J<=Count;++J)
        {
            const XY P{Axis(I),Axis(J)};
            const auto W=WaterAt(P);
            const auto Bi=Cover(P);
            const double Elevation=Height(P,W);
            V[Index(I,J)]={float(Elevation),float(PathEdge(P)),float(W.Bank),float(W.Bank>0?std::min(W.Level,Elevation-.01):W.Level),
                float(W.Flow.X),float(W.Flow.Y),float(Bi.Pines),float(Bi.Leaves),float(Bi.Gold)};
        }
        // Round sharp divides between neighbouring drainage basins. Keep the
        // shore shelves, bridge abutments and flat workshop pad exact.
        std::vector<float> Pass(V.size());
        for(int K=0;K<6;++K)
        {
            for(int I=1;I<Count;++I)for(int J=1;J<Count;++J)
            {
                const Vertex& U=At(I,J);
                const XY P{Axis(I),Axis(J)};
                const double High=Smooth(830.,973.,P.Box());
                const double Weight=InsideGlen(P,2.)?0.:Smooth(4.,19.,U.Bank)*Smooth(112.,130.,P.Box())*(1.-.29*High);
                const double Neighbours=(At(I,J+1).Z+At(I,J-1).Z+At(I+1,J).Z+At(I-1,J).Z)*.25;
                Pass[Index(I,J)]=float(Blend(U.Z,Neighbours,Weight*.79));
            }
            for(int I=1;I<Count;++I)for(int J=1;J<Count;++J)
            {
                auto& U=V[Index(I,J)];
                U.Z=Pass[Index(I,J)];
                if(U.Bank>0) U.WaterZ=std::min(U.WaterZ,U.Z-.01f);
            }
        }
        for(int I=0;I<=Count;++I)for(int J=0;J<=Count;++J)
        {
            const XY P{Axis(I),Axis(J)};
            if(P.Box()<=923.)continue;
            auto& U=V[Index(I,J)];
            const double Cut=Skyline(P);
            if(Cut==0. || U.Bank<=0.f)continue;
            U.Z=float(U.Z+Cut);
            U.WaterZ=std::min(U.WaterZ,U.Z-.01f);
        }
    }
    const Vertex& At(int I,int J) const {return V[Index(I,J)];}
    double Sample(XY P,float Vertex::*Field=&Vertex::Z) const
    {
        const double A=std::clamp(Cell(P.X),0.,double(Count)),B=std::clamp(Cell(P.Y),0.,double(Count));
        const int I=std::min(int(A),Count-1),J=std::min(int(B),Count-1);
        const double X=A-I,Y=B-J;
        const double SW=At(I,J).*Field,NE=At(I+1,J+1).*Field;
        if(X>Y) return SW*(1.-X)+(At(I+1,J).*Field)*(X-Y)+NE*Y;
        return SW*(1.-Y)+(At(I,J+1).*Field)*(Y-X)+NE*X;
    }
};
inline const Atlas& Land(){static const Atlas A;return A;}
inline double Ground(XY P){return Land().Sample(P);}
struct Jetty
{
    XY Start;
    int Direction,Pool;
    double Length,HalfWidth;
    double Along(XY P) const {return (P.X-Start.X)*Direction;}
    bool Inside(XY P,double Margin=0.) const
    {
        return Along(P)>=-Margin && Along(P)<=Length+Margin && std::abs(P.Y-Start.Y)<=HalfWidth+Margin;
    }
    double Deck(double D) const
    {
        return Blend(Ground(Start)+.10,PoolStage(Pool)+.72,Sat(D/7.));
    }
};
constexpr Jetty Piers[]={{{282,-397},1,0,16.5,1.74},{{565,-144},1,3,18.5,2.22},{{-427,555},-1,2,17.5,1.85}};
inline bool OnPier(XY P,double Margin=0.)
{
    for (const Jetty& J:Piers) if(J.Inside(P,Margin)) return true;
    return false;
}
// The lift from the gravel to the mill's wooden floor is built into
// two short ramps. These numbers also drive the treads, grass and shadows.
constexpr double MillBase=Stage(MillHouse.X)+2.06;
constexpr double MillTop=MillBase+.26;
constexpr double MillEdge=5.65,MillStep=8.89,MillMid=MillHouse.Y+.2;
inline bool InMill(XY P,double Margin=0.)
{
    const double D=std::abs(P.X-MillHouse.X), Y=std::abs(P.Y-MillMid);
    return (D<=MillEdge+Margin && Y<=4.51+Margin) || (D<=MillStep+Margin && Y<=1.56+Margin);
}
inline double MillFloor(XY P)
{
    const double D=std::abs(P.X-MillHouse.X);
    const double Start=Ground({MillHouse.X+(P.X<MillHouse.X?-MillStep:MillStep),MillMid})+.042;
    return Blend(MillTop,Start,Sat((D-MillEdge)/(MillStep-MillEdge)));
}
inline double FloorHeight(XY P)
{
    if(InMill(P))return MillFloor(P);
    for (const Jetty& J:Piers) if (J.Inside(P)) return std::max(Ground(P),J.Deck(J.Along(P)));
    for(const auto& B:Crossings)
    {
        const XY R=P-B.Center;
        const double Along=R.Dot(B.Along);
        if(std::abs(Along)<=B.HalfLength && std::abs(R.Dot(B.Along.Turn()))<=B.Width*.5)
            return std::max(Ground(P),B.Deck(Along));
    }
    return Ground(P);
}
}
