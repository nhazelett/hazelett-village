#include "Camp.h"
#include "CampSpeech.h"
#include "Homecoming.h"
#include "Engine/World.h"
#include "Engine/SkeletalMesh.h"
#include "Components/PoseableMeshComponent.h"
#include "HAL/FileManager.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"
#include "Engine/Canvas.h"
#include "Engine/Engine.h"
#include "CanvasItem.h"
#include "Fonts/FontMeasure.h"
#include "Framework/Application/SlateApplication.h"
#include "Engine/Font.h"

namespace
{
enum class ESpeaker { Clem, Bramble, Barnaby, Baxter, Music };
struct FLine
{
    double In,Out;
    ESpeaker Who;
};

// The shots own timing and speakers. The host supplies one complete script.
// The same intervals drive the captions and the speaking poses.
const FLine Lines[]={
    {0.39,3.28,ESpeaker::Bramble},
    {9.,10.53,ESpeaker::Bramble},
    {11.18,12.72,ESpeaker::Clem},
    {12.72,15.26,ESpeaker::Clem},
    {15.26,17.17,ESpeaker::Clem},
    {17.23,19.4,ESpeaker::Bramble},
    {19.47,23.17,ESpeaker::Clem},
    {23.17,25.27,ESpeaker::Clem},
    {25.31,27.65,ESpeaker::Clem},
    {27.65,30.88,ESpeaker::Clem},
    {30.9,34.74,ESpeaker::Clem},
    {34.74,37.52,ESpeaker::Clem},
    {37.6,41.94,ESpeaker::Music},
    {42.04,46.43,ESpeaker::Bramble},
    {57.83,59.05,ESpeaker::Barnaby},
    {59.05,60.73,ESpeaker::Barnaby},
    {60.79,62.06,ESpeaker::Baxter},
    {62.08,63.37,ESpeaker::Barnaby},
    {63.4,65.54,ESpeaker::Barnaby},
    {65.54,69.21,ESpeaker::Barnaby},
    {69.28,70.8,ESpeaker::Barnaby},
    {70.8,75.19,ESpeaker::Barnaby},
    {75.23,78.82,ESpeaker::Barnaby},
    {78.82,81.58,ESpeaker::Barnaby},
    {81.61,83.43,ESpeaker::Barnaby},
    {83.46,87.66,ESpeaker::Barnaby},
    {87.72,89.18,ESpeaker::Barnaby},
    {89.18,92.46,ESpeaker::Barnaby},
    // Start the note while the pen is on the book. The next close-up at
    // 101.13 opens the longer invitation without delaying the final fade.
    {92.58,95.54,ESpeaker::Barnaby},
    {95.7,97.48,ESpeaker::Barnaby},
    {97.53,99.12,ESpeaker::Barnaby},
    {99.12,101.13,ESpeaker::Barnaby},
    {101.13,105.45,ESpeaker::Barnaby},
    {105.57,108.2,ESpeaker::Barnaby},
    {108.23,110.42,ESpeaker::Barnaby},
    {110.42,114.1,ESpeaker::Barnaby},
    {114.1,117.42,ESpeaker::Barnaby},
    {117.46,119.13,ESpeaker::Barnaby},
    {119.13,122.28,ESpeaker::Barnaby},
    {122.28,123.58,ESpeaker::Barnaby},
    {123.58,126.61,ESpeaker::Barnaby}
};

// Return the first broken row, -1 for a missing file, or -2 for the old export.
// Do not mix words from two drafts, even briefly on a replay.
int32 ReadScript(const FString& File,TArray<FString>& Words,FString& Source)
{
    const int64 Bytes=IFileManager::Get().FileSize(*File);
    if (Bytes<0) return -1;
    if (Bytes>32768 || !FFileHelper::LoadFileToString(Source,*File)) return 1;
    TArray<FString> Rows,Parsed;
    Source.ParseIntoArrayLines(Rows,true);
    for (FString& Row:Rows)
    {
        Row.TrimStartAndEndInline();
        if (Row.IsEmpty() || Row.StartsWith(TEXT("#"))) continue;
        const int32 Number=Parsed.Num()+1;
        FString Label,Text;
        if (Number>int32(UE_ARRAY_COUNT(Lines)) || !Row.StartsWith(FString::Printf(TEXT("%02d "),Number)) ||
            !Row.Split(TEXT("|"),&Label,&Text)) return Number;
        Text.TrimStartAndEndInline();
        if (Text.IsEmpty() || Text.Len()>112 || Text.Contains(TEXT("|"))) return Number;
        for (const auto C:Text) if (C<32) return Number;
        Parsed.Add(MoveTemp(Text));
    }
    if (Parsed.Num()!=int32(UE_ARRAY_COUNT(Lines))) return Parsed.Num()+1;
    if (Homecoming::Fingerprint(Parsed)==Homecoming::Retired) return -2;
    Words=MoveTemp(Parsed);
    return 0;
}
}

void FCampOpening::ReadLines()
{
    Words.Reset();
    FString Folder=FPaths::ProjectSavedDir(),Test,Source;
    const bool Isolated=ACampMode::TestWorld(Test);
    if (Isolated) Folder=Folder/TEXT("Tests")/Test;
    const FString Local=Folder/TEXT("Homecoming.txt");
    const FString Draft=FPaths::ProjectDir()/TEXT("Homecoming.txt");
    const FString Backup=Folder/TEXT("Homecoming.last-good");
    // Test worlds may explicitly supply lines. Ordinary isolated play uses
    // the very same editable file as the main menu and the film capture.
    const bool Override=Isolated && IFileManager::Get().FileExists(*Local);
    BadLine=ReadScript(Override?Local:Draft,Words,Source);
    if (!BadLine)
    {
        // Save only validated text. An interrupted write leaves the old copy intact.
        const FString Tmp=Backup+TEXT(".tmp");
        if (FFileHelper::SaveStringToFile(Source,*Tmp,FFileHelper::EEncodingOptions::ForceUTF8))
            IFileManager::Get().Move(*Backup,*Tmp,true);
        return;
    }
    if (ReadScript(Backup,Words,Source)==0 ||
        (Override && ReadScript(Draft,Words,Source)==0) ||
        ReadScript(FPaths::ProjectDir()/TEXT("World/Homecoming.recovery"),Words,Source)==0 ||
        ReadScript(FPaths::ProjectContentDir()/TEXT("Firelight/Tracks/Homecoming.txt"),Words,Source)==0) return;
    UE_LOG(LogTemp,Warning,TEXT("Homecoming has no complete script. Captions unavailable."));
}

namespace
{
const TCHAR* LineText(const FCampOpening& Script,int I)
{
    if (Script.Words.Num()!=int32(UE_ARRAY_COUNT(Lines))) return TEXT("");
    const TCHAR* Text=*Script.Words[I];
    return FCString::Stricmp(Text,TEXT("[pause]"))==0 ? TEXT("") : Text;
}
void PoseMouth(FCampPerformer& Player,CampSpeech::Shape Cue,float Smile)
{
    auto* Body=Player.Body;
    auto* Mesh=Body?Cast<USkeletalMesh>(Body->GetSkinnedAsset()):nullptr;
    if (!Mesh || Mesh->GetMorphTargets().IsEmpty()) return;
    Body->ActiveMorphTargets.Reset();
    Body->MorphTargetWeights.SetNumZeroed(Mesh->GetMorphTargets().Num());
    auto Set=[&](FName Name,float Value)
    {
        int32 I;
        if (auto* Shape=Mesh->FindMorphTargetAndIndex(Name,I))
        {
            Body->MorphTargetWeights[I]=FMath::Clamp(Value,0.f,1.f);
            if (Value>.001f) Body->ActiveMorphTargets.Add(Shape,I);
        }
    };
    Set(TEXT("SayJaw"),Cue.Jaw);
    Set(TEXT("SayRound"),Cue.Round);
    Set(TEXT("SayWide"),Cue.Wide);
    Set(TEXT("SayPress"),Cue.Press);
    Set(TEXT("SayTongue"),Cue.Tongue);
    Set(TEXT("SaySmile"),Smile*(1.f-.83f*Cue.Round));
    Body->MarkRenderDynamicDataDirty();
}
}

void FCampPerformer::Say(const FString& Words,double Seconds)
{
    const double Length=FMath::Max(1.2,Words.Len()*.057);
    PoseMouth(*this,Words.IsEmpty() || Seconds>=Length?CampSpeech::Shape{}:
        CampSpeech::At(*Words,FMath::Clamp(Seconds/Length,0.,1.)),Words.IsEmpty()?0.f:.17f);
}

float FCampChapter::Dialogue(ACampState& State,double T)
{
    using CampSpeech::Shape;
    Shape Voice;
    ESpeaker Who=ESpeaker::Music;
    for (int I=0;I<int32(UE_ARRAY_COUNT(Lines));++I)
    {
        const auto& Line=Lines[I];
        if (T<Line.In || T>=Line.Out) continue;
        Who=Line.Who;
        Voice=CampSpeech::At(LineText(State.Opening,I),(T-Line.In)/(Line.Out-Line.In));
        break;
    }
    // Both performers return to their neutral rest on a skip or handover.
    auto& Players=State.Concert.Players;
    const float Warmth=T<0 ? 0.f : .19f;
    PoseMouth(Mayor,Who==ESpeaker::Barnaby ? Voice : Shape{},Warmth);
    PoseMouth(Players[0],Who==ESpeaker::Clem ? Voice : Shape{},Warmth);
    PoseMouth(Players[1],Who==ESpeaker::Bramble ? Voice : Shape{},Warmth);
    if (auto* Skin=Cast<UMaterialInstanceDynamic>(Mayor.Body->GetMaterial(0)))
        Skin->SetScalarParameterValue(TEXT("Rounded"),Who==ESpeaker::Barnaby?Voice.Round:0.f);
    if (T<57.83) return -1.f; // Preserve the mayor's breathing while asleep.
    const float Open=Who==ESpeaker::Barnaby?Voice.Jaw:0.f;
    auto& Face=*Mayor.Body;
    const auto& Rig=Face.GetSkinnedAsset()->GetRefSkeleton();
    const auto& Bind=Rig.GetRefBonePose();
    const auto Head=Mayor.Take.At(Mayor.Take.Find(TEXT("Head")),T);
    // The moustache and chin are separate joints. Drive their offsets in
    // head space so a nod, a moving camera and a changed line stay in sync.
    auto Move=[&](FName Joint,FVector Delta,double Angle)
    {
        const int I=Rig.FindBoneIndex(Joint);
        if (I<=0 || !Face.BoneSpaceTransforms.IsValidIndex(I)) return;
        const FTransform Base=Bind[I]*Bind[0];
        FTransform Relative=Base;
        Relative.AddToTranslation(Delta*Open);
        Relative.SetRotation(FQuat(FVector::ForwardVector,-Angle*Open)*Base.GetRotation());
        Face.BoneSpaceTransforms[I]=Relative*Head*Bind[0].Inverse();
    };
    Move(TEXT("Bone_034"),FVector(0,0,-.4),.025);
    Move(TEXT("Bone_033"),FVector(0,.2,-1.6),.127);
    Face.MarkRefreshTransformDirty();
    return Open;
}

void ACampHUD::DrawOpening(double Seconds)
{
    const auto* Current=GetWorld()->GetGameState<ACampState>();
    if (!Current) return;
    const auto& Script=Current->Opening;
    const float W=Canvas->SizeX,Ht=Canvas->SizeY;
    const float Unit=FMath::Min(W/1024.f,Ht/576.f);
    const auto Ink=FLinearColor(.003f,.006f,.007f,1.f);
    const auto Gold=FLinearColor(1,.637f,.237f);
    auto Caption=[&](const FString& Text,float X,float Y,float Px,FLinearColor Color,float Max)
    {
        auto Measure=FSlateApplication::Get().GetRenderer()->GetFontMeasureService();
        const FSlateFontInfo Font(GEngine->GetLargeFont(),FMath::Max(8,FMath::RoundToInt(Px*.648f*Unit)),Px>=22?"Regular":"Bold");
        const auto Size=Measure->Measure(Text,Font);
        const float Scale=FMath::Min(1.f,Max/FMath::Max(1.f,float(Size.X)));
        const FVector2D Pos(FMath::RoundToInt(X-Size.X*.5*Scale),FMath::RoundToInt(Y-Size.Y*.5*Scale));
        FCanvasTextItem Label(Pos,FText::FromString(Text),Font,Color);
        Label.Scale=FVector2D(Scale,Scale);
        Label.EnableShadow(Ink,FVector2D(Unit,Unit));
        Canvas->DrawItem(Label);
        return float(Size.X)*Scale;
    };
    DrawRect(Ink,0,0,W,Ht*.048f);
    DrawRect(Ink,0,Ht*.954f,W,Ht*.046f);
    bool Film=false;
#if !UE_BUILD_SHIPPING
    Film=FParse::Param(FCommandLine::Get(),TEXT("IntroReview"));
#endif
    if (!Film) Caption(TEXT("X    Skip"),W-49*Unit,Ht*.023f,14,Gold,96*Unit);
    if (Script.BadLine && Seconds<6.)
    {
        const FString Note=Script.Words.IsEmpty()?TEXT("Please restore the 41 lines of Homecoming.txt."):
            Script.BadLine>0?FString::Printf(TEXT("Check line %02d in Homecoming.txt. Using a saved copy."),Script.BadLine):
            FString(TEXT("Using a saved copy of Homecoming.txt."));
        Caption(Note,W*.5f,Ht*.023f,14,Gold,W*.73f);
    }
    for (int I=0;I<int32(UE_ARRAY_COUNT(Lines));++I)
    {
        const auto& L=Lines[I];
        if (Seconds<L.In || Seconds>=L.Out) continue;
        const FString Text=LineText(Script,I);
        if (Text.IsEmpty()) break;
        const int32 Start=FMath::FloorToInt(Ht*.7f);
        const int32 Bottom=FMath::CeilToInt(Ht*.954f);
        for (int32 Y=Start;Y<Bottom;++Y)
        {
            const float A=FMath::SmoothStep(Ht*.702f,Ht*.866f,Y+.5f);
            DrawRect(FLinearColor(.003f,.006f,.007f,A*.938f),0,Y,W,1);
        }
        const auto* Name=L.Who==ESpeaker::Clem?TEXT("CLEM"):L.Who==ESpeaker::Bramble?TEXT("BRAMBLE"):
            L.Who==ESpeaker::Barnaby?TEXT("MAYOR HALE"):L.Who==ESpeaker::Baxter?TEXT("BAXTER"):TEXT("TWO OLD FRIENDS");
        const float Label=Caption(Name,W*.5f,Ht*.844f,17,Gold,W*.73f);
        for (float Side:{-1.f,1.f})
        {
            const float X=W*.5f+(Label*.5f+34.f*Unit)*Side;
            DrawRect(FLinearColor(.87f,.46f,.15f,.83f),X-21*Unit,Ht*.844f,42*Unit,1.1f*Unit);
        }
        const FLinearColor Paper(1,.956f,.852f);
        if (Text.Len()>72)
        {
            int Cut=INDEX_NONE;
            for (int J=0;J<Text.Len();++J)
                if (Text[J]==' ' && (Cut<0 || FMath::Abs(J*2-Text.Len())<FMath::Abs(Cut*2-Text.Len()))) Cut=J;
            if (Cut>0)
            {
                Caption(Text.Left(Cut),W*.5f,Ht*.884f,22,Paper,W*.9f);
                Caption(Text.Mid(Cut+1),W*.5f,Ht*.929f,22,Paper,W*.9f);
                break;
            }
        }
        Caption(Text,W*.5f,Ht*.903f,26,Paper,W*.9f);
        break;
    }
    const float Black=1.-FMath::SmoothStep(0.,.72,Seconds)+FMath::SmoothStep(126.8,128.86,Seconds);
    if (Black>0) DrawRect(FLinearColor(0,0,0,Black),0,0,W,Ht);
}
