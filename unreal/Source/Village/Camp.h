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
#include "Camp.generated.h"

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
    FCampConcert Concert;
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
private:
    TSharedPtr<class SWidget> Panel;
    TSharedPtr<class SEditableTextBox> NameField;
    TSharedPtr<class STextBlock> StatusLine;
    void DrawWardrobe(const class ACamper& Local);
    void ShowPanel(bool bTitle);
    void HidePanel();
    FReply StartCamp(bool bHost);
    FReply OpenLocal(bool bHost,int32 Seat);
    FReply ReturnHome();
    FReply Resume();
    FReply Quit();
};

UCLASS()
class ACamper : public ACharacter
{
    GENERATED_BODY()
public:
    ACamper();
    virtual void SetupPlayerInputComponent(UInputComponent* Input) override;
    virtual void GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const override;
    virtual void BeginPlay() override;
    virtual void Tick(float DeltaSeconds) override;
    virtual void UnPossessed() override;
    void SetSlot(int32 InSlot, uint8 InitialLook);
    UPROPERTY(ReplicatedUsing=OnRep_Look) uint8 LookId = 0;
    UPROPERTY(ReplicatedUsing=OnRep_Slot) int32 Slot = 0;
    const FCampSession& GetSession() const { return Session; }
private:
    FCampSession Session;
    void TrackPeers();
    UPROPERTY() TObjectPtr<UStaticMeshComponent> Body;
    UPROPERTY() TObjectPtr<USkeletalMeshComponent> Legwear;
    uint32 AvailablePairs=0;
    UFUNCTION() void OnRep_Slot();
    UFUNCTION(Server, Reliable) void ServerRun(bool bRun);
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
    bool bSentWardrobeTest=false;
#endif
    void BeginRun();
    void EndRun(); void Forward(float Value);
    void Right(float Value);
    friend class ACampHUD;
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
    virtual FString InitNewPlayer(APlayerController* PC, const FUniqueNetIdRepl& Id,
        const FString& Options, const FString& Portal) override;
    virtual void RestartPlayer(AController* Player) override;
    virtual void Logout(AController* Player) override;
    virtual void StartPlay() override;
    virtual void EndPlay(const EEndPlayReason::Type Reason) override;
    void Save(const FString& Reason);
    void RecordLook(ACamper* Pawn);
private:
    TMap<AController*, int32> Slots;
    TSharedPtr<FJsonObject> Root;
    TSharedPtr<FJsonObject> Players;
    FString Dir;
    FTimerHandle SaveTimer;
    void AutoSave();
    void Capture(AController* PC, int32 Slot);
    void Event(const FString& Verb, int32 Slot=0, const FString& Reason=TEXT(""));
    bool Load(const FString& Path);
    TUniquePtr<FArchive> WorldLock;
    bool bReady = false;
    bool bNewerSave = false;
    bool bPrimaryValid = false;
};
