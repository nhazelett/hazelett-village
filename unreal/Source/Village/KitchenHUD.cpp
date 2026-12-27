#include "Camp.h"
#include "RestStop.h"
#include "VillageCanvas.h"
#include "GameFramework/PlayerController.h"

namespace
{
using VillageInk::Dye;

void Ledger(UCanvas& Canvas,const FVillageKitchen& K,const FCook& P,int32 Selected)
{
    const float Z=FMath::Min(Canvas.SizeX/946.f,Canvas.SizeY/590.f);
    VillageInk::FPage Book(Canvas.SizeX*.5f-450*Z,Canvas.SizeY*.5f-270*Z,Z);
    auto Write=Book.Writer(Canvas);
    const auto Leaf=Dye(0xffebbd),Shadow=Dye(0xb97742),Pine=Dye(0x15433e),Ink=Dye(0x432d22);
    const auto Berry=Dye(0xa3322c),Copper=Dye(0xd88743),Line=Dye(0xdfbc84);
    const int32 N=K.Book.Num();
    const int32 Index=FMath::Clamp(Selected,0,FMath::Max(0,N-1));
    const int32 Top=(Index/10)*10;
    Book.Box(2,10,900,519,Dye(0x22100e,.8f));
    Book.Box(0,3,900,516,Dye(0x72342b));
    for (int S:{-1,1})
    {
        const double L=S<0?12:453;
        Book.Box(L,12,435,496,Shadow);
        for (int J=0;J<4;++J) Book.Box(L,16+J*2,435,486,J%2?Line:Leaf);
        Book.Box(L,14,435,478,Leaf);
        for (int J=0;J<16;++J) Book.Box(L+(S<0?433-J*2:J*2),14,2,478,Dye(0x6e4020,.26f-.015f*J));
        Book.Box(L+31,85,362,2,Line);
        Book.Box(L+31,422,362,2,Line);
    }
    Book.Box(447,11,6,501,Dye(0x60341f));
    for (int J=0;J<8;++J)
        Book.Stroke({445.,52.+J*55},{455.,51.+J*55},3,Copper);
    Book.Box(383,9,23,64,Berry);
    Book.Tri({383,73},{406,73},{394,61},Leaf);
    Book.Box(44,99+Index%10*31,355,29,N?Dye(0xf0c17b):Leaf);
    // A small letterpress illustration changes from empty to a bowl of stew.
    Book.Oval(662,147,60,13,Line);
    Book.Oval(662,120,52,32,Pine);
    Book.Oval(662,117,53,16,Dye(0x518271));
    Book.Oval(662,116,47,12,N?Dye(0xc65e25):Leaf);
    if (N)
    {
        for (int J=0;J<6;++J)
            Book.Oval(632+J*12,116+4*(J%2),6,3,J%2?Leaf:Dye(0x9cae5a));
        Book.Stroke({682,115},{727,90},6,Shadow);
        Book.Oval(725,90,6,4,Copper);
    }
    Book.Box(488,362,354,42,Pine);
    Book.Sprig(548,385,-1);
    Book.Sprig(780,385,1);
    Canvas.K2_DrawTriangle(nullptr,MoveTemp(Book.Art));
    Write(TEXT("Mags' recipe book"),45,53,325,Pine,31,true);
    Write(FString::Printf(TEXT("STAMINA  %d      /      FIRST TASTES  %d"),P.MaxStamina(),P.Tastes.Num()),
        480,54,372,Berry,17,true,true);
    if (!N) Write(TEXT("Our first recipe is still in the pot."),52,117,344,Ink,16);
    for (int J=Top;J<FMath::Min(Top+10,N);++J)
    {
        const auto& Entry=K.Book[J];
        const int32 Count=P.Meals.Count(Entry.Id);
        const auto Y=113+(J%10)*31;
        Write(FString::Printf(TEXT("%02d"),J+1),54,Y,29,Berry,14,true);
        Write(Entry.Title,87,Y,244,Ink,16,J==Index);
        Write(Count?FString::Printf(TEXT("x%d"),Count):P.Tastes.Contains(Entry.Id)?TEXT("Tried"):TEXT("New"),
            341,Y,48,Pine,14,true,true);
    }
    if (K.Book.IsValidIndex(Index))
    {
        const auto& Entry=K.Book[Index];
        Write(Entry.Title,483,185,367,Pine,23,true,true);
        for (int J=0;J<Entry.Ingredients.Num();J+=4)
            Write(FString::Join(TArray<FString>(Entry.Ingredients.GetData()+J,FMath::Min(4,Entry.Ingredients.Num()-J)),TEXT("   +   ")),
                483,215+22*J/4,367,Ink,16,false,true);
        Write(TEXT("FIRST COOKED BY"),484,271,365,Berry,15,true,true);
        for (int J=0;J<Entry.Finders.Num();++J)
        {
            const int32 Columns=Entry.Finders.Num()>3?3:1;
            const double Width=360./Columns;
            Write(Entry.Finders[J],487+(J%Columns)*Width,295+21*(J/Columns),Width-4,Ink,16,false,true);
        }
        const auto Eat=P.Meals.Count(Entry.Id);
        Write(Eat?FString::Printf(TEXT("F   Eat a bowl   (%d)"),Eat):TEXT("No bowls packed"),
            548,383,232,Leaf,17,true,true);
    }
    Write(FString::Printf(TEXT("T    Next dish       %d / %d"),Index+int(N>0),N),48,445,352,Pine,16,true);
    Write(TEXT("P or J    Close the book"),48,470,352,Ink,15);
    Write(FString::Printf(TEXT("Pie shelf    /    %d on sale    /    %d sold by you"),K.Shelf.Num(),P.Sold),486,445,365,Pine,16,true);
    Write(P.LastSale.IsEmpty()?TEXT("Villagers stop by for a slice."):P.LastSale,486,470,364,Ink,15);
}
}

void ACampHUD::DrawKitchen(const ACampState& State,const ACamper& Camper)
{
    const auto& S=State.Story;
    const auto& K=S.Kitchen;
    if (!S.HasKitchen() || !K.People.IsValidIndex(Camper.Slot-1)) return;
    const auto& P=K.For(Camper.Slot);
    const float W=Canvas->SizeX,H=Canvas->SizeY;
    if (Camper.bJournal)
    {
        DrawRect(FLinearColor(0,0,0,.6f),0,0,W,H);
        Ledger(*Canvas,K,P,Camper.RecipeRow);
        return;
    }
    if (S.Phase==FFamilyStory::Sleep || PlayerOwner->bShowMouseCursor) return;
    const auto Here=Camper.GetActorLocation();
    const float Z=FMath::Min(1.29f,FMath::Min(W/960.f,H/590.f));
    const auto Ink=Dye(0x3b2119,.96f),Honey=Dye(0xffce77),Milk=Dye(0xfff0d2),Mint=Dye(0xffdf9d);
    const int32 Left=FMath::CeilToInt(P.FedUntil-K.Time);
    if (Left>0)
    {
        const auto Fed=FString::Printf(TEXT("Well Fed   %d:%02d    /    Stamina %d"),Left/60,Left%60,P.MaxStamina());
        const float Y=H-(Camper.bInWood?119:76)*Z;
        DrawRect(Ink,16,Y,228*Z,27*Z);
        DrawText(Fed,Honey,16+10*Z,Y+5*Z,GEngine->GetSmallFont(),Z);
    }
    const int32 Edge=FMath::CeilToInt(Camper.Skills.KeenUntil-K.Time);
    if (Edge>0)
    {
        const float Y=H-(Camper.bInWood?119:76)*Z-(Left>0?31*Z:0);
        DrawRect(Ink,16,Y,228*Z,27*Z);
        DrawText(FString::Printf(TEXT("Keen edge   %d:%02d"),Edge/60,Edge%60),Mint,16+10*Z,Y+5*Z,GEngine->GetSmallFont(),Z);
    }
    const bool Trail=RestStop::AtPot(Camper),Stone=RestStop::CanSharpen(Camper,S);
    if ((Camper.bInWood && !Trail && !Stone) || !S.Done(TEXT("stall_3"))) return;
    const auto& Lot=FVillagePlan::Get().Lots[TEXT("kitchen")];
    const auto& R=FKitchenRules::Get();
    const auto Use=Camper.CookUse(S);
    const bool Pot=Trail || (!Camper.bInWood && FStoryBook::Get().Task(TEXT("first_pot"))->Place.Near(Here));
    const bool Counter=!Camper.bInWood && FVector::Dist2D(Here,Lot.Local(173,0,0))<235;
    TArray<FString> Lines;
    if (Stone)
    {
        Lines.Add(TEXT("THE WHETSTONE"));
        Lines.Add(TEXT("F   Sharpen your blade"));
    }
    else if (!Use.Hint.IsEmpty())
    {
        if (Pot)
        {
            const auto Order=K.Contents(Camper.Slot);
            const auto* Shared=K.Recipe(Cooking::First());
            if (!Shared || !P.Tastes.Num())
                Lines.Add(Shared?Shared->Title:TEXT("THE VILLAGE STEW    /    One each"));
            else Lines.Add(Order.IsEmpty()?TEXT("THE POT    /    Add 1 to 3 ingredients"):FString::Join(Order,TEXT(" + ")));
        }
        Lines.Add(Use.Hint);
        if (Pot && !P.Ready && P.Pot.Num() && P.Pot.Num()<3) Lines.Add(TEXT("1   Simmer      2   Undo"));
    }
    else if (Counter)
    {
        Lines.Add(TEXT("MAGS' PIE SHELF"));
        if (K.Shelf.IsEmpty()) Lines.Add(TEXT("Warm a pie at the oven."));
        for (const auto& Pie:K.Shelf)
            if (const auto* B=R.Patch(Pie.Fruit)) Lines.Add(B->Pie+TEXT("    /    ")+Pie.Maker);
    }
    if (Lines.IsEmpty()) return;
    if (!Stone) Lines.Add(TEXT("P   Recipes and packed meals"));
    const float X=W-16-348*Z;
    // The trip panel already has the corner out in the wood.
    const float Top=Camper.bInWood?136:109;
    DrawRect(Ink,X,Top,348*Z,(16+23*Lines.Num())*Z);
    DrawRect(Honey,X,Top,3*Z,(16+23*Lines.Num())*Z);
    for (int J=0;J<Lines.Num();++J)
    {
        float A,B;
        GetTextSize(Lines[J],A,B,GEngine->GetSmallFont(),1);
        DrawText(Lines[J],J==0?Honey:J+1==Lines.Num()?Mint:Milk,X+13*Z,Top+9+J*23*Z,
            GEngine->GetSmallFont(),Z*FMath::Min(1.08f,318.f/FMath::Max(1.f,A)));
    }
}
