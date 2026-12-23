#pragma once
#include "Camp.h"

// A profile owns its own village.
// Both the title screen and the host use the game's full save reader.
namespace CampProfiles
{
bool Practice();
bool VisitTest();
bool MyValley();
void LogPreview(const FString& Dir,int32 Day);
bool SelectPreview(const FString& Name,FString& Message,bool Start);
int32 LastLesson();
bool Valid(const FString& Name);
FString Folder(const FString& Name);
TArray<FString> Names();
bool Pose(const TSharedPtr<FJsonObject>& Row,FVector& P,double& Yaw,bool& Wood,bool Open);
bool Commit(const TSharedPtr<FJsonObject>& Data,const FString& Path,bool Backup,double Patience=.25);
int64 Revision(const TSharedPtr<FJsonObject>& Row);
bool CheckProfile(const TSharedPtr<FJsonObject>& Row,const FFamilyStory& Story,int32 Seat);

struct FSave
{
    TSharedPtr<FJsonObject> Root,Players;
    FGatherStore Store;
    FTradeLedger Trade;
    FFamilyStory Story;
    FBuildBook Buildings;
    bool bNewerSave=false;
    bool Read(const FString& Path);
    bool Inspect(const FString& Name,FString& Message);
    bool Owner(const FString& Name) const;
};

// A visiting player has a single writer. Keep their home under the same
// exclusive lock as solo play until the final return trip is on disk.
struct FVisit
{
    TUniquePtr<FArchive> Lock;
    FSave Home;
    FString Path,Name;
    bool FromHost=false;
    bool Arrive(const FString& Requested,int32 Seat,const TSharedPtr<FJsonObject>& Players,FFamilyStory& Story);
    bool Return(int32 Seat,const TSharedPtr<FJsonObject>& Row,const FFamilyStory& Story);
};
}
