#pragma once
#include "CoreMinimal.h"
#include "CampSession.h"
#include "GameFramework/Character.h"
#include "GameFramework/GameModeBase.h"
#include "GameFramework/GameStateBase.h"
#include "GameFramework/HUD.h"
#include "Dom/JsonObject.h"
#include "Camp.generated.h"

UCLASS()
class ACampState : public AGameStateBase
{
    GENERATED_BODY()
public:
    virtual void BeginPlay() override;
};

UCLASS()
class ACampHUD : public AHUD
{
    GENERATED_BODY()
public:
    virtual void DrawHUD() override;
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
    void SetSlot(int32 InSlot);
    UPROPERTY(ReplicatedUsing=OnRep_Slot) int32 Slot = 0;
    const FCampSession& GetSession() const { return Session; }
private:
    FCampSession Session;
    void TrackPeers();
    UPROPERTY() TObjectPtr<UStaticMeshComponent> Body;
    UFUNCTION() void OnRep_Slot();
    UFUNCTION(Server, Reliable) void ServerRun(bool bRun);
    void PreviewOutfit(int32 Number);
    void BeginRun();
    void EndRun(); void Forward(float Value);
    void Right(float Value);
    void Leave();
};
UCLASS()
class ACampMode : public AGameModeBase
{
    GENERATED_BODY()
public:
    ACampMode();
    virtual void InitGame(const FString& Map, const FString& Options, FString& Error) override;
    virtual FString InitNewPlayer(APlayerController* PC, const FUniqueNetIdRepl& Id,
        const FString& Options, const FString& Portal) override;
    virtual void RestartPlayer(AController* Player) override;
    virtual void Logout(AController* Player) override;
    virtual void StartPlay() override;
    virtual void EndPlay(const EEndPlayReason::Type Reason) override;
    void Save(const FString& Reason);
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
    bool bReady = false;
    bool bNewerSave = false;
    bool bPrimaryValid = false;
};
