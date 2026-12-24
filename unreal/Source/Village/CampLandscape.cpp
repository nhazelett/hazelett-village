#include "Camp.h"
#include "VillageSquare.h"
#include "CampScenery.h"
#include "Algo/AnyOf.h"
#include "TrailRules.h"
#include "ValleyScene.h"
#include "WheatFields.h"
#include "ValleyGuides.h"
#include "ValleyLife.h"
#include "Components/AudioComponent.h"
#include "Components/DirectionalLightComponent.h"
#include "Components/SkyLightComponent.h"
#include "Components/ExponentialHeightFogComponent.h"
#include "Components/InstancedStaticMeshComponent.h"
#include "Components/PointLightComponent.h"
#include "Engine/StaticMesh.h"
#include "Materials/MaterialInterface.h"
#include "Materials/MaterialInstanceDynamic.h"

namespace
{
using namespace CampScenery;
using FGroup=UInstancedStaticMeshComponent;

FVector North(double Degrees)
{
    return FRotator(0,Degrees,0).Vector();
}

FGroup* PlantBed(AActor& Owner,const TCHAR* Kind,int32 Distance=0,bool bShadow=false)
{
    if (!Model(Kind)) return nullptr;
    auto* M=NewObject<FGroup>(&Owner);
    M->SetCollisionProfileName(TEXT("NoCollision"));
    M->SetGenerateOverlapEvents(false);
    M->SetCanEverAffectNavigation(false);
    M->SetCastShadow(bShadow);
    Dress(*M,Kind);
    if (Distance) M->SetCullDistances(Distance-500,Distance);
    M->RegisterComponent();
    return M;
}

void Put(FGroup* M,FVector P,double A,FVector Scale)
{
    if (M) M->AddInstance(FTransform(FRotator(0,A,0),P,Scale));
}

UPointLightComponent* Light(AActor& Owner,FVector P,FLinearColor Tint,float Intensity,float Distance)
{
    auto* L=NewObject<UPointLightComponent>(&Owner);
    L->SetMobility(EComponentMobility::Movable);
    L->SetWorldLocation(P);
    L->SetLightColor(Tint);
    L->SetIntensity(Intensity);
    L->SetAttenuationRadius(Distance);
    L->SetCastShadows(false);
    L->RegisterComponent();
    return L;
}

void Grove(ACampState& Owner)
{
    FRandomStream Seed(7432);
    auto R=[&](double A,double B){ return Seed.FRandRange(A,B); };
    FGroup* Grass=PlantBed(Owner,TEXT("Grass"),2900);
    FGroup* Back=PlantBed(Owner,TEXT("Bents"),4660);
    FGroup* Sorrel=PlantBed(Owner,TEXT("Sorrel"),2000);
    FGroup* Daisy=PlantBed(Owner,TEXT("Daisies"),2240);
    FGroup* Violet=PlantBed(Owner,TEXT("Violets"),2240);
    FGroup* Loose=PlantBed(Owner,TEXT("Shingle"),2020);
    FGroup* Leaf=PlantBed(Owner,TEXT("LeafLitter"),2410);
    FGroup* Shrub=PlantBed(Owner,TEXT("bush_wild"),2850,true);
    const auto& Land=FVillagePlan::Get();
    const auto& Hunting=FHuntRules::Get();
    const auto* Plot=FStoryBook::Get().Task(TEXT("sow_pouch"));
    auto TrailClearing=[&](const FVector& P)
    {
        if (!Hunting.Valid || !FStoryBook::Get().Days.Contains(4)) return false;
        if (FVector::DistSquared2D(P,Hunting.Post())<FMath::Square(211.)) return true;
        for (int I=1;I<Hunting.Prints.Num();++I)
            if (FMath::PointDistToSegmentSquared(P,Hunting.Prints[I-1],Hunting.Prints[I])<FMath::Square(84.))
                return true;
        for (const auto& Kind:Hunting.Kinds)
            if (!Kind.Wood && FVector::DistSquared2D(P,Kind.Nest)<FMath::Square(90.)) return true;
        return false;
    };
    const auto* Pavilion=Land.Lots.Find(TEXT("pavilion"));
    const auto Stage=Pavilion?VillageSquare::Orchestra(*Pavilion):Land.Centre;
    // The bend and two cart tracks follow the dirt shader, in centimetres.
    for (int32 I=0;I<=34-FMath::FloorToInt(Land.West/92.)+2;++I)
        for (int32 Y=-34;Y<=34;++Y)
        {
            // Draw the old clearing first, then extend the verge west.
            const int32 X=I<=68?I-34:34-I;
            const FVector P(X*92+R(-29,29),Y*92+R(-29,29),0);
            const double Track=FMath::Abs(P.X-50*FMath::Sin(P.Y*.0038));
            const double Road=FMath::Max(Track-166.,100.-P.Y);
            const double Lane=P.X<0. && P.X>Land.Centre.X-Land.Reserve.X?
                FMath::Abs(P.Y-Land.LaneY(P.X))-Land.Road*.5:DBL_MAX;
            const double Edge=FMath::Min3(FVector2D(P.X*.98,P.Y*1.10).Size()-520.,Road,Lane);
            if (Edge<16+R(-34,41))
            {
                if (R(0,1)<.22) Put(Loose,P,R(0,360),FVector(R(.61,1.29)));
                if (Edge>-90 && R(0,1)<.14) Put(Leaf,P,R(0,360),FVector(R(.65,1.15)));
                continue;
            }
            const double Patch=FMath::Cos(P.X*.011+P.Y*.014)+FMath::Sin(P.X*.023-P.Y*.003);
            const bool InField=Plot && (Plot->Place.Near(P) || Grain::Fields[0].Contains({P.X*.01,P.Y*.01},.35));
            const bool Village=Land.Inside(P) || (Pavilion && FVector::DistSquared2D(P,Stage)<FMath::Square(754.));
            const bool Trodden=TrailClearing(P);
            const bool TrackBed=InField || Village || Trodden;
            const double Wild=InField?.012:Village?.21:1.;
            const double H=(R(.68,1.19)+.154*Patch)*(InField?.017:Trodden?.05:TrackBed?.14:1.);
            // Consume every random value in the original order. Moving a
            // lesson must not reseed the surrounding trees and shrubs.
            Put(Grass,P,R(0,360),{R(1.03,1.44),R(.98,1.27),H*.91});
            if (Back && Edge>97.) Put(Back,P,R(0,360),{1.46,1.27,.746*H});
            if (Patch>.45 && R(0,1)<.50) Put(Sorrel,P,R(0,360),FVector(R(.85,1.36)*Wild));
            if (R(0,1)<.145) Put(Patch<.3?Daisy:Violet,P,R(0,360),FVector(R(.68,1.42)*Wild));
            if (Edge>125 && R(0,1)<.026) Put(Shrub,P,R(0,360),FVector(R(.73,1.35)*(TrackBed?.01:1.)));
            if (R(0,1)<.054) Put(Leaf,P,R(0,360),FVector(R(.78,1.25)));
        }

    // These form the temporary edge of the tutorial. Remove just this
    // layer when the valley opens, keeping the grass and village lane.
    TInlineComponentArray<UStaticMeshComponent*> Kept(&Owner);
    // Put a visible gate on the wall at the end of the wagon road. The
    // trail marker remains on the near side for Wren's forest lesson.
    auto Rail=[&](double X,double Y,double Z,double A,double B,double C,const TCHAR* Hue,double Pitch=0.)
    {
        Shape(Owner,TEXT("Cube"),{X,2987.+Y,Z},FVector(A,B,C)*.01,Hue,FRotator(Pitch,0,0));
    };
    for (int Side:{-1,1})
    {
        Rail(Side*178,0,67,18,18,134,TEXT("664029"));
        Rail(Side*178,0,132,23,23,10,TEXT("8e5d3b"));
        Rail(Side*178,0,140,16,16,7,TEXT("aa7846"));
        for (int W:{9,157}) Rail(Side*W,0,73,13,11,98,TEXT("875333"));
        Rail(Side*83,5,72,169,8,9,TEXT("875333"),-Side*25.);
        for (int Z:{36,74,112})
        {
            Rail(Side*83,-3,Z,160,9,13,Z==74?TEXT("a36b3c"):TEXT("a87544"));
            Rail(Side*83,-3,Z+6,160,9,2,TEXT("cc9558"));
            if (Z!=74)
            {
                Rail(Side*159,-9,Z,45,4,7,TEXT("3f3b32"));
                for (int Peg:{142,156}) Rail(Side*Peg,-12,Z,3,2,3,TEXT("dfa561"));
            }
        }
    }
    Rail(0,-10,111,57,5,7,TEXT("554135"));
    for (int Side:{-1,1}) Rail(Side*13,-12,111,5,5,14,TEXT("c8934e"));
    FGroup* Oak=PlantBed(Owner,TEXT("oak"),0,true);
    FGroup* Bluff=PlantBed(Owner,TEXT("rock_stack"));
    FGroup* Fir=PlantBed(Owner,TEXT("forest_spruce"));
    for (int32 I=0;I<91;++I)
    {
        const double A=I*360./91+R(-1.7,1.7);
        const FVector Axis=North(A);
        const double Boundary=3000/FMath::Max(FMath::Abs(Axis.X),FMath::Abs(Axis.Y));
        const FVector At=Axis*(Boundary+R(8,490));
        if ((At.Y>0 && FMath::Abs(At.X)<240) || (At.X<=-2999 && FMath::Abs(At.Y)<3000)) continue;
        const double K=R(.82,1.68);
        if (I%7==0) Put(Oak,At,A,FVector(K*.67));
        else if (Fir) Put(Fir,At-FVector(0,0,35),A,FVector(K*.84));
        else Shape(Owner,TEXT("Cone"),At+FVector(0,0,380),{3.5,3.5,8},TEXT("235344"));
        Put(Bluff,Axis*(Boundary+R(75,252))-FVector(0,0,45),A,{R(1.6,3.1),R(1.2,2.1),R(1.2,2.6)});
    }
    auto Thicket=[&](FVector At)
    {
        const double Height=R(.78,1.35),A=R(0.,360.);
        if (Fir) Put(Fir,At-FVector(0,0,31),A,FVector(Height));
        else Shape(Owner,TEXT("Cone"),At+FVector(0,0,380),{3.5,3.5,8},TEXT("235344"));
        if (R(0,1)<.4) Put(Bluff,At-FVector(0,0,45),A,{R(1.5,2.6),R(1.1,2.1),R(1.2,2.1)});
    };
    for (double Y=-3200;Y<3300;Y+=180.) Thicket({Land.West-R(35,420),Y,0});
    for (double X=Land.West;X< -2800;X+=190.)
        for (double Side:{-1.,1.}) Thicket({X+R(-61,61),Side*R(3050,3460),0});
    // Leave enough space for private plots and an uninterrupted view
    // between the two clearings. Trees here are scenery, never collision.
    for (double X=Land.Entrance()+450;X< -3240;X+=390.)
        for (double Side:{-1.,1.})
        {
            auto Point=FVector(X+R(-148,148),Land.Centre.Y+Side*R(654,1340),0);
            // Ambrose's tortoise, Ezgi's wagon and the balloon all come this way.
            struct FWay { FVector From,To; double Room; };
            const FWay Ways[]={{{-3150,-1460,0},{-4980,-1460,0},695},{{-5700,-1020,0},{-5000,-1020,0},290},
                {{-4300,1150,0},{-5480,690,0},430},{{-5420,-660,0},{-4900,-1300,0},200}};
            auto Blocks=[&](const FWay& Way){ return FMath::PointDistToSegment(Point,Way.From,Way.To)<Way.Room; };
            // The second row of trees is separate from the ground cover.
            // Clear a full ring around the practice target, including the
            // shoulder camera, without changing the random stream.
            auto Crowded=[&]()
            {
                return Algo::AnyOf(Ways,Blocks) ||
                    (Hunting.Valid && FVector::DistSquared2D(Point,Hunting.Post())<FMath::Square(562.)) ||
                    (Pavilion && FVector::DistSquared2D(Point,Stage)<FMath::Square(995.));
            };
            for (int32 Try=0;Try<17 && Crowded();++Try) Point.Y+=Side*130.;
            Put(R(.0,1.)<.28?Oak:Fir,Point, R(0,360),FVector(R(.43,.79)));
        }
    for (int X:{-246,0,215}) Thicket({double(X),3512.+FMath::Abs(X)*.6,0});
    if (Model(TEXT("Skyline")))
    {
        const auto Centre=FVector((Land.West+2990)*.5,0,0);
        auto* Hills=Piece(Owner,TEXT("Skyline"),FTransform(FQuat::Identity,Centre,
            FVector((2990.-Land.West)/5800.,1.,1.)));
        Hills->SetCastShadow(false);
    }
    TInlineComponentArray<UStaticMeshComponent*> Planted(&Owner);
    for(auto* Part:Planted)if(!Kept.Contains(Part))Owner.TutorialBorder.Add(Part);
}

struct FRoadLamp
{
    FString Step;
    TArray<UStaticMeshComponent*> Dark,Footing;
    UStaticMeshComponent* Lit=nullptr;
    bool Bare=false;
    UPointLightComponent* Glow=nullptr;
    TArray<UStaticMeshComponent*> Flies;
};
}

struct FCampLandscape
{
    TArray<UStaticMeshComponent*> Sparks;
    TArray<FRoadLamp> Lamps;
    UPointLightComponent* Fire=nullptr;
    UMaterialInstanceDynamic* Dome=nullptr;
    UStaticMeshComponent* SkyShell=nullptr;
    UDirectionalLightComponent *Sun=nullptr,*Fill=nullptr;
    USkyLightComponent* Ambient=nullptr;
    UExponentialHeightFogComponent* Mist=nullptr;
    UStaticMeshComponent* Horizon=nullptr;
    UMaterialInstanceDynamic* Firmament=nullptr;
    TArray<UPointLightComponent*> Glow;
    bool MovingSky=false;
    double LastUpdate=-1.;
    float Lanterns=0.f;
    float Night=0;
    bool Quiet=false;
    UAudioComponent *Crackle=nullptr,*Leaves=nullptr;
    float Time=0;
};

void ACampState::Plant()
{
    using namespace CampScenery;
    const auto& Plan=FVillagePlan::Get();
    const auto Mid=FVector((2990.+Plan.West)*.5,0,0);
    const double Width=2990.-Plan.West;
    const auto Extent=FVector(Width*.01+44,104,1.2);
    auto* Floor=Block(*this,TEXT("GlenFloor"),TEXT("Cube"),Mid-FVector(0,0,60),Extent);
    GlenSurface=Floor;
    Floor->SetCollisionResponseToChannel(ECC_Camera,ECR_Block);
    for (int I=0;I<4;++I)
        TutorialBorder.Add(Block(*this,FName(*FString::Printf(TEXT("GlenEdge_%d"),I)),TEXT("Cube"),
            Mid+North(I*90)*(I%2?2990:Width*.5)+FVector(0,0,400),
            I%2?FVector(Width*.01+.2,.2,8):FVector(.2,60,8)));
    Block(*this,TEXT("HearthStones"),TEXT("Cylinder"),{0,0,39},{1.81,1.81,.78});
    Block(*this,TEXT("MusicianSeatA"),TEXT("Cylinder"),{264,-100,66},{1.04,1.04,1.32});
    Block(*this,TEXT("MusicianSeatB"),TEXT("Cylinder"),{264,48,66},{1.04,1.04,1.32});
    for (const auto& Lamp:FVillagePlan::Get().Lamps)
        if (const auto* Task=FStoryBook::Get().Task(Lamp.Key))
            Block(*this,FName(*Lamp.Key),TEXT("Cylinder"),Task->Place.Point+FVector(0,0,125),{.418,.418,2.5});
    if (!Visible(*this)) return;
    Landscape=MakeShared<FCampLandscape>();
    auto* Lane=Shader(TEXT("M_GlenLane"));
    if (auto* Glen=Lane?Lane:Shader(TEXT("M_Glen")))
    {
        Floor->SetMaterial(0,Glen);
        Floor->SetHiddenInGame(false);
    }
    else
    {
        GroundShape(*Floor,TEXT("719450"));
        Floor->SetHiddenInGame(false);
    }
    auto* Sky=Shader(TEXT("M_ChapterSky"));
    if (!Sky) Sky=Shader(TEXT("M_LastLight"));
    if (Sky)
    {
        auto* Dome=Shape(*this,TEXT("Sphere"),FVector::ZeroVector,FVector(620),TEXT("90b7dc"),FRotator::ZeroRotator,false);
        Landscape->Dome=Dome->CreateDynamicMaterialInstance(0,Sky);
        Landscape->SkyShell=Dome;
    }
    Grove(*this);
    VillageLane(*this,Lane!=nullptr);
    for (const auto& Lamp:FVillagePlan::Get().Lamps)
    {
        const auto* Task=FStoryBook::Get().Task(Lamp.Key);
        if (!Task) continue;
        const auto P=Task->Place.Point;
        auto& L=Landscape->Lamps.AddDefaulted_GetRef();
        L.Step=Lamp.Key;
        L.Bare=!Model(TEXT("lantern_post"));
        // The old posts have worked loose. Stone at the foot sets them straight.
        const FQuat Slant=FRotator(0,Lamp.Value,0).Quaternion()*
            (L.Bare?FQuat::Identity:FRotator(-5,0,7).Quaternion());
        auto Timber=[&](FVector Offset,FVector Size,const TCHAR* Colour,double Pitch=0.)
        {
            auto* M=Shape(*this,TEXT("Cube"),P+Slant.RotateVector(Offset),Size*.01,Colour,
                (Slant*FRotator(Pitch,0,0).Quaternion()).Rotator());
            L.Dark.Add(M);
            Lanterns.Add(M);
        };
        Timber({0,0,121},{17,17,242},TEXT("69432d"));
        Timber({16,0,237},{74,14,13},TEXT("885735"));
        Timber({16,0,219},{45,11,10},TEXT("795734"),47);
        for (double Z:{23.,33.,201.,208.}) Timber({0,0,Z},{19,19,5},TEXT("ba8952"));
        Timber({0,0,247},{22,22,5},TEXT("b27946"));
        for (int I=0;I<7;++I)
        {
            const double Turn=I*UE_TWO_PI/7+Lamp.Value;
            auto* Rock=Shape(*this,TEXT("Sphere"),P+FVector(FMath::Cos(Turn)*24,FMath::Sin(Turn)*24,6.+I%3*2),
                {.25+.03*(I%3),.21,.19+.03*(I%2)},I%2?TEXT("8a8f92"):TEXT("73797d"),FRotator(8,51*I,0));
            L.Footing.Add(Rock);
            Lanterns.Add(Rock);
        }
        const auto Centre=P+North(Lamp.Value)*37+FVector(0,0,216);
        L.Lit=!L.Bare?Piece(*this,TEXT("lantern_post"),FTransform(FRotator(0,Lamp.Value,0),P)):
            Shape(*this,TEXT("Sphere"),Centre,FVector(.38),TEXT("ffab29"));
        Lanterns.Add(L.Lit);
        L.Glow=Light(*this,Centre,FLinearColor(1,.49f,.13f),960,386);
        for (int I=0;I<9;++I)
        {
            auto* Bug=Shape(*this,TEXT("Sphere"),Centre,FVector(.012),TEXT("fff487"),FRotator::ZeroRotator,false);
            if (auto* Spark=Shader(TEXT("M_Ember"))) Bug->SetMaterial(0,Spark);
            Bug->SetMobility(EComponentMobility::Movable);
            L.Flies.Add(Bug);
        }
    }
    if (Model(TEXT("hearth_pit_2_ring")))
        Piece(*this,TEXT("hearth_pit_2_ring"),FTransform::Identity);
    else
        for (int I=0;I<16;++I)
            Shape(*this,TEXT("Sphere"),North(I*22.5)*91,{.42,.42,.5},TEXT("796b5c"));
    auto* Flame=Shader(TEXT("M_Ember"));
    FRandomStream R(647);
    for (int I=0;I<17;++I)
    {
        const double H=R.FRandRange(28,56)+(I<5?22:0);
        const double W=R.FRandRange(.138,.29);
        const auto Axis=North(I*137.);
        const auto P=Axis*(I<5?11:32)+FVector(0,0,21+H*.5);
        auto* Tongue=Shape(*this,TEXT("Cone"),P,{W,W,H*.01},I%2?TEXT("ff771b"):TEXT("ffba2d"),
            FRotator(R.FRandRange(-12,16),I*137,0),false);
        if (Flame) Tongue->SetMaterial(0,Flame);
    }
    for (int I=0;I<14;++I)
    {
        auto* Spark=Shape(*this,TEXT("Sphere"),{0,0,66},FVector(.014),TEXT("ff9c45"),FRotator::ZeroRotator,false);
        if (Flame) Spark->SetMaterial(0,Flame);
        Spark->SetBoundsScale(15);
        Landscape->Sparks.Add(Spark);
    }

    auto* Sun=NewObject<UDirectionalLightComponent>(this);
    Sun->SetMobility(EComponentMobility::Movable);
    Sun->SetWorldRotation(FRotator(-27,-146,0));
    Sun->SetLightColor(FLinearColor(1,.797f,.548f));
    Sun->SetIntensity(3.69f);
    Sun->SetForwardShadingPriority(2);
    Sun->RegisterComponent();
    auto* Fill=NewObject<UDirectionalLightComponent>(this);
    Fill->SetMobility(EComponentMobility::Movable);
    Fill->SetWorldRotation(FRotator(-42,21,0));
    Fill->SetCastShadows(false);
    Fill->SetLightColor(FLinearColor(.79f,.887f,1));
    Fill->SetIntensity(2.1f);
    Fill->SetAtmosphereSunLight(false);
    Fill->RegisterComponent();

    auto* SkyLight=NewObject<USkyLightComponent>(this);
    SkyLight->SetMobility(EComponentMobility::Movable);
    SkyLight->SkyDistanceThreshold=15400;
    SkyLight->SetLowerHemisphereColor(FLinearColor(.21f,.16f,.095f));
    SkyLight->SetCastShadows(false);
    SkyLight->SetIntensity(.59f);
    SkyLight->RegisterComponent();
    auto* Mist=NewObject<UExponentialHeightFogComponent>(this);
    Mist->SetMobility(EComponentMobility::Movable);
    Mist->SetFogInscatteringColor(FLinearColor(.49f,.518f,.536f));
    Mist->SetFogDensity(.12f);
    Mist->SetFogHeightFalloff(.109f);
    Mist->SetStartDistance(786.f);
    // Keep the entire treeline in the mist when looking down the village lane.
    Mist->SetFogCutoffDistance(19600.f);
    Mist->SetFogMaxOpacity(.587f);
    Mist->RegisterComponent();
    Landscape->Sun=Sun;
    Landscape->Fill=Fill;
    Landscape->Ambient=SkyLight;
    Landscape->Mist=Mist;
    Landscape->Fire=Light(*this,{0,0,123},FLinearColor(1,.32f,.063f),3500,765);
    Landscape->Crackle=Loop(*this,TEXT("hearth"),{0,0,49},.315f,170,1310);
    Landscape->Leaves=Loop(*this,TEXT("leaves"),{790,-1860,675},.093f,3620,6400);
}

void ACampState::OpenValley()
{
    if(Valley || !GlenSurface || !Field.bOpen)return;
    using namespace CampScenery;
    Valley=MakeShared<FValleyScene>();
    Valley->Build(*this);
    GlenSurface->SetWorldTransform(FTransform(FQuat::Identity,
        FVector((Vale::GlenWest+Vale::GlenEast)*50.,0,-60),FVector(Vale::GlenEast-Vale::GlenWest,Vale::GlenSide*2.,1.2)));
    for(auto* Part:TutorialBorder)if(Part)Part->DestroyComponent();
    TutorialBorder.Reset();
    // Beyond the high ridges the terrain mesh ends. Leave the whole
    // valley walkable but catch a swimmer following a creek past its source.
    constexpr double Rim=Vale::Extent;
    for(int I=0;I<4;++I)
        Block(*this,FName(*FString::Printf(TEXT("OuterRidge_%d"),I)),TEXT("Cube"),
            North(I*90)*(Rim*100.)+FVector(0,0,20000),
            I%2?FVector(2*Rim+1.,.5,600):FVector(.5,2*Rim+1.,600));
    if(!Landscape)return;
    if(auto* SkyMaterial=Shader(TEXT("M_ValeSky")))
    {
        auto* Canopy=Shape(*this,TEXT("Cube"),FVector::ZeroVector,FVector(16400.),
            TEXT("617799"),FRotator::ZeroRotator,false);
        Canopy->SetVisibility(false);
        Landscape->Horizon=Canopy;
        Landscape->Firmament=Canopy->CreateDynamicMaterialInstance(0,SkyMaterial);
        for(const auto& Pole:Vale::Boards())
        {
            auto* Lamp=Light(*this,ValeView::Land(Pole.Site,3.21),{1,.483f,.135f},0,675);
            Lamp->MaxDrawDistance=5100.f;
            Landscape->Glow.Add(Lamp);
        }
    }
    ForestLight(bWoodView);
}

void ACampState::SetNight(float Amount)
{
    if (!Landscape || Landscape->Night==Amount || (Valley && Landscape->MovingSky)) return;
    auto& L=*Landscape;
    L.Night=Amount;
    if (L.Dome) L.Dome->SetScalarParameterValue(TEXT("Night"),Amount);
    auto Tint=[Amount](FLinearColor A,FLinearColor B) { return FMath::Lerp(A,B,Amount); };
    L.Sun->SetLightColor(Tint({1,.797f,.548f},{.328f,.468f,1}));
    L.Sun->SetIntensity(FMath::Lerp(3.69f,1.74f,Amount));
    L.Fill->SetLightColor(Tint({.79f,.887f,1},{.431f,.543f,1}));
    L.Fill->SetIntensity(FMath::Lerp(2.1f,.657f,Amount));
    L.Ambient->SetIntensity(FMath::Lerp(.59f,.157f,Amount));
    L.Mist->SetFogInscatteringColor(Tint({.49f,.518f,.536f},{.049f,.071f,.15f}));
    if (Story.Day && !Opening.Active() && !bWoodView)
    {
        // Each chapter moves the sun only at a story beat.
        const bool Gold=Story.Phase==FFamilyStory::Dusk || Story.WaitingForWagon();
        L.Sun->SetWorldRotation(FRotator(Gold?-11.f:-27.f-Amount*12.f,-146.f+Amount*90.f,0));
        if (Gold)
        {
            L.Sun->SetLightColor({1,.45f,.17f});
            L.Mist->SetFogInscatteringColor({.59f,.31f,.16f});
        }
    }
}

void ACampState::ForestLight(bool Wood)
{
    if (!Landscape) return;
    auto& L=*Landscape;
    if (L.SkyShell) L.SkyShell->SetWorldLocation(Wood?FVector(TrailRules::Offset,bDeepView?DeepWood::MidY:0,0):FVector::ZeroVector);
    if(L.SkyShell)L.SkyShell->SetWorldScale3D(FVector(!Wood && Valley?8470.:620.));
    L.Mist->SetFogCutoffDistance(!Wood && Valley?367000.f:19600.f);
    L.Mist->SetFogDensity(Wood?.47f:Valley?.034f:.12f);
    L.Mist->SetFogHeightFalloff(Wood?.28f:.109f);
    L.Mist->SetStartDistance(Wood?420.f:786.f);
    L.Mist->SetFogMaxOpacity(Wood?.97f:Valley?.919f:.587f);
    if (!Wood)
    {
        L.Night=-1;
        SetNight(0);
        return;
    }
    if (L.Dome) L.Dome->SetScalarParameterValue(TEXT("Night"),.67f);
    L.Sun->SetIntensity(2.61f);
    L.Sun->SetLightColor({.78f,.91f,1.f});
    L.Fill->SetIntensity(.84f);
    L.Fill->SetLightColor({.58f,.82f,1.f});
    L.Ambient->SetIntensity(.36f);
    L.Mist->SetFogInscatteringColor({.145f,.257f,.295f});
}

namespace
{
void ValleyLight(ACampState& State,FCampLandscape& L,bool Active)
{
    if(!L.Firmament || !L.Horizon || !State.Valley)return;
    const bool Switched=L.MovingSky!=Active;
    if(Switched)
    {
        L.MovingSky=Active;
        L.Horizon->SetVisibility(Active);
        if(!Active && State.Valley->Billows)State.Valley->Billows->SetVisibility(false);
        if(L.SkyShell)L.SkyShell->SetVisibility(!Active);
        if(!Active)
        {
            L.Mist->SetFogDensity(.034f);
            L.Sun->SetWorldRotation(FRotator(-27,-146,0));
            L.Fill->SetWorldRotation(FRotator(-42,21,0));
            L.Ambient->SetLightColor(FLinearColor::White);
            for(auto* Beam:L.Glow)Beam->SetIntensity(0.f);
            if(State.Valley->Reflect)State.Valley->Reflect->SetScalarParameterValue(TEXT("Night"),0.f);
            if(State.Valley->Rapids)State.Valley->Rapids->SetScalarParameterValue(TEXT("Night"),0.f);
            if(State.Valley->Backdrop)State.Valley->Backdrop->SetScalarParameterValue(TEXT("Night"),0.f);
        }
    }
    if(!Active)return;
    const double Now=State.ValleySeconds();
    if(!Switched && Now>=L.LastUpdate && Now-L.LastUpdate<.042)return;
    L.LastUpdate=Now;
    L.Night=-1.f; // The Homecoming replay can own the first frame of its cue.
    const auto Cycle=ValeLife::Sky(Now);
    const float Night=Cycle.Night,Dusk=Cycle.Dusk;
    const double Arc=2.*UE_DOUBLE_PI*Cycle.Phase;
    const FVector East(-.384,.923,0.);
    const FVector Northward(.923,.384,0.);
    const auto Orbit=[&](double Angle,double High)
    {
        auto Peak=Northward*FMath::Sqrt(1.-High*High)+FVector::UpVector*High;
        return (East*FMath::Cos(Angle)+Peak*FMath::Sin(Angle)).GetSafeNormal();
    };
    const FVector Sun=Orbit(Arc,.83),Moon=Orbit(Arc-UE_DOUBLE_PI,.54);
    const float Scroll=FMath::Fmod(Now,43200.);
    for(auto* Material:{L.Firmament,State.Valley->Reflect,State.Valley->Rapids})
    {
        if(!Material)continue;
        Material->SetScalarParameterValue(TEXT("ValeTime"),Scroll);
        Material->SetScalarParameterValue(TEXT("Night"),Night);
        Material->SetScalarParameterValue(TEXT("Dusk"),Dusk);
        Material->SetVectorParameterValue(TEXT("Solar"),FLinearColor(Sun.X,Sun.Y,Sun.Z));
        Material->SetVectorParameterValue(TEXT("Lunar"),FLinearColor(Moon.X,Moon.Y,Moon.Z));
    }
    if(auto* Clouds=State.Valley->Billows)
    {
        const bool Present=Night<.695f;
        if(Present!=Clouds->IsVisible())Clouds->SetVisibility(Present);
        if(Present && State.Valley->Vapour)
        {
            // One slow drift every four local hours. The material collapses
            // each group toward its own base as thinner air returns at dusk.
            const double Spin=Scroll*(2.*UE_DOUBLE_PI/14400.);
            Clouds->SetWorldRotation(FQuat(FVector::UpVector,Spin));
            auto* Veil=State.Valley->Vapour;
            Veil->SetVectorParameterValue(TEXT("Wind"),FLinearColor(FMath::Cos(Spin),FMath::Sin(Spin),0.));
            Veil->SetVectorParameterValue(TEXT("Solar"),FLinearColor(Sun.X,Sun.Y,Sun.Z));
            Veil->SetScalarParameterValue(TEXT("Night"),Night);
            Veil->SetScalarParameterValue(TEXT("Dusk"),Dusk);
        }
    }
    L.Firmament->SetScalarParameterValue(TEXT("Spin"),float(Scroll*(2.*UE_DOUBLE_PI/4320.)));
    if(State.Valley->Backdrop)State.Valley->Backdrop->SetScalarParameterValue(TEXT("Night"),Night);

    auto Tint=[&](FLinearColor Day,FLinearColor Setting,FLinearColor Evening)
    {
        return FMath::Lerp(FMath::Lerp(Day,Setting,Dusk),Evening,Night);
    };
    auto Strength=[&](float Day,float Setting,float Evening)
    {
        return FMath::Lerp(FMath::Lerp(Day,Setting,Dusk),Evening,Night);
    };
    // At the horizon keep shadows grazing, without flipping the light by
    // 180 degrees when sunlight and moonlight trade places.
    FVector Key=FMath::Lerp(Sun,Moon,double(Night))+Northward*(.54*Night*(1.-Night)*4.);
    Key.Z=FMath::Max(.32,Key.Z);
    L.Sun->SetWorldRotation((-Key).Rotation());
    L.Sun->SetIntensity(Strength(3.56f,2.59f,1.46f));
    L.Sun->SetLightColor(Tint({1,.832f,.626f},{1,.424f,.203f},{.362f,.51f,1}));
    L.Fill->SetWorldRotation(FRotator(-41.,Key.Rotation().Yaw-26.,0));
    L.Fill->SetIntensity(Strength(2.03f,1.55f,.849f));
    L.Fill->SetLightColor(Tint({.79f,.887f,1},{.858f,.654f,.934f},{.473f,.594f,1.f}));
    L.Mist->SetFogDensity(Strength(.0238f,.0275f,.027f));
    L.Mist->SetFogInscatteringColor(Tint({.392f,.491f,.622f},{.49f,.226f,.192f},{.028f,.048f,.123f}));
    L.Ambient->SetIntensity(Strength(.59f,.433f,.236f));
    L.Ambient->SetLightColor(Tint({1,1,1},{1,.82f,.864f},{.548f,.664f,1.f}));
    const float Lamp=FMath::Clamp((Dusk*.67f+Night)*1.15f,0.f,1.f);
    if(Switched || FMath::Abs(Lamp-L.Lanterns)>.026f)
    {
        for(auto* Beam:L.Glow)Beam->SetIntensity(2650.f*Lamp);
        L.Lanterns=Lamp;
    }
}
}

void ACampState::Weather(float Dt)
{
    if(Valley)Valley->Visit(*this);
    if (!Landscape) return;
    auto& L=*Landscape;
    const bool Quiet=Chapter && Chapter->Watching;
    ValleyLight(*this,L,!Quiet && !bWoodView);
    if (L.Quiet!=Quiet)
    {
        L.Quiet=Quiet;
        if (L.Crackle) L.Crackle->SetVolumeMultiplier(Quiet?.132f:.315f);
        if (L.Leaves) L.Leaves->SetVolumeMultiplier(Quiet?.064f:.093f);
    }
    L.Time+=Dt;
    const double T=L.Time;
    for (auto& Lamp:L.Lamps)
    {
        const bool Lit=Story.Day!=1 || Story.Done(*Lamp.Step);
        Lamp.Glow->SetVisibility(Lit);
        Lamp.Lit->SetVisibility(Lit);
        for (auto* Rock:Lamp.Footing) Rock->SetVisibility(Lit);
        for (auto* Post:Lamp.Dark) Post->SetVisibility(!Lit || Lamp.Bare);
        const bool Dance=Lit && !Lamp.Lit->bHiddenInGame && Story.Campaign() && !bWoodView;
        for (int32 I=0;I<Lamp.Flies.Num();++I)
        {
            auto* Fly=Lamp.Flies[I];
            Fly->SetVisibility(Dance);
            if (!Dance) continue;
            const double A=T*(.61+I*.053)+I*2.4;
            Fly->SetWorldLocation(Lamp.Glow->GetComponentLocation()+
                FVector(71*FMath::Cos(A),95*FMath::Sin(A*1.1),-42+63*FMath::Sin(A*1.72)));
        }
    }
    L.Fire->SetIntensity(Story.WaitingForWagon() && !Story.Done(TEXT("feed_fire"))?730:3410+262*FMath::Sin(7.74*T)+133*FMath::Sin(12.42*T)+167*FMath::Cos(T*4.23));
    // A close lens in the column of hot air turns a single spark into a large
    // orange disc. Keep embers in the wide shots and out of the portraits.
    const bool ShowSparks=!Quiet || !Chapter->CloseToFire;
    for (int32 I=0;I<L.Sparks.Num();++I)
    {
        L.Sparks[I]->SetVisibility(ShowSparks);
        if (!ShowSparks) continue;
        const double Phase=FMath::Frac(T*(.36+.055*(I%6))+.174*I);
        const FVector D=North(I*137.8+Phase*71.);
        const FVector P=D*(18+16*FMath::Sin(11*Phase+I))+FVector(32*Phase,0,42+146*Phase);
        const double Radius=.012*FMath::Sin(PI*Phase)+.001;
        L.Sparks[I]->SetWorldTransform(FTransform(FQuat::Identity,P,FVector(Radius,Radius,Radius*1.8)));
    }
}
