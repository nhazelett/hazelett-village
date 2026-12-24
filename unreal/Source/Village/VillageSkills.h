#pragma once

#include "CoreMinimal.h"
#include "Dom/JsonObject.h"
#include "TradeLedger.h"
#include "VillageSkills.generated.h"

struct FSkillUnlock
{
    int32 Level=0;
    FString Id, Name;
    // Other rules this row opens at the same level.
    TArray<FString> Opens;
};

struct FSkillDefinition
{
    FString Id, Name, Group, Owner, Ceiling;
    TArray<FSkillUnlock> Unlocks;
};

struct FSkillAction
{
    FString Skill;
    double Units=0;
};

// Read once on each machine. Only the host uses the award table.
struct FSkillBook
{
    static const FSkillBook& Get();
    bool Valid=false;
    TArray<FSkillDefinition> Skills;
    TMap<FString,FSkillAction> Actions;
    FWorkshopRules Workshop;
    const FSkillUnlock* Unlock(const FString& Key,const FSkillDefinition*& Skill) const;
    double First=0, Step=0, Maximum=0, Normal=0, TierGain=0, Specialty=0;
    double FreshBelow=0, Fresh=0, Mentor=0, MentorGap=0, MentorMetres=0, MentorSeconds=0, Midpoint=0;
    double PowerPerLevel=0, PowerUntil=0, PowerAfter=0;
    // Sword level 1 is exactly one. Later levels never stop adding damage.
    double SwordPower(int64 Level) const
    {
        const double Early=FMath::Min(double(Level),PowerUntil)-1.,Late=FMath::Max(0.,double(Level)-PowerUntil);
        return 1.+PowerPerLevel*Early+PowerAfter*Late;
    }
    double Cost(int64 Level) const { return FMath::Min(Maximum,First+Step*(Level-1)); }
    double Bonus(int64 Level) const { return Level/(Level+Midpoint); }
    const FSkillDefinition* Find(const FString& Id) const;
private:
    bool Load();
};

USTRUCT()
struct FSkillRank
{
    GENERATED_BODY()
    UPROPERTY() FString Id;
    UPROPERTY() int64 Level=1;
    UPROPERTY() double XP=0.;
};

USTRUCT()
struct FVillageSkills
{
    GENERATED_BODY()
    UPROPERTY() TArray<FSkillRank> Rows;
    UPROPERTY() FString Specialty;
    UPROPERTY() TArray<FString> Pending;
    UPROPERTY() int64 Trees=0;
    UPROPERTY() int64 Rocks=0;
    // The family board records work in this village only.
    int64 LocalTrees=0, LocalRocks=0;
    double WoodCarry=0, StoneCarry=0;
    // Earned once each and carried between villages. Heart is lasting health
    // from first boss kills. School is the object picked from Ambrose's bench.
    UPROPERTY() int32 Heart=0;
    UPROPERTY() int32 Hazels=0;
    UPROPERTY() FString School;
    // Measured on the kitchen's play clock, like a meal.
    UPROPERTY() double KeenUntil=0;
    static int32 HeartIn(const TSharedPtr<FJsonObject>& Player);
    static const TCHAR* TradeOf(const FString& Oath);
    const TCHAR* Title() const;
    FString Gate(const FString& Key) const;
    int32 Yield(bool Tree,int32 Base);
    FString Waiting(const FVector& Here,const struct FFamilyStory& Story) const;
    bool Restore(const TSharedPtr<FJsonObject>& Player);
    void Write(const TSharedPtr<FJsonObject>& Player) const;
    int64 Total() const;
    int64 Level(const FString& Id) const;
    const FSkillRank* Find(const FString& Id) const;
};

struct FRecentWork
{
    double Time=0, PendingBonus=0;
    int64 Level=0;
    FVector Location=FVector::ZeroVector;
};
