#include "Thorns.h"
#include "TrailRules.h"
#include "Dom/JsonObject.h"

namespace
{
// The nest keeps its original name in the save, whoever is living there.
const TCHAR* Nests[]={TEXT("thornling_01"),TEXT("thornling_02")};
using Json = TSharedPtr<FJsonObject>;
bool ReadV1(const Json& Row)
{
    double Version;
    return Row && Row->TryGetNumberField(TEXT("v"),Version) && Version==1;
}
}

TSharedPtr<FJsonObject> FBladeState::Snapshot() const
{
    auto Save=MakeShared<FJsonObject>();
    Save->SetNumberField(TEXT("v"),1);
    Save->SetNumberField(TEXT("health"),Life);
    Save->SetNumberField(TEXT("stamina"),Energy);
    return Save;
}

bool FBladeState::Restore(const Json& Row,bool Wood,int32 MaxEnergy,int32 MaxLife)
{
    *this=FBladeState();
    if (!Row->HasField(TEXT("vitals"))) return true;
    const Json* Data=nullptr;
    double H,S;
    if (!Row->TryGetObjectField(TEXT("vitals"),Data) || !ReadV1(*Data) ||
        !(*Data)->TryGetNumberField(TEXT("health"),H) ||
        !(*Data)->TryGetNumberField(TEXT("stamina"),S) || !BladeRules::Vitals(H,S,Wood,MaxEnergy,MaxLife)) return false;
    Life=uint8(H);
    Energy=float(S);
    return true;
}

TSharedPtr<FJsonObject> FThornScene::Snapshot(const TArray<FThorn>& Pack,double Now) const
{
    auto Data=MakeShared<FJsonObject>();
    Data->SetNumberField(TEXT("v"),1);
    for (int32 I=0;I<BladeRules::GladeSize && I<Pack.Num();++I)
    {
        const auto& T=Pack[I];
        auto Row=MakeShared<FJsonObject>();
        Row->SetNumberField(TEXT("health"),T.Life);
        Row->SetNumberField(TEXT("x_cm"),T.Point.X-TrailRules::Offset);
        Row->SetNumberField(TEXT("y_cm"),T.Point.Y);
        Row->SetNumberField(TEXT("pattern"),T.Pattern);
        // The forest clock stops with the host. Never replay a half-finished attack.
        Row->SetNumberField(TEXT("regrow_seconds"),T.Life?0.:FMath::Clamp(T.At+BladeRules::Regrow-Now,0.,BladeRules::Regrow));
        if (T.Boss) Row->SetBoolField(TEXT("old_stump"),true);
        Data->SetObjectField(Nests[I],Row);
    }
    return Data;
}

bool FThornScene::Restore(const Json& Root,TArray<FThorn>& Pack,double Now)
{
    const Json* Data=nullptr;
    if (Root->HasField(TEXT("whisperwood")) &&
        (!Root->TryGetObjectField(TEXT("whisperwood"),Data) || !ReadV1(*Data))) return false;
    Pack.Reset();
    for (int32 I=0;I<BladeRules::PackSize;++I)
    {
        auto& T=Pack.AddDefaulted_GetRef();
        if (I>=BladeRules::GladeSize)
        {
            // Empty until a trip into the deep wood fills it.
            T.Life=0;
            T.Phase=BladeRules::Gone;
            continue;
        }
        T.Point=FThorn::Home(I);
        Steps[I].Next=Now+1.25+I*.6;
        if (!Data) continue;
        const Json* Row=nullptr;
        double H=0,X=0,Y=0,K=0,R=0;
        if (!(*Data)->TryGetObjectField(Nests[I],Row) ||
            ((*Row)->HasField(TEXT("old_stump")) && (I || !(*Row)->TryGetBoolField(TEXT("old_stump"),T.Boss))) ||
            !(*Row)->TryGetNumberField(TEXT("health"),H) || !(H>=0 && H<=T.MaxLife() && H==int(H)) ||
            !(*Row)->TryGetNumberField(TEXT("pattern"),K) || !(K>=0 && K<3 && K==int(K)) ||
            !(*Row)->TryGetNumberField(TEXT("regrow_seconds"),R) || !(R>=0 && R<=BladeRules::Regrow && (!H || R==0.)) ||
            !(*Row)->TryGetNumberField(TEXT("x_cm"),X) || !(*Row)->TryGetNumberField(TEXT("y_cm"),Y)) return false;
        T.Point=FVector(X+TrailRules::Offset,Y,0);
        if (!FThorn::InGlade(T.Point)) return false;
        T.Life=int32(H);
        T.Pattern=uint8(K);
        if (!T.Life) T.PhaseAt(BladeRules::Gone,Now+R-BladeRules::Regrow);
    }
    return true;
}
