#pragma once
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <unordered_map>
#include <vector>

// Where the pieces of a player's building may go, and how they meet. Plain
// C++, so the rules can be tested without the game. Everything sits on one
// two-metre lattice. X and Y count half metres and Z counts five centimetres.
namespace Build
{
enum Shape : int { Floor,Wall,Low,Window,Doorway,Arch,Door,Gate,Fence,Pillar,Stairs,Roof,Hip,Dip,Lantern,Shapes };
constexpr const char* Names[Shapes]={"floor","wall","low","window","doorway","arch","door","gate","fence",
    "pillar","stairs","roof","hip","dip","lantern"};
constexpr double Side=50., Step=5.;
constexpr int Storey=48, Rise=30, Slab=4, Span=1820;

struct Spot
{
    double X=0,Y=0,Z=0;
    constexpr Spot operator+(Spot B) const { return {X+B.X,Y+B.Y,Z+B.Z}; }
    constexpr Spot operator-(Spot B) const { return {X-B.X,Y-B.Y,Z-B.Z}; }
    constexpr Spot operator*(double S) const { return {X*S,Y*S,Z*S}; }
    constexpr double Dot(Spot B) const { return X*B.X+Y*B.Y+Z*B.Z; }
    double Length() const { return std::sqrt(Dot(*this)); }
};
struct Way { int X=0,Y=0; };
constexpr Way Dir(int Turn)
{
    switch (Turn&3) { case 0: return {1,0}; case 1: return {0,1}; case 2: return {-1,0}; default: return {0,-1}; }
}

struct Piece
{
    int Id=0,Kind=Floor,Pattern=0,X=0,Y=0,Z=0,Turn=0;
    bool Open=false;
    constexpr Spot At() const { return {X*Side,Y*Side,Z*Step}; }
    constexpr bool Same(const Piece& B) const
    {
        return Kind==B.Kind && Pattern==B.Pattern && X==B.X && Y==B.Y && Z==B.Z && Turn==B.Turn;
    }
};
constexpr bool Tall(int K) { return K==Wall || K==Window || K==Doorway || K==Arch; }
constexpr bool Edge(int K) { return Tall(K) || K==Low || K==Gate || K==Fence; }
constexpr bool Slope(int K) { return K==Roof || K==Hip || K==Dip; }
constexpr bool Opens(int K) { return K==Door || K==Gate; }
constexpr int Height(int K) { return Tall(K) || K==Pillar || K==Stairs?Storey:K==Lantern?40:K==Low || K==Gate || K==Fence || K==Door?22:0; }
constexpr int Mod(int V) { return ((V%4)+4)%4; }

// Each kind of piece has its own places on the lattice: the middle of a
// square, the middle of one side, or a corner.
constexpr bool OnLattice(const Piece& P)
{
    if (P.X<-Span || P.X>Span || P.Y<-Span || P.Y>Span || P.Turn<0 || P.Turn>3 || P.Kind<0 || P.Kind>=Shapes) return false;
    const int X=Mod(P.X),Y=Mod(P.Y);
    if (P.Kind==Floor || Slope(P.Kind)) return !X && !Y;
    if (P.Kind==Pillar) return X==2 && Y==2;
    if (P.Kind==Lantern) return true;
    return P.Turn%2?(!X && Y==2):(X==2 && !Y);
}
inline std::array<Way,2> Ends(const Piece& P)
{
    const auto D=Dir(P.Turn+1);
    return {Way{P.X+2*D.X,P.Y+2*D.Y},Way{P.X-2*D.X,P.Y-2*D.Y}};
}
// The two squares under a flight of stairs, low one first.
inline std::array<Way,2> Under(const Piece& P)
{
    const auto D=Dir(P.Turn);
    return {Way{P.X-2*D.X,P.Y-2*D.Y},Way{P.X+2*D.X,P.Y+2*D.Y}};
}
constexpr bool Beside(const Piece& Cell,const Piece& Line)
{
    const auto D=Dir(Line.Turn);
    const int X=Line.X-Cell.X,Y=Line.Y-Cell.Y;
    return (X==2*D.X && Y==2*D.Y) || (X==-2*D.X && Y==-2*D.Y);
}
constexpr bool Corner(const Piece& Cell,const Piece& Post)
{
    const int X=Post.X-Cell.X,Y=Post.Y-Cell.Y;
    return (X==2 || X==-2) && (Y==2 || Y==-2);
}
constexpr bool Next(const Piece& A,const Piece& B)
{
    const int X=A.X<B.X?B.X-A.X:A.X-B.X,Y=A.Y<B.Y?B.Y-A.Y:A.Y-B.Y;
    return X+Y==4 && (!X || !Y);
}

// Every height at which the pieces around Q would hold it.
inline void Levels(const Piece& Q,const std::vector<Piece>& Near,std::vector<int>& Out)
{
    Out.clear();
    auto Add=[&](int Z){ if (std::find(Out.begin(),Out.end(),Z)==Out.end()) Out.push_back(Z); };
    for (const auto& P:Near)
    {
        const bool Here=P.X==Q.X && P.Y==Q.Y;
        if (Edge(Q.Kind))
        {
            if (P.Kind==Floor && Beside(P,Q)) Add(P.Z);
            if (Tall(P.Kind) && Here && (P.Turn^Q.Turn)%2==0) Add(P.Z+Storey);
            if (Edge(P.Kind) || P.Kind==Pillar)
                for (const auto& A:Ends(Q))
                {
                    if (P.Kind==Pillar) { if (A.X==P.X && A.Y==P.Y) Add(P.Z); }
                    else if (!Here) for (const auto& B:Ends(P)) if (A.X==B.X && A.Y==B.Y) Add(P.Z);
                }
        }
        else if (Q.Kind==Floor)
        {
            if (P.Kind==Floor && Next(P,Q)) Add(P.Z);
            if (Edge(P.Kind) && Beside(Q,P)) { Add(P.Z); if (Tall(P.Kind)) Add(P.Z+Storey); }
            if (P.Kind==Pillar && Corner(Q,P)) { Add(P.Z); Add(P.Z+Storey); }
            if (P.Kind==Stairs)
            {
                const auto D=Dir(P.Turn);
                if (Q.X==P.X+6*D.X && Q.Y==P.Y+6*D.Y) Add(P.Z+Storey);
                if (Q.X==P.X-6*D.X && Q.Y==P.Y-6*D.Y) Add(P.Z);
            }
            if (Slope(P.Kind) && Here) Add(P.Z);
        }
        else if (Slope(Q.Kind))
        {
            if (Tall(P.Kind) && Beside(Q,P)) Add(P.Z+Storey);
            if (P.Kind==Pillar && Corner(Q,P)) Add(P.Z+Storey);
            if (P.Kind==Floor && Here) Add(P.Z);
            if (Slope(P.Kind) && Next(P,Q))
            {
                Add(P.Z);
                for (int T=0;T<(P.Kind==Roof?1:2);++T)
                {
                    const auto D=Dir(P.Turn+T);
                    if (Q.X==P.X+4*D.X && Q.Y==P.Y+4*D.Y) Add(P.Z+Rise);
                    if (Q.X==P.X-4*D.X && Q.Y==P.Y-4*D.Y) Add(P.Z-Rise);
                }
            }
        }
        else if (Q.Kind==Stairs)
        {
            if (P.Kind!=Floor) continue;
            for (const auto& C:Under(Q)) if (P.X==C.X && P.Y==C.Y) Add(P.Z);
            const auto D=Dir(Q.Turn);
            if (P.X==Q.X-6*D.X && P.Y==Q.Y-6*D.Y) Add(P.Z);
            if (P.X==Q.X+6*D.X && P.Y==Q.Y+6*D.Y) Add(P.Z-Storey);
        }
        else if (Q.Kind==Pillar)
        {
            if (P.Kind==Floor && Corner(P,Q)) Add(P.Z);
            if (P.Kind==Pillar && Here) Add(P.Z+Storey);
            if (Edge(P.Kind)) for (const auto& B:Ends(P)) if (B.X==Q.X && B.Y==Q.Y) Add(P.Z);
        }
        else if (Q.Kind==Lantern)
        {
            if (P.Kind==Floor && std::abs(P.X-Q.X)<=2 && std::abs(P.Y-Q.Y)<=2) Add(P.Z);
        }
        else if (Q.Kind==Door && P.Kind==Doorway && Here && (P.Turn^Q.Turn)%2==0) Add(P.Z);
    }
}

enum Clash : int { Clear,Taken,HasDoor,Headroom,Attic };
inline Clash Conflict(const Piece& Q,const std::vector<Piece>& Near)
{
    auto Pair=[](const Piece& A,const Piece& B)->Clash
    {
        // A is never a later kind than B, so each meeting is written once.
        const bool Here=A.X==B.X && A.Y==B.Y;
        const int Up=B.Z-A.Z,Gap=Up<0?-Up:Up;
        auto Overlap=[&]{ return Up>=0?Up<Height(A.Kind):-Up<Height(B.Kind); };
        if (Edge(A.Kind) && Edge(B.Kind)) return Here && Overlap()?Taken:Clear;
        if (A.Kind==Floor && B.Kind==Floor) return Here && Gap<24?Taken:Clear;
        if (Slope(A.Kind) && Slope(B.Kind)) return Here && Gap<24?Taken:Clear;
        if (A.Kind==Floor && Slope(B.Kind)) return Here && Up<0 && Up>-33?Attic:Clear;
        if (B.Kind==Stairs)
        {
            const auto U=Under(B);
            if (A.Kind==Floor)
            {
                for (const auto& C:U) if (A.X==C.X && A.Y==C.Y && -Up>3 && -Up<84) return Headroom;
                return Clear;
            }
            if (Edge(A.Kind)) return Here && Overlap()?Taken:Clear;
            if (A.Kind==Stairs)
                for (const auto& C:U) for (const auto& D:Under(A))
                    if (C.X==D.X && C.Y==D.Y && Gap<40) return Taken;
            return Clear;
        }
        if (A.Kind==Door && B.Kind==Door) return Here && Gap<24?HasDoor:Clear;
        if (A.Kind==Pillar && B.Kind==Pillar) return Here && Gap<Storey?Taken:Clear;
        if (B.Kind==Lantern)
        {
            if (A.Kind==Lantern || A.Kind==Pillar) return Here && Overlap()?Taken:Clear;
            if (Edge(A.Kind) && Overlap())
            {
                const auto D=Dir(A.Turn);
                const int X=B.X-A.X,Y=B.Y-A.Y;
                if (!(X*D.X+Y*D.Y) && std::abs(X)+std::abs(Y)<=2) return Taken;
            }
        }
        return Clear;
    };
    for (const auto& P:Near)
    {
        if (P.Id && P.Id==Q.Id) continue;
        if (const auto C=P.Kind<=Q.Kind?Pair(P,Q):Pair(Q,P)) return C;
    }
    return Clear;
}

// The ground under a piece in centimetres.
struct Earth { double Low=0,High=0; };
template<class F> Earth Beneath(const Piece& P,F&& Ground)
{
    Earth E{1e9,-1e9};
    auto Look=[&](double X,double Y)
    {
        const double Z=Ground(X,Y);
        E.Low=std::min(E.Low,Z);
        E.High=std::max(E.High,Z);
    };
    const auto O=P.At();
    const auto N=Dir(P.Turn),A=Dir(P.Turn+1);
    if (P.Kind==Floor || Slope(P.Kind)) { for (int I=-1;I<=1;++I) for (int J=-1;J<=1;++J) Look(O.X+100*I,O.Y+100*J); }
    else if (P.Kind==Stairs) { for (int I=-1;I<=1;++I) Look(O.X-190*N.X+90*I*A.X,O.Y-190*N.Y+90*I*A.Y); }
    else if (P.Kind==Pillar || P.Kind==Lantern) Look(O.X,O.Y);
    else for (int I=-1;I<=1;++I) Look(O.X+100*I*A.X,O.Y+100*I*A.Y);
    return E;
}
// A first floor clears the highest ground under it. Anything else settles
// into the lowest, so a fence never floats over a dip.
constexpr double Skirt=18.;
inline int Settle(const Piece& Q,Earth E)
{
    return Q.Kind==Floor?int(std::ceil((E.High+Skirt)/Step-.02)):int(std::floor(E.Low/Step+.02));
}
constexpr bool OnGround(int K) { return !Slope(K) && K!=Door; }

// All the heights Q may take here. The ground gives way to a neighbour that
// is nearly level with it, so floors join instead of missing by a hand.
template<class F> void Heights(const Piece& Q,const std::vector<Piece>& Near,F&& Ground,std::vector<int>& Out)
{
    Levels(Q,Near,Out);
    if (!OnGround(Q.Kind)) return;
    const int G=Settle(Q,Beneath(Q,Ground));
    bool Meets=false;
    for (int Z:Out) Meets|=Edge(Q.Kind)?Z-G>=-12 && Z-G<=2:std::abs(Z-G)<=12;
    if (Edge(Q.Kind)) for (const auto& P:Near) Meets|=P.Kind==Floor && Beside(P,Q) && std::abs(P.Z-G)<=12;
    if (!Meets) Out.push_back(G);
}

struct Look
{
    Spot Eye,Hit;
    // The player's own quarter turns, added to what the game would pick.
    int Turn=0;
    // Nothing but sky behind the place the player is looking at.
    bool Sky=false;
    int Facing() const
    {
        const auto D=Hit-Eye;
        return std::abs(D.X)>=std::abs(D.Y)?(D.X>=0?0:2):(D.Y>=0?1:3);
    }
};

// The way a piece would naturally face: walls look out from the floor behind
// them, roofs drain over the wall that holds them, stairs climb away.
inline int Natural(const Piece& Q,const std::vector<Piece>& Near,int Facing)
{
    if (Q.Kind==Floor || Q.Kind==Pillar) return 0;
    if (Edge(Q.Kind))
    {
        const auto D=Dir(Q.Turn);
        int Lean=0;
        for (const auto& P:Near)
        {
            if (P.Kind==Floor && P.Z==Q.Z && Beside(P,Q)) Lean+=(Q.X-P.X)*D.X+(Q.Y-P.Y)*D.Y;
            if (Edge(P.Kind) && P.X==Q.X && P.Y==Q.Y && P.Z+Storey==Q.Z) return P.Turn;
        }
        if (Lean) return Lean>0?Q.Turn:(Q.Turn+2)%4;
        const auto V=Dir(Facing);
        return V.X*D.X+V.Y*D.Y>0?(Q.Turn+2)%4:Q.Turn;
    }
    if (Q.Kind==Roof || Q.Kind==Hip || Q.Kind==Dip)
    {
        if (Q.Kind==Roof) for (int Pass=0;Pass<2;++Pass) for (const auto& P:Near)
        {
            if (P.Kind!=Roof || !Next(P,Q)) continue;
            const auto D=Dir(P.Turn);
            const int Along=(Q.X-P.X)*D.X+(Q.Y-P.Y)*D.Y;
            if (!Pass && (!Along?P.Z==Q.Z:Q.Z-P.Z==(Along>0?Rise:-Rise))) return P.Turn;
            if (Pass && Along>0 && P.Z==Q.Z) return (P.Turn+2)%4;
        }
        int Best=Facing,Most=-1;
        for (int T=0;T<4;++T)
        {
            int Score=0;
            const auto V=Dir(Facing);
            for (int K=0;K<(Q.Kind==Roof?1:2);++K)
            {
                const auto D=Dir(T+K);
                for (const auto& P:Near)
                    if (Tall(P.Kind) && P.Z+Storey==Q.Z && P.X==Q.X-2*D.X && P.Y==Q.Y-2*D.Y) { Score+=4; break; }
                Score+=(D.X*V.X+D.Y*V.Y)+1;
            }
            if (Score>Most) { Most=Score; Best=T; }
        }
        return Best;
    }
    if (Q.Kind==Door) for (const auto& P:Near)
        if (P.Kind==Doorway && P.X==Q.X && P.Y==Q.Y && P.Z==Q.Z) return P.Turn;
    return Facing;
}

// Where on the piece the player is likely to be looking.
inline Spot Handle(const Piece& P)
{
    auto O=P.At();
    if (Slope(P.Kind)) O.Z+=75;
    else if (P.Kind==Door) O.Z+=100;
    else if (P.Kind==Stairs) { const auto D=Dir(P.Turn); O.X-=100*D.X; O.Y-=100*D.Y; O.Z+=30; }
    else if (P.Kind!=Floor) O.Z+=10;
    return O;
}

// Finds the open place nearest to the line the player is looking along.
// Snag is how much a place counts against itself, 0 where it can be built.
template<class F,class G> bool Suggest(int Kind,int Pattern,const Look& L,const std::vector<Piece>& Near,F&& Ground,G&& Snag,Piece& Out)
{
    const int Facing=L.Facing();
    const auto Ray=L.Hit-L.Eye;
    const double Long=std::max(1.,Ray.Length());
    const auto Unit=Ray*(1./Long);
    std::vector<Way> Seen;
    std::vector<int> Rows;
    double Best=1e9;
    bool Found=false;
    auto Indoors=[&](const Piece& Q)
    {
        for (const auto& P:Near) if (P.Kind==Floor && P.X==Q.X && P.Y==Q.Y && P.Z<Q.Z) return true;
        return false;
    };
    auto Divides=[&](const Piece& Q)
    {
        int Rooms=0;
        for (const auto& P:Near) if (P.Kind==Floor && Beside(P,Q) && (P.Z==Q.Z || P.Z+Storey==Q.Z)) Rooms|=P.X<Q.X || P.Y<Q.Y?1:2;
        return Rooms==3;
    };
    // How many sides have a wall within five squares. Three make a room.
    auto Walls=[&](const Piece& Q)
    {
        int Sides=0;
        for (const auto& P:Near)
        {
            if (!Tall(P.Kind) || P.Z!=Q.Z) continue;
            const int X=P.X-Q.X,Y=P.Y-Q.Y;
            if (!Y && std::abs(X)<=22) Sides|=X<0?1:2;
            if (!X && std::abs(Y)<=22) Sides|=Y<0?4:8;
        }
        return (Sides&1)+(Sides>>1&1)+(Sides>>2&1)+(Sides>>3&1);
    };
    // The level of the room the player is looking from, if there is one.
    constexpr int Outside=-1000000;
    int Room=Outside;
    if (Slope(Kind)) for (const auto& P:Near)
    {
        const double Up=L.Eye.Z-P.Z*Step;
        const Piece Here{0,Floor,0,4*int(std::lround(L.Eye.X/200.)),4*int(std::lround(L.Eye.Y/200.)),P.Z,0,false};
        if (Tall(P.Kind) && Up>0. && Up<Storey*Step && P.Z!=Room && Walls(Here)>=3) Room=P.Z;
    }
    // The opening above a staircase is part of the room too.
    auto Floored=[&](const Piece& Q)
    {
        return std::any_of(Near.begin(),Near.end(),[&](const Piece& P)
        {
            return (P.Kind==Floor && P.X==Q.X && P.Y==Q.Y && P.Z==Q.Z) ||
                (P.Kind==Stairs && std::abs(P.X-Q.X)<=2 && std::abs(P.Y-Q.Y)<=2 && P.Z+Storey==Q.Z);
        });
    };
    auto Try=[&](int X,int Y,int Turn)
    {
        Piece Q{0,Kind,Pattern,X,Y,0,Turn&3,false};
        if (!OnLattice(Q)) return;
        Heights(Q,Near,Ground,Rows);
        const int Soil=OnGround(Kind)?Settle(Q,Beneath(Q,Ground)):0;
        for (int Z:Rows)
        {
            Q.Z=Z;
            Q.Turn=Turn&3;
            std::vector<int> Held;
            Levels(Q,Near,Held);
            const bool Joined=std::find(Held.begin(),Held.end(),Z)!=Held.end();
            if (Edge(Kind) && !Joined)
            {
                // Open ground: the player's own turn picks the direction.
                const int Want=(Facing+2+L.Turn)&3;
                if ((Want^Turn)&1) continue;
                Q.Turn=Want;
            }
            else if (Kind==Stairs) { if (((Facing+L.Turn)&3)!=(Turn&3)) continue; }
            else
            {
                const int Own=Natural(Q,Near,Facing);
                Q.Turn=(Own+(Edge(Kind) || Kind==Door?2*(L.Turn&1):L.Turn))&3;
            }
            if (!OnLattice(Q)) continue;
            const auto P=Handle(Q)-L.Eye;
            const double Along=std::clamp(P.Dot(Unit),0.,Long+30.);
            const double Off=(P-Unit*Along).Length();
            if (Off>165.) continue;
            // Against the sky the nearest place wins, not the farthest.
            double Score=Off+(L.Sky?.05*Along:.14*std::abs(Along-Long));
            // Rooms come before balconies: over a floor, a storey or a roof
            // is most likely wanted. Looking farther out still gets the rest.
            if ((Slope(Kind) || (Kind==Floor && Z>=Soil+Storey/2)) && !Indoors(Q)) Score+=95.;
            // Outside walls before dividing ones, and no roof inside a room.
            if (Edge(Kind) && Joined && Divides(Q)) Score+=70.;
            if (Slope(Kind))
            {
                // Nobody roofs the floor of a room, or a place through its wall.
                const int Sides=Walls(Q);
                if (Sides==4 || (Sides==3 && Floored(Q)) || (Room!=Outside && Z<Room+Storey)) continue;
                if (Sides==3) Score+=110.;
            }
            if (!Joined && Z==Soil && !Near.empty()) Score+=12.;
            if (Score>=Best || Conflict(Q,Near)) continue;
            Score+=Snag(Q);
            if (Score>=Best) continue;
            Best=Score;
            Out=Q;
            Found=true;
        }
    };
    for (double T=Long;T>0. && T>Long-1500.;T-=90.)
    {
        const auto P=L.Eye+Unit*T;
        const Way C{4*int(std::lround(P.X/200.)),4*int(std::lround(P.Y/200.))};
        if (std::any_of(Seen.begin(),Seen.end(),[&](Way W){ return W.X==C.X && W.Y==C.Y; })) continue;
        Seen.push_back(C);
        if (Kind==Lantern) { Try(int(std::lround(P.X/Side)),int(std::lround(P.Y/Side)),Facing+L.Turn); continue; }
        for (int I=-1;I<=1;++I) for (int J=-1;J<=1;++J)
        {
            const int X=C.X+4*I,Y=C.Y+4*J;
            if (Kind==Floor || Slope(Kind)) Try(X,Y,0);
            else if (Kind==Pillar) Try(X+2,Y+2,0);
            else if (Kind==Stairs) { Try(X+2,Y,Facing+L.Turn); Try(X,Y+2,Facing+L.Turn); }
            else { Try(X+2,Y,0); Try(X,Y+2,1); }
        }
    }
    return Found;
}

template<class F> bool Suggest(int Kind,int Pattern,const Look& L,const std::vector<Piece>& Near,F&& Ground,Piece& Out)
{
    return Suggest(Kind,Pattern,L,Near,Ground,[](const Piece&){ return 0.; },Out);
}

// The host's answer to a request. A client only ever names a place.
template<class F> bool Held(const Piece& Q,const std::vector<Piece>& Near,F&& Ground)
{
    if (!OnLattice(Q)) return false;
    std::vector<int> Rows;
    Heights(Q,Near,Ground,Rows);
    return std::find(Rows.begin(),Rows.end(),Q.Z)!=Rows.end();
}

// ---- What the game adds by itself: corner posts, gable ends and roof edges.
enum Trim : int { Body,Footing,Post,Gable,Fill,Eave,EaveHip,VergeL,VergeR,VergeLE,VergeRE,Ridge,RidgeL,RidgeR,Trims };
struct Part
{
    int Kind=Body;
    // The piece it belongs to, as an index into the list that was joined.
    int From=0,Turn=0;
    Spot At;
};

struct Plan
{
    static uint64_t Key(int X,int Y,int Z) { return uint64_t(X+4096)<<40 | uint64_t(Y+4096)<<20 | uint64_t(Z+65536); }
    const std::vector<Piece>& All;
    std::unordered_map<uint64_t,int> Slopes,Walls,Floors;
    explicit Plan(const std::vector<Piece>& In):All(In)
    {
        for (int I=0;I<int(All.size());++I)
        {
            const auto& P=All[I];
            if (Slope(P.Kind)) Slopes[Key(P.X,P.Y,P.Z)]=I;
            else if (Tall(P.Kind)) Walls[Key(P.X,P.Y,P.Z)]=I;
            else if (P.Kind==Floor) Floors[Key(P.X,P.Y,P.Z)]=I;
        }
    }
    int Get(const std::unordered_map<uint64_t,int>& M,int X,int Y,int Z) const
    {
        const auto It=M.find(Key(X,Y,Z));
        return It==M.end()?-1:It->second;
    }
};

template<class F> void Join(const std::vector<Piece>& All,F&& Emit)
{
    const Plan M(All);
    auto Put=[&](int Kind,int From,int X,int Y,int Z,int Turn){ Emit(Part{Kind,From,Turn&3,{X*Side,Y*Side,Z*Step}}); };
    struct Meet { int Count=0,First=-1,X=0,Y=0,Z=0,Turn=0; bool Straight=true,Full=false,Pillar=false; };
    std::unordered_map<uint64_t,Meet> Posts;
    for (int I=0;I<int(All.size());++I)
    {
        const auto& P=All[I];
        if (Tall(P.Kind) || P.Kind==Low) for (const auto& E:Ends(P))
        {
            auto& V=Posts[Plan::Key(E.X,E.Y,P.Z)];
            if (V.Count++) V.Straight&=V.Turn%2==P.Turn%2;
            else { V.X=E.X; V.Y=E.Y; V.Z=P.Z; V.Turn=P.Turn; }
            // Full walls choose the post. The oldest wall wins.
            if (Tall(P.Kind) && (!V.Full || P.Id<All[V.First].Id)) { V.Full=true; V.First=I; }
        }
        if (P.Kind==Pillar) Posts[Plan::Key(P.X,P.Y,P.Z)].Pillar=true;
        if (!Slope(P.Kind) || P.Kind==Dip) continue;
        const auto U=Dir(P.Turn),A=Dir(P.Turn+1);
        const bool Drip=M.Get(M.Slopes,P.X-4*U.X,P.Y-4*U.Y,P.Z-Rise)<0 && M.Get(M.Slopes,P.X-4*U.X,P.Y-4*U.Y,P.Z)<0;
        if (P.Kind==Hip)
        {
            if (Drip && M.Get(M.Slopes,P.X-4*A.X,P.Y-4*A.Y,P.Z-Rise)<0) Put(EaveHip,I,P.X,P.Y,P.Z,P.Turn);
            continue;
        }
        if (Drip) Put(Eave,I,P.X,P.Y,P.Z,P.Turn);
        const bool Above=M.Get(M.Slopes,P.X+4*U.X,P.Y+4*U.Y,P.Z+Rise)>=0;
        const int Across=M.Get(M.Slopes,P.X+4*U.X,P.Y+4*U.Y,P.Z);
        const bool Shared=Across>=0 && All[Across].Kind==Roof && All[Across].Turn==((P.Turn+2)&3);
        const bool Cap=!Above && (Across<0 || (Shared && P.Turn<2));
        if (Cap) Put(Ridge,I,P.X+2*U.X,P.Y+2*U.Y,P.Z+Rise,P.Turn);
        for (int S:{1,-1})
        {
            if (M.Get(M.Slopes,P.X+4*S*A.X,P.Y+4*S*A.Y,P.Z)>=0) continue;
            Put(S>0?(Drip?VergeLE:VergeL):(Drip?VergeRE:VergeR),I,P.X,P.Y,P.Z,P.Turn);
            if (Cap) Put(S>0?RidgeL:RidgeR,I,P.X+2*U.X,P.Y+2*U.Y,P.Z+Rise,P.Turn);
            for (int K=0;K<5;++K)
            {
                const int W=M.Get(M.Walls,P.X+2*S*A.X,P.Y+2*S*A.Y,P.Z-Storey-Rise*K);
                if (W<0 || (All[W].Turn^P.Turn)%2==0) continue;
                for (int J=1;J<=K;++J) Put(Fill,W,All[W].X,All[W].Y,P.Z-Rise*J,P.Turn+3);
                Put(Gable,W,All[W].X,All[W].Y,P.Z,P.Turn+3);
                break;
            }
        }
    }
    for (const auto& Row:Posts)
    {
        const auto& V=Row.second;
        if (!V.Full || V.Pillar || (V.Count==2 && V.Straight)) continue;
        Put(Post,V.First,V.X,V.Y,V.Z,0);
    }
}

// Solid boxes in the piece's own space, turned with it.
struct Box { Spot At,Size; double Pitch=0,Yaw=0; };
template<class F> void Solids(const Piece& P,F&& Add)
{
    switch (P.Kind)
    {
    case Floor: Add(Box{{0,0,-9},{200,200,18}}); break;
    case Wall: Add(Box{{0,0,120},{20,200,240}}); break;
    case Low: Add(Box{{0,0,56},{22,200,112}}); break;
    case Window:
        for (double S:{-75.,75.}) Add(Box{{0,S,120},{20,50,240}});
        Add(Box{{0,0,44},{20,100,88}});
        Add(Box{{0,0,214},{20,100,52}});
        // Glass. Arrows, wolves and campers stay on their own side.
        Add(Box{{0,0,138},{6,100,100}});
        break;
    case Doorway:
        for (double S:{-80.,80.}) Add(Box{{0,S,120},{20,40,240}});
        Add(Box{{0,0,227.5},{20,120,25}});
        break;
    case Arch:
        for (double S:{-87.5,87.5}) Add(Box{{0,S,120},{20,25,240}});
        for (double S:{-62.,62.}) Add(Box{{0,S,206},{20,26,68}});
        Add(Box{{0,0,222.5},{20,100,35}});
        break;
    case Door:
        if (P.Open) Add(Box{{-59,-59,105},{118,10,210}});
        else Add(Box{{0,0,105},{10,118,210}});
        break;
    case Gate:
        if (P.Open) Add(Box{{-90,-90,57},{180,12,114}});
        else Add(Box{{0,0,57},{12,180,114}});
        break;
    case Fence: Add(Box{{0,0,56},{18,200,112}}); break;
    case Pillar: Add(Box{{0,0,120},{30,30,240}}); break;
    case Stairs: Add(Box{{0,0,109},{466.48,186,18},30.96376}); break;
    case Roof: Add(Box{{0,0,78},{250,200,14},36.8699}); break;
    case Hip:
        for (int K=0;K<4;++K) Add(Box{{25.*K,25.*K,18.75+37.5*K},{200.-50.*K,200.-50.*K,37.5}});
        break;
    case Dip:
        for (int K=0;K<4;++K)
        {
            Add(Box{{25.*K,0,18.75+37.5*K},{200.-50.*K,200,37.5}});
            if (K) Add(Box{{-100.+25.*K,25.*K,18.75+37.5*K},{50.*K,200.-50.*K,37.5}});
        }
        break;
    case Lantern: Add(Box{{0,0,95},{30,30,190}}); break;
    }
}
// Gable ends are walls too.
template<class F> void Solids(const Part& P,F&& Add)
{
    if (P.Kind==Fill) Add(Box{{0,0,75},{20,200,150}});
    if (P.Kind==Gable) for (int K=0;K<4;++K) Add(Box{{0,25.*K,18.75+37.5*K},{20,200.-50.*K,37.5}});
}
}
