#include "../Source/Village/BuildRules.h"
#include <cassert>
#include <cstdio>
#include <map>
#include <string>

using namespace Build;

namespace
{
struct Yard
{
    std::vector<Piece> All;
    double Tilt=0;
    int Next=1;
    double Soil(double X,double) const { return X*Tilt; }
    bool Aim(int Kind,Spot Eye,Spot Hit,Piece& Out,int Turn=0) const
    {
        return Suggest(Kind,0,Look{Eye,Hit,Turn},All,[this](double X,double Y){ return Soil(X,Y); },Out);
    }
    Piece Put(int Kind,Spot Eye,Spot Hit,int Turn=0)
    {
        Piece P;
        const bool Ok=Aim(Kind,Eye,Hit,P,Turn);
        if (!Ok) std::printf("no place for %s at %.0f %.0f %.0f\n",Names[Kind],Hit.X,Hit.Y,Hit.Z);
        assert(Ok);
        assert(Held(P,All,[this](double X,double Y){ return Soil(X,Y); }) && !Conflict(P,All));
        P.Id=Next++;
        All.push_back(P);
        return P;
    }
    std::map<int,int> Count() const
    {
        std::map<int,int> N;
        Join(All,[&](const Part& P){ ++N[P.Kind]; });
        return N;
    }
};

// Stand outside, look over the shoulder.
constexpr double Head=250;
}

int main()
{
    {
        Yard Y;
        // A cabin two squares by two, built the way a player would.
        const auto A=Y.Put(Floor,{-500,20,Head},{10,20,0});
        assert(A.X==0 && A.Y==0 && A.Z==Slab);
        const auto B=Y.Put(Floor,{-500,20,Head},{190,20,0});
        const auto C=Y.Put(Floor,{-500,190,Head},{0,190,0});
        const auto D=Y.Put(Floor,{-500,190,Head},{210,190,0});
        assert(B.X==4 && C.Y==4 && D.X==4 && D.Y==4 && D.Z==Slab);

        // Look at the near edge of the floor, then the far one.
        const auto W=Y.Put(Wall,{-500,0,Head},{-85,0,18});
        assert(W.X==-2 && W.Y==0 && W.Z==Slab && W.Turn==2);
        const auto W2=Y.Put(Doorway,{-500,200,Head},{-85,200,18});
        assert(W2.X==-2 && W2.Y==4 && W2.Turn==2);
        const auto E=Y.Put(Window,{800,0,Head},{285,0,18});
        assert(E.X==6 && E.Turn==0);
        Y.Put(Wall,{800,200,Head},{285,200,18});
        for (double X:{0.,200.})
        {
            const auto S=Y.Put(Wall,{X,-600,Head},{X,-85,18}),N=Y.Put(Wall,{X,900,Head},{X,285,18});
            assert(S.Turn==3 && N.Turn==1 && S.Y==-2 && N.Y==6);
        }
        assert(Y.Count()[Post]==4);

        const auto Leaf=Y.Put(Door,{-500,200,Head},{-100,200,110});
        assert(Leaf.X==W2.X && Leaf.Y==W2.Y && Leaf.Turn==W2.Turn);
        Piece Again;
        assert(!Y.Aim(Door,{-500,200,Head},{-100,200,110},Again));

        // Roofs from outside: each side drains toward the player.
        const auto R=Y.Put(Roof,{-600,0,Head},{0,0,300});
        assert(R.X==0 && R.Y==0 && R.Z==Slab+Storey && R.Turn==0);
        const auto R2=Y.Put(Roof,{-600,200,Head},{0,200,300});
        assert(R2.Turn==0 && R2.Y==4 && R2.Z==R.Z);
        const auto R3=Y.Put(Roof,{900,0,Head},{200,0,300});
        const auto R4=Y.Put(Roof,{900,200,Head},{200,200,300});
        assert(R3.Turn==2 && R4.Turn==2 && R3.X==4 && R4.X==4);
        const auto Before=Y.Count();
        auto N=Before;
        assert(N[Eave]==4 && N[Gable]==4 && N[Ridge]==2 && N[RidgeL]==1 && N[RidgeR]==1 && !N[Fill]);
        assert(N[VergeLE]==2 && N[VergeRE]==2 && !N[VergeL] && !N[VergeR]);

        // The order in which pieces were placed never changes the joins.
        std::reverse(Y.All.begin(),Y.All.end());
        assert(Y.Count()==Before);
        std::puts("PASS a cabin snaps together and closes its own corners, gables and roof");
    }
    {
        Yard Y;
        for (double X:{0.,200.,400.}) Y.Put(Floor,{-500,0,Head},{X,0,0});
        const auto Low=Y.Put(Wall,{-500,0,Head},{-85,0,18});
        const auto High=Y.Put(Wall,{-600,0,Head},{-100,0,230});
        assert(High.X==Low.X && High.Z==Low.Z+Storey && High.Turn==Low.Turn);
        const auto Up=Y.Put(Floor,{-600,0,Head},{0,0,262});
        assert(Up.Z==Slab+Storey && Up.X==0);
        // Climb away from the player and arrive one storey up.
        Yard Z;
        for (double X:{0.,200.,400.,600.}) Z.Put(Floor,{-500,0,Head},{X,0,0});
        const auto S=Z.Put(Stairs,{-500,0,Head},{200,0,18});
        assert(S.Turn==0 && S.X==6 && S.Z==Slab);
        Piece Lid{99,Floor,0,8,0,Slab+Storey,0};
        assert(Conflict(Lid,Z.All)==Headroom);
        const auto Landing=Z.Put(Floor,{-500,0,Head},{600,0,262});
        assert(Landing.X==12 && Landing.Z==Slab+Storey);
        // From outside, the wall top offers the room before a balcony, and a
        // wall against the sky is the near one.
        Yard T;
        for (double X:{0.,200.}) T.Put(Floor,{-500,0,Head},{X,0,0});
        T.Put(Wall,{-500,0,Head},{-85,0,18});
        T.Put(Wall,{900,0,Head},{285,0,18});
        const auto Room=T.Put(Floor,{-700,0,Head},{-110,0,235});
        assert(Room.X==0 && Room.Z==Slab+Storey);
        const Look Over{{-700,0,Head},{560,0,560},0,true};
        Piece Near;
        assert(Suggest(Wall,0,Over,T.All,[](double,double){ return 0.; },Near) && Near.X==-2 && Near.Z==Slab+Storey);
        // A place that can't be built gives way to a good one close by, and
        // still shows, with its reason, when nothing else is near.
        const auto Flat=[](double,double){ return 0.; };
        Piece Pick;
        const Look Down{{-500,0,Head},{0,0,0},0};
        assert(Suggest(Floor,0,Down,{},Flat,[](const Piece&){ return 90.; },Pick) && !Pick.X && !Pick.Y);
        assert(Suggest(Floor,0,Down,{},Flat,[](const Piece& P){ return P.X || P.Y?0.:400.; },Pick) && (Pick.X || Pick.Y));
        // Inside four walls a roof belongs on top of them, not on the floor.
        Yard R;
        R.Put(Floor,{-500,0,Head},{0,0,0});
        R.Put(Wall,{-500,0,Head},{-85,0,18});
        R.Put(Wall,{500,0,Head},{85,0,18});
        R.Put(Wall,{0,-500,Head},{0,-85,18});
        R.Put(Wall,{0,500,Head},{0,85,18});
        assert(R.Aim(Roof,{-60,0,190},{85,0,150},Pick) && Pick.Z==Slab+Storey);
        assert(!R.Aim(Roof,{-60,0,190},{20,0,18},Pick) || Pick.Z>Slab);
        std::puts("PASS upper storeys, stairs and the opening above them");
    }
    {
        // A gentle hill. The first floor clears the high corner and its
        // neighbours stay level with it.
        Yard Y;
        Y.Tilt=.06;
        const auto A=Y.Put(Floor,{-500,0,Head},{0,0,0});
        assert(A.Z*Step>=6+18 && A.Z*Step<6+18+Step);
        const auto B=Y.Put(Floor,{-500,0,Head},{200,0,12});
        const auto C=Y.Put(Floor,{-900,0,Head},{-200,0,-12});
        assert(B.Z==A.Z && C.Z==A.Z);
        // Fences sink into the slope instead of floating.
        Yard F;
        F.Tilt=.06;
        const auto P=F.Put(Fence,{0,-500,Head},{0,10,0});
        assert(P.Turn%2 && P.Z*Step<=-6 && P.Z*Step>-6-Step-.01);
        const auto Q=F.Put(Fence,{200,-500,Head},{200,10,12});
        assert(Q.X==P.X+4 && Q.Turn==P.Turn && Q.Z>=P.Z && Q.Z*Step<=6);
        std::puts("PASS level floors and planted fences on a slope");
    }
    {
        // A tower with a pointed roof, and a deep hall whose roof climbs twice.
        Yard Y;
        Y.All={{1,Wall,0,-2,0,Slab,2},{2,Wall,0,0,-2,Slab,3},{3,Floor,0,0,0,Slab,0}};
        Y.Next=4;
        const auto H=Y.Put(Hip,{-600,-600,Head},{0,0,300});
        assert(H.Turn==0 && H.Z==Slab+Storey && Y.Count()[EaveHip]==1);
        Yard D;
        for (int I=0;I<4;++I) D.All.push_back({D.Next++,Floor,0,4*I,0,Slab,0});
        D.All.push_back({D.Next++,Wall,0,-2,0,Slab,2});
        D.All.push_back({D.Next++,Wall,0,14,0,Slab,0});
        for (int I=0;I<4;++I) D.All.push_back({D.Next++,Wall,0,4*I,-2,Slab,3});
        D.Put(Roof,{-700,0,Head},{0,0,300});
        const auto Climb=D.Put(Roof,{-700,0,Head+250},{200,0,480});
        assert(Climb.X==4 && Climb.Z==Slab+Storey+Rise && Climb.Turn==0);
        D.Put(Roof,{1300,0,Head},{600,0,300});
        const auto Far=D.Put(Roof,{1300,0,Head+250},{400,0,480});
        assert(Far.X==8 && Far.Z==Climb.Z && Far.Turn==2);
        auto N=D.Count();
        assert(N[Eave]==2 && N[Ridge]==1 && N[Gable]==4 && N[Fill]==2);
        std::puts("PASS pointed towers and roofs that climb over a deep hall");
    }
    {
        // R turns a lone fence, flips a wall and swaps the hinge of a door.
        Yard Y;
        Piece A,B;
        assert(Y.Aim(Fence,{0,-500,Head},{0,0,0},A) && Y.Aim(Fence,{0,-500,Head},{0,0,0},B,1));
        assert((A.Turn^B.Turn)&1);
        Y.Put(Floor,{0,-500,Head},{0,0,0});
        assert(Y.Aim(Wall,{0,-500,Head},{0,-90,18},A) && Y.Aim(Wall,{0,-500,Head},{0,-90,18},B,1));
        assert(A.X==B.X && A.Y==B.Y && B.Turn==((A.Turn+2)&3));
        // Nothing hangs in the air by itself.
        Piece Bad{0,Wall,0,-2,0,Slab+9,2};
        assert(!Held(Bad,Y.All,[](double,double){ return 0.; }));
        Bad.Z=Slab;
        assert(Held(Bad,Y.All,[](double,double){ return 0.; }));
        Bad.X=-1;
        assert(!Held(Bad,Y.All,[](double,double){ return 0.; }));
        for (int K=0;K<Shapes;++K) for (int T=0;T<4;++T)
        {
            int Boxes=0;
            Piece P{1,K,0,0,0,0,T,Opens(K)};
            Solids(P,[&](const Box& V){ ++Boxes; assert(V.Size.X>0 && V.Size.Y>0 && V.Size.Z>0); });
            assert(Boxes);
        }
        std::puts("PASS turning, refused places and a solid shape for every kind of piece");
    }
}
