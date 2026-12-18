#pragma once

#include <cmath>

// Shared with the headless native tests. Save positions are in Godot metres.
namespace CampRules
{
    constexpr int Capacity = 8;
    // The mono stems share a 44.1 kHz sample clock. Start with the first
    // full-strength fiddle entrance, including its short pickup.
    constexpr double SongLength = 7488776./44100.;
    constexpr double FirstPhrase = 19.94;
    inline double SavedPhrase(double Seconds)
    {
        return Seconds>=0 && Seconds<SongLength ? Seconds : FirstPhrase;
    }
    inline double Phrase(double ServerSeconds,double Epoch)
    {
        return std::fmod(std::fmax(0.,ServerSeconds-Epoch),SongLength);
    }
    constexpr float StrikeSeconds=.36f;
    constexpr double SwingInterval=.68;
    constexpr double SwingCooldown=.65;
    constexpr double ReachCm=275.;
    constexpr int PineStrength(float Scale)
    {
        const int Hits=static_cast<int>(Scale*3.5f+.5f);
        return Hits<3 ? 3 : Hits>5 ? 5 : Hits;
    }
    constexpr bool InReach(int Damage,double DistanceSquared)
    {
        return Damage>=0 && DistanceSquared<=ReachCm*ReachCm;
    }
    constexpr bool Due(int Damage,double Now,double Deadline,bool Occupied)
    {
        return Damage<0 && Now>=Deadline && !Occupied;
    }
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
