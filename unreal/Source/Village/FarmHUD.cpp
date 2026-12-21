#include "Camp.h"
#include "Engine/Canvas.h"
#include "Engine/Engine.h"
#include "GameFramework/PlayerController.h"
#include "CanvasItem.h"
#include "Fonts/FontMeasure.h"
#include "Framework/Application/SlateApplication.h"

namespace
{
// Draw the wood, metalwork and paper in one canvas batch. All letters and
// names stay live so a new record can arrive while the page is open.
FLinearColor Dye(uint32 RGB,float Opacity=1)
{
    auto C=FLinearColor::FromSRGBColor(FColor(uint8(RGB>>16),uint8(RGB>>8),uint8(RGB)));
    C.A=Opacity;
    return C;
}

struct FNoticeboard
{
    using Point=FVector2D;
    TArray<FCanvasUVTri> Art;
    float X,Y,Z;
    Point Screen(Point P) const { return {X+P.X*Z,Y+P.Y*Z}; }
    void Tri(Point A,Point B,Point C,FLinearColor Ink)
    {
        auto& T=Art.AddDefaulted_GetRef();
        T.V0_Pos=Screen(A); T.V1_Pos=Screen(B); T.V2_Pos=Screen(C);
        T.V0_Color=T.V1_Color=T.V2_Color=Ink;
    }
    void Quad(Point A,Point B,Point C,Point D,FLinearColor Ink)
    {
        Tri(A,B,C,Ink); Tri(A,C,D,Ink);
    }
    void Box(double L,double T,double W,double H,FLinearColor C)
    {
        Quad({L,T},{L+W,T},{L+W,T+H},{L,T+H},C);
    }
    void Stroke(Point A,Point B,double R,FLinearColor C)
    {
        const auto V=B-A;
        const auto D=Point(-V.Y,V.X).GetSafeNormal()*R*.5;
        Quad(A-D,B-D,B+D,A+D,C);
    }
    void Oval(double L,double T,double W,double H,FLinearColor C)
    {
        Point Last(L+W,T);
        for (int I=1;I<=12;++I)
        {
            const double U=I*UE_DOUBLE_PI/6;
            const Point P(L+W*FMath::Cos(U),T+H*FMath::Sin(U));
            Tri({L,T},Last,P,C);
            Last=P;
        }
    }
    void Pin(double L,double T,uint32 C)
    {
        Oval(L+2,T+4,6,5,Dye(0x341b0d,.29f));
        Oval(L,T+1,5.8,5.8,Dye(0x552a19));
        Oval(L,T,5.3,5.3,Dye(C));
        Oval(L-1.2,T-1.9,2,1.4,Dye(0xfff3c2,.84f));
    }
    void Sprig(double L,double T,int Side)
    {
        const auto Stem=Dye(0xf7cf83);
        Stroke({L,T},{L+Side*55,T-7},1.8,Stem);
        for (int I=0;I<4;++I)
        {
            const Point Foot(L+Side*(8+I*11),T-1.4*I);
            for (int S:{-1,1})
            {
                const Point Tip=Foot+Point(Side*12,S*(12-I));
                const Point Mid=(Foot+Tip)*.5,V(2.7*Side,-3.6*S);
                Tri(Foot,Mid-V,Tip,Dye(0xdca456));
                Tri(Foot,Mid+V,Tip,Stem);
            }
        }
        Oval(L+Side*57,T-7,3,3,Stem);
    }
    void Paper(double L,double T,double H,int S,uint32 C,uint32 PinColour)
    {
        constexpr double W=398;
        const auto Corner=[&](double U,double V){return Point(L+U+S*V*.023,T+V-S*U*.011);};
        const Point A=Corner(0,0),B=Corner(W,0),D=Corner(0,H),E=Corner(W,H);
        for (double Drop:{8.,3.})
        {
            const Point Offset(.42*Drop,Drop);
            Quad(A+Offset,B+Offset,E+Offset,D+Offset,Drop>5?Dye(0x552714):Dye(0x381b0c));
        }
        Quad(A,B,E,D,Dye(C));
        Stroke(A,B,2,Dye(0xfff5d8));
        Stroke(D,E,2,Dye(0xd4a55f));
        Tri(E-Point(17,0),E-Point(0,17),E-Point(16,14),Dye(0xbf8b48,.54f));
        Tri(E-Point(15,0),E-Point(0,15),E,Dye(0xfff5ce));
        Pin(L+15,T+11,PinColour);
        Pin(L+W-16,T+11-S*4,PinColour);
    }
    void Paint(UCanvas& Canvas)
    {
        Art.Reserve(3200);
        FRandomStream Grain(2703);
        const auto Dark=Dye(0x351b15),Edge=Dye(0xf1b965),Walnut=Dye(0x63331f);
        Box(3,8,896,544,Dye(0x160f0b,.66f));
        Box(0,0,896,544,Dark);
        // Alternating planks with worn edges, grain and knots.
        for (int I=0;I<9;++I)
        {
            const double T=3+I*60;
            Box(4,T,888,57,Dye(I%2?0x91512c:0x804326));
            Box(5,T,886,2,Dye(0xc77c40));
            Box(5,T+54,886,3,Walnut);
            for (int J=0;J<28;++J)
            {
                const double L=Grain.FRandRange(22,799),V=T+Grain.FRandRange(4,52);
                const double W=FMath::Min(870.-L,double(Grain.FRandRange(26.f,200.f)));
                const double Y1=Grain.FRandRange(-2,2);
                Tri({L,V},{L+.47*W,V+Y1-1.6},{L+W,V},J%3?Dye(0x6d361f):Dye(0xa56032));
            }
            const double Knot=Grain.FRandRange(38,853);
            Oval(Knot,T+22,23,5,Walnut);
            Oval(Knot,T+22,20,4,Dye(0xb26b39));
            Oval(Knot,T+22,11,3,Walnut);
        }
        for (double L:{3.,870.})
        {
            Box(L,4,23,534,Walnut);
            Box(L,4,19,532,Dye(0xb46832));
            Box(L,4,3,531,Edge);
            Box(L+13,8,2,522,Dye(0x985328));
        }
        for (double T:{2.,526.})
        {
            Box(-4,T,904,16,Walnut);
            Box(-4,T,904,12,Dye(0xb56b35));
            Box(-4,T,904,2,Edge);
            for (double L:{13.,881.}) Pin(L,T+6,0xc48c48);
        }
        // The title is inlaid on a green tablet. Little ears of wheat flank it.
        for (int J=0;J<3;++J)
        {
            const double Pad=J==0?0:J==1?3:5;
            const auto Colour=J==0?Dark:J==1?Edge:Dye(0x18453b);
            Box(266+Pad,5+Pad,364-2*Pad,53-2*Pad,Colour);
            for (int S:{-1,1})
            {
                const double L=448+S*(182-Pad);
                Tri({L,5+Pad},{L+S*(23-Pad),31.5},{L,58-Pad},Colour);
            }
        }
        Sprig(316,35,-1); Sprig(580,35,1);
        Paper(38,72,246,1,0xffebbd,0xbe4130);
        Paper(462,68,246,-1,0xffefca,0x236a60);
        Paper(43,329,125,-1,0xe1e5b7,0x246951);
        Paper(456,333,125,1,0xffe5ad,0xc74c2b);
        for (double L:{60.,480.})
            for (int J=0;J<8;++J)
                Box(L,112+24*J,352,J?1:1.6,J?Dye(0xdcbb82):Dye(0xa6703a));
        Box(29,469,838,52,Dye(0x3c2119,.78f));
        Box(29,469,838,1.6,Dye(0xcb8851));
        Canvas.K2_DrawTriangle(nullptr,MoveTemp(Art));
    }
};
}

void ACampHUD::DrawFarm(const ACampState& State,const ACamper& Camper)
{
    const auto& S=State.Story;
    const auto& F=S.Farm;
    if (!S.HasFarm() || !F.People.IsValidIndex(Camper.Slot-1)) return;
    const auto& R=FFarmRules::Get();
    const auto& Person=F.People[Camper.Slot-1];
    const auto& Bag=S.Hunt.For(Camper.Slot).Bag;
    const FLinearColor Ink(.012f,.037f,.041f,.94f),Gold(1,.69f,.28f),Cream(1,.94f,.8f),Mint(.48f,.9f,.7f);
    const float W=Canvas->SizeX,H=Canvas->SizeY;
    const float Z=FMath::Min(W/944.f,H/590.f);
    const float X=W*.5f-448*Z,Y=H*.5f-272*Z;
    if (Camper.bGardenShot && !Camper.bJournal)
    {
        // These are interruptible camera cues. Keep the live image clear
        // and leave the normal instructions up as soon as you move.
        FString Line;
        if (S.Phase==FFamilyStory::Morning) Line=S.Page()->Entrance;
        else if (!S.Done(TEXT("mend_hat"))) Line=FStoryBook::Get().Task(TEXT("dress_crow"))->Line;
        if (!Line.IsEmpty())
        {
            const FString Caption=TEXT("Hazel     ")+Line;
            float Width,Height;
            GetTextSize(Caption,Width,Height,GEngine->GetSmallFont(),1.27f*Z);
            DrawRect(Ink,(W-Width)*.5f-20*Z,H-64*Z,Width+40*Z,Height+19*Z);
            DrawText(Caption,Cream,(W-Width)*.5f,H-55*Z,GEngine->GetSmallFont(),1.27f*Z);
        }
        return;
    }
    if (Camper.bJournal)
    {
        DrawRect(FLinearColor(0,0,0,.56f),0,0,W,H);
        FNoticeboard Surface{{},X,Y,Z};
        Surface.Paint(*Canvas);
        auto Measure=FSlateApplication::Get().GetRenderer()->GetFontMeasureService();
        const auto Brown=Dye(0x412717),Pine=Dye(0x224f3f),Rust=Dye(0x823619);
        auto Write=[&](FString Line,double Left,double Down,double Limit,FLinearColor Colour,
            float Size=15,bool Bold=false,bool Center=false)
        {
            const FSlateFontInfo Font(GEngine->GetLargeFont(),FMath::Max(8,FMath::RoundToInt(Size*.72f*Z)),
                Bold?"Bold":"Regular");
            auto Extent=Measure->Measure(Line,Font);
            // Keep other players' long names from crossing into the next column.
            if (Extent.X>Limit*Z)
            {
                const FString Full=Line;
                int32 N=Full.Len();
                do
                {
                    --N;
                    if (N>0 && (uint32(Full[N-1])&0xfc00u)==0xd800u) --N;
                    Line=Full.Left(N)+TEXT("...");
                    Extent=Measure->Measure(Line,Font);
                } while (N>0 && Extent.X>Limit*Z);
            }
            const double L=X+Left*Z+(Center?(Limit*Z-Extent.X)*.5:0.);
            FCanvasTextItem Text(FVector2D(FMath::RoundToInt(L),FMath::RoundToInt(Y+Down*Z-Extent.Y*.5)),
                FText::FromString(Line),Font,Colour);
            Canvas->DrawItem(Text);
        };
        Write(TEXT("HAZELETT  VILLAGE"),36,39,192,Cream,14,true,true);
        Write(TEXT("The Garden Board"),320,31,256,Cream,24,true,true);
        Write(FString::Printf(TEXT("Farming   /   Level %lld"),Camper.Skills.Level(TEXT("farming"))),664,39,195,Cream,15,true,true);
        Write(TEXT("Heaviest harvests"),69,93,338,Pine,19,true,true);
        Write(TEXT("On our scarecrow"),490,93,336,Rust,19,true,true);
        int32 Entries=0,Gifts=0;
        for (int32 I=0;I<F.People.Num();++I)
        {
            const int32 Holder=F.Record(I+1);
            const auto& G=F.People[I];
            if (Holder)
            {
                const auto& Best=F.People[Holder-1];
                const double Down=124+Entries++*24;
                Write(R.Crops[I].Name,66,Down,104,Brown,15,true);
                Write(FString::Printf(TEXT("%d g"),Best.Best[I]),173,Down,82,Pine,15,true);
                Write(Best.Name,264,Down,145,Brown);
            }
            if (G.Gift.Count)
            {
                const double Down=124+Gifts++*24;
                Write(G.Name,486,Down,144,Brown);
                Write(G.Gift.Item,639,Down,194,Rust,15,true);
            }
        }
        if (!Entries) Write(TEXT("Bring in the first harvest to set a record."),69,124,348,Pine,14);
        if (!Gifts) Write(TEXT("Who will give the scarecrow its first gift?"),484,124,353,Rust,14);
        int32 InCrate=0;
        for (const auto& Stack:Person.Delivery.Goods) InCrate+=Stack.Count;
        Write(TEXT("Your vegetables"),69,353,338,Pine,18,true,true);
        Write(FString::Printf(TEXT("In your bag   %d / %d         In your crate   %d"),R.BagLimit-F.Room(Bag),R.BagLimit,InCrate),
            65,381,350,Brown,15,true,true);
        Write(S.Town.Find(Camper.Slot)?TEXT("Deliveries wait beside your mailbox."):
            TEXT("Deliveries wait by Hazel's seed table."),65,405,350,Brown,14,false,true);
        Write(TEXT("Press E at the fire to share one vegetable."),65,428,350,Pine,14,false,true);
        Write(TEXT("Thanks from the garden"),490,351,336,Rust,18,true,true);
        if (!Person.Feed.Num()) Write(TEXT("No visitors yet."),482,385,354,Brown,15,false,true);
        for (int32 J=0;J<FMath::Min(4,Person.Feed.Num());++J)
            Write(Person.Feed[Person.Feed.Num()-1-J],482,376+J*20,360,Brown,14);
        Write(TEXT("Z   New bed or size        F   Place        U   Move        Y   Pack empty bed        T   Choose        E   Tend"),38,483,820,Cream,14,true,true);
        Write(TEXT("T   Skills          K   Bestiary and supplies          J  /  Esc   Close board"),38,507,820,Gold,14,true,true);
        return;
    }
    if (S.Phase==FFamilyStory::Sleep || PlayerOwner->bShowMouseCursor) return;
    const auto Here=Camper.GetActorLocation();
    const auto Use=Camper.GardenUse(S,true);
    const auto Help=Camper.GardenUse(S,false);
    const auto Facing=Camper.GetControlRotation().Yaw;
    FString Top,Hint;
    if (Help.Action==Garden::ReadBoard)
    {
        Top=Help.Hint;
        Hint=TEXT("Harvest records and scarecrow gifts");
    }
    else if (Use.Action==Garden::Place || Use.Action==Garden::Move)
    {
        const auto Aim=R.Ahead(Here,Facing,Use.Option);
        const bool Clear=F.Space(Aim,Facing,Use.Option,Use.Id);
        Top=Clear?Use.Hint:TEXT("Leave room for the village and other beds");
        Hint=Use.Id?TEXT("U   Cancel move"):TEXT("Z   Bed size     /     Building 5 and 15 unlock larger beds");
    }
    else if (Help.Action==Garden::Pick || Help.Action==Garden::Donate || Help.Action==Garden::Claim)
    {
        Top=Help.Hint;
        Hint=Help.Action==Garden::Donate?TEXT("Give one vegetable to the village."):
            Help.Action==Garden::Pick?TEXT("Return tomorrow for more berries."):TEXT("A friend left this for you.");
    }
    else if (const auto* B=F.Nearest(Here,Facing))
    {
        const auto& Grower=F.People[B->Owner-1];
        Top=Grower.Name+FString::Printf(TEXT("    /    %d x %d    /    "),B->Side,B->Side);
        if (B->Grown()) Top+=FString(Garden::Grade(B->Best))+TEXT(" ")+R.Crops[B->Crop-1].Name;
        else if (!B->Plants) Top+=TEXT("Empty");
        else Top+=(B->Watered?TEXT("Watered    /    "):TEXT("Thirsty    /    "))+FString::FromInt(B->Plants)+TEXT(" planted");
        Hint=Help.Hint;
        if (Help.Action==Use.Action && Help.Id==Use.Id) Hint.Reset();
        if (!Hint.Len() && B->Watered && !B->Grown()) Hint=B->Mystery?TEXT("Finish the scarecrow."):TEXT("Come back tomorrow.");
        if (B->Owner==Camper.Slot && !B->Plants && Person.Harvest) Hint+=TEXT("    U   Move    Y   Pack");
    }
    else if (!Use.Action && S.Done(TEXT("show_harvest")) &&
        (Person.Delivery.Goods.Num() || (S.Day==5 && FVector::Dist2D(Here,R.SeedTable.At())<1250)))
    {
        Top=TEXT("Z   New bed      /      J then T   Garden board");
        if (Person.Delivery.Goods.Num()) Hint=TEXT("A harvest is waiting in your crate.");
    }
    if (Top.IsEmpty()) return;
    const float Scale=FMath::Min(1.24f,Z);
    const float Left=W-16-343*Scale;
    DrawRect(Ink,Left,109,343*Scale,(Hint.IsEmpty()?35:59)*Scale);
    DrawRect(Mint,Left,109,3*Scale,(Hint.IsEmpty()?35:59)*Scale);
    float Down=118;
    for (const auto* Line:{&Top,&Hint})
    {
        float L,B;
        GetTextSize(*Line,L,B,GEngine->GetSmallFont(),1.f);
        DrawText(*Line,Line==&Top?Gold:Cream,Left+13*Scale,Down,GEngine->GetSmallFont(),
            Scale*FMath::Min(1.09f,316.f/FMath::Max(1.f,L)));
        Down+=23*Scale;
    }
}
