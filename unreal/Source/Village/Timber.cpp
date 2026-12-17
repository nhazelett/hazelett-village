#include "Timber.h"
#include "Camp.h"
#include "EngineUtils.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"
#include "Serialization/JsonSerializer.h"

namespace
{
using Json=TSharedPtr<FJsonObject>;
using Values=TArray<TSharedPtr<FJsonValue>>;
bool Number(const Json& Obj,const TCHAR* Key,int32& Out,int32 Min=0,int32 Max=MAX_int32)
{
    double V=0;
    if (!Obj || !Obj->TryGetNumberField(Key,V) || !(V>=Min && V<=Max) || V!=int32(V)) return false;
    Out=int32(V);
    return true;
}
}
bool FTimberKit::Load()
{
    FString Data;
    Json Root;
    const Json* Village=nullptr;
    const Values *List=nullptr,*Bounds=nullptr;
    if (!FFileHelper::LoadFileToString(Data,*(FPaths::ProjectDir()/TEXT("World/wood.json"))) ||
        !FJsonSerializer::Deserialize(TJsonReaderFactory<>::Create(Data),Root) || !Root ||
        !Root->TryGetObjectField(TEXT("village"),Village) || !(*Village)->TryGetNumberField(TEXT("radius"),Radius) ||
        !(Radius>0 && Radius<=74) || !(*Village)->TryGetArrayField(TEXT("lots"),Bounds) ||
        !Root->TryGetArrayField(TEXT("pieces"),List) || List->Num()!=Timber::CatalogSize) return false;
    auto Center=[](const Json& Area,FVector2D& Out)
    {
        const Values* Pos=nullptr;
        double X,Z;
        if (!Area->TryGetArrayField(TEXT("center"),Pos) || Pos->Num()!=2 ||
            !(*Pos)[0]->TryGetNumber(X) || !(*Pos)[1]->TryGetNumber(Z) ||
            !(FMath::Abs(X)<110 && FMath::Abs(Z)<110)) return false;
        Out=FVector2D(-Z*100,X*100);
        return true;
    };
    const Json* Fire=nullptr;
    if (!Center(*Village,VillageCenter) || !Root->TryGetObjectField(TEXT("bonfire"),Fire) ||
        !Center(*Fire,BonfireCenter) || !(*Fire)->TryGetNumberField(TEXT("radius"),BonfireRadius) ||
        !(BonfireRadius>0 && BonfireRadius<110)) return false;
    Radius*=100;
    BonfireRadius*=100;
    for (const auto& V:*Bounds)
    {
        const Json* Lot=nullptr;
        const Values* Box=nullptr;
        if (!V->TryGetObject(Lot) || !(*Lot)->TryGetArrayField(TEXT("bounds"),Box) || Box->Num()!=4) return false;
        double Q[4];
        for (int I=0;I<4;++I) if (!(*Box)[I]->TryGetNumber(Q[I]) || !(FMath::Abs(Q[I])<=75)) return false;
        if (Q[0]>=Q[2] || Q[1]>=Q[3]) return false;
        Lots.Add(FVector4(-Q[3]*100,Q[0]*100,-Q[1]*100,Q[2]*100));
    }
    const TCHAR* Names[]={TEXT("floor"),TEXT("wall"),TEXT("doorway"),TEXT("door"),TEXT("window"),
        TEXT("fence"),TEXT("stairs"),TEXT("roof"),TEXT("ridge"),TEXT("pillar"),TEXT("lantern"),TEXT("flat_roof")};
    const Json* Tool=nullptr;
    if (!Root->TryGetObjectField(TEXT("carving_kit"),Tool) ||
        !Number(*Tool,TEXT("wood"),CarvingWood,1,99) || !Number(*Tool,TEXT("stone"),CarvingStone,1,99)) return false;
    const TCHAR* Prefix[]={TEXT(""),TEXT("timber_"),TEXT("stone_")};
    for (const auto& V:*List)
    {
        const Json* Row=nullptr;
        FTimberCost C;
        const FString Expected=FString(Prefix[Prices.Num()/Timber::Count])+Names[Prices.Num()%Timber::Count];
        if (!V->TryGetObject(Row) || !(*Row)->TryGetStringField(TEXT("id"),C.Key) || C.Key!=Expected ||
            !(*Row)->TryGetStringField(TEXT("label"),C.Label) || C.Label.Len()>40 ||
            !Number(*Row,TEXT("wood"),C.Wood,0,999) || !Number(*Row,TEXT("stone"),C.Stone,0,999)) return false;
        Prices.Add(C);
    }
    return true;
}

namespace Timber
{
bool ValidInscription(const FString& Name)
{
    if (Name.IsEmpty() || Name.Len()>24 || Name!=Name.TrimStartAndEnd()) return false;
    bool HasWord=false;
    for (TCHAR C:Name)
    {
        if (FChar::IsAlnum(C)) HasWord=true;
        else if (C!=' ' && C!='-' && C!='\'' && C!='.' && C!='&') return false;
    }
    return HasWord;
}
// One replicated word per socket. Private builder IDs and receipts stay on the host.
uint64 FPart::Pack() const
{
    return uint64(Id)<<32 | uint64(Index())<<24 | uint64(X+256)<<15 | uint64(Y+256)<<6 |
        uint64(Turn)<<2 | uint64(Level)<<4 | uint64(Open);
}
FPart FPart::Unpack(uint64 V)
{
    const int32 Entry=int32((V>>24)&255);
    return {int32(V>>32),Entry%Count,int32((V>>15)&511)-256,int32((V>>6)&511)-256,
        int32((V>>2)&3),int32((V>>4)&3),bool(V&1),Entry/Count};
}
const FPart* Find(const TArray<FPart>& Pieces,int32 Id)
{
    return Id<=0?nullptr:Pieces.FindByPredicate([Id](const FPart& P){return P.Id==Id;});
}
FBox FBoxPart::Bounds() const
{
    return FBox(-Size*.5,Size*.5).TransformBy(FTransform(Rot,Center));
}
TArray<FBoxPart> Boxes(const FPart& P)
{
    TArray<FBoxPart> Result;
    auto Box=[&](FVector Offset,FVector Size,double Pitch=0.)
    {
        Result.Add({P.At()+P.Rotation().RotateVector(Offset),Size,FRotator(Pitch,P.Turn*90.,0)});
    };
    switch (P.Kind)
    {
    case Floor: Box({0,0,-9},{200,200,18}); break;
    case Wall: Box({0,0,120},{16,200,240}); break;
    case Frame: case Window:
        for (double S:{-82.,82.}) Box({0,S,120},{18,36,240});
        Box({0,0,224},{18,128,32});
        if (P.Kind==Window) Box({0,0,45},{18,128,90});
        break;
    case Door:
        if (P.Open) Box({62,-59,102},{124,10,204});
        else Box({0,0,102},{10,124,204});
        break;
    case Fence: Box({0,0,52},{15,200,104}); break;
    case Pillar: Box({0,0,120},{23,23,240}); break;
    case Stairs: Box({0,0,110},{466.48,187,17},30.96376); break;
    case Roof: Box({0,0,50},{223.607,202,11},26.56505); break;
    case FlatRoof: Box({0,0,8},{200,200,16}); break;
    case Ridge: Box({0,0,6},{24,205,16}); break;
    case Lantern: Box({0,0,80},{30,30,160}); break;
    }
    return Result;
}
bool Blocks(const FPart& P,FVector Pawn)
{
    for (const auto& B:Boxes(P))
    {
        const FBox Bounds=B.Bounds();
        const FVector Closest=Bounds.GetClosestPointTo(Pawn);
        if (FMath::Abs(Pawn.Z-Closest.Z)<89 && FVector::DistSquared2D(Closest,Pawn)<40*40) return true;
    }
    return false;
}
bool Covers(const FPart& P,FVector Site)
{
    if (P.Level) return false;
    for (const auto& B:Boxes(P))
        if (FVector::DistSquared2D(Site,B.Bounds().GetClosestPointTo(Site))<90*90) return true;
    return false;
}
bool Occupied(const ACampState& State,const FPart& P)
{
    for (TActorIterator<ACamper> It(State.GetWorld());It;++It)
        if (It->Slot && Blocks(P,It->GetActorLocation())) return true;
    return false;
}
FPlan Snap(int32 Kind,int32 Turn,FVector Aim,int32 Anchor,const TArray<FPart>& Pieces)
{
    FPlan Out;
    auto& P=Out.Piece;
    if (Kind<0 || Kind>=CatalogSize || Turn<0 || Turn>3 || Aim.ContainsNaN() || Aim.GetAbsMax()>9000)
    {
        Out.Hint=TEXT("Choose a piece and a nearby spot");
        return Out;
    }
    P.Tier=Kind/Count;
    Kind%=Count;
    P.Kind=Kind;
    P.Turn=Turn;
    const FPart* A=Find(Pieces,Anchor);
    if (Anchor && !A) { Out.Hint=TEXT("Aim again"); return Out; }
    FVector Pos=FVector(FMath::GridSnap(Aim.X,200.),FMath::GridSnap(Aim.Y,200.),0);
    const FVector D=A?Aim-A->At():Aim-Pos;
    const int32 Side=FMath::Abs(D.X)>FMath::Abs(D.Y)?(D.X>0?0:2):(D.Y>0?1:3);
    const int32 Edge=(Side+Turn)%4;
    const FVector N=FRotator(0,Edge*90.,0).Vector();
    if (A) P.Level=A->Level;
    if (Kind==Door)
    {
        if (!A || A->Kind!=Frame) Out.Hint=TEXT("Aim at a doorway frame");
        else {Pos=A->At(); P.Turn=(A->Turn+2*(Turn%2))%4;}
    }
    else if (Kind==Floor)
    {
        if (!A) P.Level=0;
        else if (A->Kind==Floor) Pos=A->At()+FRotator(0,Side*90.,0).Vector()*200;
        else if (A->Side() && D.Z>170)
        {
            ++P.Level;
            Pos=A->At()-A->Normal()*((Turn%2)?-100:100);
        }
        else if (A->Kind==Stairs) {++P.Level; Pos=A->At()+A->Normal()*300;}
        else if (A->Side()) Pos=A->At()+A->Normal()*(FVector::DotProduct(D,A->Normal())>0?100:-100);
        else Out.Hint=TEXT("Aim at ground, a floor edge or a wall top");
    }
    else if (Kind==FlatRoof)
    {
        if (A && A->Side()) Pos=A->At()-A->Normal()*100;
        else if (A && A->Kind==FlatRoof) Pos=A->At()+FRotator(0,Side*90.,0).Vector()*200;
        else if (A && A->Kind==Pillar) Pos=A->At()+N*100+FVector(-N.Y,N.X,0)*100;
        else Out.Hint=TEXT("Aim at a wall, pillar or flat roof edge");
    }
    else if (Kind==Ridge)
    {
        if (!A || A->Kind!=Roof) Out.Hint=TEXT("Aim at a sloped roof");
        else { Pos=A->At()+A->Normal()*100; P.Turn=A->Turn; }
    }
    else if (Kind==Roof)
    {
        if (A && A->Kind==Roof)
        {
            Pos=A->At()+A->Normal()*200;
            P.Turn=(A->Turn+2+Turn)%4;
        }
        else if (A && A->Side())
        {
            Pos=A->At()-A->Normal()*100;
            P.Turn=(A->Turn+2+Turn)%4;
        }
        else if (A && A->Kind==Pillar) Pos=A->At()+N*100+FVector(-N.Y,N.X,0)*100;
        else Out.Hint=TEXT("Aim at a wall, pillar or roof edge");
    }
    else if (Kind==Lantern)
    {
        if (A && A->Kind!=Floor) Out.Hint=TEXT("Aim at the ground or a floor");
        Pos=FVector(FMath::GridSnap(Aim.X,50.),FMath::GridSnap(Aim.Y,50.),0);
        if (A && A->Kind==Floor)
        {
            Pos.X=FMath::Clamp(Pos.X,A->At().X-50,A->At().X+50);
            Pos.Y=FMath::Clamp(Pos.Y,A->At().Y-50,A->At().Y+50);
        }
    }
    else if (A && A->Kind==Floor)
    {
        P.Turn=Edge;
        Pos=A->At()+N*(Kind==Stairs?300:100);
        if (Kind==Pillar) Pos+=FVector(-N.Y,N.X,0)*100;
    }
    else if (!A && (Kind==Fence || Kind==Pillar))
    {
        P.Turn=Edge;
        Pos+=N*100;
        if (Kind==Pillar) Pos+=FVector(-N.Y,N.X,0)*100;
    }
    else if (A && (A->Side() || A->Kind==Pillar) && (P.Side() || Kind==Pillar) &&
             (A->Kind==Pillar)==(Kind==Pillar))
    {
        ++P.Level;
        Pos=A->At();
        P.Turn=(A->Turn+2*(Turn%2))%4;
    }
    else Out.Hint=TEXT("Aim at the edge of a floor");
    if (!P.HeightAllowed()) Out.Hint=P.Tier==Logs?TEXT("Use timber for storey three"):
        P.Tier==Beams?TEXT("Use stone for storey four"):TEXT("Stone supports four storeys");
    P.X=FMath::RoundToInt(Pos.X/50.);
    P.Y=FMath::RoundToInt(Pos.Y/50.);
    return Out;
}

static bool Intersects(const FPart& A,const FPart& B)
{
    if (FVector::DistSquared2D(A.At(),B.At())>650*650) return false;
    if (A.Kind==B.Kind && A.X==B.X && A.Y==B.Y && A.Level==B.Level) return true;
    if (A.Level==B.Level && A.X==B.X && A.Y==B.Y &&
        ((A.Kind==Door && B.Kind==Frame)||(B.Kind==Door && A.Kind==Frame))) return false;
    // Shared seams, corner posts and caps meet at their sockets.
    const bool EdgeA=A.Side() || A.Kind==Fence || A.Kind==Pillar;
    const bool EdgeB=B.Side() || B.Kind==Fence || B.Kind==Pillar;
    // A landing sits flush in the top beam of the wall that supports it.
    auto Supported=[](const FPart& Tile,const FPart& Base)
    {
        if (Tile.Kind!=Floor || Tile.Level!=Base.Level+1) return false;
        const int DX=FMath::Abs(Tile.X-Base.X), DY=FMath::Abs(Tile.Y-Base.Y);
        if (Base.Kind==Pillar) return DX==2 && DY==2;
        return Base.Side() && (Base.Turn%2?(DX==0 && DY==2):(DY==0 && DX==2));
    };
    if (Supported(A,B) || Supported(B,A)) return false;
    if (EdgeA && EdgeB && (A.X!=B.X || A.Y!=B.Y)) return false;
    if (((A.Kind==FlatRoof && B.Kind==Floor && B.Level==A.Level+1) ||
         (B.Kind==FlatRoof && A.Kind==Floor && A.Level==B.Level+1)) && A.X==B.X && A.Y==B.Y) return true;
    if (A.Kind==Ridge || B.Kind==Ridge)
        if (A.Kind==Roof || B.Kind==Roof || (A.Kind==Ridge && B.Kind==Ridge)) return false;
    if ((A.Kind==Roof && B.Kind==Roof) || (A.Kind==Roof && EdgeB && A.Level==B.Level) ||
        (B.Kind==Roof && EdgeA && A.Level==B.Level)) return false;
    for (auto& U:Boxes(A)) for (auto& V:Boxes(B))
    {
        const FBox X=U.Bounds(), Y=V.Bounds();
        const FVector D=X.Max.ComponentMin(Y.Max)-X.Min.ComponentMax(Y.Min);
        if (D.X>5 && D.Y>5 && D.Z>5) return true;
    }
    return false;
}
// Reserve the full horizontal footprint on both storeys, including projecting trim.
FString Boundary(const FTimberKit& Kit,const FPart& Part)
{
    for (const auto& Box:Boxes(Part))
    {
        const FBox Bounds=Box.Bounds().ExpandBy(16.);
        auto Touches=[&](FVector2D Center,double Radius)
        {
            const FVector P(Center,0);
            return FVector::DistSquared2D(P,Bounds.GetClosestPointTo(P))<=Radius*Radius;
        };
        if (Bounds.Min.X < -10980 || Bounds.Min.Y < -10980 || Bounds.Max.X>10980 || Bounds.Max.Y>10980)
            return TEXT("Beyond the map edge");
        if (Touches(Kit.BonfireCenter,Kit.BonfireRadius)) return TEXT("Reserved for bonfire upgrades");
        if (Touches(Kit.VillageCenter,Kit.Radius)) return TEXT("Reserved for the village");
        for (const auto& Lot:Kit.Lots)
            if (Bounds.Max.X>Lot.X && Bounds.Min.X<Lot.Z && Bounds.Max.Y>Lot.Y && Bounds.Min.Y<Lot.W)
                return TEXT("Reserved for the town");
    }
    return FString();
}
FPlan Check(const ACampState& State,const ACamper& Actor,int32 Kind,int32 Turn,FVector Aim,int32 Anchor)
{
    auto Out=Snap(Kind,Turn,Aim,Anchor,State.Parts);
    auto& P=Out.Piece;
    auto Reject=[&](const TCHAR* Hint){ Out.Hint=Hint;return Out; };
    if (!Out.Allowed()) return Out;
    if (!State.Kit.Prices.IsValidIndex(Kind)) return Reject(TEXT("Loading building kit"));
    if (State.Parts.Num()>=MaxPieces) return Reject(TEXT("Village piece limit reached"));
    if (FVector::Distance(Actor.GetActorLocation(),P.At())>Reach ||
        FVector::Distance(Actor.GetActorLocation(),Aim)>Reach+150) return Reject(TEXT("Move closer"));
    if (const FPart* Target=Find(State.Parts,Anchor))
        if (!Boxes(*Target).ContainsByPredicate([&](const FBoxPart& B){return B.Bounds().ExpandBy(12).IsInsideOrOn(Aim);}))
            return Reject(TEXT("Aim at the piece"));
    Out.Hint=Boundary(State.Kit,P);
    if (!Out.Allowed()) return Out;
    for (const auto& S:State.Field.Sites)
    {
        if (S.Damage<0 || S.Loose() || !(S.Tree() || S.Rock())) continue;
        for (const auto& B:Boxes(P))
        {
            if (B.Bounds().Min.Z>180 && S.Rock()) continue;
            if (FVector::Dist2D(S.Point,B.Bounds().GetClosestPointTo(S.Point))<(S.Tree()?38:95)*S.Size)
                return Reject(TEXT("Gather the resource first"));
        }
    }
    for (const auto& B:State.Parts)
        if (Intersects(P,B)) return Reject(TEXT("That space is occupied"));
    if (Occupied(State,P)) return Reject(TEXT("A player is in the way"));
    const auto& Cost=State.Kit.Prices[Kind];
    if (State.Field.Wood<Cost.Wood || State.Field.Stone<Cost.Stone) return Reject(TEXT("Gather more materials"));
    return Out;
}

Json FBook::Record(const FPart& P) const
{
    auto Obj=MakeShared<FJsonObject>(),Price=MakeShared<FJsonObject>();
    const FReceipt& R=Paid.FindChecked(P.Id);
    Obj->SetStringField(TEXT("id"),P.Key());
    Obj->SetStringField(TEXT("kind"),TEXT("building"));
    Obj->SetStringField(TEXT("piece"),Kit.Prices[P.Index()].Key);
    if (const FString* Name=Signs.Find(P.Id)) Obj->SetStringField(TEXT("sign"),*Name);
    Obj->SetStringField(TEXT("builder"),R.Builder);
    Obj->SetNumberField(TEXT("level"),P.Level);
    Obj->SetNumberField(TEXT("turn"),P.Turn);
    Obj->SetNumberField(TEXT("yaw"),(2-P.Turn)*PI/2);
    Obj->SetBoolField(TEXT("open"),P.Open);
    const FVector V=P.At();
    Values Pos;
    for (double D:{V.Y/100,V.Z/100,-V.X/100}) Pos.Add(MakeShared<FJsonValueNumber>(D));
    Obj->SetArrayField(TEXT("pos"),Pos);
    Price->SetNumberField(TEXT("wood"),R.Wood);
    Price->SetNumberField(TEXT("stone"),R.Stone);
    Obj->SetObjectField(TEXT("paid"),Price);
    return Obj;
}
void FBook::Snapshot(const Json& Root) const
{
    Json Rows=MakeShared<FJsonObject>();
    for (auto& P:Pieces)
    {
        Json Edit=MakeShared<FJsonObject>();
        Edit->SetStringField(TEXT("op"),TEXT("add"));
        Edit->SetObjectField(TEXT("fields"),Record(P));
        Rows->SetObjectField(P.Key(),Edit);
    }
    Root->SetBoolField(TEXT("carving_kit"),CarvingKit);
    Root->SetObjectField(TEXT("object_changes"),Rows);
    Root->SetNumberField(TEXT("next_piece_id"),Next);
}
bool FBook::Restore(const Json& Root)
{
    const Json* Rows=nullptr;
    if (Root->GetNumberField(TEXT("schema_version"))>=5 && !Root->TryGetBoolField(TEXT("carving_kit"),CarvingKit)) return false;
    if (!Root->TryGetObjectField(TEXT("object_changes"),Rows) || (*Rows)->Values.Num()>MaxPieces ||
        !Number(Root,TEXT("next_piece_id"),Next,1)) return false;
    for (auto& Pair:(*Rows)->Values)
    {
        const Json *Edit=nullptr,*Obj=nullptr,*Price=nullptr;
        const Values* Pos=nullptr;
        FString Key(Pair.Key.ToView()),Kind,Name,Op;
        FReceipt Receipt;
        FPart P;
        double X,Y,Z;
        if (!Pair.Value->TryGetObject(Edit) || !(*Edit)->TryGetStringField(TEXT("op"),Op) || Op!=TEXT("add") ||
            !(*Edit)->TryGetObjectField(TEXT("fields"),Obj) || !(*Obj)->TryGetStringField(TEXT("id"),Name) || Name!=Key ||
            !(*Obj)->TryGetStringField(TEXT("piece"),Kind) || !(*Obj)->TryGetStringField(TEXT("builder"),Receipt.Builder) ||
            Receipt.Builder.IsEmpty() || !Number(*Obj,TEXT("level"),P.Level,0,3) ||
            !Number(*Obj,TEXT("turn"),P.Turn,0,3) || !(*Obj)->TryGetBoolField(TEXT("open"),P.Open) ||
            !(*Obj)->TryGetObjectField(TEXT("paid"),Price) || !Number(*Price,TEXT("wood"),Receipt.Wood,0,999) ||
            !Number(*Price,TEXT("stone"),Receipt.Stone,0,999) ||
            !(*Obj)->TryGetArrayField(TEXT("pos"),Pos) || Pos->Num()!=3 ||
            !(*Pos)[0]->TryGetNumber(X) || !(*Pos)[1]->TryGetNumber(Y) || !(*Pos)[2]->TryGetNumber(Z) ||
            !(FMath::Abs(X)<110 && FMath::Abs(Z)<110)) return false;
        P.Id=FCString::Atoi(*Key.Mid(5));
        const int Entry=Kit.Prices.IndexOfByPredicate([&](auto& C){return C.Key==Kind;});
        if (Entry<0) return false;
        P.Kind=Entry%Count;
        P.Tier=Entry/Count;
        if ((*Obj)->HasField(TEXT("sign")))
        {
            FString Title;
            if (!CarvingKit || !P.Side() || Signs.Num()>=SignLimit ||
                !(*Obj)->TryGetStringField(TEXT("sign"),Title) || !ValidInscription(Title)) return false;
            Signs.Add(P.Id,Title);
        }
        P.X=FMath::RoundToInt(-Z*2);
        P.Y=FMath::RoundToInt(X*2);
        if (P.Id<=0 || P.Id>=Next || P.Key()!=Key || Paid.Contains(P.Id) || P.Kind<0 ||
            (P.Open && P.Kind!=Door) || !P.HeightAllowed() ||
            !P.At().Equals(FVector(-Z*100,X*100,Y*100),.01)) return false;
        Pieces.Add(P);
        Paid.Add(P.Id,Receipt);
    }
    return true;
}
}
