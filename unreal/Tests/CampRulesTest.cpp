#include "../Source/Village/CampRules.h"
#include <cassert>
#include <initializer_list>
#include <cstdio>
#include <cwchar>

int main()
{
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
    assert(SprintCm>WalkCm && JumpCm*JumpCm/(2*GravityCm)>100);
}
