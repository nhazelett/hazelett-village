#include "Camp.h"
#include "CampJournal.h"
#include "TrailRules.h"
#include "Brushes/SlateDynamicImageBrush.h"
#include "Brushes/SlateRoundedBoxBrush.h"
#include "Engine/GameViewportClient.h"
#include "Framework/Application/IInputProcessor.h"
#include "Framework/Application/SlateApplication.h"
#include "GameFramework/PlayerController.h"
#include "GameFramework/PlayerState.h"
#include "ImageUtils.h"
#include "Misc/App.h"
#include "Misc/FileHelper.h"
#include "Serialization/JsonSerializer.h"
#include "Styling/CoreStyle.h"
#include "Widgets/Images/SImage.h"
#include "Widgets/Input/SButton.h"
#include "Widgets/Input/SEditableTextBox.h"
#include "Widgets/Input/SMultiLineEditableTextBox.h"
#include "Widgets/Layout/SBox.h"
#include "Widgets/Layout/SDPIScaler.h"
#include "Widgets/Layout/SScaleBox.h"
#include "Widgets/SViewport.h"
#include "Widgets/Text/STextBlock.h"

namespace
{
const TCHAR* const Priorities[]={TEXT("Blocker"),TEXT("Important"),TEXT("Normal"),TEXT("Polish")};

FString Reports()
{
#if !UE_BUILD_SHIPPING
    FString Id;
    if (ACampMode::TestWorld(Id) && FParse::Param(FCommandLine::Get(),TEXT("ReportProof")))
        return FPaths::ProjectSavedDir()/TEXT("Tests")/Id/TEXT("Reports");
#endif
    return FString(FPlatformProcess::UserSettingsDir())/TEXT("Hazelett Village/Reports");
}

struct FPlaytestFrame
{
    TSharedRef<FJsonObject> Info=MakeShared<FJsonObject>();
    FString Stamp,Context,Task,Log;
    TArray<FColor> Pixels;
    FIntVector Size=FIntVector::ZeroValue;

    void Describe(APlayerController& PC)
    {
        Stamp=FDateTime::Now().ToString(TEXT("%Y-%m-%d %H.%M.%S"));
        Log=CampJournal::Tail();
        Info->SetStringField(TEXT("time_utc"),FDateTime::UtcNow().ToIso8601());
        Info->SetStringField(TEXT("version"),FApp::GetBuildVersion());
        Info->SetStringField(TEXT("built"),FApp::GetBuildDate());
        Info->SetStringField(TEXT("executable_utc"),IFileManager::Get().GetTimeStamp(FPlatformProcess::ExecutablePath()).ToIso8601());
        Info->SetStringField(TEXT("scene"),PC.GetWorld()->GetMapName());
        Info->SetStringField(TEXT("role"),PC.GetNetMode()==NM_Client?TEXT("guest"):PC.GetNetMode()==NM_Standalone?TEXT("solo"):TEXT("host"));
        FString Session;
        if (FParse::Value(FCommandLine::Get(),TEXT("CampSession="),Session) && Session.IsNumeric())
            Info->SetStringField(TEXT("session"),Session);
        const auto* P=Cast<ACamper>(PC.GetPawn());
        Context=TEXT("Title screen");
        if (!P) return;
        Context=P->bInWood ? TEXT("Whisperwood") : TEXT("Hazelett Village");
        Info->SetNumberField(TEXT("slot"),P->Slot);
        Info->SetNumberField(TEXT("instance"),P->Slot);
        if (const auto* Player=P->GetPlayerState())
            Info->SetStringField(TEXT("display_name"),Player->GetPlayerName());
        Info->SetStringField(TEXT("area"),P->bInWood?TEXT("whisperwood"):TEXT("village"));
        Info->SetBoolField(TEXT("downed"),P->Blade.Down());
        Info->SetBoolField(TEXT("opening"),P->InOpening());
        const auto At=P->GetActorLocation();
        const auto Saved=CampRules::ToSave(TrailRules::Local({At.X,At.Y,At.Z},P->bInWood));
        TArray<TSharedPtr<FJsonValue>> Position;
        for (double Axis:{Saved.X,Saved.Y,Saved.Z}) Position.Add(MakeShared<FJsonValueNumber>(Axis));
        Info->SetArrayField(TEXT("position"),Position);
        Info->SetNumberField(TEXT("yaw"),-FMath::DegreesToRadians(P->GetActorRotation().Yaw));
        if (const auto* State=PC.GetWorld()->GetGameState<ACampState>())
        {
            const auto& Day=State->Story;
            Info->SetNumberField(TEXT("day"),Day.Day);
            Info->SetStringField(TEXT("phase"),Day.PhaseName());
            Info->SetNumberField(TEXT("players"),State->PlayerArray.Num());
            Info->SetBoolField(TEXT("in_combat"),P->Blade.Attacking() || P->Blade.Focus ||
                State->Pack.ContainsByPredicate([P](const FThorn& T){return T.Life && T.Target==P->Slot;}));
            if (Day.Day==90) Context=TEXT("Lantern practice");
            else if (Day.Page() && Day.Page()->Practice) Context=TEXT("Building practice");
            else if (Day.Day) Context+=FString::Printf(TEXT("    /    Day %d"),Day.Day);
            if (P->Slot)
                if (const auto* Mark=Day.Focus(P->Slot))
                    if (const auto* Step=FStoryBook::Get().Task(Mark->Key))
                    {
                        Info->SetStringField(TEXT("step"),Mark->Key);
                        Info->SetStringField(TEXT("mission"),Step->Mission);
                        Task=Step->Name;
                    }
        }
    }

    bool Save(const FString& Note,const FString& Priority)
    {
        Info->SetStringField(TEXT("note"),Note);
        Info->SetStringField(TEXT("priority"),Priority);
        FString Json;
        TArray64<uint8> Png;
        FImageUtils::PNGCompressImageArray(Size.X,Size.Y,Pixels,Png);
        if (Png.IsEmpty() || !FJsonSerializer::Serialize(Info,TJsonWriterFactory<>::Create(&Json))) return false;

        // The folder name is useful in Explorer without exposing anything typed.
        const FString Dir=Reports()/(Stamp+TEXT(" - ")+Priority+TEXT(" - ")+FGuid::NewGuid().ToString().Left(12));
        auto& Files=IFileManager::Get();
        if (Files.DirectoryExists(*Dir) || !Files.MakeDirectory(*Dir,true)) return false;
        auto Write=[&](const TCHAR* Name,const FString& Data)
        {
            return FFileHelper::SaveStringToFile(Data,*(Dir/Name),FFileHelper::EEncodingOptions::ForceUTF8WithoutBOM);
        };
        if (FFileHelper::SaveArrayToFile(Png,*(Dir/TEXT("screenshot.png"))) &&
            Write(TEXT("note.txt"),Note) && Write(TEXT("log.txt"),Log) && Write(TEXT("info.json"),Json))
            return true;
        // Only roll back files from this attempt. The live draft stays open.
        for (auto Name:{TEXT("screenshot.png"),TEXT("note.txt"),TEXT("log.txt"),TEXT("info.json")})
            Files.Delete(*(Dir/Name));
        Files.DeleteDirectory(*Dir);
        return false;
    }
};

FLinearColor Ink(const TCHAR* Hex) { return FLinearColor::FromSRGBColor(FColor::FromHex(Hex)); }
TSharedRef<STextBlock> Label(const FString& Line,int32 Size,FLinearColor Color,bool Bold=true)
{
    return SNew(STextBlock).Text(FText::FromString(Line)).ColorAndOpacity(Color)
        .Font(FCoreStyle::GetDefaultFontStyle(Bold?"Bold":"Regular",Size));
}
}

void ACamper::ServerSavedNote_Implementation()
{
    // This receipt has no parameters. Notes, images and logs never enter the network.
    if (auto* Host=GetWorld()->GetAuthGameMode<ACampMode>()) Host->RecordAction(this,TEXT("playtest_report_saved"));
}

class FPlaytestNotes final : public IInputProcessor, public TSharedFromThis<FPlaytestNotes>
{
    TWeakObjectPtr<APlayerController> Owner;
    TWeakObjectPtr<UGameViewportClient> View;
    TWeakObjectPtr<ACamper> Author;
    TWeakPtr<SWidget> PreviousFocus;
    TSharedPtr<SWidget> Panel,Toast;
    TSharedPtr<FSlateDynamicImageBrush> Photo;
    TSharedPtr<SMultiLineEditableTextBox> Field;
    TSharedPtr<STextBlock> Status;
    TUniquePtr<FPlaytestFrame> Frame;
    FDelegateHandle Capture;
    double Deadline=0,HideAt=0;
    friend class ACampHUD;
    TWeakPtr<SButton> Important,Submit;
    int32 Priority=2;
    bool HadCursor=false;

    void HideToast()
    {
        if (Toast && View.IsValid()) View->RemoveViewportWidgetContent(Toast.ToSharedRef());
        Toast.Reset();
    }

    void Notify(const TCHAR* Message)
    {
        HideToast();
        if (!View.IsValid()) return;
        Toast=SNew(SBox).Visibility(EVisibility::HitTestInvisible).HAlign(HAlign_Center).VAlign(VAlign_Top).Padding(0,48)
            [SNew(SBorder).Padding(16,10).BorderImage(FCoreStyle::Get().GetBrush("WhiteBrush"))
                .BorderBackgroundColor(Ink(TEXT("143731")))[Label(Message,14,Ink(TEXT("FFE1A4")))]];
        View->AddViewportWidgetContent(Toast.ToSharedRef(),101);
        HideAt=FPlatformTime::Seconds()+3.;
    }

    void Finish()
    {
        UGameViewportClient::OnViewportRendered().Remove(Capture);
        Capture.Reset();
        if (Panel && View.IsValid()) View->RemoveViewportWidgetContent(Panel.ToSharedRef());
        if (Panel && Owner.IsValid() && View.IsValid() && FSlateApplication::IsInitialized())
        {
            Owner->bShowMouseCursor=HadCursor;
            Owner->FlushPressedKeys();
            if (Author.IsValid() && Author->SwordEditor)
                Owner->SetInputMode(FInputModeUIOnly().SetWidgetToFocus(Author->SwordField));
            else if (HadCursor)
                Owner->SetInputMode(FInputModeGameAndUI().SetLockMouseToViewportBehavior(EMouseLockMode::DoNotLock)
                    .SetHideCursorDuringCapture(false).SetWidgetToFocus(PreviousFocus.Pin()));
            else Owner->SetInputMode(FInputModeGameOnly());
        }
        if (Author.IsValid()) Author->bTakingNote=false;
        Author.Reset();
        Field.Reset();
        Status.Reset();
        Panel.Reset();
        Photo.Reset();
        Frame.Reset();
    }

    FReply Save()
    {
        if (Frame && Field)
        {
            if (Frame->Save(Field->GetText().ToString().TrimStartAndEnd(),Priorities[Priority]))
            {
                if (Author.IsValid() && Author->Slot) Author->ServerSavedNote();
                Finish();
                Notify(TEXT("Playtest note and screenshot saved to Reports"));
            }
            else Status->SetText(FText::FromString(TEXT("Could not save. Check disk space and access, then try again.")));
        }
        return FReply::Handled();
    }

    void Show();
    void OnFrame(FViewport* Drawn)
    {
        if (!View.IsValid() || Drawn!=View->Viewport || !Owner.IsValid()) return;
        UGameViewportClient::OnViewportRendered().Remove(Capture);
        Capture.Reset();
        // The game canvas has flushed, including the HUD. Read only this
        // viewport, before adding any note widgets or writing anything to disk.
        auto Widget=View->GetGameViewportWidget();
        Frame=MakeUnique<FPlaytestFrame>();
        if (!Widget || !FSlateApplication::Get().TakeScreenshot(Widget.ToSharedRef(),Frame->Pixels,Frame->Size))
        {
            Frame.Reset();
            Notify(TEXT("Could not capture the game. Press F8 to try again."));
            return;
        }
        Frame->Describe(*Owner.Get());
        for (auto& Pixel:Frame->Pixels) Pixel.A=255;
        HadCursor=Owner->bShowMouseCursor;
        PreviousFocus=FSlateApplication::Get().GetKeyboardFocusedWidget();
        Author=Cast<ACamper>(Owner->GetPawn());
        if (Author.IsValid())
        {
            Author->bTakingNote=true;
            if (!HadCursor)
            {
                Author->CancelBladeInput();
                Author->StopJumping();
                Author->EndWalk();
                Author->EndRun();
                Author->StoryUp();
                Author->Locked.Reset();
            }
        }
        Owner->FlushPressedKeys();
        Show();
    }

public:
    explicit FPlaytestNotes(APlayerController* PC) : Owner(PC), View(PC->GetWorld()->GetGameViewport()) {}
    void Shutdown() { Finish(); HideToast(); }
    void Tick(float,FSlateApplication&,TSharedRef<ICursor>) override
    {
        if (Toast && FPlatformTime::Seconds()>=HideAt) HideToast();
        if (Capture.IsValid() && FPlatformTime::Seconds()>=Deadline)
        {
            Finish();
            Notify(TEXT("Could not capture the game. Press F8 to try again."));
        }
    }
    bool HandleKeyDownEvent(FSlateApplication& App,const FKeyEvent& Event) override
    {
        if (!Owner.IsValid() || !View.IsValid()) return false;
#if WITH_EDITOR
        auto Widget=View->GetGameViewportWidget();
        if (GIsEditor && (!Widget || (!Widget->HasKeyboardFocus() && !Widget->HasFocusedDescendants()))) return false;
#endif
        auto Key=Event.GetKey();
        if (Key==EKeys::F8 || ((Panel || Capture.IsValid()) && Key==EKeys::Escape))
        {
            if (!Event.IsRepeat())
            {
                if (Panel || Capture.IsValid()) Finish();
                else
                {
                    HideToast();
                    Deadline=FPlatformTime::Seconds()+4.;
                    Capture=UGameViewportClient::OnViewportRendered().AddSP(this,&FPlaytestNotes::OnFrame);
                }
            }
            return true;
        }
        if (Panel && Key==EKeys::Enter && Event.IsControlDown())
        {
            if (!Event.IsRepeat()) Save();
            return true;
        }
        if (!Panel && !Capture.IsValid())
            if (auto* Local=Cast<ACamper>(Owner->GetPawn())) return Local->LessonKey(Key,Event.IsRepeat());
        return false;
    }

    bool HandleMouseButtonDownEvent(FSlateApplication& App,const FPointerEvent& Event) override
    {
        if (!Owner.IsValid() || !View.IsValid() || Panel || Capture.IsValid()) return false;
#if WITH_EDITOR
        auto Widget=View->GetGameViewportWidget();
        if (GIsEditor && (!Widget || (!Widget->HasKeyboardFocus() && !Widget->HasFocusedDescendants()))) return false;
#endif
        if (auto* Local=Cast<ACamper>(Owner->GetPawn())) return Local->LessonKey(Event.GetEffectingButton());
        return false;
    }
};

void ACampHUD::StartNotes()
{
    if (!FSlateApplication::IsInitialized() || !PlayerOwner || !PlayerOwner->IsLocalController()) return;
    PlaytestNotes=MakeShared<FPlaytestNotes>(PlayerOwner);
    FSlateApplication::Get().RegisterInputPreProcessor(PlaytestNotes);
}

void ACampHUD::StopNotes()
{
    if (!PlaytestNotes) return;
    if (FSlateApplication::IsInitialized()) FSlateApplication::Get().UnregisterInputPreProcessor(PlaytestNotes);
    PlaytestNotes->Shutdown();
    PlaytestNotes.Reset();
}

void FPlaytestNotes::Show()
{
    const auto Cream=Ink(TEXT("FFF4DA")),Gold=Ink(TEXT("FFCA78")),Pine=Ink(TEXT("102D2A")),Muted=Ink(TEXT("BEDAD0"));
    static const FSlateRoundedBoxBrush Card(Ink(TEXT("143633")),14.f);
    static const FSlateRoundedBoxBrush Line(Ink(TEXT("45736A")),1.f);
    static const FButtonStyle Action=FButtonStyle().SetNormal(FSlateRoundedBoxBrush(Ink(TEXT("FFCA78")),6.f))
        .SetHovered(FSlateRoundedBoxBrush(Ink(TEXT("FFE3AA")),6.f)).SetPressed(FSlateRoundedBoxBrush(Ink(TEXT("E5A354")),6.f));
    static const FButtonStyle Secondary=FButtonStyle().SetNormal(FSlateRoundedBoxBrush(Ink(TEXT("2A514C")),6.f))
        .SetHovered(FSlateRoundedBoxBrush(Ink(TEXT("437368")),6.f)).SetPressed(FSlateRoundedBoxBrush(Ink(TEXT("214740")),6.f));

    TArray<uint8> Raw;
    Raw.Append(reinterpret_cast<const uint8*>(Frame->Pixels.GetData()),Frame->Pixels.Num()*sizeof(FColor));
    Photo=FSlateDynamicImageBrush::CreateWithImageData(FName(*FGuid::NewGuid().ToString()),
        FVector2f(Frame->Size.X,Frame->Size.Y),Raw);
    auto Left=SNew(SVerticalBox);
    Left->AddSlot().AutoHeight().Padding(0,0,0,14)[Label(TEXT("Your screenshot"),14,Gold)];
    if (Photo)
        Left->AddSlot().AutoHeight()
        [SNew(SBox).WidthOverride(352).HeightOverride(198)
            [SNew(SScaleBox).Stretch(EStretch::ScaleToFit)[SNew(SImage).Image(Photo.Get())]]];
    Left->AddSlot().AutoHeight().Padding(0,15,0,4)[Label(Frame->Context,15,Cream)];
    Left->AddSlot().AutoHeight()[SNew(STextBlock).Text(FText::FromString(Frame->Task)).ColorAndOpacity(Muted)
        .Font(FCoreStyle::GetDefaultFontStyle("Regular",12)).WrapTextAt(352)];
    Left->AddSlot().FillHeight(1);
    Left->AddSlot().AutoHeight().HAlign(HAlign_Left)
    [SNew(SButton).ButtonStyle(&Secondary).ContentPadding(FMargin(15,8)).IsFocusable(false)
        .OnClicked_Lambda([this]()
        {
            const FString Folder=FPaths::ConvertRelativePathToFull(Reports());
            if (IFileManager::Get().MakeDirectory(*Folder,true)) FPlatformProcess::ExploreFolder(*Folder);
            else Status->SetText(FText::FromString(TEXT("Could not open Reports. Check folder access.")));
            return FReply::Handled();
        })[Label(TEXT("Open reports"),12,Cream)]];

    static const FButtonStyle Option=FButtonStyle().SetNormal(FSlateRoundedBoxBrush(FLinearColor::White,6.f))
        .SetHovered(FSlateRoundedBoxBrush(FLinearColor(.88f,.88f,.88f,1),6.f))
        .SetPressed(FSlateRoundedBoxBrush(FLinearColor(.72f,.72f,.72f,1),6.f));
    TSharedPtr<SButton> Choice,SaveButton;
    auto Choices=SNew(SHorizontalBox);
    Priority=2;
    for (int32 I=0;I<UE_ARRAY_COUNT(Priorities);++I)
    {
        Choices->AddSlot().FillWidth(1).Padding(0,0,I==3?0:6,0)
        [SAssignNew(Choice,SButton).ButtonStyle(&Option).HAlign(HAlign_Center).IsFocusable(false)
            .ContentPadding(FMargin(3,8))
            .ButtonColorAndOpacity_Lambda([this,I,Gold](){return Priority==I?Gold:Ink(TEXT("2A514C"));})
            .OnClicked_Lambda([this,I](){Priority=I; return FReply::Handled().SetUserFocus(Field.ToSharedRef());})
            [SNew(STextBlock).Text(FText::FromString(Priorities[I])).Font(FCoreStyle::GetDefaultFontStyle("Bold",12))
                .ColorAndOpacity_Lambda([this,I,Pine,Cream](){return FSlateColor(Priority==I?Pine:Cream);})]];
        if (I==1) Important=Choice;
    }
    auto Right=SNew(SVerticalBox);
    Right->AddSlot().AutoHeight().Padding(0,0,0,12)[Label(TEXT("Playtest note"),23,Cream)];
    Right->AddSlot().AutoHeight().Padding(0,0,0,6)[Label(TEXT("What would you like fixed?"),13,Gold)];
    Right->AddSlot().FillHeight(1)
        [SAssignNew(Field,SMultiLineEditableTextBox).AutoWrapText(true).Padding(10)
            .Font(FCoreStyle::GetDefaultFontStyle("Regular",14))
            .HintText(FText::FromString(TEXT("What happened, and what did you expect?")))];
    Right->AddSlot().AutoHeight().Padding(0,14,0,7)[Label(TEXT("Priority"),13,Gold)];
    Right->AddSlot().AutoHeight()[Choices];
    Right->AddSlot().AutoHeight().Padding(0,12,0,13)
        [SAssignNew(Status,STextBlock).Font(FCoreStyle::GetDefaultFontStyle("Regular",11)).ColorAndOpacity(Muted)
            .WrapTextAt(452).Text(FText::FromString(TEXT("Saved only on this PC. The world keeps running.")))];
    Right->AddSlot().AutoHeight()
        [SNew(SHorizontalBox)
            +SHorizontalBox::Slot().AutoWidth()
                [SNew(SButton).ButtonStyle(&Secondary).ContentPadding(FMargin(15,8))
                    .OnClicked_Lambda([this](){Finish(); return FReply::Handled();})[Label(TEXT("Cancel    Esc"),12,Cream)]]
            +SHorizontalBox::Slot().FillWidth(1)
            +SHorizontalBox::Slot().AutoWidth()
                [SAssignNew(SaveButton,SButton).ButtonStyle(&Action).ContentPadding(FMargin(17,8)).OnClicked_Lambda([this](){return Save();})
                    [Label(TEXT("Save note    Ctrl + Enter"),12,Pine)]]];

    Submit=SaveButton;
    Panel=SNew(SBorder).BorderImage(FCoreStyle::Get().GetBrush("WhiteBrush"))
        .BorderBackgroundColor(FLinearColor(.002f,.008f,.008f,.68f)).HAlign(HAlign_Center).VAlign(VAlign_Center).Padding(18)
        .OnMouseButtonDown_Lambda([this](const FGeometry&,const FPointerEvent&){return FReply::Handled().SetUserFocus(Field.ToSharedRef());})
        [SNew(SScaleBox).Stretch(EStretch::ScaleToFit).StretchDirection(EStretchDirection::DownOnly)
            [SNew(SDPIScaler).DPIScale(1.32f)
            [SNew(SBorder).BorderImage(&Card).Padding(28)
                [SNew(SBox).HeightOverride(382)
                    [SNew(SHorizontalBox)
                        +SHorizontalBox::Slot().AutoWidth()[SNew(SBox).WidthOverride(352)[Left]]
                        +SHorizontalBox::Slot().AutoWidth().Padding(24,0)[SNew(SBox).WidthOverride(1)[SNew(SImage).Image(&Line)]]
                        +SHorizontalBox::Slot().AutoWidth()[SNew(SBox).WidthOverride(452)[Right]]]]]]];
    View->AddViewportWidgetContent(Panel.ToSharedRef(),100);
    Owner->bShowMouseCursor=true;
    Owner->SetInputMode(FInputModeUIOnly().SetWidgetToFocus(Field));
}

#if !UE_BUILD_SHIPPING
void ACampHUD::ReportProof(const FString& Op)
{
    if (!PlaytestNotes || !FParse::Param(FCommandLine::Get(),TEXT("ReportProof"))) return;
    auto& Slate=FSlateApplication::Get();
    auto Key=[&](FKey K,bool Ctrl=false,bool Repeat=false)
    {
        FKeyEvent Event(K,FModifierKeysState(false,false,Ctrl,false,false,false,false,false,false),0,Repeat,0,0);
        Slate.ProcessKeyDownEvent(Event);
        Slate.ProcessKeyUpEvent(Event);
    };
    if (Op==TEXT("open")) Key(EKeys::F8);
    if (Op==TEXT("repeat")) Key(EKeys::F8,false,true);
    if (Op==TEXT("escape")) Key(EKeys::Escape);
    if (Op==TEXT("name"))
        if (auto* Player=PlayerOwner?Cast<ACamper>(PlayerOwner->GetPawn()):nullptr) Player->NameSword();
    if (Op==TEXT("space")) Key(EKeys::SpaceBar);
    if (Op==TEXT("enter")) Key(EKeys::Enter);
    if (Op==TEXT("startwalk")) Slate.ProcessKeyDownEvent(FKeyEvent(EKeys::W,{},0,false,0,0));
    if (Op==TEXT("stopwalk")) Slate.ProcessKeyUpEvent(FKeyEvent(EKeys::W,{},0,false,0,0));
    if (Op==TEXT("letter")) Slate.ProcessKeyCharEvent(FCharacterEvent('A',{},0,false));
    if (Op==TEXT("type"))
    {
        for (FKey K:{EKeys::W,EKeys::F,EKeys::J,EKeys::E,EKeys::R,EKeys::One}) Key(K);
        for (TCHAR C:FString(TEXT("  Private \u2014 caf\u00e9"))) Slate.ProcessKeyCharEvent(FCharacterEvent(C,{},0,false));
        Key(EKeys::Enter);
        for (TCHAR C:FString(TEXT("Second line  "))) Slate.ProcessKeyCharEvent(FCharacterEvent(C,{},0,false));
    }
    if (Op==TEXT("important") && PlaytestNotes->Important.IsValid()) PlaytestNotes->Important.Pin()->SimulateClick();
    if (Op==TEXT("click") && PlaytestNotes->Submit.IsValid()) PlaytestNotes->Submit.Pin()->SimulateClick();
    if (Op==TEXT("save")) Key(EKeys::Enter,true);
    if (Op==TEXT("journal")) Key(EKeys::J);
    if (Op==TEXT("state"))
    {
        auto* P=Cast<ACamper>(PlayerOwner->GetPawn());
        UE_LOG(LogTemp,Display,TEXT("REPORT_STATE open=%d focus=%d menu=%d cursor=%d move=%d journal=%d length=%d"),
            int(PlaytestNotes->Panel.IsValid()),int(PlaytestNotes->Field && PlaytestNotes->Field->HasFocusedDescendants()),
            int(Panel.IsValid()),int(PlayerOwner->bShowMouseCursor),
            int(P && P->InputEnabled() && !PlayerOwner->IsMoveInputIgnored() && !PlaytestNotes->View->IgnoreInput()),
            int(P && P->bJournal),PlaytestNotes->Field ? PlaytestNotes->Field->GetText().ToString().Len() : 0);
    }
}
#endif
