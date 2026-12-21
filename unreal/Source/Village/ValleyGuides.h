#pragma once
#include "ValleyPaths.h"
#include "ValleyForage.h"
#include <map>
#include <queue>

// Follow the actual bends and shared crossings when pointing home. A
// straight-line bearing can send a returning walker across a steep bank.
namespace Vale
{
// Pointers are angled toward the first visible stretch, before a bend.
// Markers on either side of a grown-in junction need different sightlines.
enum class Hue { Home,Water,Heights,Woods };
struct Choice {const char* Destination; XY Aim; Hue Tint;};
struct Board {XY Site,Decision;std::vector<Choice> Arms;};
inline const std::vector<Board>& Boards()
{
    constexpr auto Gold=Hue::Home,Red=Hue::Heights,Sea=Hue::Water,Pine=Hue::Woods;
    static const std::vector<Board> All={
        {{-2,58},{4,60},{{"Stone Bridge",{18,93},Sea},{"Meadows",{-34,87},Pine},{"Village",{0,26},Gold}}},
        {{36,171},{42,173},{{"Old Oak",{42,232},Red},{"Pine Bank",{97,175},Pine},{"Village",{21,142},Gold}}},
        {{51,238},{46,242},{{"Old Oak",{59,281},Red},{"Ford",{-2,239},Sea},{"Village",{42,198},Gold}}},
        {{70,363},{76,359},{{"Beacon",{76,385},Red},{"Ford",{0,349},Sea},{"Village",{68,302},Gold}}},
        {{74,393},{80,389},{{"Beacon",{140,423},Red},{"Downs",{78,475},Pine},{"Old Oak",{76,347},Gold}}},
        {{421,508},{426,513},{{"Watermill",{434,472},Sea},{"Old Oak",{371,520},Gold},{"Sky Pass",{488,475},Pine}}},
        {{434,515},{426,513},{{"Beacon stair",{430,522},Red},{"Downs",{419,529},Pine},{"High Bridge",{469,477},Sea}}},
        {{343,384},{349,382},{{"Beacon",{394,411},Red},{"Mill passage",{355,351},Sea},{"Village",{319,337},Gold}}},
        {{326,312},{320,307},{{"Beacon",{320,358},Red},{"Mill yard",{333,304},Sea},{"Village",{320,272},Gold}}},
        {{199,6},{194,0},{{"Village",{142,5},Gold},{"Watermill",{229,0},Sea},{"Tarn",{190,-60},Pine},{"Pine Bank",{190,61},Pine}}},
        {{-183,316},{-184,310},{{"Ford",{-195,293},Gold},{"Old Oak",{-129,344},Red},{"Stone Bridge",{-134,303},Sea}}},
        {{-148,150},{-152,146},{{"Village",{-119,78},Gold},{"Ford",{-175,197},Sea},{"Stone Bridge",{-111,115},Pine}}},
        {{-189,297},{-195,296},{{"Village",{-195,244},Gold},{"Stone Bridge",{-160,309},Sea},{"Fox Brook",{-241,342},Pine}}},
        {{-55,26},{-69,42},{{"Ford",{-118,89},Sea},{"Long Field",{-82,-47},Pine},{"Village",{-20,9},Gold}}},
        {{365,-278},{363,-283},{{"Village",{326,-259},Gold},{"Heron Tarn",{313,-280},Sea},{"Sky Pond",{432,-272},Red}}},
        {{-128,-126},{-123,-129},{{"Village",{-87,-61},Gold},{"Bluebells",{-102,-169},Pine},{"Willows",{-192,-140},Sea}}},
        {{-353,-371},{-347,-367},{{"Cairns",{-364,-440},Red},{"Alder Fen",{-403,-355},Pine},{"Village",{-345,-292},Gold},{"Willow Pool",{-326,-382},Sea}}},
        {{-324,-523},{-323,-529},{{"Willow Pool",{-293,-511},Sea},{"West Moor",{-321,-580},Pine},{"Village",{-258,-560},Gold}}},
        {{-8,-354},{-4,-359},{{"Village",{20,-290},Gold},{"Heron Tarn",{33,-412},Sea},{"Cairns",{-22,-445},Red},{"Bluebells",{-92,-344},Pine}}},
        {{126,-489},{128,-483},{{"Village",{72,-425},Gold},{"Barrow Pass",{156,-557},Red},{"Tarn",{190,-471},Sea}}},
        {{265,-482},{269,-477},{{"Village",{194,-464},Gold},{"Sky Pond",{247,-418},Sea},{"Barrows",{291,-590},Red}}},
        {{255,-376},{260,-373},{{"Heron Tarn",{276,-394},Sea},{"Village",{260,-324},Gold},{"Barrows",{249,-426},Red}}},
        {{549,-144},{555,-142},{{"Sky Bell",{576,-144},Sea},{"Village",{521,-220},Gold},{"High Bridge",{554,-98},Red}}},
        {{78,625},{84,631},{{"Old Oak",{115,548},Gold},{"Fox Pond",{12,645},Sea},{"Beacon",{134,733},Red}}},
        {{-377,612},{-370,611},{{"Fox Pond",{-408,564},Gold},{"Salt Bridge",{-416,701},Sea},{"Downs",{-302,641},Red}}},
        {{-412,568},{-408,563},{{"Fox Landing",{-435,555},Sea},{"Village",{-398,504},Gold},{"Downs",{-370,611},Red}}},
        {{-418,407},{-413,403},{{"Ford",{-354,377},Gold},{"Fox Brook",{-445,388},Sea},{"Crags",{-414,456},Red}}},
        {{-540,-209},HideTurn,{{"Reed hide",ReedHide,Sea},{"Willow Pool",{-552,-238},Gold},{"Fox Ford",{-533,-169},Pine}}},
        {{-251,-556},{-257,-558},{{"Village",{-216,-429},Gold},{"Cairns",{-323,-529},Red},{"Barrow Pass",{-212,-632},Pine}}},
        {{129,-669},{136,-670},{{"Village",{164,-614},Gold},{"Barrow Pass",{264,-708},Red},{"Cairns",{58,-691},Pine}}},
        {{-713,136},{-720,137},{{"Village",{-720,191},Gold},{"Stone Gate",{-764,114},Sea},{"Alder Fen",{-741,68},Pine}}},
        {{-587,-571},{-592,-577},{{"Village",{-556,-602},Gold},{"Reed Spring",{-606,-628},Sea},{"Salt Bridge",{-628,-537},Red}}},
        {{-573,765},{-572,772},{{"Village",{-518,772},Gold},{"Spray Falls",{-561,803},Sea},{"Salt Bridge",{-625,751},Pine}}},
        {{-428,-729},{-435,-731},{{"Village",{-430,-679},Gold},{"Reed Spring",{-410,-780},Sea},{"Alder Fen",{-503,-743},Pine}}},
        {{-418,-602},{-416,-609},{{"Village",{-370,-590},Gold},{"Reed Spring",{-444,-692},Sea},{"Alder Fen",{-475,-623},Red}}},
        {{299,-671},{306,-672},{{"Village",{288,-595},Gold},{"Rill Steps",{344,-632},Sea},{"Cairns",{272,-710},Red}}},
        {{395,-691},{401,-687},{{"Village",{364,-637},Gold},{"Rill Steps",{445,-744},Sea},{"Sky Pond",{460,-681},Red}}},
        {{474,-253},{478,-259},{{"Village",{421,-282},Gold},{"Sky Pond",{512,-230},Sea},{"Hazel Ridge",{532,-337},Red}}},
        {{593,220},{600,218},{{"Village",{584,148},Gold},{"Hazel Falls",{649,216},Sea},{"High Bridge",{623,284},Red}}},
        {{608,38},{615,39},{{"Village",{598,-19},Gold},{"Snowberry",{673,17},Pine},{"High Bridge",{581,112},Red}}},
        {{678,192},{683,197},{{"Village",{642,219},Gold},{"Snowberry",{711,148},Pine},{"Hazel Falls",{742,240},Sea}}},
    };
    return All;
}

// Pocket lanterns on the outside of the bends that a walker can miss
// under the canopy. Index the same sampled centreline as the ground, so
// changing a route cannot leave an old light floating over empty space.
struct Bend
{
    Route Road;
    int Step;
    int Side;
    XY Tangent() const
    {
        const auto& Line=Paths()[Road].Points;
        const auto D=Line.at(Step+1)-Line.at(Step-1);
        return D*(1./D.Len());
    }
    XY Foot() const
    {
        const XY P=Paths()[Road].Points.at(Step);
        return P+Tangent().Turn()*(Side*(Road==WatchHill?3.55:3.1));
    }
};
inline constexpr Bend TrailLamps[]={
    {WatchHill,3,-1},{WatchHill,6,-1},{WatchHill,11,-1},{WatchHill,18,1},
    {WatchHill,23,1},{WatchHill,35,-1},{WatchHill,43,1},{WatchHill,54,-1},
    {WatchHill,65,1},{WatchHill,76,-1},{WatchHill,84,-1},{WatchHill,91,1},
    {WatchHill,103,1},{PineWay,6,-1},{PineWay,12,1},{PineWay,20,1},
    {PineWay,24,-1},{PineWay,30,1},{PineWay,39,-1},{PineWay,50,1},
};

struct Finger
{
    XY Foot,Home;
    int Route=0;
    double Remaining=0;
};
struct Guides
{
    std::vector<Finger> Markers;
    std::vector<Finger> Turns;
    size_t Unreachable=0;
    Guides()
    {
        struct Node
        {
            XY Site;
            double Cost=1.e9;
            std::vector<size_t> Nearby;
        };
        std::vector<Node> Network;
        std::array<std::vector<size_t>,CountRoutes> Steps;
        std::map<std::pair<int,int>,size_t> Sites;
        auto Find=[&](XY P)
        {
            const auto Key=std::make_pair(int(std::round(P.X*100)),int(std::round(P.Y*100)));
            const auto Insert=Sites.emplace(Key,Network.size());
            if(Insert.second) Network.push_back({P,1.e9,{}});
            return Insert.first->second;
        };
        for (int I=0;I<CountRoutes;++I)
        {
            for(const XY P:Paths()[I].Points)
            {
                const auto Next=Find(P);
                if(!Steps[I].empty())
                {
                    const auto Last=Steps[I].back();
                    Network[Last].Nearby.push_back(Next);
                    Network[Next].Nearby.push_back(Last);
                }
                Steps[I].push_back(Next);
            }
        }
        using Item=std::pair<double,size_t>;
        std::priority_queue<Item,std::vector<Item>,std::greater<Item>> Open;
        for (size_t I=0;I<Network.size();++I)
        {
            const double FromFire=Network[I].Site.Len();
            if(FromFire<=7.) Open.emplace(Network[I].Cost=FromFire,I);
        }
        while(!Open.empty())
        {
            const auto [Cost,I]=Open.top();
            Open.pop();
            const auto& Here=Network[I];
            if(Cost>Here.Cost)continue;
            for(size_t J:Here.Nearby)
            {
                auto& There=Network[J];
                const double Price=Cost+(There.Site-Here.Site).Len();
                if(Price<There.Cost) Open.emplace(There.Cost=Price,J);
            }
        }
        for(const auto& N:Network)
        {
            if(N.Cost>=1.e9) ++Unreachable;
            if(N.Nearby.size()<3 || N.Cost>=1.e9) continue;
            const auto Best=*std::min_element(N.Nearby.begin(),N.Nearby.end(),[&](size_t A,size_t B)
            {
                return (N.Site-Network[A].Site).Len()+Network[A].Cost <
                    (N.Site-Network[B].Site).Len()+Network[B].Cost;
            });
            const XY D=Network[Best].Site-N.Site;
            Turns.push_back({N.Site,D*(1./D.Len()),0,N.Cost});
        }

        // Leave the mouth of each fork to the destination boards. An arm
        // on the last metre of a side trail points across the junction and
        // can look like it sends a walker down the opposite road.
        auto Place=[&](int I,size_t J,const Node* From)
        {
            const bool Confirm=From!=nullptr;
            const auto& Line=Steps[I];
            const Node& A=Network[Line[J-1]],&B=Network[Line[J]],&C=Network[Line[J+1]];
            const XY P=B.Site;
            if(B.Nearby.size()>2 || P.Box()<117. || OnBridge(P,14.) ||
                (P-Beacon).Len()<28. || (P-Oak).Len()<30. || std::abs(A.Cost-C.Cost)<4.)return false;
            XY Ahead=C.Site-A.Site;
            Ahead=Ahead*((A.Cost>C.Cost?1.:-1.)/Ahead.Len());
            const double Margin=Paths()[I].Width+.62*Smooth(350,430,P.Box())+1.;
            // Seen down the approach, a tall board can eclipse the fire.
            // Prefer the opposite shoulder and keep the other as a fallback.
            double Side=1.;
            if(From)for(const auto& Sign:Boards())
            {
                if((Sign.Decision-From->Site).Sq()>.001)continue;
                if((Sign.Site-From->Site).Dot(Ahead.Turn())>0.)Side=-1.;
                break;
            }
            for(double S:{Side,-Side})
            {
                const XY Foot=P+Ahead.Turn()*(S*Margin);
                if(PathEdge(Foot)<.74 || Land().Sample(Foot,&Vertex::Bank)<1. ||
                    OnPier(Foot,4.))continue;
                bool Close=false;
                for(const auto& Fork:Turns)
                    if((Fork.Foot-Foot).Sq()<Square(Confirm?14.:26.)) {Close=true;break;}
                for(const auto& Lamp:TrailLamps)
                    if((Lamp.Foot()-Foot).Sq()<Square(4.)) {Close=true;break;}
                for(const auto& Spot:ValeForage::Verges)
                    if((XY{Spot.North,Spot.East}-Foot).Sq()<Square(3.5)) {Close=true;break;}
                for (const auto& Prev:Markers)
                    if((Prev.Foot-Foot).Sq()<Square(Confirm?25.:44.)) {Close=true;break;}
                if(Close)continue;
                Markers.push_back({Foot,Ahead,I,B.Cost});
                return true;
            }
            return false;
        };

        // First mark the actual departing leg of the shortest walk home.
        // Step along the centreline from the branch, including a fork at
        // either end of a trail. Do not jump to a nearby parallel path.
        for(int I=0;I<CountRoutes;++I)
        {
            if(I>=MillYard && I<HazelFalls)continue;
            const auto& Line=Steps[I];
            for(int J=0;J<int(Line.size());++J)
            {
                const auto& Fork=Network[Line[J]];
                if(Fork.Nearby.size()<3)continue;
                for(int Dir:{1,-1})
                {
                    double D=0.;
                    for(int K=J+Dir;K>0 && K+1<int(Line.size());K+=Dir)
                    {
                        const auto& B=Network[Line[K]];
                        D+=(B.Site-Network[Line[K-Dir]].Site).Len();
                        if(B.Nearby.size()>2 || D>25. || B.Cost+D>Fork.Cost+.001)break;
                        if(D>=16. && Place(I,K,&Fork))break;
                    }
                }
            }
        }

        for(int I=0;I<CountRoutes;++I)
        {
            if(I>=MillYard && I<HazelFalls)continue;
            const auto& Line=Steps[I];
            double Distance=0.;
            for(size_t J=1;J+1<Line.size();++J)
            {
                const auto& Here=Network[Line[J]];
                Distance+=(Here.Site-Network[Line[J-1]].Site).Len();
                if(Here.Nearby.size()>2){Distance=0.;continue;}
                if(Distance>=78. && Place(I,J,nullptr))Distance=-17.;
            }
        }
    }
};
inline const Guides& Waymarks(){static const Guides G;return G;}
}
