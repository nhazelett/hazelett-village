#include "CampJournal.h"

#if UE_BUILD_SHIPPING
#include "CampRules.h"
#include "HAL/FileManager.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"

namespace
{
FString NumberOption(const TCHAR* Option)
{
    FString Value;
    if (!FParse::Value(FCommandLine::Get(),Option,Value) || Value.Len()>20) return {};
    for (TCHAR C : Value) if (C<'0' || C>'9') return {};
    return Value;
}

FString SessionLog()
{
    const FString Session=NumberOption(TEXT("CampSession="));
    const FString Seat=NumberOption(TEXT("CampSeat="));
    if (Session.IsEmpty() || Seat.Len()!=1 || !CampRules::ValidSlot(FCString::Atoi(*Seat))) return {};
    const FString Folder=FPaths::ProjectSavedDir()/TEXT("Logs")/Session;
    if (!IFileManager::Get().MakeDirectory(*Folder,true)) return {};
    const FString Return=NumberOption(TEXT("CampReturn="));
    const FString Suffix=Return.IsEmpty() ? FString() : TEXT("-rejoin-")+Return;
    return Folder/(TEXT("instance-")+Seat+Suffix+TEXT(".log"));
}
}
#endif

namespace
{
// The same game journal in both builds. Never copy the engine log, which can
// contain local paths, console commands and launch options.
constexpr int32 Limit=600;
FString Recent[Limit];
int32 Next=0;
}
FString CampJournal::Tail()
{
    FString Out;
    for (int32 I=0;I<Limit;++I) Out+=Recent[(Next+I)%Limit];
    return Out;
}

void CampJournal::Write(const TCHAR* Level,const FString& Message)
{
    const FString Line=FDateTime::UtcNow().ToIso8601()+TEXT(" ")+Level+TEXT(" ")+Message+LINE_TERMINATOR;
    if (IsInGameThread() && !Message.Contains(TEXT(":\\")) && !Message.Contains(TEXT(":/")))
    {
        Recent[Next]=Line;
        Next=(Next+1)%Limit;
    }
#if UE_BUILD_SHIPPING
    static const FString Path=SessionLog();
    if (Path.IsEmpty()) return;
    FFileHelper::SaveStringToFile(Line,*Path,FFileHelper::EEncodingOptions::ForceUTF8WithoutBOM,
        &IFileManager::Get(),FILEWRITE_Append|FILEWRITE_AllowRead);
#endif
}
