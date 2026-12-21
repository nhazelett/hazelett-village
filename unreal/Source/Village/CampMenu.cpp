#include "Camp.h"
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

void ACamper::NameSword()
{
    auto* View=GetWorld()->GetGameViewport();
    auto* PC=Cast<APlayerController>(GetController());
    const auto* State=GetWorld()->GetGameState<ACampState>();
    if (!View || !PC || PC->bShowMouseCursor || !State || !State->Story.HasHunt() ||
        SwordEditor || Crossing() || InOpening() || bFence || bJournal || Blade.Down()) return;
    const auto& A=State->Story.Hunt.For(Slot);
    if (A.Owner.IsEmpty()) return;
    CancelBladeInput();
    SwordEditor=SNew(SBox).HAlign(HAlign_Center).VAlign(VAlign_Center)
    [
        SNew(SBorder).Padding(24).BorderImage(FCoreStyle::Get().GetBrush("WhiteBrush")).BorderBackgroundColor(Ink(TEXT("193331")))
        [
            SNew(SVerticalBox)
            +SVerticalBox::Slot().AutoHeight().Padding(0,0,0,14)
            [ SNew(STextBlock).Text(FText::FromString(A.Owner+TEXT("  /  Name your sword"))).Font(FCoreStyle::GetDefaultFontStyle("Bold",20)) ]
            +SVerticalBox::Slot().AutoHeight()
            [
                SAssignNew(SwordField,SEditableTextBox).Text(FText::FromString(A.Sword))
                .HintText(FText::FromString(TEXT("Iron sword"))).SelectAllTextWhenFocused(true)
                .Font(FCoreStyle::GetDefaultFontStyle("Regular",18)).RevertTextOnEscape(true)
                .OnTextCommitted_Lambda([Weak=TWeakObjectPtr<ACamper>(this)](const FText& Text,ETextCommit::Type Type)
                {
                    auto* P=Weak.Get();
                    if (!P || !P->SwordEditor || P->bTakingNote) return;
                    auto Widget=MoveTemp(P->SwordEditor);
                    P->SwordField.Reset();
                    if (auto* V=P->GetWorld()->GetGameViewport()) V->RemoveViewportWidgetContent(Widget.ToSharedRef());
                    if (auto* C=Cast<APlayerController>(P->GetController()))
                    {
                        C->bShowMouseCursor=false;
                        C->SetInputMode(FInputModeGameOnly());
                        if (Type==ETextCommit::OnEnter)
                        {
                            const FString Name=Text.ToString().TrimStartAndEnd();
                            if (FHunt::CleanName(Name)) P->SendHunt(HuntAction::Rename,Name);
                            else P->ClientNote(TEXT("Use up to 24 letters, numbers, spaces, apostrophes or dashes."));
                        }
                    }
                })
            ]
            +SVerticalBox::Slot().AutoHeight().Padding(0,12,0,0)
            [ SNew(STextBlock).Text(FText::FromString(TEXT("Enter   save     /     Leave blank to keep the original name."))) ]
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
        // Shipping starts at the default map. Request a numbered seat once
        // through the same local travel path as the menu, never on return.
        int32 Seat=0;
        if (!Game->bUsedLocalSeat && FParse::Value(FCommandLine::Get(),TEXT("CampSeat="),Seat)
            && CampRules::ValidSlot(Seat))
        {
            Game->bUsedLocalSeat=true;
            GetWorldTimerManager().SetTimerForNextTick(FTimerDelegate::CreateWeakLambda(this,[this,Seat](){
                OpenLocal(Seat==1,Seat);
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
    Text(TEXT("C A M P F I R E     /     L O C A L"),10,Gold,true);
    Text(bTitle?TEXT("Hazelett Village"):TEXT("Camp menu"),24,Cream,true);
    if (bTitle)
    {
        Text(TEXT("Your name"),12,Cream);
        Stack->AddSlot().AutoHeight().Padding(0,0,0,10)
        [SAssignNew(NameField,SEditableTextBox).Text(FText::FromString(Game->Nickname))
            .HintText(FText::FromString(TEXT("Use saved name"))).Padding(FMargin(10,8))
            .Font(FCoreStyle::GetDefaultFontStyle("Regular",14))];
        Button(TEXT("Host camp"),FOnClicked::CreateUObject(this,&ACampHUD::StartCamp,true),true);
        Button(TEXT("Join on this PC"),FOnClicked::CreateUObject(this,&ACampHUD::StartCamp,false));
        Button(TEXT("Quit game"),FOnClicked::CreateUObject(this,&ACampHUD::Quit));
        Stack->AddSlot().AutoHeight().Padding(0,8,0,0)
        [SAssignNew(StatusLine,STextBlock).Text(FText::FromString(Game->Message))
            .WrapTextAt(280).ColorAndOpacity(Gold).Font(FCoreStyle::GetDefaultFontStyle("Regular",11))];
    }
    else
    {
        Text(TEXT("The world keeps running."),12,Cream);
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
    if (auto* Pawn=Cast<ACamper>(PlayerOwner->GetPawn()); Pawn && Pawn->bFence) { Pawn->bFence=false; return; }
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
FReply ACampHUD::StartCamp(bool bHost)
{
    return OpenLocal(bHost,0);
}

FReply ACampHUD::OpenLocal(bool bHost,int32 Seat)
{
    auto* Game=GetGameInstance<UCampInstance>();
    const FString Name=Seat ? FString() : NameField->GetText().ToString().TrimStartAndEnd();
    bool Valid=Name.Len()<=16;
    for (TCHAR Ch:Name) Valid &= FChar::IsAlnum(Ch) || Ch=='-' || Ch=='_';
    if (!Valid)
    {
        StatusLine->SetText(FText::FromString(TEXT("Use up to 16 letters, numbers, - or _.")));
        return FReply::Handled();
    }
    Game->Nickname=Name;
    Game->bJoining=!bHost;
    Game->Message.Reset();
    const FString Option=Seat>1 ? FString::Printf(TEXT("?Slot=%d"),Seat)
        : Name.IsEmpty() ? FString() : TEXT("?Camper=")+Name;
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
