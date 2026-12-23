#include "Camp.h"
#include "Engine/Canvas.h"
#include "Engine/Engine.h"
#include "GameFramework/PlayerController.h"
#include "GameFramework/PlayerState.h"

namespace
{
const FLinearColor Ink(.043f,.018f,.009f,.94f),Gold(1,.69f,.28f),Cream(1,.94f,.8f),Mint(1,.84f,.55f);
}

void ACampHUD::DrawHunt(const ACampState& State,const ACamper& Camper)
{
    const auto& Story=State.Story;
    const auto& H=Story.Hunt;
    const auto& A=H.For(Camper.Slot);
    const auto& R=FHuntRules::Get();
    if (A.Owner.IsEmpty() || Camper.Blade.Down() || Camper.Paddling()) return;
    const auto Now=State.StageTime();
    const auto P=Camper.GetActorLocation();
    const float W=Canvas->SizeX,Y=Canvas->SizeY,S=FMath::Clamp(FMath::Min(W/1080.f,Y/655.f),.7f,1.34f);
    auto Label=[&](const FString& Text,float X,float Down,FLinearColor Tint,float Size=1.08f)
    {
        float L,B;
        GetTextSize(Text,L,B,GEngine->GetSmallFont(),S*Size);
        DrawRect(Ink,X-L*.5f-10*S,Down-5*S,L+20*S,B+10*S);
        DrawText(Text,Tint,X-L*.5f,Down,GEngine->GetSmallFont(),S*Size);
    };
    FString Caption;
    const auto* Prey=A.Prey.IsEmpty()?nullptr:H.Animals.FindByPredicate([&](const auto& Animal){ return Animal.Id==A.Prey; });
    if (Prey && !A.Drawn)
    {
        // Four corners round the animal, so it is clear which one you have.
        const auto& Kind=Prey->Kind();
        FVector2D Mid,Up;
        const FVector Body=Prey->At(Now)+FVector(0,0,Kind.Height*.5);
        if (PlayerOwner->ProjectWorldLocationToScreen(Body,Mid) &&
            PlayerOwner->ProjectWorldLocationToScreen(Body+FVector(0,0,Kind.Height*.8),Up))
        {
            const float Half=FMath::Clamp(float((Up-Mid).Size()),17*S,130*S),Arm=Half*.42f;
            for (int32 I:{-1,1}) for (int32 J:{-1,1})
            {
                const float X=Mid.X+I*Half,Z=Mid.Y+J*Half;
                DrawLine(X,Z,X-I*Arm,Z,Ink,5*S);
                DrawLine(X,Z,X,Z-J*Arm,Ink,5*S);
                DrawLine(X,Z,X-I*Arm,Z,Gold,2.4f*S);
                DrawLine(X,Z,X,Z-J*Arm,Gold,2.4f*S);
            }
        }
        const FString Name=Kind.Name.ToLower();
        const double Reach=FStoryBook::Get().Task(TEXT("watch_hare"))->Place.Radius;
        if (Prey->Studied&CampRules::Roster::Bit(Camper.Slot))
            Label(TEXT("You know the ")+Name+TEXT("    /    Tab   Let go"),W*.5f,Y-162*S,Mint);
        else if (A.Subject.IsEmpty())
            Label(Prey->Away?FString(TEXT("You startled it. Wait for it to settle.")):
                FVector::Dist2D(Prey->At(Now),P)>Reach?TEXT("Walk closer to the ")+Name:
                FString(TEXT("Hold still a moment")),W*.5f,Y-162*S,Cream);
    }
    else if (!A.Drawn && !Camper.UsingPost() && !(Camper.bInWood && Camper.Blade.Focus))
        if (const auto* Seen=H.Ahead(P,float(Camper.GetControlRotation().Yaw),Camper.bInWood,Story);
            Seen && !(Seen->Studied&CampRules::Roster::Bit(Camper.Slot)))
            Label(TEXT("Tab    Lock on to the ")+Seen->Kind().Name.ToLower(),W*.5f,Y-162*S,Mint);
    if (!A.Subject.IsEmpty())
    {
        const auto* K=R.Kind(A.Subject==TEXT("lesson")?TEXT("hare"):A.Subject);
        const float Fraction=A.Watch/FStoryBook::Get().Task(TEXT("watch_hare"))->Seconds;
        Label(TEXT("Watching    /    ")+K->Name,W*.5f,Y-162*S,Mint);
        DrawRect(Ink,W*.5f-105*S,Y-136*S,210*S,6*S);
        DrawRect(Gold,W*.5f-105*S,Y-136*S,FMath::Clamp(Fraction,0.f,1.f)*210*S,6*S);
    }
    if (A.Drawn)
    {
        const auto Tint=Now<A.LastArrow+R.Reload?Gold:Cream;
        const float X=W*.5f,Mid=Y*.5f;
        for (int32 I=0;I<4;++I)
        {
            const float X1=I<2?0.f:I==2?-1.f:1.f,Z=I>=2?0.f:I==0?1.f:-1.f;
            for (int32 J=0;J<2;++J)
                DrawLine(X+X1*4*S,Mid+Z*4*S,X+X1*12*S,Mid+Z*12*S,J?Tint:Ink,(J?2:4)*S);
        }
        DrawRect(Tint,X-1,Mid-1,3,3);
        Caption=A.Contest?TEXT("Aim at the moving bullseye    /    Click to shoot"):TEXT("Click   Shoot      Q   Put away      J   Field journal");
        if (A.Contest)
        {
            FVector Bull;
            float Lift=0;
            FVector2D Where;
            if (A.Target(Now,Bull,Lift)>=0 && Lift>.4f)
            {
                if (PlayerOwner->ProjectWorldLocationToScreen(Bull+FVector(0,0,82),Where) && Where.X>58 && Where.X<W-58)
                    Label(TEXT("Wren's Mark"),Where.X,Where.Y,Gold,.97f);
                else
                    Label(FRotator::NormalizeAxis((Bull-P).Rotation().Yaw-Camper.GetControlRotation().Yaw)<0?
                        TEXT("<    Turn left"):TEXT("Turn right    >"),W*.5f,Y*.36f,Gold);
            }
        }
    }
    else if (Camper.UsingPost() || A.Pending)
    {
        const double Age=Now-H.Spin;
        const auto* Lesson=Story.Focus(Camper.Slot);
        const bool Learning=Lesson && Lesson->Key==TEXT("spin_post") && !A.Contest;
        const bool NeedRoll=Learning && A.Block && !A.Roll;
        const bool NeedBlock=Learning && !A.Block;
        Caption=TEXT("Click   Strike     /     Hold right   Block     /     Tap Shift   Roll");
        if (A.Pending && Age<R.Impact)
        {
            const auto* Peer=Camper.HasAuthority()?nullptr:Camper.GetPlayerState();
            const double Left=R.Impact-Age-(Peer?BladeRules::ResponseLead(Peer->GetPingInMilliseconds()):0.);
            const float U=FMath::Clamp(float(1.-Left/R.Impact),0.f,1.f);
            const bool Ready=Left<=R.RollProtection;
            const TCHAR* Cue=NeedBlock?TEXT("Hold right mouse to block"):
                !Ready?TEXT("Watch the sack"):NeedRoll?TEXT("Tap Shift now!"):TEXT("Block or roll!");
            Label(Cue,W*.5f,Y-162*S,Ready || NeedBlock?Gold:Cream);
            DrawRect(Ink,W*.5f-105*S,Y-136*S,210*S,7*S);
            const float Start=FMath::Max(0.f,1.f-float(R.RollProtection/R.Impact));
            DrawRect(FLinearColor(.20f,.38f,.25f),W*.5f+(-105+210*Start)*S,Y-136*S,(1-Start)*210*S,7*S);
            DrawRect(Ready?Gold:Cream,W*.5f-105*S,Y-136*S,U*210*S,7*S);
        }
        else if (Age<R.Turn) Label(TEXT("Let it turn"),W*.5f,Y-162*S,Cream);
        else if (Learning && !Lesson->Owed(Camper.Slot)) Label(TEXT("Lesson complete"),W*.5f,Y-162*S,Mint);
        else if (Learning && FVector::Dist2D(P,R.Post())>BladeRules::Moves[BladeRules::Light1].Range)
            Label(TEXT("Step closer to the shield"),W*.5f,Y-162*S,Cream);
        else if (NeedRoll) Label(TEXT("Strike, then tap Shift on the gold cue"),W*.5f,Y-162*S,Mint);
        else if (NeedBlock) Label(TEXT("Strike, then hold right mouse"),W*.5f,Y-162*S,Mint);
        else if (!A.Contest && A.Block && A.Roll && A.Hits==R.Hits)
            Label(TEXT("Practice as long as you like"),W*.5f,Y-162*S,Mint);
        else Label(TEXT("Strike the post"),W*.5f,Y-162*S,Mint);
    }
    else if (!Camper.bInWood)
    {
        if (A.Bow && FStoryBook::Get().Task(TEXT("take_bow"))->Place.Near(P)) Caption=TEXT("C    Try Wren's Mark      /      Q    Bow");
        else if (Story.Done(TEXT("spin_post")) && FStoryBook::Get().Task(TEXT("tool_heads"))->Place.Near(P))
            Caption=TEXT("C    Rename your sword");
        else if (A.Bow && !Camper.AtMarker() && !Story.Campaign())
            Caption=TEXT("Q   Bow      J   Field journal");
    }
    if (!Caption.IsEmpty()) Label(Caption,W*.5f,Y-101*S,Mint,1.04f);
}

void ACampHUD::DrawBestiary(const ACampState& State,const ACamper& Camper)
{
    const auto& H=State.Story.Hunt;
    const auto& A=H.For(Camper.Slot);
    const auto& R=FHuntRules::Get();
    const float W=Canvas->SizeX,Y=Canvas->SizeY,S=FMath::Min(W/970.f,Y/610.f);
    const float X=W*.5f-451*S,Top=Y*.5f-275*S;
    auto Text=[&](const FString& Line,float Left,float Down,float Limit,FLinearColor Colour,float Size=1.1f)
    {
        float L,B;
        GetTextSize(Line,L,B,GEngine->GetSmallFont(),Size);
        DrawText(Line,Colour,X+Left*S,Top+Down*S,GEngine->GetSmallFont(),Size*S*FMath::Min(1.f,Limit/FMath::Max(1.f,L)));
    };
    DrawRect(FLinearColor(0,0,0,.5f),0,0,W,Y);
    DrawRect(Ink,X,Top,902*S,550*S);
    DrawRect(Gold,X,Top,902*S,3*S);
    const bool Book=Camper.TradePage==-1;
    const int32 Start=FMath::Max(0,-2-Camper.TradePage)*10;
    const auto Carried=A.Carried();
    const bool More=Start+10<FMath::Max(Carried.Num(),H.Stock.Goods.Num());
    Text(Book?TEXT("FIELD JOURNAL    /    BESTIARY"):TEXT("FIELD JOURNAL    /    THE HUNT"),28,21,680,Cream,1.62f);
    Text(FString::Printf(TEXT("Hunting   %lld"),Camper.Skills.Level(TEXT("hunting"))),720,23,152,Gold,1.32f);
    if (Book)
    {
        Text(TEXT("SPECIES"),28,76,143,Gold);
        Text(TEXT("FOUND BY"),185,76,144,Gold);
        Text(TEXT("TAKEN"),350,76,80,Gold);
        Text(TEXT("HABITAT AND DROPS"),446,76,409,Gold);
        int32 I=0;
        for (const auto& Entry:H.Animals)
        {
            if (Entry.Lesson()) continue;
            const auto& K=Entry.Kind();
            const float Down=109+I++*36;
            DrawRect(Gold*.22f,X+28*S,Top+(Down-7)*S,846*S,S);
            const bool Known=Entry.Taken || !Entry.Finder.IsEmpty();
            Text(Known?K.Name:TEXT("?"),28,Down,141,Cream);
            Text(Entry.Finder.IsEmpty()?TEXT("-"):Entry.Finder,185,Down,145,Mint);
            Text(K.Shots?FString::FromInt(Entry.Taken):TEXT("Friend"),350,Down,82,Gold);
            const FString Notes=Entry.Taken>=R.Reveal?K.Place+TEXT("    /    ")+K.Meat+TEXT(", ")+K.Plain+TEXT(", ")+K.Special:
                Known?K.Place:TEXT("Lock on and watch it");
            Text(Notes,446,Down,426,Cream);
        }
        Text(FString::Printf(TEXT("Take %d of a species to see its full list. Friends are always safe."),R.Reveal),28,474,812,Mint);
    }
    else
    {
        Text(A.Owner+TEXT("    /    ")+(A.Sword.IsEmpty()?TEXT("Iron sword"):A.Sword)+(A.Edge?FString::Printf(TEXT("    Level %d"),A.Edge+1):FString())+
            (A.Vest?FString::Printf(TEXT("    /    Vest level %d"),A.Vest+1):FString()),28,73,429,Mint,1.28f);
        Text(TEXT("Change the name any time at Tobin's anvil"),475,73,381,Cream);
        Text(R.Trial.Name+FString::Printf(TEXT("     /     Best %d"),A.Mark.Score),
            28,113,401,Gold,1.25f);
        Text(TEXT("C   Beside Wren on the trail"),28,143,409,Cream);
        for (int I=0;I<2;++I)
        {
            const auto& List=I?Carried:H.Stock.Goods;
            const float Left=28+I*432;
            Text(I?TEXT("IN YOUR POUCH AND BAG"):TEXT("AT THE STOCKPILE"),Left,195,398,Gold);
            if (Start>=List.Num()) Text(Start?TEXT("-"):TEXT("Nothing yet"),Left,229,398,Mint);
            for (int J=0;J<FMath::Min(10,List.Num()-Start);++J)
            {
                const auto& Item=List[List.Num()-1-Start-J];
                FString Line=(Item.Origin==TEXT("Prize")?TEXT("Prize "):Item.Fine?TEXT("Fine "):TEXT(""))+Item.Item+FString::Printf(TEXT("    x%d"),Item.Count);
                if (Item.Mark)
                {
                    const int32 Count=1+(Item.Mark-1)%4;
                    Line+=FString::Printf(TEXT("  /  %s   %s   %d %s spot%s"),*Item.Maker,*Item.Origin,
                        Count,Item.Mark<=4?TEXT("light"):TEXT("dark"),Count==1?TEXT(""):TEXT("s"));
                }
                Text(Line,Left,229+J*26,409,(Item.Fine || Item.Origin==TEXT("Prize"))?Gold:Cream);
            }
        }
    }
    DrawRect(Mint*.45f,X+28*S,Top+500*S,846*S,S);
    Text(Book?TEXT("K    Hunting bag and records"):More?TEXT("K    More supplies and trophies"):TEXT("K    Browse unlocks"),28,513,432,Gold);
    if (A.Bow) Text(TEXT("Q   Bow"),417,513,235,Mint);
    Text(TEXT("J   /   Esc     Close journal"),663,513,211,Cream);
}
