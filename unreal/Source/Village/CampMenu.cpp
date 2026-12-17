#include "Camp.h"
#include "CampFamily.h"
#include "Widgets/Layout/SScrollBox.h"
#include "CampTransport.h"
#include "Camera/CameraActor.h"
#include "Brushes/SlateRoundedBoxBrush.h"
#include "Components/InputComponent.h"
#include "GameFramework/GameStateBase.h"
#include "Engine/Engine.h"
#include "Engine/GameViewportClient.h"
#include "Engine/NetDriver.h"
#include "Engine/World.h"
#include "GameFramework/PlayerController.h"
#include "Kismet/GameplayStatics.h"
#include "Styling/CoreStyle.h"
#include "TimerManager.h"
#include "UnrealClient.h"
#include "Widgets/Input/SButton.h"
#include "Widgets/Input/SEditableTextBox.h"
#include "Widgets/Layout/SBorder.h"
#include "Widgets/Layout/SBox.h"
#include "Widgets/Layout/SScaleBox.h"
#include "Widgets/Text/STextBlock.h"

namespace
{
int32 CampPort()
{
    int32 Port=17791;
    FParse::Value(FCommandLine::Get(),TEXT("port="),Port);
    return Port;
}
FLinearColor Ink(const TCHAR* Hex) { return FLinearColor::FromSRGBColor(FColor::FromHex(Hex)); }
}

void UCampInstance::Init()
{
    Super::Init();
    Family=MakeShared<FCampFamily>(this);
    FString BindAddress;
    if (!FParse::Value(FCommandLine::Get(),TEXT("MULTIHOME="),BindAddress))
        FCommandLine::Append(TEXT(" -MULTIHOME=127.0.0.1"));
    GEngine->OnNetworkFailure().AddWeakLambda(this,[this](UWorld* World, UNetDriver* Driver,
        ENetworkFailure::Type Failure, const FString& Error)
    {
        if (World && World!=GetWorld()) return;
        if (Failure==ENetworkFailure::ConnectionTimeout) Message=TEXT("Connection timed out. Try joining again.");
        else if (bJoining) Message=TEXT("Could not join. Check the host and your name.");
        else if (Driver && Driver->ServerConnection) Message=TEXT("Host closed the world.");
        else if (Failure==ENetworkFailure::NetDriverListenFailure) Message=TEXT("A camp is already running. Try Join.");
        else return;
        bJoining=false;
        UE_LOG(LogTemp,Display,TEXT("CAMP_NETWORK %s"),*Message);
    });
}
void UCampInstance::Shutdown()
{
    if (GEngine) GEngine->OnNetworkFailure().RemoveAll(this);
    Family.Reset();
    Super::Shutdown();
}

void ACampHUD::BeginPlay()
{
    Super::BeginPlay();
    auto* Mode=GetWorld()->GetAuthGameMode<ACampMode>();
    auto* Game=GetGameInstance<UCampInstance>();
    const bool bTitle=Mode && Mode->bTitle;
    if (bTitle)
    {
        Game->Family->Title();
        CampTransport::Select(false);
        if (Game->Message.IsEmpty() && !CampTransport::SteamReady())
            Game->Message=TEXT("Steam offline. Local play is available.");
        auto* Camera=GetWorld()->SpawnActor<ACameraActor>(FVector(-386,125,132),FRotator(-10,-31,0));
        PlayerOwner->bAutoManageActiveCameraTarget=false;
        PlayerOwner->SetViewTarget(Camera);
        ShowPanel(true);
        UE_LOG(LogTemp,Display,TEXT("CAMP_MENU ready %s"),*Game->Message);
    }
    else
    {
        PlayerOwner->InputComponent->BindAction("Leave",IE_Pressed,this,&ACampHUD::TogglePause);
        Game->Family->Playing();
        Game->bJoining=false;
        Game->Message.Reset();
        PlayerOwner->SetInputMode(FInputModeGameOnly());
        PlayerOwner->bShowMouseCursor=false;
        UE_LOG(LogTemp,Display,TEXT("CAMP_PLAY ready"));
    }
#if !UE_BUILD_SHIPPING
    // Drive the same actions in isolated test sessions, including real map travel.
    int32 Id=0, Proof=0;
    if (FParse::Value(FCommandLine::Get(),TEXT("CampTest="),Id) && Id>0 &&
        FParse::Value(FCommandLine::Get(),TEXT("MenuProof="),Proof) && Proof>0)
    {
        auto Later=[this](float Delay,auto Action)
        {
            FTimerHandle Handle;
            GetWorldTimerManager().SetTimer(Handle,FTimerDelegate::CreateWeakLambda(this,Action),Delay,false);
        };
        if (bTitle && !Game->bProofStarted)
        {
            Game->bProofStarted=true;
            if (Proof==1) Later(2.f,[](){ FScreenshotRequest::RequestScreenshot(TEXT("CampTitle"),true,true); });
            Later(3.f,[this,Proof](){
                NameField->SetText(FText::FromString(FString::Printf(TEXT("Camper%d"),Proof)));
                StartCamp(Proof==1);
            });
        }
        else if (!bTitle && Proof==1)
        {
            Later(5.f,[this](){ TogglePause(); });
            Later(6.f,[](){ FScreenshotRequest::RequestScreenshot(TEXT("CampPause"),true,true); });
            Later(7.f,[this](){ Resume(); });
            FTimerHandle Check;
            GetWorldTimerManager().SetTimer(Check,FTimerDelegate::CreateWeakLambda(this,[this](){
                if (GetWorld()->GetGameState()->PlayerArray.Num()==4)
                {
                    TogglePause();
                    ReturnHome();
                }
            }),3.f,true,12.f);
        }
    }
#endif
}
void ACampHUD::EndPlay(const EEndPlayReason::Type Reason)
{
    HidePanel();
    Super::EndPlay(Reason);
}
void ACampHUD::HidePanel()
{
    if (Panel && GetWorld()->GetGameViewport())
        GetWorld()->GetGameViewport()->RemoveViewportWidgetContent(Panel.ToSharedRef());
    Panel.Reset();
    NameField.Reset();
    StatusLine.Reset();
    FriendsList.Reset();
    GetWorldTimerManager().ClearTimer(MenuTimer);
}
void ACampHUD::ShowPanel(bool bTitle)
{
    auto* View=GetWorld()->GetGameViewport();
    if (!View || Panel) return;
    auto* Game=GetGameInstance<UCampInstance>();
    const auto Cream=Ink(TEXT("FFF4D9"));
    const auto Gold=Ink(TEXT("FFBB62"));
    const auto Pine=Ink(TEXT("112C2B"));
    auto Stack=SNew(SVerticalBox);
    auto Text=[&](const FString& Line,int Size,FLinearColor Tint,bool Bold=false)
    {
        Stack->AddSlot().AutoHeight().Padding(0,0,0,6)
        [SNew(STextBlock).Text(FText::FromString(Line)).ColorAndOpacity(Tint)
            .Font(FCoreStyle::GetDefaultFontStyle(Bold?"Bold":"Regular",Size))];
    };
    static const FButtonStyle ActionStyle=FButtonStyle()
        .SetNormal(FSlateRoundedBoxBrush(Ink(TEXT("FFC36B")),7.f))
        .SetHovered(FSlateRoundedBoxBrush(Ink(TEXT("FFD999")),7.f))
        .SetPressed(FSlateRoundedBoxBrush(Ink(TEXT("EDA954")),7.f));
    static const FButtonStyle OtherStyle=FButtonStyle()
        .SetNormal(FSlateRoundedBoxBrush(Ink(TEXT("2E534E")),7.f))
        .SetHovered(FSlateRoundedBoxBrush(Ink(TEXT("416C64")),7.f))
        .SetPressed(FSlateRoundedBoxBrush(Ink(TEXT("25463F")),7.f));
    auto Button=[&](const TCHAR* Label,FOnClicked Action,bool Primary=false)
    {
        Stack->AddSlot().AutoHeight().Padding(0,4)
        [SNew(SButton).ContentPadding(FMargin(14,9)).HAlign(HAlign_Center)
            .ButtonStyle(Primary?&ActionStyle:&OtherStyle).OnClicked(Action)
            [SNew(STextBlock).Text(FText::FromString(Label)).ColorAndOpacity(Primary?Pine:Cream)
                .Font(FCoreStyle::GetDefaultFontStyle("Bold",13))]];
    };
    Text(Game->Family->Available()?TEXT("C A M P F I R E     /     S T E A M"):TEXT("C A M P F I R E     /     L O C A L"),10,Gold,true);
    Text(bTitle?TEXT("Hazelett Village"):TEXT("Camp menu"),24,Cream,true);
    if (bTitle)
    {
        Text(TEXT("Your name"),12,Cream);
        Stack->AddSlot().AutoHeight().Padding(0,0,0,10)
        [SAssignNew(NameField,SEditableTextBox).Text(FText::FromString(Game->Nickname))
            .HintText(FText::FromString(TEXT("Saved or Steam name"))).Padding(FMargin(10,8))
            .Font(FCoreStyle::GetDefaultFontStyle("Regular",14))];
        if (Game->Family->Available())
        {
            if (Game->Family->CanRejoin())
                Button(TEXT("Rejoin last camp"),FOnClicked::CreateUObject(this,&ACampHUD::Online,5,uint64(0)));
            Button(TEXT("Host online"),FOnClicked::CreateUObject(this,&ACampHUD::Online,1,uint64(0)),true);
            Button(TEXT("Find friends"),FOnClicked::CreateUObject(this,&ACampHUD::Online,2,uint64(0)));
            Stack->AddSlot().AutoHeight()
            [SNew(SBox).MaxDesiredHeight(98)[SNew(SScrollBox)
                +SScrollBox::Slot()[SAssignNew(FriendsList,SVerticalBox)]]];
            FamilyRevision=Game->Family->Revision;
            GetWorldTimerManager().SetTimer(MenuTimer,this,&ACampHUD::RefreshFriends,.2f,true);
        }
        Button(TEXT("Host on this PC"),FOnClicked::CreateUObject(this,&ACampHUD::StartCamp,true),!Game->Family->Available());
        Button(TEXT("Join on this PC"),FOnClicked::CreateUObject(this,&ACampHUD::StartCamp,false));
        Button(TEXT("Quit game"),FOnClicked::CreateUObject(this,&ACampHUD::Quit));
        Stack->AddSlot().AutoHeight().Padding(0,8,0,0)
        [SAssignNew(StatusLine,STextBlock).Text(FText::FromString(Game->Message))
            .WrapTextAt(280).ColorAndOpacity(Gold).Font(FCoreStyle::GetDefaultFontStyle("Regular",11))];
    }
    else
    {
        Text(TEXT("The world keeps running."),12,Cream);
        Text(TEXT("WASD  Walk     Shift  Run     E  Gather     B  Build"),10,Gold);
        if (Game->Family->Hosting())
            Button(TEXT("Invite friends"),FOnClicked::CreateUObject(this,&ACampHUD::Online,4,uint64(0)));
        Button(TEXT("Resume"),FOnClicked::CreateUObject(this,&ACampHUD::Resume),true);
        Button(GetNetMode()==NM_Client?TEXT("Leave for main menu"):TEXT("Save & return to menu"),
            FOnClicked::CreateUObject(this,&ACampHUD::ReturnHome));
        if (GetNetMode()!=NM_Client) Text(TEXT("Leaving closes camp for everyone."),11,Cream);
    }
    Panel=SNew(SBorder).BorderImage(FCoreStyle::Get().GetBrush("WhiteBrush"))
        .BorderBackgroundColor(FLinearColor(.003f,.012f,.012f,bTitle?.08f:.46f))
        .HAlign(bTitle?HAlign_Left:HAlign_Center).VAlign(VAlign_Center).Padding(FMargin(36,12))
        [SNew(SScaleBox).Stretch(EStretch::ScaleToFit).StretchDirection(EStretchDirection::DownOnly)
            [SNew(SBox).WidthOverride(338)
                [SNew(SBorder).BorderImage(FCoreStyle::Get().GetBrush("WhiteBrush"))
                    .BorderBackgroundColor(Pine).Padding(26)[Stack]]]];
    View->AddViewportWidgetContent(Panel.ToSharedRef(),50);
    PlayerOwner->bShowMouseCursor=true;
    PlayerOwner->SetInputMode(FInputModeGameAndUI().SetLockMouseToViewportBehavior(EMouseLockMode::DoNotLock)
        .SetHideCursorDuringCapture(false));
}
void ACampHUD::TogglePause()
{
    if (!PlayerOwner->GetPawn()) return;
    if (Panel) Resume();
    else
    {
        if (auto* Pawn=Cast<ACamper>(PlayerOwner->GetPawn()))
        {
            Pawn->BuildClose();
            Pawn->StopJumping();
            Pawn->EndRun();
            Pawn->DisableInput(PlayerOwner);
        }
        PlayerOwner->SetIgnoreMoveInput(true);
        PlayerOwner->SetIgnoreLookInput(true);
        ShowPanel(false);
        UE_LOG(LogTemp,Display,TEXT("CAMP_PAUSE open"));
    }
}
FReply ACampHUD::Resume()
{
    HidePanel();
    if (APawn* Pawn=PlayerOwner->GetPawn()) Pawn->EnableInput(PlayerOwner);
    PlayerOwner->SetIgnoreMoveInput(false);
    PlayerOwner->SetIgnoreLookInput(false);
    PlayerOwner->SetInputMode(FInputModeGameOnly());
    PlayerOwner->bShowMouseCursor=false;
    UE_LOG(LogTemp,Display,TEXT("CAMP_PAUSE resume"));
    return FReply::Handled();
}
FReply ACampHUD::StartCamp(bool bHost)
{
    auto* Game=GetGameInstance<UCampInstance>();
    const FString Name=NameField->GetText().ToString().TrimStartAndEnd();
    bool Valid=Name.Len()<=16;
    for (TCHAR Ch:Name) Valid &= FChar::IsAlnum(Ch) || Ch=='-' || Ch=='_';
    if (!Valid)
    {
        StatusLine->SetText(FText::FromString(TEXT("Use up to 16 letters, numbers, - or _.")));
        return FReply::Handled();
    }
    if (Game->Family->Busy() || !CampTransport::Select(false)) return FReply::Handled();
    Game->Nickname=Name;
    Game->bJoining=!bHost;
    Game->Message.Reset();
    const FString Option=Name.IsEmpty()?FString():TEXT("?Camper=")+Name;
    StatusLine->SetText(FText::FromString(bHost?TEXT("Opening camp..."):TEXT("Looking for a host...")));
    if (bHost)
        UGameplayStatics::OpenLevel(this,TEXT("/Engine/Maps/Entry"),true,TEXT("listen?Slot=1")+Option);
    else
        PlayerOwner->ClientTravel(FString::Printf(TEXT("127.0.0.1:%d"),CampPort())+Option,TRAVEL_Absolute);
    return FReply::Handled();
}
FReply ACampHUD::ReturnHome()
{
    if (auto* Mode=GetWorld()->GetAuthGameMode<ACampMode>()) Mode->Save(TEXT("quit"));
    UGameplayStatics::OpenLevel(this,TEXT("/Engine/Maps/Entry"),true,TEXT("Menu"));
    return FReply::Handled();
}
FReply ACampHUD::Quit()
{
    PlayerOwner->ConsoleCommand(TEXT("quit"));
    return FReply::Handled();
}
void ACampHUD::RefreshFriends()
{
    auto Family=GetGameInstance<UCampInstance>()->Family;
    if (!FriendsList || !StatusLine || FamilyRevision==Family->Revision) return;
    FamilyRevision=Family->Revision;
    StatusLine->SetText(FText::FromString(Family->Status));
    FriendsList->ClearChildren();
    for (const auto& Choice: Family->Choices)
    {
        FriendsList->AddSlot().AutoHeight().Padding(0,3)
        [SNew(SButton).ContentPadding(FMargin(10,6))
            .OnClicked(FOnClicked::CreateUObject(this,&ACampHUD::Online,3,Choice.Lobby))
            [SNew(STextBlock).Text(FText::FromString(TEXT("Join  ")+Choice.Name))
                .ColorAndOpacity(FLinearColor::White).Font(FCoreStyle::GetDefaultFontStyle("Bold",13))]];
    }
}
FReply ACampHUD::Online(int32 Action,uint64 Id)
{
    auto* Game=GetGameInstance<UCampInstance>();
    auto& Family=*Game->Family;
    if (Action==4) Family.Invite();
    else if (!Family.Available()) StatusLine->SetText(FText::FromString(TEXT("Sign into Steam and restart.")));
    else if (!Family.Busy())
    {
        const FString Name=NameField->GetText().ToString().TrimStartAndEnd();
        bool Valid=Name.Len()<=16;
        for (TCHAR Ch:Name) Valid &= FChar::IsAlnum(Ch) || Ch=='-' || Ch=='_';
        if (!Valid)
        {
            StatusLine->SetText(FText::FromString(TEXT("Use up to 16 letters, numbers, - or _.")));
            return FReply::Handled();
        }
        Game->Nickname=Name;
        Game->Message.Reset();
        if (Action==1) Family.Host();
        if (Action==2) Family.Find();
        if (Action==3) Family.Join(Id);
        if (Action==5) Family.Rejoin();
        RefreshFriends();
    }
    return FReply::Handled();
}

void ACampHUD::OpenCarving(int32 Target)
{
    auto* State=GetWorld()->GetGameState<ACampState>();
    auto* Pawn=Cast<ACamper>(PlayerOwner->GetPawn());
    auto* View=GetWorld()->GetGameViewport();
    if (Panel || !View || !Pawn || !State) return;
    const auto* Part=Timber::Find(State->Parts,Target);
    if (!Part || !Part->Side() || FVector::Dist(Part->At(),Pawn->GetActorLocation())>Timber::Reach)
    {
        Pawn->Builder.Message=TEXT("Aim at a nearby wall, window or entry");
        Pawn->Builder.Until=GetWorld()->GetTimeSeconds()+2.;
        return;
    }
    SignTarget=Target;
    PreviousSign=State->Inscription(Target);
    Pawn->BuildClose();
    Pawn->StopJumping();
    Pawn->EndRun();
    Pawn->DisableInput(PlayerOwner);
    PlayerOwner->SetIgnoreMoveInput(true);
    PlayerOwner->SetIgnoreLookInput(true);
    const FString Hint=State->CarvingKit?TEXT("Shared carving kit    /    No extra materials"):
        FString::Printf(TEXT("Craft once for everyone    /    %d wood    %d stone"),State->Kit.CarvingWood,State->Kit.CarvingStone);
    auto Gold=Ink(TEXT("FFCB7C"));
    auto Cream=Ink(TEXT("FFF6DB"));
    Panel=SNew(SBorder).BorderImage(FCoreStyle::Get().GetBrush("WhiteBrush"))
        .BorderBackgroundColor(FLinearColor(0,0,0,.48f)).HAlign(HAlign_Center).VAlign(VAlign_Center)
        [
            SNew(SBox).WidthOverride(460)
            [
                SNew(SBorder).BorderImage(FCoreStyle::Get().GetBrush("WhiteBrush"))
                .BorderBackgroundColor(Ink(TEXT("183330"))).Padding(24)
                [
                    SNew(SVerticalBox)
                    +SVerticalBox::Slot().AutoHeight().Padding(0,0,0,10)
                    [SNew(STextBlock).Text(FText::FromString(TEXT("Carve a building sign"))).ColorAndOpacity(Gold)
                        .Font(FCoreStyle::GetDefaultFontStyle("Bold",19))]
                    +SVerticalBox::Slot().AutoHeight().Padding(0,0,0,16)
                    [SNew(STextBlock).Text(FText::FromString(Hint)).ColorAndOpacity(Cream)]
                    +SVerticalBox::Slot().AutoHeight()
                    [SAssignNew(NameField,SEditableTextBox).Text(FText::FromString(PreviousSign))
                        .HintText(FText::FromString(TEXT("Building name"))).SelectAllTextWhenFocused(true)
                        .Font(FCoreStyle::GetDefaultFontStyle("Regular",16))]
                    +SVerticalBox::Slot().AutoHeight().Padding(0,8,0,18)
                    [SAssignNew(StatusLine,STextBlock).Text(FText::FromString(TEXT("Up to 24 characters. The sign faces outwards."))).ColorAndOpacity(Gold)]
                    +SVerticalBox::Slot().AutoHeight()
                    [
                        SNew(SHorizontalBox)
                        +SHorizontalBox::Slot().Padding(0,0,5,0)
                        [SNew(SButton).HAlign(HAlign_Center).ContentPadding(9)
                            .Text(FText::FromString(State->CarvingKit?TEXT("Carve"):TEXT("Craft & carve")))
                            .OnClicked(FOnClicked::CreateUObject(this,&ACampHUD::FinishCarving,false))]
                        +SHorizontalBox::Slot().Padding(0,0,5,0)
                        [SNew(SButton).HAlign(HAlign_Center).ContentPadding(9).IsEnabled(!PreviousSign.IsEmpty())
                            .Text(FText::FromString(TEXT("Remove sign"))).OnClicked(FOnClicked::CreateUObject(this,&ACampHUD::FinishCarving,true))]
                        +SHorizontalBox::Slot()
                        [SNew(SButton).HAlign(HAlign_Center).ContentPadding(9)
                            .Text(FText::FromString(TEXT("Cancel"))).OnClicked(FOnClicked::CreateUObject(this,&ACampHUD::Resume))]
                    ]
                ]
            ]
        ];
    View->AddViewportWidgetContent(Panel.ToSharedRef(),50);
    PlayerOwner->bShowMouseCursor=true;
    PlayerOwner->SetInputMode(FInputModeGameAndUI().SetWidgetToFocus(NameField).SetHideCursorDuringCapture(false));
}
FReply ACampHUD::FinishCarving(bool bRemove)
{
    if (!NameField || !StatusLine) return FReply::Handled();
    const FString Name=bRemove?FString():NameField->GetText().ToString().TrimStartAndEnd();
    if (!bRemove && !Timber::ValidInscription(Name))
    {
        StatusLine->SetText(FText::FromString(TEXT("Use 1 to 24 characters including a letter or number.")));
        return FReply::Handled();
    }
    if (auto* Pawn=Cast<ACamper>(PlayerOwner->GetPawn()))
        Pawn->ServerCarve(SignTarget,Name,PreviousSign);
    return Resume();
}
