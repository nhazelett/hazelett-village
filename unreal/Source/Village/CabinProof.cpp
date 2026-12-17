#include "Camp.h"
#if !UE_BUILD_SHIPPING
#include "Engine/World.h"
#include "EngineUtils.h"
#include "GameFramework/SpringArmComponent.h"
#include "GameFramework/PlayerController.h"
#include "HAL/FileManager.h"
#include "Misc/Paths.h"
#include "UnrealClient.h"
#include "Widgets/Input/SEditableTextBox.h"

using namespace Timber;
void ACamper::BuildProof(float Dt)
{
    int TestId=0;
    if (!Slot || !FParse::Value(FCommandLine::Get(),TEXT("CampTest="),TestId) || TestId<=0) return;
    auto* State=GetWorld()->GetGameState<ACampState>();
    if (!State || State->Field.Sites.IsEmpty()) return;
    const bool Reload=FParse::Param(FCommandLine::Get(),TEXT("CabinReload"));
    const bool Advanced=FParse::Param(FCommandLine::Get(),TEXT("WorkshopProof"));
    const bool Film=FParse::Param(FCommandLine::Get(),TEXT("CabinFilm"));
    int Budget=0;
    FParse::Value(FCommandLine::Get(),TEXT("CabinBudget="),Budget);
    if (!ProofStep)
    {
        int Peers=0;
        for (TActorIterator<ACamper> It(GetWorld());It;++It) if (It->Slot) ++Peers;
        if (Peers!=Session.Expected || (Reload && State->Parts.Num()!=(Advanced?38:26)) || (Budget && State->Parts.Num()!=Budget)) return;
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
        Arm->TargetArmLength=Advanced?1050:815;
        Arm->TargetOffset=FVector(370,95,Advanced?232:108);
        Arm->bDoCollisionTest=false;
        GetController()->SetControlRotation(FRotator(Advanced?-13:-17,-33+ProofTime*2.8,0));
        if (ProofStep==2 && ProofTime>.18f) {BuildMenu();if (Advanced) Builder.Kind=Masonry*Count;ProofStep=3;}
        FString Dir;
        if (FParse::Value(FCommandLine::Get(),TEXT("CabinFrames="),Dir) &&
            ProofTime>.35f && FilmFrame<336 && !FScreenshotRequest::IsScreenshotRequested())
        {
            FScreenshotRequest::RequestScreenshot(Dir/FString::Printf(TEXT("%06d.png"),FilmFrame),true,false);
            if (++FilmFrame==336) UE_LOG(LogTemp,Display,TEXT("WOOD_FILMED"));
        }
    }
    struct FStep {int Kind,Anchor;double X,Y,Z;int Turn=0;};
    constexpr double Offset=7000;
    if (Advanced)
    {
        constexpr int S=Masonry*Count, T=Beams*Count;
        const FStep Lodge[]={
            {S+Floor,0,1400,200,0},{S+Floor,1,1490,200,18},{S+Floor,1,1400,288,18},{S+Floor,2,1600,288,18},
            {S+Frame,1,1310,200,18},{T+Door,5,1300,118,118},{S+Window,3,1310,400,18},
            {S+Wall,2,1690,200,18},{S+Wall,4,1690,400,18},
            {S+Window,1,1400,110,18},{S+Wall,2,1600,110,18},{S+Window,3,1400,490,18},{S+Wall,4,1600,490,18},
            {T+Floor,5,1300,200,248},{T+Floor,14,1490,200,258},{T+Floor,14,1400,288,258},{T+Floor,15,1600,288,258},
            {T+Window,14,1310,200,258},{T+Wall,16,1310,400,258},{T+Wall,15,1690,200,258},{T+Window,17,1690,400,258},
            {T+Window,14,1400,110,258},{T+Wall,15,1600,110,258},{T+Window,16,1400,490,258},{T+Wall,17,1600,490,258},
            {Roof,22,1400,100,488},{Roof,23,1600,100,488},{Roof,26,1400,290,590},{Roof,27,1600,290,590},
            {Ridge,26,1400,290,590},{Ridge,27,1600,290,590},{T+Lantern,0,1200,450,0},{S+Fence,0,1110,-200,0},
            {S+Floor,0,1400,-200,0},{S+Wall,34,1400,-290,18},{T+Wall,35,1400,-300,220},
            {T+Window,36,1400,-300,454},{S+Wall,37,1400,-300,710},{S+Pillar,34,1490,-200,18}
        };
        const float Time=ProofTime-(Film?1.85f:.6f);
        const float Period=Film?.255f:.10f;
        if (!Reload && !Film && ProofStep==2 && Time>=0)
        {
            const FVector Point(8400,200,0);
            auto Plan=Snap(S+Floor,0,Point,0,State->Parts);
            ServerBuild(Place,S+Floor,0,Point,0,Plan.Piece.Pack());
            ProofStep=3;
        }
        if (!Reload && Slot==1)
        {
            const int N=ProofStep-(Film?3:2);
            const float Start=Film?0.f:.5f;
            if (ProofStep>=3 && N>=0 && N<(Film?32:39) && Time>=Start+N*Period)
            {
                const auto& Step=Lodge[N];
                if (Film && Builder.Menu) BuildSelect(S+Floor);
                Builder.Active=true;
                Builder.Kind=Step.Kind;
                Builder.Turn=Step.Turn;
                Builder.Aim=FVector(Offset+Step.X,Step.Y,Step.Z);
                Builder.Target=Step.Anchor;
                Builder.Plan=Check(*State,*this,Step.Kind,Step.Turn,Builder.Aim,Step.Anchor);
                if (Time>=Start+(N+.65f)*Period)
                {
                    if (!Builder.Plan.Allowed()) UE_LOG(LogTemp,Error,TEXT("WOOD_FAIL step=%d %s"),N+1,*Builder.Plan.Hint);
                    SubmitPiece();
                    ++ProofStep;
                }
            }
            if (Film && ProofStep==35 && Time>8.35f)
            {
                BuildClose();
                auto* HUD=CastChecked<ACampHUD>(CastChecked<APlayerController>(GetController())->GetHUD());
                HUD->OpenCarving(5);
                if (HUD->NameField) HUD->NameField->SetText(FText::FromString(TEXT("Baxter's Rest")));
                ++ProofStep;
            }
            if (Film && ProofStep==36 && Time>9.85f)
            {
                auto* HUD=CastChecked<ACampHUD>(CastChecked<APlayerController>(GetController())->GetHUD());
                HUD->FinishCarving(false);
                if (!State->CarvingKit || State->Inscription(5)!=TEXT("Baxter's Rest"))
                    UE_LOG(LogTemp,Error,TEXT("WOOD_FAIL carve"));
                ++ProofStep;
            }
            if (!Film && ProofStep==41)
            {
                BuildClose();
                const auto& Parts=State->Parts;
                bool Good=Parts.Num()==39 && !Snap(Wall,0,{},36,Parts).Allowed() &&
                    !Snap(T+Wall,0,{},37,Parts).Allowed() && !Snap(S+Wall,0,{},38,Parts).Allowed() &&
                    !Check(*State,*this,T+Floor,0,FVector(8400,200,0),0).Allowed() &&
                    !ValidInscription(TEXT("bad\nname")) && !ValidInscription(FString::ChrN(25,'A'));
                for (int K=0;K<CatalogSize;++K)
                {
                    FPart Part;
                    Part.Id=766;
                    Part.Kind=K%Count;
                    Part.Tier=K/Count;
                    Part.Level=Part.Tier+1;
                    Part.Turn=3;
                    const FPart Copy=FPart::Unpack(Part.Pack());
                    Good&=Copy.Index()==K && Copy.Id==Part.Id && Copy.Level==Part.Level && Copy.Turn==3;
                }
                UE_LOG(LogTemp,Display,TEXT("WOOD_RULES pass=%d"),int(Good));
                ServerBuild(BeginPickup,0,0,FVector::ZeroVector,39,0);
                ++ProofStep;
            }
            if (!Film && ProofStep==42 && Time>5.5f)
            {
                ServerBuild(Remove,0,0,FVector::ZeroVector,39,0);
                ++ProofStep;
            }
        }
        if (!Reload && !Film && Slot==2 && Time>5.9f && ProofStep==3)
        {
            ServerCarve(5,TEXT("First light"),TEXT(""));
            ServerCarve(5,TEXT("Stale"),TEXT(""));
            ServerCarve(5,TEXT("Baxter's Rest"),TEXT("First light"));
            if (auto* DoorPart=Find(State->Parts,6)) ServerBuild(Toggle,0,0,FVector::ZeroVector,6,DoorPart->Pack());
            ++ProofStep;
        }
        if (!Reload && !Film && Slot==1 && Time>=6.4f && Time<7.18f) AddMovementInput(FVector(1,0,0),1);
        if (!Film && !Session.bChecked && Time>(Reload?.95f:7.9f))
        {
            const auto* Entry=Find(State->Parts,6);
            const auto* Third=Find(State->Parts,37);
            const auto* Fourth=Find(State->Parts,38);
            const bool Good=State->CarvingKit && State->Inscription(5)==TEXT("Baxter's Rest") &&
                Third && Third->Tier==Beams && Third->Level==2 && Fourth && Fourth->Tier==Masonry && Fourth->Level==3;
            UE_LOG(LogTemp,Display,TEXT("WOOD_SYNC owner=%d count=%d wood=%d stone=%d open=%d workshop=%d x=%.1f"),
                Slot,State->Parts.Num(),State->Field.Wood,State->Field.Stone,int(Entry && Entry->Open),int(Good),GetActorLocation().X);
            Session.bChecked=true;
        }
        return;
    }
    const FStep Steps[]={
        {Floor,0,1400,200,0},{Floor,1,1490,200,18},{Floor,1,1400,288,18},{Floor,2,1600,288,18},
        {Frame,1,1310,200,18},{Door,5,1300,118,118},{Window,3,1310,400,18},
        {Wall,2,1690,200,18},{Wall,4,1690,400,18},
        {Window,1,1400,110,18},{Wall,2,1600,110,18},{Window,3,1400,490,18},{Wall,4,1600,490,18},
        {Roof,10,1400,100,248},{Roof,11,1600,100,248},{Roof,14,1400,290,350},{Roof,15,1600,290,350},
        {Ridge,14,1400,290,350},{Ridge,15,1600,290,350},{Lantern,0,1200,350,0},
        {Pillar,3,1400,490,18},{Fence,0,1110,-200,0},
        {Floor,0,1400,-200,0},{Stairs,23,1490,-200,18},{Wall,23,1400,-290,18},{FlatRoof,25,1400,-300,238,3},{Floor,24,1880,-200,243}
    };
    const FStep Terrace[]={
        {FlatRoof,5,1300,200,245},{FlatRoof,14,1490,200,272},
        {FlatRoof,14,1400,290,272,1},{FlatRoof,16,1490,400,272,1},
        {Lantern,0,1200,350,0},{Pillar,3,1400,490,18}
    };
    const float Begin=Film?1.8f:.6f;
    const float Period=Film?.45f:.11f;
    const float Time=ProofTime-Begin;
    if (!Reload && !Film && ProofStep==2 && Time>=0)
    {
        // Every peer requests the very same socket, including any peer whose
        // preview already received another player's winning placement.
        const auto Race=Snap(Floor,0,FVector(Offset+1400,200,0),0,State->Parts);
        ServerBuild(Place,Floor,0,FVector(Offset+1400,200,0),0,Race.Piece.Pack());
        ProofStep=3;
    }
    if (!Reload && Slot==1)
    {
        const int Limit=Film?19:27;
        const float Start=Film?0.f:.55f;
        const int N=Film?ProofStep-3:ProofStep-2;
        if (N>=0 && N<Limit && Time>=Start+N*Period && ProofStep>=3)
        {
            const auto& Step=Film && N>=13?Terrace[N-13]:Steps[N];
            if (Film && Builder.Menu) BuildSelect(Floor);
            Builder.Active=true;
            Builder.Kind=Step.Kind;
            Builder.Turn=Step.Turn;
            Builder.Aim=FVector(Offset+Step.X,Step.Y,Step.Z);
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
        if (!Film && ProofStep==29)
        {
            BuildClose();
            FHitResult FloorHit;
            const bool Hit=GetWorld()->LineTraceSingleByChannel(FloorHit,FVector(Offset+1400,200,145),
                FVector(Offset+1400,200,-40),ECC_Visibility) && State->HitPiece(FloorHit)==1;
            const auto& Kit=State->Kit;
            const auto TestSite=[&](int Kind,double X,double Y)
            {
                FPart Part;
                Part.Kind=Kind;
                Part.X=FMath::RoundToInt(X/50.);
                Part.Y=FMath::RoundToInt(Y/50.);
                return Boundary(Kit,Part);
            };
            bool Snaps=true;
            for (int Turn=0;Turn<4;++Turn)
            {
                auto RoofPlan=Snap(FlatRoof,Turn,FVector(8400,-300,238),25,State->Parts);
                Snaps&=RoofPlan.Allowed() && RoofPlan.Piece.Turn==Turn &&
                    RoofPlan.Piece.At().Equals(FVector(8400,-200,258));
            }
            const bool Checks=Hit && Snaps &&
                TestSite(Floor,0,0)==TEXT("Reserved for bonfire upgrades") &&
                TestSite(Floor,2000,0)==TEXT("Reserved for bonfire upgrades") &&
                TestSite(Floor,4000,0)==TEXT("Reserved for the village") &&
                TestSite(FlatRoof,6500,0)==TEXT("Reserved for the village") &&
                TestSite(FlatRoof,-6500,0)==TEXT("Reserved for the village") &&
                TestSite(Floor,6600,0).IsEmpty() && TestSite(Floor,0,-10800).IsEmpty() &&
                TestSite(Floor,3000,5800)==TEXT("Reserved for the village") &&
                TestSite(Floor,11000,0)==TEXT("Beyond the map edge") &&
                !Snap(Stairs,0,FVector(8880,-200,260),27,State->Parts).Allowed() &&
                !Check(*State,*this,Floor,0,FVector(8400,400,0),0).Allowed() &&
                !Check(*State,*this,Floor,0,FVector(10800,0,0),0).Allowed() &&
                !Check(*State,*this,Door,0,FVector(8300,200,0),0).Allowed() &&
                !Check(*State,*this,Floor,0,FVector(8400,200,0),0).Allowed();
            UE_LOG(LogTemp,Display,TEXT("WOOD_RULES pass=%d"),int(Checks));
            ServerBuild(BeginPickup,0,0,FVector::ZeroVector,27,0);
            ++ProofStep;
        }
        if (!Film && ProofStep==30 && Time>4.55f)
        {
            ServerBuild(Remove,0,0,FVector::ZeroVector,27,0);
            ++ProofStep;
        }
        if (Film && ProofStep==22 && Time>8.65f)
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
