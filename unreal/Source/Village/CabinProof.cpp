#include "Camp.h"
#if !UE_BUILD_SHIPPING
#include "Engine/World.h"
#include "EngineUtils.h"
#include "GameFramework/SpringArmComponent.h"
#include "GameFramework/PlayerController.h"
#include "HAL/FileManager.h"
#include "Misc/Paths.h"
#include "UnrealClient.h"

using namespace Timber;
void ACamper::BuildProof(float Dt)
{
    int TestId=0;
    if (!Slot || !FParse::Value(FCommandLine::Get(),TEXT("CampTest="),TestId) || TestId<=0) return;
    auto* State=GetWorld()->GetGameState<ACampState>();
    if (!State || State->Field.Sites.IsEmpty()) return;
    const bool Reload=FParse::Param(FCommandLine::Get(),TEXT("CabinReload"));
    const bool Film=FParse::Param(FCommandLine::Get(),TEXT("CabinFilm"));
    int Budget=0;
    FParse::Value(FCommandLine::Get(),TEXT("CabinBudget="),Budget);
    if (!ProofStep)
    {
        int Peers=0;
        for (TActorIterator<ACamper> It(GetWorld());It;++It) if (It->Slot) ++Peers;
        if (Peers!=Session.Expected || (Reload && State->Parts.Num()!=24) || (Budget && State->Parts.Num()!=Budget)) return;
        UE_LOG(LogTemp,Display,TEXT("WOOD_READY slot=%d parts=%d"),Slot,State->Parts.Num());
        ProofStep=1;
    }
    if (ProofStep==1)
    {
        const FString File=FPaths::ProjectSavedDir()/TEXT("Tests")/FString::FromInt(TestId)/TEXT("wood.start");
        if (!IFileManager::Get().FileExists(*File)) return;
        ProofStep=2;
        if (Film) ProofTime=-2.5f;
    }
    ProofTime+=Dt;
    if (Budget)
    {
        auto* CameraArm=FindComponentByClass<USpringArmComponent>();
        CameraArm->bDoCollisionTest=false;
        CameraArm->TargetOffset=FVector(0,0,Budget==500?1750:3450);
        GetController()->SetControlRotation(FRotator(-31,0,0));
        if (ProofTime>2.f && !Session.bChecked)
        {
            if (++FilmFrame==1) Builder.Until=FPlatformTime::Seconds();
            const double Elapsed=FPlatformTime::Seconds()-Builder.Until;
            if (Elapsed>=5. && FilmFrame>10)
            {
                UE_LOG(LogTemp,Display,TEXT("WOOD_BUDGET pieces=%d frames=%d seconds=%.3f mean_ms=%.2f fps=%.1f"),
                    State->Parts.Num(),FilmFrame-1,Elapsed,1000*Elapsed/(FilmFrame-1),(FilmFrame-1)/Elapsed);
                Session.bChecked=true;
            }
        }
        return;
    }
    if (Film)
    {
        auto* Arm=FindComponentByClass<USpringArmComponent>();
        Arm->TargetArmLength=815;
        Arm->TargetOffset=FVector(370,95,108);
        Arm->bDoCollisionTest=false;
        GetController()->SetControlRotation(FRotator(-17,-33+ProofTime*2.8,0));
        if (ProofStep==2 && ProofTime>.18f) {BuildMenu();ProofStep=3;}
        FString Dir;
        if (FParse::Value(FCommandLine::Get(),TEXT("CabinFrames="),Dir) &&
            ProofTime>.35f && FilmFrame<336 && !FScreenshotRequest::IsScreenshotRequested())
        {
            FScreenshotRequest::RequestScreenshot(Dir/FString::Printf(TEXT("%06d.png"),FilmFrame),true,false);
            if (++FilmFrame==336) UE_LOG(LogTemp,Display,TEXT("WOOD_FILMED"));
        }
    }
    struct FStep {int Kind,Anchor;double X,Y,Z;int Turn=0;};
    const FStep Steps[]={
        {Floor,0,1400,200,0},{Floor,1,1490,200,18},{Floor,1,1400,288,18},{Floor,2,1600,288,18},
        {Frame,1,1310,200,18},{Door,5,1300,118,118},{Window,3,1310,400,18},
        {Wall,2,1690,200,18},{Wall,4,1690,400,18},
        {Window,1,1400,110,18},{Wall,2,1600,110,18},{Window,3,1400,490,18},{Wall,4,1600,490,18},
        {Roof,10,1400,100,248},{Roof,11,1600,100,248},{Roof,14,1400,290,350},{Roof,15,1600,290,350},
        {Ridge,14,1400,290,350},{Ridge,15,1600,290,350},{Lantern,0,1200,350,0},
        {Pillar,3,1400,490,18},{Fence,0,1110,-200,0},
        {Floor,0,1400,-200,0},{Stairs,23,1490,-200,18},{Floor,24,1880,-200,243}
    };
    const float Begin=Film?1.8f:.6f;
    const float Period=Film?.45f:.11f;
    const float Time=ProofTime-Begin;
    if (!Reload && !Film && ProofStep==2 && Time>=0)
    {
        // Every peer requests the very same socket, including any peer whose
        // preview already received another player's winning placement.
        const auto Race=Snap(Floor,0,FVector(1400,200,0),0,State->Parts);
        ServerBuild(Place,Floor,0,FVector(1400,200,0),0,Race.Piece.Pack());
        ProofStep=3;
    }
    if (!Reload && Slot==1)
    {
        const int Limit=Film?21:25;
        const float Start=Film?0.f:.55f;
        const int N=Film?ProofStep-3:ProofStep-2;
        if (N>=0 && N<Limit && Time>=Start+N*Period && ProofStep>=3)
        {
            const auto& Step=Steps[N];
            if (Film && Builder.Menu) BuildSelect(Floor);
            Builder.Active=true;
            Builder.Kind=Step.Kind;
            Builder.Turn=Step.Turn;
            Builder.Aim=FVector(Step.X,Step.Y,Step.Z);
            Builder.Target=Step.Anchor;
            Builder.Plan=Check(*State,*this,Step.Kind,Step.Turn,Builder.Aim,Step.Anchor);
            if (Time>=Start+(N+.67f)*Period)
            {
                if (!Builder.Plan.Allowed())
                    UE_LOG(LogTemp,Error,TEXT("WOOD_FAIL step=%d %s"),N+1,*Builder.Plan.Hint);
                SubmitPiece();
                ++ProofStep;
            }
        }
        if (!Film && ProofStep==27)
        {
            BuildClose();
            FHitResult FloorHit;
            const bool Hit=GetWorld()->LineTraceSingleByChannel(FloorHit,FVector(1400,200,145),
                FVector(1400,200,-40),ECC_Visibility) && State->HitPiece(FloorHit)==1;
            const bool Checks=Hit &&
                Check(*State,*this,Floor,0,FVector(1000,-800,0),0).Hint==TEXT("Reserved for the town") &&
                !Snap(Stairs,0,FVector(1880,-200,260),25,State->Parts).Allowed() &&
                Check(*State,*this,Floor,0,FVector(0,0,0),0).Hint==TEXT("Reserved for the town") &&
                !Check(*State,*this,Floor,0,FVector(1400,400,0),0).Hint.IsEmpty() &&
                !Check(*State,*this,Floor,0,FVector(7400,0,0),0).Allowed() &&
                !Check(*State,*this,Door,0,FVector(1300,200,0),0).Allowed() &&
                !Check(*State,*this,Floor,0,FVector(1400,200,0),0).Allowed();
            UE_LOG(LogTemp,Display,TEXT("WOOD_RULES pass=%d"),int(Checks));
            ServerBuild(BeginPickup,0,0,FVector::ZeroVector,25,0);
            ++ProofStep;
        }
        if (!Film && ProofStep==28 && Time>4.4f)
        {
            ServerBuild(Remove,0,0,FVector::ZeroVector,25,0);
            ++ProofStep;
        }
        if (Film && ProofStep==24 && Time>9.6f)
        {
            BuildClose();
            if (auto* DoorPart=Find(State->Parts,6)) ServerBuild(Toggle,0,0,FVector::ZeroVector,6,DoorPart->Pack());
            ++ProofStep;
        }
    }
    if (!Film && !Reload && Slot==2 && Time>4.7f && ProofStep==3)
    {
        if (auto* P=Find(State->Parts,6)) ServerBuild(Toggle,0,0,FVector::ZeroVector,6,P->Pack());
        ++ProofStep;
    }
    if (!Film && !Reload && Slot==1 && Time>=5.15f && Time<5.93f)
        AddMovementInput(FVector(1,0,0),1);
    if (!Film && !Session.bChecked && Time>(Reload?.6f:6.5f))
    {
        const auto* P=Find(State->Parts,6);
        UE_LOG(LogTemp,Display,TEXT("WOOD_SYNC owner=%d count=%d wood=%d stone=%d open=%d x=%.1f"),
            Slot,State->Parts.Num(),State->Field.Wood,State->Field.Stone,int(P && P->Open),GetActorLocation().X);
        Session.bChecked=true;
    }
}
#endif
