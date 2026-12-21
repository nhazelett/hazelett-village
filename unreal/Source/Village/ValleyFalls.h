#pragma once
#include "ValleyPaths.h"

// Free sheets of spray above the actual stepped water surface. Use the
// survey for both ends. A thin ribbon leaves the top tangentially, then
// gravity accelerates it into a small area at the foot of that same drop.
namespace Vale
{
inline XY UpGorge(int C){return C==0?XY{1,0}:C==3?XY{0,1}:XY{0,-1};}

inline bool Scoured(XY P)
{
    if(P.Box()<783.)return false;
    for(int C=0;C<4;++C)
    {
        const auto& S=Springs[C];
        const double U=P.Dot(UpGorge(C));
        if(U<S.Foot-5. || U>S.End+1.)continue;
        if(std::abs((P-SourcePoint(C,U)).Dot(UpGorge(C).Turn()))<(C?8.9:13.8))return true;
    }
    return false;
}

struct Cataract
{
    int Branch;
    double Base,Rise;
    XY Upstream;
    int Strips;
    Cataract(int C,bool Upper):Branch(C),Base(Upper?Springs[C].Top:Springs[C].Foot),
        Rise(Upper?Springs[C].Second:Springs[C].Drop),Upstream(UpGorge(C)),Strips(C?10:17){}
    struct Stream
    {
        XY From,To;
        double Lip,Pool,Spread,Side,Run,Seed;
        XY Point(double T) const
        {
            const double Fade=4.*T*(1.-T);
            const double Warp=Fade*(.068*std::sin(Seed+T*4.)+.021*std::sin(Seed*14.+T*18.));
            return From+(To-From)*T+(To-From).Turn()*(Warp/Run);
        }
        double Height(double T) const
        {
            return Blend(Lip,Pool,T*(.086+.914*T));
        }
        double Seconds() const{return std::sqrt(1.828*(Lip-Pool)/9.81);}
        double Half(double T) const
        {
            const double Opening=Smooth(0.,.088,T)*Smooth(1.,.826,T);
            return Spread*(.215+.785*Opening)*(.966+.126*std::sin(Seed+T*14.))*(1.-.32*T);
        }
    };
    Stream Strand(int K) const
    {
        const double Seed=Hash(int(Base)+Branch*711,133+K)*32.11;
        const double Span=(K+.5+.162*std::sin(Seed*2.))/Strips*2.-1.;
        const double Start=Base+8.08+.53*(1.+std::sin(Seed));
        const double End=Base-.52-.41*(1.+std::cos(Seed))-.111*Rise;
        const auto A=SourcePoint(Branch,Start),B=SourcePoint(Branch,End);
        const double Side=Span*(Branch?3.73:6.83);
        const auto From=A+Upstream.Turn()*Side;
        const auto To=B+Upstream.Turn()*(Side*1.12+.2*std::sin(Seed*5.));
        const auto& Atlas=Land();
        const double H=Atlas.Sample(From,&Vertex::WaterZ);
        const double L=Atlas.Sample(To,&Vertex::WaterZ);
        return {From,To,H-.042,L-.126,.33+.144*std::sin(Seed*1.57),Side,(To-From).Len(),Seed};
    }
};
}
