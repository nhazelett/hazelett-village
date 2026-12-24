#include "Camp.h"
#include "VillageSquare.h"
#include "VillageCanvas.h"
#include "CanvasItem.h"
#include "Fonts/FontMeasure.h"
#include "Framework/Application/SlateApplication.h"
#include "CampScenery.h"
#include "Components/InstancedStaticMeshComponent.h"
#include "Components/PointLightComponent.h"
#include "Components/TextRenderComponent.h"
#include "Engine/Canvas.h"
#include "Engine/Engine.h"
#include "Engine/StaticMesh.h"
#include "GameFramework/PlayerController.h"

namespace
{
using namespace CampScenery;

// The public block build also needs a path without the private terrain.
struct FChalk
{
    UInstancedStaticMeshComponent* Mesh;
    FChalk(AActor& Owner,const TCHAR* Hue)
    {
        Mesh=NewObject<UInstancedStaticMeshComponent>(&Owner);
        Mesh->SetCollisionProfileName(TEXT("NoCollision"));
        Mesh->SetGenerateOverlapEvents(false);
        Mesh->SetCanEverAffectNavigation(false);
        GroundShape(*Mesh,Hue);
        Mesh->SetStaticMesh(LoadObject<UStaticMesh>(nullptr,TEXT("/Engine/BasicShapes/Cylinder.Cylinder")));
        Mesh->SetCastShadow(false);
        Mesh->RegisterComponent();
    }
    void Dab(double X,double Y,double Z,double W,double H,double Yaw=0)
    {
        Mesh->AddInstance(FTransform(FRotator(0,Yaw,0),FVector(X,Y,Z-.46),FVector(.01*W,.01*H,.0092)));
    }
};

void Waymark(AActor& Owner,FVector Foot)
{
    auto Beam=[&](FVector Offset,FVector Size,const TCHAR* Ink,double Tilt=0.)
    {
        Shape(Owner,TEXT("Cube"),Foot+Offset,Size*.01,Ink,FRotator(0,0,Tilt));
    };
    Beam({0,0,117},{18,18,234},TEXT("714226"));
    Beam({0,0,18},{27,27,36},TEXT("837358"));
    Beam({0,0,222},{28,28,11},TEXT("ad7943"));
    Beam({0,0,244},{18,18,32},TEXT("f2af4f"));
    Beam({0,0,262},{31,31,7},TEXT("613d2a"));
    // A light inside the post cannot reach either outward-facing sign.
    // Hang one small lamp over each face, including the way back at dusk.
    Beam({0,0,269},{136,9,9},TEXT("704327"));
    for (int Side:{1,-1})
    {
        const double Hook=Side*61.;
        Beam({Hook,0,258},{4,5,18},TEXT("5c3827"));
        Beam({Hook,0,246},{26,26,7},TEXT("89512f"));
        Beam({Hook,0,232},{20,20,23},TEXT("ffd477"));
        Beam({Hook,0,218},{25,25,6},TEXT("71422b"));
        auto* Glow=NewObject<UPointLightComponent>(&Owner);
        Glow->SetMobility(EComponentMobility::Movable);
        Glow->SetWorldLocation(Foot+FVector(Hook+Side*15.,0,211));
        Glow->SetLightColor({1,.68f,.33f});
        Glow->SetIntensity(530.f);
        Glow->SetAttenuationRadius(333.f);
        Glow->SetCastShadows(false);
        Glow->RegisterComponent();
        Beam({13.*Side,0,166},{9,194,53},TEXT("bc8242"));
        Beam({18.*Side,0,166},{2,187,45},TEXT("234742"));
        for (int End:{-1,1})
            Beam({20.*Side,End*85.,166},{2,5,5},TEXT("ffcc73"),45.);
        auto* Letters=NewObject<UTextRenderComponent>(&Owner);
        Letters->SetHorizontalAlignment(EHorizTextAligment::EHTA_Center);
        Letters->SetVerticalAlignment(EVerticalTextAligment::EVRTA_TextCenter);
        Letters->SetWorldSize(27.f);
        Letters->SetTextRenderColor(FColor(255,232,177));
        Letters->SetText(FText::FromString(Side>0?TEXT("VILLAGE"):TEXT("BONFIRE")));
        Letters->SetWorldLocationAndRotation(Foot+FVector(Side*20.,0,166),FRotator(0,Side>0?0.:180.,0));
        Letters->SetCastShadow(false);
        Letters->RegisterComponent();
    }
}
}

void CampScenery::VillageLane(AActor& Owner,bool Painted)
{
    const auto& Map=FVillagePlan::Get();
    if (Map.Lots.IsEmpty()) return;
    const double Y=Map.Centre.Y,X=Map.Entrance(),West=Map.Centre.X-Map.Reserve.X;
    const double W=Map.Road*.5;
    if (!Painted)
    {
        FChalk Verge(Owner,TEXT("816442")),Earth(Owner,TEXT("92704c")),Dust(Owner,TEXT("997854"));
        FRandomStream Dice(39015);
        auto R=[&](double A,double B){return Dice.FRandRange(A,B);};
        for (double I=West;I< -Map.KeepClear*.54;I+=68.)
        {
            const double Centre=Map.LaneY(I);
            const double Turn=FMath::RadiansToDegrees(FMath::Atan2(Map.LaneY(I+40)-Map.LaneY(I-40),80.));
            Earth.Dab(I,Centre,1.3+R(0,.17),256,Map.Road+R(-41,9),Turn);
            Dust.Dab(I,Centre+R(-21,21),1.7+R(0,.11),R(164,295),R(111,175),Turn+R(-9,9));
            for (int32 Side:{-1,1})
                Verge.Dab(I,Centre+Side*(W-33),1.+R(0,.13),R(200,264),R(72,109),Turn);
        }
        for (const auto& Entry:Map.Lots)
        {
            const auto& Lot=Entry.Value;
            if (Lot.Id==TEXT("old_shed")) continue;
            auto Path=[&](FVector A,FVector B)
            {
                const int Count=FMath::Max(1,FMath::CeilToInt(FVector::Dist2D(A,B)/63.));
                for (int I=0;I<Count;++I)
                {
                    const auto P=FMath::Lerp(A,B,I/double(Count));
                    Earth.Dab(P.X,P.Y,1.1+R(0,.1),175,R(124,152),(B-A).Rotation().Yaw);
                }
            };
            Path(Lot.Local(Lot.Depth*.5,0,0),Lot.Door);
            Path(Lot.Door,{Lot.Door.X,Y,0});
        }
    }
    Waymark(Owner,{X+75.,Y+W+109,0});
    // The construction pile and the fire basket draw from the same store.
    const auto At=Map.Pile;
    for (int32 I=0;I<6;++I)
    {
        const int32 K=I<3?I:I<5?I-3:0;
        const int32 Row=I<3?0:I<5?1:2;
        const auto P=At+FVector(0,33*(K-1+Row*.5),19+30*Row);
        Shape(Owner,TEXT("Cylinder"),P,{.34,.34,1.64},TEXT("6a3e23"),FRotator(90,0,0));
        for (int S:{-1,1})
            Shape(Owner,TEXT("Cylinder"),P+FVector(S*82.,0,0),{.28,.28,.02},TEXT("d69f62"),FRotator(90,0,0));
    }
    for (int Side:{1,-1})
        Shape(Owner,TEXT("Cube"),At+FVector(Side*49.,0,42),{.07,1.02,.85},TEXT("805434"));
}

// A live plan. World positions, room boundaries and door fronts come
// from the same plan as the server. Looking at it never pauses guests.
void ACampHUD::DrawVillageMap(const ACampState& State,const ACamper& Camper)
{
    using namespace VillageInk;
    using V=FVector2D;
    const auto& Plan=FVillagePlan::Get();
    const auto& S=State.Story;
    const auto Where=Camper.GetActorLocation();
    const float W=Canvas->SizeX,H=Canvas->SizeY,Z=FMath::Min(W/1024.f,H/622.f);
    DrawRect(Dye(0x101d1a,.65f),0,0,W,H);
    FPage P((W-986*Z)*.5f,(H-586*Z)*.5f,Z);
    P.Art.Reserve(3700);
    const auto Spruce=Dye(0x19453c),Ink=Dye(0x313b2a),Sun=Dye(0xffd374),Cream=Dye(0xfff0c2);
    const auto Rust=Dye(0x9c4932),Sage=Dye(0x397057),Lake=Dye(0x1c696b);
    const auto Paper=Dye(0xffe7b3),Meadow=Dye(0xbcce90),Reserve=Dye(0xf1c78a);
    P.Box(4,7,986,586,Dye(0x100c09,.6f));
    P.Box(0,0,986,586,Dye(0x503124));
    P.Box(4,4,978,578,Dye(0xcb975a));
    P.Box(6,6,974,574,Paper);
    P.Box(9,9,968,56,Spruce);
    P.Sprig(340,40,-1); P.Sprig(646,40,1);
    for (double X:{23.,963.}) P.Pin(X,22,0xb98043);

    const double L=26,T=80,Width=934,Height=381;
    const double Dx=Width/(2990-Plan.West),Dy=Height/5980.;
    auto At=[&](FVector A) -> V { return {L+(2990.-A.X)*Dx,T+(2990.-A.Y)*Dy}; };
    auto Dot=[&](V A,double Radius,FLinearColor Shade) { P.Oval(A.X,A.Y,Radius,Radius,Shade); };
    const auto Village=At(Plan.Centre);
    const auto Fire=At(FVector::ZeroVector),Gate=At(Plan.Border);
    const double R=Plan.KeepClear*Dx;
    const V Radius(Plan.Reserve.X*Dx,Plan.Reserve.Y*Dy);
    const V NW=Village-Radius,SE=Village+Radius;
    P.Box(L-2,T-2,Width+4,Height+4,Spruce);
    P.Box(L,T,Width,Height,Meadow);
    FRandomStream Random(54);
    for (int I=0;I<360;++I)
    {
        const double X=Random.FRandRange(53,930),Y=Random.FRandRange(99,440);
        if ((FMath::Abs(Y-146)<12 || FMath::Abs(Y-405)<12) && FMath::Abs(X-442)<90) continue;
        if (FMath::Abs(Y-Village.Y)<41 && X>Fire.X && X<NW.X) continue;
        if ((Y>Fire.Y+R && Y<Fire.Y+R+35 && FMath::Abs(X-Fire.X)<66) ||
            (Y<NW.Y && Y>NW.Y-31 && FMath::Abs(X-Village.X)<99)) continue;
        P.Stroke({X,Y},{X+Random.FRandRange(4,17),Y-2},1.3,Dye(0x608e67,.26f));
    }
    auto Pine=[&](double X,double Y,double D)
    {
        P.Box(X-D*.055,Y-D*.3,D*.11,D*.35,Ink);
        for (int J=0;J<2;++J)
        {
            const double A=Y-(J?.3:.09)*D,B=(J?.29:.38)*D;
            P.Tri({X-B,A},{X+B,A},{X,A-D*.67},J?Sage:Spruce);
            P.Tri({X-B,A},{X,A},{X,A-D*.67},J?Dye(0x719c67):Sage);
        }
    };
    for (double X=L+12;X<L+Width-5;X+=13)
    {
        if (FMath::Abs(Gate.X-X)>60.) Pine(X,T+27,Random.FRandRange(13,26));
        Pine(X,T+Height-4,Random.FRandRange(13,23));
    }
    for (double Y=T+42;Y<T+Height-30;Y+=17)
        for (double X:{L+11,L+Width-11}) Pine(X,Y,Random.FRandRange(14,27));
    Dot(Fire,R+2,Rust); Dot(Fire,R,Reserve);
    P.Box(NW.X-2,NW.Y-2,2*Radius.X+4,2*Radius.Y+4,Rust);
    P.Box(NW.X,NW.Y,2*Radius.X,2*Radius.Y,Reserve);
    P.Stroke(Fire,Gate+V(0,23),11,Dye(0xa48252));
    P.Stroke(Fire,Gate+V(0,23),8,Cream);
    const V Near(Fire.X,Village.Y),Far(SE.X-3,Village.Y);
    P.Stroke(Near,Far,19,Dye(0xb59059));
    P.Stroke(Near,Far,15,Cream);
    for (double X=Near.X+57;X<NW.X-12;X+=23) P.Stroke({X,Near.Y},{X+11,Near.Y},2.5,Dye(0xcda36a));
    for (int I=0;I<16;++I)
    {
        const double X=Near.X+83+(NW.X-Near.X-120)*I/16.;
        Pine(X,Near.Y+Random.FRandRange(68,92),Random.FRandRange(15,31));
        Pine(X,Near.Y-Random.FRandRange(48,85),Random.FRandRange(14,24));
    }
    // Flame, embers and two small crossed logs.
    P.Stroke(Fire+V(-14,16),Fire+V(15,10),6,Ink);
    P.Stroke(Fire+V(-14,10),Fire+V(14,16),5,Dye(0x815335));
    P.Oval(Fire.X,Fire.Y-1,13.,12.,Rust);
    P.Tri(Fire+V(-13,0),Fire+V(11,0),Fire+V(6,-26),Rust);
    P.Tri(Fire+V(-8,5),Fire+V(7,5),Fire+V(-9,-17),Sun);
    Dot(Fire+V(0,2),6,Sun);

    struct FNote { FString Word; V Where; float Size; FLinearColor Tint; bool Bold; };
    TArray<FNote> Words;
    auto Write=[&](FString Word,V A,float Size,FLinearColor Tint,bool Bold=true)
        { Words.Add({MoveTemp(Word),A,Size,Tint,Bold}); };
    Write(TEXT("HAZELETT  VILLAGE"),{150,37},16,Cream);
    Write(TEXT("The village plan"),{493,36},27,Cream);
    Write(TEXT("Release M to close"),{848,37},15,Cream,false);
    Write(TEXT("Whisperwood"),{Gate.X,T+15},15,Spruce);
    Write(TEXT("Bonfire"),Fire+V(0,R+17),17,Ink);
    Write(TEXT("Market Street"),{Village.X,NW.Y-15},18,Spruce);
    Write(TEXT("Village Lane"),{(Fire.X+NW.X)*.5,Village.Y-24},16,Ink);
    Write(TEXT("15 seconds on foot"),{(Fire.X+NW.X)*.5,Village.Y+24},14,Ink,false);
    Write(TEXT("Open meadow"),{449,146},16,Sage);
    Write(TEXT("Open meadow"),{440,405},16,Sage);
    int Index=0;
    auto Symbol=[&](V A,const FString& Label,FLinearColor Colour)
    {
        const auto N=FString::FromInt(Index+1);
        const V Row(53+(Index%5)*183,488+(Index/5)*30);
        for (const auto& C:{Row,A})
        {
            Dot(C,11.5,Paper); Dot(C,10,Colour);
            Write(N,C,14,Cream);
        }
        Write(Label,Row+V(79,0),14,Ink);
        ++Index;
    };
    for (const auto& Lot:Plan.Lots)
    {
        const auto& Plot=Lot.Value;
        // The repair shed only exists in Building Practice.
        if (Plot.Id==TEXT("old_shed") && !(S.Page() && S.Page()->Practice)) continue;
        const auto Colour=S.Sites.Find(Plot.Id)?Spruce:Rust;
        auto Centre=Plot.Centre;
        auto Half=FVector(Plot.Depth*.5,Plot.Width*.5,0);
        if (Plot.Id==TEXT("pavilion") && VillageSquare::ClearRear(State))
        {
            Centre=VillageSquare::Orchestra(Plot);
            Half=FVector(VillageSquare::Along,VillageSquare::Across,0)*VillageSquare::Radius;
        }
        const auto Point=At(Centre),Door=At(Plot.Door);
        const FRotator Turn(0,Plot.Facing,0);
        const V D=At(Centre+Turn.Vector()*Half.X)-Point,A=At(Centre+Turn.RotateVector({0,Half.Y,0}))-Point;
        P.Stroke(Point,Door,5,Cream);
        P.Quad(Point-D-A,Point+D-A,Point+D+A,Point-D+A,Colour);
        P.Quad(Point-D,Point+D,Point+D+A,Point-D+A,Dye(0xd98650));
        Symbol(Point,Plot.Name,Colour);
    }
    Symbol(At(Plan.Board),TEXT("Noticeboard"),Lake);
    Symbol(At(Plan.Pile),TEXT("Woodpile"),Lake);
    if (const auto* Field=FStoryBook::Get().Task(TEXT("sow_pouch")))
    {
        const auto A=At(Field->Place.Point);
        for (int I=-2;I<=2;++I) P.Stroke(A+V(-22.,6.*I),A+V(22.,6.*I),4,Rust);
        Symbol(A,TEXT("Open field"),Lake);
    }
    if (S.Done(TEXT("mend_hat")))
        Symbol(At(Garden::Stand()),TEXT("Hazel's display"),Lake);
    if (const auto* Post=FStoryBook::Get().Task(TEXT("spin_post"))) Symbol(At(Post->Place.Point),TEXT("Practice post"),Lake);
    for (const auto& Bed:S.Farm.Beds)
    {
        if (!Plan.OnGround(Bed.At,2990)) continue;
        const auto A=At(Bed.At);
        P.Box(A.X-3,A.Y-3,6,6,Sage);
    }
    for (const auto& Home:S.Town.Homes)
    {
        const auto A=At(Home.At);
        const auto Flag=FLinearColor::FromSRGBColor(FColor::FromHex(CampRules::Colors[Home.Seat-1]));
        P.Stroke(A,A+V(0,-21),3,Spruce);
        P.Tri(A+V(1,-21),A+V(17,-16),A+V(1,-10),Flag);
    }
    P.Box(10,541,966,34,Spruce);
    Write(TEXT("You"),{67,557},14,Cream);
    P.Box(149,552,11,11,Meadow);
    Write(State.Field.bOpen?TEXT("Shift + M   Valley map"):TEXT("Green land is open to players."),{296,557},15,Cream);
    P.Box(501,552,11,11,Reserve);
    Write(TEXT("Keep the bonfire and village clear for everyone."),{723,557},15,Cream);
    const auto A=At(Where);
    const auto Look=FRotator(0,PlayerOwner->GetControlRotation().Yaw,0).Vector();
    const auto Ahead=(At(Where+Look*100)-A).GetSafeNormal();
    const auto Side=V(-Ahead.Y,Ahead.X);
    P.Tri(A+Side*9,A+Ahead*21,A-Side*9,Spruce);
    for (auto Q:{A,V(36,557)}) { Dot(Q,9,Cream); Dot(Q,7,Ink); Dot(Q,5,Sun); }
    Canvas->K2_DrawTriangle(nullptr,MoveTemp(P.Art));
    auto Measure=FSlateApplication::Get().GetRenderer()->GetFontMeasureService();
    for (const auto& Item:Words)
    {
        const FSlateFontInfo Font(GEngine->GetLargeFont(),FMath::Max(8,FMath::RoundToInt(Item.Size*.72f*Z)),
            Item.Bold?"Bold":"Regular");
        const auto Size=Measure->Measure(Item.Word,Font);
        FCanvasTextItem Text(P.Screen(Item.Where)-V(Size.X,Size.Y)*.5,FText::FromString(Item.Word),Font,Item.Tint);
        Canvas->DrawItem(Text);
    }
}
