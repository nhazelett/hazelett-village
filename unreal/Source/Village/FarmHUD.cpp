#include "Camp.h"
#include "Engine/Canvas.h"
#include "Engine/Engine.h"
#include "GameFramework/PlayerController.h"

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
    auto Write=[&](const FString& Line,float Left,float Down,float Limit,FLinearColor Colour,float Size=1.14f)
    {
        float L,B;
        GetTextSize(Line,L,B,GEngine->GetSmallFont(),Size);
        DrawText(Line,Colour,X+Left*Z,Y+Down*Z,GEngine->GetSmallFont(),Size*Z*FMath::Min(1.f,Limit/FMath::Max(1.f,L)));
    };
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
        DrawRect(FLinearColor(0,0,0,.46f),0,0,W,H);
        DrawRect(Ink,X,Y,896*Z,544*Z);
        DrawRect(Gold,X,Y,896*Z,3*Z);
        Write(TEXT("FAMILY BOARD    /    THE GARDEN"),26,22,610,Cream,1.58f);
        Write(FString::Printf(TEXT("Farming   %lld"),Camper.Skills.Level(TEXT("farming"))),713,25,147,Gold,1.28f);
        Write(TEXT("HEAVIEST HARVESTS"),26,75,308,Gold);
        Write(TEXT("ON OUR SCARECROW"),465,75,389,Gold);
        for (int32 I=0;I<8;++I)
        {
            const int32 Holder=F.Record(I+1);
            const auto& G=F.People[I];
            const float Down=107+I*27;
            DrawRect(Gold*.19f,X+26*Z,Y+(Down-5)*Z,842*Z,Z);
            if (Holder)
            {
                const auto& Best=F.People[Holder-1];
                Write(R.Crops[I].Name,26,Down,106,Cream);
                Write(FString::Printf(TEXT("%d g"),Best.Best[I]),145,Down,88,Mint);
                Write(Best.Name,243,Down,191,Cream);
            }
            else Write(TEXT("-"),26,Down,93,Mint);
            if (G.Gift.Count)
            {
                Write(G.Name,465,Down,155,Cream);
                Write(G.Gift.Item,632,Down,225,Mint);
            }
        }
        int32 InCrate=0;
        for (const auto& Stack:Person.Delivery.Goods) InCrate+=Stack.Count;
        Write(FString::Printf(TEXT("Vegetables   %d / %d     In your crate   %d"),R.BagLimit-F.Room(Bag),R.BagLimit,InCrate),
            26,337,412,Gold);
        Write(S.Town.Find(Camper.Slot)?TEXT("Deliveries wait beside your mailbox."):
            TEXT("Deliveries wait by Hazel's seed table."),26,369,403,Cream);
        Write(TEXT("Share one vegetable at the fire with E."),26,399,403,Mint);
        Write(TEXT("THANKS FROM THE GARDEN"),465,337,400,Gold);
        if (!Person.Feed.Num()) Write(TEXT("No visitors yet."),465,369,398,Cream);
        for (int32 J=0;J<FMath::Min(4,Person.Feed.Num());++J)
            Write(Person.Feed[Person.Feed.Num()-1-J],465,369+J*27,400,Cream);
        Write(TEXT("Z   New bed or size     F   Place     U   Move     Y   Pack empty bed     T   Choose     E   Tend"),26,472,841,Mint);
        Write(TEXT("T   Skills      K   Bestiary and supplies"),26,508,475,Gold);
        Write(TEXT("J   /   Esc     Close journal"),648,508,218,Cream);
        return;
    }
    if (S.Phase==FFamilyStory::Sleep || PlayerOwner->bShowMouseCursor) return;
    const auto Here=Camper.GetActorLocation();
    const auto Use=Camper.GardenUse(S,true);
    const auto Help=Camper.GardenUse(S,false);
    const auto Facing=Camper.GetControlRotation().Yaw;
    FString Top,Hint;
    if (Use.Action==Garden::Place || Use.Action==Garden::Move)
    {
        const auto Aim=R.Ahead(Here,Facing,Use.Option);
        const bool Clear=F.Space(Aim,Facing,Use.Option,Use.Id);
        Top=Clear?Use.Hint:TEXT("Leave room for the village and other beds");
        Hint=Use.Id?TEXT("U   Cancel move"):TEXT("Z   Bed size     /     Building 5 and 15 unlock larger beds");
    }
    else if (Help.Action==Garden::Pick || Help.Action==Garden::Donate || Help.Action==Garden::Claim)
    {
        Top=Help.Hint;
        Hint=Help.Action==Garden::Donate?TEXT("One vegetable goes to the family stockpile."):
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
