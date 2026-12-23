#pragma once
#include "CoreMinimal.h"
#include "Dom/JsonObject.h"
#include "Lots.h"
#include "Homesteads.h"
#include "Forge.h"
#include "Hunt.h"
#include "Kitchen.h"
#include "LaterDays.h"
#include "Projects.h"
#include "SceneStage.h"
#include "Story.generated.h"

struct FStoryPlace
{
    FVector Point=FVector::ZeroVector;
    float Radius=0;
    FString Lot;
    bool Near(const FVector& P) const { return FVector::Dist2D(P,Point)<=Radius; }
};

// Where the camera travels during one beat of a film, and what it watches.
// A subject is a person or a prop by name. Without a name it is a fixed point.
struct FSceneShot
{
    struct FSubject { FString Name; FVector Point=FVector::ZeroVector; };
    TArray<FVector> Eye;
    TArray<FSubject> Look;
    float Lens=46;
    bool Exists() const { return !Eye.IsEmpty(); }
};

// A line of conversation. In a film it is also one beat of the action, and
// a beat without words lets the camera and the actors tell it.
struct FSpokenLine
{
    FString Speaker, Line, Shot;
    float Seconds=0;
    FSceneShot Camera;
    TMap<FString,TArray<FVector>> Moves;
    TMap<FString,float> Pace;
    TMap<FString,FString> Acts;
    // Somebody showing the others a thing turns to it, not to them.
    TMap<FString,FVector> Facing;
    // How long the beat stays up when nobody presses anything.
    double Length() const { return Seconds>0?Seconds:1.7+Line.Len()/13.5; }
};

// A short film before a mission or after it. Marks hold each speaker's spot.
// Anyone without one plays it from wherever they already are.
struct FCutscene
{
    float View=0;
    TMap<FString,FVector> Marks;
    TArray<FSpokenLine> Lines;
    bool Exists() const { return !Lines.IsEmpty(); }
};

struct FLessonCard
{
    FString Title, Closing;
    TArray<FString> Lines;
    bool Exists() const { return !Title.IsEmpty(); }
};

// A house has four looks at most. The oath has seven titles.
constexpr int32 StoryPicks=8;
constexpr int32 StoryLines=28;
// Raise this whenever a saved story changes shape. The profile reader refuses anything newer.
constexpr int32 StoryFormat=6;

struct FStoryTask
{
    FString Key, Kind, Target, Text, Material, Line;
    FString Mission, Giver, Name, Opens;
    FString Why, First;
    TArray<FSpokenLine> Brief, DoneLines;
    FCutscene Scene, Finale;
    // Where the giver waits during this mission. Empty means their usual spot.
    TArray<FVector> Stand;
    // Whoever says Line, when that is not the giver. Confirm is asked before
    // a choice that lasts. Details are the smaller words under each option.
    FString Voice, Confirm;
    TArray<FString> Teach, OptionIds, Pictures, Details;
    FLessonCard Card;
    FStoryPlace Place;
    int32 Day=0, Number=0, Amount=1, PerPlayer=0;
    float Seconds=0, Quiet=0;
    int32 Stage=-1;
    bool Haul() const { return Kind==TEXT("deliver") && !Place.Lot.IsEmpty(); }
    bool Each=false, Last=false, FirstStep=false, LastStep=false;
    TArray<FString> Options;
    bool Illustrated() const { return !OptionIds.IsEmpty(); }
    int32 Required(int32 Seats) const;
};

struct FStoryDay
{
    int32 Number=0;
    FString Hint, Entrance, Night;
    float Fade=0;
    bool Practice=false;
    FStoryPlace Bed;
    TArray<FPosting> Lots;
    TArray<FStoryTask> Steps;
};

struct FLessonView
{
    const FStoryTask* Task=nullptr;
    const FSpokenLine* Speech=nullptr;
    const FCutscene* Scene=nullptr;
    int32 Index=0, Count=0;
    bool Picking=false, Archive=false;
};

// The pictures on a choice page. The page and the mouse share this layout.
struct FPickPage
{
    int32 Count=0, Across=1, Rows=1;
    explicit FPickPage(int32 N):Count(N),Across(FMath::Clamp(N,1,4)),Rows(FMath::Max(1,(N+3)/4)) {}
    static constexpr double Step=210, Wide=200, Tall=204, Top=96;
    double Width() const { return Across*Step+58; }
    double Height() const { return Top+Rows*(Tall+10)+52; }
    FVector2D At(int32 I) const
    {
        const int32 Row=I/Across,Here=FMath::Min(Across,Count-Row*Across);
        return {34+(I%Across)*Step+(Across-Here)*Step*.5,Top+Row*(Tall+10)};
    }
    int32 Over(double U,double V) const
    {
        for (int32 I=0;I<Count;++I)
        {
            const auto P=At(I);
            if (U>=P.X && U<=P.X+Wide && V>=P.Y && V<=P.Y+Tall) return I;
        }
        return INDEX_NONE;
    }
};

struct FStoryBook
{
    static const FStoryBook& Get();
    bool Valid=false;
    FLotState PreviewForge() const;
    void UseOldPages(int32 Format);
    TMap<int32,FStoryDay> Days;
    const FStoryTask* Task(const FString& Key) const;
private:
    bool Load();
    bool ReadDay(const FString& File);
};

// Each opened step keeps its original target, eligible players and progress.
// A closed family step can still be owed to a camper who was away.
USTRUCT()
struct FStoryMark
{
    GENERATED_BODY()
    UPROPERTY() FString Key;
    UPROPERTY() int32 Need=1;
    UPROPERTY() int32 Roster=0;
    UPROPERTY() bool Closed=false;
    UPROPERTY() TArray<int32> Counts;
    UPROPERTY() TArray<int32> Picks;
    // First and last marks only. Zero is unstarted, 1..N is the line on
    // screen. N+1 finishes a talk or opens a card. N+2 closes that card.
    UPROPERTY() TArray<int32> Briefing;
    UPROPERTY() TArray<int32> Ending;
    UPROPERTY() TArray<int32> OldColours;
    // The line of the film on screen. An open mark plays the opening, a
    // closed one the finale. Zero means there is nothing left to watch.
    UPROPERTY() int32 Scene=0;
    int32 Line(int32 Seat) const { return Briefing.IsValidIndex(Seat-1)?Briefing[Seat-1]:0; }
    int32 End(int32 Seat) const { return Ending.IsValidIndex(Seat-1)?Ending[Seat-1]:0; }
    int32 Index(int32 Seat) const { return Counts.Num()==1 ? 0 : Seat-1; }
    int32 Score(int32 Seat) const;
    bool Owed(int32 Seat) const;
    void Rewritten(const FStoryTask& Step);
    int32 Remaining(int32 Present) const;
};

USTRUCT()
struct FFamilyStory
{
    GENERATED_BODY()
    enum : uint8 { Morning, Daytime, Dusk, Night, Sleep };
    UPROPERTY() int32 Day=0;
    UPROPERTY() uint8 Phase=Morning;
    UPROPERTY() bool Finished=false;
    UPROPERTY() int32 Beds=0;
    UPROPERTY() int32 Hands=0;
    UPROPERTY() int32 Present=0;
    UPROPERTY() TArray<FStoryMark> Steps;
    UPROPERTY() FWorkSites Sites;
    UPROPERTY() FHomesteads Town;
    UPROPERTY() FForgeState Forge;
    UPROPERTY() FHunt Hunt;
    UPROPERTY() FFamilyFarm Farm;
    UPROPERTY() FVillageKitchen Kitchen;
    UPROPERTY() FVillageProjects Projects;
    // The board takes goods once the story is told and the wood is open.
    bool Projecting() const { return Finished && HasHunt() && HasFarm() && FProjectRules::Get().Valid; }
    // In-flight materials returned once when upgrading a pre-choice save.
    int32 ReturnWood=0, ReturnStone=0;
    bool HasLesson(const FStoryTask& Task,int32 Seat=0) const;
    bool Working(const FStoryMark* Mark,int32 Seat) const;
    bool ReadyForCompany() const;
    const FStoryMark* Reading(int32 Seat,bool& Ending) const;
    const FStoryMark* Offer(int32 Seat) const;
    const FStoryMark* Showing(int32 Seat) const;
    const FCutscene* Film(const FStoryMark& Mark) const;
    bool Busy(int32 Seat) const;
    bool Music() const;
    const FHouseLook* Look(const FPlot& Plot) const;
    FVector Teacher(const FString& Name) const;
    const FStoryTask* Revisit(const FVector& Here) const;
    bool AtTeacher(const FString& Name,const FVector& P) const;
    FLessonView Window(int32 Seat,int32 Archive=0) const;
    bool HasKitchen() const { return Day>=6 && Kitchen.Open() && HasFarm(); }
    bool HasFarm() const { return Day>=5 && Farm.Started() && HasHunt(); }
    bool HasHunt() const { return Day>=4 && Hunt.Players.Num()==8 && Campaign(); }
    bool TrailOpen(int32 Seat) const
    {
        if (!Campaign()) return true;
        const auto* Stone=Find(TEXT("waystone"));
        const auto* Glade=FStoryBook::Get().Task(TEXT("clear_glade"));
        return Day>=4 && (!Stone ? Day>4 : Stone->Closed && !Stone->Owed(Seat) &&
            Glade && HasLesson(*Glade));
    }
    bool HasForge() const;
    // The Deep Wood's goods go into a player's own gear, in Reforge.cpp.
    // Gear is the anvil's number for the sword or the trail vest.
    bool Reforges(int32 Seat,int32 Gear=FSmithBag::Sword) const;
    bool CanReforge(int32 Seat,int32 Gear=FSmithBag::Sword) const;
    TArray<FString> ReforgeList(int32 Seat,int32 Gear=FSmithBag::Sword) const;
    FVector Soot() const;
    bool CanPetSoot(const FVector& P) const;
    FString ToolGate(const FString& Id,int32 Seat) const;
    bool Done(const TCHAR* Key) const { const auto* M=Find(Key); return M && M->Closed; }
    bool Campaign() const { return Page() && !Page()->Practice; }
    bool WaitingForWagon() const { return Day==1 && (Phase==Morning || Phase==Daytime); }
    FString Posted() const;
    const FStoryDay* Page() const;
    const FStoryMark* Current() const;
    // The job that decides where its giver stands right now.
    const FStoryTask* Placed() const;
    const FStoryMark* Focus(int32 Seat) const;
    const FStoryMark* Find(const FString& Key) const;
    const TCHAR* PhaseName() const;
    TSharedPtr<FJsonObject> Snapshot() const;
    bool Restore(const TSharedPtr<FJsonObject>& Root);
    bool UpgradeLessons();
    bool AddNewSteps();
    bool RetireBedLesson(bool Talks);
    bool RetireLandClaim(int32 Format);
    void RetireTobinsHouse();
};

struct FStoryScene
{
    FLotScene Village;
    FVillageScene OpeningDays;
    FForgeScene Smithy;
    FHuntScene Hunting;
    FGardenScene Garden;
    FKitchenScene Kitchen;
    FLaterScene Later;
    FProjectScene Projects;
    FSceneStage Stage;
    FString Shown;
    TArray<TWeakObjectPtr<class UStaticMeshComponent>> Parts;
    void Refresh(class ACampState& State);
};
