#pragma once
#include "Camp.h"

// A profile owns its own village.
// Both the title screen and the host use the game's full save reader.
namespace CampProfiles
{
bool Practice();
bool Valid(const FString& Name);
FString Folder(const FString& Name);
TArray<FString> Names();
bool Pose(const TSharedPtr<FJsonObject>& Row,FVector& P,double& Yaw,bool& Wood);

struct FSave
{
    TSharedPtr<FJsonObject> Root,Players;
    FGatherStore Store;
    FTradeLedger Trade;
    FFamilyStory Story;
    bool bNewerSave=false;
    bool Read(const FString& Path);
    bool Inspect(const FString& Name,FString& Message);
    bool Owner(const FString& Name) const;
};
}
