#include "Camp.h"
#include "Engine/Canvas.h"
#include "Engine/Engine.h"
#include "Engine/World.h"
#include "Components/AudioComponent.h"
#include "GameFramework/PlayerController.h"
#include "Kismet/GameplayStatics.h"
#include "Sound/SoundWaveProcedural.h"

namespace
{
// Two plucked notes. No dependence on an optional art or audio pack.
void Chime(ACamper& Camper)
{
    constexpr int32 Rate=24000;
    TArray<int16> Audio;
    Audio.SetNumUninitialized(Rate*3/4);
    auto Bell=[](double T,double Hz)
    {
        if (T<0.) return 0.;
        const double Angle=2.*UE_DOUBLE_PI*Hz*T;
        return FMath::Min(1.,T*180.)*FMath::Exp(-8.*T)*(FMath::Sin(Angle)+.2*FMath::Sin(2.01*Angle));
    };
    for (int32 I=0;I<Audio.Num();++I)
    {
        const double T=I/double(Rate);
        Audio[I]=int16(7300.*(Bell(T,659.26)+Bell(T-.13,987.77)));
    }
    auto* Wave=NewObject<USoundWaveProcedural>();
    Wave->SetSampleRate(Rate);
    Wave->NumChannels=1;
    Wave->Duration=.75f;
    Wave->bLooping=false;
    Wave->QueueAudio(reinterpret_cast<const uint8*>(Audio.GetData()),Audio.Num()*sizeof(int16));
    if (auto* Voice=UGameplayStatics::SpawnSound2D(&Camper,Wave)) Voice->FadeOut(.8f,0.f);
}
}

void ACamper::LevelUp_Implementation(const FString& Skill,int64 Level,const FString& Name)
{
    auto* Local=Cast<ACamper>(UGameplayStatics::GetPlayerPawn(this,0));
    if (!Local) return;
    const bool Mine=Local==this;
    FString Line=FString::Printf(TEXT("%s reached %s level %lld"),Mine?TEXT("You"):*Name,*Skill,Level);
    auto& Feed=Local->Session.Feed;
    if (Feed.Num()>=5) Feed.RemoveAt(0);
    Feed.Add({Line,FPlatformTime::Seconds()+5.,Mine});
    if (Mine) Chime(*Local);
#if !UE_BUILD_SHIPPING
    UE_LOG(LogTemp,Display,TEXT("SKILL_FEED view=%d actor=%d own=%d %s %lld"),Local->Slot,Slot,int(Mine),*Skill,Level);
#endif
}

void ACamper::Journal()
{
    if (!bJournal && (FitView || InOpening() || Crossing() || Blade.Down())) return;
    TradePage=0;
    CardIndex=0;
    bFence=false;
    bJournal=!bJournal;
}

void ACampHUD::DrawSkills(const ACamper& Camper)
{
    const auto& Book=FSkillBook::Get();
    const float W=Canvas->SizeX, H=Canvas->SizeY;
    const float Scale=FMath::Min(W/970.f,H/610.f);
    const float Left=W*.5f-452*Scale,Top=H*.5f-275*Scale;
    const auto Pine=FLinearColor::FromSRGBColor(FColor::FromHex(TEXT("122b2c")));
    const auto Ivory=FLinearColor::FromSRGBColor(FColor::FromHex(TEXT("fff1d0")));
    const auto Gold=FLinearColor::FromSRGBColor(FColor::FromHex(TEXT("f3c47b")));
    const auto Green=FLinearColor::FromSRGBColor(FColor::FromHex(TEXT("8edcb7")));
    auto Box=[&](float X,float Y,float Width,float Height,FLinearColor Color){
        DrawRect(Color,Left+X*Scale,Top+Y*Scale,Width*Scale,Height*Scale);
    };
    auto Label=[&](const FString& Text,float X,float Y,float Size,FLinearColor Color,float MaxWidth=850.f){
        float TX,TY;
        GetTextSize(Text,TX,TY,GEngine->GetSmallFont(),Size);
        DrawText(Text,Color,Left+X*Scale,Top+Y*Scale,GEngine->GetSmallFont(),Scale*Size*FMath::Min(1.f,MaxWidth/FMath::Max(1.f,TX)));
    };
    DrawRect(FLinearColor(0,0,0,.36f),0,0,W,H);
    Box(0,0,904,550,Pine);
    Box(0,0,904,3,Gold);
    Label(TEXT("FIELD JOURNAL     /     SKILLS"),27,18,1.62f,Ivory);
    if (const auto* Stage=GetWorld()->GetGameState<ACampState>(); Stage && Stage->Story.Window(Camper.Slot,1).Count)
        Label(TEXT("L    Read your lesson cards"),415,23,1.15f,Gold,270);
    Label(FString::Printf(TEXT("Total level  %lld"),Camper.Skills.Total()),731,23,1.3f,Gold,155);
    FString Known=Camper.Skills.Title();
    if (Camper.Skills.Hazels) Known+=FString::Printf(TEXT("%s%d Hazels"),Known.IsEmpty()?TEXT(""):TEXT("     /     "),Camper.Skills.Hazels);
    if (!Known.IsEmpty()) Label(Known,731,44,1.f,Ivory,155);
    Box(26,57,850,1,Gold*.45f);
    Box(451,76,1,409,Green*.18f);
    for (int32 I=0;I<Book.Skills.Num();++I)
    {
        const auto& Def=Book.Skills[I];
        const auto* Rank=Camper.Skills.Find(Def.Id);
        if (!Rank) continue;
        const int32 PerPage=(Book.Skills.Num()+1)/2;
        const float X=28+(I/PerPage)*442,Y=72+(I%PerPage)*71;
        const double Cost=Book.Cost(Rank->Level);
        Label(Def.Name,X,Y,1.35f,Ivory,138);
        Label(FString::Printf(TEXT("Level %lld"),Rank->Level),X+143,Y+2,1.08f,Gold,112);
        Label(FString::Printf(TEXT("%.0f / %.0f XP"),FMath::FloorToDouble(Rank->XP),Cost),X+267,Y+2,1.04f,Ivory,129);
        Box(X,Y+26,402,5,Green*.17f);
        Box(X,Y+26,402*FMath::Clamp(Rank->XP/Cost,0.,1.),5,Green);
        const auto* Next=Def.Unlocks.FindByPredicate([&](const auto& Item){return Item.Level>Rank->Level;});
        const FString Hint=Next?FString::Printf(TEXT("%lld to go   /   %d   %s"),Next->Level-Rank->Level,Next->Level,*Next->Name):Def.Ceiling;
        Label(Hint,X,Y+36,1.f,Green,402);
    }
    Box(26,501,850,1,Gold*.45f);
    const auto* Camp=GetWorld()->GetGameState<ACampState>();
    Label(Camp && Camp->Story.HasHunt()?TEXT("K   Bestiary and hunting bag"):TEXT("K   Browse unlocks"),28,515,1.07f,Ivory);
    Label(Camp && Camp->Story.HasFarm()?TEXT("T   Garden board"):TEXT("B   Preview a fence"),303,515,1.07f,Ivory);
    if (const auto* State=GetWorld()->GetGameState<ACampState>(); State && State->Story.HasForge())
    {
        const auto& Bag=State->Story.Forge.Bag(Camper.Slot);
        Label(FString::Printf(TEXT("Geodes    %d"),Bag.Geodes),459,515,1.07f,Ivory,89);
        if (State->Story.HasKitchen()) Label(TEXT("P   Recipes"),564,515,1.07f,Gold,108);
        float X=28;
        for (const auto& T:Bag.Tools)
        {
            const FString What=T.Id==TEXT("iron_axe")?TEXT("Axe"):TEXT("Pick");
            Label(What+TEXT("    ")+T.Quality+TEXT("    /    ")+T.Maker,X,480,1.f,Gold,402);
            X+=442;
        }
    }
    Label(TEXT("J   /   Esc     Close journal"),680,515,1.07f,Gold,195);
}
