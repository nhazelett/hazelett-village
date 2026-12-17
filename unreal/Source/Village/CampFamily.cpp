#include "CampFamily.h"
#include "Camp.h"
#include "CampTransport.h"
#include "Containers/Ticker.h"
#include "GameFramework/PlayerController.h"
#include "Kismet/GameplayStatics.h"
#include "Engine/World.h"
THIRD_PARTY_INCLUDES_START
#pragma push_macro("ARRAY_COUNT")
#undef ARRAY_COUNT
#include <steam/steam_api.h>
#pragma pop_macro("ARRAY_COUNT")
THIRD_PARTY_INCLUDES_END

namespace
{
constexpr char FamilyTag[]="hazelett-village.family.campfire";
constexpr char BuildTag[]="ue59-gather-01";
constexpr int VirtualPort=17791;

bool FriendOfHost(CSteamID Person)
{
    return Person.IsValid() && Person.BIndividualAccount() &&
        SteamFriends()->GetFriendRelationship(Person)==k_EFriendRelationshipFriend;
}

bool Matches(CSteamID Lobby, CSteamID Owner, bool& WrongVersion)
{
    auto* MM=SteamMatchmaking();
    if (!Lobby.IsLobby() || !FriendOfHost(Owner) ||
        FCStringAnsi::Strcmp(MM->GetLobbyData(Lobby,"hv_family"),FamilyTag)!=0) return false;
    if (FCStringAnsi::Strcmp(MM->GetLobbyData(Lobby,"hv_build"),BuildTag)!=0)
    {
        WrongVersion=true;
        return false;
    }
    return FCStringAnsi::Strcmp(MM->GetLobbyData(Lobby,"hv_ready"),"yes")==0 &&
        FCStringAnsi::Strcmp(MM->GetLobbyData(Lobby,"hv_owner"),TCHAR_TO_UTF8(*LexToString(Owner.ConvertToUint64())))==0;
}
}

struct FCampFamily::FState
{
    enum class EPhase { Idle, Discover, CheckInvite, Create, Enter, Host, Guest };
    FCampFamily& UI;
    UCampInstance* Game;
    EPhase Phase=EPhase::Idle;
    CSteamID Lobby, Owner, LastLobby, LastOwner;
    bool bRetry=false;
    SteamAPICall_t Call=k_uAPICallInvalid;
    TMap<uint64,uint64> Candidates;
    double Deadline=0;
    bool bAtTitle=false;
    TAtomic<uint64> InviteId{0};
    CCallbackManual<FState,GameLobbyJoinRequested_t> Invitation;
    FTSTicker::FDelegateHandle TickHandle;

    FState(FCampFamily& InUI,UCampInstance* InGame):UI(InUI),Game(InGame) {}
    void OnInvite(GameLobbyJoinRequested_t* Request)
    {
        // Steam may dispatch this off the game thread.
        InviteId.Store(Request->m_steamIDLobby.ConvertToUint64());
    }
    void Report(const FString& Line)
    {
        UI.Status=Line;
        ++UI.Revision;
    }
    void Fail(const TCHAR* Line)
    {
        UI.Leave();
        Report(Line);
    }
    void Begin(EPhase Next, SteamAPICall_t Handle)
    {
        Phase=Next;
        Call=Handle;
        Deadline=FPlatformTime::Seconds()+20;
        if (Call==k_uAPICallInvalid) Fail(TEXT("Steam is unavailable. Try again."));
    }
    void CheckInvitation(uint64 Value)
    {
        CSteamID Requested(Value);
        if (!Requested.IsLobby() || !SteamMatchmaking()->RequestLobbyData(Requested))
        {
            Fail(TEXT("Camp unavailable. Try Find friends."));
            return;
        }
        Lobby=Requested;
        Phase=EPhase::CheckInvite;
        Deadline=FPlatformTime::Seconds()+7;
        Report(TEXT("Checking invitation..."));
    }
    void Connect()
    {
        bool WrongVersion=false;
        if ((bRetry && Owner!=LastOwner) || !Matches(Lobby,Owner,WrongVersion))
        {
            Fail(WrongVersion?TEXT("Update your game."):TEXT("This camp is unavailable."));
            return;
        }
        Report(TEXT("Joining camp..."));
        Begin(EPhase::Enter,SteamMatchmaking()->JoinLobby(Lobby));
    }
    void Discover()
    {
        bool WrongVersion=false;
        UI.Choices.Reset();
        for (auto& Pair:Candidates)
        {
            CSteamID Friend(Pair.Value);
            if (Matches(CSteamID(Pair.Key),Friend,WrongVersion))
                UI.Choices.Add({Pair.Key,FString(UTF8_TO_TCHAR(SteamFriends()->GetFriendPersonaName(Friend))).Left(24)});
        }
        Candidates.Reset();
        Phase=EPhase::Idle;
        Report(UI.Choices.Num()?TEXT("Choose a friend's camp."):
            (WrongVersion?TEXT("Update your game."):TEXT("No friends hosting yet. Try again later.")));
    }
    FString NameOption() const
    {
        return Game->Nickname.IsEmpty()?FString():TEXT("?Camper=")+Game->Nickname;
    }
    void Created()
    {
        LobbyCreated_t Data{};
        bool Failed=false;
        if (!SteamUtils()->GetAPICallResult(Call,&Data,sizeof(Data),Data.k_iCallback,&Failed) ||
            Failed || Data.m_eResult!=k_EResultOK)
        {
            Fail(TEXT("Steam could not create a camp."));
            return;
        }
        Lobby=CSteamID(Data.m_ulSteamIDLobby);
        Owner=SteamUser()->GetSteamID();
        auto* MM=SteamMatchmaking();
        if (!MM->SetLobbyData(Lobby,"hv_family",FamilyTag) ||
            !MM->SetLobbyData(Lobby,"hv_build",BuildTag) ||
            !MM->SetLobbyData(Lobby,"hv_owner",TCHAR_TO_UTF8(*LexToString(Owner.ConvertToUint64()))) ||
            !CampTransport::Select(true))
        {
            Fail(TEXT("Steam could not start hosting."));
            return;
        }
        Phase=EPhase::Host;
        bAtTitle=false;
        UGameplayStatics::OpenLevel(Game,TEXT("/Engine/Maps/Entry"),true,TEXT("listen?Family=1")+NameOption());
    }
    void Entered()
    {
        LobbyEnter_t Data{};
        bool Failed=false, WrongVersion=false;
        if (!SteamUtils()->GetAPICallResult(Call,&Data,sizeof(Data),Data.k_iCallback,&Failed) ||
            Failed || Data.m_EChatRoomEnterResponse!=k_EChatRoomEnterResponseSuccess ||
            Data.m_ulSteamIDLobby!=Lobby.ConvertToUint64() ||
            SteamMatchmaking()->GetLobbyOwner(Lobby)!=Owner || !Matches(Lobby,Owner,WrongVersion) ||
            !CampTransport::Select(true))
        {
            Fail(WrongVersion?TEXT("Update your game."):TEXT("Camp closed, full or unavailable."));
            return;
        }
        auto* PC=Game->GetFirstLocalPlayerController();
        if (!PC) { Fail(TEXT("Could not find a player.")); return; }
        LastLobby=Lobby;
        LastOwner=Owner;
        Phase=EPhase::Guest;
        bAtTitle=false;
        Game->bJoining=true;
        PC->ClientTravel(FString::Printf(TEXT("steam.%llu:%d?Family=1?CampBuild=%s"),
            Owner.ConvertToUint64(),VirtualPort,UTF8_TO_TCHAR(BuildTag))+NameOption(),TRAVEL_Absolute);
    }
    bool Tick(float)
    {
        if (!bAtTitle) return true;
        if (!UI.Available())
        {
            if (Phase!=EPhase::Idle) Fail(TEXT("Steam disconnected. Local play is still available."));
            return true;
        }
        double Now=FPlatformTime::Seconds();
        if (Phase==EPhase::Idle)
        {
            uint64 Request=InviteId.Exchange(0);
            if (Request) CheckInvitation(Request);
        }
        else if (Phase==EPhase::Discover)
        {
            if (Now>=Deadline) Discover();
        }
        else if (Phase==EPhase::CheckInvite)
        {
            const char* Id=SteamMatchmaking()->GetLobbyData(Lobby,"hv_owner");
            if (Id && *Id)
            {
                Owner=CSteamID(FCString::Strtoui64(UTF8_TO_TCHAR(Id),nullptr,10));
                Connect();
            }
            else if (Now>=Deadline) Fail(TEXT("Invitation expired or for another game."));
        }
        else if (Phase==EPhase::Create || Phase==EPhase::Enter)
        {
            bool Failed=false;
            if (SteamUtils()->IsAPICallCompleted(Call,&Failed))
            {
                if (Failed) Fail(TEXT("Steam connection failed."));
                else if (Phase==EPhase::Create) Created();
                else Entered();
            }
            else if (Now>=Deadline) Fail(TEXT("Steam timed out. Try again."));
        }
        return true;
    }
};

FCampFamily::FCampFamily(UCampInstance* Game):State(MakeUnique<FState>(*this,Game))
{
    if (!CampTransport::SteamReady()) return;
    State->Invitation.Register(State.Get(),&FState::OnInvite);
    uint64 Requested=0;
    if (FParse::Value(FCommandLine::Get(),TEXT("+connect_lobby "),Requested))
        State->InviteId.Store(Requested);
    State->TickHandle=FTSTicker::GetCoreTicker().AddTicker(
        FTickerDelegate::CreateRaw(State.Get(),&FState::Tick),.2f);
}
FCampFamily::~FCampFamily()
{
    FTSTicker::GetCoreTicker().RemoveTicker(State->TickHandle);
    if (State->TickHandle.IsValid()) State->Invitation.Unregister();
    Leave();
}
bool FCampFamily::Available() const
{
    return State->TickHandle.IsValid() && SteamUser() && SteamUser()->BLoggedOn() && SteamMatchmaking() && SteamFriends() && SteamUtils();
}
bool FCampFamily::Busy() const { return State->Phase!=FState::EPhase::Idle; }
bool FCampFamily::Hosting() const { return State->Phase==FState::EPhase::Host; }

void FCampFamily::Leave()
{
    if (State->Lobby.IsValid() && State->TickHandle.IsValid() && SteamMatchmaking())
    {
        if (Hosting()) SteamMatchmaking()->SetLobbyJoinable(State->Lobby,false);
        SteamMatchmaking()->LeaveLobby(State->Lobby);
    }
    State->Phase=FState::EPhase::Idle;
    State->bRetry=false;
    State->Lobby.Clear();
    State->Owner.Clear();
    State->Candidates.Reset();
    Choices.Reset();
    State->Report(TEXT(""));
}
void FCampFamily::Title()
{
    Leave();
    State->bAtTitle=true;
}
void FCampFamily::Playing()
{
    State->bAtTitle=false;
    if (State->Phase!=FState::EPhase::Guest)
    {
        State->LastLobby.Clear();
        State->LastOwner.Clear();
    }
    if (Hosting() && Available() && CampTransport::IsSteamWorld(State->Game->GetWorld()))
        SteamMatchmaking()->SetLobbyData(State->Lobby,"hv_ready","yes");
}
void FCampFamily::Host()
{
    if (!Available() || Busy()) return;
    Choices.Reset();
    State->Report(TEXT("Opening a friends-only camp..."));
    State->Begin(FState::EPhase::Create,SteamMatchmaking()->CreateLobby(k_ELobbyTypeFriendsOnly,CampRules::Capacity));
}
void FCampFamily::Find()
{
    if (!Available() || Busy()) return;
    Choices.Reset();
    auto* Friends=SteamFriends();
    for (int i=0; i<Friends->GetFriendCount(k_EFriendFlagImmediate); ++i)
    {
        auto Friend=Friends->GetFriendByIndex(i,k_EFriendFlagImmediate);
        FriendGameInfo_t Info{};
        if (Friends->GetFriendGamePlayed(Friend,&Info) && Info.m_gameID.AppID()==SteamUtils()->GetAppID()
            && Info.m_steamIDLobby.IsLobby() && SteamMatchmaking()->RequestLobbyData(Info.m_steamIDLobby))
            State->Candidates.Add(Info.m_steamIDLobby.ConvertToUint64(),Friend.ConvertToUint64());
    }
    State->Phase=FState::EPhase::Discover;
    State->Deadline=FPlatformTime::Seconds()+3.0;
    State->Report(TEXT("Looking for friends..."));
}
void FCampFamily::Join(uint64 Id)
{
    if (!Available() || Busy()) return;
    State->CheckInvitation(Id);
}
bool FCampFamily::CanRejoin() const
{
    return Available() && State->LastLobby.IsLobby() && FriendOfHost(State->LastOwner);
}
void FCampFamily::Rejoin()
{
    if (!CanRejoin() || Busy()) return;
    State->bRetry=true;
    State->CheckInvitation(State->LastLobby.ConvertToUint64());
}
void FCampFamily::Invite()
{
    if (Hosting() && Available()) SteamFriends()->ActivateGameOverlayInviteDialog(State->Lobby);
}
bool FCampFamily::Authorize(const FString& Peer) const
{
    if (!Hosting() || !Available() || !Peer.IsNumeric()) return false;
    CSteamID User(FCString::Strtoui64(*Peer,nullptr,10));
    if (User==State->Owner) return true;
    if (!FriendOfHost(User)) return false;
    auto* MM=SteamMatchmaking();
    for (int32 i=0;i<MM->GetNumLobbyMembers(State->Lobby);++i)
        if (MM->GetLobbyMemberByIndex(State->Lobby,i)==User) return true;
    return false;
}
FString FCampFamily::Persona(const FString& Peer) const
{
    if (!Authorize(Peer)) return {};
    CSteamID User(FCString::Strtoui64(*Peer,nullptr,10));
    return FString(UTF8_TO_TCHAR(SteamFriends()->GetFriendPersonaName(User))).Left(24);
}
bool FCampFamily::Compatible(const FString& Version)
{
    return Version==UTF8_TO_TCHAR(BuildTag);
}
