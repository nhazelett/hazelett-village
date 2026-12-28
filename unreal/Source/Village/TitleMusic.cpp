#include "TitleMusic.h"
#include "Camp.h"
#include "CampJournal.h"
#include "CampScenery.h"
#include "Components/AudioComponent.h"
#include "Misc/ConfigCacheIni.h"
#include "Sound/SoundWave.h"

namespace
{
// Full songs only, from the packs the day, trail and fight music already use.
// Never the story pieces (Act V goodbye, the finale) or the short moments.
const TCHAR* const Names[]={
    TEXT("DayMorningA"),TEXT("DayMorningB"),TEXT("DayAfternoonA"),TEXT("DayAfternoonB"),
    TEXT("DayBarleyA"),TEXT("DayBarleyB"),TEXT("DayOpenCountry"),TEXT("DayTimberA"),TEXT("DayTimberB"),
    TEXT("WhisperA"),TEXT("WhisperB"),TEXT("WhisperC"),TEXT("WhisperD"),TEXT("StumpScore"),
    TEXT("FightThorns"),TEXT("FightBramble"),TEXT("RestFire"),TEXT("NightMoon"),TEXT("RoadHome")
};
const TCHAR* const Section=TEXT("Hazelett.Music");
const TCHAR* const HeardTheme=TEXT("HeardTitleTheme");
const TCHAR* const Unlocked=TEXT("HeardSongs");

TArray<FString> HeardSongs()
{
    TArray<FString> List;
    GConfig->GetArray(Section,Unlocked,List,GGameUserSettingsIni);
    return List;
}
}

void FTitleMusic::Heard(const FString& Song)
{
    // Only songs the title screen may play are worth remembering.
    bool bListed=false;
    for (const auto* Name:Names) bListed|=Song==Name;
    if (!bListed) return;
    auto List=HeardSongs();
    if (List.Contains(Song)) return;
    List.Add(Song);
    GConfig->SetArray(Section,Unlocked,List,GGameUserSettingsIni);
    GConfig->Flush(false,GGameUserSettingsIni);
    CAMP_LOG(Display,TEXT("TITLE_MUSIC unlocked=%s total=%d"),*Song,List.Num());
}

FTitleMusic::FTitleMusic(ACampState& Owner)
{
    const auto Known=HeardSongs();
    for (const auto* Name:Names)
        if (Known.Contains(Name))
            if (auto* Wave=CampScenery::Sound(Name)) Songs.Emplace(Wave);
    // Hearth of Hazelett, both takes (Nick, 2026-12-27): always in the shuffle.
    for (const auto* Name:{TEXT("TitleHearthA"),TEXT("TitleHearthB")})
        if (auto* Wave=CampScenery::Sound(Name))
        {
            Themes.Emplace(Wave);
            Songs.Emplace(Wave);
        }
    if (!Themes.IsEmpty())
    {
        bool bHeard=false;
        GConfig->GetBool(Section,HeardTheme,bHeard,GGameUserSettingsIni);
        bFirst=!bHeard;
    }
    // Nothing heard yet and no theme in the pack: the first village song.
    if (Songs.IsEmpty())
        if (auto* Wave=CampScenery::Sound(TEXT("DayMorningA"))) Songs.Emplace(Wave);
    if (Songs.IsEmpty())
    {
        CAMP_LOG(Display,TEXT("TITLE_MUSIC none"));
        return;
    }
    Voice=NewObject<UAudioComponent>(&Owner);
    Voice->bAutoActivate=false;
    Voice->bAllowSpatialization=false;
    Voice->RegisterComponent();
    CAMP_LOG(Display,TEXT("TITLE_MUSIC prepared=%d first_theme=%d"),Songs.Num(),int(bFirst));
}

void FTitleMusic::Update(float Dt)
{
    if (!Voice || Voice->IsPlaying()) return;
    Rest-=Dt;
    if (Rest>0) return;
    Rest=4;
    USoundWave* Song=nullptr;
    if (bFirst && !Themes.IsEmpty())
    {
        Song=Themes[FMath::RandRange(0,Themes.Num()-1)].Get();
        bFirst=false;
        GConfig->SetBool(Section,HeardTheme,true,GGameUserSettingsIni);
        GConfig->Flush(false,GGameUserSettingsIni);
    }
    else
    {
        if (Bag.IsEmpty())
        {
            for (int32 I=0;I<Songs.Num();++I) Bag.Add(I);
            for (int32 I=Songs.Num()-1;I>0;--I) Bag.Swap(I,FMath::RandRange(0,I));
            if (Songs.Num()>1 && Bag.Last()==Last) Bag.Swap(0,Songs.Num()-1);
        }
        Last=Bag.Pop();
        Song=Songs[Last].Get();
    }
    Voice->SetSound(Song);
    Voice->SetVolumeMultiplier(Volume);
    Voice->FadeIn(2.f,1.f);
    CAMP_LOG(Display,TEXT("TITLE_MUSIC track=%s duration=%.2f"),*Song->GetName(),Song->Duration);
}
