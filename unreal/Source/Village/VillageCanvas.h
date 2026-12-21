#pragma once
#include "CoreMinimal.h"
#include "Engine/Canvas.h"
#include "Engine/Engine.h"
#include "CanvasItem.h"
#include "Fonts/FontMeasure.h"
#include "Framework/Application/SlateApplication.h"

namespace VillageInk
{
inline FLinearColor Dye(uint32 RGB,float Opacity=1)
{
    auto C=FLinearColor::FromSRGBColor(FColor(uint8(RGB>>16),uint8(RGB>>8),uint8(RGB)));
    C.A=Opacity;
    return C;
}

struct FPage
{
    using Point=FVector2D;
    TArray<FCanvasUVTri> Art;
    float X,Y,Z;
    FPage(float Left,float Top,float Scale) : X(Left),Y(Top),Z(Scale) {}
    Point Screen(Point P) const { return {X+P.X*Z,Y+P.Y*Z}; }
    auto Writer(UCanvas& Canvas) const
    {
        auto Measure=FSlateApplication::Get().GetRenderer()->GetFontMeasureService();
        return [this,&Canvas,Measure](FString Line,double Left,double Down,double Limit,FLinearColor Colour,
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
            Canvas.DrawItem(Text);
        };
    }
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
};
}
