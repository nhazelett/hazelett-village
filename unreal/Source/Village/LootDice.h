#pragma once
#include "DeepWood.h"

// Rolls for what a creature leaves behind. The same trip, creature, player and
// item always give the same roll, so a report can be played back.
// No engine types: Tests/CampRulesTest.cpp rolls these too.
namespace LootDice
{
    template<class C>
    std::uint32_t Name(const C* Id)
    {
        std::uint32_t H=2166136261u;
        for (;*Id;++Id) H=(H^std::uint32_t(*Id))*16777619u;
        return H;
    }
    // From 0 up to, but never quite, 1.
    inline double Roll(int Seed,int Creature,int Seat,std::uint32_t Item)
    {
        DeepWood::Draw D{std::uint32_t(Seed)};
        D.S=D.Next()^(std::uint32_t(Creature)*0x9E3779B1u);
        D.S=D.Next()^(std::uint32_t(Seat)*0x85EBCA77u);
        D.S=D.Next()^Item;
        return D.Next()/4294967296.;
    }
    // Misses counts the tries since this player last had one. The promise is
    // kept on try number SureBy, whatever the roll says.
    inline bool Lands(double Roll,double Chance,int Misses,int SureBy)
    {
        return Roll<Chance || Misses+1>=SureBy;
    }
}
