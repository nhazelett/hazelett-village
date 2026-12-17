#pragma once
#include "CoreMinimal.h"
#include "CampSession.h"
#include "Gather.h"
#include "Timber.h"
#include "GameFramework/Character.h"
#include "GameFramework/GameModeBase.h"
#include "GameFramework/GameStateBase.h"
#include "GameFramework/HUD.h"
#include "Dom/JsonObject.h"
#include "Engine/GameInstance.h"
#include "Camp.generated.h"

UCLASS()
class UCampInstance : public UGameInstance
{
    GENERATED_BODY()
public:
    virtual void Init() override;
    virtual void Shutdown() override;
    FString Nickname, Message;
    TSharedPtr<class FCampFamily> Family;
    bool bJoining=false;
    bool bProofStarted=false;
};

UCLASS()
class ACampState : public AGameStateBase
{
    GENERATED_BODY()
public:
    virtual void BeginPlay() override;
    virtual void Tick(float DeltaSeconds) override;
    virtual void GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const override;
    ACampState();
    UPROPERTY(ReplicatedUsing=Refresh) FClearing Field;
    UFUNCTION() void Refresh();
    UPROPERTY(Replicated) FTimberKit Kit;
    UPROPERTY(Replicated) TArray<FVillageSign> Signs;
    UPROPERTY(Replicated) bool CarvingKit=false;
    FString Inscription(int32 Piece) const;
    UPROPERTY(ReplicatedUsing=RefreshCabins) TArray<uint64> Buildings;
    UFUNCTION() void RefreshCabins();
    TArray<Timber::FPart> Parts;
    int32 HitPiece(const FHitResult& Hit) const;
    void Publish(const Timber::FBook& Book);
    UFUNCTION(NetMulticast,Reliable) void Impact(int32 Index,int32 PlayerSlot,FVector Origin,bool bFinish);
private:
    TSharedPtr<struct FClearingView> View;
    TSharedPtr<struct FCabinArt> Cabins;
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
    void OpenCarving(int32 Target);
    FReply FinishCarving(bool bRemove);
    int32 SignTarget=0;
    FString PreviousSign;
    void DrawBuilder(const ACampState& State,const class ACamper& Local);
    void DrawGather(const ACampState& State,const class ACamper& Local);
private:
    friend class ACamper;
    TSharedPtr<class SWidget> Panel;
    TSharedPtr<class SEditableTextBox> NameField;
    TSharedPtr<class STextBlock> StatusLine;
    TSharedPtr<class SVerticalBox> FriendsList;
    int32 FamilyRevision=0;
    FTimerHandle MenuTimer;
    void RefreshFriends();
    FReply Online(int32 Action, uint64 Id);
    void ShowPanel(bool bTitle);
    void HidePanel();
    FReply StartCamp(bool bHost);
    FReply ReturnHome();
    FReply Resume();
    FReply Quit();
};

UCLASS()
class ACamper : public ACharacter
{
    GENERATED_BODY()
public:
    ACamper(const FObjectInitializer& ObjectInitializer);
    virtual void SetupPlayerInputComponent(UInputComponent* Input) override;
    virtual void GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const override;
    virtual void BeginPlay() override;
    virtual void Tick(float DeltaSeconds) override;
    virtual void UnPossessed() override;
    void SetSlot(int32 InSlot);
    UPROPERTY(ReplicatedUsing=OnRep_Slot) int32 Slot = 0;
    const FCampSession& GetSession() const { return Session; }
private:
    Timber::FCursor Builder;
    void BuildTick(float Dt);
    void BuildMenu();
    void BuildSelect(int32 Kind);
    void BuildClose();
    void BuildClick();
    void UseNearby();
    void SubmitPiece();
    UFUNCTION(Server,Reliable) void ServerBuild(int32 Action,int32 Kind,int32 Turn,FVector Aim,int32 Target,uint64 Expected);
    UFUNCTION(Server,Reliable) void ServerCarve(int32 Target,const FString& Name,const FString& Previous);
    UFUNCTION(Client,Reliable) void BuildReply(const FString& Message);
    FCampSession Session;
    void TrackPeers();
    void GatherPress();
    void GatherTick(float Dt);
    UFUNCTION(Server,Reliable) void ServerGather(const FString& Id);
    FString Locked;
    double NextRequest=0;
#if !UE_BUILD_SHIPPING
    void GatherProof(float Dt);
    void BuildProof(float Dt);
    float ProofTime=0;
    int32 ProofStep=0;
    int32 FilmFrame=0;
#endif
    UPROPERTY() TObjectPtr<UStaticMeshComponent> Body;
    UFUNCTION() void OnRep_Slot();
    void PreviewOutfit(int32 Number);
    void BeginRun();
    void EndRun(); void Forward(float Value);
    void Right(float Value);
    friend class ACampHUD;
    friend class ACampMode;
};
UCLASS()
class ACampMode : public AGameModeBase
{
    GENERATED_BODY()
public:
    ACampMode();
    bool bTitle=false;
    virtual void InitGame(const FString& Map, const FString& Options, FString& Error) override;
    virtual FString InitNewPlayer(APlayerController* PC, const FUniqueNetIdRepl& Id,
        const FString& Options, const FString& Portal) override;
    virtual void RestartPlayer(AController* Player) override;
    virtual void Logout(AController* Player) override;
    virtual void StartPlay() override;
    virtual void EndPlay(const EEndPlayReason::Type Reason) override;
    void Save(const FString& Reason);
    void Carve(ACamper* Player,int32 Target,const FString& Name,const FString& Previous);
    void Construct(ACamper* Player,int32 Action,int32 Kind,int32 Turn,FVector Aim,int32 Target,uint64 Expected);
    void Gather(ACamper* Player,const FString& Id);
private:
    Timber::FBook Book;
    TMap<FString,TPair<int32,double>> Pickups;
    void SecureSpawn(AController* PC);
    FGatherStore Store;
    TMap<FString,double> ReadyAt;
    FTimerHandle RegrowTimer;
    void Grow();
    void Change(int32 Index,ACamper* Player);
    double Clock() const;
    TMap<AController*, int32> Slots;
    TMap<int32,FString> Accounts;
    FString Key(int32 Slot) const;
    TSharedPtr<FJsonObject> Root;
    TSharedPtr<FJsonObject> Players;
    FString Dir;
    FTimerHandle SaveTimer;
    void AutoSave();
    void Capture(AController* PC, int32 Slot);
    void Event(const FString& Verb, int32 Slot=0, const FString& Reason=TEXT(""),const FGatherSite* Site=nullptr,TSharedPtr<FJsonObject> Payload=nullptr);
    bool Load(const FString& Path);
    TUniquePtr<FArchive> WorldLock;
    bool bReady = false;
    bool bNewerSave = false;
    bool bPrimaryValid = false;
};
