#include "Camp.h"
#include "TrailRules.h"
#include "Engine/Canvas.h"
#include "Engine/Engine.h"
#include "Engine/World.h"
#include "GameFramework/PlayerController.h"
#include "CanvasItem.h"
#include "Fonts/FontMeasure.h"
#include "Framework/Application/SlateApplication.h"

namespace
{
FLinearColor Pigment(const TCHAR* Hex,float Alpha=1)
{
    FLinearColor Value=FLinearColor::FromSRGBColor(FColor::FromHex(Hex));
    Value.A=Alpha;
    return Value;
}

void Inscribe(UCanvas* Canvas,const FString& Text,float X,float Y,float Px,FLinearColor Color,bool Bold=false)
{
    auto Measure=FSlateApplication::Get().GetRenderer()->GetFontMeasureService();
    const FSlateFontInfo Font(GEngine->GetLargeFont(),FMath::Max(8,FMath::RoundToInt(Px*.72f)),Bold?"Bold":"Regular");
    const auto Size=Measure->Measure(Text,Font);
    FCanvasTextItem Title(FVector2D(FMath::RoundToInt(X-Size.X*.5),FMath::RoundToInt(Y-Size.Y*.5)),
        FText::FromString(Text),Font,Color);
    Canvas->DrawItem(Title);
}
}

void ACampHUD::DrawCrossing(const ACamper& Local)
{
    const float W=Canvas->SizeX,H=Canvas->SizeY,X=W*.5f,Y=H*.5f;
    const float Unit=FMath::Min(W/1120,H/630);
    const float T=Local.TrailTime;
    const float A=float(TrailRules::Step(0,.17,T)*(1.-TrailRules::Step(
        TrailRules::Crossing-TrailRules::Reveal,TrailRules::Crossing,T)));
    const bool Out=Local.bBoundForWood;
    const auto Gold=Pigment(TEXT("f5c57d"),A);
    const auto Pine=Pigment(Out?TEXT("102c30"):TEXT("34262a"),A);
    const auto Bright=Pigment(Out?TEXT("285155"):TEXT("714231"),A);
    DrawRect(Pine,0,0,W,H);
    // Layers of pine silhouettes, with a small amount of parallax.
    for (int I=0;I<96;++I)
    {
        const auto Shade=FMath::Lerp(Pine,Bright,I/95.f);
        DrawRect(Shade,0,H*I/96.f,W,H/96+1);
    }
    for (int Layer=0;Layer<2;++Layer)
    {
        FRandomStream Seed(1783+Layer);
        TArray<FCanvasUVTri> Branches;
        Branches.Reserve(39*7);
        const auto Tint=Pigment(Layer?TEXT("081a1f"):Out?TEXT("18383d"):TEXT("452d29"),A);
        for (int I=-2;I<=36;++I)
        {
            const float CX=(I+Seed.FRand()*.6f)*W/34-(8+Layer*9)*Unit*T;
            const float Side=FMath::Pow(FMath::Abs(CX-X)/X,2.f);
            const float Base=H*(.79f+.11f*Layer-.11f*Side+.02f*FMath::Sin(float(I)));
            const float Size=H*Seed.FRandRange(.07f,.18f)*(1+Side*2.4f);
            DrawRect(Tint,CX-W/30,Base,W/15+2,H-Base);
            DrawRect(Tint,CX-Unit,Base-Size,2*Unit,H-Base+Size);
            for (int J=0;J<7;++J)
            {
                const float K=J*.105f;
                const float Arm=(.056f+.154f*K)*Size;
                const float Tip=Base-Size+Size*K;
                const float Bottom=Tip+Size*(.29f+K*.15f);
                auto& Bough=Branches.AddDefaulted_GetRef();
                Bough.V0_Pos={CX,Tip};
                Bough.V1_Pos={CX-Arm,Bottom};
                Bough.V2_Pos={CX+Arm,Bottom};
                Bough.V0_Color=Bough.V1_Color=Bough.V2_Color=Tint;
            }
        }
        Canvas->K2_DrawTriangle(nullptr,MoveTemp(Branches));
    }
    FRandomStream Fireflies(32);
    for (int I=0;I<39;++I)
    {
        const float U=Fireflies.FRand(),V=Fireflies.FRandRange(.12f,.84f);
        if (V>.27 && V<.62 && FMath::Abs(.5f-U)<.24) continue;
        DrawRect(Gold,W*U+6*Unit*FMath::Sin(T+I),H*V-5*Unit*T,2*Unit,2*Unit);
    }
    auto Line=[&](float U,float V,float M,float N,float Width)
    {
        DrawLine(X+Unit*U,Y+Unit*V,X+Unit*M,Y+Unit*N,Gold,Unit*Width);
    };
    Line(-12,-59,13,-103,2.2f);
    for (int I=0;I<5;++I)
    {
        const float U=-7+3.5f*I,V=-68-6.f*I;
        Line(U,V,U-2,V-13,3);
        Line(U,V,U+12,V-5,3);
    }
    Line(-138,-81,-31,-81,1); Line(31,-81,138,-81,1);
    const bool Deep=Local.Destination==DeepWay::Deep || Local.Destination==DeepWay::Fire;
    Inscribe(Canvas,Deep?TEXT("W H I S P E R W O O D"):TEXT("W R E N ' S   T R A I L"),X,Y-32*Unit,15*Unit,Gold,true);
    Inscribe(Canvas,Deep?TEXT("The Deep Wood"):
        Out?TEXT("Whisperwood"):TEXT("Hazelett Village"),X,Y+11*Unit,48*Unit,Pigment(TEXT("fff1d2"),A));
    for (int I=-1;I<=1;++I)
    {
        const float L=Unit*(5.f+2.12f*FMath::Sin(T*7.f-I*1.5f));
        DrawRect(Gold,X+I*16*Unit-L/2,Y+68*Unit-L/2,L,L);
    }
}

void ACampHUD::DrawRise(const ACampState& State,const ACamper& Local,const FThorn& Foe)
{
    using namespace BladeRules;
    const float W=Canvas->SizeX,H=Canvas->SizeY,Unit=FMath::Min(W/1120,H/630);
    const double Age=State.StageTime()-Foe.At;
    const float Shut=float(FMath::SmoothStep(0.,.35,Age)*(1.-FMath::SmoothStep(RiseTime-.3,RiseTime,Age)));
    const float Bar=H*.115f*Shut;
    const float A=float(FMath::SmoothStep(RiseStand+.15,RiseStand+.55,Age))*Shut;
    // The lower band opens up to hold the name, clear of the stump itself.
    const float Foot=Bar+FMath::Max(0.f,122*Unit-H*.115f)*A;
    DrawRect(FLinearColor::Black,0,0,W,Bar);
    DrawRect(FLinearColor::Black,0,H-Foot,W,Foot+1);
    if (Age>.6 && Shut>.9f) Inscribe(Canvas,TEXT("F   Skip"),W-70*Unit,H-36*Unit,14*Unit,Pigment(TEXT("fff1d2"),.72f));
    if (A<=.01f) return;
    const float X=W*.5f,Y=H-80*Unit;
    const auto Gold=Pigment(TEXT("f5c57d"),A);
    Inscribe(Canvas,Foe.Name(),X,Y,46*Unit,Pigment(TEXT("fff1d2"),A),true);
    DrawLine(X-170*Unit*A,Y+31*Unit,X+170*Unit*A,Y+31*Unit,Gold,1.5f*Unit);
    Inscribe(Canvas,Foe.Wild()?FString::Printf(TEXT("Deep Wood    Level %d"),Foe.Level):FString(TEXT("It was never asleep.")),
        X,Y+50*Unit,18*Unit,Gold);
}

void ACampHUD::DrawTrail(const ACamper& Local,int32 Together,int32 Count)
{
    const auto* State=GetWorld()->GetGameState<ACampState>();
    const bool Wood=Local.bInWood;
    if (Wood && State && (Local.InDeep() || Local.DeepUse())) { DrawDeep(*State,Local); return; }
    const float W=Canvas->SizeX,H=Canvas->SizeY;
    const float Scale=FMath::Clamp(FMath::Min(W/1120.f,H/630.f),.82f,1.4f);
    const auto Gold=Pigment(TEXT("ffda91")),Ink=Pigment(TEXT("0b2022"),.91f);
    auto G=FVillagePlan::Trail().Gate(Wood);
    const FVector Point(G.X,G.Y,253);
    const auto Offset=Point-Local.GetActorLocation();
    const int Distance=FMath::RoundToInt(Offset.Size2D()*.01);
    if (Wood)
    {
        const float Turn=FMath::UnwindDegrees(float(Offset.Rotation().Yaw-PlayerOwner->GetControlRotation().Yaw));
        DrawRect(Ink,W-220,16,204,55);
        DrawRect(Gold,W-220,16,3,55);
        const auto Home=FString::Printf(TEXT("Village gate   %d m"),Distance);
        DrawText(Home,Gold,W-172,24,GEngine->GetSmallFont(),1.07f);
        DrawText(FString::Printf(TEXT("%d here   /   %d in camp"),Together,Count-Together),FLinearColor::White,W-172,46);
        const FVector2D Dir=FVector2D(0,-1).GetRotated(Turn),Side(-Dir.Y,Dir.X);
        const FVector2D Pivot(W-193,43);
        for (int S:{-1,1})
        {
            auto End=Pivot+Dir*11.,Wing=Pivot-Dir*6.+Side*7.*S;
            DrawLine(End.X,End.Y,Wing.X,Wing.Y,Gold,2.5f);
            DrawLine(Wing.X,Wing.Y,Pivot.X,Pivot.Y,Gold,2.f);
        }
    }
    else if (Count>Together && (!State || !State->Story.Campaign()))
    {
        DrawRect(Ink,16,72,232,23);
        DrawText(FString::Printf(TEXT("%d exploring Whisperwood"),Count-Together),Gold,28,76);
    }
    if (!Wood && (!State || !State->Story.TrailOpen(Local.Slot))) return;
    if (Local.Blade.Down() || Local.Blade.Helping) return;
    if (Local.AtMarker())
    {
        const float CX=W*.5f,CY=H-51*Scale;
        DrawRect(Ink,CX-154*Scale,CY-23*Scale,308*Scale,46*Scale);
        DrawRect(Gold,CX-139*Scale,CY-13*Scale,28*Scale,26*Scale);
        Inscribe(Canvas,TEXT("E"),CX-125*Scale,CY,16*Scale,Ink,true);
        Inscribe(Canvas,Wood?TEXT("Return to Hazelett Village"):TEXT("Travel to Whisperwood"),
            CX+14*Scale,CY,17*Scale,Gold,true);
        return;
    }
    FVector2D Pin;
    // The sign and the fork's directions already identify Wren's trail.
    if (!Wood && State && State->Field.bOpen) return;
    if ((Wood?Distance<18:Distance<10) && PlayerOwner->ProjectWorldLocationToScreen(Point,Pin) &&
        Pin.X>120*Scale && Pin.X<W-120*Scale && Pin.Y>103*Scale && Pin.Y<H*.8)
    {
        DrawRect(Ink,Pin.X-100*Scale,Pin.Y-15*Scale,200*Scale,30*Scale);
        Inscribe(Canvas,FString::Printf(TEXT("%s   %d m"),Wood?TEXT("Village gate"):TEXT("Wren's trail"),Distance),
            Pin.X,Pin.Y,16*Scale,Gold,true);
        for (int I:{-1,1})
            DrawLine(Pin.X+I*6*Scale,Pin.Y+19*Scale,Pin.X,Pin.Y+25*Scale,Gold,2*Scale);
    }
}
