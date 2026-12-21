#pragma once
#include "CoreMinimal.h"
#include "Dom/JsonObject.h"
#include "Lots.h"
#include "Homesteads.h"
#include "Forge.h"
#include "Hunt.h"
#include "Kitchen.h"
#include "Story.generated.h"

struct FStoryPlace
{
    FVector Point=FVector::ZeroVector;
    float Radius=0;
    FString Lot;
    bool Near(const FVector& P) const { return FVector::Dist2D(P,Point)<=Radius; }
};

struct FSpokenLine
{
    FString Speaker, Line;
};

struct FLessonCard
{
    FString Title, Closing;
    TArray<FString> Lines;
    bool Exists() const { return !Title.IsEmpty(); }
};

struct FStoryTask
{
    FString Key, Kind, Target, Text, Material, Line;
    FString Mission, Giver, Name, Opens;
    FString Why, First;
    TArray<FSpokenLine> Brief, DoneLines;
    TArray<FString> Teach, OptionIds, Pictures;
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
    int32 Index=0, Count=0;
    bool Picking=false, Archive=false;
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
    int32 Line(int32 Seat) const { return Briefing.IsValidIndex(Seat-1)?Briefing[Seat-1]:0; }
    int32 End(int32 Seat) const { return Ending.IsValidIndex(Seat-1)?Ending[Seat-1]:0; }
    int32 Index(int32 Seat) const { return Counts.Num()==1 ? 0 : Seat-1; }
    int32 Score(int32 Seat) const;
    bool Owed(int32 Seat) const;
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
    // In-flight materials returned once when upgrading a pre-choice save.
    int32 ReturnWood=0, ReturnStone=0;
    bool HasLesson(const FStoryTask& Task,int32 Seat=0) const;
    bool Working(const FStoryMark* Mark,int32 Seat) const;
    bool ReadyForCompany() const;
    const FStoryMark* Reading(int32 Seat,bool& Ending) const;
    const FStoryMark* Offer(int32 Seat) const;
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
    FVector Soot() const;
    bool CanPetSoot(const FVector& P) const;
    FString ToolGate(const FString& Id,int32 Seat) const;
    bool Done(const TCHAR* Key) const { const auto* M=Find(Key); return M && M->Closed; }
    bool Campaign() const { return Page() && !Page()->Practice; }
    bool WaitingForWagon() const { return Day==1 && (Phase==Morning || Phase==Daytime); }
    FString Posted() const;
    const FStoryDay* Page() const;
    const FStoryMark* Current() const;
    const FStoryMark* Focus(int32 Seat) const;
    const FStoryMark* Find(const FString& Key) const;
    const TCHAR* PhaseName() const;
    TSharedPtr<FJsonObject> Snapshot() const;
    bool Restore(const TSharedPtr<FJsonObject>& Root);
    bool UpgradeLessons();
    bool RetireLandClaim(int32 Format);
};

struct FStoryScene
{
    FLotScene Village;
    FVillageScene OpeningDays;
    FForgeScene Smithy;
    FHuntScene Hunting;
    FGardenScene Garden;
    FKitchenScene Kitchen;
    FString Shown;
    TArray<TWeakObjectPtr<class UStaticMeshComponent>> Parts;
    void Refresh(class ACampState& State);
};
