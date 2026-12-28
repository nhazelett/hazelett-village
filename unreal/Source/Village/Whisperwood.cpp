#include "Camp.h"
#include "CampJournal.h"
#include "CampScenery.h"
#include "DayMusic.h"
#include "TitleMusic.h"
#include "TrailRules.h"
#include "Components/AudioComponent.h"
#include "Components/InstancedStaticMeshComponent.h"
#include "Components/PointLightComponent.h"
#include "Components/TextRenderComponent.h"
#include "Engine/StaticMesh.h"
#include "Engine/World.h"
#include "GameFramework/PlayerController.h"
#include "Kismet/GameplayStatics.h"
#include "Materials/MaterialInterface.h"
#include "Sound/SoundWave.h"
#include "UObject/StrongObjectPtr.h"

namespace
{
using namespace CampScenery;
using FBed=UInstancedStaticMeshComponent;

FVector Forest(double X,double Y,double Z=0) { return {TrailRules::Offset+X,Y,Z}; }

FBed* Bed(AActor& State,const TCHAR* Name,int Range,bool Shadow=false,UMaterialInterface* Parent=nullptr)
{
    if (!Model(Name)) return nullptr;
    auto* M=NewObject<FBed>(&State);
    M->SetCollisionProfileName(TEXT("NoCollision"));
    M->SetGenerateOverlapEvents(false);
    M->SetCanEverAffectNavigation(false);
    M->SetCastShadow(Shadow);
    Dress(*M,Name,Parent);
    M->SetCullDistances(Range-500,Range);
    M->RegisterComponent();
    return M;
}

void Put(FBed* M,FVector P,double Yaw,double K,double Height=1.)
{
    if (M) M->AddInstance(FTransform(FRotator(0,Yaw,0),P,FVector(K,K,Height*K)));
}

void Lamp(ACampState& State,FVector P,double Yaw)
{
    const FVector D=FRotator(0,Yaw,0).Vector();
    if (Model(TEXT("lantern_post")))
        Piece(State,TEXT("lantern_post"),FTransform(FRotator(0,Yaw,0),P));
    else
    {
        Shape(State,TEXT("Cylinder"),P+FVector(0,0,120),{.2,.2,2.4},TEXT("724730"));
        Shape(State,TEXT("Cube"),P+FVector(0,0,235)+D*21,{.67,.12,.1},TEXT("56341d"),FRotator(0,Yaw,0));
        Shape(State,TEXT("Cube"),P+FVector(0,0,211)+D*37,{.21,.21,.36},TEXT("ffd478"));
    }
    auto* Glow=NewObject<UPointLightComponent>(&State);
    Glow->SetMobility(EComponentMobility::Movable);
    Glow->SetWorldLocation(P+D*37+FVector(0,0,212));
    Glow->SetLightColor({1,.43f,.13f});
    Glow->SetIntensity(2160);
    Glow->SetAttenuationRadius(490);
    Glow->SetCastShadows(false);
    Glow->RegisterComponent();
}

void Gate(ACampState& State,bool Wood)
{
    const auto G=FVillagePlan::Trail().Gate(Wood);
    // Leave the middle of the wagon road clear, including the chase camera.
    const FVector Point(G.X-(Wood?0.:62.),G.Y,0);
    const FRotator Face(0,Wood?0.:-90.,0);
    const FVector Normal=Face.Vector();
    const FVector Right=Face.RotateVector(FVector(0,1,0));
    auto At=[&](double X,double Y,double Z){return Point+X*Normal+Y*Right+FVector(0,0,Z);};
    Block(State,Wood?TEXT("HomePost"):TEXT("WrenPost"),TEXT("Cylinder"),At(0,0,102),{.31,.31,2.04});
    const double LampSide=Wood?246.:378.;
    Block(State,Wood?TEXT("HomeLamp"):TEXT("TrailLamp"),TEXT("Cylinder"),At(-12,LampSide,118),{.35,.35,2.36});
    for (int I=0;I<2;++I)
    {
        const FVector P=At(-82,I?LampSide+149.:-142.,0);
        auto* Stone=Block(State,FName(*FString::Printf(TEXT("GateStone_%d_%d"),int(Wood),I)),
            TEXT("Cylinder"),P+FVector(0,0,159),{1.4,1.4,3.18});
        Stone->SetCollisionResponseToChannel(ECC_Camera,ECR_Block);
        if (!Visible(State)) continue;
        const FRotator Lean(0,Face.Yaw,I?11.:-12.);
        if (Model(TEXT("rock_crag")))
            Piece(State,TEXT("rock_crag"),FTransform(Lean,P-FVector(0,0,28),FVector(1.01,1.1,I?2.38:2.09)));
        else Shape(State,TEXT("Cube"),P+FVector(0,0,145),{1.18,1.24,3.8},TEXT("655d54"),Lean);
    }
    if (!Visible(State)) return;
    Lamp(State,At(-12,LampSide,0),Face.Yaw-32);
    // Teal paint and a gold feather on both signposts.
    auto Plank=[&](double X,double Y,double Z,FVector Size,const TCHAR* Hex,double Tilt=0.)
    {
        return Shape(State,TEXT("Cube"),At(X,Y,Z),Size,Hex,FRotator(0,Face.Yaw,Tilt));
    };
    Plank(0,0,105,{.19,.2,2.1},TEXT("634029"));
    Plank(0,0,205,{.26,.28,.09},TEXT("ac7747"));
    Plank(11,0,153,{.1,2.33,.671},TEXT("69422a"));
    Plank(16.5,0,153,{.025,2.23,.56},TEXT("174743"));
    for (int S:{-1,1})
    {
        Plank(18,0,153+S*25,{.009,2.17,.014},TEXT("d4a358"));
        for (int Z:{-1,1})
            Shape(State,TEXT("Sphere"),At(18,S*104,153+Z*19),FVector(.039),TEXT("b08443"));
    }
    Plank(18,-85,154,{.02,.019,.34},TEXT("ffdb85"),-31);
    for (int I=0;I<4;++I)
    {
        Plank(18,-92+I*3,147+I*5,{.021,.023,.108},TEXT("ffcc77"),-7);
        Plank(18,-83+I*3,142+I*5,{.021,.023,.108},TEXT("ffdf86"),-62);
    }
    auto* Letters=NewObject<UTextRenderComponent>(&State);
    Letters->SetWorldLocationAndRotation(At(19,15,154),Face);
    Letters->SetHorizontalAlignment(EHorizTextAligment::EHTA_Center);
    Letters->SetVerticalAlignment(EVerticalTextAligment::EVRTA_TextCenter);
    Letters->SetWorldSize(Wood?21.f:24.f);
    Letters->SetTextRenderColor(FColor(255,229,163));
    Letters->SetText(FText::FromString(Wood?TEXT("Hazelett Village"):TEXT("Whisperwood")));
    Letters->SetCastShadow(false);
    Letters->RegisterComponent();
}

double Margin(double X,double Y)
{
    const double Path=FMath::Abs(Y-TrailRules::Path(X));
    const double First=FVector2D(X+3110,Y+400).Size()-592;
    const double Second=FVector2D(X-370,Y-960).Size()-564;
    return FMath::Min3(Path-157.,First,Second);
}

void Pines(ACampState& State)
{
    const bool Show=Visible(State);
    FRandomStream R(712634);
    FBed* Trees[3]={};
    bool Fades=false;
    FBed *Bluff=nullptr,*Rock=nullptr,*Shrub=nullptr;
    if (Show)
    {
        auto* Canopy=Shader(TEXT("M_TrailCanopy"));
        Fades=Canopy!=nullptr;
        Trees[0]=Bed(State,TEXT("forest_spruce"),8300,true,Canopy);
        Trees[1]=Bed(State,TEXT("forest_fir"),7940,true,Canopy);
        Trees[2]=Bed(State,TEXT("forest_young_fir"),6450,true,Canopy);
        Bluff=Bed(State,TEXT("rock_stack"),7700,true);
        Rock=Bed(State,TEXT("rock_slate"),5700,true);
        Shrub=Bed(State,TEXT("bush_wild"),4100,true);
    }
    // Consume the exact same random stream on servers with no art or audio.
    int Number=0;
    for (int I=-13; I<=13; ++I)
        for (int J=-13; J<=13; ++J)
        {
            const double X=I*519.+R.FRandRange(-164,164);
            const double Y=J*519.+R.FRandRange(-164,164);
            const bool Rim=FMath::Max(FMath::Abs(X),FMath::Abs(Y))>5900.;
            if (!Rim && (Margin(X,Y)<141. || (X<-4830 && FMath::Abs(Y)<595.) || R.FRand()<.24f)) continue;
            const int Kind=R.RandRange(0,6)%3;
            const double K=R.FRandRange(.98,1.91)+(Rim?.48:0.);
            const double A=R.FRandRange(0,360);
            const FVector P=Forest(X,Y,0);
            const bool Stone=R.FRand()<.135;
            // Keep the over-the-shoulder combat view clear of low branches on
            // the approach. Consume every random draw so other trunks stay put.
            if (X>-5320 && X<-3500 && FMath::Abs(Y-TrailRules::Path(X))<563. && !Stone) continue;
            if (!Rim)
            {
                const double Width=Stone?1.46:K*.48;
                auto* Trunk=Block(State,FName(*FString::Printf(TEXT("OldGrove_%d"),++Number)),
                    TEXT("Cylinder"),P+FVector(0,0,Stone?64.:270.),{Width,Width,Stone?1.28:5.4});
                Trunk->SetCollisionResponseToChannel(ECC_Camera,ECR_Block);
                if (Fades && !Stone && Trees[Kind]) Trunk->ComponentTags.Add(TEXT("FadingPine"));
            }
            if (!Show) continue;
            if (Stone || Rim) Put(Bluff,P-FVector(0,0,24),A,Rim?K*1.5:1.3);
            if (Stone && !Rim) continue;
            if (Trees[Kind])
            {
                // Lift the skirts of the pines beside the second clearing.
                // Keep the trunk, collision and every other tree in place.
                const double Radius=FVector2D(X-370.,Y-960.).Size();
                const double Spread=FMath::Lerp(.48,1.,FMath::SmoothStep(1120.,1810.,Radius));
                Put(Trees[Kind],P-FVector(0,0,13),A,K*Spread,1.22/Spread);
            }
            else
            {
                Shape(State,TEXT("Cylinder"),P+FVector(0,0,226),{K*.48,K*.48,4.6},TEXT("574436"));
                Shape(State,TEXT("Cone"),P+FVector(0,0,496),{3.1*K,3.1*K,8.8},TEXT("184537"));
            }
            if (Number%3==0) Put(Shrub,P+FVector(63,-48,0),A,K*.79);
            if (Number%5==0) Put(Rock,P+FVector(-64,38,-7),A,.58);
        }
}

void ForestFloor(ACampState& State)
{
    FRandomStream R(40819);
    auto* Grass=Bed(State,TEXT("Grass"),2420);
    auto* Fern=Bed(State,TEXT("Sorrel"),2350);
    auto* Back=Bed(State,TEXT("Bents"),3300);
    auto* Leaf=Bed(State,TEXT("LeafLitter"),2220);
    auto* Violet=Bed(State,TEXT("Violets"),2150);
    auto* Stones=Bed(State,TEXT("Shingle"),2100);
    for (int I=-52;I<=52;++I)
        for (int J=-52;J<=52;++J)
        {
            const double X=I*118.+R.FRandRange(-43,43);
            const double Y=J*118.+R.FRandRange(-43,43);
            const double Edge=Margin(X,Y)+R.FRandRange(-38,38);
            const FVector P=Forest(X,Y);
            const double A=R.FRandRange(0,360);
            const double K=R.FRandRange(.67,1.52);
            if (Edge<0.)
            {
                if (R.FRand()<.2) Put(Stones,P,A,K*.84);
                if (R.FRand()<.25) Put(Leaf,P,A,K);
                continue;
            }
            Put(Grass,P,A,K*1.29,.85);
            if (R.FRand()<.49) Put(Back,P,A,K*1.34,.68);
            if (R.FRand()<.27) Put(Fern,P,A,K*1.52);
            if (R.FRand()<.083) Put(Violet,P,A,K*1.37);
            if (R.FRand()<.11) Put(Leaf,P,A,K*1.26);
        }
    if (auto* Mist=Shader(TEXT("M_WhisperMist")))
        for (int32 I=-5;I<=5;++I)
            for (int32 J=-4;J<=4;++J)
            {
                auto* Wisp=Shape(State,TEXT("Plane"),Forest(I*1190+R.FRandRange(-456,456),J*1450+R.FRandRange(-320,320),87),
                    {26,3.7,1},TEXT("83999d"),FRotator(0,R.FRandRange(-62,62)+79,89),false);
                Wisp->SetMaterial(0,Mist);
                Wisp->SetCullDistance(4700);
            }
    // The first lunge swings the lock-on camera around the right shoulder.
    // Keep the hanging lamp clear of that arc on the way into the clearing.
    Lamp(State,Forest(-4260.,436.),-90.);
    for (double X:{-2170.,-110.,1720.,3500.,4920.})
    {
        const double Side=X>2100 ? 1.:-1.;
        Lamp(State,Forest(X,TrailRules::Path(X)+216.*Side),-90*Side);
    }
}
}

struct FWhisperView
{
    UAudioComponent* Music=nullptr;
    UAudioComponent* Battle=nullptr;
    TStrongObjectPtr<USoundWave> Theme;
    bool Checked=false,Fighting=false;
    float Entry=0;
    double Replay=0,Grace=0;
    // Ordinary fights: a quick song for small groups, a heavy one for a
    // crowd or a Mossback (Nick's picks, 2026-12-27).
    UAudioComponent* Skirmish=nullptr;
    TStrongObjectPtr<USoundWave> Quick,Heavy;
    bool Scrapping=false;
    double Lull=0;
    int32 LastEntry=-1;
    // The lit campfire on a Deep Wood trip has its own song, "One More Log"
    // (Nick's pick, 2026-12-27). It only ever means that you are safe.
    UAudioComponent* Hearth=nullptr;
    TStrongObjectPtr<USoundWave> Log;
    bool Resting=false;
    double Kindle=0;
    // A finished Deep Wood trip has a walking song, "The Long Way Home"
    // (Nick's pick, 2026-12-27). Once a trip, for listeners who were there
    // before it was won, so reopening a won trip does not start it. It carries
    // on into the village, and the band waits for it.
    UAudioComponent* Stroll=nullptr;
    TStrongObjectPtr<USoundWave> Road;
    bool Underway=false,Finished=false,Strolled=false,Strolling=false,Owed=false;
    double Homeward=0,Home=0;
    float Hush=1.f;
    UAudioComponent* Breeze=nullptr;
    TArray<TStrongObjectPtr<USoundWave>> CombatCues;
    TStrongObjectPtr<UMaterialInterface> SwordWake,SwordEcho;
    int Last=-1;
    TArray<int> Bag;
    double Next=0;

    // Use the time under the travel card to request the short combat sounds.
    // A rejoin directly in the forest enters here too. No sound is played.
    void PrepareCombat()
    {
        static const TCHAR* const Names[]={
            TEXT("SilkCut"),TEXT("CrossWind"),TEXT("FalconDive"),TEXT("SolePlant"),
            TEXT("BoughCrack"),TEXT("ShieldStars"),TEXT("SilverSlip"),TEXT("BladeWind"),
            TEXT("BriarHit"),TEXT("BriarClaw"),TEXT("OakGuard"),TEXT("IronBell"),
            TEXT("LeafScatter"),TEXT("BriarWarn")
        };
        CombatCues.Reserve(UE_ARRAY_COUNT(Names));
        for (const auto* Name:Names)
            if (auto* Wave=CampScenery::Sound(Name))
            {
                CombatCues.Emplace(Wave);
                UGameplayStatics::PrimeSound(Wave);
            }
        CAMP_LOG(Display,TEXT("TRAIL_CUES prepared=%d"),CombatCues.Num());
    }

    // The host owns the encounter. Leaving the clearing changes only
    // this listener's mix. A spectator in the village hears nothing.
    void EndFight()
    {
        if (!Fighting) return;
        Fighting=false;
        Grace=0;
        Battle->FadeOut(.76f,0.f);
        Next=3.8;
        CAMP_LOG(Display,TEXT("STUMP_MUSIC end"));
    }

    void EndSkirmish(float Fade)
    {
        if (!Scrapping) return;
        Scrapping=false;
        Lull=0;
        Skirmish->FadeOut(Fade,0.f);
        Next=Fade+3.;
        CAMP_LOG(Display,TEXT("FIGHT_MUSIC end"));
    }

    // Returns true while an ordinary fight holds the music. The song is
    // chosen once per fight. The exploring songs are in other keys, so
    // they leave before the fight song is up, never blended under it.
    bool Scrap(const ACampState& State,const ACamper& Listener,float Dt)
    {
        if (!Skirmish || (!Quick && !Heavy)) return false;
        constexpr double Near=1300.,Far=1900.;
        int32 Foes=0;
        bool Moss=false;
        for (const auto& Foe:State.Pack)
        {
            if (Foe.Boss || Foe.Life<=0) continue;
            if (Foe.Phase==BladeRules::Nest || Foe.Phase==BladeRules::Retreat || Foe.Phase==BladeRules::Gone) continue;
            if (FVector::DistSquared2D(Listener.GetActorLocation(),Foe.Point)>FMath::Square(Scrapping?Far:Near)) continue;
            ++Foes;
            Moss|=Foe.Kind==DeepWood::Mossback;
        }
        // Hold through a short gap between foes instead of stopping and starting.
        Lull=Foes?3.:FMath::Max(0.,Lull-Dt);
        if (Lull<=0.)
        {
            EndSkirmish(2.5f);
            return false;
        }
        if (Scrapping)
        {
            if (!Skirmish->IsPlaying()) Skirmish->Play(0.f);
            return true;
        }
        const bool Crowd=(Moss || Foes>=4)?Heavy.IsValid():!Quick.IsValid();
        auto* Song=(Crowd?Heavy:Quick).Get();
        // Each fight may open on a different section, all on a downbeat.
        static const float Openings[2][3]={{0.f,22.1f,93.3f},{0.f,26.91f,89.59f}};
        int32 Part=FMath::RandRange(0,2);
        if (Part==LastEntry) Part=(Part+1)%3;
        LastEntry=Part;
        if (Music->IsPlaying()) Music->FadeOut(.35f,0.f);
        EndRest(.35f);
        EndWalk(.35f);
        Skirmish->Stop();
        Skirmish->SetSound(Song);
        Skirmish->SetVolumeMultiplier(.7f);
        Skirmish->FadeIn(.06f,1.f,Openings[Crowd][Part]);
        Scrapping=true;
        FTitleMusic::Heard(Song->GetName());
        CAMP_LOG(Display,TEXT("FIGHT_MUSIC start=%s foes=%d entry=%d slot=%d"),*Song->GetName(),Foes,Part,Listener.Slot);
        return true;
    }

    void EndRest(float Fade)
    {
        if (!Resting) return;
        Resting=false;
        Hearth->FadeOut(Fade,0.f);
        Next=Fade+3.;
        CAMP_LOG(Display,TEXT("REST_MUSIC end"));
    }

    // Returns true while this listener is by the lit campfire. Lighting it
    // is replicated, so everyone at the fire hears the song.
    bool Rest(const ACampState& State,const ACamper& Listener)
    {
        if (!Hearth || !Log) return false;
        constexpr double Near=700.,Far=1000.;
        bool Close=false;
        if (State.Deep.Level && State.Deep.Lit && Listener.InDeep())
            for (const auto& G:State.Deep.Map().Glades)
                if (G.Kind==DeepWood::Fire)
                    Close|=FVector::DistSquared2D(Listener.GetActorLocation(),FDeepRun::Point(G.At))<FMath::Square(Resting?Far:Near);
        if (!Close)
        {
            EndRest(3.f);
            return false;
        }
        if (!Resting)
        {
            EndWalk(1.5f);
            // Let the exploring or fight song leave before this one enters.
            if (Music->IsPlaying()) Music->FadeOut(1.5f,0.f);
            Resting=true;
            Kindle=State.GetWorld()->GetTimeSeconds()+1.8;
        }
        const double Now=State.GetWorld()->GetTimeSeconds();
        if (Now<Kindle) return true;
        Hearth->Stop();
        Hearth->SetSound(Log.Get());
        Hearth->SetVolumeMultiplier(.6f);
        Hearth->FadeIn(1.f,1.f);
        // After the song, only the fire for a while before it comes round again.
        Kindle=Now+Log->Duration+FMath::RandRange(20.f,35.f);
        FTitleMusic::Heard(Log->GetName());
        CAMP_LOG(Display,TEXT("REST_MUSIC start=%s slot=%d"),*Log->GetName(),Listener.Slot);
        return true;
    }

    void EndWalk(float Fade)
    {
        // The voice still counts as playing while it fades: end it only once.
        if (!Strolling) return;
        Strolling=false;
        if (Stroll->IsPlaying()) Stroll->FadeOut(Fade,0.f);
        Next=Fade+3.;
        CAMP_LOG(Display,TEXT("ROAD_MUSIC end"));
    }

    void StartWalk()
    {
        Strolled=true;
        Owed=false;
        if (!Stroll || !Road) return;
        if (Music->IsPlaying()) Music->FadeOut(1.5f,0.f);
        Stroll->Stop();
        Stroll->SetSound(Road.Get());
        Stroll->SetVolumeMultiplier(.6f);
        Stroll->FadeIn(1.5f,1.f);
        Strolling=true;
        Home=0;
        Hush=1.f;
        FTitleMusic::Heard(Road->GetName());
        CAMP_LOG(Display,TEXT("ROAD_MUSIC start=%s"),*Road->GetName());
    }

    // Returns true while the walking song holds the music in the wood.
    bool Walk(const ACampState& State,const ACamper& Listener)
    {
        const bool Won=State.Deep.Level && Listener.InDeep() && State.Deep.Won(DeepWood::Stops-1);
        const double Now=State.GetWorld()->GetTimeSeconds();
        if (!Won)
        {
            // Another trip, or still on this one.
            if (State.Deep.Level && Listener.InDeep())
            {
                Underway=true;
                Finished=Strolled=false;
            }
            return Stroll && Stroll->IsPlaying();
        }
        if (!Underway) return false;
        // Leave the win its own short moment before the walk begins.
        if (!Finished) { Finished=true; Homeward=Now+20.; }
        if (!Strolled && Now>=Homeward) StartWalk();
        return !Strolled || (Stroll && Stroll->IsPlaying());
    }

    // At home the song plays on until the listener reaches the fire, or for
    // three quarters of a minute. It dips while someone talks.
    void WalkHome(const ACamper* Listener,bool Away,bool Cut,bool Talking,float Dt)
    {
        constexpr double Seat=1200.,Longest=45.;
        // Left before the win had its moment: the song waits for it at home.
        // Anyone already by the fire then gets the band instead.
        if (Owed)
        {
            if (Away || !Listener || Cut) Owed=false;
            else if (Listener->GetWorld()->GetTimeSeconds()>=Homeward)
            {
                Owed=false;
                if (FVector::Dist2D(Listener->GetActorLocation(),FVector(264,-26,0))>=Seat) StartWalk();
            }
        }
        if (!Strolling) return;
        if (!Away) Home+=Dt;
        if (!Stroll->IsPlaying() || !Listener || Cut || (!Away && (Home>Longest ||
            FVector::Dist2D(Listener->GetActorLocation(),FVector(264,-26,0))<Seat)))
        {
            EndWalk(4.f);
            return;
        }
        Hush=FMath::FInterpTo(Hush,Talking?FDayMusic::TalkDip:1.f,Dt,1.5f);
        Stroll->SetVolumeMultiplier(.6f*Hush);
    }

    void Score(ACampState& State,const ACamper& Listener,float Dt)
    {
        if (!Music || !Battle) return;
        const double Range=BladeRules::RiseNear+(Fighting?360.:0.);
        bool Active=false,Nearby=false;
        for (const auto& Foe:State.Pack)
        {
            if (!Foe.Boss || !Foe.Life) continue;
            // Prime the first chunk while the stump is still asleep.
            if (!Checked)
            {
                Checked=true;
                auto* Cue=CampScenery::Sound(TEXT("StumpScore"));
#if !UE_BUILD_SHIPPING
                if (FParse::Param(FCommandLine::Get(),TEXT("ForestScoreOnly"))) Cue=nullptr;
#endif
                // Older private packs still have the cello entry in
                // the third forest take. Keep the encounter playable.
                Entry=Cue?0.f:18.f;
                if (!Cue) Cue=CampScenery::Sound(TEXT("WhisperC"));
                if (Cue)
                {
                    Theme.Reset(Cue);
                    UGameplayStatics::PrimeSound(Cue);
                }
            }
            if (!Foe.Met || FVector::DistSquared2D(Listener.GetActorLocation(),Foe.Point)>=FMath::Square(Range)) continue;
            Nearby=true;
            if (Foe.Phase!=BladeRules::Retreat && Foe.Phase!=BladeRules::Nest) Active=true;
        }
        // A dodge or a step behind a tree can briefly clear the target.
        // Bridge that gap, but release on the actual defeat frame.
        if (Active) Grace=.95;
        else Grace=FMath::Max(0.,Grace-Dt);
        if (Nearby && Grace>0. && Theme.IsValid())
        {
            EndSkirmish(.4f);
            EndRest(.4f);
            EndWalk(.4f);
            const double Now=State.GetWorld()->GetTimeSeconds();
            if (!Fighting || (Now>=Replay && !Battle->IsPlaying()))
            {
                if (!Fighting)
                {
                    if (Music->IsPlaying()) Music->FadeOut(.39f,0.f);
                    Battle->Stop();
                    Battle->SetSound(Theme.Get());
                    Battle->SetVolumeMultiplier(.93f);
                    Fighting=true;
                }
                Battle->FadeIn(.26f,1.f,Entry);
                Replay=Now+FMath::Max(2.f,Theme->Duration-Entry-.15f);
                CAMP_LOG(Display,TEXT("STUMP_MUSIC start=%s slot=%d at=%.3f"),*Theme->GetName(),Listener.Slot,Now);
                FTitleMusic::Heard(Theme->GetName());
            }
            return;
        }
        EndFight();
        if (Scrap(State,Listener,Dt)) return;
        if (Rest(State,Listener)) return;
        if (Walk(State,Listener)) return;
        if (Music->IsPlaying()) return;
        Next-=Dt;
        if (Next>0) return;
        if (Bag.IsEmpty())
        {
            Bag={0,1,2,3};
            for (int I=3;I>0;--I) Bag.Swap(I,FMath::RandRange(0,I));
            if (Bag.Last()==Last) Bag.Swap(0,3);
        }
        Last=Bag.Pop();
        const FString Name=FString::Printf(TEXT("Whisper%c"),'A'+Last);
        Next=FMath::RandRange(6.f,16.f);
        if (auto* Wave=CampScenery::Sound(Name))
        {
            Music->SetSound(Wave);
            Music->SetVolumeMultiplier(.64f);
            Music->Play();
            CAMP_LOG(Display,TEXT("TRAIL_MUSIC track=%s duration=%.2f"),*Name,Wave->Duration);
            FTitleMusic::Heard(Name);
        }
    }
};

void ACampState::PlantTrail()
{
    using namespace CampScenery;
    const auto* Mode=GetWorld()->GetAuthGameMode<ACampMode>();
    if (Mode && Mode->bTitle) return;
    Gate(*this,false);
    Gate(*this,true);
    auto* Floor=Block(*this,TEXT("WhisperFloor"),TEXT("Cube"),Forest(0,0,-60),{149,149,1.2});
    Floor->SetCollisionResponseToChannel(ECC_Camera,ECR_Block);
    for (int I=0;I<4;++I)
        Block(*this,FName(*FString::Printf(TEXT("WhisperEdge_%d"),I)),TEXT("Cube"),
            Forest(0,0,400)+FRotator(0,I*90,0).Vector()*6000,I%2?FVector(121,.22,8):FVector(.22,121,8));
    Pines(*this);
    if (!Visible(*this)) return;
    Trail=MakeShared<FWhisperView>();
    if (auto* Surface=Shader(TEXT("M_WhisperFloor")))
    {
        Floor->SetHiddenInGame(false);
        Floor->SetMaterial(0,Surface);
    }
    else Shape(*this,TEXT("Cube"),Forest(0,0,-60),{149,149,1.2},TEXT("3c5b43"));
    ForestFloor(*this);
    if (GetWorld()->AllowAudioPlayback())
    {
        Trail->Music=NewObject<UAudioComponent>(this);
        Trail->Music->bAutoActivate=false;
        Trail->Music->bAllowSpatialization=false;
        Trail->Music->RegisterComponent();
        Trail->Battle=NewObject<UAudioComponent>(this);
        Trail->Battle->bAutoActivate=false;
        Trail->Battle->bAllowSpatialization=false;
        Trail->Battle->RegisterComponent();
        Trail->Skirmish=NewObject<UAudioComponent>(this);
        Trail->Skirmish->bAutoActivate=false;
        Trail->Skirmish->bAllowSpatialization=false;
        Trail->Skirmish->RegisterComponent();
        Trail->Hearth=NewObject<UAudioComponent>(this);
        Trail->Hearth->bAutoActivate=false;
        Trail->Hearth->bAllowSpatialization=false;
        Trail->Hearth->RegisterComponent();
        Trail->Stroll=NewObject<UAudioComponent>(this);
        Trail->Stroll->bAutoActivate=false;
        Trail->Stroll->bAllowSpatialization=false;
        Trail->Stroll->RegisterComponent();
        Trail->Breeze=Loop(*this,TEXT("leaves"),Forest(420,1800,792),.26f,9200,13000);
    }
}

void ACampState::UpdateTrail(float Dt)
{
    auto* PC=GetWorld()->GetFirstPlayerController();
    auto* Local=PC && PC->IsLocalController()?Cast<ACamper>(PC->GetPawn()):nullptr;
    const bool Wood=Local && Local->bInWood;
    if (Wood!=bWoodView)
    {
        bWoodView=Wood;
        ForestLight(Wood);
        // Load the trail and afterimage during travel. Otherwise their
        // first synchronous material loads can stall a parry or a roll.
        // A muted client renders them too. Release both on the way out.
        if (Trail)
        {
            Trail->SwordWake.Reset(Wood?CampScenery::Shader(TEXT("M_SwordWake")):nullptr);
            Trail->SwordEcho.Reset(Wood?CampScenery::Shader(TEXT("M_SwordEcho")):nullptr);
        }
        if (Trail && Trail->Music)
        {
            if (Wood)
            {
                Trail->PrepareCombat();
                Trail->Quick.Reset(Sound(TEXT("FightThorns")));
                Trail->Heavy.Reset(Sound(TEXT("FightBramble")));
                Trail->Log.Reset(Sound(TEXT("RestFire")));
                Trail->Road.Reset(Sound(TEXT("RoadHome")));
                for (auto* Song:{Trail->Quick.Get(),Trail->Heavy.Get(),Trail->Log.Get(),Trail->Road.Get()})
                    if (Song) UGameplayStatics::PrimeSound(Song);
                Trail->EndWalk(1.5f);
                Trail->Next=0;
            }
            else
            {
                Trail->EndFight();
                Trail->EndSkirmish(2.f);
                Trail->EndRest(2.f);
                // Leaving quickly after a win still gets the walking song.
                Trail->Owed=Local && Trail->Finished && !Trail->Strolled;
                Trail->Finished=false;
                Trail->Theme.Reset();
                Trail->Checked=false;
                Trail->CombatCues.Reset();
                Trail->Music->FadeOut(2.f,0.f);
            }
        }
        CAMP_LOG(Display,TEXT("TRAIL_VIEW owner=%d wood=%d"),Local?Local->Slot:0,int(Wood));
    }
    if (Wood && Trail) Trail->Score(*this,*Local,Dt);
    // The title screen shuffles the songs and nothing else plays there.
    if (const auto* Mode=GetWorld()->GetAuthGameMode<ACampMode>(); Mode && Mode->bTitle)
    {
        if (!TitleTunes && Visible(*this) && GetWorld()->AllowAudioPlayback()) TitleTunes=MakeShared<FTitleMusic>(*this);
        if (TitleTunes) TitleTunes->Update(Dt);
        return;
    }
    // Village daytime songs sit beside the trail's music and never overlap it.
    if (!DayTunes && Visible(*this) && GetWorld()->AllowAudioPlayback()) DayTunes=MakeShared<FDayMusic>(*this);
    // The walking song has the way back to itself. The band is down for this
    // listener until it ends, then rises as the song fades.
    if (Trail) Trail->WalkHome(Local,Wood,Opening.Active(),
        Local && (!Local->Chat.Brief.IsEmpty() || Story.Busy(Local->Slot)),Dt);
    const bool Walking=Trail && (Trail->Owed || (Trail->Stroll && Trail->Stroll->IsPlaying()));
    BandLevel=Trail && (Trail->Owed || Trail->Strolling)?0.f:FMath::FInterpConstantTo(BandLevel,1.f,Dt,.25f);
    if (DayTunes)
    {
        DayTunes->Held=Walking;
        DayTunes->Update(*this,Local,Dt);
    }
}
