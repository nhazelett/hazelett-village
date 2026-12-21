#include "Camp.h"
#include "Engine/Canvas.h"
#include "Engine/Engine.h"
#include "Engine/World.h"

void ACamper::TurnPage()
{
    if (!bJournal) return;
    if (TradePage==GardenPage || TradePage==RecipePage) TradePage=0;
    const auto* State=GetWorld()->GetGameState<ACampState>();
    if (State && State->Story.HasHunt() && TradePage<=0)
    {
        const auto& H=State->Story.Hunt;
        const int32 Rows=FMath::Max(H.Stock.Goods.Num(),H.For(Slot).Bag.Goods.Num());
        if (TradePage>=-1 || (-TradePage-1)*10<Rows)
        {
            --TradePage;
            return;
        }
    }
    if (TradePage<0) TradePage=0;
    TradePage=(TradePage+1)%(FSkillBook::Get().Skills.Num()+1);
    while (TradePage && FSkillBook::Get().Skills[TradePage-1].Unlocks.IsEmpty())
        TradePage=(TradePage+1)%(FSkillBook::Get().Skills.Num()+1);
}

void ACampHUD::DrawTrades(const ACamper& Camper)
{
    const auto& Book=FSkillBook::Get();
    if (!Book.Skills.IsValidIndex(Camper.TradePage-1)) return;
    const auto& Def=Book.Skills[Camper.TradePage-1];
    const auto* State=GetWorld()->GetGameState<ACampState>();
    const float W=Canvas->SizeX,H=Canvas->SizeY,S=FMath::Min(W/920.f,H/590.f);
    const float X=W*.5f-405*S,Y=H*.5f-268*S;
    const auto Pine=FLinearColor::FromSRGBColor(FColor::FromHex(TEXT("122b2c")));
    const auto Mint=FLinearColor::FromSRGBColor(FColor::FromHex(TEXT("8edcb7")));
    const auto Cream=FLinearColor::FromSRGBColor(FColor::FromHex(TEXT("ffefd4")));
    const auto Gold=FLinearColor::FromSRGBColor(FColor::FromHex(TEXT("f3c47b")));
    auto Text=[&](const FString& Label,float Left,float Down,float Size,FLinearColor Color,float Limit){
        float TW,TH;
        GetTextSize(Label,TW,TH,GEngine->GetSmallFont(),Size);
        DrawText(Label,Color,X+Left*S,Y+Down*S,GEngine->GetSmallFont(),S*Size*FMath::Min(1.f,Limit/FMath::Max(1.f,TW)));
    };
    DrawRect(FLinearColor(0,0,0,.36f),0,0,W,H);
    DrawRect(Pine,X,Y,810*S,536*S);
    DrawRect(Gold,X,Y,810*S,3*S);
    Text(TEXT("FIELD JOURNAL    /    ")+Def.Name.ToUpper(),29,22,1.62f,Cream,600);
    Text(FString::Printf(TEXT("Level %lld"),Camper.Skills.Level(Def.Id)),665,24,1.4f,Gold,122);
    for (int I=0;I<Def.Unlocks.Num();++I)
    {
        const auto& Unlock=Def.Unlocks[I];
        const FString Why=Camper.Skills.Gate(Unlock.Id);
        const float Down=72+I*46.f;
        DrawRect(Gold*.25f,X+29*S,Y+(Down-8)*S,753*S,S);
        Text(FString::FromInt(Unlock.Level),32,Down,1.38f,Gold,43);
        Text(Unlock.Name,90,Down,1.22f,Cream,463);
        Text(Why.IsEmpty()?TEXT("Level reached"):Why,568,Down+1,1.05f,Why.IsEmpty()?Mint:Gold,210);
    }
    if (State)
    {
        const auto& Trade=State->Trade;
        Text(FString::Printf(TEXT("Trees felled     %lld by you     %lld together"),Camper.Skills.Trees,Trade.Trees.Total),
            29,451,1.1f,Mint,363);
        Text(FString::Printf(TEXT("Rocks mined     %lld by you     %lld together"),Camper.Skills.Rocks,Trade.Rocks.Total),
            423,451,1.1f,Mint,359);
    }
    DrawRect(Gold*.45f,X+29*S,Y+484*S,753*S,S);
    Text(TEXT("K   Next page"),29,498,1.07f,Gold,290);
    Text(TEXT("J   /   Esc     Close journal"),581,498,1.07f,Cream,201);
}
