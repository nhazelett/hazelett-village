#include "ValleyScene.h"
#include "Camp.h"
#include "CampScenery.h"
#include "Components/PointLightComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "Materials/MaterialInterface.h"

namespace ValeView
{
void BeaconLight(ACampState& State,FVector P,double Angle)
{
    if(!CampScenery::Visible(State)) return;
    const FRotator R(0,Angle,0);
    if(CampScenery::Model(TEXT("lantern_post")))
    {
        auto* Post=CampScenery::Piece(State,TEXT("lantern_post"),FTransform(R,P));
        if(auto* Material=CampScenery::Shader(TEXT("M_ValeLantern")))
        {
            // The post pivot is at ground level. Centre the light within
            // the glass and leave the crossed braces opaque.
            const FVector Wick=P+R.Vector()*62.+FVector(0,0,186.);
            if(auto* Pane=Post->CreateDynamicMaterialInstance(0,Material))
                Pane->SetVectorParameterValue(TEXT("Wick"),FLinearColor(Wick.X,Wick.Y,Wick.Z));
        }
    }
    else CampScenery::Shape(State,TEXT("Cylinder"),P+FVector(0,0,120),{.17,.17,2.4},TEXT("654023"));
    const FVector Lamp=P+R.Vector()*37+FVector(0,0,216);
    auto* L=NewObject<UPointLightComponent>(&State);
    L->SetMobility(EComponentMobility::Movable);
    L->SetCastShadows(false);
    L->SetWorldLocation(Lamp);
    L->SetLightColor({1,.51f,.19f});
    L->SetAttenuationRadius(454);
    L->SetIntensity(2460);
    L->MaxDrawDistance=6300.f;
    L->RegisterComponent();
}

void Bridges(ACampState& State)
{
    const FColor Stone[]={Dye(TEXT("91836d")),Dye(TEXT("766f62")),Dye(TEXT("867969")),Dye(TEXT("706e66")),Dye(TEXT("a29a85"))};
    const FColor Pale=Dye(TEXT("b1a68b")), Moss=Dye(TEXT("777b48")),Iron=Dye(TEXT("454340"));
    const FColor Logs=Dye(TEXT("67442a")),Heart=Dye(TEXT("90633a")),Gilt=Dye(TEXT("eeb65d"));
    const FColor Oak[]={Dye(TEXT("94663d")),Dye(TEXT("ab7f51")),Dye(TEXT("805a36")),Dye(TEXT("976f46")),Dye(TEXT("ac7947"))};
    const bool Show=CampScenery::Visible(State);
    for(const auto& B:Vale::Crossings)
    {
        const bool Arch=B.Type==Vale::Stone;
        const double L=B.HalfLength*100.,W=B.Width*50.;
        const FVector Dir=Axis(B.Along),Across=Axis(B.Along.Turn());
        const FRotator Face=Dir.Rotation();
        auto Deck=[&](double X,double Y,double H=0.)
        {
            return At(B.Center,B.Deck(.01*X))+Dir*X+Across*Y+FVector(0,0,H);
        };
        Mesh Art,Hit;
        FRandomStream R(7603+int(B.Type));
        const int Cuts=FMath::CeilToInt(2*L/(Arch?64.:36.));
        for(int I=0;I<Cuts;++I)
        {
            const double X0=FMath::Lerp(-L,L,double(I)/Cuts),X1=FMath::Lerp(-L,L,double(I+1)/Cuts);
            Hit.Quad(Deck(X0,-W),Deck(X1,-W),Deck(X1,W),Deck(X0,W),Pale);
            if(!Show) continue;
            const double X=(X0+X1)*.5;
            const FRotator Slope=(Deck(X1,0)-Deck(X0,0)).Rotation();
            const double Width=(Deck(X1,0)-Deck(X0,0)).Size();
            if(Arch)
            {
                const double Segment=2*W/6.;
                for(int J=0;J<6;++J)
                {
                    const double Left=J==0?-W:(-W+J*Segment+(I%2?18.:-17.));
                    const double Right=J==5?W:(-W+(J+1)*Segment+(I%2?18.:-17.));
                    Art.Box(Deck(X,(Left+Right)*.5,-9.5+R.FRandRange(-.8,.6)),
                        {Width-.7,Right-Left-.7,19},Stone[R.RandRange(0,4)],Slope);
                }
                Art.Box(Deck(X,0,-26),{Width+1.,W*2,19},Stone[3],Slope);
                // The voussoirs follow a shallow elliptical arch. Deep
                // abutments come down to gravel at both ends of the span.
                const double U=FMath::Abs(X)/L;
                const double Drop=42.+195.*FMath::Pow(U,4.);
                for(int S:{-1,1})
                {
                    Art.Box(Deck(X,S*(W-18),-Drop*.5),{Width+1,38.,Drop},Stone[R.RandRange(0,3)],Slope);
                    Art.Box(Deck(X,S*(W-18),-Drop),{Width+2.,52,34},I%5?Pale:Stone[1],Slope);
                    for(int Layer=0;Layer<3;++Layer)
                        Art.Box(Deck(X,S*(W-17),13+Layer*25.),{Width-.5,35,24},
                            R.FRand()<.072?Moss:Stone[R.RandRange(0,4)],Slope);
                    Art.Box(Deck(X,S*(W-17),80),{Width-.16,44,11.5},Pale,Slope);
                }
            }
            else
            {
                Art.Box(Deck(X,0,-6.),{Width-1.3,W*2+R.FRandRange(0,11),12.},Oak[R.RandRange(0,4)],Slope);
                for(int S:{-1,1}) Art.Box(Deck(X,S*(W-48),.6),{3.2,3.2,1.8},Iron,Slope);
            }
        }
        const int Segments=FMath::CeilToInt(2.*L/238.);
        for(int I=0;I<=Segments;++I)
        {
            const double X=FMath::Lerp(-L,L,double(I)/Segments);
            for(int S:{-1,1})
            {
                const double Y=S*(W-17);
                const bool End=I==0 || I==Segments;
                if(I<Segments)
                {
                    const double Next=FMath::Lerp(-L,L,double(I+1)/Segments);
                    Hit.Beam(Deck(X,Y,48),Deck(Next,Y,48),Arch?36.:20.,96.,Logs);
                    if(!Arch)
                    {
                        Art.Beam(Deck(X,Y,-23),Deck(Next,Y,-23),26,27,Logs);
                        Art.Beam(Deck(X,Y,91),Deck(Next,Y,91),18,15,Heart);
                        Art.Beam(Deck(X,Y,38),Deck(Next,Y,38),11,11,Logs);
                        if(I%2)Art.Beam(Deck(X,Y,37),Deck(Next,Y,91),8,9,Heart);
                        else Art.Beam(Deck(X,Y,91),Deck(Next,Y,37),8,9,Heart);
                    }
                }
                if(!Arch)
                {
                    const bool Pile=(I%3==0 || End);
                    const double Down=Pile?318.:40.;
                    Art.Box(Deck(X,Y,(107.-Down)*.5),{21.,23.,107.+Down},Logs,Face);
                    Art.Box(Deck(X,Y,107),{26.,26.,8},Heart,Face);
                    for(double H:{23.,80.})Art.Box(Deck(X,Y,H),{22.,24.,5},Iron,Face);
                    // Put the near lamp opposite the sign at the Rill
                    // junction, leaving its message visible from the bridge.
                    const int LampSide=(I?-1:1)*(B.Type==Vale::OakFoot?-1:1);
                    if(End && S==LampSide) BeaconLight(State,Deck(X,Y),Face.Yaw-S*90.);
                }
                else if(End)
                {
                    // The lantern has an integral stone base. Sink it into a
                    // broad square plinth on the outside of the parapet.
                    const double Side=S*(W+28);
                    for(int K=0;K<6;++K)
                    {
                        Art.Box(Deck(X,Side,-43.+K*25.),{129,122,24},Stone[(I+K)%5],Face);
                        Art.Box(Deck(X,Side,-30.+K*25.),{125,118,4},Stone[3],Face);
                    }
                    Art.Box(Deck(X,Side,10),{138,129,17},Pale,Face);
                    Art.Box(Deck(X,Side,95),{136,126,7},Moss,Face);
                    Art.Box(Deck(X,Side,107),{147,137,18},Pale,Face);
                    Hit.Box(Deck(X,Side,52),{129,122,126},Stone[1],Face);
                    BeaconLight(State,Deck(X,Side,92),Face.Yaw-S*90.);
                }
                else if(I%4==0)
                {
                    Art.Box(Deck(X,Y,53),{59,52,107},Stone[1],Face);
                    Art.Box(Deck(X,Y,107),{67,61,16},Pale,Face);
                    Art.Box(Deck(X,Y,77),{60,53,6},Moss,Face);
                    Art.Box(Deck(X,Y,118),{34,34,15},Gilt,Face);
                }
            }
        }
        Hit.Build(State,*FString::Printf(TEXT("SpanCollision_%d"),int(B.Type)),Surface::Hidden,true,false);
        Art.Build(State,*FString::Printf(TEXT("Span_%d"),int(B.Type)),Surface::Paint);
    }

    // Paired white posts bracket the shallow water, with shin-high stones
    // to either side. Players can wade straight across without jumping.
    if(!Show) return;
    int32 Index=0;
    for(XY P:Vale::Fords)
    {
        const bool Main=Index<2;
        const XY Along=Main?XY{0,1}:XY{1,0};
        const XY Right=Along.Turn();
        const double Bank=Main?16.:7.5;
        Mesh Mark,Glass;
        for(double S:{-1.,1.})for(double Side:{-1.,1.})
        {
            const XY Base=P+Along*(S*Bank)+Right*(Side*3.1);
            const FVector Pole=Land(Base,-.19);
            Mark.Box(Pole+FVector(0,0,88),{16,16,175},Logs);
            Mark.Box(Pole+FVector(0,0,155),{18,18,34},Pale);
            Mark.Box(Pole+FVector(0,0,144),{20,20,7},Dye(TEXT("216865")));
            Glass.Box(Pole+FVector(0,0,160),{18.5,18.5,12},Pale);
            Mark.Box(Pole+FVector(0,0,176),{21,21,8},Gilt);
            for(int K=0;K<5;++K)
            {
                const XY StoneAt=P+Along*(S*(K+.53)*Bank/5.)+Right*(Side*(3.4+.47*FMath::Sin(4*K+S)));
                if(CampScenery::Model(TEXT("rock_slate")))
                    CampScenery::Piece(State,TEXT("rock_slate"),FTransform(FRotator(0,121*K,0),
                        Land(StoneAt,-.08),FVector(.52,.64,.22+.09*(K%2))));
            }
        }
        if(auto* Pane=Glass.Build(State,*FString::Printf(TEXT("FordLamp_%d"),Index),Surface::Paint,false,false))
            if(auto* Glow=CampScenery::Shader(TEXT("M_ValeLamp")))Pane->SetMaterial(0,Glow);
        Mark.Build(State,*FString::Printf(TEXT("Wade_%d"),Index++),Surface::Paint);
    }
}
}
