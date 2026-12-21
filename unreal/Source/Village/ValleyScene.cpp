#include "ValleyScene.h"
#include "ValleyLife.h"
#include "Camp.h"
#include "CampJournal.h"
#include "CampScenery.h"
#include "Components/AudioComponent.h"
#include "Engine/World.h"
#include "GameFramework/PlayerController.h"
#include "Kismet/GameplayStatics.h"
#include "Sound/SoundWave.h"
#include "UObject/StrongObjectPtr.h"
#include "Materials/MaterialInstanceDynamic.h"

void FValleyScene::BuiltAt(FVector Location)
{
    ClearField(Location);
    for (auto& Patch:Meadow)
        if (FMath::Abs(Location.X-(Patch.Cell.X+.5)*2400.)<1800. &&
            FMath::Abs(Location.Y-(Patch.Cell.Y+.5)*2400.)<1800.) Patch.Dirty=true;
}

// These brief, frequently reused sounds should not stall movement the
// first time a new surface or a herd comes within earshot. Like the cues
// inside Whisperwood, they belong to this world and leave with it.
struct FValleySounds
{
    TArray<TStrongObjectPtr<USoundWave>> Cues;
    FValleySounds()
    {
        static const TCHAR* Names[]={
            TEXT("earth_1"),TEXT("earth_2"),TEXT("earth_3"),TEXT("earth_4"),
            TEXT("pad1"),TEXT("pad2"),TEXT("sniff"),TEXT("ruff"),TEXT("scruff"),
            TEXT("grass_1"),TEXT("grass_2"),TEXT("grass_3"),TEXT("grass_4"),
            TEXT("ValeStoneA"),TEXT("ValeStoneB"),TEXT("ValeDeckA"),TEXT("ValeDeckB"),
            TEXT("ValeWadeA"),TEXT("ValeWadeB"),TEXT("ValeChime"),TEXT("ValeStir"),
            TEXT("ValePaddle")
        };
        Cues.Reserve(UE_ARRAY_COUNT(Names));
        for(const TCHAR* Name:Names)
            if(auto* Sound=CampScenery::Sound(Name))
            {
                Cues.Emplace(Sound);
                UGameplayStatics::PrimeSound(Sound);
            }
        CAMP_LOG(Display,TEXT("VALLEY_CUES prepared=%d"),Cues.Num());
    }
};

void FValleyScene::Build(ACampState& State)
{
    const double T=FPlatformTime::Seconds();
    ValeView::Terrain(State);
    const double B=FPlatformTime::Seconds();
    ValeView::Bridges(State);
    ValeView::Shorelines(State);
    ValeView::Landmarks(State,*this);
    ValeView::Woods(State);
    if(CampScenery::Visible(State))
    {
        if(State.GetWorld()->AllowAudioPlayback())Sounds=MakeShared<FValleySounds>();
        BuildBillows(State);
        PrepareField(State);
        PrepareForage(State);
    }
    CAMP_LOG(Display,TEXT("VALLEY ready terrain=%.3f scenery=%.3f"),B-T,FPlatformTime::Seconds()-B);
}

void FValleyScene::Visit(ACampState& State)
{
    if(!CampScenery::Visible(State)) return;
    const double Degrees=State.StageTime()*-21.;
    if(WindWheel)WindWheel->SetWorldRotation(FRotator(0,Vale::WindFace,FMath::Fmod(Degrees*.72,360.)));
    if(Wheel) Wheel->SetWorldRotation(FRotator(FMath::Fmod(Degrees,360.),0,0));
    if(Pinwheel) Pinwheel->SetWorldRotation(FRotator(FMath::Fmod(-Degrees*24./14.,360.),0,0));
    const double Time=State.GetWorld()->GetTimeSeconds();
    const auto* PC=State.GetWorld()->GetFirstPlayerController();
    const auto* Hero=PC && PC->IsLocalController()?Cast<ACamper>(PC->GetPawn()):nullptr;
    const auto Location=Hero?Hero->GetActorLocation():FVector::ZeroVector;
    const FVector* Viewer=Hero && !Hero->bInWood && !State.bWoodView ? &Location:nullptr;
    if(Viewer)BendField(State);
    if(Time<UpdateAt) return;
    UpdateAt=Time+.09;
    // A real garden bed displaces wild grass. Moving one must also
    // restore the meadow at its old location.
    for(auto It=Gardens.CreateIterator();It;++It)
    {
        const auto* Bed=State.Story.Farm.Find(It.Key());
        if(!Bed || !Bed->At.Equals(It.Value(),.1))
        {
            BuiltAt(It.Value());
            It.RemoveCurrent();
        }
    }
    for(const auto& Bed:State.Story.Farm.Beds)
        if(!Gardens.Contains(Bed.Id)){Gardens.Add(Bed.Id,Bed.At);BuiltAt(Bed.At);}
    VisitForage(State,Viewer);
    if(!Hero || Hero->bInWood)
    {
        if(River) River->SetVolumeMultiplier(0);
        if(Woods) Woods->SetVolumeMultiplier(0);
        if(NightSong) NightSong->SetVolumeMultiplier(0);
        RiverGain=CopseGain=0.f;
        Chimed=false;
        return;
    }
    const FVector Here=Hero->GetActorLocation();
    const Vale::XY H{Here.X*.01,Here.Y*.01};
    ValeView::Meadow(State,*this,H);
    VisitField(State,H);
    if(!State.GetWorld()->AllowAudioPlayback()) return;
    if(!AudioReady)
    {
        River=CampScenery::Loop(State,TEXT("ValeBrook"),Here,.0001f,1450.f,2600.f);
        Woods=CampScenery::Loop(State,TEXT("ValeCopse"),Here,.0001f,1800.f,2600.f);
        NightSong=CampScenery::Loop(State,TEXT("ValeNight"),Here,.0001f,1800.f,2600.f);
        const auto Mill=Vale::MillHouse;
        CampScenery::Loop(State,TEXT("ValeWheel"),
            ValeView::At({Mill.X,Mill.Y-9.},Vale::MillBase),.23f,1290.f,5780.f);
        AudioReady=true;
    }
    const auto& Pier=Vale::Piers[1];
    const auto Bell=Pier.Start+Vale::XY{Pier.Length-2.11,0};
    const double Reach=(H-Bell).Len();
    if(!Chimed && Reach<14.)
    {
        CampScenery::Play(State,TEXT("ValeChime"),
            ValeView::At(Bell,Pier.Deck(Pier.Length)+2.41),.35f,1.f);
        Chimed=true;
    }
    if(Reach>32.)Chimed=false;
    if(River)
    {
        const auto W=Vale::WaterAt(H);
        // Place the near part of the stream on the correct side of the listener.
        const auto ShoreDistance=&Vale::Vertex::Bank;
        const auto& Atlas=Vale::Land();
        const FVector Gradient(Atlas.Sample(H+Vale::XY{1,0},ShoreDistance)-Atlas.Sample(H-Vale::XY{1,0},ShoreDistance),
            Atlas.Sample(H+Vale::XY{0,1},ShoreDistance)-Atlas.Sample(H-Vale::XY{0,1},ShoreDistance),0.);
        const float Target=float(Vale::Smooth(46.,1.1,W.Bank)*(W.Lake?.062:W.CourseId==0?.155:.122));
        RiverGain=FMath::Lerp(RiverGain,Target,.21f);
        River->SetWorldLocation(Here-Gradient.GetSafeNormal()*FMath::Clamp((W.Bank+1.)*100.,0.,980.));
        River->SetVolumeMultiplier(RiverGain);
    }
    float Shift=0.f;
    if(Woods || NightSong)
    {
        const auto Trees=Vale::Cover(H);
        const float Target=float(Vale::Smooth(54.,140.,H.Len())*(.042+.079*Trees.Pines+.06*Trees.Leaves));
        CopseGain=FMath::Lerp(CopseGain,Target,.148f);
        const auto Cycle=ValeLife::Sky(State.ValleySeconds());
        Shift=float(Vale::Smooth(.05,.82,Cycle.Night));
    }
    if(Woods)
    {
        Woods->SetWorldLocation(Here+FVector(0,0,322));
        Woods->SetVolumeMultiplier(CopseGain*(1.f-Shift*.86f));
    }
    if(NightSong)
    {
        NightSong->SetWorldLocation(Here+FVector(-185,194,81));
        NightSong->SetVolumeMultiplier(CopseGain*Shift*.91f);
    }
}
