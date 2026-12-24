#include "../Source/Village/CampWardrobe.h"
#include "../Source/Village/CampRules.h"
#include "../Source/Village/CampBand.h"
#include "../Source/Village/CampStride.h"
#include "../Source/Village/CampDogRules.h"
#include "../Source/Village/CampOpeningRules.h"
#include "../Source/Village/CampSpeech.h"
#include "../Source/Village/TrailRules.h"
#include "../Source/Village/ValleySoil.h"
#include "../Source/Village/ValleyForage.h"
#include "../Source/Village/WheatFields.h"
#include "../Source/Village/ValleyLife.h"
#include "../Source/Village/BladeRules.h"
#include "../Source/Village/LootDice.h"
#include <cassert>
#include <vector>
#include <initializer_list>
#include <cstdio>
#include <cwchar>

// Walk every reachable square of a deep-wood map with a camper's width. The
// hedge must hold, and every clearing and pocket must be on foot.
static void WalkDeepWood(unsigned Seed)
{
    using namespace DeepWood;
    const auto M=Make(Seed,1+int(Seed%8));
    constexpr double Cell=25.,Camper=36.;
    constexpr int W=int(2*HalfX/Cell),H=int(2*HalfY/Cell);
    std::vector<char> Map(std::size_t(W)*H,0);
    auto At=[&](Spot P)
    {
        assert(Inside(P.X,P.Y));
        return std::size_t((P.Y-MidY+HalfY)/Cell)*W+std::size_t((P.X+HalfX)/Cell);
    };
    for (const auto& Post:M.Walls)
        for (double U=-106;U<=106;U+=12)
            for (double V=-66;V<=66;V+=12)
            {
                if (std::hypot(std::max(0.,std::abs(U)-70.),std::max(0.,std::abs(V)-30.))>Camper) continue;
                const double C=std::cos(Post.Yaw),S=std::sin(Post.Yaw);
                Map[At({Post.At.X+U*C-V*S,Post.At.Y+U*S+V*C})]=1;
            }
    for (const auto& Stone:M.Rocks)
        for (double U=-130;U<=130;U+=12)
            for (double V=-130;V<=130;V+=12)
                if (std::hypot(U,V)<=70.*Stone.Size+Camper) Map[At({Stone.At.X+U,Stone.At.Y+V})]=1;
    std::vector<std::size_t> Open{At(M.Glades.front().At)};
    Map[Open.back()]=2;
    while (!Open.empty())
    {
        const auto Here=Open.back();
        Open.pop_back();
        const Spot P{double(Here%W)*Cell-HalfX,double(Here/W)*Cell+MidY-HalfY};
        assert(M.Margin(P)<60.);
        for (auto Next:{Here-1,Here+1,Here-W,Here+W})
            if (!Map[Next]) { Map[Next]=2; Open.push_back(Next); }
    }
    assert(M.Glades.size()==Stops && M.Foes.size()<=Crowd && M.Glades.back().Kind==Hollow);
    for (const auto& G:M.Glades) assert(Map[At(G.At)]==2);
    for (const auto& K:M.Pockets) assert(Map[At(K.At)]==2 && M.Trail(K.At)>K.Radius+300.);
    for (const auto& F:M.Foes)
    {
        assert(Map[At(F.At)]==2 && Far(F.At,M.Glades[F.Stop].At)<M.Glades[F.Stop].Radius-100.);
        for (const auto& Stone:M.Rocks) assert(Far(F.At,Stone.At)>70.*Stone.Size+60.);
    }
}

static void WheatFields()
{
    const auto& Land=Vale::Land();
    assert(!Grain::Find(-1) && !Grain::Find(0));
    assert(Grain::Fields[0].Contains({-63.,15.3}));
    assert(Grain::Fields[0].Across==3);
    for (const auto& F:Grain::Fields)
    {
        assert(F.Count()>0 && F.Count()<100 && std::abs(F.Right.Sq()-1.)<.00001);
        assert(!Grain::Find(F.Id(F.Count())));
        for (int I=0;I<F.Count();++I)
        {
            assert(Grain::Find(F.Id(I))==&F);
            const auto Centre=F.At(I);
            assert(F.Contains(Centre));
            // Every corner is within the existing 239 cm hand reach.
            for (int X=-2;X<=2;++X) for (int Y=-2;Y<=2;++Y)
            {
                const auto P=Centre+F.Right*(X*F.Width*.25)+F.Right.Turn()*(Y*F.Length*.25);
                assert((P-Centre).Len()<2.39 && std::abs(Vale::Ground(P)-Vale::Ground(Centre))<1.);
                assert(F.Contains(P,.001));
                assert(Vale::InsideGlen(P)==(F.Key==1));
                if (F.Key==1) continue;
                assert(Vale::PathEdge(P)>1.2 && Land.Sample(P,&Vale::Vertex::Bank)>2.);
                assert(!ValeLife::Clearing(P) && !Vale::InMill(P,.6) && !Vale::OnBridge(P,1.));
            }
        }
    }
    ValeForage::Visit([](const ValeForage::Find& Item){ assert(!Grain::Cultivated(Item.P,.22)); });
}

int main()
{
    WheatFields();
    std::puts("PASS wheat reach, field IDs and clearance from paths, water, wildlife and trail finds");
    for (unsigned Seed=1;Seed<=120;++Seed) WalkDeepWood(Seed*7919u);
    {
        const auto A=DeepWood::Make(91,3),B=DeepWood::Make(91,3),C=DeepWood::Make(92,3);
        assert(A.Walls.size()==B.Walls.size() && A.Path(100.)==B.Path(100.) && A.Path(100.)!=C.Path(100.));
        assert(DeepWood::Make(91,1).Path(100.)==A.Path(100.) && DeepWood::Make(91,1).Foes.size()<A.Foes.size());
        assert(DeepWood::Health(1)==1. && DeepWood::Harm(1)==1. && DeepWood::Health(9)>DeepWood::Health(8));
        // One won trip pays for one reforge at that level, tusks aside, and a
        // sword kept level with the wood never needs more swings.
        for (int Level=1;Level<DeepWood::TopGear;++Level)
        {
            const auto Cost=DeepWood::Reforge(Level);
            for (unsigned Seed=1;Seed<=40;++Seed)
            {
                int Thorns=0,Glow=0;
                for (const auto& Foe:DeepWood::Make(Seed*7919u,Level).Foes)
                {
                    Thorns+=Foe.Kind==DeepWood::Thornling && !Foe.Hidden;
                    Glow+=Foe.Kind==DeepWood::Wisp;
                }
                assert(Thorns>=Cost.Thorns && Glow>=Cost.Glow && 3+Level/4>Cost.Heartwood);
            }
            assert(DeepWood::Edge(Level)>=DeepWood::Health(Level+1) && DeepWood::Edge(Level)>DeepWood::Edge(Level-1));
        }
        // A vest at the level of the trip makes every blow land as it did on
        // the first one. Past the last vest and sword, each level is steeper.
        for (int Level=1;Level<=DeepWood::TopGear;++Level)
            assert(DeepWood::Harm(Level)==DeepWood::Guarded(Level-1) && DeepWood::Steep(Level)==1.);
        for (int Level=DeepWood::TopGear;Level<DeepWood::TopLevel;++Level)
        {
            assert(std::abs(DeepWood::Health(Level+1)/DeepWood::Health(Level)-1.035)<1.e-9);
            assert(std::abs(DeepWood::Harm(Level+1)/DeepWood::Harm(Level)-1.035)<1.e-9);
        }
        assert(DeepWood::Guarded(200)==DeepWood::Harm(DeepWood::TopGear) && DeepWood::Health(900)==DeepWood::Health(DeepWood::TopLevel));
        assert(TrailRules::Safe({0,DeepWood::MidY,93},true) && !TrailRules::Safe({0,DeepWood::MidY,93},false));
        assert(!TrailRules::Safe({0,9000,93},true) && !TrailRules::Safe({0,DeepWood::MidY,20},true));
        std::puts("PASS 120 deep-wood maps stay closed, reachable and the same on every machine");
    }
    {
        using namespace LootDice;
        const auto Tusk=Name("mossback/mossback_tusk");
        assert(Tusk==Name(L"mossback/mossback_tusk") && Tusk!=Name("wisp/wisp_glow"));
        assert(Roll(91,3,1,Tusk)==Roll(91,3,1,Tusk) && Roll(91,3,1,Tusk)!=Roll(91,3,2,Tusk));
        assert(Roll(91,3,1,Tusk)!=Roll(91,4,1,Tusk) && Roll(92,3,1,Tusk)!=Roll(91,3,1,Tusk));
        assert(!Lands(.5,.12,14,16) && Lands(.5,.12,15,16) && Lands(.1,.12,0,16));
        // Many trips, eight seats: the odds hold and nobody passes the promise.
        struct { double Chance; int SureBy; double Average; } const Rules[]={{.12,16,0},{.5,4,0},{.025,80,0}};
        for (auto R:Rules)
        {
            // Average tries with a promise: the sum of the chances to still be waiting.
            double Left=1;
            for (int I=0;I<R.SureBy;++I) { R.Average+=Left; Left*=1.-R.Chance; }
            long Tries=0,Finds=0;
            for (int Seat=1;Seat<=8;++Seat)
            {
                int Misses=0;
                for (int N=0;N<100000;++N)
                {
                    ++Tries;
                    if (Lands(Roll(7919*(N/20+1),N%20,Seat,Tusk),R.Chance,Misses,R.SureBy)) { Misses=0; ++Finds; }
                    else ++Misses;
                    assert(Misses<R.SureBy);
                }
            }
            assert(std::abs(double(Tries)/double(Finds)/R.Average-1.)<.02);
        }
        std::puts("PASS loot rolls repeat, match their odds within 2 percent and always keep the promise");
    }
    {
        using namespace BladeRules;
        assert(Vitals(0,0,true) && !Vitals(0,0,false) && !Vitals(1.5,1,true));
        assert(!Vitals(101,52,true) && !Vitals(17,-1,true) && !Vitals(90,101,true));
        assert(Vitals(100,101,false,101) && Vitals(90,105,true,105));
        assert(!Vitals(100,101.25,false,101) && !Vitals(90,105,true,104));
        int Chain=Ready;
        for (int I=Light1; I<=Light4; ++I)
        {
            Chain=Select(Chain,.01,false,false,0);
            assert(Chain==I);
        }
        assert(Select(Chain,.01,false,false,0)==Light1);
        assert(Select(Light2,.25,false,false,0)==Thrust && Select(Light2,.91,false,false,0)==Light1);
        assert(Select(Light1,.02,true,false,0)==Heavy && Select(0,1,true,true,0)==Leap);
        assert(Select(0,1,false,true,0)==Dash && Select(0,1,false,true,Riposte)==Riposte);
        assert(Select(0,1,true,false,ReturnCut)==ReturnCut);
        assert(Moves[Leap].Third>0 && Moves[Riposte].Second>0);
        for (int I=Light1;I<=ReturnCut;++I)
        {
            const auto& Cut=Moves[I];
            assert(Swing(I) && Cut.Damage>0 && Cut.First>0 && Cut.First<Cut.Duration);
            assert(Cut.Duration>Cut.Second && Cut.Duration>Cut.Third && Cut.Contact(3)<0);
            assert(LastContact(I)<=Defense(I) && Defense(I)<Link(I) && Link(I)<Cut.Duration);
            assert(ReleaseStep(I)>0 && ReleaseStep(I)<=Defense(I));
            assert(Within(Cut,Cut.Range,Cut.Arc*.5) && !Within(Cut,Cut.Range+1,0));
            assert(!Within(Cut,0,-Cut.Arc*.5-1));
        }
        assert(Resolve(false,false,true,true,true,100)==Miss);
        assert(Resolve(true,false,false,true,true,0)==Deflected);
        assert(Resolve(true,false,false,false,true,BlockCost)==Blocked);
        assert(Resolve(true,false,false,false,true,BlockCost-1)==Hit);
        assert(Resolve(true,true,false,true,true,100)==Hit);
        assert(Resolve(true,true,true,true,true,100)==Evaded);
        assert(OnBeat(Lunge.Contact(),.511+Parry,Parry));
        assert(!OnBeat(Lunge.Contact(),.43+Parry,Parry));
        assert(!OnBeat(Lunge.Contact(),.66+Parry,Parry));
        assert(OnBeat(Spin.Contact(),.78+RollSafe,RollSafe));
        // Late travel is safe even outside the more demanding counter window.
        constexpr double roll=2.+RollCooldown;
        assert(InRoll(2.503,roll) && InRoll(2.468,roll));
        assert(!InRoll(2.503,roll,PerfectRoll) && InRoll(2.229,roll,PerfectRoll));
        assert(!InRoll(1.99,roll) && !InRoll(2.56,roll) && !InRoll(.01,0.));
        assert(Resolve(true,true,InRoll(2.51,roll),false,false,0)==Evaded);
        assert(ResponseLead(0.)==0. && ResponseLead(-1.)==0. && ResponseLead(900.)==.14);
        assert(!Accented(false,.235) && Accented(false,.235-ResponseLead(110.)));
        assert(Accented(true,.221) && !Accented(true,-.001));
        assert(Accent(false)<Parry && Accent(true)<RollSafe);
        std::puts("PASS warning closes earlier for a guest, unchanged contact and defense windows");
        assert(Lunge.Contact()>.6 && Lunge.Contact()<.66 && Spin.Contact()>.88 && Spin.Contact()<.91);
        assert(Spin.Damage>Lunge.Damage && RollSafe<Moves[Dodge].Duration);
        assert(OriginalCuts[Leap].Third==.78 && Defense(Leap)>.92 && Link(Leap)>Defense(Leap));
        assert(Moves[Light1].First==.066);
        for (int I=Light1;I<Light4;++I)
            assert(std::abs(Link(I)+Moves[I+1].First-Moves[I].First-60./146.)<1e-8);
        for (int N=1;N<=2;++N)
            assert(std::abs(Moves[Leap].Contact(N)-Moves[Leap].Contact(N-1)-60./187.5)<1e-8);
        assert(ContactHold(Heavy)==.44 && ContactHold(Leap)==0.);
        assert(Link(Heavy,false)>Defense(Heavy) && Link(Heavy,false)<.87);
        assert(NextStrike(Leap,true,true)>Moves[Leap].Third && NextStrike(Leap,true,true)<AirPlant);
        assert(NextStrike(Leap,true,false)>AirPlant && NextStrike(Heavy,false,false)>.85);
        assert(Elevation(Heavy,0.,Leap)>15 && Elevation(Heavy,.4,Leap)>460);
        assert(Elevation(Heavy,SlamContact,Leap)==0 && Elevation(Light1,.06,Heavy)==0);
        assert(QueueWindow(Leap,true)>.75 && QueueWindow(Heavy,true)>.7);
        for (int Id:{int(Light4),int(Riposte),int(ReturnCut)})
        {
            assert(HoldSource(Ready,Id,-.021)==Id && HoldSource(Ready,Id,.072)==Id);
            assert(HoldSource(Ready,Id,.15)==Ready && HoldSource(Heavy,Id,0.)==Heavy);
            assert(Follow(Id,Id,-.15,true,false,0)==Leap);
            assert(Follow(Id,Id,-.15,false,false,0)==Light1);
        }
        assert(Follow(Leap,Leap,-.4,true,true,0)==Heavy);
        assert(Follow(Leap,Leap,-.4,false,false,0)==Light1);
        assert(Follow(Ready,Light4,.2,true,false,0)==Heavy);
        assert(Follow(Ready,Ready,0.,true,false,Riposte)==Riposte);
        assert(std::abs(Link(Heavy)-Link(Heavy,false)-SlamHold)<1.e-8);
        assert(Elevation(Heavy,.07)==0. && Elevation(Light1,.25)==0.);
        assert(Elevation(Heavy,.43)>350 && Elevation(Heavy,Moves[Heavy].First)==0.);
        assert(std::abs(PoseTime(Heavy,Moves[Heavy].First)-.42)<1.e-8);
        assert(Elevation(Leap,Moves[Leap].Second)>410 && Elevation(Leap,AirPlant)==0.);
        assert(std::abs(PoseTime(Leap,AirPlant)-.924)<1.e-8);
        for (int More=0;More<=2;++More)
        {
            assert(AirTurns(AirPlant,More)==3+More);
            for (int N=0;N<3;++N)
            {
                const double At=Moves[Leap].Contact(N);
                assert(std::abs(AirTurns(At,More)-(.5+N+std::min(N,More)))<1.e-8);
                assert(Elevation(Leap,At)>107.);
            }
        }
        for (int Act:{Heavy,Leap})
        {
            assert(Link(Act)>Defense(Act) && Link(Act)<Moves[Act].Duration);
            for (int K=1;K<=2000;++K)
            {
                const double T=K*.001;
                assert(PoseTime(Act,T)>PoseTime(Act,T-.001));
                assert(Elevation(Act,T)>=0. && std::abs(Elevation(Act,T)-Elevation(Act,T-.001))<3.);
            }
        }
        assert(Defense(Riposte)>.26 && Defense(Heavy)>.48 && Defense(Light1)==Moves[Light1].First);
        assert(Link(Light1)+Link(Light2)+Link(Light3)+LastContact(Light4)<1.3);
        std::puts("PASS four cuts at 146 BPM, 187.5 BPM twist, recovery links and defense after the final contact");
        std::puts("PASS sword chains, reach, stamina, gold parry, red spin, dodge and saved vitals");
    }
    {
        using namespace TrailRules;
        constexpr Route Trail={{-124.,2820.,0.},295.};
        assert(!Trail.Near({-114.,1920.,93.},false));
        for (bool Wood:{false,true})
        {
            const auto G=Trail.Gate(Wood);
            const Point P={G.X+80,G.Y,93.};
            assert(Trail.MayTravel(P,Wood,Wood,false,false,true));
            assert(!Trail.MayTravel(P,Wood,!Wood,false,false,true));
            assert(!Trail.MayTravel(P,Wood,Wood,true,false,true));
            assert(!Trail.MayTravel(P,Wood,Wood,false,true,true));
            assert(!Trail.MayTravel(P,Wood,Wood,false,false,false));
            assert(!Trail.Near({0,0,93},Wood));
            assert(!Safe({0,0,0},Wood) && !Safe({6000,0,93},Wood));
            for (int I=0;I<15;++I)
            {
                const auto Q=Trail.Landing(Wood,I);
                assert(!Trail.Near(Q,Wood));
                const auto Pose=Local(Q,Wood);
                assert(Safe(Pose,Wood));
                const auto R=World(CampRules::ToEngine(CampRules::ToSave(Pose)),Wood);
                assert(std::abs(R.X-Q.X)<.0001 && std::abs(R.Y-Q.Y)<.0001);
                for (int J=0;J<I;++J)
                {
                    const auto A=Trail.Landing(Wood,J);
                    assert(std::hypot(Q.X-A.X,Q.Y-A.Y)>92.);
                }
            }
        }
        assert(!Safe(Local(Trail.Landing(true,0),false),false));
        const auto& A=Vale::Land();
        assert(Offset*.5>Vale::Extent*100.);
        assert(!Playable({0,3500,93},false,-11300.,false));
        assert(Playable({0,3500,93},false,-11300.,true));
        assert(!Playable({0,3500,-70},false,-11300.,true));
        assert(!Playable({Offset,0,93},false,-11300.,true));
        assert(!Playable({8700,0,93},true,-11300.,true));
        for(int I=0;I<=Vale::Count;++I)for(int J=0;J<=Vale::Count;++J)
        {
            Vale::XY P{Vale::Axis(I),Vale::Axis(J)};
            if(Vale::InsideGlen(P,.01))assert(A.At(I,J).Z==0.f);
        }
        for(const auto& Bridge:Vale::Crossings)
        {
            const auto P=Bridge.Center;
            const Point OnDeck{P.X*100,P.Y*100,Vale::FloorHeight(P)*100+92.};
            assert(Playable(OnDeck,false,-11300.,true));
            assert(!Playable(OnDeck,false,-11300.,false));
            assert(!Vale::Arable(P,Vale::Ground(P),.54,.4));
        }
        int Plots=0,Finds=0;
        for(double X=-800;X<=800;X+=25)for(double Y=-800;Y<=800;Y+=25)
        {
            const Vale::XY P{X,Y};
            if(P.Box()<112.)continue;
            if(Vale::Arable(P,Vale::Ground(P),.54,.65))++Plots;
        }
        assert(Plots>900);
        ValeForage::Visit([&](const ValeForage::Find& Item){
            assert(std::abs(Vale::Ground(Item.P)-Item.Z)<.006);
            assert(!Vale::InsideGlen(Item.P));
            ++Finds;
        });
        assert(Finds>=500);
        std::printf("PASS valley boundary, bridge and garden heights, %d dry plots and %d trail finds\n",Plots,Finds);
        puts("PASS trail ownership guards, 15 distinct landings, area-local save round trip");
        constexpr double West=-10410.;
        constexpr Point Meadow={-10110.,1830.,92.};
        assert(Safe(Meadow,false,West) && !Safe(Meadow,true,West));
        assert(Safe(CampRules::ToEngine(CampRules::ToSave(Meadow)),false,West));
        assert(!Safe({West,0,92},false,West) && !Safe({West-300,0,92},false,West));
        assert(!Safe({0,2980,92},false,West) && !Safe({2980,0,92},false,West));
        assert(!Safe({0,-2980,92},false,West) && !Safe({West+125,0,0},false,West));
        puts("PASS meadow extends west only, with the same ground and forest bounds");
    }
    {
        using CampSpeech::At;
        assert(At("o",.5).Round>.7f && At("ee",.5).Wide>.7f);
        assert(At("m",.5).Press>.7f && At("L",.5).Tongue>.5f);
        assert(At("",.5).Jaw==0 && At("!?...",.5).Jaw==0);
        assert(At("A",.5).Jaw>.8f && At("A",0).Jaw==0 && At("A",1).Jaw==0);
        assert(At(L"ooo",.4).Round>.7f);
        for (int I=0;I<=400;++I)
        {
            const auto S=At(L"Old Bramble! There's my friend.",I/400.);
            for (auto F : {S.Jaw,S.Round,S.Wide,S.Press,S.Tongue}) assert(F>=0 && F<=1);
        }
    }
    {
        using namespace CampOpening;
        assert(!Watching(1,0,false,0));
        assert(!Seat(0) && !Seat(9));
        uint8_t Gone=0;
        for (int I=1;I<=8;++I)
        {
            assert(Watching(I,1,false,Gone));
            assert(Accept(1,1,false,I,Gone,false,I==1));
            Gone|=Seat(I);
            assert(!Watching(I,1,false,Gone));
            assert(!Accept(1,1,false,I,Gone,false,I==1));
            assert(!Accept(2,1,false,I,0,false,false));
        }
        assert(Gone==255 && Accept(1,1,true,1,Gone,true,true));
        assert(!Accept(1,1,true,2,Gone,true,false));
        assert(!Accept(1,1,false,1,0,true,true));
        assert(!Accept(1,1,true,1,0,false,true));
        assert(!Accept(1,2,true,1,0,true,true));
        assert(Time(-2.,1.,false)==0 && Time(0.,0.,true)==Duration);
        assert(Time(39.,10.,false)==DuetAt && Time(99.,49.,false)==Dawn);
        assert(Time(1.,-128.,false)==Duration && Time(130.,0.,false)==Duration);
        assert(Bookmark(1,1,0,0) && Bookmark(1,2,255,Duration));
        assert(!Bookmark(0,1,0,3) && !Bookmark(1,0,0,3) && !Bookmark(1,2.5,0,3));
        assert(!Bookmark(1,1,-1,0) && !Bookmark(1,1,256,1) && !Bookmark(1,1,.5,2));
        assert(!Bookmark(1,1,1,-.1) && !Bookmark(1,1,1,Duration+.1));
        assert(!Bookmark(1,1,1,std::numeric_limits<double>::quiet_NaN()));
        std::puts("PASS opening cues, eight private skips, save bounds, stale requests and host replay");
    }
    {
        using namespace CampDog;
        auto Old=Route(0.);
        assert(Old.Action==Wag && InReach(Old,Old.X,Old.Y+166.,92.));
        assert(!InReach(Old,Old.X,Old.Y+166.1,92.));
        assert(!InReach(Old,Old.X,Old.Y,170.));
        assert(Pet(Old,3.,-172.,true).Action==Scratch);
        assert(std::abs(Angle(179.,-179.,.5)-180.)<.00001);
        bool Seen[Count]={};
        for (double T=.01; T<2.*Period(); T+=.01)
        {
            const auto New=Route(T);
            Seen[New.Action]=true;
            assert(std::hypot(Old.X-New.X,Old.Y-New.Y)<=.0101*Speed);
            assert(std::hypot(New.X,New.Y)>150.);
            assert(std::abs(std::remainder(New.Facing-Old.Facing,360.))<6.);
            Old=New;
        }
        assert(Seen[Walk] && Seen[Idle] && Seen[Wag] && Seen[Nose] && Seen[Sit]);
        std::puts("PASS Baxter route, turns, reach, pet and loop continuity");
    }
    using namespace CampWardrobe;
    for (int Index=0; Index<=255; ++Index)
    {
        const Look Id=static_cast<Look>(Index);
        assert(Valid(Id)==(Id>=1 && Id<=22));
        assert(StudyCode(Id,0)==0 && StudyCode(Id,10)==0 && StudyCode(Id,-1)==0);
        for (int Trial=1; Trial<=9; ++Trial)
        {
            const int Code=StudyCode(Id,Trial);
            if (!Valid(Id) || PairNumber(Id)==1) assert(Code==0);
            else
            {
                assert(Code/100==PairNumber(Id) && Code%10==Trial);
                assert(Code/10%10==int(!IsPortrait(Id)));
                assert(Code==StudyCode(Pocket(Id),Trial));
                assert(Code!=StudyCode(Character(Id),Trial));
            }
        }
        if (!Valid(Id)) continue;
        assert(Character(Character(Id))==Id);
        assert(Pocket(Pocket(Id))==Id);
        assert(ForPair(Id,0)==0 && ForPair(Id,11)==0);
        const int N=PairNumber(Id);
        assert(N>=1 && N<=10 && N==PairNumber(Character(Id)));
        assert(Overalls(Id)==(N==8));
        assert(Fitting(Id)==(N!=1 && N!=8));
        assert(IsPortrait(NextPair(Id,false))==IsPortrait(Id));
        assert(PairNumber(NextPair(NextPair(Id,false),true))==N);
        if (!Fitting(Id)) assert(FromParts(IsPortrait(Id),Overalls(Id),Kerchief(Id))==Id);
        if (!Overalls(Id) || Kerchief(Id)) assert(ForPair(Id,N)==Id);
        else assert(ForPair(Id,N)==Pocket(Id));
        assert(Overalls(Id) || !Kerchief(Id));
    }
    for (Look Body : {Portrait,Village})
    {
        Look Id=Body;
        for (int N=1; N<=SetCount; ++N)
        {
            assert(ForPair(Body,N)==Id && PairNumber(Id)==N);
            assert(ForPair(Character(Body),N)==Character(Id));
            assert(*Collection[N].Code && *Collection[N].Name);
            for (int Other=1; Other<N; ++Other)
                assert(std::wcscmp(Collection[N].Code,Collection[Other].Code)!=0);
            Id=NextPair(Id,false);
        }
        assert(Id==Body);
    }
    Selection Pending;
    Pending.Offer(7);
    assert(Pending.Take(1,1.0)==7);
    Pending.Offer(9);
    assert(Pending.Take(7,1.04)==0);
    Pending.Offer(11);
    Pending.Offer(255);
    assert(Pending.Take(7,1.18)==0);
    assert(Pending.Take(7,1.23)==11);
    assert(Pending.Take(11,1.5)==0);
    Pending.Offer(13);
    Pending.Offer(11);
    assert(!Pending.Take(11,1.6));
    Pending.Offer(14);
    assert(Pending.Take(11,1.61)==14);
    std::puts("PASS rapid wardrobe keys, cancellation and host pacing");
    std::puts("PASS ten pairs on both bodies, stable IDs, pocket and wraparound");
    assert(Ground(0)==Gait::Rest && Ground(156)==Gait::Walk);
    assert(Ground(380)==Gait::Jog && Ground(660)==Gait::Sprint);
    for (auto State : {Gait::Walk,Gait::Jog,Gait::Sprint})
    {
        const auto A=Clip(State,true), B=Clip(State,false);
        assert(A.First==B.First && A.Frames==B.Frames);
        assert(A.Speed>0 && A.Speed<B.Speed);
        assert(MidStance(State)>=0 && MidStance(State)<A.Frames);
        assert(HeelStrike(State)>=0 && HeelStrike(State)<A.Frames);
    }
    for (auto State : {Gait::Rest,Gait::Walk,Gait::Jog,Gait::Sprint,Gait::Jump,Gait::RunningJump})
        assert(Clip(State).First+Clip(State).Frames<=442);
    std::puts("PASS appearance whitelist, reversible changes, saved IDs and motion ranges");
    using namespace CampRules;
    for (int Count : {4,8})
    {
        bool Used[Capacity+1]{};
        auto Taken = [&](int Id){return Used[Id];};
        for (int Id=1; Id<=Count; ++Id)
        {
            assert(Allocate(0,Taken)==Id);
            assert(Allocate(Id,Taken)==Id);
            Used[Id]=true;
            assert(!Allocate(Id,Taken));
            for (int J=1; J<Id; ++J) assert(std::wcscmp(Colors[Id-1],Colors[J-1])!=0);
            double A=SpawnAngle(Id)*std::acos(-1.)/180.;
            Point Original{4.25*std::sin(A),.93,4.25*std::cos(A)};
            Point U=ToEngine(Original);
            assert(std::abs(std::hypot(U.X,U.Y)-425)<1.e-8);
            assert(std::abs(U.Z-93)<1.e-8);
            Point Round=ToSave(U);
            assert(std::abs(Round.X-Original.X)+std::abs(Round.Y-Original.Y)+std::abs(Round.Z-Original.Z)<1.e-10);
        }
        if (Count==Capacity) assert(!Allocate(0,Taken));
        Used[3]=false;
        assert(Allocate(3,Taken)==3);
        assert(!Allocate(-1,Taken) && !Allocate(9,Taken));
        std::printf("PASS %d local slots: allocation, duplicate rejection, rejoin, palette, spawn and save coordinates\n",Count);
    }
    Roster R;
    const auto Full = (1u<<Capacity)-1;
    const auto Departures=Roster::Bit(3)|Roster::Bit(8);
    assert(!Roster::Bit(0) && !Roster::Bit(9));
    assert(!R.Sample(Full).Returned);
    assert(R.Sample(Full^Departures).Left==Departures);
    assert(!R.Sample(Full^Departures).Left);
    assert(R.Sample(Full).Returned==Departures);
    assert(!R.Sample(Full).Returned);
    std::puts("PASS roster initial joins, simultaneous exits, returns and duplicate suppression");
    assert(SavedPhrase(-1)==FirstPhrase && SavedPhrase(SongLength)==FirstPhrase);
    assert(SavedPhrase(0)==0 && SavedPhrase(41.5)==41.5);
    assert(std::abs(Phrase(17.,17.-FirstPhrase)-FirstPhrase)<1e-8);
    assert(std::abs(Phrase(5.+SongLength*3,2.)-3.)<1e-8);
    assert(Phrase(2.,3.)==0.);
    {
        namespace B=CampBand;
        using T=B::Tune;
        using S=B::Show;
        const auto Solo=B::SoloLength;
        const auto Pair=CampRules::SongLength;
        const auto Second=Pair+B::Pause;
        const auto Again=Second+Solo+B::Pause;
        for (int Day=1;Day<=11;++Day)
        {
            const auto Set=B::Evening(Day);
            assert(B::At(Set,-B::Lead).Time==0.);
            const bool QuietFirst=Day==5 || Day==7 || Day==9;
            assert(B::At(Set,0.).Song==(QuietFirst?T::Embers:T::Together));
            assert(B::At(Set,(QuietFirst?Solo:Pair)+.65).Song==T::Break);
            assert(B::At(Set,(QuietFirst?Solo:Pair)+B::Pause+.23).Song==
                (QuietFirst || Day==10?T::Together:T::Embers));
        }
        assert(B::At(S::Quiet,95.).Song==T::Break);
        assert(B::At(S::Solo,Solo+B::Pause+.5).Song==T::Embers);
        assert(B::At(S::Porch,Second+.5).Song==T::Together);
        assert(B::At(S::Friends,Second+.5).Song==T::Embers);
        assert(std::abs(B::At(S::Friends,Again*11.+3.).Time-3.)<.0001);
        assert(B::Fiddle(0.)==0. && B::Fiddle(14.)==1. && B::Fiddle(60.)==0.);
        assert(B::Fiddle(81.)==1. && B::Fiddle(126.)==1. && B::Fiddle(163.)==0.);
        for (auto Set:{S::Solo,S::Friends,S::Fireside,S::Festival,S::Porch})
            for (int I=0;I<48000;++I)
            {
                const auto T0=I/60.;
                const auto Live=B::At(Set,T0),Joined=B::At(Set,(T0+360.)-360.);
                assert(Live.Song==Joined.Song && std::abs(Live.Time-Joined.Time)<1e-8);
                assert(Live.Time>=0. && Live.Time<(Live.Song==T::Embers?Solo:Pair));
                if (Set==S::Festival || Set==S::Porch) assert(Live.Song!=T::Embers);
            }
        std::puts("PASS band starts, solo and group rotation, rests and late joins");
    }
    std::puts("PASS duet entry, save bounds, wrap and preroll");
    assert(PineStrength(.5f)==3 && PineStrength(1.f)==4 && PineStrength(1.5f)==5);
    assert(StrikeSeconds<SwingCooldown && SwingCooldown<SwingInterval);
    assert(InReach(1,275.*275.) && !InReach(0,276.*276.) && !InReach(-1,0.));
    assert(InReach(3,338.*338.,19.,104.) && !InReach(0,339.*339.,19.,104.));
    assert(!InReach(1,276.*276.,0.,25.) && !InReach(-1,0.,0.,104.));
    assert(!InReach(1,0.,135.,104.) && !InReach(1,0.,-135.,104.));
    for(unsigned I:{0u,1u,255u,256u,47945u,65536u,0xffffffu})
        for(int D=-1;D<=4;++D)for(unsigned A=0;A<32;++A)
        {
            const auto W=Wear::Pack(D,A,I);
            assert(Wear::Index(W)==I && Wear::Damage(W)==D && Wear::Cut(W)==A);
            assert((W&255u)==Wear::Pack(D,A));
        }
    std::puts("PASS oak reach, ledge limits and every cut angle through the network representation");
    assert(!Due(0,1210.,1200.,false) && !Due(-1,1199.,1200.,false));
    assert(!Due(-1,1200.,1200.,true) && Due(-1,1200.,1200.,false));
    std::puts("PASS harvest strength, strike timing, reach and occupied regrowth");
    for (bool PortraitRig : {false,true})
    {
        for (int Angle=-40; Angle<=100; ++Angle)
        {
            const auto Planted=CampStride::Profile(Angle,15.,PortraitRig);
            assert(Planted.Drop==0 && Planted.Relax==0);
            const auto Flex=CampStride::Profile(Angle,48.,PortraitRig);
            assert(Flex.Front>=0 && Flex.Front<13 && Flex.Drop>=0 && Flex.Drop<10);
            if (Angle<=0) assert(Flex.Front==0 && Flex.Drop==0);
            if (Angle==36) assert(Planted.Front>4 && Planted.Front<=5);
            if (Angle==85) assert(Angle-Flex.Relax>55 && Angle-Flex.Relax<61);
        }
    }
    assert(Ground(CampStride::StrollCm)==Gait::Walk);
    std::puts("PASS two thigh profiles, heel contact, free knee travel and walking pace");
    assert(SprintCm>WalkCm && JumpCm*JumpCm/(2*GravityCm)>100);
}
