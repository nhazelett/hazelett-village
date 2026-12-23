#pragma once
#include "CoreMinimal.h"
#include "Dom/JsonObject.h"
#include "Projects.generated.h"

class ACampState;
class UPointLightComponent;
class UStaticMeshComponent;

struct FProjectGood { FString Item; int32 Count=0,AtOnce=1; };
struct FProjectPlan
{
    FString Id,Name,Does,Done;
    TArray<FProjectGood> Goods;
};

// World/projects.json. The things a village pays for together.
struct FProjectRules
{
    static const FProjectRules& Get();
    bool Valid=false;
    TArray<FProjectPlan> Plans;
    const FProjectPlan* Find(const FString& Id) const;
    static constexpr double Reach=265.;
private:
    bool Load();
};

USTRUCT()
struct FVillageProject
{
    GENERATED_BODY()
    UPROPERTY() FString Id;
    // How many players the village had when the first goods went in.
    UPROPERTY() int32 Size=1;
    // In the plan's own order.
    UPROPERTY() TArray<int32> Given;
    // Everything is in. It goes up on the next morning.
    UPROPERTY() bool Paid=false;
    UPROPERTY() bool Up=false;
};

USTRUCT()
struct FVillageProjects
{
    GENERATED_BODY()
    UPROPERTY() TArray<FVillageProject> Rows;
    const FVillageProject* Find(const FString& Id) const;
    FVillageProject& Open(const FProjectPlan& Plan,int32 Players);
    bool Stands(const TCHAR* Id) const { const auto* P=Find(Id); return P && P->Up; }
    // Half again for each further player, up to three times.
    static int32 Need(int32 Count,int32 Players);
    void Write(const TSharedPtr<FJsonObject>& Row) const;
    bool Read(const TSharedPtr<FJsonObject>& Row);
};

struct FProjectScene
{
    TSet<FString> Built;
    void Show(ACampState& State);
};
