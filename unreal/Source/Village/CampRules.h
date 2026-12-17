#pragma once

#include <cmath>

// Shared with the headless native tests. Save positions are in Godot metres.
namespace CampRules
{
    constexpr int Capacity = 8;
    constexpr double RadiusCm = 425.;
    constexpr double WalkCm = 380.;
    constexpr double SprintCm = 660.;
    constexpr double JumpCm = 570.;
    constexpr double GravityCm = 1600.;
    constexpr const wchar_t* Colors[Capacity] = {
        L"#cf674d", L"#5598cc", L"#80ae71", L"#dfb95a", L"#be81da", L"#58cec1", L"#f1dfbd", L"#eb82ab"
    };
    struct Point { double X, Y, Z; };
    constexpr Point ToEngine(Point P) { return {-100*P.Z, 100*P.X, 100*P.Y}; }
    constexpr Point ToSave(Point P) { return {P.Y/100, P.Z/100, -P.X/100}; }
    constexpr double SpawnAngle(int Slot) { return 24. + (Slot-1)*360./Capacity; }
    constexpr bool ValidSlot(int Slot) { return Slot >= 1 && Slot <= Capacity; }

    // The first sample establishes presence. A return requires a previous departure.
    struct Roster
    {
        unsigned Present = 0;
        unsigned History = 0;
        static constexpr unsigned Bit(int Slot) { return ValidSlot(Slot) ? 1u << (Slot-1) : 0u; }
        struct Changes { unsigned Left, Returned; };
        Changes Sample(unsigned Now)
        {
            const Changes Result{Present & ~Now, (Now & ~Present) & History};
            Present = Now;
            History |= Now;
            return Result;
        }
    };

    template <class Occupied>
    int Allocate(int Requested, Occupied Taken)
    {
        if (Requested != 0)
            return ValidSlot(Requested) && !Taken(Requested) ? Requested : 0;
        for (int Slot=1; Slot<=Capacity; ++Slot)
            if (!Taken(Slot)) return Slot;
        return 0;
    }
}
