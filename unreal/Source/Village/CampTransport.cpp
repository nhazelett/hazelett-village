#include "CampTransport.h"
#include "Engine/Engine.h"
#include "Engine/NetDriver.h"
#include "Engine/NetConnection.h"
#include "Engine/World.h"
#include "GameFramework/PlayerController.h"
#include "OnlineSubsystem.h"
#include "Interfaces/OnlineIdentityInterface.h"

namespace
{
const FName SteamClass(TEXT("/Script/SteamSockets.SteamSocketsNetDriver"));
const FName IpClass(TEXT("/Script/OnlineSubsystemUtils.IpNetDriver"));
}

bool CampTransport::SteamReady()
{
    if (FParse::Param(FCommandLine::Get(),TEXT("NoSteam"))) return false;
    IOnlineSubsystem* OSS=IOnlineSubsystem::Get();
    if (!OSS || OSS->GetSubsystemName()!=FName(TEXT("STEAM"))) return false;
    auto Id=OSS->GetIdentityInterface();
    if (!Id || Id->GetLoginStatus(0)!=ELoginStatus::LoggedIn) return false;
    UClass* Driver=LoadClass<UNetDriver>(nullptr,*SteamClass.ToString());
    return Driver && Driver->GetDefaultObject<UNetDriver>()->IsAvailable();
}

bool CampTransport::Select(bool bSteam)
{
    if (!GEngine || (bSteam && !SteamReady())) return false;
    for (auto& Entry:GEngine->NetDriverDefinitions)
    {
        if (Entry.DefName!=NAME_GameNetDriver) continue;
        Entry.DriverClassName=bSteam?SteamClass:IpClass;
        // Never silently downgrade a Steam lobby to an IP listener.
        Entry.DriverClassNameFallback=Entry.DriverClassName;
        return true;
    }
    return false;
}

bool CampTransport::IsSteamWorld(UWorld* World)
{
    UNetDriver* Driver=World?World->GetNetDriver():nullptr;
    return Driver && Driver->GetClass()->GetPathName()==SteamClass.ToString();
}

FString CampTransport::Peer(APlayerController* Controller)
{
    if (!Controller || !IsSteamWorld(Controller->GetWorld())) return {};
    if (Controller->IsLocalController())
    {
        if (!SteamReady()) return {};
        auto Id=IOnlineSubsystem::Get()->GetIdentityInterface()->GetUniquePlayerId(0);
        return Id.IsValid()?Id->ToString():FString();
    }
    // SteamSockets obtains this identity from its authenticated P2P connection.
    UNetConnection* Connection=Controller->GetNetConnection();
    return Connection?Connection->LowLevelGetRemoteAddress(false):FString();
}
