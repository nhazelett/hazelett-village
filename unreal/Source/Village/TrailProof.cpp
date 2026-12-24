#include "Camp.h"
#if !UE_BUILD_SHIPPING
#include "Homecoming.h"
#include "JsonObjectConverter.h"
#include "Serialization/JsonSerializer.h"
#include "TrailRules.h"
#include "ValleyScene.h"
#include "SwordGrip.h"
#include "AudioMixerBlueprintLibrary.h"
#include "Components/AudioComponent.h"
#include "Components/SkeletalMeshComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/GameViewportClient.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "GameFramework/PlayerController.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "InputKeyEventArgs.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"
#include "UnrealClient.h"

// Scripted inputs for isolated Development worlds. The test drives the normal
// interaction and movement routes. Results are sampled from each process.
void ACamper::TrailProof(float Dt)
{
    FString Id;
    auto* State=GetWorld()->GetGameState<ACampState>();
    auto* PC=Cast<APlayerController>(GetController());
    if (!State || !PC || !ACampMode::TestWorld(Id)) return;
    const auto Dir=FPaths::ProjectSavedDir()/TEXT("Tests")/Id;
    int32 Shot=0;
    if (HasAuthority() && Slot==1 && FParse::Value(FCommandLine::Get(),TEXT("SwordStudy="),Shot) && Shot>0)
    {
        SwordStudy(*State,*PC,Dir,Shot);
        return;
    }
    if (HasAuthority() && Slot==1 && FParse::Param(FCommandLine::Get(),TEXT("TrailReview")))
    {
        TrailReview(*State,*PC,Dir);
        return;
    }
    if (ProofReaction>=3)
    {
        const auto& H=State->Story.Hunt;
        const double Left=H.Spin+FHuntRules::Get().Impact-State->StageTime();
        if (H.For(Slot).Pending && Left<(ProofReaction==5?.525:.245) && Left>0)
        {
            if (ProofReaction==3) RaiseShield();
            else
            {
                if (ProofReaction==5)
                    PC->SetControlRotation(FRotator(-9.,(GetActorLocation()-FHuntRules::Post()).Rotation().Yaw,0.));
                BeginRun();
                EndRun();
            }
            ProofReaction=0;
        }
    }
    else if (ProofReaction)
    {
        // React from the guest's own replicated warning and stage clock.
        // This never sets a hit, a result or an invulnerability window.
        for (const auto& T:State->Pack)
        {
            if (T.Target!=Slot || (T.Phase!=BladeRules::Tell && T.Phase!=BladeRules::Attack) ||
                (ProofReaction==1 && T.Spin) || (ProofReaction==2 && !T.Spin)) continue;
            const double Left=WarningLeft(T,State->StageTime());
            if (!BladeRules::Accented(T.Spin,Left)) continue;
            UE_LOG(LogTemp,Display,TEXT("BLADE_CUE slot=%d spin=%d left=%.3f lead=%.3f"),Slot,int(T.Spin),
                Left,T.At+T.Strike().Contact()-State->StageTime()-Left);
            if (ProofReaction==1) RaiseShield();
            else { BeginRun(); EndRun(); }
            ProofReaction=0;
            break;
        }
    }
    if (bWalkToGate)
    {
        auto G=FVillagePlan::Trail().Gate(bInWood);
        // Pass a companion who may still be standing in the middle lane.
        FVector Offset=FVector(G.X,bInWood && Slot==2 ? 104. : G.Y,0)-GetActorLocation();
        bWalkToGate=Offset.Size2D()>(Slot==2 ? 125. : 195.) && !Crossing();
        if (bWalkToGate) AddMovementInput(Offset.GetSafeNormal2D());
    }
    if (ProofTime>0)
    {
        ProofTime-=Dt;
        if (!Crossing() && !InOpening()) AddMovementInput(FRotator(0,WorkYaw,0).Vector());
    }
    TrailSample-=Dt;
    if (TrailSample>0) return;
    TrailSample=.095f;
    FString Request;
    if (FFileHelper::LoadFileToString(Request,*(Dir/FString::Printf(TEXT("trail-%d.txt"),Slot))))
    {
        TArray<FString> Words;
        Request.ParseIntoArrayWS(Words);
        if (Words.Num()>=2 && FCString::Atoi(*Words[0])>TrailCommand)
        {
            TrailCommand=FCString::Atoi(*Words[0]);
            const FString& Op=Words[1];
            if (Op==TEXT("survey") || Op==TEXT("grove") || Op==TEXT("river"))
                ValeView::Probe(*State,Slot,TrailCommand,Words,Dir,GetActorLocation(),Locked);
            if (FParse::Param(FCommandLine::Get(),TEXT("BladePeers"))) BattleProof(Op);
            if (Op==TEXT("use")) Interact();
            if (Op==TEXT("bow")) ToggleBow();
            if (Op==TEXT("trial")) SendHunt(HuntAction::Enter);
            if (Op==TEXT("lock")) SendHunt(HuntAction::Lock);
            if (Op==TEXT("name")) NameSword();
            if (Op==TEXT("named") && Words.Num()==3) EndNaming(Words[2],true);
            if (Op==TEXT("etch") && Words.Num()==3) SendHunt(HuntAction::Rename,Words[2]);
            if (Op==TEXT("postblock") || Op==TEXT("postroll") || Op==TEXT("postclip") || Op==TEXT("postaway"))
            {
                ProofReaction=Op==TEXT("postblock")?3:Op==TEXT("postroll")?4:Op==TEXT("postaway")?5:0;
                AttackPress();
                AttackRelease();
            }
            if (Op==TEXT("aim") && Words.Num()>=3 && State->Story.HasHunt())
            {
                auto& H=State->Story.Hunt;
                const double Now=State->StageTime();
                float Lift=0;
                FVector To;
                bool Found=false;
                if (const auto* Animal=H.Find(Words[2]))
                {
                    To=Animal->At(Now)+FVector(0,0,Animal->Kind().Height*.49);
                    Found=!Animal->Gone;
                }
                else if (Words[2]==TEXT("mark"))
                    Found=H.For(Slot).Target(Now,To,Lift)>=0 && Lift>.8f;
                if (Found)
                {
                    const auto Offset=To-GetActorLocation()-FVector(0,0,68);
                    const double Side=FHuntRules::Get().Shoulder;
                    const auto Yaw=Offset.Rotation().Yaw-FMath::RadiansToDegrees(FMath::Asin(Side/FMath::Max(Side,Offset.Size2D())));
                    PC->SetControlRotation((Offset-FRotator(0,Yaw,0).RotateVector({0,Side,0})).Rotation());
                    if (Words.Num()==4 && Words[3]==TEXT("fire")) AttackPress();
                }
            }
            if (Op==TEXT("recipes")) Recipes();
            if (Op==TEXT("askcook") && Words.Num()==5)
                ServerCook(FCString::Atoi(*Words[2]),FCString::Atoi(*Words[3]),Words[4]);
            if (Op==TEXT("kitchen"))
            {
                const auto& K=State->Story.Kitchen;
                const auto& P=K.For(Slot);
                const auto Use=CookUse(State->Story);
                auto Row=MakeShared<FJsonObject>();
                K.Write(Row);
                if (K.Open()) Row->GetObjectField(TEXT("kitchen"))->RemoveField(TEXT("time"));
                FString Snapshot;
                FJsonSerializer::Serialize(Row,TJsonWriterFactory<TCHAR,TCondensedJsonPrintPolicy<TCHAR>>::Create(&Snapshot));
                const auto Name=Use.Food.IsEmpty()?FString(TEXT("-")):Use.Food.Replace(TEXT(" "),TEXT("_"));
                const auto& V=State->StoryScene.Kitchen;
                UE_LOG(LogTemp,Display,TEXT("COOK_SAMPLE %d %d %u %d %d %d %d %d %.2f %.2f %d %d %d %s %d %d %d %d"),
                    Slot,TrailCommand,FCrc::StrCrc32(*Snapshot),K.Book.Num(),K.Shelf.Num(),P.Sold,P.Pot.Num(),
                    P.MaxStamina(),Blade.Energy,P.FedUntil-K.Time,int(P.Ready>0),int(Use.Action),Use.Option,*Name,
                    int(bJournal && TradePage==RecipePage),RecipeRow,int(V.Supper),V.Glow.Num());
            }
            if (Op==TEXT("garden")) GardenSize();
            if (Op==TEXT("select")) GardenChoice();
            if (Op==TEXT("movebed")) GardenMove();
            if (Op==TEXT("packbed")) GardenPack();
            if (Op==TEXT("requestbed") && Words.Num()==5)
                ServerFarm(FCString::Atoi(*Words[2]),FCString::Atoi(*Words[3]),FCString::Atoi(*Words[4]));
            if (Op==TEXT("plantings") && State->Story.HasFarm())
            {
                for (int32 Level:{1,30})
                {
                    FRandomStream Seed(12202026);
                    int32 Prize=0,Fine=0,Total=0;
                    for (int J=0;J<1000;++J)
                    {
                        FGardenBed B;
                        B.Bonus=FSkillBook::Get().Bonus(Level);
                        B.Plants=1;
                        B.Ripen(1,false,Seed);
                        Prize+=B.Best==Garden::Prize;
                        Fine+=B.Best==Garden::Fine;
                        Total+=B.Amount;
                    }
                    UE_LOG(LogTemp,Display,TEXT("GARDEN_DRAW %d %d %d %d %d %d"),Slot,TrailCommand,Level,Prize,Fine,Total);
                }
            }
            if (Op==TEXT("board"))
                UE_LOG(LogTemp,Display,TEXT("BOARD_SAMPLE %d %d %d %d"),Slot,TrailCommand,
                    int(bJournal),int(bJournal && TradePage==GardenPage));
            if (Op==TEXT("farm"))
            {
                const auto& S=State->Story;
                const auto& F=S.Farm;
                const auto Use=GardenUse(S,false);
                FString Plots;
                for (const auto& B:F.Beds)
                    Plots+=FString::Printf(TEXT(" %d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d"),B.Id,B.Owner,B.Side,B.Crop,B.Plants,
                        int(B.Watered),B.Best,B.Amount,B.Grams,FMath::RoundToInt32(B.At.X),FMath::RoundToInt32(B.At.Y));
                // Compare all replicated property values, including each
                // owner's inbox and crate, independent of animation clocks.
                auto Row=MakeShared<FJsonObject>();
                F.Write(Row);
                if (F.Started())
                {
                    const auto Root=Row->GetObjectField(TEXT("farm"));
                    Root->RemoveField(TEXT("freeStart"));
                    Root->SetNumberField(TEXT("day"),FMath::FloorToInt(F.Day));
                }
                int32 I=0;
                for (const auto& A:S.Hunt.Players)
                    Row->SetObjectField(FString::FromInt(++I),FJsonObjectConverter::UStructToJsonObject(A.Bag));
                Row->SetObjectField(TEXT("stock"),FJsonObjectConverter::UStructToJsonObject(S.Hunt.Stock));
                FString Snapshot;
                FJsonSerializer::Serialize(Row,TJsonWriterFactory<TCHAR,TCondensedJsonPrintPolicy<TCHAR>>::Create(&Snapshot));
                int32 Visible=0;
                for (const auto& Item:State->StoryScene.Garden.Models)
                    // Grown vegetables only, not the fresh mounds and seed leaves.
                    if (Item.Key.StartsWith(TEXT("plot")) && Item.Key.Contains(TEXT("veg")) && !Item.Key.Contains(TEXT("soil")) &&
                        !Item.Key.Contains(TEXT("leaf")) && Item.Value->IsVisible()) ++Visible;
                UE_LOG(LogTemp,Display,TEXT("FARM_SAMPLE %d %d %u %d %d %d %d %d %d %d %d %d%s"),Slot,TrailCommand,
                    FCrc::StrCrc32(*Snapshot),F.Winner,F.Trophy,int(F.HatBack),F.Patches.Num(),Visible,
                    int(Use.Action),Use.Id,Use.Option,BedSide,*Plots);
            }
            if (Op==TEXT("hunt"))
            {
                const auto& H=State->Story.Hunt;
                FString Gear,Animals,Stock;
                for (const auto& A:H.Players)
                    Gear+=FString::Printf(TEXT(" %s,%s,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d"),
                        A.Owner.IsEmpty()?TEXT("-"):*A.Owner.Replace(TEXT(" "),TEXT("_")),A.Sword.IsEmpty()?TEXT("-"):*A.Sword,
                        int(A.Bow),A.Hits,int(A.Block),int(A.Roll),A.Contest,A.Rounds,A.Points,A.Post.Score,
                        A.Mark.Score,A.Bag.Goods.Num(),int(A.Drawn));
                for (const auto& A:H.Animals)
                    Animals+=FString::Printf(TEXT(" %s,%s,%d,%d,%d,%d,%d,%d,%d"),*A.Id,
                        A.Finder.IsEmpty()?TEXT("-"):*A.Finder.Replace(TEXT(" "),TEXT("_")),A.Taken,A.Studied,A.Wounds,
                        int(A.Gone),int(A.Away),int(A.Fine),A.Mark);
                for (const auto& A:H.Stock.Goods) Stock+=FString::Printf(TEXT(" %s,%d,%d"),
                    *A.Item.Replace(TEXT(" "),TEXT("_")),A.Count,int(A.Fine));
                UE_LOG(LogTemp,Display,TEXT("HUNT_SAMPLE %d %d %.3f %d %d%s |%s |%s"),Slot,TrailCommand,
                    State->StageTime()-H.Spin,H.Perch,int(State->Story.TrailOpen(Slot)),*Gear,*Animals,*Stock);
            }
            if (Op==TEXT("report") && Words.Num()==3)
                if (auto* HUD=Cast<ACampHUD>(PC->GetHUD())) HUD->ReportProof(Words[2]);
            if (Op==TEXT("journal")) Journal();
            if (Op==TEXT("page")) TurnPage();
            // Exercise actual key bindings as well as the direct interaction tests.
            if (Op==TEXT("key") && Words.Num()==4 && (Words[2]==TEXT("F") || Words[2]==TEXT("R") || Words[2]==TEXT("M") ||
                Words[2]==TEXT("Y") || Words[2]==TEXT("U") ||
                Words[2]==TEXT("T") || Words[2]==TEXT("P") || Words[2]==TEXT("G") || Words[2]==TEXT("One") || Words[2]==TEXT("Two") ||
                Words[2]==TEXT("E") || Words[2]==TEXT("Z") || Words[2]==TEXT("Click") || Words[2]==TEXT("LeftShift")) &&
                (Words[3]==TEXT("down") || Words[3]==TEXT("up")))
            {
                const bool Down=Words[3]==TEXT("down");
                PC->InputKey(FInputKeyEventArgs::CreateSimulated(Words[2]==TEXT("F")?EKeys::F:Words[2]==TEXT("M")?EKeys::M:
                    Words[2]==TEXT("Y")?EKeys::Y:Words[2]==TEXT("U")?EKeys::U:
                    Words[2]==TEXT("P")?EKeys::P:Words[2]==TEXT("T")?EKeys::T:Words[2]==TEXT("G")?EKeys::G:
                    Words[2]==TEXT("E")?EKeys::E:Words[2]==TEXT("Z")?EKeys::Z:Words[2]==TEXT("Click")?EKeys::LeftMouseButton:
                    Words[2]==TEXT("LeftShift")?EKeys::LeftShift:Words[2]==TEXT("One")?EKeys::One:Words[2]==TEXT("Two")?EKeys::Two:EKeys::R,
                    Down?IE_Pressed:IE_Released,Down?1.f:0.f));
            }
            if (Op==TEXT("work")) StoryInput(Words.Num()==3?FCString::Atoi(*Words[2]):0);
            if (Op==TEXT("lesson"))
            {
                const auto& S=State->Story;
                const auto Page=LessonWindow(S);
                const auto* Offer=S.Offer(Slot);
                const auto* Step=Offer?FStoryBook::Get().Task(Offer->Key):nullptr;
                const auto Pos=Step?S.Teacher(Step->Giver):FVector::ZeroVector;
                UE_LOG(LogTemp,Display,TEXT("LESSON_SAMPLE %d %d %s %s %d %d %d %.3f %d %s %.1f %.1f %d %d"),
                    Slot,TrailCommand,Page.Task?*Page.Task->Mission:TEXT("-"),Page.Scene?TEXT("scene"):Page.Speech?TEXT("speech"):
                    Page.Picking?TEXT("choice"):Page.Archive?TEXT("archive"):Page.Task?TEXT("card"):TEXT("none"),
                    Page.Index,Page.Count,DesignIndex,TalkBlend,int(InLesson),Step?*Step->Mission:TEXT("-"),
                    Pos.X,Pos.Y,int(Step && S.AtTeacher(Step->Giver,GetActorLocation())),int(S.ReadyForCompany()));
            }
            if (Op==TEXT("read") && Words.Num()==3)
            {
                const FKey Key=Words[2]==TEXT("space")?EKeys::SpaceBar:Words[2]==TEXT("click")?EKeys::LeftMouseButton:
                    Words[2]==TEXT("esc")?EKeys::Escape:Words[2]==TEXT("right")?EKeys::Right:
                    Words[2]==TEXT("left")?EKeys::Left:Words[2]==TEXT("cards")?EKeys::L:EKeys::F;
                if (!LessonKey(Key) && Key==EKeys::F) StoryDown();
            }
            if (Op==TEXT("letgo")) StoryUp();
            if (Op==TEXT("cast")) CastPress();
            if (Op==TEXT("claim") && Words.Num()==3) ServerStory(Words[2],0,true);
            if (Op==TEXT("captions"))
                UE_LOG(LogTemp,Display,TEXT("CAPTION_SAMPLE %d %d %d %u %d"),Slot,TrailCommand,
                    State->Opening.Words.Num(),Homecoming::Fingerprint(State->Opening.Words),State->Opening.BadLine);
            if (Op==TEXT("town"))
            {
                const auto& Book=State->Story;
                const auto& Town=Book.Town;
                FString Homes,Flags;
                for (const auto& Home:Town.Homes)
                    Homes+=FString::Printf(TEXT(" %d,%lld,%lld,%s"),Home.Seat,FMath::RoundToInt(Home.At.X),
                        FMath::RoundToInt(Home.At.Y),*Home.Name.Replace(TEXT(" "),TEXT("_")));
                if (const auto* Dye=Book.Find(TEXT("pick_ribbon")))
                    for (int32 Pick:Dye->Picks) Flags+=FString::FromInt(Pick);
                UE_LOG(LogTemp,Display,TEXT("TOWN_SAMPLE %d %d %d %d %d %d %d %.0f %.2f %s%s"),Slot,TrailCommand,
                    Town.Inspected,Town.Front,Town.Back,Town.Porch,Town.Crooked,GetCharacterMovement()->MaxWalkSpeed,
                    State->Opening.At(State->StageTime()),Flags.IsEmpty()?TEXT("-"):*Flags,*Homes);
            }
            if (Op==TEXT("pet")) ServerPet();
            if (Op==TEXT("closeview"))
                UE_LOG(LogTemp,Display,TEXT("CLOSE_SAMPLE %d %d %d %d %d"),Slot,TrailCommand,
                    State->Story.Forge.Petter,int(bStoryShot),ShotHidden.Num());
            if (Op==TEXT("forge"))
            {
                const auto& Forge=State->Story.Forge;
                FString Gear;
                for (const auto& B:Forge.Bags)
                {
                    Gear+=FString::Printf(TEXT(" %d,%d,%d,%d"),B.Geodes,B.Choice,B.Work,int(B.Holding));
                    for (const auto& T:B.Tools)
                        Gear+=TEXT(",")+T.Id+TEXT("/")+T.Maker.Replace(TEXT(" "),TEXT("_"))+TEXT("/")+T.Quality;
                }
                UE_LOG(LogTemp,Display,TEXT("FORGE_SAMPLE %d %d %d %d %d%s"),Slot,TrailCommand,State->Field.Iron,
                    int(Forge.Purr>=0),int(State->StoryScene.Smithy.Playing),*Gear);
            }
            if (Op==TEXT("lots"))
            {
                const auto& Sites=State->Story.Sites;
                FString List;
                for (const auto& Lot:Sites.Lots)
                    List+=FString::Printf(TEXT(" %s,%d,%d,%d,%d,%d"),*Lot.Id,Lot.Stage,Lot.Wood,
                        Lot.Stone,Lot.Contributors,Lot.Quarters);
                FString Designs;
                for (const auto& Lot:Sites.Lots)
                    if (const auto* Look=State->Story.Look(Lot.Plot()))
                        Designs+=FString::Printf(TEXT(" %s=%s"),*Lot.Id,*Look->Id);
                UE_LOG(LogTemp,Display,TEXT("LOT_LOOKS %d %d%s"),Slot,TrailCommand,*Designs);
                const auto Post=State->Story.Posted();
                UE_LOG(LogTemp,Display,TEXT("LOT_SAMPLE %d %d %s %s %d%s"),Slot,TrailCommand,
                    Sites.Sign()?*Sites.Sign()->Id:TEXT("-"),Post.IsEmpty()?TEXT("-"):*Post,Sites.Load(Slot),*List);
            }
            if (Op==TEXT("story"))
            {
                const auto& Book=State->Story;
                const auto* Focus=Book.Focus(Slot);
                const auto* Active=Book.Current();
                FString Team;
                if (Focus) for (int32 Score:Focus->Counts) Team+=FString::Printf(TEXT(" %d"),Score);
                UE_LOG(LogTemp,Display,TEXT("STORY_SAMPLE %d %d %d %s %d %d %d %d %s %d %d %d %s %d %d%s"),
                    Slot,TrailCommand,Book.Day,Book.PhaseName(),int(Book.Finished),Book.Present,Book.Beds,Book.Hands,
                    Focus?*Focus->Key:TEXT("-"),Focus?Focus->Score(Slot):0,Focus?Focus->Need:0,Focus?Focus->Roster:0,
                    Active?*Active->Key:TEXT("-"),State->Field.Wood,State->Field.Stone,*Team);
            }
            if (Op==TEXT("visit")) VisitTeacher();
            if (Op==TEXT("fence")) FencePress();
            BuildOp(Words);
            if (Op==TEXT("place") || Op==TEXT("remove"))
                ServerFence(FCampFence::Aim(*this),Op==TEXT("remove"));
            if (Op==TEXT("trades"))
            {
                FString Objects;
                for (const auto& Fence:State->Trade.Fences)
                    Objects+=FString::Printf(TEXT(" %s,%d,%d"),*Fence.Id(),int(Fence.AlongY),Fence.Builder);
                UE_LOG(LogTemp,Display,TEXT("TRADES %d %d %d %d %lld %lld %lld %lld %d%s"),Slot,TrailCommand,
                    State->Field.Wood,State->Field.Stone,State->Trade.Trees.Total,State->Trade.Rocks.Total,
                    Skills.Trees,Skills.Rocks,Skills.Pending.Num(),*Objects);
            }
            if (Op==TEXT("gather") && Words.Num()==3) ServerGather(Words[2]);
            if (Op==TEXT("skills"))
            {
                for (TActorIterator<ACamper> It(GetWorld());It;++It)
                {
                    FString Ranks;
                    for (const auto& Rank:It->Skills.Rows)
                        Ranks+=FString::Printf(TEXT(" %s=%lld,%.3f"),*Rank.Id,Rank.Level,Rank.XP);
                    UE_LOG(LogTemp,Display,TEXT("SKILLS %d %d %d %lld%s"),
                        Slot,TrailCommand,It->Slot,It->Skills.Total(),*Ranks);
                }
            }
            if (Op==TEXT("approach"))
            {
                bWalkToGate=true;
                PC->SetControlRotation(FRotator(-9,bInWood?180.:90.,0));
            }
            if (Op==TEXT("bad")) ServerTrail(!bInWood);
            if (Op==TEXT("far")) ServerTrail(bInWood);
            if (Op==TEXT("skip")) SkipOpening();
            if (Op==TEXT("replay")) ReplayOpening();
            if (Op==TEXT("save"))
                if (auto* Mode=GetWorld()->GetAuthGameMode<ACampMode>()) Mode->Save(TEXT("test"));
            if (Op==TEXT("walk") && Words.Num()==4)
            {
                ProofTime=FCString::Atof(*Words[2]);
                WorkYaw=FCString::Atof(*Words[3]);
                PC->SetControlRotation(FRotator(-9,WorkYaw,0));
            }
            if (Op==TEXT("look") && Words.Num()==4)
                PC->SetControlRotation(FRotator(FCString::Atof(*Words[2]),FCString::Atof(*Words[3]),0));
            if (Op==TEXT("shot"))
                FScreenshotRequest::RequestScreenshot(Dir/FString::Printf(TEXT("view-%d-%d.png"),Slot,TrailCommand),true,false);
            if (Op==TEXT("record"))
                UAudioMixerBlueprintLibrary::StartRecordingOutput(this,12.);
            if (Op==TEXT("listen"))
                UAudioMixerBlueprintLibrary::StopRecordingOutputToAnyPath(this,EAudioRecordingExportType::WavFile,
                    FString::Printf(TEXT("view-%d-%d"),Slot,TrailCommand),Dir);
            if (Op==TEXT("quit")) FPlatformMisc::RequestExit(false);
        }
    }
    uint32 Present=0,Forest=0;
    uint32 Down=0;
    for (TActorIterator<ACamper> It(GetWorld()); It; ++It)
    {
        const auto Bit=CampRules::Roster::Bit(It->Slot);
        Present|=Bit;
        if (It->bInWood) Forest|=Bit;
        if (It->Blade.Down()) Down|=Bit;
    }
    const FVector P=GetActorLocation();
    const auto& Players=State->Concert.Players;
    const bool Band=Players[0].Voice && Players[1].Voice && Players[0].Voice->IsPlaying() && Players[1].Voice->IsPlaying();
    UE_LOG(LogTemp,Display,TEXT("TRAIL_SAMPLE %d %d %u %u %d %d %d %.1f %.1f %.1f %d %d %d %d %d %d %.3f"),
        Slot,TrailCommand,Present,Forest,int(State->bWoodView),int(Crossing()),TrailCards,P.X,P.Y,P.Z,
        int(AtMarker()),int(InOpening()),int(Band),int(State->Opening.Run),int(GetCharacterMovement()->IsMovingOnGround()),
        State->Opening.Words.Num(),State->MusicTime());
    if (FParse::Param(FCommandLine::Get(),TEXT("BladePeers")) && State->Pack.Num()==BladeRules::PackSize)
    {
        const double Now=State->StageTime();
        const auto& A=State->Pack[0];
        const auto& B=State->Pack[1];
        for (TActorIterator<ACamper> It(GetWorld());It;++It)
        {
            if (It->Slot && FParse::Param(FCommandLine::Get(),TEXT("BladeFlow")))
            {
                UE_LOG(LogTemp,Display,TEXT("BLADE_OBSERVE %d %d %d %.5f %.1f"),
                    Slot,It->Slot,int(It->Blade.Action),It->Blade.Start,It->Blade.Energy);
                if (It->Blade.Action==BladeRules::Light4 || It->Blade.Action==BladeRules::Dodge)
                {
                    const FVector Q=It->GetActorLocation();
                    UE_LOG(LogTemp,Display,TEXT("BLADE_FOOT %d %d %d %.5f %.5f %.5f %.3f %.3f %.3f %.3f %.3f"),
                        Slot,It->Slot,int(It->Blade.Action),Now,It->Blade.Start,It->Blade.KickAt,
                        Q.X-TrailRules::Offset,Q.Y,It->GetActorRotation().Yaw,It->Blade.Facing,It->Blade.RollFrom);
                }
                if (It->Blade.Attacking() && It->Blade.LinkedFrom)
                    UE_LOG(LogTemp,Display,TEXT("BLADE_LINK %d %d %d %d %.5f"),
                        Slot,It->Slot,int(It->Blade.LinkedFrom),int(It->Blade.Action),It->Blade.Start);
            }
            auto* Sword=It->BladeMesh.Get();
            auto* Shield=It->ShieldMesh.Get();
            if (It->Slot && FParse::Param(FCommandLine::Get(),TEXT("BladePosture")) &&
                It->GetMesh()->IsVisible() && It->GetMesh()->GetSkeletalMeshAsset())
            {
                const int Parts=int(Sword && Sword->IsVisible())+int(Shield && Shield->IsVisible());
                const auto Tip=Sword?It->GetMesh()->GetComponentTransform().InverseTransformPosition(
                    Sword->GetComponentTransform().TransformPosition({0,0,81.45})):FVector::ZeroVector;
                UE_LOG(LogTemp,Display,TEXT("BLADE_CARRY %d %d %d %d %d %.1f %.1f %.1f"),
                    Slot,It->Slot,int(It->bInWood),It->RenderedAction,Parts,Tip.Z,
                    Shield?Shield->GetRelativeLocation().Z:0.,It->GetMesh()->GetMorphTarget(
                        SwordGrip::Shape(It->GetMesh()->GetSkeletalMeshAsset())));
            }
            if (!It->bInWood || !Sword || !Shield || !Sword->IsVisible() ||
                !It->GetMesh()->IsVisible() || !It->GetMesh()->GetSkeletalMeshAsset()) continue;
            if (Sword->GetAttachParent()!=It->GetMesh() || Shield->GetAttachParent()!=It->GetMesh())
                UE_LOG(LogTemp,Error,TEXT("CAMP_FAIL weapon parent owner=%d slot=%d"),Slot,It->Slot);
        }
        UE_LOG(LogTemp,Display,TEXT("BLADE_SAMPLE %d %d %.3f %u %d %.1f %d %d %d %d %.1f %.1f %.1f %d %d %d %d %.3f %.1f %.1f %d %d %d %d %.3f %.1f %.1f"),
            Slot,TrailCommand,Now,Down,int(Blade.Life),Blade.Energy,int(Blade.Action),int(Blade.Focus),int(Blade.Response),
            int(Blade.Helping),P.X-TrailRules::Offset,P.Y,GetActorRotation().Yaw,
            int(A.Life),int(A.Phase),int(A.Target),int(A.Spin),Now-A.At,A.Point.X-TrailRules::Offset,A.Point.Y,
            int(B.Life),int(B.Phase),int(B.Target),int(B.Spin),Now-B.At,B.Point.X-TrailRules::Offset,B.Point.Y);
    }
}

void ACamper::CameraProof(APlayerController& PC,bool Pressed)
{
    auto* View=GetWorld()->GetGameViewport();
    PC.InputKey(FInputKeyEventArgs(View?View->Viewport:nullptr,FInputDeviceId::CreateFromInternalId(0),
        EKeys::F7,Pressed?IE_Pressed:IE_Released,Pressed?1.f:0.f,false,FPlatformTime::Cycles64()));
}

void ACamper::BattleProof(const FString& Op)
{
    if (Op==TEXT("f7down") || Op==TEXT("f7up"))
        if (auto* PC=Cast<APlayerController>(GetController())) CameraProof(*PC,Op==TEXT("f7down"));
    if (Op==TEXT("parrygold")) ProofReaction=1;
    if (Op==TEXT("dodgered")) ProofReaction=2;
    if (Op==TEXT("tap")) { AttackPress(); AttackRelease(); }
    if (Op==TEXT("cutguard")) { AttackPress(); AttackRelease(); RaiseShield(); LowerShield(); }
    if (Op==TEXT("cutroll")) { AttackPress(); AttackRelease(); BeginRun(); EndRun(); }
    if (Op==TEXT("press")) AttackPress();
    if (Op==TEXT("release")) AttackRelease();
    if (Op==TEXT("guard")) RaiseShield();
    if (Op==TEXT("lower")) LowerShield();
    if (Op==TEXT("roll")) { BeginRun(); EndRun(); }
    if (Op==TEXT("run")) BeginRun();
    if (Op==TEXT("slow")) EndRun();
    if (Op==TEXT("focus")) BeginWalk();
    if (Op==TEXT("next")) BladeInput(BladeRules::Next);
    if (Op==TEXT("stophelp")) ReleaseHelp();
    if (Op==TEXT("rise")) ReplayOpening();
    if (Op==TEXT("cancelrise")) ReleaseRise();
    if (Op==TEXT("invalid")) ServerBlade(BladeRules::Press,0);
    if (Op==TEXT("invalidend")) ServerBlade(BladeRules::Release,0);
}
#endif
