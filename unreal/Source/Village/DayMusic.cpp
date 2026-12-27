#include "DayMusic.h"
#include "Camp.h"
#include "CampScenery.h"
#include "TitleMusic.h"
#include "Components/AudioComponent.h"
#include "Engine/World.h"
#include "Sound/SoundWave.h"

namespace
{
// Imported by Tools/import_day_music.py into the private Firelight pack.
const TCHAR* const CalmSongs[]={
    TEXT("DayMorningA"),TEXT("DayMorningB"),TEXT("DayAfternoonA"),TEXT("DayAfternoonB"),
    TEXT("DayBarleyA"),TEXT("DayBarleyB")
};
// Over the Next Hill stays out so the Old Stump's music keeps its weight.
const TCHAR* const WideSongs[]={
    TEXT("DayOpenCountry"),TEXT("DayTimberA"),TEXT("DayTimberB")
};
const FVector Fire(264,-26,0);

void Load(TArray<TStrongObjectPtr<USoundWave>>& Into,const TCHAR* const* Names,int32 Count)
{
    for (int32 I=0;I<Count;++I)
        if (auto* Wave=CampScenery::Sound(Names[I])) Into.Emplace(Wave);
}

int32 Draw(TArray<int32>& Bag,int32 Count,int32& Last)
{
    if (Count<=0) return -1;
    if (Bag.IsEmpty())
    {
        for (int32 I=0;I<Count;++I) Bag.Add(I);
        for (int32 I=Count-1;I>0;--I) Bag.Swap(I,FMath::RandRange(0,I));
        // Never the same song twice in a row across a reshuffle.
        if (Count>1 && Bag.Last()==Last) Bag.Swap(0,Count-1);
    }
    Last=Bag.Pop();
    return Last;
}
}

FDayMusic::FDayMusic(ACampState& Owner)
{
    Load(Calm,CalmSongs,UE_ARRAY_COUNT(CalmSongs));
    Load(Wide,WideSongs,UE_ARRAY_COUNT(WideSongs));
    if (Calm.IsEmpty() && Wide.IsEmpty())
    {
        CAMP_LOG(Display,TEXT("DAY_MUSIC none"));
        return;
    }
    Voice=NewObject<UAudioComponent>(&Owner);
    Voice->bAutoActivate=false;
    Voice->bAllowSpatialization=false;
    Voice->bIsUISound=false;
    Voice->RegisterComponent();
    CAMP_LOG(Display,TEXT("DAY_MUSIC prepared calm=%d homestead=%d"),Calm.Num(),Wide.Num());
}

bool FDayMusic::Permitted(const ACampState& Owner,const ACamper& Local,float& Distance) const
{
    const auto& Story=Owner.Story;
    Distance=FVector::Dist2D(Local.GetActorLocation(),Fire);
    if (Owner.bWoodView || Local.bInWood || Owner.Opening.Active() || !Story.Day) return false;
    if (Story.Campaign())
    {
        // Day 1 belongs to Bramble's banjo; evenings to the band.
        if (Story.WaitingForWagon() || Story.Music()) return false;
        if (Story.Phase!=FFamilyStory::Daytime) return false;
        if (Story.Day==4 && Story.Current() && Story.Current()->Key==TEXT("hear_the_trio")) return false;
        return true;
    }
    // Outside the story the band plays all day: only out of its earshot.
    return Distance>BandQuiet;
}

USoundWave* FDayMusic::Pick(bool Homestead)
{
    const bool UseWide=Homestead ? !Wide.IsEmpty() : Calm.IsEmpty();
    const int32 I=UseWide?Draw(WideBag,Wide.Num(),LastWide):Draw(CalmBag,Calm.Num(),LastCalm);
    if (I<0) return nullptr;
    return UseWide?Wide[I].Get():Calm[I].Get();
}

void FDayMusic::Update(ACampState& Owner,const ACamper* Local,float Dt)
{
    if (!Voice) return;
    float Distance=0;
    const bool Now=Local && Permitted(Owner,*Local,Distance);
    if (Now!=Allowed)
    {
        Allowed=Now;
        if (!Now && Voice->IsPlaying())
        {
            // Dusk, the wood or the band: let the song go gently.
            Voice->FadeOut(Owner.bWoodView?2.f:7.f,0.f);
            CAMP_LOG(Display,TEXT("DAY_MUSIC stop"));
        }
        // A fresh day starts a few seconds after dawn, not at once.
        if (Now) Rest=FMath::Max(Rest,4.0);
    }
    if (!Now) return;

    // Outside the story, fade in as the band fades away.
    float Target=1.f;
    if (!Owner.Story.Campaign())
        Target=FMath::Clamp(float((Distance-BandQuiet)/(BandFar-BandQuiet)),0.f,1.f);
    const bool Talking=!Local->Chat.Brief.IsEmpty() || Owner.Story.Busy(Local->Slot);
    if (Talking) Target*=TalkDip;
    if (Ducked) Target*=.2f;
    Level=FMath::FInterpTo(Level,Target,Dt,1.5f);

    if (Voice->IsPlaying())
    {
        Voice->SetVolumeMultiplier(FMath::Max(Volume*Level,.001f));
        return;
    }
    Rest-=Dt;
    if (Rest>0) return;
    Rest=FMath::RandRange(20.f,45.f);
    if (auto* Song=Pick(Distance>Homestead))
    {
        Voice->SetSound(Song);
        Voice->SetVolumeMultiplier(FMath::Max(Volume*Level,.001f));
        Voice->FadeIn(3.f,1.f);
        FTitleMusic::Heard(Song->GetName());
        CAMP_LOG(Display,TEXT("DAY_MUSIC track=%s duration=%.2f homestead=%d"),*Song->GetName(),Song->Duration,int(Distance>Homestead));
    }
}
