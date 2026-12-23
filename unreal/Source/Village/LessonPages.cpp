#include "Camp.h"
#include "CampRules.h"
#include "VillageCanvas.h"
#include "Fonts/CompositeFont.h"
#include "HAL/PlatformMisc.h"
#include "Misc/Paths.h"

namespace
{
using namespace VillageInk;
using V=FVector2D;
constexpr uint32 Ink=0x392316, Wine=0x743921, Gold=0xffdd92, Milk=0xfff0c9;

FSlateFontInfo Face(float Pixels,bool Heading,bool Bold)
{
    // Use the installed serif face when available. There is no font file in
    // the package, and the ordinary UI font is a complete fallback.
    static const TSharedPtr<const FCompositeFont> Book=[]()->TSharedPtr<const FCompositeFont>
    {
#if PLATFORM_WINDOWS
        const auto Path=FPlatformMisc::GetEnvironmentVariable(TEXT("SystemRoot"))/TEXT("Fonts/georgiab.ttf");
        if (FPaths::FileExists(Path))
            return MakeShared<FCompositeFont>(TEXT("Georgia"),Path,EFontHinting::Auto,EFontLoadingPolicy::LazyLoad);
#endif
        return nullptr;
    }();
    const float Size=FMath::Max(8.f,Pixels*.73f);
    if (Heading && Book) return FSlateFontInfo(Book,Size,TEXT("Georgia"));
    return FSlateFontInfo(GEngine->GetLargeFont(),Size,Bold || Heading?TEXT("Bold"):TEXT("Regular"));
}

struct FLessonPaper : FPage
{
    UCanvas& ScreenCanvas;
    TSharedRef<FSlateFontMeasure> Font;
    FLessonPaper(UCanvas& C,float X0,float Y0,float Scale):FPage(X0,Y0,Scale),ScreenCanvas(C),
        Font(FSlateApplication::Get().GetRenderer()->GetFontMeasureService()) {}

    void Paint() { ScreenCanvas.K2_DrawTriangle(nullptr,MoveTemp(Art)); }
    void Corner(double L,double T,double W,double H,double R,FLinearColor C)
    {
        Box(L+R,T,W-2*R,H,C);
        Quad({L,T+R},{L+R,T},{L+R,T+H},{L,T+H-R},C);
        Quad({L+W-R,T},{L+W,T+R},{L+W,T+H-R},{L+W-R,T+H},C);
    }
    void Leather(double W,double H,double Header=0)
    {
        Corner(2,6,W,H,13,Dye(0x1c0d06,.38f));
        Corner(0,0,W,H,12,Dye(0x2a130b));
        Corner(2,2,W-4,H-5,11,Dye(0xac6437));
        Corner(3,4,W-6,H-8,10,Dye(0x64351f));
        Corner(6,6,W-12,H-12,9,Dye(0x482314));
        Corner(9,9,W-18,H-18,8,Dye(0x5b2d1d));
        for (double I=17;I<W-16;I+=8)
            for (double J:{7.,H-8}) Box(I,J,4.8,1.1,Dye(0xe6b772,.83f));
        for (double I=17;I<H-16;I+=8)
            for (double J:{7.,W-8}) Box(J,I,1.1,4.8,Dye(0xe6b772,.83f));
        for (double I:{14.,W-14}) for (double J:{14.,H-15}) Pin(I,J,0xc8924b);
        if (Header>0)
        {
            const double L=12,Span=W-2*L,Depth=H-Header-13;
            Corner(L,Header,Span,Depth,7,Dye(0xb67a42));
            Corner(L+1,Header+1,Span-2,Depth-3,6,Dye(0xe6bb79));
            Corner(L+3,Header+3,Span-6,Depth-7,5,Dye(0xf5dba3));
            Corner(L+6,Header+5,Span-12,Depth-11,5,Dye(0xf8e4b8));
            // Small flecks in the paper use fixed positions so they don't
            // shimmer as the camera moves behind the card.
            for (int I=1;I<=72;++I)
            {
                const double X0=L+9+FMath::Fmod(I*83.7,Span-22),Y0=Header+8+FMath::Fmod(I*68.33,Depth-17);
                Box(X0,Y0,1+I%3,.72,Dye(0xeed4a5));
            }
        }
    }
    void Print(const FString& Line,double Left,double Center,double Limit,float Size,uint32 Colour,
        bool Heading=false,bool Bold=false,bool Middle=false,float Alpha=1.f)
    {
        if (Line.IsEmpty()) return;
        auto Style=Face(Size*Z,Heading,Bold);
        auto Extent=Font->Measure(Line,Style);
        if (Extent.X>Limit*Z)
        {
            Style=Face(Size*Z*Limit*Z/Extent.X,Heading,Bold);
            Extent=Font->Measure(Line,Style);
        }
        const double L=Left*Z+(Middle?(Limit*Z-Extent.X)*.5:0.);
        FCanvasTextItem Text(V(FMath::RoundToInt(X+L),FMath::RoundToInt(Y+Center*Z-Extent.Y*.5)),
            FText::FromString(Line),Style,Dye(Colour,Alpha));
        // A composite serif has no UObject. Canvas also checks its runtime
        // cache font before drawing, even with an explicit Slate face.
        if (!Text.Font) Text.Font=GEngine->GetLargeFont();
        ScreenCanvas.DrawItem(Text);
    }
    TArray<FString> Wrap(const FString& Text,double Limit,float Size,bool Heading=false)
    {
        TArray<FString> Words,Lines;
        Text.ParseIntoArrayWS(Words);
        const auto FontInfo=Face(Size*Z,Heading,false);
        FString Current;
        for (const auto& Word:Words)
        {
            FString Next=Current.IsEmpty()?Word:Current+TEXT(" ")+Word;
            if (!Current.IsEmpty() && Font->Measure(Next,FontInfo).X>Limit*Z)
            {
                Lines.Add(Current);
                Current=Word;
            }
            else Current=Next;
        }
        if (!Current.IsEmpty()) Lines.Add(Current);
        return Lines;
    }
    void Gem(double X0,double Y0,double R,uint32 Colour)
    {
        Quad({X0,Y0-R},{X0+R,Y0},{X0,Y0+R},{X0-R,Y0},Dye(Colour));
        Tri({X0,Y0-R},{X0+R,Y0},{X0-R,Y0},Dye(0xffe7ab,.45f));
    }
    // One simple picture for each thing that can be picked.
    void Emblem(const FString& Id,double PX,double PY,FLinearColor Hue)
    {
        const auto Wood=Dye(0x7a4a2b),Iron=Dye(0x707a80),Pale=Dye(0xfff0cd);
        auto Bar=[&](double A,double B,double C,double D,double Wide,FLinearColor Colour)
        {
            const FVector2D Way=FVector2D(C-A,D-B).GetSafeNormal()*Wide*.5,Out(-Way.Y,Way.X);
            Tri({PX+A+Out.X,PY+B+Out.Y},{PX+C+Out.X,PY+D+Out.Y},{PX+C-Out.X,PY+D-Out.Y},Colour);
            Tri({PX+A+Out.X,PY+B+Out.Y},{PX+C-Out.X,PY+D-Out.Y},{PX+A-Out.X,PY+B-Out.Y},Colour);
        };
        Corner(PX-47,PY-47,94,94,47,Hue.CopyWithNewOpacity(.24f));
        if (Id==TEXT("farmer") || Id==TEXT("vegetable"))
        {
            for (int I=-1;I<=1;++I) Bar(0,-14,I*17,-41,8,Dye(0x5d8a3f));
            Tri({PX-17,PY-17},{PX+17,PY-17},{PX,PY+39},Dye(0xe08434));
            Corner(PX-17,PY-24,34,19,9,Dye(0xe08434));
        }
        else if (Id==TEXT("builder") || Id==TEXT("smith"))
        {
            if (Id==TEXT("smith"))
            {
                Corner(PX-35,PY+5,70,16,5,Iron);
                Tri({PX-57,PY+7},{PX-33,PY+6},{PX-33,PY+18},Iron);
                Box(PX-11,PY+19,22,13,Iron);
                Corner(PX-25,PY+30,50,11,4,Iron);
            }
            const double L=Id==TEXT("smith")?-14:20;
            Bar(-23,L+10,14,L-33,9,Wood);
            Bar(-1,L-47,27,L-23,20,Id==TEXT("smith")?Hue:Iron);
        }
        else if (Id==TEXT("hunter"))
        {
            Bar(-30,33,31,-29,6,Wood);
            Tri({PX+42,PY-41},{PX+17,PY-33},{PX+35,PY-15},Iron);
            Bar(-33,36,-39,16,7,Hue);
            Bar(-33,36,-14,40,7,Hue);
        }
        else if (Id==TEXT("miner") || Id==TEXT("blade"))
        {
            Bar(-25,37,17,-24,9,Wood);
            Bar(-20,-31,15,-29,12,Iron);
            Bar(13,-31,39,5,12,Iron);
        }
        else if (Id==TEXT("cook") || Id==TEXT("pie"))
        {
            Tri({PX-42,PY+7},{PX+42,PY+7},{PX+26,PY+31},Iron);
            Tri({PX-42,PY+7},{PX+26,PY+31},{PX-26,PY+31},Iron);
            Corner(PX-43,PY-15,86,23,11,Dye(0xd99a4b));
            for (int I=-1;I<=1;++I) Bar(I*21-6,-11,I*21+6,3,5,Dye(0x9c4031));
            for (int I=-1;I<=1;++I) Bar(I*15,-24,I*15+5,-39,4,Pale);
        }
        else if (Id==TEXT("clothier"))
        {
            Corner(PX-28,PY-36,56,12,4,Wood);
            Corner(PX-28,PY+25,56,12,4,Wood);
            Box(PX-20,PY-24,40,49,Hue);
            for (int I=0;I<4;++I) Box(PX-20,PY-15+I*11,40,3,Pale);
            Bar(20,14,43,-29,4,Iron);
        }
        else if (Id==TEXT("mark"))
            for (int I=0;I<4;++I) Corner(PX-37+I*10,PY-37+I*10,74-I*20,74-I*20,37-I*10,I%2?Pale:Hue);
        else if (Id==TEXT("matchstick"))
        {
            Bar(-23,38,9,-13,6,Dye(0xe3bb80));
            Tri({PX-4,PY-11},{PX+27,PY-13},{PX+17,PY-45},Dye(0xf28a34));
            Tri({PX+4,PY-12},{PX+20,PY-13},{PX+15,PY-31},Dye(0xffdf77));
        }
        else if (Id==TEXT("whistle"))
        {
            Bar(-38,14,34,-15,18,Pale);
            for (int I=0;I<3;++I) Bar(-14+I*16,5-I*6,-9+I*16,3-I*6,6,Wood);
            Bar(-35,15,-42,35,4,Hue);
        }
        else if (Id==TEXT("seed"))
        {
            Corner(PX-20,PY-9,40,43,19,Dye(0x79553a));
            Bar(-7,2,8,25,4,Dye(0xb58b5c));
            Bar(0,-7,1,-28,5,Hue);
            Tri({PX+1,PY-27},{PX+25,PY-39},{PX+13,PY-19},Hue);
            Tri({PX+1,PY-23},{PX-22,PY-33},{PX-11,PY-14},Hue);
        }
        else if (Id==TEXT("candle"))
        {
            Corner(PX-31,PY+27,62,11,5,Dye(0xc59543));
            Box(PX-12,PY-13,24,41,Pale);
            Bar(0,-13,1,-21,3,Wood);
            Tri({PX-8,PY-19},{PX+9,PY-19},{PX+2,PY-44},Dye(0xf4c158));
        }
        else Gem(PX,PY,25,0xae4c23);
    }
    void Cottage(double X0,double Y0,const FHouseLook& Look)
    {
        auto Paint=[](const FString& Hex){return FLinearColor::FromSRGBColor(FColor::FromHex(Hex));};
        const auto Wall=Paint(Look.Wall),Roof=Paint(Look.Roof),Trim=Paint(Look.Trim);
        const bool Twin=Look.Shape==TEXT("double"), High=Look.Shape==TEXT("loft"), Lean=Look.Shape==TEXT("crooked");
        Oval(X0,Y0+3,79,9,Dye(0x87502c,.28f));
        const int Bays=Twin?2:1;
        for (int B=0;B<Bays;++B)
        {
            const double W=Twin?32.:52.,L=X0+(Twin?B*59.-30.:0.);
            const double Top=Y0-(High?76.:Twin?41.+B*11:53.),Peak=Top-(High?23.:34.);
            const double Tip=L+(Lean?21.:0.),Offset=Lean?10.:0.;
            Box(L+W*.44,Peak-4,12,38,Trim);
            Box(L+W*.44-2,Peak-6,16,5,Roof);
            Quad({L-W+Offset,Top},{L+W+Offset,Top},{L+W,Y0},{L-W,Y0},Wall);
            Tri({L-W+Offset,Top},{L+W+Offset,Top},{Tip,Peak},Wall);
            Box(L-W,Y0-4,W*2,5,Trim);
            for (double Side:{-1.,1.})
            {
                Stroke({L+Side*W+Offset,Top},{L+Side*W,Y0},5,Trim);
                Stroke({Tip,Peak+1},{L+Offset+Side*(W+7),Top+5},11,Trim);
                Stroke({Tip,Peak-2},{L+Offset+Side*(W+9),Top+2},10,Roof);
            }
            Stroke({L+Offset-W,Top},{L+Offset+W,Top},4,Trim);
            Box(L-10,Y0-32,20,32,Trim);
            Box(L-7,Y0-29,14,28,Roof);
            Oval(L+4,Y0-13,1.5,1.5,Dye(Gold));
            for (int Side:{-1,1})
            {
                const double Pane=L+Side*W*.61+Offset*.3;
                Box(Pane-7,Y0-32,14,17,Trim);
                Box(Pane-5,Y0-30,10,13,Dye(0xffdf80));
                Box(Pane-.8,Y0-30,1.6,13,Trim);
            }
            const double Attic=High?Top+12:Top-10;
            Oval(Tip,Attic,7,7,Trim);
            Oval(Tip,Attic,4.5,4.5,Dye(0xffde83));
            if (High) Box(L-W,Top+24,W*2,5,Trim);
        }
    }
};
}

void ACampHUD::DrawQuest(const FString& Head,const FString& Title,const FString& Why,const FString& Info,
    const FString& Hint,const FString& Toward,const FString& Teaching,float Ratio,float Top)
{
    const float Scale=FMath::Clamp(FMath::Min(Canvas->SizeX/1160.f,Canvas->SizeY/735.f),.72f,1.28f);
    FLessonPaper Page(*Canvas,15,Top,Scale);
    const auto Reason=Page.Wrap(Why,299,15.7f);
    const auto Action=Page.Wrap(Info,299,16.5f);
    const auto Advice=Page.Wrap(Teaching,287,15.6f);
    const double Split=81+20*Reason.Num(),Note=Split+24*Action.Num()+8;
    const double Bottom=Note+(Advice.Num()?12+Advice.Num()*20:0),Height=Bottom+52;
    QuestFoot=Top+Height*Scale;
    QuestWide=15+348*Scale;
    Page.Leather(348,Height,65);
    if (Reason.Num()) Page.Box(26,Split,296,1,Dye(0xaf7438,.47f));
    if (Advice.Num()) Page.Box(26,Note+1,2.6,20*Advice.Num(),Dye(0xb18043));
    Page.Box(26,Bottom+4,296,1,Dye(0xaf7438,.46f));
    Page.Box(37,Height-13,274,4,Dye(0x683c1e));
    if (Ratio>0) Page.Box(37,Height-13,274*FMath::Clamp(Ratio,0.f,1.f),4,Dye(0xe4ac41));
    Page.Gem(30,27,5,0xf6c462);
    Page.Paint();
    Page.Print(Head,43,26,275,13.7f,Gold,false,true);
    Page.Print(Title,24,49,298,21.7f,Milk,true);
    for (int I=0;I<Reason.Num();++I) Page.Print(Reason[I],26,87+I*20,297,15.7f,Wine);
    for (int I=0;I<Action.Num();++I) Page.Print(Action[I],26,Split+16+I*23,297,16.5f,Ink,false,true);
    for (int I=0;I<Advice.Num();++I) Page.Print(Advice[I],35,Note+10+I*20,285,15.6f,0x6a482a);
    Page.Print(Hint,26,Bottom+22,Toward.IsEmpty()?297:235,15.2f,Wine,false,true);
    Page.Print(Toward,265,Bottom+22,58,14.7f,0x6d391c,false,true,true);
}

void ACampHUD::DrawMessages(const ACamper& Camper,float Top,float Limit)
{
    const auto& Session=Camper.GetSession();
    if (Session.Feed.IsEmpty() && Session.Notices.IsEmpty()) return;
    const float Scale=FMath::Clamp(FMath::Min(Canvas->SizeX/1160.f,Canvas->SizeY/735.f),.72f,1.28f);
    const double Now=FPlatformTime::Seconds();
    // Wrap to the width of the quest card. The centre stays free for the
    // player and the bottom stays free for the tool they are using.
    auto Show=[&](const FString& Line,double Until,uint32 Colour,FLinearColor Edge)
    {
        if (Until<=Now || Top+31*Scale>Limit) return;
        FLessonPaper Row(*Canvas,15,Top,Scale);
        const auto Lines=Row.Wrap(Line,315,16.f);
        const float Height=12.f+Lines.Num()*20.f;
        if (Top+Height*Scale>Limit || Lines.IsEmpty()) return;
        const float Alpha=FMath::Min(1.,(Until-Now)*2.);
        Edge.A=Alpha;
        Row.Corner(0,0,348,Height,5,Dye(0x382315,.95f*Alpha));
        Row.Box(4,4,3,Height-8,Edge);
        Row.Paint();
        for (int I=0;I<Lines.Num();++I)
            Row.Print(Lines[I],17,16+20*I,315,16,Colour,false,false,false,Alpha);
        Top+=(Height+5)*Scale;
    };
    for (int I=Session.Notices.Num()-1;I>=0;--I)
    {
        const auto& N=Session.Notices[I];
        Show(FString::Printf(TEXT("Player %d %s"),N.Slot,N.bReturned?TEXT("returned"):TEXT("left")),
            N.Until,Milk,FLinearColor::FromSRGBColor(FColor::FromHex(CampRules::Colors[N.Slot-1])));
    }
    for (int I=Session.Feed.Num()-1;I>=0;--I)
    {
        const auto& Note=Session.Feed[I];
        Show(Note.Line,Note.Until,Note.Personal?Gold:Milk,Dye(Note.Personal?0xe9a859:0x8bba96));
    }
}

// Film captions. The picture keeps the whole screen and the words sit low.
void ACampHUD::DrawFilm(const FLessonView& View,double Age)
{
    using namespace VillageInk;
    const float W=Canvas->SizeX,H=Canvas->SizeY,S=FMath::Min(W/1000.f,H/600.f),Bar=H*.052f;
    const FLinearColor Dark(.004f,.004f,.004f,1.f);
    FLessonPaper Page(*Canvas,W*.5f-430*S,0,S);
    const auto Lines=Page.Wrap(View.Speech->Line,790,22);
    if (Lines.Num())
    {
        const float Tall=(66.f+29.f*Lines.Num())*S,Start=H-Bar-Tall-62*S;
        constexpr int32 Bands=36;
        const float Step=(H-Start)/Bands;
        for (int32 I=0;I<Bands;++I)
            DrawRect(FLinearColor(Dark.R,Dark.G,Dark.B,.86f*FMath::SmoothStep(0.f,.62f,(I+.5f)/Bands)),
                0,Start+I*Step,W,Step+.6f);
        Page.Y=H-Bar-Tall;
        const float Alpha=FMath::SmoothStep(0.,.22,Age);
        Page.Print(View.Speech->Speaker.ToUpper(),0,16,860,16,Gold,false,true,true,Alpha);
        for (int32 I=0;I<Lines.Num();++I) Page.Print(Lines[I],20,46+29*I,820,22,Milk,false,false,true,Alpha);
    }
    DrawRect(Dark,0,0,W,Bar);
    DrawRect(Dark,0,H-Bar,W,Bar+1);
    Page.Y=H-Bar*.5f;
    Page.Print(TEXT("F   Next          Esc   Skip"),560,0,300,13,Gold,false,true,true,.8f);
    // Open and close on black.
    const double Out=View.Index+1==View.Count?FMath::SmoothStep(0.,.5,Age-View.Speech->Length()):0.;
    const double Fade=FMath::Max(Out,View.Index?0.:1.-FMath::SmoothStep(.1,.9,Age));
    if (Fade>0) DrawRect(FLinearColor(0,0,0,float(Fade)),0,0,W,H);
}

bool ACampHUD::DrawLesson(const ACampState& State,const ACamper& Camper)
{
    using namespace VillageInk;
    const auto View=Camper.LessonWindow(State.Story);
    if (!View.Task) return false;
    // Nothing over the picture while Ezgi finds the first stone with her foot.
    if (Camper.Alighting(State,View)) return true;
    const auto& Task=*View.Task;
    const float W=Canvas->SizeX,H=Canvas->SizeY,S=FMath::Min(W/1000.f,H/650.f);
    if (View.Speech)
    {
        if (View.Scene) { DrawFilm(View,State.StageTime()-Camper.FilmAt); return true; }
        FLessonPaper Page(*Canvas,W*.5f-370*S,0,S);
        const auto Lines=Page.Wrap(View.Speech->Line,664,20);
        const float Height=122+Lines.Num()*25;
        Page.Y=H-(Height+20)*S;
        Page.Leather(740,Height,49);
        Page.Sprig(28,29,1);
        Page.Box(33,Height-51,674,1,Dye(0xc79a58));
        Page.Paint();
        Page.Print(View.Speech->Speaker,104,28,396,23,Milk,true);
        Page.Print(FString::Printf(TEXT("%d  /  %d"),View.Index+1,View.Count),623,28,79,15,Gold,false,true,true);
        for (int I=0;I<Lines.Num();++I) Page.Print(Lines[I],37,73+25*I,663,20,Ink);
        Page.Print(TEXT("F   /   Space   /   Click to continue"),37,Height-31,425,14.5f,Wine,false,true);
        Page.Print(TEXT("Esc   Skip"),616,Height-31,87,14.5f,Wine,false,true,true);
        return true;
    }
    DrawRect(Dye(0x140d08,.54f),0,0,W,H);
    if (View.Picking)
    {
        const auto* Lot=FVillagePlan::Get().Lots.Find(Task.Place.Lot);
        const FPickPage Grid(View.Count);
        const float Width=Grid.Width(),Tall=Grid.Height();
        const bool Flags=Task.Key==TEXT("pick_ribbon"),Sure=Camper.SureOf>0 && Camper.SureOf==Camper.DesignIndex+1;
        FLessonPaper Page(*Canvas,(W-Width*S)*.5f,(H-Tall*S)*.5f,S);
        Page.Leather(Width,Tall,77);
        Page.Sprig(37,49,1);
        Page.Sprig(Width-37,49,-1);
        for (int I=0;I<View.Count;++I)
        {
            const auto Spot=Grid.At(I);
            const double X0=Spot.X,Y0=Spot.Y-96;
            const bool Pick=Camper.DesignIndex==I;
            Page.Corner(X0,Y0+96,200,204,9,Dye(Pick?0x762918:0xbe9152));
            Page.Corner(X0+3,Y0+99,194,198,7,Dye(Pick?0xffdf81:0xe4be80));
            Page.Corner(X0+6,Y0+102,188,192,5,Dye(Pick?0xffefc6:0xf5dba8));
            if (Lot) Page.Cottage(X0+100,Y0+222,Lot->Looks[I]);
            else if (!Flags) Page.Emblem(Task.OptionIds[I],X0+100,Y0+165,FLinearColor::FromSRGBColor(FColor::FromHex(Task.Pictures[I])));
            else
            {
                const auto Colour=FLinearColor::FromSRGBColor(FColor::FromHex(Task.Pictures[I]));
                Page.Box(X0+43,125,114,7,Dye(0x6a3a1e));
                Page.Box(X0+62,124,76,60,Colour);
                Page.Tri({X0+62,184},{X0+138,184},{X0+100,225},Colour);
                Page.Box(X0+62,128,76,4,Dye(0xffe0a8,.63f));
                Page.Gem(X0+100,168,13,0xffedc2);
            }
            if (Pick) Page.Gem(X0+100,Y0+105,9,0xae4c23);
        }
        Page.Paint();
        FString Title=Flags?FString(TEXT("Choose your bunting")):Task.Text;
        Title.RemoveFromEnd(TEXT("."));
        Page.Print(Title,108,45,Width-216,26,Milk,true,false,true);
        for (int I=0;I<View.Count;++I)
        {
            const auto Spot=Grid.At(I);
            const bool Notes=Task.Details.IsValidIndex(I) && !Task.Details[I].IsEmpty();
            const auto Parts=Page.Wrap(Task.Options[I],178,17,true);
            const double Name=Spot.Y+(Notes?127:168);
            for (int J=0;J<Parts.Num();++J)
                Page.Print(Parts[J],Spot.X+11,Name+J*20-10*(Parts.Num()-1),178,17,Ink,true,false,true);
            if (!Notes) continue;
            const auto Small=Page.Wrap(Task.Details[I],176,14);
            for (int J=0;J<Small.Num();++J)
                Page.Print(Small[J],Spot.X+12,Name+22+J*17,176,14,Wine,false,false,true);
        }
        Page.Print(Sure?Task.Confirm:FString(TEXT("Click a picture   or   use the arrow keys and press F")),
            28,Tall-38,Width-56,Sure?18:16,Wine,Sure,!Sure,true);
        return true;
    }
    const auto& Card=Task.Card;
    FLessonPaper Page(*Canvas,W*.5f-331*S,0,S);
    TArray<TArray<FString>> Rows;
    double Bottom=119;
    for (const auto& Line:Card.Lines)
    {
        Rows.Add(Page.Wrap(Line,534,18));
        Bottom+=Rows.Last().Num()*23+16;
    }
    const auto Closing=Page.Wrap(Card.Closing,570,19,true);
    const double Height=Bottom+100+Closing.Num()*25;
    Page.Y=(H-Height*S)*.5;
    Page.Leather(662,Height,90);
    Page.Sprig(46,60,1);
    Page.Sprig(616,60,-1);
    double Y0=119;
    for (const auto& Row:Rows)
    {
        Page.Gem(53,Y0+7,6,0xa74424);
        Y0+=Row.Num()*23+16;
    }
    Page.Box(66,Bottom,530,1,Dye(0xad7645,.69f));
    Page.Gem(331,Bottom,6,0x8c4925);
    Page.Corner(158,Height-65,346,35,7,Dye(0x5a301d));
    Page.Paint();
    const auto Label=View.Archive?FString::Printf(TEXT("FIELD JOURNAL     /     %d OF %d"),View.Index+1,View.Count):
        TEXT("LESSON COMPLETE     /     ")+Task.Giver.ToUpper();
    Page.Print(Label,80,31,502,14,Gold,false,true,true);
    Page.Print(Card.Title,110,59,442,28,Milk,true,false,true);
    Y0=119;
    for (const auto& Row:Rows)
    {
        for (const auto& Line:Row) { Page.Print(Line,72,Y0+7,534,18,Ink); Y0+=23; }
        Y0+=16;
    }
    for (int I=0;I<Closing.Num();++I) Page.Print(Closing[I],46,Bottom+26+25*I,570,19,Wine,true,false,true);
    Page.Print(View.Archive?TEXT("Left / Right     Browse        F     Back"):
        TEXT("F   or   click to keep in your journal"),165,Height-47,332,16,Milk,false,true,true);
    return true;
}
