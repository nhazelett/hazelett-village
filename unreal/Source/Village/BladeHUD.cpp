#include "Camp.h"
#include "Engine/Canvas.h"
#include "Engine/Engine.h"
#include "EngineUtils.h"
#include "GameFramework/PlayerController.h"
#include "GameFramework/PlayerState.h"

void ACampHUD::DrawCombat(const ACampState& State,const ACamper& Local)
{
    using namespace BladeRules;
    const auto& Blade=Local.Blade;
    const float W=Canvas->SizeX,H=Canvas->SizeY;
    const float S=FMath::Clamp(FMath::Min(W/1080.f,H/640.f),.76f,1.32f);
    const double Now=State.StageTime();
    const FLinearColor Ink(.004f,.018f,.021f,.88f),Gold(1.f,.65f,.20f),Cream(1.f,.93f,.78f);
    const FLinearColor Red(1.f,.115f,.06f),Green(.40f,.87f,.67f);
    auto* Font=GEngine->GetSmallFont();
    auto Label=[&](FString Line,float X,float Y,FLinearColor Tint,float Size=1.f)
    {
        float U=0,V=0;
        GetTextSize(Line,U,V,Font,S*Size);
        X=FMath::Clamp(X,U*.5f+11*S,W-U*.5f-11*S);
        DrawRect(Ink,X-U*.5f-10*S,Y-V*.5f-5*S,U+20*S,V+10*S);
        DrawText(Line,Tint,X-U*.5f,Y-V*.5f,Font,S*Size);
    };
    auto Bar=[&](float X,float Y,float Len,float Height,float Fill,FLinearColor Color)
    {
        DrawRect(Ink,X-2,Y-2,Len+4,Height+4);
        DrawRect(FLinearColor(.10f,.11f,.097f,.93f),X,Y,Len,Height);
        if (Fill>0) DrawRect(Color,X,Y,Len*FMath::Clamp(Fill,0.f,1.f),Height);
    };
    const bool Hurt=Now-Blade.Hurt<.36;
    if (Hurt)
    {
        // A short edge tint leaves the enemy tell, blade and target readable.
        const float Opacity=.33f*(1.f-FMath::Clamp(float((Now-Blade.Hurt)/.36),0.f,1.f));
        const float Strip=FMath::Max(1.f,FMath::RoundToFloat(H*.006f));
        for (int I=0;I<25;++I)
        {
            const float Edge=Strip*I;
            const FLinearColor Hue(.86f,.042f,.015f,Opacity*FMath::Square(1.f-I/25.f));
            DrawRect(Hue,Edge,Edge,W-2*Edge,Strip);
            DrawRect(Hue,Edge,H-Edge-Strip,W-2*Edge,Strip);
            DrawRect(Hue,Edge,Edge+Strip,Strip,H-2*Edge-2*Strip);
            DrawRect(Hue,W-Edge-Strip,Edge+Strip,Strip,H-2*Edge-2*Strip);
        }
    }
    DrawRect(Ink,16,H-78*S,224*S,60*S);
    DrawText(TEXT("Health"),Cream,27,H-70*S,Font,S);
    DrawText(TEXT("Stamina"),Cream,27,H-46*S,Font,S);
    Bar(16+78*S,H-64*S,133*S,7*S,float(Blade.Life)/(Health+Local.Skills.Heart),Hurt?Cream:FLinearColor(.93f,.25f,.14f));
    Bar(16+78*S,H-40*S,133*S,6*S,Blade.Energy/State.Story.Kitchen.For(Local.Slot).MaxStamina(),Now-Blade.Denied<.38?Gold:Green);

    for (int I=0;I<State.Pack.Num();++I)
    {
        const auto& T=State.Pack[I];
        const bool Selected=I+1==Blade.Focus;
        const double Distance=FVector::Dist2D(T.Point,Local.GetActorLocation());
        if (!T.Life || T.Buried() || Distance>2210 || Blade.Down()) continue;
        FVector2D P;
        if (!PlayerOwner->ProjectWorldLocationToScreen(State.ThornLabel(I),P) ||
            P.X<14 || P.X>W-14 || P.Y<0 || P.Y>H-70) continue;
        P.Y=FMath::Max(P.Y,90.*S);
        const bool TellNow=T.Phase==Tell || T.Phase==Attack;
        const auto Color=TellNow?(T.Spin?Red:Gold):Cream;
        if (Selected || Now-T.Hurt<3.8 || TellNow || Distance<600)
        {
            const float Span=T.Boss?93.f:T.Kind==DeepWood::Mossback?61.f:37.f;
            Bar(P.X-Span*S,P.Y,2*Span*S,(T.Boss?7:4)*S,float(T.Life)/T.MaxLife(),Color);
            if (Selected)
            {
                const FVector2D D(P.X,P.Y+18*S);
                for (int SX:{1,-1}) for (int SY:{1,-1})
                    DrawLine(D.X+SX*6*S,D.Y,D.X,D.Y+SY*7*S,Gold,2*S);
            }
        }
        if (TellNow)
        {
            const bool Mine=T.Target==Local.Slot;
            const double Left=Local.WarningLeft(T,Now);
            if (Mine && Left<=0.) continue;
            const bool Covered=Mine && !T.Spin && Blade.Action==Guard &&
                T.At+T.Strike().Contact()>Blade.ParryStart+Parry && Blade.Energy>=BlockCost;
            const bool AccentNow=Mine && !Covered && Accented(T.Spin,Left);
            const FString Cue=Mine?(T.Spin?TEXT("DODGE"):Covered?TEXT("GUARD"):TEXT("PARRY")):
                (T.Spin?TEXT("SPIN"):TEXT("LUNGE"));
            Label(Cue,P.X,P.Y-18*S,AccentNow?Cream:Color,AccentNow?1.21f:1.04f);
            // The two jaws arrive at the ends of the health bar together.
            // Even without the hue, the close and flash signal the beat.
            if (Mine && !Covered)
            {
                const double U=FMath::Clamp((Left-Accent(T.Spin))/
                    (T.Strike().Contact()-Accent(T.Spin)),0.,1.);
                const float Gap=S*float(39.+25.*U);
                const float Y=P.Y-18*S;
                const float Size=(AccentNow?9.f:6.f)*S;
                for (int Side:{-1,1})
                {
                    const float Inside=P.X+Side*Gap;
                    for (int Up:{-1,1})
                    {
                        DrawLine(Inside,Y,Inside+Side*Size,Y+Up*Size,Ink,5*S);
                        DrawLine(Inside,Y,Inside+Side*Size,Y+Up*Size,AccentNow?Cream:Color,3*S);
                    }
                }
            }
        }
        else if (T.Phase==Stunned) Label(TEXT("Staggered"),P.X,P.Y-17*S,Green);
        else if (Selected || (Distance<(T.Wild()?900:1570) && T.Phase==Nest))
            Label(T.Name(),P.X,P.Y-17*S,Cream);
    }
    const float X=.5f*W,Y=H-126*S;
    if (Blade.Down())
    {
        const ACamper* Rescuer=nullptr;
        for (TActorIterator<ACamper> It(GetWorld());It;++It)
            if (*It!=&Local && It->Blade.Helping==Local.Slot) { Rescuer=*It; break; }
        if (Rescuer)
        {
            Label(TEXT("A friend is helping you up"),X,Y,Green,1.19f);
            Bar(X-100*S,Y+23*S,200*S,6*S,(Now-Rescuer->Blade.HelpAt)/HelpTime,Green);
        }
        else
        {
            Label(TEXT("Hold R to get up at the campfire"),X,Y,Gold,1.16f);
            Bar(X-100*S,Y+23*S,200*S,6*S,Blade.Helping?(Now-Blade.HelpAt)/RespawnTime:0.,Gold);
        }
        return;
    }
    if (const auto* Friend=Local.FindFriend(Blade.Helping))
    {
        const FString Name=Friend->GetPlayerState()?Friend->GetPlayerState()->GetPlayerName():FString(TEXT("a friend"));
        Label(FString::Printf(TEXT("Hold E to help %s up"),*Name),X,Y,Green,1.15f);
        if (Blade.Helping) Bar(X-100*S,Y+22*S,200*S,6*S,(Now-Blade.HelpAt)/HelpTime,Green);
        return;
    }
    if (Blade.Waiting)
        Label(TEXT("Safe until you move or act"),X,Y,Green,1.08f);
    else if (Blade.Response && Now<Blade.CounterUntil)
        Label(Blade.Response==Riposte?TEXT("Parried!   Click to riposte"):TEXT("Perfect dodge!   Click to counter"),X,Y,Gold,1.15f);
    else if (Local.CatchKind==Catch && Now-Local.CatchAt<.47 && !Blade.Attacking())
        Label(TEXT("Blocked"),X,Y,Gold);
    else if (Now-Blade.Denied<.69)
        Label(TEXT("Catch your breath"),X,Y,Gold);
    else if (Now-Local.CameraChanged<1.6)
        Label(Local.bSteadyBlade?TEXT("Steady camera"):TEXT("Impact camera"),X,Y,Cream);
    else if (Blade.LastCut && !Local.AtMarker())
    {
        const int Act=Blade.LastCut;
        const double Age=Now-Blade.LastCutAt;
        const double End=Moves[Act].Duration;
        if (Act==Light2 && Age>=End+.25 && Age<End+.9)
            Label(TEXT("Click   Thrust"),X,Y,Gold);
        else if (Act>=Light1 && Act<=Light4 && Age<End+.23)
        {
            for (int I=Light1;I<=Light4;++I)
            {
                const float U=X+(I-2.5f)*21*S;
                const float R=(I==Act && Age<Moves[Act].First+.12?7:5)*S;
                const auto Hue=I==Act?Gold:I<Act?Green:Cream*.55f;
                for (int J:{1,-1}) for (int K:{1,-1})
                    DrawLine(U+J*R,Y,U,Y+K*R,Hue,I<=Act?3*S:1*S);
            }
        }
        else if (Age<End)
        {
            const TCHAR* Name=Act==Leap?TEXT("Ember Rush"):Act==Heavy?TEXT("Skybreak"):
                Act==Dash?TEXT("Dash cut"):Act==Thrust?TEXT("Thrust"):Act==ReturnCut?TEXT("Return cut"):
                Act==Riposte?TEXT("Riposte"):TEXT("");
            Label(Name,X,Y,Act==Heavy?Gold:Green,1.11f);
        }
    }
    if (Local.AtMarker()) return;
    const bool Small=W<920;
    const FString Tip=Small ? TEXT("Click   Cut     Right   Guard     Shift   Dodge") :
        TEXT("Click   Cut     Hold   Heavy     Right   Parry / guard     Tap Shift   Dodge");
    Label(Tip,(W+214*S)*.5f,H-45*S,Cream,Small?.87f:1.f);
}
