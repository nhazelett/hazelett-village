#pragma once
#include "CoreMinimal.h"
#include "CampSession.h"
#include "GameFramework/Character.h"
#include "GameFramework/GameModeBase.h"
#include "GameFramework/GameStateBase.h"
#include "GameFramework/HUD.h"
#include "Dom/JsonObject.h"
#include "Engine/GameInstance.h"
#include "CampWardrobe.h"
#include "CampConcert.h"
#include "Gather.h"
#include "CampDog.h"
#include "CampOpening.h"
#include "Thorns.h"
#include "DeepRun.h"
#include "VillageSkills.h"
#include "Story.h"
#include "Building.h"
#include "Camp.generated.h"

enum class EVisibilityBasedAnimTickOption : uint8;
namespace CampProfiles { struct FVisit; }

UCLASS()
class UCampInstance : public UGameInstance
{
    GENERATED_BODY()
public:
    virtual void Init() override;
    virtual void Shutdown() override;
    FString Nickname, Message;
    bool bJoining=false;
    bool bProofStarted=false;
    bool bUsedLocalSeat=false;
};

UCLASS()
class ACampState : public AGameStateBase
{
    GENERATED_BODY()
public:
    ACampState();
    virtual void BeginPlay() override;
    virtual void Tick(float Dt) override;
    virtual void GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& Out) const override;
    virtual void OnRep_ReplicatedWorldTimeSecondsDouble() override;
    double StageTime() const;
    double MusicTime() const;
    double PerformanceDelta=0.;
    bool bHasTime=false;
    UPROPERTY(Replicated) double DuetEpoch=0;
    UPROPERTY(Replicated) double ValleyEpoch=0;
    double ValleySeconds() const {return FMath::Max(0.,StageTime()-ValleyEpoch);}
    FCampConcert Concert;
    UPROPERTY(Replicated) FCampOpening Opening;
    TSharedPtr<FCampChapter> Chapter;
    bool bTriedChapter=false;
    int32 SkippedMissingRun=0;
    void SetNight(float Amount);
    bool ShowOpening(float Dt);
    UPROPERTY(Replicated) FCampDog Dog;
    TSharedPtr<FCampDogView> Baxter;
    FClearing Field;
    UPROPERTY(ReplicatedUsing=RefreshFences) FTradeLedger Trade;
    FFenceView FenceView;
    UPROPERTY(Replicated) FFamilyStory Story;
    FStoryScene StoryScene;
    // The solid floor and steps of the village pavilion.
    TArray<class UStaticMeshComponent*> StageFloor;
    UFUNCTION() void RefreshFences();
    // Everything players have built, in Building.h.
    UPROPERTY(ReplicatedUsing=RefreshBuilt) TArray<FBuiltPiece> Built;
    std::vector<Build::Piece> Works;
    TSharedPtr<FWorksView> WorksView;
    UFUNCTION() void RefreshBuilt();
    void Publish(const FBuildBook& Book);
    UPROPERTY(ReplicatedUsing=ReceiveHarvest) FHarvestState Harvest;
    UFUNCTION() void ReceiveHarvest();
    bool bNeedLayout=false;
    UFUNCTION() void Refresh();
    UFUNCTION(NetMulticast,Reliable) void Impact(int32 Index,int32 PlayerSlot,FVector Origin,bool bFinish);
    void TickClearing(float Dt);
    TArray<UStaticMeshComponent*> Lanterns;
    void Plant();
    void OpenValley();
    TSharedPtr<struct FValleyScene> Valley;
    TArray<UStaticMeshComponent*> TutorialBorder;
    UStaticMeshComponent* GlenSurface=nullptr;
    void Weather(float Dt);
    TSharedPtr<struct FClearingView> Clearing;
    TSharedPtr<struct FCampLandscape> Landscape;
    void PlantTrail();
    void UpdateTrail(float Dt);
    // This listener's band volume: down while the walking song plays at home.
    float BandLevel=1.f;
    void ForestLight(bool Wood);
    bool bWoodView=false;
    TSharedPtr<struct FWhisperView> Trail;
    TSharedPtr<struct FDayMusic> DayTunes;
    TSharedPtr<struct FTitleMusic> TitleTunes;
    UPROPERTY(Replicated) TArray<FThorn> Pack;
    FThornScene Thorns;
    UPROPERTY(Replicated) FDeepRun Deep;
    TSharedPtr<struct FDeepView> DeepScene;
    void UpdateDeep(float Dt);
    bool bDeepView=false;
    bool DeepOpen() const;
    TSharedPtr<struct FThornView> Glade;
    TSharedPtr<struct FBladeSparks> Sparks;
    void Burst(FVector At,uint8 Kind,int32 Slot,int32 Style);
    void UpdateSparks(double Now);
    void GroundWake(FVector At,FVector Push,double Now,bool Slam);
    void ShowThorns(float Dt);
    UFUNCTION(NetMulticast,Reliable) void Spell(uint8 School,int32 Slot,FVector From,FVector To);
    FVector ThornLabel(int32 Index) const;
    UFUNCTION(NetMulticast,Reliable) void Clash(FVector Point,uint8 Kind,int32 Slot,int32 Damage);
};

UCLASS()
class ACampHUD : public AHUD
{
    GENERATED_BODY()
public:
    virtual void DrawHUD() override;
    virtual void BeginPlay() override;
    virtual void EndPlay(const EEndPlayReason::Type Reason) override;
    void TogglePause();
#if !UE_BUILD_SHIPPING
    void ReportProof(const FString& Op);
#endif
private:
    TSharedPtr<class FPlaytestNotes> PlaytestNotes;
    void StartNotes();
    void StopNotes();
    TSharedPtr<class SWidget> Panel;
    TSharedPtr<class SEditableTextBox> NameField;
    TSharedPtr<class STextBlock> StatusLine;
    TArray<FString> SavedPlayers;
    bool CanVisit=false;
    void ProfileChanged(const FText& Name);
    FReply NextPlayer();
    FReply StartSolo();
    float QuestFoot=0, QuestWide=363;
    void DrawMessages(const class ACamper& Camper,float Top,float Limit);
    void DrawOpening(double Seconds);
    void DrawKitchen(const ACampState& State,const class ACamper& Camper);
    void DrawFarm(const ACampState& State,const class ACamper& Camper);
    void DrawHunt(const ACampState& State,const class ACamper& Camper);
    void DrawBestiary(const ACampState& State,const class ACamper& Camper);
    void DrawSkills(const class ACamper& Camper);
    void DrawTrades(const class ACamper& Camper);
    void DrawVillageMap(const ACampState& State,const class ACamper& Camper);
    UPROPERTY(Transient) TObjectPtr<class UTexture2D> ValleyMap;
    void DrawValleyMap(const ACampState& State,const class ACamper& Camper);
    void DrawStory(const ACampState& State,const class ACamper& Camper);
    bool DrawLesson(const ACampState& State,const class ACamper& Camper);
    void DrawFilm(const struct FLessonView& View,double Age);
    void DrawQuest(const FString& Head,const FString& Title,const FString& Why,const FString& Info,
        const FString& Hint,const FString& Toward,const FString& Teaching,float Ratio,float Top);
    void DrawFence(const class ACamper& Camper);
    void DrawBuilder(const ACampState& State,const class ACamper& Camper);
    void DrawBuildMenu(const ACampState& State,const class ACamper& Camper);
    void BuildPicture(int32 Tile,float X,float Y,float Size,float Shade=1.f);
    UPROPERTY(Transient) TObjectPtr<class UTexture2D> BuildSheet;
    void DrawTrail(const class ACamper& Local,int32 Together,int32 Count);
    void DrawCrossing(const class ACamper& Local);
    void DrawRise(const ACampState& State,const class ACamper& Local,const FThorn& Foe);
    void DrawDeep(const ACampState& State,const class ACamper& Local);
    void DrawPickups(const class ACamper& Local);
    void DrawProjects(const ACampState& State,const class ACamper& Local);
    void DrawCombat(const ACampState& State,const class ACamper& Local);
    void DrawGather(const ACampState& State,const class ACamper& Local);
    void DrawWardrobe(const class ACamper& Local);
    void ShowPanel(bool bTitle);
    void HidePanel();
    FReply StartCamp(bool bHost);
    FReply OpenLocal(bool bHost,bool Solo);
    FReply ReturnHome();
    FReply Resume();
    FReply StoryControl(bool Replay);
    FReply Quit();
};

UCLASS()
class ACamper : public ACharacter
{
    GENERATED_BODY()
public:
    ACamper(const FObjectInitializer& Initializer);
    bool Paddling() const;
    virtual void CalcCamera(float DeltaSeconds,FMinimalViewInfo& Out) override;
    double StoryCut=-1;
    bool bStoryShot=false;
    FString ShotCaption;
    TArray<TWeakObjectPtr<AActor>> ShotHidden;
    virtual void SetupPlayerInputComponent(UInputComponent* Input) override;
    virtual void GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const override;
    virtual void BeginPlay() override;
    virtual void Tick(float DeltaSeconds) override;
    virtual void UnPossessed() override;
    virtual void OnJumped_Implementation() override;
    UFUNCTION(NetMulticast,Reliable) void Swing(FVector Target,bool Tree,float Scale,float Height,double Start);
    UFUNCTION(NetMulticast,Reliable) void Pour(FVector Target,double Start);
    bool CanSpout(FVector& Point) const;
    bool bWatering=false;
    FVector PourTarget=FVector::ZeroVector;
    void AnimateTool(float Dt);
    void LendHands(float Dt);
    bool WorkshopCamera(FMinimalViewInfo& Out);
    TSharedPtr<FCampTake> HelpPose;
    TSharedPtr<struct FWorkshopHands> Workshop;
    FString HelpClip;
    float HelpBlend=0;
    double HelpFrame=0;
    FTransform HelpStand=FTransform::Identity;
    FVector HelpEye=FVector::ZeroVector, HelpFocus=FVector::ZeroVector;
    void ToolFrame(const FCampTake& Pose,FTransform Handle,float Weight);
    double StrokeAt=-100;
    float StrokeAlpha=0;
    double StrokeTime=0, StrokeOffset=0;
    int32 StrokeBank=INDEX_NONE;
    bool bWhistle=false;
    double StrokeBegan=-100;
    bool bGripClosed=false;
    float ApproachTime=0;
    float WorkYaw=0;
    bool bAxe=false;
    TSharedPtr<FCampTake> WorkPose;
    TSharedPtr<FCampTake> ToolPoses[12];
    TSharedPtr<FCampTake> Greetings[4];
    void VisitBaxter(float Dt);
    double AcceptedPet=-1;
    bool bRubbing=false;
    void SetSlot(int32 InSlot, uint8 InitialLook);
    UPROPERTY(ReplicatedUsing=OnRep_Look) uint8 LookId = 0;
    UPROPERTY(ReplicatedUsing=OnRep_Slot) int32 Slot = 0;
    UPROPERTY(Replicated) bool bInWood=false;
    UPROPERTY(Replicated) FBladeState Blade;
    UPROPERTY(Replicated) FVillageSkills Skills;
    TMap<FString,FRecentWork> RecentWork;
    UFUNCTION(NetMulticast,Reliable) void LevelUp(const FString& Skill,int64 Level,const FString& Name);
    bool bJournal=false;
    void Journal();
    static constexpr int32 GardenPage=-1000;
    static constexpr int32 RecipePage=-1001;
    int32 RecipeRow=0;
    int32 TradePage=0;
    FKitchenUse CookUse(const FFamilyStory& S,int32 Key=0) const;
    bool KitchenPress(int32 Key);
    void Recipes();
    UFUNCTION(Server,Reliable) void ServerCook(uint8 Action,int32 Option,const FString& Food);
    bool bFence=false;
    void TurnPage();
    void FencePress();
    FBuildHand Builder;
    bool Building() const { return Builder.On && bFence; }
    void BuildOpen();
    void BuildClose();
    void BuildMenu(bool Show);
    void BuildCamera(float Dt,FMinimalViewInfo& View);
    void BuildClear(class APlayerController& PC,const FMinimalViewInfo& View);
    void BuildPick(int32 Kind,int32 Pattern);
    void BuildCycle(int32 Way);
    void BuildClick();
    void BuildTick(float Dt);
    void BuildGhost();
    // The door or gate within arm's reach.
    int32 NearDoor() const;
    UFUNCTION(Server,Reliable) void ServerBuild(uint8 Action,const FBuiltPiece& Request);
    UFUNCTION(Client,Reliable) void ClientBuild(const FString& Line,bool Done);
#if !UE_BUILD_SHIPPING
    void BuildOp(const TArray<FString>& Words);
    void BuildPilot(float Dt);
    TSharedPtr<struct FBuildPilot> Mason;
#endif
    void VisitTeacher();
    TWeakObjectPtr<class UStaticMeshComponent> Bundle;
    void ShowBundle();
    int32 BedSide=0, MovingBed=0, Selection=0;
    FString SelectionKey;
    FFarmUse GardenUse(const FFamilyStory& S,bool Lesson) const;
    bool GardenPress(bool Lesson);
    void GardenSize();
    void GardenChoice();
    void GardenMove();
    void GardenPack();
    UFUNCTION(Server,Reliable) void ServerFarm(uint8 Action,int32 Id,int32 Option);
    void StoryInput(int32 Choice=0,bool Press=true);
    void StoryDown() { StoryInput(); }
    void StoryUp() { StoryInput(0,false); }
    void PickOne() { StoryInput(1); }
    void PickTwo() { StoryInput(2); }
    void PickThree() { StoryInput(3); }
    void PickFour() { StoryInput(4); }
    UFUNCTION(Server,Reliable) void ServerStory(const FString& Step,int32 Choice,bool Press);
    UFUNCTION(Server,Reliable) void ServerLesson(const FString& Step,int32 Cursor,bool End,bool Skip);
    bool LessonInput(bool Skip=false,int32 Pick=0);
    UFUNCTION(Server,Reliable) void ServerScene(const FString& Step,int32 Cursor,bool Skip);
    bool SceneCamera(ACampState& State,const FLessonView& Page,FMinimalViewInfo& View);
    void HideForShot();
    TArray<FString> SceneCast;
    TMap<FString,float> SceneFacing;
    int32 SceneBeat=INDEX_NONE, FilmBeat=INDEX_NONE;
    // Which side of the speaker this line's close-up is taken from.
    FVector2D SceneAim=FVector2D::ZeroVector;
    FVector SceneHead=FVector::ZeroVector;
    double SceneAt=0, SceneClock=0, FilmAt=0;
    int32 CardIndex=0, DesignIndex=0;
    // A lasting choice waits here for its second yes.
    int32 SureOf=0;
    FStoryTask Chat;
    FLessonView LessonWindow(const FFamilyStory& S) const;
    // While Ezgi climbs down, the camera watches her feet and the card waits.
    bool Alighting(const ACampState& State,const FLessonView& Page) const;
    bool bAlighting=false;
    UFUNCTION(Client,Reliable) void ClientTeacher(const FString& Speaker,const FString& Words);
    FVector2D LessonCursor=FVector2D(-1,-1);
    bool LessonKey(FKey Key,bool Repeat=false);
    void LessonTick();
    bool LessonCamera(ACampState& State,float Dt,FMinimalViewInfo& View);
    bool InLesson=false;
    float TalkBlend=0;
    FVector TalkEye=FVector::ZeroVector, TalkTarget=FVector::ZeroVector;
    FString LastSpeech,LastVoice;
    double SaidAt=0;
    UFUNCTION(Server,Reliable) void ServerVisitTeacher();
    UFUNCTION(Server,Reliable) void ServerSavedNote();
    UFUNCTION(Server,Reliable) void ServerFence(const FCampFence& Request,bool Take);
    UFUNCTION(Client,Reliable) void ClientNote(const FString& Line);
    FBladeClock BladeClock;
    bool UsingPost() const;
    FTransform BowGrip=FTransform::Identity;
    FVector StringGrip=FVector::ZeroVector;
    bool WithBlade() const;
    bool HasBowOut() const;
    void BattleTick(ACampMode& Host,ACampState& State,double Now,float Dt);
    void LeaveFight();
    // The Old Stump's entrance, in StumpRise.cpp.
    const FThorn* Rising() const;
    void RiseTick();
    bool RiseCamera(const ACampState& State,FMinimalViewInfo& View);
    UFUNCTION(Server,Reliable) void ServerRiseSkip();
    bool bRiseHold=false;
    void WeaponFrame(const FBladePose& Pose);
    void BladeImpact(uint8 Effect,uint8 Move,double Now);
    double WarningLeft(const FThorn& Thorn,double Now) const;
    double CatchAt=-10,ContactAt=-10;
    uint8 CatchKind=0,ContactMove=0;
#if !UE_BUILD_SHIPPING
    int32 RenderedAction=0;
    double RenderedTime=0,RenderedStart=-10;
#endif
    void Fell(ACampMode& Host,double Now);
    void FreshBlade();
    void CastPress();
    UFUNCTION(Server,Reliable) void ServerCast(float Yaw);
    double CastAt=-10;
    void Recover(ACampMode& Host,ACamper* Helper);
    bool Spend(double Now,float Cost);
    ACamper* FindFriend(int32 Seat=0) const;
    bool AtMarker() const;
    // What E does in the deep wood. The host checks the same answer.
    uint8 DeepUse(int32* Which=nullptr) const;
    bool InDeep() const { return bInWood && FThorn::InDeep(GetActorLocation()); }
    bool DeepGround(FVector Point) const;
    static FVector DeepLanding(uint8 To,int32 Seed,int32 N);
    UFUNCTION(Server,Reliable) void ServerDeep(uint8 Use,int32 Level);
    // The level this player has set the marker to. Zero follows the hardest
    // one that is open. The host decides what is open.
    int32 DeepPick=0;
    int32 DeepLevel() const;
    bool DeepChoose(int32 Way);
    bool AtProjects() const;
    UFUNCTION(Server,Reliable) void ServerProject(int32 Index);
    // Goods picked up a moment ago, for the list on the right of the screen.
    struct FPickup { FString Name; int32 Count=0,Total=0; double At=0; uint8 Kind=0; };
    TArray<FPickup> Pickups;
    UFUNCTION(Client,Reliable) void ClientPickup(const TArray<FString>& Names,const TArray<int32>& Counts,
        const TArray<int32>& Totals,uint8 Kind);
    void BeginCrossing(uint8 To);
    bool InOpening() const;
    bool Crossing() const { return bCrossing || TrailTime>=0.; }
    const FCampSession& GetSession() const { return Session; }
private:
    FCampSession Session;
    void TrackPeers();
    UPROPERTY() TObjectPtr<UStaticMeshComponent> Body;
    UPROPERTY() TObjectPtr<USkeletalMeshComponent> Legwear;
    void JumpPress();
    uint8 RequestedPace=0;
    void AdjustPace();
    void SkipOpening();
    void ReplayOpening();
    UFUNCTION(Server,Reliable) void ServerOpening(int32 Run,bool Replay);
#if !UE_BUILD_SHIPPING
    void OpeningProof(float Dt);
    int32 IntroStep=0;
    double IntroClock=0;
    bool SawCostume=false;
#endif
    void GatherPress();
    void Interact();
    UFUNCTION(Server,Reliable) void ServerTrail(bool FromWood);
    UFUNCTION(Client,Reliable) void ClientTrailStart(uint8 To);
    UFUNCTION(Client,Reliable) void ClientTrailEnd(bool Wood,FVector Spot,float Yaw);
    void CrossTrail();
    void TrailTick(float Dt);
    bool bCrossing=false, bBoundForWood=false, bArrived=false;
    uint8 Destination=0;
    float TrailTime=-1;
    FTimerHandle TrailTimer;
    void AttackPress();
    void AttackRelease();
    void RaiseShield();
    void LowerShield();
    void ReleaseHelp();
    void ReleaseRise();
    void CancelBladeInput();
    void ToggleBow();
    void DrawTrial();
    void NameSword();
    void EndNaming(const FString& Name,bool Keep);
    bool bAskedName=false;
    void SendHunt(uint8 Action,const FString& Name={});
    UFUNCTION(Server,Reliable) void ServerHunt(uint8 Action,FRotator Aim,const FString& Name);
    TSharedPtr<class SEditableTextBox> SwordField;
    TSharedPtr<class SWidget> SwordEditor;
    bool bTakingNote=false;
    friend class FPlaytestNotes;
    void BladeInput(uint8 Button);
    void AimAtTarget(float Dt);
    void EaseBladeCamera(float Dt,FMinimalViewInfo& View);
    FVector BladeOrbit=FVector::ZeroVector;
    float BladeFov=0;
    FRotator LockRate=FRotator::ZeroRotator;
    float MoveHeading() const;
    float BattleFraming=0,StumpFrame=0,FlightFrame=0;
    float StumpSide=1,StumpDuck=0;
    float BowFrame=0,StudyFrame=0;
    int32 CameraSeat=0;
    bool bSteadyBlade=false;
    double CameraChanged=-10;
    void AdvanceBlade(ACampState& State,ACampMode& Host,double Now,bool Held,bool Sprint);
    void Defend(ACampMode& Host,double Now,uint8 Button,float Heading,bool Tap);
    void FinishGuard(ACampMode& Host,double Now);
    void BattleStep(float Yaw,double Length,double Duration);
    static constexpr double RollTravelTime=.55;
    UPROPERTY() TObjectPtr<class UCurveFloat> RollStop;
    UPROPERTY() TObjectPtr<class UCurveFloat> RollThrough;
    UPROPERTY() TObjectPtr<class UCurveFloat> KickOff;
    TSharedPtr<struct FBladeWake> Wake;
    void UpdateWake(const FBladePose& Frame);
    void HideWake();
    void DressBlade();
    UFUNCTION(Server,Reliable) void ServerBlade(uint8 Button,float Yaw);
    double ShiftAt=-1;
    FName ActiveBladeGrip;
    TOptional<EVisibilityBasedAnimTickOption> PreviousPoseTick;
    bool bWasDown=false;
    UPROPERTY(Transient) TObjectPtr<UStaticMeshComponent> BladeMesh;
    UPROPERTY(Transient) TObjectPtr<UStaticMeshComponent> ShieldMesh;
#if !UE_BUILD_SHIPPING
    void TrailProof(float Dt);
    void BattleProof(const FString& Op);
    void CameraProof(APlayerController& PC,bool Pressed);
    void TrailReview(ACampState& State,APlayerController& PC,const FString& Directory);
    void SwordStudy(ACampState& State,APlayerController& PC,const FString& Directory,int32 Shot);
    TSharedPtr<struct FSwordStudy> Study;
    TSharedPtr<struct FTrailReview> ReviewTrail;
    uint8 ProofReaction=0;
    int32 TrailCommand=0;
    int32 TrailCards=0;
    float TrailSample=0;
    void DeepPilot(float Dt);
    TSharedPtr<struct FDeepPilot> Pilot;
    bool bWalkToGate=false;
#endif
    void GatherTick(float Dt);
    UFUNCTION(Server,Reliable) void ServerPet();
    UFUNCTION(Server,Reliable) void ServerRequestClearing();
    UFUNCTION(Client,Reliable) void ClientClearing(const FClearing& Map);
    bool bRequestedClearing=false;
    bool bServedClearing=false;
    UFUNCTION(Server,Reliable) void ServerGather(const FString& Id);
    FString Locked;
    double NextRequest=0;
    UPROPERTY(Transient) TObjectPtr<UStaticMeshComponent> Implement;
    void EquipTool(const TCHAR* Prop,bool Same);
#if !UE_BUILD_SHIPPING
    void DogProof(float Dt);
    void GatherProof(float Dt);
    float ProofTime=0;
    int32 ProofStep=0;
    int32 FilmFrame=0;
#endif
    uint32 AvailablePairs=0;
    UFUNCTION() void OnRep_Slot();
    UFUNCTION(Server, Reliable) void ServerPace(uint8 Pace);
    bool bWalking=false, bRunning=false;
    void ChoosePace();
    void BeginWalk();
    void EndWalk();
    UFUNCTION() void OnRep_Look();
    UFUNCTION(Server,Reliable) void ServerWear(uint8 Requested);
    void WardrobeInput(APlayerController* PC);
    void CommitWardrobe();
    void TickWardrobe();
    void ApplyOutfit(const struct FCampOutfit* Outfit);
    void RequestOutfit(uint8 Choice,bool bWarm);
    void WarmWardrobe();
    CampWardrobe::Selection WearQueue;
    uint8 LastInputLook=0;
    double InputExpires=0;
    double NextWarm=0;
    double PendingSince=0;
    uint8 Wearing=0;
    TSharedPtr<struct FCampOutfit> PendingOutfit;
    TArray<TSharedPtr<struct FCampOutfit>> OutfitCache;
    int32 FitView=0;
    UPROPERTY(Transient) TObjectPtr<class UPointLightComponent> FitLight;
    bool bFitLight=true;
    void FrameLight(class UCameraComponent* Camera);
    void InspectFit();
    void FrameFit();
#if !UE_BUILD_SHIPPING
    int32 ReviewFrame=-1;
    int32 RelayStep=0;
    uint8 RelayExpected=0;
    double RelayTime=0;
    double ReviewTime=0;
    int64 ReviewDraws=0, ReviewPrimitives=0;
    TArray<float> ReviewTimes;
    void ReviewBudget(int32 Step,int32 Count,const FString& Run);
    void ReviewLighting(int32 Set);
    void ExerciseWardrobe();
    void ReviewFit();
    FDelegateHandle TraceHandle;
    int32 MotionStep=-1;
    void TraceMotion();
    int32 GaitStage=0;
    float GaitHeld=0;
    void ReviewPace(ACamper* Runner,float Dt);
    bool bSentWardrobeTest=false;
#endif
    void BeginRun();
    void EndRun(); void Forward(float Value);
    void Right(float Value);
    friend class ACampHUD;
    friend class ACampState;
    friend class ACampMode;
};
UCLASS()
class ACampMode : public AGameModeBase
{
    GENERATED_BODY()
public:
    ACampMode();
    static bool TestWorld(FString& Id);
    bool bTitle=false;
    virtual void InitGame(const FString& Map, const FString& Options, FString& Error) override;
    virtual void PreLogin(const FString& Options,const FString& Address,const FUniqueNetIdRepl& Id,FString& Error) override;
    virtual FString InitNewPlayer(APlayerController* PC, const FUniqueNetIdRepl& Id,
        const FString& Options, const FString& Portal) override;
    virtual void RestartPlayer(AController* Player) override;
    virtual void Logout(AController* Player) override;
    virtual void StartPlay() override;
    virtual void EndPlay(const EEndPlayReason::Type Reason) override;
    void Save(const FString& Reason);
    void Gather(ACamper* Player,const FString& Id);
    void AwardSkill(ACamper& Worker,const FString& ActionId,int32 Tier=1);
    void RecordLook(ACamper* Pawn);
    void Pet(ACamper* Pawn);
    void Fence(ACamper& Player,const FCampFence& Request,bool Take);
    void Construct(ACamper& Player,uint8 Action,const Build::Piece& Request);
    void MentionUnlock(ACamper& Player);
    void StoryTick(ACampState& State,float Dt);
    void PostHit(ACamper& Player,double Now);
    bool StumpAwake() const;
    void StumpFelled(ACamper& Player);
    void CastSpell(ACamper& Player,float Yaw);
    void CookInput(ACamper& Player,uint8 Action,int32 Option,const FString& Food);
    void FarmInput(ACamper& Player,uint8 Action,int32 Id,int32 Option);
    void ProjectGive(ACamper& Player,int32 Index);
    void HuntInput(ACamper& Player,uint8 Action,FRotator Aim,const FString& Name);
    void StoryInput(ACamper& Player,const FString& Step,int32 Choice,bool Press);
    void SceneInput(ACamper& Player,const FString& Step,int32 Cursor,bool Skip);
    void LessonInput(ACamper& Player,const FString& Step,int32 Cursor,bool End,bool Skip);
    void StoryCredit(ACamper& Player,const FString& Kind,const FString& Item,int32 Amount=1);
    void RecordAction(ACamper* Pawn,const FString& Verb);
    void BattleEvent(const FString& Verb,ACamper* Player,const FString& Target,
        FVector At,int32 Amount=0,const FString& Detail=TEXT(""),const FString& Source=TEXT(""),bool Spin=false);
    void DeepAct(ACamper& Player,uint8 Use,int32 Which,int32 Level);
    void DeepFell(ACamper& Player,int32 Index);
    void DeepTick(ACampState& State);
    void OpeningAction(ACamper* Pawn,int32 Run,bool Replay);
    void AdvanceOpening(ACampState& State);
private:
    FTradeLedger Trade;
    FBuildBook Buildings;
    bool bBuildUnsaved=false;
    FTimerHandle BuildSaveTimer;
    void BuildSave();
    FFamilyStory Story;
    float StoryTime=0, StoryWork=0;
    TMap<int32,float> StudyTime;
    TMap<int32,double> StoryNext;
    void StartStory();
    TMap<int32,double> CookNext;
    void KitchenTick(float Dt);
    void SharePot();
    void EatDish(ACamper& Player,const FRecipeEntry& Dish);
    void LaterGift(ACamper& Player,const FStoryTask& Step,int32 Pick);
    void Sharpen(ACamper& Player);
    FString FairResult(ACamper& Player,const FString& Entry) const;
    TMap<int32,double> SpellNext;
    bool bDeepBusy=false;
    void DeepClose(ACampState& State,const TCHAR* Reason);
    void ProjectMorning(const ACampState& State);
    int32 LastDawn=-1;
    void DeepGain(ACamper& Player,ACampState& State,int32 Index);
    void CookEvent(const TCHAR* Verb,int32 Seat,const FString& Food,const FVector& Where,
        const FString& Detail={},int32 Amount=0);
    void FarmTick(ACampState& State);
    void FarmMorning();
    void FarmGrowth();
    void PersonalStep(int32 Seat,const TCHAR* Key);
    void Tend(ACamper& Player,FGardenBed& Bed,uint8 Action,int32 Option);
    void FarmEvent(const TCHAR* Verb,int32 Seat,const FVector& At,const FGardenBed* Bed=nullptr,
        const FString& Item={},int32 Count=0,bool Delivery=false);
    TMap<int32,double> GardenNext;
    void StorySync(const FString& Reason);
    void StoryEvent(const FString& Verb,int32 Seat,const FString& Target,
        const FStoryTask* Step=nullptr,int32 Units=0,int32 Pick=0);
    void StoryBegin(const FStoryTask& Step);
    void BuildForLesson(const FStoryTask& Step,int32 Score,int32 Need);
    void StoryAdvance(int32 Seat);
    void StoryAdd(ACamper& Player,const FStoryTask& Step,int32 Units,int32 Pick=0);
    void StorySeats();
    void LotsForDay(bool Morning);
    void RaiseLot(const FString& Id,int32 Stage,int32 Seat);
    void LotEvent(const FLotState& Lot,const TCHAR* Verb,int32 Seat=0,int32 Amount=0,const FString& What={});
    void Haul(ACamper& Player,const FStoryMark& Mark,const FStoryTask& Step);
    void StoryRelease(int32 Seat);
    void Mine(ACamper& Player,FGatherSite& Site);
    void SmithInput(ACamper& Player,int32 Choice);
    void SmithTick(ACamper& Player);
    // In Reforge.cpp.
    void ReforgeStart(ACamper& Player,int32 Choose);
    void ReforgeTick(ACamper& Player);
    bool HunterGift(ACamper& Player,const FStoryTask& Step);
    void HuntTick(ACampState& State,float Dt);
    void HuntEvent(const TCHAR* Verb,ACamper& Player,const FString& Target,const FVector& At,
        const FString& Detail={},int32 Amount=0);
    void HuntShot(ACamper& Player,FRotator Aim,double Now);
    void FinishTrial(ACamper& Player);
    void ResolvePost(ACamper& Player,ACampState& State,double Beat);
    void SmithEvent(const TCHAR* Verb,ACamper& Player);
    double SmithTime[8]={};
    void VillageTick(float Dt);
    void TakePost(ACamper& Player,const FStoryTask& Step,int32 Choice);
    void StoryMovie(bool Wake);
    float VisitElapsed=0;
    void TownEvent(const TCHAR* Verb,int32 Seat,const FVector& At);
    void ChangePhase(uint8 Phase);
    void CountHarvest(ACamper& Worker,bool Tree);
    void CreditSkill(ACamper& Worker,const FString& Id,double Amount);
    void StartOpening(ACampState& State);
    bool bAllowOpening=false;
    FGatherStore Store;
    TMap<int32,double> ReadyAt;
    FTimerHandle RegrowTimer;
    void Grow();
    void Change(int32 Index,ACamper* Player);
    double Clock() const;
    TMap<AController*, int32> Slots;
    TSharedPtr<FJsonObject> Root;
    TSharedPtr<FJsonObject> Players;
    FString Dir,HomeName;
    bool bHosting=false;
    TMap<int32,TSharedPtr<CampProfiles::FVisit>> Visits;
    void VisitEvent(int32 Seat,const FString& Direction,bool Joined=false);
    void SaveProfiles(const FString& Reason);
    FTimerHandle SaveTimer,RetryTimer;
    void AutoSave();
    void Capture(AController* PC, int32 Slot);
    void Event(const FString& Verb, int32 Slot=0, const FString& Reason=TEXT(""),const FGatherSite* Site=nullptr,TSharedPtr<FJsonObject> Payload=nullptr,const FString& Source=TEXT(""));
    bool Load(const FString& Path);
    TUniquePtr<FArchive> WorldLock;
    bool bReady = false;
    bool bNewerSave = false;
    bool bPrimaryValid = false;
};
