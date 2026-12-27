#include "MomentMusic.h"
#include "Camp.h"
#include "CampScenery.h"
#include "Components/AudioComponent.h"
#include "Sound/SoundWave.h"

namespace
{
// Imported by Tools/import_moments.py into the private Firelight pack.
const TCHAR* const Names[]={
    TEXT("MomentArrive"),TEXT("MomentDayDone"),TEXT("MomentGrow"),TEXT("MomentRunWon"),
    TEXT("MomentBossDown"),TEXT("MomentJobs"),TEXT("MomentMagic")
};

struct FCue { const TCHAR* Mark; const TCHAR* Moment; };
// Which closing mark plays which moment (unreal/World/story/day-*.json).
const FCue Cues[]={
    // A new face in the village.
    {TEXT("meet_bramble"),TEXT("MomentArrive")},{TEXT("meet_ezgi"),TEXT("MomentArrive")},
    {TEXT("meet_balloon"),TEXT("MomentArrive")},{TEXT("meet_ambrose"),TEXT("MomentArrive")},
    // The village grows: a building finished.
    {TEXT("family_cabin"),TEXT("MomentGrow")},{TEXT("music_home"),TEXT("MomentGrow")},
    {TEXT("first_nail"),TEXT("MomentGrow")},{TEXT("chimney"),TEXT("MomentGrow")},
    {TEXT("hazel_house"),TEXT("MomentGrow")},{TEXT("front_doors"),TEXT("MomentGrow")},
    {TEXT("barn_raising"),TEXT("MomentGrow")},{TEXT("hall_raising"),TEXT("MomentGrow")},
    // The first glade won, and the Old Stump down.
    {TEXT("clear_glade"),TEXT("MomentRunWon")},
    {TEXT("fell_stump"),TEXT("MomentBossDown")},
    // The jobs are announced; the first spell.
    {TEXT("take_oath"),TEXT("MomentJobs")},
    {TEXT("cast_first"),TEXT("MomentMagic")},
};
}

FMomentMusic::FMomentMusic(ACampState& Owner)
{
    for (const auto* Name:Names)
        if (auto* Wave=CampScenery::Sound(Name)) Waves.Add(Name,TStrongObjectPtr<USoundWave>(Wave));
    if (Waves.IsEmpty())
    {
        CAMP_LOG(Display,TEXT("MOMENT_MUSIC none"));
        return;
    }
    Voice=NewObject<UAudioComponent>(&Owner);
    Voice->bAutoActivate=false;
    Voice->bAllowSpatialization=false;
    Voice->RegisterComponent();
    CAMP_LOG(Display,TEXT("MOMENT_MUSIC prepared=%d"),Waves.Num());
}

bool FMomentMusic::Playing() const
{
    return Voice && (Voice->IsPlaying() || Hold>0);
}

void FMomentMusic::Play(const TCHAR* Name,const FString& Why)
{
    // One moment at a time: a second one in the same breath is dropped.
    if (!Voice || Voice->IsPlaying()) return;
    const auto* Wave=Waves.Find(Name);
    if (!Wave) return;
    Voice->SetSound(Wave->Get());
    // The evening sting is quiet by Nick's rule; the rest sit at the band's level.
    Voice->SetVolumeMultiplier(FCString::Strcmp(Name,TEXT("MomentDayDone"))?.8f:.45f);
    Voice->Play();
    // Let the day songs come back a little after the moment ends.
    Hold=(*Wave)->Duration+1.5;
    CAMP_LOG(Display,TEXT("MOMENT_MUSIC play=%s why=%s"),Name,*Why);
}

void FMomentMusic::Update(ACampState& Owner,float Dt)
{
    if (!Voice) return;
    Hold=FMath::Max(0.,Hold-Dt);
    const auto& Story=Owner.Story;
    if (!Story.Day || Owner.Opening.Active()) return;

    // A new day brings new marks: remember them before listening for changes.
    const bool Fresh=Story.Day!=Day;
    if (Fresh)
    {
        Day=Story.Day;
        Seen.Reset();
        Shut.Reset();
    }
    for (const auto& Mark:Story.Steps)
    {
        const bool Known=Seen.Contains(Mark.Key);
        if (!Known) Seen.Add(Mark.Key);
        if (!Mark.Closed || Shut.Contains(Mark.Key)) continue;
        Shut.Add(Mark.Key);
        // Already done when first seen: a load or a late join, not a moment.
        if (!Known) continue;
        for (const auto& Cue:Cues)
            if (Mark.Key==Cue.Mark) Play(Cue.Moment,Mark.Key);
    }

    if (Phase!=255 && !Fresh && Phase==FFamilyStory::Daytime && Story.Phase==FFamilyStory::Dusk &&
        Story.Campaign() && EveningSting(Story.Day))
        Play(TEXT("MomentDayDone"),TEXT("dusk"));
    Phase=Story.Phase;
}
