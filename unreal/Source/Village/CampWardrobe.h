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

    constexpr int FirstFitting=7;
    constexpr int LastFitting=22;
    constexpr int SetCount=10;
    constexpr bool Valid(int Id) { return Id >= Portrait && Id <= LastFitting; }
    constexpr bool Fitting(Look Id) { return Id>=FirstFitting && Valid(Id); }
    constexpr bool IsPortrait(Look Id) { return (Id & 1) != 0; }
    constexpr bool Overalls(Look Id) { return Id >= RiverPortrait && Id <= PlainVillage; }
    constexpr bool Kerchief(Look Id) { return Id == RiverPortrait || Id == RiverVillage; }
    constexpr Look Default(int Slot) { return Slot % 2 ? Portrait : Village; }
    constexpr Look Character(Look Id) { return IsPortrait(Id) ? Id + 1 : Id - 1; }
    constexpr Look Pocket(Look Id) { return !Overalls(Id) ? Id : (Kerchief(Id) ? Id + 2 : Id - 2); }
    constexpr Look FromParts(bool Female, bool River, bool Scarf)
    {
        return (Female ? Portrait : Village) + (River ? (Scarf ? 2 : 4) : 0);
    }

    // Keep the original six wire IDs, including the two kerchief options.
    // The other eight pairs use the linen shirt and matching boot + trouser set.
    constexpr Look ForPair(Look Body, int Number)
    {
        if (!Valid(Body) || Number<1 || Number>SetCount) return 0;
        if (Number==1 || Number==8) return FromParts(IsPortrait(Body),Number==8,true);
        const int Index=Number<8 ? Number-2 : Number-3;
        return static_cast<Look>(FirstFitting + 2*Index + int(!IsPortrait(Body)));
    }
    constexpr int PairNumber(Look Id)
    {
        if (!Valid(Id)) return 0;
        if (Overalls(Id)) return 8;
        if (!Fitting(Id)) return 1;
        const int Index=(Id-FirstFitting)/2;
        return Index<6 ? Index+2 : Index+3;
    }
    // Development review only. A local study is never a replicated or saved ID.
    // Keep the default linen look available as a reference during a fitting.
    constexpr int StudyCode(Look Id, int Trial)
    {
        const int Number=PairNumber(Id);
        if (Number<2 || Trial<1 || Trial>9) return 0;
        return 100*Number + (IsPortrait(Id) ? 0 : 10) + Trial;
    }

    // The host commits at most one change per interval. A quick succession
    // of keys replaces the pending choice, including a return to the same set.
    struct Selection
    {
        Look Target=0;
        double Earliest=0;
        void Offer(Look Id) { if (Valid(Id)) Target=Id; }
        Look Take(Look Current,double Now)
        {
            if (Target==Current) Target=0;
            if (!Target || Now<Earliest) return 0;
            const Look Id=Target;
            Target=0;
            Earliest=Now+.22;
            return Id;
        }
    };

    constexpr Look NextPair(Look Id, bool Reverse)
    {
        return ForPair(Id,1+(PairNumber(Id)-1+(Reverse ? SetCount-1 : 1))%SetCount);
    }
    struct CollectionEntry
    {
        const wchar_t* Code;
        const wchar_t* Name;
    };
    constexpr CollectionEntry Collection[SetCount+1]={
        {L"",L""},
        {L"homespun_01",L"Wagon Arrival"},
        {L"region_17",L"Windmesa Rider"},
        {L"leather_12",L"Longcoat Drifter"},
        {L"armor_12",L"Hearthstone Plate"},
        {L"beast_08",L"Moth Night-Wing"},
        {L"homespun_02",L"Hearthside Knit"},
        {L"homespun_03",L"Meadow Gingham"},
        {L"homespun_04",L"Riverstone Overalls"},
        {L"homespun_05",L"Plum Pinafore"},
        {L"homespun_06",L"Woodpile Flannel"}
    };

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
