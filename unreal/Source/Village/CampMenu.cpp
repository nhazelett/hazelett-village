#include "Camp.h"
#include "CampProfiles.h"
#include "CampJournal.h"
#include "CampRules.h"
#include "Camera/CameraActor.h"
#include "Camera/CameraComponent.h"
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
#include "Widgets/Layout/SUniformGridPanel.h"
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

void ACamper::EndNaming(const FString& Name,bool Keep)
{
    if (!SwordEditor || bTakingNote) return;
    const FString Clean=Name.TrimStartAndEnd();
    if (Keep && !FHunt::CleanName(Clean))
    {
        ClientNote(TEXT("Use up to 24 letters, numbers, spaces, apostrophes or dashes."));
        return;
    }
    auto Widget=MoveTemp(SwordEditor);
    SwordEditor.Reset();
    SwordField.Reset();
    if (auto* View=GetWorld()->GetGameViewport()) View->RemoveViewportWidgetContent(Widget.ToSharedRef());
    auto* PC=Cast<APlayerController>(GetController());
    if (!PC) return;
    PC->bShowMouseCursor=false;
    PC->SetInputMode(FInputModeGameOnly());
    if (Keep) SendHunt(HuntAction::Rename,Clean);
}

void ACamper::NameSword()
{
    auto* View=GetWorld()->GetGameViewport();
    auto* PC=Cast<APlayerController>(GetController());
    const auto* State=GetWorld()->GetGameState<ACampState>();
    if (!View || !PC || PC->bShowMouseCursor || !State || !State->Story.HasHunt() || FitView || bTakingNote ||
        SwordEditor || Crossing() || InOpening() || bFence || bJournal || Blade.Down()) return;
    const auto& A=State->Story.Hunt.For(Slot);
    if (A.Owner.IsEmpty()) return;
    CancelBladeInput();
    auto Choice=[this](const FString& Name,const FText& Words)
    {
        return SNew(SButton).HAlign(HAlign_Center).VAlign(VAlign_Center).ContentPadding(FMargin(10,7))
            .ButtonColorAndOpacity(Ink(TEXT("8a5530")))
            .OnClicked_Lambda([Weak=TWeakObjectPtr<ACamper>(this),Name]
            {
                if (auto* Player=Weak.Get()) Player->EndNaming(Name,true);
                return FReply::Handled();
            })
            [ SNew(STextBlock).Text(Words).ColorAndOpacity(Ink(TEXT("fff0c9")))
                .Font(FCoreStyle::GetDefaultFontStyle("Bold",13)) ];
    };
    auto Names=SNew(SUniformGridPanel).SlotPadding(FMargin(4)).MinDesiredSlotWidth(168);
    const auto& List=FHuntRules::Get().SwordNames;
    for (int32 I=0;I<List.Num();++I)
        Names->AddSlot(I%5,I/5)[ Choice(List[I],FText::FromString(List[I])) ];
    const auto Words=[](const FString& Line,int32 Size,const TCHAR* Hue)
    {
        return SNew(STextBlock).Text(FText::FromString(Line)).Justification(ETextJustify::Center)
            .ColorAndOpacity(Ink(Hue)).Font(FCoreStyle::GetDefaultFontStyle("Bold",Size));
    };
    SwordEditor=SNew(SBox).HAlign(HAlign_Center).VAlign(VAlign_Center)
    [
        SNew(SScaleBox).Stretch(EStretch::ScaleToFit).StretchDirection(EStretchDirection::DownOnly)
        [
            SNew(SBorder).Padding(5).BorderImage(FCoreStyle::Get().GetBrush("WhiteBrush")).BorderBackgroundColor(Ink(TEXT("e6b772")))
            [
                SNew(SBorder).Padding(26).BorderImage(FCoreStyle::Get().GetBrush("WhiteBrush")).BorderBackgroundColor(Ink(TEXT("482314")))
                [
                    SNew(SVerticalBox)
                    +SVerticalBox::Slot().AutoHeight().Padding(0,0,0,4)
                    [ Words(A.Sword.IsEmpty()?TEXT("Your first sword needs a name"):TEXT("Give your sword a new name"),24,TEXT("ffdd92")) ]
                    +SVerticalBox::Slot().AutoHeight().Padding(0,0,0,16)
                    [ Words(TEXT("Pick one of these, or type your own."),14,TEXT("fff0c9")) ]
                    +SVerticalBox::Slot().AutoHeight()[ Names ]
                    +SVerticalBox::Slot().AutoHeight().Padding(4,16,4,0)
                    [
                        SNew(SHorizontalBox)
                        +SHorizontalBox::Slot().FillWidth(1.f).Padding(0,0,8,0)
                        [
                            SAssignNew(SwordField,SEditableTextBox).Text(FText::FromString(A.Sword))
                            .HintText(FText::FromString(TEXT("Type a name"))).SelectAllTextWhenFocused(true)
                            .Font(FCoreStyle::GetDefaultFontStyle("Regular",18)).RevertTextOnEscape(true)
                            .OnTextCommitted_Lambda([Weak=TWeakObjectPtr<ACamper>(this)](const FText& Typed,ETextCommit::Type Type)
                            {
                                auto* Player=Weak.Get();
                                if (Player && Type==ETextCommit::OnEnter) Player->EndNaming(Typed.ToString(),true);
                                if (Player && Type==ETextCommit::OnCleared) Player->EndNaming({},false);
                            })
                        ]
                        +SHorizontalBox::Slot().AutoWidth().Padding(0,0,8,0)
                        [
                            SNew(SButton).VAlign(VAlign_Center).ContentPadding(FMargin(18,7)).ButtonColorAndOpacity(Ink(TEXT("b9812f")))
                            .OnClicked_Lambda([Weak=TWeakObjectPtr<ACamper>(this)]
                            {
                                if (auto* Player=Weak.Get(); Player && Player->SwordField)
                                    Player->EndNaming(Player->SwordField->GetText().ToString(),true);
                                return FReply::Handled();
                            })
                            [ Words(TEXT("Use this name"),13,TEXT("fff0c9")) ]
                        ]
                        +SHorizontalBox::Slot().AutoWidth()
                        [
                            SNew(SButton).VAlign(VAlign_Center).ContentPadding(FMargin(18,7)).ButtonColorAndOpacity(Ink(TEXT("6b4028")))
                            .OnClicked_Lambda([Weak=TWeakObjectPtr<ACamper>(this)]
                            {
                                if (auto* Player=Weak.Get()) Player->EndNaming({},false);
                                return FReply::Handled();
                            })
                            [ Words(TEXT("Not now"),13,TEXT("fff0c9")) ]
                        ]
                    ]
                    +SVerticalBox::Slot().AutoHeight().Padding(0,14,0,0)
                    [ Words(TEXT("You can change it any time at Tobin's anvil."),12,TEXT("e6b772")) ]
                ]
            ]
        ]
    ];
    View->AddViewportWidgetContent(SwordEditor.ToSharedRef(),60);
    PC->bShowMouseCursor=true;
    PC->SetInputMode(FInputModeUIOnly().SetWidgetToFocus(SwordField.ToSharedRef()));
}

void UCampInstance::Init()
{
    Super::Init();
    FString BindAddress;
    if (!FParse::Value(FCommandLine::Get(),TEXT("MULTIHOME="),BindAddress))
        FCommandLine::Append(TEXT(" -MULTIHOME=127.0.0.1"));
    GEngine->OnNetworkFailure().AddWeakLambda(this,[this](UWorld* World, UNetDriver* Driver,
        ENetworkFailure::Type Failure, const FString& Error)
    {
        if (World && World!=GetWorld()) return;
        if (bJoining) Message=TEXT("Could not join. Check the host and your name.");
        else if (Driver && Driver->ServerConnection) Message=TEXT("Host closed the world.");
        else if (Failure==ENetworkFailure::NetDriverListenFailure) Message=TEXT("A camp is already running. Try Join.");
        else return;
        bJoining=false;
        CAMP_LOG(Display,TEXT("CAMP_NETWORK %s"),*Message);
    });
}
void UCampInstance::Shutdown()
{
    if (GEngine) GEngine->OnNetworkFailure().RemoveAll(this);
    Super::Shutdown();
}

void ACampHUD::BeginPlay()
{
    Super::BeginPlay();
    StartNotes();
    auto* Mode=GetWorld()->GetAuthGameMode<ACampMode>();
    auto* Game=GetGameInstance<UCampInstance>();
    const bool bTitle=Mode && Mode->bTitle;
    if (bTitle)
    {
        auto* Camera=GetWorld()->SpawnActor<ACameraActor>(FVector(-154,-120,131),FRotator(-6.5,6,0));
        Camera->GetCameraComponent()->SetFieldOfView(60);
        PlayerOwner->bAutoManageActiveCameraTarget=false;
        PlayerOwner->SetViewTarget(Camera);
        ShowPanel(true);
        CAMP_LOG(Display,TEXT("CAMP_MENU ready %s"),*Game->Message);
        // Local launchers go through the same eligibility check as a click.
        int32 Seat=0;
        FString Camper;
        if (!Game->bUsedLocalSeat && FParse::Value(FCommandLine::Get(),TEXT("CampSeat="),Seat)
            && CampRules::ValidSlot(Seat) && FParse::Value(FCommandLine::Get(),TEXT("CampPlayer="),Camper)
            && CampProfiles::Valid(Camper))
        {
            Game->bUsedLocalSeat=true;
            NameField->SetText(FText::FromString(Camper));
            GetWorldTimerManager().SetTimerForNextTick(FTimerDelegate::CreateWeakLambda(this,[this,Seat](){
                if (CampProfiles::MyValley() && Seat==1 && FParse::Param(FCommandLine::Get(),TEXT("PreviewSolo")))
                    StartSolo();
                else StartCamp(Seat==1);
            }));
        }
    }
    else
    {
        PlayerOwner->InputComponent->BindAction("Leave",IE_Pressed,this,&ACampHUD::TogglePause);
        Game->bJoining=false;
        Game->Message.Reset();
        PlayerOwner->SetInputMode(FInputModeGameOnly());
        PlayerOwner->bShowMouseCursor=false;
        CAMP_LOG(Display,TEXT("CAMP_PLAY ready"));
    }
#if !UE_BUILD_SHIPPING
    // Drive the same actions in isolated test sessions, including real map travel.
    int32 Proof=0;
    FString Run;
    if (ACampMode::TestWorld(Run) &&
        FParse::Value(FCommandLine::Get(),TEXT("MenuProof="),Proof) && Proof>0)
    {
        auto Later=[this](float Delay,auto Action)
        {
            FTimerHandle Handle;
            GetWorldTimerManager().SetTimer(Handle,FTimerDelegate::CreateWeakLambda(this,Action),Delay,false);
        };
        if (CampProfiles::MyValley())
        {
            if (bTitle && !Game->bProofStarted)
            {
                Game->bProofStarted=true;
                const auto First=NameField->GetText().ToString();
                if (SavedPlayers.Num()>1)
                {
                    NextPlayer();
                    const auto Other=NameField->GetText().ToString();
                    for (int32 I=1;I<SavedPlayers.Num();++I) NextPlayer();
                    if (First==Other || First!=NameField->GetText().ToString())
                        CAMP_LOG(Error,TEXT("CAMP_FAIL preview player selection"));
                }
                CAMP_LOG(Display,TEXT("MY_VALLEY selected choices=%d ready=%d"),SavedPlayers.Num(),int(CanVisit));
                Later(1.f,[](){ FScreenshotRequest::RequestScreenshot(TEXT("MyValley"),true,true); });
            }
            return;
        }
        if (FParse::Param(FCommandLine::Get(),TEXT("ProfileProof")))
        {
            if (bTitle && !Game->bProofStarted)
            {
                Game->bProofStarted=true;
                const auto Name=FString::Printf(TEXT("Camper%d"),Proof);
                if (SavedPlayers.Contains(Name))
                {
                    for (int32 I=0;I<=SavedPlayers.Num() && NameField->GetText().ToString()!=Name;++I)
                        NextPlayer();
                }
                else NameField->SetText(FText::FromString(Name));
                if (NameField->GetText().ToString()!=Name || CanVisit)
                {
                    CAMP_LOG(Error,TEXT("CAMP_FAIL unfinished profile selected incorrectly"));
                    return;
                }
                StartCamp(true);
                StartCamp(false);
                CAMP_LOG(Display,TEXT("SOLO_MENU locked"));
                Later(1.f,[](){ FScreenshotRequest::RequestScreenshot(TEXT("SoloTitle"),true,true); });
                Later(2.f,[this](){ StartSolo(); });
            }
            return;
        }
        if (bTitle && !Game->bProofStarted)
        {
            Game->bProofStarted=true;
            if (Proof==1 && FParse::Param(FCommandLine::Get(),TEXT("ReportProof")))
            {
                Later(.7f,[this](){ ReportProof(TEXT("open")); });
                Later(1.6f,[this](){ ReportProof(TEXT("type")); ReportProof(TEXT("save")); });
            }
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
            if (FParse::Param(FCommandLine::Get(),TEXT("MenuOpening")))
            {
                Later(8.f,[this](){
                    TogglePause();
                    StoryControl(false);
                });
                Later(9.f,[this](){
                    APlayerController* PC=PlayerOwner;
                    if (!PC->GetPawn() || PC->GetViewTarget()!=PC->GetPawn() || PC->IsMoveInputIgnored() ||
                        PC->IsLookInputIgnored() || !PC->GetPawn()->InputEnabled())
                    {
                        CAMP_LOG(Error,TEXT("CAMP_FAIL camera or movement did not return"));
                        return;
                    }
                    CAMP_LOG(Display,TEXT("OPENING input restored"));
                });
            }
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
    StopNotes();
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
}
void ACampHUD::ShowPanel(bool bTitle)
{
    auto* View=GetWorld()->GetGameViewport();
    if (!View || Panel) return;
    auto* Game=GetGameInstance<UCampInstance>();
    const auto Cream=Ink(TEXT("FFF4D9"));
    const auto Gold=Ink(TEXT("FFBB62"));
    const auto Leather=Ink(TEXT("392018"));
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
        .SetNormal(FSlateRoundedBoxBrush(Ink(TEXT("693C28")),7.f))
        .SetHovered(FSlateRoundedBoxBrush(Ink(TEXT("8B5538")),7.f))
        .SetPressed(FSlateRoundedBoxBrush(Ink(TEXT("4C281B")),7.f));
    auto Button=[&](const TCHAR* Label,FOnClicked Action,bool Primary=false,bool Company=false)
    {
        Stack->AddSlot().AutoHeight().Padding(0,4)
        [SNew(SButton).ContentPadding(FMargin(14,9)).HAlign(HAlign_Center)
            .IsEnabled_Lambda([Weak=TWeakObjectPtr<ACampHUD>(this),Company](){
                return Weak.IsValid() && (!Company || Weak->CanVisit);
            })
            .ButtonStyle(Primary?&ActionStyle:&OtherStyle).OnClicked(Action)
            [SNew(STextBlock).Text(FText::FromString(Label)).ColorAndOpacity(Primary?Leather:Cream)
                .Font(FCoreStyle::GetDefaultFontStyle("Bold",13))]];
    };
    const bool Preview=CampProfiles::MyValley();
    Text(Preview?TEXT("D A Y   6     /     P R E V I E W"):TEXT("C A M P F I R E     /     L O C A L"),10,Gold,true);
    Text(bTitle?(Preview?TEXT("My valley"):TEXT("Hazelett Village")):TEXT("Camp menu"),24,Cream,true);
    if (bTitle)
    {
        SavedPlayers=CampProfiles::Practice()?TArray<FString>():CampProfiles::Names();
        if (Game->Nickname.IsEmpty() && (SavedPlayers.Num()==1 || (Preview && SavedPlayers.Num())))
            Game->Nickname=SavedPlayers[0];
        Text(Preview?TEXT("Your camper"):TEXT("Player name"),12,Cream);
        Stack->AddSlot().AutoHeight().Padding(0,0,0,10)
        [SAssignNew(NameField,SEditableTextBox).Text(FText::FromString(Game->Nickname))
            .HintText(FText::FromString(Preview?TEXT("No saved campers yet"):TEXT("Type your own name")))
            .IsReadOnly(Preview).Padding(FMargin(10,8))
            .OnTextChanged_UObject(this,&ACampHUD::ProfileChanged)
            .Font(FCoreStyle::GetDefaultFontStyle("Regular",14))];
        if (SavedPlayers.Num()>(Preview?1:0)) Button(TEXT("Switch player"),FOnClicked::CreateUObject(this,&ACampHUD::NextPlayer));
        Button(Preview?TEXT("Explore solo"):TEXT("Play solo"),FOnClicked::CreateUObject(this,&ACampHUD::StartSolo),true,Preview);
        Button(TEXT("Host my village"),FOnClicked::CreateUObject(this,&ACampHUD::StartCamp,true),false,true);
        Button(TEXT("Join on this PC"),FOnClicked::CreateUObject(this,&ACampHUD::StartCamp,false),false,true);
        Button(TEXT("Quit game"),FOnClicked::CreateUObject(this,&ACampHUD::Quit));
        if (Preview) Text(TEXT("Open My valley again for a second player."),10,Cream);
        Stack->AddSlot().AutoHeight().Padding(0,8,0,0)
        [SAssignNew(StatusLine,STextBlock).Text(FText::FromString(Game->Message))
            .WrapTextAt(280).ColorAndOpacity(Gold).Font(FCoreStyle::GetDefaultFontStyle("Regular",11))];
        ProfileChanged(NameField->GetText());
        if (!Game->Message.IsEmpty()) StatusLine->SetText(FText::FromString(Game->Message));
    }
    else
    {
        Text(TEXT("The world keeps running."),12,Cream);
        if (Preview) Text(TEXT("Preview progress stays in My valley."),11,Gold,true);
        const auto* State=GetWorld()->GetGameState<ACampState>();
        const auto* Local=Cast<ACamper>(PlayerOwner->GetPawn());
        const bool Watching=Local && Local->InOpening();
        if (Watching) Text(TEXT("X   Skip the opening for yourself"),10,Gold);
        else if (Local && Local->bInWood)
        {
            Text(TEXT("Left click   Cut    Hold   Heavy strike"),10,Gold);
            Text(TEXT("Right click   Parry gold    Hold   Block"),10,Gold);
            Text(TEXT("Tap Shift   Dodge red    Hold   Run"),10,Gold);
            Text(TEXT("Ctrl   Lock on or off      Tab   Switch"),10,Gold);
            Text(TEXT("Run + hold attack   Ember Rush      F7   Steady camera"),10,Cream);
            Text(TEXT("Hold E   Help a friend    Hold R   Get up"),10,Cream);
            Text(TEXT("E   Return at the lantern by the stone gate"),10,Cream);
        }
        else
        {
            Text(TEXT("WASD   Move      Ctrl   Walk      Shift   Run"),10,Gold);
            Text(TEXT("Space   Jump      E or click   Gather or pet"),10,Gold);
            if (Local && !Local->bInWood) Text(TEXT("Whisperwood   Follow the wagon road to Wren's sign"),10,Cream);
        }
        Text(TEXT("F8   Screenshot and playtest note"),11,Cream,true);
        Button(TEXT("Resume"),FOnClicked::CreateUObject(this,&ACampHUD::Resume),true);
        if (Watching) Button(TEXT("Skip for me"),FOnClicked::CreateUObject(this,&ACampHUD::StoryControl,false));
        else if (State && State->Story.Day!=1 && State->Opening.Finished && Local && !Local->FitView && !Local->bInWood && !Local->Crossing() && GetNetMode()!=NM_Client)
            Button(TEXT("Replay opening in the village"),FOnClicked::CreateUObject(this,&ACampHUD::StoryControl,true));
        Button(GetNetMode()==NM_Client?TEXT("Leave for main menu"):TEXT("Save & return to menu"),
            FOnClicked::CreateUObject(this,&ACampHUD::ReturnHome));
        if (GetNetMode()==NM_ListenServer) Text(TEXT("Leaving closes camp for everyone."),11,Cream);
    }
    Panel=SNew(SBorder).BorderImage(FCoreStyle::Get().GetBrush("WhiteBrush"))
        .BorderBackgroundColor(FLinearColor(.003f,.012f,.012f,bTitle?.08f:.46f))
        .HAlign(bTitle?HAlign_Left:HAlign_Center).VAlign(VAlign_Center).Padding(FMargin(36,12))
        [SNew(SScaleBox).Stretch(EStretch::ScaleToFit).StretchDirection(EStretchDirection::DownOnly)
            [SNew(SBox).WidthOverride(338)
                [SNew(SBorder).BorderImage(FCoreStyle::Get().GetBrush("WhiteBrush"))
                    .BorderBackgroundColor(Leather).Padding(26)[Stack]]]];
    View->AddViewportWidgetContent(Panel.ToSharedRef(),50);
    PlayerOwner->bShowMouseCursor=true;
    PlayerOwner->SetInputMode(FInputModeGameAndUI().SetLockMouseToViewportBehavior(EMouseLockMode::DoNotLock)
        .SetHideCursorDuringCapture(false));
}
void ACampHUD::TogglePause()
{
    if (!PlayerOwner->GetPawn()) return;
    if (auto* Pawn=Cast<ACamper>(PlayerOwner->GetPawn()); Pawn && Pawn->bFence)
    {
        if (Pawn->Building() && Pawn->Builder.Menu) Pawn->BuildMenu(false);
        else if (Pawn->Building()) Pawn->BuildClose();
        else Pawn->bFence=false;
        return;
    }
    if (auto* Pawn=Cast<ACamper>(PlayerOwner->GetPawn()); Pawn && Pawn->bJournal) { Pawn->Journal(); return; }
    if (Panel) Resume();
    else
    {
        if (auto* Pawn=Cast<ACamper>(PlayerOwner->GetPawn()))
        {
            Pawn->StopJumping();
            Pawn->CancelBladeInput();
            Pawn->EndRun();
            Pawn->DisableInput(PlayerOwner);
        }
        PlayerOwner->SetIgnoreMoveInput(true);
        PlayerOwner->SetIgnoreLookInput(true);
        ShowPanel(false);
        CAMP_LOG(Display,TEXT("CAMP_PAUSE open"));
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
    CAMP_LOG(Display,TEXT("CAMP_PAUSE resume"));
    return FReply::Handled();
}
FReply ACampHUD::StoryControl(bool Replay)
{
    Resume();
    if (auto* Pawn=Cast<ACamper>(PlayerOwner->GetPawn()))
    {
        if (Replay) Pawn->ReplayOpening();
        else Pawn->SkipOpening();
    }
    return FReply::Handled();
}
void ACampHUD::ProfileChanged(const FText& Text)
{
    if (!StatusLine) return;
    const auto Name=Text.ToString().TrimStartAndEnd();
    FString Message;
    if (CampProfiles::MyValley()) CanVisit=CampProfiles::SelectPreview(Name,Message,false);
    else
    {
        CanVisit=CampProfiles::Practice() || CampProfiles::FSave().Inspect(Name,Message);
        if (Name.IsEmpty()) Message=TEXT("Every player has a village of their own. Finish the tutorial solo to unlock visits.");
    }
    StatusLine->SetText(FText::FromString(Message));
}

FReply ACampHUD::NextPlayer()
{
    const auto Name=NameField->GetText().ToString().TrimStartAndEnd();
    const int32 Next=1+SavedPlayers.IndexOfByPredicate([&](const auto& Saved){
        return Saved.Equals(Name,ESearchCase::IgnoreCase);
    });
    if (CampProfiles::MyValley() && SavedPlayers.Num())
        NameField->SetText(FText::FromString(SavedPlayers[Next%SavedPlayers.Num()]));
    else NameField->SetText(SavedPlayers.IsValidIndex(Next)?FText::FromString(SavedPlayers[Next]):FText::GetEmpty());
    return FReply::Handled();
}

FReply ACampHUD::StartSolo()
{
    return OpenLocal(true,true);
}

FReply ACampHUD::StartCamp(bool bHost)
{
    return OpenLocal(bHost,false);
}

FReply ACampHUD::OpenLocal(bool bHost,bool Solo)
{
    auto* Game=GetGameInstance<UCampInstance>();
    const FString Name=NameField->GetText().ToString().TrimStartAndEnd();
    FString Message;
    const bool Preview=CampProfiles::MyValley();
    const bool Allowed=Preview?CampProfiles::SelectPreview(Name,Message,true):
        CampProfiles::Valid(Name) && (Solo || CampProfiles::Practice() || CampProfiles::FSave().Inspect(Name,Message));
    if (!Allowed)
    {
        if (Preview) CAMP_LOG(Display,TEXT("MY_VALLEY locked"));
        StatusLine->SetText(FText::FromString(Message.IsEmpty()?TEXT("Use 1 to 16 letters, numbers, - or _."):Message));
        return FReply::Handled();
    }
    Game->Nickname=Name;
    Game->bJoining=!bHost;
    Game->Message.Reset();
    const FString Option=TEXT("?Camper=")+Name;
    StatusLine->SetText(FText::FromString(bHost?TEXT("Opening camp..."):TEXT("Looking for a host...")));
    if (bHost)
        UGameplayStatics::OpenLevel(this,TEXT("/Engine/Maps/Entry"),true,(Solo?TEXT("Slot=1"):TEXT("listen?Slot=1"))+Option);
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
