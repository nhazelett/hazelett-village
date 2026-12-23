#include "Camp.h"
#include "Loot.h"
#include "VillageCanvas.h"

// What you just picked up, and what the village is saving for.

namespace
{
using namespace VillageInk;
constexpr double Lasts=5.5;

void Leather(FPage& Page,double T,double W,double H,float Alpha)
{
    Page.Box(3,T+5,W,H,Dye(0x1c0d06,.34f*Alpha));
    Page.Box(0,T,W,H,Dye(0x2a130b,.96f*Alpha));
    Page.Box(2,T+2,W-4,H-4,Dye(0x8a4e2c,.96f*Alpha));
    Page.Box(3.5,T+3.5,W-7,H-7,Dye(0x482314,.97f*Alpha));
}
}

void ACamper::ClientPickup_Implementation(const TArray<FString>& Names,const TArray<int32>& Counts,
    const TArray<int32>& Totals,uint8 Kind)
{
    if (Names.Num()!=Counts.Num() || Names.Num()!=Totals.Num()) return;
    const double Now=FPlatformTime::Seconds();
    Pickups.RemoveAll([&](const auto& P){ return Now-P.At>Lasts; });
    for (int32 I=0;I<Names.Num();++I)
    {
        // Three thornlings in a row read as one growing line.
        auto* Row=Pickups.FindByPredicate([&](const auto& P){ return P.Kind==Kind && P.Name==Names[I]; });
        if (!Row)
        {
            if (Pickups.Num()>=7) Pickups.RemoveAt(0);
            Row=&Pickups.AddDefaulted_GetRef();
            Row->Name=Names[I];
            Row->Kind=Kind;
        }
        Row->Count+=Counts[I];
        Row->Total=Totals[I];
        Row->At=Now;
#if !UE_BUILD_SHIPPING
        UE_LOG(LogTemp,Display,TEXT("LOOT_SHOWN %d %d +%d %s = %d"),Slot,Kind,Counts[I],*Names[I],Totals[I]);
#endif
    }
}

void ACampHUD::DrawPickups(const ACamper& Local)
{
    const double Now=FPlatformTime::Seconds();
    if (!Local.Pickups.ContainsByPredicate([&](const auto& P){ return Now-P.At<Lasts; })) return;
    const float Scale=FMath::Clamp(FMath::Min(Canvas->SizeX/1160.f,Canvas->SizeY/735.f),.72f,1.28f);
    constexpr double Wide=286,Step=33;
    FPage Page(Canvas->SizeX-(Wide+15)*Scale,Canvas->SizeY*.34f,Scale);
    double T=0;
    for (const auto& P:Local.Pickups)
    {
        const float A=FMath::Clamp(float((Lasts-(Now-P.At))*2.),0.f,1.f);
        if (A<=0) continue;
        Leather(Page,T,Wide,Step-5,A);
        Page.Box(5,T+5,3,Step-15,Dye(P.Kind==2?0xffc65c:P.Kind==1?0x8bba96:0xe9a859,A));
        T+=Step;
    }
    Canvas->K2_DrawTriangle(nullptr,Page.Art);
    const auto Write=Page.Writer(*Canvas);
    T=0;
    for (const auto& P:Local.Pickups)
    {
        const float A=FMath::Clamp(float((Lasts-(Now-P.At))*2.),0.f,1.f);
        if (A<=0) continue;
        const double Middle=T+(Step-5)*.5;
        if (P.Kind==2) Write(TEXT("New pattern: ")+P.Name,17,Middle,Wide-28,Dye(0xffd06f,A),16.f,true,false);
        else
        {
            Write(FString::Printf(TEXT("+%d"),P.Count),17,Middle,40,Dye(0xffdd92,A),16.f,true,false);
            Write(P.Name,56,Middle,130,Dye(0xfff0c9,A),16.f,false,false);
            Write((P.Kind==1?TEXT("Village "):TEXT("You have "))+FString::FromInt(P.Total),190,Middle,88,Dye(0xcdb58d,A),13.f,false,false);
        }
        T+=Step;
    }
}

void ACampHUD::DrawProjects(const ACampState& State,const ACamper& Local)
{
    if (!Local.AtProjects() || Local.bJournal) return;
    const auto& Rules=FProjectRules::Get();
    const auto& Village=State.Story.Projects;
    int32 Players=0;
    for (const auto& A:State.Story.Hunt.Players) Players+=!A.Owner.IsEmpty();
    const float Scale=FMath::Clamp(FMath::Min(Canvas->SizeX/1160.f,Canvas->SizeY/735.f),.72f,1.28f);
    constexpr double Wide=372;
    auto Tall=[&](const FProjectPlan& Plan)
    {
        const auto* Row=Village.Find(Plan.Id);
        return 55.+(Row && Row->Paid?22.:Plan.Goods.Num()*24.);
    };
    double High=52;
    bool Wanted=false;
    for (const auto& Plan:Rules.Plans)
    {
        const auto* Row=Village.Find(Plan.Id);
        High+=Tall(Plan);
        Wanted|=!Row || !Row->Paid;
    }
    if (Wanted) High+=22;
    // The wood, stone and iron counts end 103 pixels down at every size.
    FPage Page(Canvas->SizeX-(Wide+15)*Scale,112,Scale);
    Leather(Page,0,Wide,High,1);
    Page.Box(17,40,Wide-34,1.5,Dye(0xc8924b,.8f));
    double T=52;
    for (const auto& Plan:Rules.Plans)
    {
        const auto* Row=Village.Find(Plan.Id);
        if (!Row || !Row->Paid)
        {
            Page.Box(17,T,24,24,Dye(0xe9b45f));
            for (int32 I=0;I<Plan.Goods.Num();++I)
            {
                const int32 Need=FVillageProjects::Need(Plan.Goods[I].Count,Row?Row->Size:Players);
                const double Part=Row?FMath::Clamp(double(Row->Given[I])/Need,0.,1.):0.;
                Page.Box(50,T+62+24*I,Wide-68,3,Dye(0x26120a));
                Page.Box(50,T+62+24*I,(Wide-68)*Part,3,Dye(0x8bd3a8));
            }
        }
        T+=Tall(Plan);
    }
    Canvas->K2_DrawTriangle(nullptr,Page.Art);
    const auto Write=Page.Writer(*Canvas);
    Write(TEXT("Village projects"),17,23,Wide-34,Dye(0xffdd92),20.f,true,false);
    T=52;
    for (int32 N=0;N<Rules.Plans.Num();++N)
    {
        const auto& Plan=Rules.Plans[N];
        const auto* Row=Village.Find(Plan.Id);
        const bool Paid=Row && Row->Paid;
        if (!Paid) Write(FString::FromInt(N+1),17,T+12,24,Dye(0x392316),16.f,true,true);
        Write(Plan.Name,50,T+7,Wide-68,Dye(0xfff0c9),17.f,true,false);
        Write(Plan.Does,50,T+27,Wide-68,Dye(0xd8c19a),13.f,false,false);
        if (Paid) Write(Row->Up?TEXT("Finished"):TEXT("Everything's here. It goes up in the morning."),50,T+49,Wide-68,Dye(0x9fe0b8),14.f,false,false);
        else for (int32 I=0;I<Plan.Goods.Num();++I)
        {
            const auto& Good=Plan.Goods[I];
            const int32 Need=FVillageProjects::Need(Good.Count,Row?Row->Size:Players);
            Write(FString::Printf(TEXT("%s    %d of %d"),*FLootRules::Get().Name(Good.Item),Row?Row->Given[I]:0,Need),
                50,T+51+24*I,200,Dye(0xfff0c9),14.f,false,false);
            Write(FString::Printf(TEXT("You have %d"),State.Story.Hunt.Carries(Local.Slot,Good.Item)),
                266,T+51+24*I,Wide-282,Dye(0xcdb58d),13.f,false,false);
        }
        T+=Tall(Plan);
    }
    if (Wanted) Write(TEXT("Press a number to give a few from your pouch."),17,High-14,Wide-34,Dye(0xffdd92),13.f,false,false);
}
