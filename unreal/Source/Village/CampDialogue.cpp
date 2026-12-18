#include "Camp.h"
#include "Engine/Canvas.h"
#include "Engine/Engine.h"
#include "CanvasItem.h"
#include "Fonts/FontMeasure.h"
#include "Framework/Application/SlateApplication.h"
#include "Engine/Font.h"

namespace
{
enum class ESpeaker { Clem, Bramble, Barnaby, Baxter, Music };
struct FLine
{
    double In,Out;
    ESpeaker Who;
    const TCHAR* Words;
};

// From the original opening and village morning scripts, split for reading.
// A new camp has no named first log or lamp. Never make up an attribution.
const FLine Lines[]={
    {.39,3.28,ESpeaker::Bramble,TEXT("...There. Hear the wheels?")},
    {9.,10.53,ESpeaker::Bramble,TEXT("Clem.")},
    {11.18,13.05,ESpeaker::Clem,TEXT("Bramble! You old stump!")},
    {13.05,15.3,ESpeaker::Clem,TEXT("You said 'a little cabin in the woods.'")},
    {15.3,17.11,ESpeaker::Clem,TEXT("This is a whole village!")},
    {17.23,19.4,ESpeaker::Bramble,TEXT("It's a cabin and a fence, Clem.")},
    {19.47,21.83,ESpeaker::Clem,TEXT("Well it looks like a village to me.")},
    {21.83,24.02,ESpeaker::Clem,TEXT("You lot did this? In one night?")},
    {24.12,26.36,ESpeaker::Clem,TEXT("Somebody give me a seat by that fire.")},
    {26.36,29.55,ESpeaker::Clem,TEXT("I've been sitting on a turnip sack for six hours.")},
    {30.1,32.72,ESpeaker::Clem,TEXT("Oh, that's the Mayor. Don't wake him.")},
    {32.72,35.73,ESpeaker::Clem,TEXT("He's lovely, but he's a lot before breakfast.")},
    {35.81,40.53,ESpeaker::Music,TEXT("Each musician plays their own part. As the village grows, the band grows.")},
    {40.86,45.25,ESpeaker::Bramble,TEXT("Twenty years, and she still plays it faster than I wrote it.")},
    {57.83,59.23,ESpeaker::Barnaby,TEXT("I'm up! I'm up.")},
    {59.23,60.73,ESpeaker::Barnaby,TEXT("Is it morning? It's morning.")},
    {60.79,62.06,ESpeaker::Baxter,TEXT("[Barks]")},
    {62.08,63.37,ESpeaker::Barnaby,TEXT("Hello! Oh, hello!")},
    {63.4,65.89,ESpeaker::Barnaby,TEXT("Friends. My name is Barnaby Hale,")},
    {65.89,69.17,ESpeaker::Barnaby,TEXT("and I am, as of about thirty seconds ago, very wide awake.")},
    {69.31,71.16,ESpeaker::Barnaby,TEXT("When Bramble wrote me,")},
    {71.16,74.57,ESpeaker::Barnaby,TEXT("he said there was a family out here worth building a town for.")},
    {74.57,78.59,ESpeaker::Barnaby,TEXT("Now, Bramble once called a thunderstorm 'a bit of weather,'")},
    {78.59,81.42,ESpeaker::Barnaby,TEXT("so I figured I'd better come see for myself.")},
    {81.5,83.48,ESpeaker::Barnaby,TEXT("And look at this. A cabin.")},
    {83.48,87.74,ESpeaker::Barnaby,TEXT("A garden, which, in my experience, is how every good town starts.")},
    {87.74,89.32,ESpeaker::Barnaby,TEXT("Lanterns on the road,")},
    {89.32,92.05,ESpeaker::Barnaby,TEXT("which is how I got here without driving into a pond.")},
    {95.,97.77,ESpeaker::Barnaby,TEXT("Hang on, this pen is a turnip.")},
    {98.1,99.76,ESpeaker::Barnaby,TEXT("Here's what I believe.")},
    {99.76,101.38,ESpeaker::Barnaby,TEXT("A town isn't buildings.")},
    {101.38,103.3,ESpeaker::Barnaby,TEXT("It's people who decide to stay.")},
    {103.3,104.67,ESpeaker::Barnaby,TEXT("And you stayed.")},
    {104.78,107.49,ESpeaker::Barnaby,TEXT("So. If you'll have me, I'd like to help.")},
    {107.49,109.7,ESpeaker::Barnaby,TEXT("I've got a wagon full of bunting,")},
    {109.7,113.32,ESpeaker::Barnaby,TEXT("a lot of opinions about flowerboxes, and one very good idea:")},
    {113.32,116.36,ESpeaker::Barnaby,TEXT("every one of you deserves a place to call your own.")},
    {116.46,118.74,ESpeaker::Barnaby,TEXT("Pick a spot. Any spot.")},
    {118.74,121.6,ESpeaker::Barnaby,TEXT("Well, not the middle, I've got plans for the middle.")},
    {121.6,123.1,ESpeaker::Barnaby,TEXT("But anywhere else!")},
    {123.1,125.81,ESpeaker::Barnaby,TEXT("Plant your flag, and it's yours.")}
};
}

void ACampHUD::DrawOpening(double Seconds)
{
    const float W=Canvas->SizeX,Ht=Canvas->SizeY;
    const float Unit=FMath::Min(W/1024.f,Ht/576.f);
    const auto Ink=FLinearColor(.003f,.006f,.007f,1.f);
    const auto Gold=FLinearColor(1,.637f,.237f);
    auto Caption=[&](const FString& Text,float X,float Y,float Px,FLinearColor Color,float Max)
    {
        auto Measure=FSlateApplication::Get().GetRenderer()->GetFontMeasureService();
        const FSlateFontInfo Font(GEngine->GetLargeFont(),FMath::Max(8,FMath::RoundToInt(Px*.648f*Unit)),Px>=22?"Regular":"Bold");
        const auto Size=Measure->Measure(Text,Font);
        const float Scale=FMath::Min(1.f,Max/FMath::Max(1.f,float(Size.X)));
        const FVector2D Pos(FMath::RoundToInt(X-Size.X*.5*Scale),FMath::RoundToInt(Y-Size.Y*.5*Scale));
        FCanvasTextItem Label(Pos,FText::FromString(Text),Font,Color);
        Label.Scale=FVector2D(Scale,Scale);
        Label.EnableShadow(Ink,FVector2D(Unit,Unit));
        Canvas->DrawItem(Label);
        return float(Size.X)*Scale;
    };
    DrawRect(Ink,0,0,W,Ht*.048f);
    DrawRect(Ink,0,Ht*.954f,W,Ht*.046f);
    bool Film=false;
#if !UE_BUILD_SHIPPING
    Film=FParse::Param(FCommandLine::Get(),TEXT("IntroReview"));
#endif
    if (!Film) Caption(TEXT("X    Skip"),W-49*Unit,Ht*.023f,14,Gold,96*Unit);
    for (const auto& L:Lines)
    {
        if (Seconds<L.In || Seconds>=L.Out) continue;
        const int32 Start=FMath::FloorToInt(Ht*.7f);
        const int32 Bottom=FMath::CeilToInt(Ht*.954f);
        for (int32 Y=Start;Y<Bottom;++Y)
        {
            const float A=FMath::SmoothStep(Ht*.702f,Ht*.866f,Y+.5f);
            DrawRect(FLinearColor(.003f,.006f,.007f,A*.938f),0,Y,W,1);
        }
        const auto* Name=L.Who==ESpeaker::Clem?TEXT("CLEM"):L.Who==ESpeaker::Bramble?TEXT("BRAMBLE"):
            L.Who==ESpeaker::Barnaby?TEXT("MAYOR HALE"):L.Who==ESpeaker::Baxter?TEXT("BAXTER"):TEXT("TWO OLD FRIENDS");
        const float Label=Caption(Name,W*.5f,Ht*.844f,17,Gold,W*.73f);
        for (float Side:{-1.f,1.f})
        {
            const float X=W*.5f+(Label*.5f+34.f*Unit)*Side;
            DrawRect(FLinearColor(.87f,.46f,.15f,.83f),X-21*Unit,Ht*.844f,42*Unit,1.1f*Unit);
        }
        Caption(L.Words,W*.5f,Ht*.903f,26,FLinearColor(1,.956f,.852f),W*.9f);
        break;
    }
    const float Black=1.-FMath::SmoothStep(0.,.72,Seconds)+FMath::SmoothStep(126.8,128.86,Seconds);
    if (Black>0) DrawRect(FLinearColor(0,0,0,Black),0,0,W,Ht);
}
