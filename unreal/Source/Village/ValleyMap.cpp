#include "Camp.h"
#include "VillageCanvas.h"
#include "ValleyPaths.h"
#include "WheatFields.h"
#include "Engine/Texture2D.h"
#include "EngineUtils.h"
#include "GameFramework/PlayerController.h"

namespace
{
using namespace VillageInk;
using V=FVector2D;
constexpr double Range=1024.;
constexpr double Left=20.,Top=20.,Width=546.;

// Bake the paper once on this HUD. Only markers and names change as people
// move or a bed is packed. Match the orientation of the close-up village plan.
UTexture2D* DrawLand()
{
    constexpr int Size=768;
    TArray<FColor> Ink;
    Ink.SetNumUninitialized(Size*Size);
    const auto& Land=Vale::Land();
    const auto Green=Dye(0xbccc87),Fir=Dye(0x467353),Orchard=Dye(0x829d52);
    const auto High=Dye(0x9d9477),Peak=Dye(0xe6d8b9),Field=Dye(0xdfc276);
    const auto Lake=Dye(0x458d9a),Pale=Dye(0x90c3b0),Path=Dye(0xffdda0);
    const auto Blend=[](FLinearColor A,FLinearColor B,double T)
    {
        return FMath::Lerp(A,B,float(FMath::Clamp(T,0.,1.)));
    };
    for (int Y=0;Y<Size;++Y)
    {
        for (int X=0;X<Size;++X)
        {
            const Vale::XY At{Range-(X+.5)*2.*Range/Size,Range-(Y+.5)*2.*Range/Size};
            const double H=Land.Sample(At);
            const double Bank=Land.Sample(At,&Vale::Vertex::Bank);
            const double Track=Land.Sample(At,&Vale::Vertex::Path);
            auto Hue=Blend(Green,Field,Land.Sample(At,&Vale::Vertex::Gold));
            Hue=Blend(Hue,Orchard,Land.Sample(At,&Vale::Vertex::Orchard)*1.6);
            Hue=Blend(Hue,Fir,Land.Sample(At,&Vale::Vertex::Conifer)*1.55);
            Hue=Blend(Hue,High,(H-35.)/47.);
            Hue=Blend(Hue,Peak,(H-100.)/85.);
            const double Slope=Land.Sample(At+Vale::XY{3,4})-H;
            const double Hatch=FMath::Clamp(.985-.14*Slope,.52,1.38);
            Hue*=float(Hatch);
            if (Bank<0. && Land.Sample(At,&Vale::Vertex::WaterZ)>H)
                Hue=Blend(Pale,Lake,-Bank/5.);
            else
            {
                if (Bank<2.) Hue=Blend(Hue,Dye(0xe9ce83),.68);
                Hue=Blend(Hue,Path,(2.6-Track)/3.1);
            }
            Hue*=float(1.+.061*Vale::Hash(X,Y));
            Hue.A=1;
            Ink[Y*Size+X]=Hue.ToFColor(true);
        }
    }
    const TConstArrayView64<uint8> Pixels(reinterpret_cast<const uint8*>(Ink.GetData()),Ink.Num()*sizeof(FColor));
    auto* Texture=UTexture2D::CreateTransient(Size,Size,PF_B8G8R8A8,NAME_None,Pixels);
    if (Texture) Texture->UpdateResource();
    return Texture;
}

V OnPaper(double X,double Y)
{
    return V(Left+Width*.5,Top+Width*.5)-
        V(FMath::Clamp(X,-Range,Range),FMath::Clamp(Y,-Range,Range))*Width/(Range*2.);
}
V LandMarker(FVector P) {return OnPaper(P.X*.01,P.Y*.01);}
FString Bearing(FVector D)
{
    if (D.Size2D()<300.) return TEXT("Here");
    const TCHAR* Compass[]={TEXT("N"),TEXT("NE"),TEXT("E"),TEXT("SE"),TEXT("S"),TEXT("SW"),TEXT("W"),TEXT("NW")};
    const auto Sector=FMath::RoundToInt32(4.*FMath::Atan2(-D.X,D.Y)/UE_DOUBLE_PI);
    return FString::Printf(TEXT("%.0f m    %s"),D.Size2D()*.01,Compass[(Sector+8)%8]);
}
}

void ACampHUD::DrawValleyMap(const ACampState& State,const ACamper& Camper)
{
    using namespace VillageInk;
    if (!ValleyMap) ValleyMap=DrawLand();
    const float W=Canvas->SizeX,H=Canvas->SizeY,Z=FMath::Min(W/972.f,H/618.f);
    FPage P((W-938*Z)*.5f,(H-586*Z)*.5f,Z);
    const auto Spruce=Dye(0x174838),Ink=Dye(0x412d1e),Cream=Dye(0xffedbe),Gold=Dye(0xffc554);
    const auto Rust=Dye(0x914329),Sage=Dye(0x3a6751);
    const auto Where=Camper.GetActorLocation();
    DrawRect(Dye(0x101b19,.72f),0,0,W,H);
    P.Box(6,8,938,586,Dye(0x160d08,.64f));
    P.Box(0,0,938,586,Ink);
    P.Box(4,4,930,578,Dye(0xba8249));
    P.Box(7,7,924,572,Cream);
    P.Box(16,16,554,554,Spruce);
    P.Box(584,16,335,65,Spruce);
    P.Sprig(654,52,-1);P.Sprig(849,52,1);
    P.Box(586,191,330,2,Dye(0xbf9253));
    P.Box(586,422,330,2,Dye(0xbf9253));
    P.Box(584,531,335,37,Spruce);
    for (int X:{12,926}) for (int Y:{12,574}) P.Pin(X,Y,0xba8746);
    Canvas->K2_DrawTriangle(nullptr,MoveTemp(P.Art));
    if (ValleyMap) DrawTexture(ValleyMap,P.X+Left*Z,P.Y+Top*Z,Width*Z,Width*Z,0,0,1,1);
    const auto Write=P.Writer(*Canvas);
    const auto Text=[&](FString Word,double Y,FLinearColor C,float Size,bool Bold=false)
    {
        Write(Word,592,Y,318,C,Size,Bold,true);
    };
    Text(TEXT("Open Valley"),48,Cream,25,true);
    Text(TEXT("Back to the campfire"),110,Ink,21,true);
    Text(Bearing(-Where),146,Rust,24,true);
    Text(TEXT("Follow the gold arms on the signposts."),173,Sage,15);
    Text(TEXT("Travel companions"),219,Ink,20,true);
    Text(TEXT("M    Release to close"),549,Cream,16,true);
    // Bridge decks and the landmarks named on the wayfinding posts.
    for (const auto& B:Vale::Crossings)
    {
        const auto End=B.Along*B.HalfLength;
        const auto A=OnPaper(B.Center.X-End.X,B.Center.Y-End.Y);
        const auto D=OnPaper(B.Center.X+End.X,B.Center.Y+End.Y);
        P.Stroke(A,D,4,Ink);P.Stroke(A,D,2,Cream);
    }
    const auto Tag=[&](Vale::XY At,const TCHAR* Name,double Dx,double Dy,double Label)
    {
        const auto Spot=OnPaper(At.X,At.Y),B=Spot+V(Dx,Dy);
        P.Stroke(Spot,B,1.5,Spruce);
        P.Oval(Spot.X,Spot.Y,4.5,4.5,Ink);
        P.Oval(Spot.X,Spot.Y,3,3,Gold);
        P.Box(B.X-Label*.5,B.Y-9,Label,18,Spruce);
        Canvas->K2_DrawTriangle(nullptr,MoveTemp(P.Art));
        Write(Name,B.X-Label*.5,B.Y,Label,Cream,13,true,true);
    };
    Tag(Vale::Hearth,TEXT("Hazelett"),32,20,76);
    Tag(Vale::Oak,TEXT("Old Oak"),37,-22,68);
    Tag(Vale::MillHouse,TEXT("Watermill"),-35,18,80);
    Tag(Vale::Beacon,TEXT("Beacon"),-23,-23,63);
    Tag(Vale::StoneRing,TEXT("Stone Ring"),43,17,86);
    Tag(Vale::ReedHide,TEXT("Reed Hide"),37,19,80);
    // North on this page is the road from the fire to Wren's sign.
    P.Oval(48,55,18,18,Spruce);
    P.Tri({48,41},{48,61},{40,67},Cream);
    P.Tri({48,41},{48,61},{56,67},Gold);
    Write(TEXT("N"),36,30,24,Ink,15,true,true);
    auto Spike=[&](V At,FLinearColor Colour)
    {
        P.Oval(At.X,At.Y,8.,10.,Spruce);
        P.Stroke(At+V(0,7),At-V(0,7),1.7,Colour);
        for (int I=-1;I<=1;I+=2)
            for (int J:{-2,2})
                P.Tri(At+V(0,J+2),At+V(4.8*I,J-2),At+V(4.3*I,J+1),Colour);
        P.Tri(At+V(0,-8),At+V(2,-4),At+V(-2,-4),Cream);
    };
    // Point at the nearest standing row. Keep a muted ear at a cut
    // field until morning, and keep the local compass arrow readable.
    const auto PlayerSpot=LandMarker(Where);
    TOptional<FVector> GrainDirection;
    for (const auto& Field:Grain::Fields)
    {
        if (Field.Key==1) continue;
        bool Ripe=false;
        for (int32 I=0;I<Field.Count();++I)
        {
            if (!Garden::StandingWheat(State.Story,State.Works,Field,I)) continue;
            const auto Row=Field.At(I);
            const FVector Delta(Row.X*100.-Where.X,Row.Y*100.-Where.Y,0.);
            if (!GrainDirection || Delta.SizeSquared()<GrainDirection->SizeSquared()) GrainDirection=Delta;
            Ripe=true;
        }
        const auto Spot=OnPaper(Field.Centre.X,Field.Centre.Y);
        auto Icon=Spot;
        if ((Spot-PlayerSpot).SizeSquared()<25.*25.)
        {
            Icon+=V(Spot.X>PlayerSpot.X+6.?30.:-30.,-6.);
            P.Stroke(Spot,Icon,1.8,Spruce);
            P.Oval(Spot.X,Spot.Y,2.6,2.6,Gold);
        }
        Spike(Icon,Ripe?Gold:Sage);
    }
    P.Box(29,532,GrainDirection?180:85,24,Spruce);
    Spike({42,544},Gold);
    Canvas->K2_DrawTriangle(nullptr,MoveTemp(P.Art));
    Write(FFarmRules::Get().Crops[Garden::Wheat-1].Name,51,544,60,Cream,14,true,true);
    if (GrainDirection) Write(Bearing(*GrainDirection),112,544,91,Gold,14,true,true);
    const FGardenBed* Nearest=nullptr;
    for (const auto& Bed:State.Story.Farm.Beds)
    {
        const auto Spot=LandMarker(Bed.At);
        P.Box(Spot.X-4,Spot.Y-4,8,8,Cream);
        P.Box(Spot.X-3,Spot.Y-3,6,6,Rust);
        if (Bed.Owner==Camper.Slot &&
            (!Nearest || FVector::DistSquared2D(Where,Bed.At)<FVector::DistSquared2D(Where,Nearest->At))) Nearest=&Bed;
    }
    P.Box(653,444,10,10,Rust);
    Text(TEXT("Gardens"),449,Ink,19,true);
    if (Nearest)
    {
        const TCHAR* Work=Nearest->Grown()?TEXT("Harvest"):!Nearest->Plants?TEXT("Sow"):
            !Nearest->Watered?TEXT("Water"):TEXT("Growing");
        Text(TEXT("Closest of yours     ")+Bearing(Nearest->At-Where),476,Sage,16,true);
        Text(Work,502,Rust,16);
    }
    else
    {
        Text(TEXT("Choose level soil away from the path."),476,Sage,16);
        Text(TEXT("Z   Choose size      F   Place"),503,Rust,16,true);
    }
    const ACamper* Crew[CampRules::Capacity]={};
    for (TActorIterator<ACamper> It(GetWorld());It;++It)
        if (It->Slot>=1 && It->Slot<=CampRules::Capacity) Crew[It->Slot-1]=*It;
    int Row=0;
    for (const auto* Peer:Crew)
    {
        if (!Peer) continue;
        const bool You=Peer==&Camper;
        const auto Shade=You?Gold:FLinearColor::FromSRGBColor(FColor::FromHex(CampRules::Colors[Peer->Slot-1]));
        const int Y=247+(Row++)*22;
        const FString Name=State.Story.Hunt.For(Peer->Slot).Owner;
        P.Oval(607,Y,6,6,Ink);P.Oval(607,Y,4,4,Shade);
        Write(You?TEXT("You"):Name,622,Y,147,Ink,16,true);
        Write(Peer->bInWood?TEXT("Whisperwood"):You?TEXT("On the map"):Bearing(Peer->GetActorLocation()-Where),
              774,Y,140,Sage,15,false,true);
        if (Peer->bInWood || You) continue;
        const auto Spot=LandMarker(Peer->GetActorLocation());
        P.Oval(Spot.X,Spot.Y,6,6,Ink);P.Oval(Spot.X,Spot.Y,4,4,Shade);
    }
    const auto A=PlayerSpot;
    const auto View=FRotator(0,PlayerOwner->GetControlRotation().Yaw,0.).Vector();
    const V Fwd(-View.X,-View.Y),Side(-Fwd.Y,Fwd.X);
    P.Tri(A+Side*9,A+Fwd*18,A-Side*9,Ink);
    P.Tri(A+Side*6,A+Fwd*14,A-Side*6,Gold);
    P.Oval(A.X,A.Y,8,8,Ink); P.Oval(A.X,A.Y,5.5,5.5,Gold);
    Canvas->K2_DrawTriangle(nullptr,MoveTemp(P.Art));
}
