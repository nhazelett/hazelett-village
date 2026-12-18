#pragma once
#include <algorithm>
#include <cmath>

namespace CampDog
{
    enum Pose { Idle, Walk, Nose, Wag, Sit, Rub, Scratch, Leap, Count };
    struct Place
    {
        double X,Y,Facing,Hold;
        Pose Rest;
    };
    constexpr Place Stops[]={
        {-245,133,165,12,Wag}, {-343,-94,82,7,Nose}, {-213,-331,126,9,Sit},
        {90,-315,36,6,Idle}, {97,-181,175,9,Wag}, {-132,-162,83,8,Nose},
        {-214,-36,180,8,Sit}};
    constexpr int Total=sizeof(Stops)/sizeof(Stops[0]);
    constexpr double Stride=70.5, Speed=113., Turn=.54, PetLength=6.6, EaseTime=.23;
    constexpr double Ease(double X)
    {
        const double T=std::clamp(X,0.,1.);
        return T*T*(3.-2.*T);
    }
    inline double Angle(double From,double To,double Weight)
    {
        return From+std::remainder(To-From,360.)*Weight;
    }
    struct Frame
    {
        double X,Y,Facing,Time;
        Pose Action;
    };
    inline double Travel(int I)
    {
        const Place A=Stops[I],B=Stops[(I+1)%Total];
        return std::hypot(B.X-A.X,B.Y-A.Y)/Speed+EaseTime;
    }
    inline double Period()
    {
        static const double Loop=[]()
        {
            double Sum=0;
            for (int I=0; I<Total; ++I) Sum+=Stops[I].Hold+Travel(I)+2*Turn;
            return Sum;
        }();
        return Loop;
    }
    inline Frame Route(double Seconds)
    {
        double T=std::fmod(std::max(0.,Seconds),Period());
        for (int I=0; I<Total; ++I)
        {
            const auto& A=Stops[I];
            const auto& B=Stops[(I+1)%Total];
            const double D=Travel(I);
            if (T<A.Hold) return {A.X,A.Y,A.Facing,T,A.Rest};
            T-=A.Hold;
            const double Direction=std::atan2(B.Y-A.Y,B.X-A.X)*57.29577951308232;
            if (T<Turn) return {A.X,A.Y,Angle(A.Facing,Direction,Ease(T/Turn)),T,Idle};
            T-=Turn;
            if (T<D)
            {
                // Integrate the acceleration ramps before taking the paw phase.
                const double Elapsed=T<EaseTime ? T*T/(2.*EaseTime) :
                    T>D-EaseTime ? D-EaseTime-(D-T)*(D-T)/(2.*EaseTime) : T-.5*EaseTime;
                const double Mix=Elapsed/(D-EaseTime);
                return {A.X+Mix*(B.X-A.X),A.Y+Mix*(B.Y-A.Y),Direction,Elapsed*Speed/Stride,Walk};
            }
            T-=D;
            if (T<Turn) return {B.X,B.Y,Angle(Direction,B.Facing,Ease(T/Turn)),T,Idle};
            T-=Turn;
        }
        return {Stops[0].X,Stops[0].Y,Stops[0].Facing,0,Stops[0].Rest};
    }
    inline bool InReach(const Frame& Dog,double X,double Y,double Height)
    {
        return std::abs(Height-92.)<46 && std::hypot(X-Dog.X,Y-Dog.Y)<=166.;
    }
    inline Frame Pet(Frame At,double Time,double Facing,bool Sitting)
    {
        const double Weight=Ease(Time/.46)*Ease((PetLength-Time)/.59);
        At.Facing=Angle(At.Facing,Facing,Weight);
        At.Action=Sitting ? Scratch : Rub;
        At.Time=Time;
        return At;
    }
}
