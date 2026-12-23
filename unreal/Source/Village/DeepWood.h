#pragma once
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <vector>

// One trip through the deep wood, drawn from a seed. The host and every guest
// draw the same map, so only the seed travels. Centimetres, local to the
// Whisperwood. No engine types: Tests/CampRulesTest.cpp walks these maps too.
namespace DeepWood
{
    constexpr double MidY=18000., HalfX=12400., HalfY=7000.;
    constexpr double Lane=160., Hedge=30., First=-8900., Stride=2540.;
    constexpr int Stops=8, Crowd=24;
    // Tobin can raise a sword or a vest this far. The wood goes deeper.
    constexpr int TopGear=25, TopLevel=150;
    // Where the old path runs out, and where that marker sets you down.
    constexpr double GateX=5310., GateY=-1190., Touch=230.;

    enum Being : unsigned char { Thornling, Stump, Mossback, Wisp };
    enum Stop : unsigned char { Entry, Briars, Lights, Tusks, Fire, Tangle, Herd, Hollow };

    struct Spot { double X=0,Y=0; };
    inline double Far(Spot A,Spot B) { return std::hypot(A.X-B.X,A.Y-B.Y); }
    struct Glade { Spot At; double Radius=0; Stop Kind=Entry; };
    struct Pocket { Spot At; double Radius=330.; int From=0; };
    struct Foe { Being Kind=Thornling; int Stop=0; Spot At; bool Hidden=false; };
    struct Rock { Spot At; double Size=1.; };
    struct Wall { Spot At; double Yaw=0; };

    struct Draw
    {
        std::uint32_t S;
        std::uint32_t Next()
        {
            S+=0x9E3779B9u;
            std::uint32_t Z=S;
            Z=(Z^(Z>>16))*0x21F0AAADu;
            Z=(Z^(Z>>15))*0x735A2D97u;
            return Z^(Z>>15);
        }
        double Between(double A,double B) { return A+(B-A)*(Next()/4294967296.); }
        int Below(int N) { return int(Next()%std::uint32_t(N)); }
    };

    // Past the best gear, everything in the wood grows 3.5% a level.
    inline double Steep(int Level) { return std::pow(1.035,std::clamp(Level,TopGear,TopLevel)-TopGear); }
    inline double Health(int Level) { return (1.+.12*(std::clamp(Level,1,TopGear)-1))*Steep(Level); }
    // A sword gains a little more with each level than the wood does, so a
    // reforged blade always feels better than the one it was.
    inline double Edge(int Extra) { return 1.+.15*std::clamp(Extra,0,TopGear-1); }
    // What it takes to bring a sword from this level to the next. One won trip
    // at the same level pays for it. Every fifth level also wants a tusk.
    struct Price { int Heartwood,Thorns,Glow,Tusk; };
    constexpr Price Reforge(int Level)
    {
        return {2+Level/4,6+(Level/3<3?Level/3:3),4,(Level+1)%5?0:1};
    }
    inline double Harm(int Level) { return (1.+.06*(std::clamp(Level,1,TopGear)-1))*Steep(Level); }
    // A trail vest answers that. At the same level as the trip, a blow lands
    // as hard as it did on the very first one. It never makes health higher.
    struct Lining { int Hide,Fiber; };
    constexpr Lining Vest{2,3};
    inline double Guarded(int Extra) { return Harm(std::clamp(Extra+1,1,TopGear)); }
    inline bool Inside(double X,double Y) { return std::abs(X)<HalfX && std::abs(Y-MidY)<HalfY; }

    struct Map
    {
        std::vector<Glade> Glades;
        std::vector<Pocket> Pockets;
        std::vector<Foe> Foes;
        std::vector<Rock> Rocks;
        std::vector<Wall> Walls;

        // The trail always runs one way in X, so one height gives one point.
        double Path(double X) const
        {
            if (X<=Glades.front().At.X) return Glades.front().At.Y;
            for (std::size_t I=1;I<Glades.size();++I)
                if (X<Glades[I].At.X)
                {
                    const auto &A=Glades[I-1].At,&B=Glades[I].At;
                    const double U=(X-A.X)/(B.X-A.X);
                    return A.Y+(B.Y-A.Y)*U*U*(3.-2.*U);
                }
            return Glades.back().At.Y;
        }
        double Slope(double X) const { return (Path(X+5.)-Path(X-5.))/10.; }

        // Negative on open ground. How far into the trees otherwise.
        double Trail(Spot P) const
        {
            const double X=std::clamp(P.X,Glades.front().At.X,Glades.back().At.X);
            const double M=Slope(X);
            return std::hypot(P.X-X,(P.Y-Path(X))/std::sqrt(1.+M*M))-Lane;
        }
        double Spur(const Pocket& K,Spot P) const
        {
            const auto& A=Glades[std::size_t(K.From)].At;
            const double Y=std::clamp(P.Y,std::min(A.Y,K.At.Y),std::max(A.Y,K.At.Y));
            return std::hypot(P.X-A.X,P.Y-Y)-Lane*.75;
        }
        double Margin(Spot P) const
        {
            double Best=Trail(P);
            for (const auto& G:Glades) Best=std::min(Best,Far(P,G.At)-G.Radius);
            for (const auto& K:Pockets) Best=std::min({Best,Far(P,K.At)-K.Radius,Spur(K,P)});
            return Best;
        }
        // Where the brambles close the trail out of a clearing.
        Wall Briar(int Stop) const
        {
            const auto& G=Glades[std::size_t(Stop)];
            Wall W;
            W.At.X=G.At.X+G.Radius+70.;
            W.At.Y=Path(W.At.X);
            W.Yaw=std::atan(Slope(W.At.X));
            return W;
        }
    };

    // Entry, campfire and side pockets never hold a fight.
    inline bool Fight(Stop Kind) { return Kind!=Entry && Kind!=Fire; }

    inline Map Make(std::uint32_t Seed,int Level)
    {
        Map M;
        Draw R{Seed};
        Stop Order[Stops]={Entry,Briars,Lights,Tusks,Fire,Tangle,Herd,Hollow};
        for (int I=3;I>1;--I) std::swap(Order[I],Order[1+R.Below(I)]);
        if (R.Below(2)) std::swap(Order[5],Order[6]);

        double Y=R.Between(-900.,900.);
        for (int I=0;I<Stops;++I)
        {
            Glade G;
            G.Kind=Order[I];
            G.At={First+Stride*I+(I?R.Between(-130.,130.):0.),MidY+Y};
            G.Radius=G.Kind==Entry?430.:G.Kind==Fire?500.:G.Kind==Hollow?860.:R.Between(610.,730.);
            M.Glades.push_back(G);
            // Swing across the valley often enough to hide the next clearing.
            double Turn=R.Between(900.,2300.)*(R.Below(2)?1.:-1.);
            if (std::abs(Y+Turn)>2600.) Turn=-Turn;
            Y+=Turn;
        }

        // Two dead ends, one before the campfire and one after it.
        for (int Half=0;Half<2;++Half)
        {
            Pocket K;
            K.From=Half?5+R.Below(2):1+R.Below(3);
            const auto& G=M.Glades[std::size_t(K.From)];
            const double Lean=M.Glades[std::size_t(K.From-1)].At.Y+M.Glades[std::size_t(K.From+1)].At.Y-2.*G.At.Y;
            K.At={G.At.X,G.At.Y+(Lean>0?-1.:1.)*(G.Radius+R.Between(820.,1080.))};
            M.Pockets.push_back(K);
        }

        for (int I=0;I<Stops;++I)
        {
            const auto G=M.Glades[std::size_t(I)];
            if (!Fight(G.Kind)) continue;
            // Cover stands to the sides, clear of both ends of the trail.
            const int Stones=G.Kind==Hollow?4:2+R.Below(2);
            for (int N=0;N<Stones;++N)
            {
                const double Side=N%2?-1.:1.;
                const double A=Side*(N<2?R.Between(.75,1.25):R.Between(1.85,2.4));
                const double D=G.Radius*R.Between(.66,.74);
                M.Rocks.push_back({{G.At.X+std::cos(A)*D,G.At.Y+std::sin(A)*D},R.Between(.8,1.2)});
            }
            std::vector<Being> Cast;
            auto Add=[&](Being Kind,int Count) { for (int N=0;N<Count;++N) Cast.push_back(Kind); };
            switch (G.Kind)
            {
            case Briars: Add(Thornling,3+(Level>=3)+(Level>=6)); break;
            case Lights: Add(Wisp,3+(Level>=4)); break;
            case Tusks: Add(Mossback,1+(Level>=5)); break;
            case Tangle: Add(Thornling,2+(Level>=4)); Add(Wisp,2); break;
            case Herd: Add(Mossback,1); Add(Thornling,2); Add(Wisp,Level>=5); break;
            default: Add(Stump,1); break;
            }
            const double Start=R.Between(0.,6.28);
            for (std::size_t N=0;N<Cast.size();++N)
            {
                const double A=Start+6.2831853*double(N)/double(Cast.size());
                const double D=Cast.size()>1?G.Radius*.33:0.;
                M.Foes.push_back({Cast[N],I,{G.At.X+std::cos(A)*D,G.At.Y+std::sin(A)*D},false});
            }
            // The Old Stump keeps two Thornlings back until it is half beaten.
            if (G.Kind==Hollow)
                for (double Side:{-1.,1.})
                    M.Foes.push_back({Thornling,I,{G.At.X+120.,G.At.Y+Side*G.Radius*.38},true});
        }

        // A hedge along everything open. Drop the posts that would stand on
        // another piece of open ground.
        auto Plant=[&](Spot P,double Yaw) { if (M.Margin(P)>Hedge-12.) M.Walls.push_back({P,Yaw}); };
        const double End=M.Glades.back().At.X;
        for (double X=First;X<End;)
        {
            const double Lean=M.Slope(X),Long=std::sqrt(1.+Lean*Lean);
            for (double Side:{-1.,1.})
                Plant({X-Side*(Lane+Hedge)*Lean/Long,M.Path(X)+Side*(Lane+Hedge)/Long},std::atan(Lean));
            X+=80./Long;
        }
        auto Ring=[&](Spot At,double Radius)
        {
            const int Count=int(std::ceil(6.2831853*(Radius+Hedge)/80.));
            for (int N=0;N<Count;++N)
            {
                const double A=6.2831853*N/Count;
                Plant({At.X+std::cos(A)*(Radius+Hedge),At.Y+std::sin(A)*(Radius+Hedge)},A+1.5707963);
            }
        };
        for (const auto& G:M.Glades) Ring(G.At,G.Radius);
        for (const auto& K:M.Pockets)
        {
            Ring(K.At,K.Radius);
            const auto& A=M.Glades[std::size_t(K.From)].At;
            const int Count=int(std::abs(K.At.Y-A.Y)/80.);
            for (int N=0;N<=Count;++N)
                for (double Side:{-1.,1.})
                    Plant({A.X+Side*(Lane*.75+Hedge),A.Y+(K.At.Y-A.Y)*N/Count},1.5707963);
        }
        return M;
    }
}
