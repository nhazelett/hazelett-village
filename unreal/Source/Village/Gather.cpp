#include "Gather.h"
#include "ValleyGrove.h"
#include "Camp.h"
#include "CampRules.h"
#include "Engine/World.h"
#include "HAL/FileManager.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"
#include "Serialization/JsonSerializer.h"
#include "TimerManager.h"
#include "Serialization/MemoryWriter.h"
#include "Misc/Crc.h"

namespace
{
using Json=TSharedPtr<FJsonObject>;
using Values=TArray<TSharedPtr<FJsonValue>>;
bool Read(const FString& File,Json& Out)
{
    FString Text;
    double Version=0;
    return FFileHelper::LoadFileToString(Text,*File) &&
        FJsonSerializer::Deserialize(TJsonReaderFactory<>::Create(Text),Out) && Out &&
        Out->TryGetNumberField(TEXT("format"),Version) && Version==1;
}
bool GoodId(const FString& Id)
{
    if (Id.IsEmpty() || Id.Len()>80) return false;
    for (TCHAR C:Id)
        if (!((C>='a' && C<='z') || (C>='0' && C<='9') || C=='-' || C=='_')) return false;
    return true;
}
bool Whole(const Json& Row,const TCHAR* Key,int32& N)
{
    double D=0;
    if (!Row->TryGetNumberField(Key,D) || D<0 || D>MAX_int32 || FMath::FloorToDouble(D)!=D) return false;
    N=int32(D);
    return true;
}
bool Placement(const Json& Row,FGatherSite& S)
{
    const Values* P=nullptr;
    double X,Y,Z;
    if (!Row->TryGetStringField(TEXT("kind"),S.Kind) ||
        !(S.Tree() || S.Rock() || S.Loose() || S.Kind==TEXT("crate") || S.Kind==TEXT("campfire")) ||
        !Row->TryGetArrayField(TEXT("pos"),P) || P->Num()!=3 ||
        !(*P)[0]->TryGetNumber(X) || !(*P)[1]->TryGetNumber(Y) || !(*P)[2]->TryGetNumber(Z) ||
        !(FMath::Abs(X)<=28.5 && FMath::Abs(Z)<=28.5 && FMath::Abs(Y)<.01)) return false;
    S.Point=FVector(-Z*100,X*100,0);
    if (Row->HasField(TEXT("requires")))
    {
        const FSkillDefinition* Skill=nullptr;
        if (!Row->TryGetStringField(TEXT("requires"),S.Requirement) ||
            !FSkillBook::Get().Unlock(S.Requirement,Skill) ||
            Skill->Id!=(S.Tree()?TEXT("building"):TEXT("mining"))) return false;
    }
    if (Row->HasField(TEXT("scale")) && !Row->TryGetNumberField(TEXT("scale"),S.Size)) return false;
    if (Row->HasField(TEXT("variant")) && !Whole(Row,TEXT("variant"),S.Variant)) return false;
    if (Row->HasField(TEXT("yaw")) && !Row->TryGetNumberField(TEXT("yaw"),S.Yaw)) return false;
    return S.Size>0 && S.Size<=4 && S.Variant<=2 && FMath::IsFinite(S.Yaw);
}
Values Position(FVector P)
{
    Values V;
    const auto Q=CampRules::ToSave({P.X,P.Y,P.Z});
    for (double N:{Q.X,Q.Y,Q.Z}) V.Add(MakeShared<FJsonValueNumber>(N));
    return V;
}
}
uint32 FClearing::LayoutId() const
{
    TArray<uint8> Wire;
    FMemoryWriter Writer(Wire);
    for (auto Name:Areas) Writer<<Name;
    for (auto Number:Sectors) Writer<<Number;
    for (auto S:Sites)
        Writer<<S.Id<<S.Kind<<S.Requirement<<S.Point<<S.Size<<S.Yaw<<S.Variant<<S.Sector;
    return FCrc::MemCrc32(Wire.GetData(),Wire.Num());
}

void FHarvestState::Update(const FClearing& Field)
{
    if (Wear.IsEmpty()) Map=Field.LayoutId();
    Wood=Field.Wood;
    Stone=Field.Stone;
    Iron=Field.Iron;
    Wear.SetNumUninitialized(Field.Sites.Num());
    for (int32 I=0;I<Wear.Num();++I)
    {
        const auto& Site=Field.Sites[I];
        Wear[I]=uint8(CampRules::Wear::Pack(Site.Damage,Site.Cut));
    }
    bOpen=Field.bOpen;
    ValleyWear.Reset(Field.Changed.Num());
    for(const auto& Pair:Field.Changed)
    {
        const auto& Site=Pair.Value;
        const uint32 Key=uint32(Pair.Key-Field.Sites.Num());
        ValleyWear.Add(CampRules::Wear::Pack(Site.Damage,Site.Cut,Key));
    }
    ValleyWear.Sort();
}

bool FHarvestState::Apply(FClearing& Field) const
{
    if (!Wear.Num() || Field.Sites.Num()!=Wear.Num() || Field.LayoutId()!=Map) return false;
    for (int32 I=0;I<Wear.Num();++I)
        if (CampRules::Wear::Damage(Wear[I])>=Field.Sites[I].Strength()) return false;
    Field.bOpen=bOpen;
    Field.Changed.Reset();
    for(uint32 Packed:ValleyWear)
    {
        const int32 I=Field.Sites.Num()+int32(CampRules::Wear::Index(Packed));
        if(!Field.Has(I) || Field.Changed.Contains(I))return false;
        auto& Site=Field.Edit(I);
        Site.Damage=CampRules::Wear::Damage(Packed);
        Site.Cut=uint8(CampRules::Wear::Cut(Packed));
        if(!Site.Damage || Site.Damage>=Site.Strength())return false;
    }
    Field.Wood=Wood;
    Field.Stone=Stone;
    Field.Iron=Iron;
    for (int32 I=0;I<Wear.Num();++I)
    {
        Field.Sites[I].Damage=CampRules::Wear::Damage(Wear[I]);
        Field.Sites[I].Cut=uint8(CampRules::Wear::Cut(Wear[I]));
    }
    return true;
}

void ACampState::ReceiveHarvest()
{
    if (HasAuthority() || Harvest.Wear.IsEmpty()) return;
    if (Field.Sites.IsEmpty())
    {
        FGatherStore Local;
        if (Local.Open(FPaths::ProjectDir()/TEXT("World"))) Field=MoveTemp(Local.Layout);
#if !UE_BUILD_SHIPPING
        FString Run;
        if (ACampMode::TestWorld(Run) && FParse::Param(FCommandLine::Get(),TEXT("OtherClearing")))
            Field.Areas.Reset();
#endif
    }
    bNeedLayout=!Harvest.Apply(Field);
    if (bNeedLayout) { Field=FClearing(); return; }
    Refresh();
}

void ACamper::ServerRequestClearing_Implementation()
{
    if (bServedClearing || !GetController() || GetController()->GetPawn()!=this) return;
    if (auto* State=GetWorld()->GetGameState<ACampState>())
    {
        bServedClearing=true;
        ClientClearing(State->Field);
    }
}

void ACamper::ClientClearing_Implementation(const FClearing& Map)
{
    auto* State=GetWorld()->GetGameState<ACampState>();
    if (!State || !State->bNeedLayout || State->Clearing || !State->Field.Sites.IsEmpty()) return;
    State->Field=Map;
    State->ReceiveHarvest();
}

int32 FClearing::Nearest(FVector P) const
{
    int32 Result=INDEX_NONE;
    double Best=DBL_MAX;
    for (int32 I=0;I<Sites.Num();++I)
    {
        const auto& S=Sites[I];
        const double D=FVector::DistSquared(S.Point,P);
        if (D<Best && S.InReach(P)) { Best=D; Result=I; }
    }
    if(bOpen)
        FValleyGrove::Get().Around(P,440.,[&](int32 Index)
        {
            const int32 I=Sites.Num()+Index;
            const auto& Site=At(I);
            if(!Site.InReach(P))return;
            const double Gap=FMath::Max(0.,FVector::Dist2D(P,Site.Point)-Site.Width());
            if(Gap*Gap<Best){ Best=Gap*Gap; Result=I; }
        });
    return Result;
}

bool FGatherStore::Open(const FString& Path)
{
    Json Base;
    const Values *Areas=nullptr,*Objects=nullptr;
    if (!Read(Path/TEXT("clearing.json"),Base) || !Base->TryGetArrayField(TEXT("objects"),Objects) ||
        !Base->TryGetArrayField(TEXT("sectors"),Areas) || Areas->Num()!=9 ||
        !Base->TryGetNumberField(TEXT("regrow_seconds"),Regrow) ||
        !Base->TryGetNumberField(TEXT("pickup_seconds"),Pickup) ||
        !(Regrow>0 && Regrow<=86400 && Pickup>0 && Pickup<=86400)) return false;
    Layout.Areas.SetNum(9);
    TArray<int32> Grid;
    Grid.SetNumZeroed(9);
    for (const auto& V:*Areas)
    {
        const Json* Row=nullptr;
        const Values* Cell=nullptr;
        int32 N=0;
        double X,Z;
        FString Name;
        if (!V->TryGetObject(Row) || !Whole(*Row,TEXT("number"),N) || N<1 || Grid.Contains(N) ||
            !(*Row)->TryGetStringField(TEXT("name"),Name) || Name.IsEmpty() || Name.Len()>64 ||
            !(*Row)->TryGetArrayField(TEXT("cell"),Cell) || Cell->Num()!=2 ||
            !(*Cell)[0]->TryGetNumber(X) || !(*Cell)[1]->TryGetNumber(Z) ||
            !(FMath::Abs(X)<=1 && FMath::Abs(Z)<=1) || X!=int32(X) || Z!=int32(Z)) return false;
        const int32 I=3*(int32(Z)+1)+int32(X)+1;
        if (Grid[I]) return false;
        Grid[I]=N;
        Layout.Areas[I]=Name;
    }
    Layout.Sectors=Grid;
    TMap<FString,Json> Rows;
    for (const auto& V:*Objects)
    {
        const Json* Row=nullptr;
        FString Id;
        FGatherSite Check;
        if (!V->TryGetObject(Row) || !(*Row)->TryGetStringField(TEXT("id"),Id) ||
            !GoodId(Id) || Rows.Contains(Id) || !Placement(*Row,Check)) return false;
        Rows.Add(Id,*Row);
    }
    TArray<FString> Files;
    const FString Drops=Path/TEXT("Drops");
    IFileManager::Get().FindFiles(Files,*(Drops/TEXT("*.json")),true,false);
    Files.Sort([](const FString& A,const FString& B){return A.Compare(B,ESearchCase::CaseSensitive)<0;});
    for (const FString& File:Files)
    {
        Json Drop;
        const Values* Ops=nullptr;
        if (!Read(Drops/File,Drop) || !Drop->TryGetArrayField(TEXT("ops"),Ops)) return false;
        for (const auto& V:*Ops)
        {
            const Json *Op=nullptr,*Fields=nullptr;
            FString Id,Action;
            if (!V->TryGetObject(Op) || !(*Op)->TryGetStringField(TEXT("op"),Action) ||
                !(*Op)->TryGetStringField(TEXT("id"),Id) || !GoodId(Id)) return false;
            if (Action==TEXT("remove"))
            {
                if (!Rows.Remove(Id)) return false;
                continue;
            }
            if (Action==TEXT("add") && !Rows.Contains(Id)) Rows.Add(Id,MakeShared<FJsonObject>());
            else if (Action!=TEXT("change") || !Rows.Contains(Id)) return false;
            if (!(*Op)->TryGetObjectField(TEXT("fields"),Fields)) return false;
            for (auto& Item:(*Fields)->Values)
            {
                FString Key(Item.Key.ToView());
                if (Key!="kind" && Key!="scale" && Key!="yaw" && Key!="variant" && Key!="pos" && Key!="requires") return false;
                Rows[Id]->SetField(Key,Item.Value);
            }
            FGatherSite Check;
            if (!Placement(Rows[Id],Check)) return false;
        }
    }
    if (Rows.Num()>192) return false;
    int32 Fires=0,Crates=0;
    for (const auto& Pair:Rows)
    {
        auto& S=Layout.Sites.AddDefaulted_GetRef();
        if (!Placement(Pair.Value,S)) return false;
        S.Id=Pair.Key;
        S.Sector=Grid[FClearing::Cell(S.Point)];
        if (S.Kind==TEXT("campfire"))
        {
            if (!S.Point.IsNearlyZero()) return false;
            ++Fires;
        }
        if (S.Kind==TEXT("crate")) ++Crates;
    }
    return Fires==1 && Crates>0;
}

bool FGatherStore::Restore(const Json& Doc)
{
    const Json *Pile=nullptr,*Sites=nullptr;
    double T;
    FClearing Next=Layout;
    TMap<FString,Json> Retired;
    if (!Doc || !Doc->TryGetNumberField(TEXT("play_seconds"),T) || !(T>=0 && T<1.e12) ||
        !Doc->TryGetObjectField(TEXT("stockpile"),Pile) || !Whole(*Pile,TEXT("wood"),Next.Wood) ||
        !Whole(*Pile,TEXT("stone"),Next.Stone) || !Doc->TryGetObjectField(TEXT("sites"),Sites)) return false;
    if ((*Pile)->HasField(TEXT("iron")) && !Whole(*Pile,TEXT("iron"),Next.Iron)) return false;
    for (const auto& Pair:(*Sites)->Values)
    {
        FString Id(Pair.Key.ToView()),Kind;
        const Json* Row=nullptr;
        if (!GoodId(Id) || !Pair.Value->TryGetObject(Row) ||
            !(*Row)->TryGetStringField(TEXT("kind"),Kind)) return false;
        FGatherSite Saved;
        Saved.Kind=Kind;
        if (!Saved.Tree() && !Saved.Rock() && !Saved.Loose()) return false;
        const bool Notch=(*Row)->HasField(TEXT("cut"));
        if ((*Row)->Values.Num()!=(Notch?3:2)) return false;
        if (Notch)
        {
            int32 Angle=0;
            if (!Saved.Tree() || !(*Row)->HasField(TEXT("damage")) ||
                !Whole(*Row,TEXT("cut"),Angle) || Angle>31) return false;
            Saved.Cut=uint8(Angle);
        }
        if ((*Row)->TryGetNumberField(TEXT("regrow_at"),Saved.Deadline))
        {
            if (!(Saved.Deadline>=0 && Saved.Deadline<1.e12)) return false;
            Saved.Damage=-1;
        }
        else if (Saved.Loose() || !Whole(*Row,TEXT("damage"),Saved.Damage) ||
                Saved.Damage<1 || Saved.Damage>4) return false;
        int32 I=Next.Find(Id);
        if (I==INDEX_NONE)
        {
            Retired.Add(Id,*Row);
            continue;
        }
        auto& Site=Next.Edit(I);
        if (Site.Kind!=Kind || Saved.Damage>=Site.Strength()) return false;
        Site.Damage=Saved.Damage;
        Site.Cut=Saved.Cut;
        Site.Deadline=Saved.Deadline;
    }
    // The first sunrise starts at graduation, independent of how long
    // each person took to learn the trades in the village.
    double First=T;
    if (Doc->HasField(TEXT("valley_opened_at")) &&
        (!Doc->TryGetNumberField(TEXT("valley_opened_at"),First) || !(First>=0. && First<=T))) return false;
    Dormant=MoveTemp(Retired);
    Layout=MoveTemp(Next);
    OpenedAt=First;
    ClockBase=T;
    return true;
}

Json FGatherStore::Record(const FGatherSite& S)
{
    Json R=MakeShared<FJsonObject>();
    if (S.Damage)
    {
        R->SetStringField(TEXT("kind"),S.Kind);
        if (S.Damage<0) R->SetNumberField(TEXT("regrow_at"),S.Deadline);
        else
        {
            R->SetNumberField(TEXT("damage"),S.Damage);
            if (S.Tree()) R->SetNumberField(TEXT("cut"),S.Cut);
        }
    }
    return R;
}
Json FGatherStore::Snapshot(double Now) const
{
    Json Doc=MakeShared<FJsonObject>(),Pile=MakeShared<FJsonObject>(),Sites=MakeShared<FJsonObject>();
    Doc->SetNumberField(TEXT("play_seconds"),Now);
    if (Layout.bOpen) Doc->SetNumberField(TEXT("valley_opened_at"),OpenedAt);
    Pile->SetNumberField(TEXT("wood"),Layout.Wood);
    Pile->SetNumberField(TEXT("stone"),Layout.Stone);
    Doc->SetObjectField(TEXT("stockpile"),Pile);
    if (Layout.Iron) Pile->SetNumberField(TEXT("iron"),Layout.Iron);
    for (const auto& Item:Dormant) Sites->SetObjectField(Item.Key,Item.Value);
    for (auto& S:Layout.Sites) if (S.Damage) Sites->SetObjectField(S.Id,Record(S));
    for(const auto& Pair:Layout.Changed)
        if(Pair.Value.Damage)Sites->SetObjectField(Pair.Value.Id,Record(Pair.Value));
    Doc->SetObjectField(TEXT("sites"),Sites);
    return Doc;
}

double ACampMode::Clock() const { return Store.ClockBase+GetWorld()->GetTimeSeconds(); }

void ACampMode::Gather(ACamper* Player,const FString& Id)
{
    if (!bReady || !IsValid(Player) || Id.Len()>80 || !Player->GetController() ||
        Slots.FindRef(Player->GetController())!=Player->Slot || Player->GetController()->GetPawn()!=Player) return;
    const int32 Index=Store.Layout.Find(Id);
    if (Index==INDEX_NONE) return;
    const auto& S=Store.Layout.At(Index);
    const int32 ActorId=Player->Slot;
    if (!S.InReach(Player->GetActorLocation()) || Player->Paddling() || Clock()<ReadyAt.FindRef(ActorId)) return;
    FString LockedOut=Player->Skills.Gate(S.Requirement);
    if (LockedOut.IsEmpty()) LockedOut=Story.ToolGate(S.Id,ActorId);
    if (!LockedOut.IsEmpty()) { Player->ClientNote(LockedOut); return; }
    if ((S.Wood()?Store.Layout.Wood:Store.Layout.Stone)>MAX_int32-S.Strength()*FSkillBook::Get().Workshop.Ceiling) return;
    ReadyAt.Add(ActorId,Clock()+(S.Loose()?.15:CampRules::SwingCooldown));
    if (S.Loose()) { Change(Index,Player); return; }
    // Reserve the swing, then check reach, ownership and the live site again
    // when the blade arrives. Two campers can work on the same trunk.
    const auto Contact=S.Contact(Index,Player->GetActorLocation());
    const double Ground=S.Outside()?S.Point.Z+92.-Player->GetActorLocation().Z:0.;
    Player->Swing(S.Point,S.Tree(),S.Size,float(Contact.Height+Ground),GetWorld()->GetTimeSeconds());
    FTimerHandle Timer;
    TWeakObjectPtr<ACamper> Worker(Player);
    GetWorldTimerManager().SetTimer(Timer,FTimerDelegate::CreateWeakLambda(this,[this,Index,Worker,ActorId]()
    {
        ACamper* Pawn=Worker.Get();
        if (!bReady || !Pawn || !Pawn->GetController() || Slots.FindRef(Pawn->GetController())!=ActorId) return;
        const auto& Target=Store.Layout.At(Index);
        if (Pawn->Paddling() || !Target.InReach(Pawn->GetActorLocation())) return;
        if ((Target.Wood()?Store.Layout.Wood:Store.Layout.Stone)>MAX_int32-Target.Strength()*FSkillBook::Get().Workshop.Ceiling) return;
        Change(Index,Pawn);
    }),CampRules::StrikeSeconds,false);
}

void ACampMode::Change(int32 Index,ACamper* Player)
{
    FGatherSite& S=Store.Layout.Edit(Index);
    const int32 Slot=Player?Player->Slot:0;
    Json D=MakeShared<FJsonObject>();
    const double Now=Clock();
    D->SetNumberField(TEXT("sector"),S.Sector);
    D->SetNumberField(TEXT("play_seconds"),Now);
    FString Verb;
    if (Player)
    {
        D->SetArrayField(TEXT("actor_pos"),Position(Player->GetActorLocation()));
        if (!S.Loose())
        {
            const FString Id=S.Tree()?TEXT("iron_axe"):TEXT("iron_pick");
            D->SetStringField(TEXT("tool"),Story.Forge.Bag(Slot).Tool(Id)?Id:(S.Tree()?TEXT("stone_axe"):TEXT("stone_pick")));
            D->SetNumberField(TEXT("strength"),S.Strength());
        }
        if (S.Tree())
        {
            const double Angle=(Player->GetActorLocation()-S.Point).Rotation().Yaw;
            S.Cut=uint8(FMath::RoundToInt(Angle*32./360.)&31);
        }
        ++S.Damage;
        Verb=TEXT("gather_hit");
        if (S.Damage>=S.Strength())
        {
            S.Damage=-1;
            S.Cut=0;
            S.Deadline=Now+(S.Loose()?Store.Pickup:Store.Regrow);
            Verb=S.Loose()?TEXT("item_picked_up"):(S.Tree()?TEXT("tree_felled"):TEXT("rock_mined"));
            int32& Total=S.Wood()?Store.Layout.Wood:Store.Layout.Stone;
            const int32 Amount=S.Loose()?S.Strength():Player->Skills.Yield(S.Tree(),S.Strength());
            Total+=Amount;
            D->SetStringField(TEXT("material"),S.Wood()?TEXT("wood"):TEXT("stone"));
            D->SetNumberField(TEXT("amount"),Amount);
            D->SetNumberField(TEXT("total"),Total);
        }
    }
    else
    {
        Verb=TEXT("resource_regrown");
        S.Damage=0;
        S.Cut=0;
        S.Deadline=0;
        D->SetStringField(TEXT("kind"),S.Kind);
    }
    if (Player && S.Rock() && S.Damage<0 && Story.HasForge() && FForgeRules::Get().Outcrop.Contains(S.Id))
        S.Deadline=Now+FForgeRules::Get().Regrow;
    D->SetObjectField(TEXT("site"),Store.Record(S));
    Event(Verb,Slot,TEXT(""),&S,D);
    if (Player && S.Damage<0 && !S.Loose())
    {
        CountHarvest(*Player,S.Tree());
        if (S.Rock() && Story.Campaign()) Mine(*Player,S);
        AwardSkill(*Player,Verb);
        StoryCredit(*Player,TEXT("gather"),S.Tree()?TEXT("wood"):TEXT("stone"),int32(D->GetNumberField(TEXT("amount"))));
    }
    if(!Player)Store.Layout.Changed.Remove(Index);
    if (auto* State=GetGameState<ACampState>())
    {
        State->Field=Store.Layout;
        State->Refresh();
        State->ForceNetUpdate();
        if (Player) State->Impact(Index,Slot,Player->GetActorLocation(),S.Damage<0);
    }
    Save(Verb);
}
void ACampMode::Grow()
{
    if (!bReady) return;
    // Check only authored sites and actual cuts. A valley may contain
    // tens of thousands of untouched trees and boulders.
    const double Now=Clock();
    TArray<int32> Due;
    auto Check=[&](int32 I,const FGatherSite& S)
    {
        if(!CampRules::Due(S.Damage,Now,S.Deadline,false))return;
        const double Reach=S.Width()+55.;
        if(!S.Loose())
        {
            for(const auto& Pair:Slots)
                if(const APawn* P=Pair.Key->GetPawn())
                    if(FVector::Dist2D(P->GetActorLocation(),S.Point)<Reach)return;
            for(const auto& Home:Story.Town.Homes)
                if(FVector::Dist2D(Home.At,S.Point)<Reach+34.)return;
            for(const auto& Fence:Trade.Fences)
                if(FVector::Dist2D(Fence.Point(),S.Point)<Reach+FSkillBook::Get().Workshop.Span*.5)return;
        }
        if(Works::Covers(Buildings.Pieces,S.Point,S.Loose()?25.:Reach))return;
        for(const auto& Bed:Story.Farm.Beds)
        {
            const FVector D=FRotator(0,Bed.Facing,0).UnrotateVector(S.Point-Bed.At).GetAbs();
            const double Half=Bed.Side*FFarmRules::Get().Square*.5;
            if(FMath::Max(D.X,D.Y)<Half+Reach)return;
        }
        Due.Add(I);
    };
    for(int32 I=0;I<Store.Layout.Sites.Num();++I)Check(I,Store.Layout.Sites[I]);
    for(const auto& Pair:Store.Layout.Changed)Check(Pair.Key,Pair.Value);
    for(int32 I:Due)Change(I,nullptr);
}
