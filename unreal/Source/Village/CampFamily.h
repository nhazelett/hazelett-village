#pragma once
#include "CoreMinimal.h"

class UCampInstance;

class FCampFamily
{
public:
    explicit FCampFamily(UCampInstance* InGame);
    ~FCampFamily();
    bool Available() const;
    bool Busy() const;
    bool Hosting() const;
    void Title();
    void Playing();
    static bool Compatible(const FString& Version);
    void Leave();
    void Host();
    void Find();
    void Join(uint64 LobbyId);
    bool CanRejoin() const;
    void Rejoin();
    void Invite();
    bool Authorize(const FString& Peer) const;
    FString Persona(const FString& Peer) const;
    struct FChoice { uint64 Lobby; FString Name; };
    TArray<FChoice> Choices;
    FString Status;
    int32 Revision=0;
private:
    struct FState;
    TUniquePtr<FState> State;
};
