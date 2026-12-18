#pragma once

#include <cstdint>

// One atomic replicated choice. Save files use the stable character and catalog
// names instead, so changing the order of the controls cannot reinterpret them.
namespace CampWardrobe
{
    using Look = std::uint8_t;
    constexpr Look Portrait = 1;
    constexpr Look Village = 2;
    constexpr Look RiverPortrait = 3;
    constexpr Look RiverVillage = 4;
    constexpr Look PlainPortrait = 5;
    constexpr Look PlainVillage = 6;

    constexpr bool Valid(int Id) { return Id >= Portrait && Id <= PlainVillage; }
    constexpr bool IsPortrait(Look Id) { return (Id & 1) != 0; }
    constexpr bool Overalls(Look Id) { return Id >= RiverPortrait && Valid(Id); }
    constexpr bool Kerchief(Look Id) { return Id == RiverPortrait || Id == RiverVillage; }
    constexpr Look Default(int Slot) { return Slot % 2 ? Portrait : Village; }
    constexpr Look Character(Look Id) { return IsPortrait(Id) ? Id + 1 : Id - 1; }
    constexpr Look Outfit(Look Id) { return Overalls(Id) ? Default(Id) : Id + 2; }
    constexpr Look Pocket(Look Id) { return !Overalls(Id) ? Id : (Kerchief(Id) ? Id + 2 : Id - 2); }
    constexpr Look FromParts(bool Female, bool River, bool Scarf)
    {
        return (Female ? Portrait : Village) + (River ? (Scarf ? 2 : 4) : 0);
    }

    enum class Gait { Rest, Walk, Jog, Sprint, Jump, RunningJump };
    struct Segment
    {
        int First;
        int Frames;
        float Speed;
    };
    // Sixty samples per second. The last frame is the loop seam.
    constexpr Segment Clip(Gait State, bool PortraitRig=false)
    {
        switch (State)
        {
        // Measured distance travelled by the planted sole per second of animation.
        case Gait::Walk: return {140,59,PortraitRig ? 146.f : 154.f};
        case Gait::Jog: return {210,42,PortraitRig ? 365.f : 386.f};
        case Gait::Sprint: return {260,36,PortraitRig ? 626.f : 662.f};
        case Gait::Jump: return {310,67,0};
        case Gait::RunningJump: return {380,62,0};
        default: return {0,132,0};
        }
    }
    // The gait loops start on different feet. Use left mid-stance as the
    // shared origin and the right heel strike to finish a running jump.
    constexpr float MidStance(Gait State)
    {
        return State==Gait::Walk ? 43.f : State==Gait::Jog ? 32.f : 12.f;
    }
    constexpr float HeelStrike(Gait State)
    {
        return State==Gait::Walk ? 3.f : State==Gait::Jog ? 8.f : 27.f;
    }
    constexpr Gait Ground(float Speed)
    {
        return Speed < 18 ? Gait::Rest : Speed <= 240 ? Gait::Walk :
            Speed <= 520 ? Gait::Jog : Gait::Sprint;
    }
}
