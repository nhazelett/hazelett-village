#include "Camp.h"
#if !UE_BUILD_SHIPPING
#include "Engine/World.h"
#include "EngineUtils.h"
#include "GameFramework/SpringArmComponent.h"
#include "HAL/FileManager.h"
#include "Misc/Paths.h"
#include "UnrealClient.h"
#include "GameFramework/PlayerController.h"

void ACamper::GatherProof(float Dt)
{
    int32 TestId=0;
    if (!Slot || !FParse::Value(FCommandLine::Get(),TEXT("CampTest="),TestId) || TestId<=0) return;
    auto* GS=GetWorld()->GetGameState<ACampState>();
    if (!GS || GS->Field.Sites.IsEmpty()) return;
    const FClearing& F=GS->Field;
    const int Tree=F.Find(TEXT("clearing-pine-east"));
    const int Rock=F.Find(TEXT("stone-02"));
    if (Tree<0 || Rock<0) return;
    const TCHAR* Targets[]={TEXT("clearing-pine-east"),TEXT("clearing-pine-east"),TEXT("stone-02"),TEXT("stone-02"),
        TEXT("stick-01"),TEXT("pebble-03"),TEXT("stick-02"),TEXT("pebble-04")};
    const FString Target=Targets[Slot-1];
    const bool Reload=FParse::Param(FCommandLine::Get(),TEXT("GatherReload"));
    const bool Film=FParse::Param(FCommandLine::Get(),TEXT("GatherFilm"));
    if (!ProofStep)
    {
        int Peers=0;
        for (TActorIterator<ACamper> It(GetWorld());It;++It) if (It->Slot) ++Peers;
        if (Peers!=Session.Expected) return;
        ProofStep=1;
        UE_LOG(LogTemp,Display,TEXT("GATHER_READY owner=%d count=%d sites=%d"),Slot,Peers,F.Sites.Num());
    }
    if (ProofStep==1)
    {
        const FString Start=FPaths::ProjectSavedDir()/TEXT("Tests")/FString::FromInt(TestId)/TEXT("gather.start");
        if (!IFileManager::Get().FileExists(*Start)) return;
        ProofStep=2;
        if (!Reload && !Film) ServerGather(TEXT("clearing-pine-west"));
    }
    ProofTime+=Dt;
    if (Film && Slot==1)
    {
        if (auto* Arm=FindComponentByClass<USpringArmComponent>())
        {
            Arm->TargetArmLength=788;
            Arm->TargetOffset.Z=125;
        }
        GetController()->SetControlRotation(FRotator(-18.,-93.+FMath::Min(ProofTime,10.f)*1.65,0));
        if (ProofStep==3 && ProofTime>5.4f)
        {
            GatherPress();
            ProofStep=4;
        }
        FString Dir;
        if (FParse::Value(FCommandLine::Get(),TEXT("GatherFilmDir="),Dir) && ProofTime>.35f &&
            ProofTime>=.35f+FilmFrame/24.f && FilmFrame<240 && !FScreenshotRequest::IsScreenshotRequested())
        {
            if (FilmFrame==0) UE_LOG(LogTemp,Display,TEXT("GATHER_AUDIO start=%lld"),FMath::RoundToInt(GetWorld()->GetTimeSeconds()*24000));
            FScreenshotRequest::RequestScreenshot(Dir/FString::Printf(TEXT("%06d.png"),FilmFrame),true,false);
            if (++FilmFrame==240) UE_LOG(LogTemp,Display,TEXT("GATHER_FRAMES requested"));
        }
    }
    if (!Reload && ProofStep==2 && ProofTime>(Film?1.5:.7))
    {
        const int I=F.Nearest(GetActorLocation());
        if (I>=0) UE_LOG(LogTemp,Display,TEXT("GATHER_FOCUS owner=%d id=%s"),Slot,*F.Sites[I].Id);
        GatherPress();
        if (!Film && Slot==2)
        {
            GatherPress();
            check(Locked.IsEmpty());
            GatherPress();
        }
        ProofStep=3;
    }
    if (!Reload && ProofStep==3 && !Film && ProofTime>.81)
    {
        if (Slot<=4) ServerGather(Target);
        ProofStep=4;
    }
    if (!Session.bChecked && ProofTime>(Reload?.6:3.9))
    {
        Session.bChecked=true;
        UE_LOG(LogTemp,Display,TEXT("GATHER_SYNC owner=%d wood=%d stone=%d pine=%d rock=%d"),
            Slot,F.Wood,F.Stone,F.Sites[Tree].Damage,F.Sites[Rock].Damage);
    }
    if (Reload && ProofStep==2 && F.Sites[Tree].Damage==0 && F.Sites[Rock].Damage==0)
    {
        UE_LOG(LogTemp,Display,TEXT("GATHER_GROWN owner=%d wood=%d stone=%d"),Slot,F.Wood,F.Stone);
        ProofStep=3;
    }
}
#endif
