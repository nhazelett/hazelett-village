#include "Building.h"
#include "Camp.h"
#include "Valley.h"
#include "ValleyGrove.h"
#include "ValleyPaths.h"
#include "EngineUtils.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"
#include "Serialization/JsonSerializer.h"

namespace
{
using Json=TSharedPtr<FJsonObject>;
using List=TArray<TSharedPtr<FJsonValue>>;

bool Whole(const Json& Row,const TCHAR* Key,int32& Out,int32 Min,int32 Max)
{
    double V=0;
    if (!Row->TryGetNumberField(Key,V) || !(V>=Min && V<=Max) || V!=FMath::FloorToDouble(V)) return false;
    Out=int32(V);
    return true;
}
bool Named(const Json& Row,FString& Id,FString& Name)
{
    return Row->TryGetStringField(TEXT("id"),Id) && !Id.IsEmpty() && Id.Len()<=24 &&
        Row->TryGetStringField(TEXT("name"),Name) && !Name.IsEmpty() && Name.Len()<=40;
}
}

const FBuildKit& FBuildKit::Get()
{
    static const FBuildKit Kit=[]{ FBuildKit K; K.Valid=K.Load(); return K; }();
    return Kit;
}

bool FBuildKit::Load()
{
    FString Text;
    Json Root;
    int32 Format=0,Size=0;
    const List *Rows=nullptr;
    if (!FFileHelper::LoadFileToString(Text,*(FPaths::ProjectDir()/TEXT("World/building.json"))) ||
        !FJsonSerializer::Deserialize(TJsonReaderFactory<>::Create(Text),Root) || !Root ||
        !Whole(Root,TEXT("format"),Format,1,1) || !Whole(Root,TEXT("grid"),Size,200,200) ||
        !Whole(Root,TEXT("story"),Size,240,240) || !Whole(Root,TEXT("rise"),Size,150,150) ||
        !Whole(Root,TEXT("limit"),Limit,1,2048) || !Root->TryGetNumberField(TEXT("reach"),Reach) || !(Reach>=300.) ||
        !Root->TryGetNumberField(TEXT("ceiling"),Ceiling) || !(Ceiling>=500.)) return false;
    if (!Root->TryGetArrayField(TEXT("families"),Rows)) return false;
    for (const auto& V:*Rows)
    {
        const Json* Row=nullptr;
        FBuildFamily F;
        if (!V->TryGetObject(Row) || !Named(*Row,F.Id,F.Name)) return false;
        Families.Add(F);
    }
    if (!Root->TryGetArrayField(TEXT("shapes"),Rows) || Rows->Num()!=Build::Shapes) return false;
    for (const auto& V:*Rows)
    {
        const Json* Row=nullptr;
        FBuildShape S;
        if (!V->TryGetObject(Row) || !Named(*Row,S.Id,S.Name) || S.Id!=UTF8_TO_TCHAR(Build::Names[Shapes.Num()]) ||
            !Whole(*Row,TEXT("units"),S.Units,1,20)) return false;
        Shapes.Add(S);
    }
    if (!Root->TryGetArrayField(TEXT("patterns"),Rows) || Rows->Num()<1 || Rows->Num()>250) return false;
    for (const auto& V:*Rows)
    {
        const Json* Row=nullptr;
        const List* Kinds=nullptr;
        FBuildPattern P;
        FString Family;
        if (!V->TryGetObject(Row) || !Named(*Row,P.Id,P.Name) || FindPattern(P.Id)!=INDEX_NONE ||
            !(*Row)->TryGetStringField(TEXT("family"),Family) || !Whole(*Row,TEXT("level"),P.Level,1,100) ||
            !(*Row)->TryGetNumberField(TEXT("wood"),P.Wood) || !(*Row)->TryGetNumberField(TEXT("stone"),P.Stone) ||
            !(P.Wood>=0 && P.Stone>=0 && P.Wood+P.Stone>0 && P.Wood+P.Stone<20) ||
            !(*Row)->TryGetArrayField(TEXT("shapes"),Kinds) || Kinds->IsEmpty()) return false;
        P.Family=Families.IndexOfByPredicate([&](const auto& F){ return F.Id==Family; });
        for (const auto& K:*Kinds)
        {
            const int32 Index=FindShape(K->AsString());
            if (Index==INDEX_NONE) return false;
            P.Shapes|=1u<<Index;
        }
        (*Row)->TryGetStringField(TEXT("post"),P.Post);
        (*Row)->TryGetStringField(TEXT("found"),P.Found);
        if (P.Family==INDEX_NONE || (P.Post.IsEmpty() && (P.Shapes & (1u<<Build::Wall)))) return false;
        Patterns.Add(P);
    }
    for (int32 K=0;K<Build::Shapes;++K) if (First(K)==INDEX_NONE) return false;
    return true;
}
bool FBuildKit::Has(int32 Kind,int32 Pattern) const
{
    return Kind>=0 && Kind<Build::Shapes && Patterns.IsValidIndex(Pattern) && (Patterns[Pattern].Shapes & (1u<<Kind));
}
int32 FBuildKit::Wood(int32 Kind,int32 Pattern) const { return FMath::CeilToInt32(Shapes[Kind].Units*Patterns[Pattern].Wood-.01); }
int32 FBuildKit::Stone(int32 Kind,int32 Pattern) const { return FMath::CeilToInt32(Shapes[Kind].Units*Patterns[Pattern].Stone-.01); }
FString FBuildKit::Title(int32 Kind,int32 Pattern) const
{
    return Kind==Build::Lantern?Patterns[Pattern].Name:Patterns[Pattern].Name+TEXT("    ")+Shapes[Kind].Name;
}
int32 FBuildKit::FindShape(const FString& Id) const { return Shapes.IndexOfByPredicate([&](const auto& S){ return S.Id==Id; }); }
int32 FBuildKit::FindPattern(const FString& Id) const { return Patterns.IndexOfByPredicate([&](const auto& P){ return P.Id==Id; }); }
int32 FBuildKit::First(int32 Kind) const
{
    for (int32 I=0;I<Patterns.Num();++I) if (Has(Kind,I)) return I;
    return INDEX_NONE;
}

FBuiltPiece::FBuiltPiece(const Build::Piece& P):Id(P.Id)
{
    Place=uint32(P.X+2048)<<20 | uint32(P.Y+2048)<<8 | uint32(P.Turn)<<6 | uint32(P.Open)<<5 | uint32(P.Kind);
    Look=uint32(P.Z+32768)<<8 | uint32(P.Pattern);
}
Build::Piece FBuiltPiece::Open() const
{
    return {Id,int(Place&31),int(Look&255),int((Place>>20)&4095)-2048,int((Place>>8)&4095)-2048,
        int((Look>>8)&65535)-32768,int((Place>>6)&3),bool((Place>>5)&1)};
}

// ---- Saving. Pieces are stored by name, so the list can grow or change order.
Json FBuildBook::Record(const Build::Piece& P) const
{
    const auto& Kit=FBuildKit::Get();
    auto Row=MakeShared<FJsonObject>();
    Row->SetNumberField(TEXT("id"),P.Id);
    Row->SetStringField(TEXT("shape"),Kit.Shapes[P.Kind].Id);
    Row->SetStringField(TEXT("pattern"),Kit.Patterns[P.Pattern].Id);
    Row->SetNumberField(TEXT("x"),P.X);
    Row->SetNumberField(TEXT("y"),P.Y);
    Row->SetNumberField(TEXT("z"),P.Z);
    Row->SetNumberField(TEXT("turn"),P.Turn);
    if (P.Open) Row->SetBoolField(TEXT("open"),true);
    const auto& R=Paid.FindChecked(P.Id);
    Row->SetStringField(TEXT("builder"),R.Builder);
    Row->SetNumberField(TEXT("wood"),R.Wood);
    Row->SetNumberField(TEXT("stone"),R.Stone);
    return Row;
}
Json FBuildBook::Snapshot() const
{
    auto Root=MakeShared<FJsonObject>();
    List Rows=Strange;
    for (const auto& P:Pieces) Rows.Add(MakeShared<FJsonValueObject>(Record(P)));
    Root->SetNumberField(TEXT("format"),1);
    Root->SetNumberField(TEXT("next"),Next);
    Root->SetNumberField(TEXT("most"),Most);
    Root->SetArrayField(TEXT("pieces"),Rows);
    return Root;
}
bool FBuildBook::Restore(const Json& Root)
{
    *this=FBuildBook();
    if (!Root->HasField(TEXT("building"))) return true;
    const auto& Kit=FBuildKit::Get();
    const Json* Data=nullptr;
    const List* Rows=nullptr;
    int32 Format=0;
    if (!Root->TryGetObjectField(TEXT("building"),Data) || !Whole(*Data,TEXT("format"),Format,1,1) ||
        !Whole(*Data,TEXT("next"),Next,1,MAX_int32) || !Whole(*Data,TEXT("most"),Most,0,MAX_int32) ||
        !(*Data)->TryGetArrayField(TEXT("pieces"),Rows) || Rows->Num()>Kit.Limit) return false;
    for (const auto& V:*Rows)
    {
        const Json* Row=nullptr;
        FString Kind,Pattern;
        Build::Piece P;
        FBuildReceipt R;
        if (!V->TryGetObject(Row) || !Whole(*Row,TEXT("id"),P.Id,1,Next-1) || Paid.Contains(P.Id) ||
            !(*Row)->TryGetStringField(TEXT("shape"),Kind) || !(*Row)->TryGetStringField(TEXT("pattern"),Pattern) ||
            !Whole(*Row,TEXT("x"),P.X,-Build::Span,Build::Span) || !Whole(*Row,TEXT("y"),P.Y,-Build::Span,Build::Span) ||
            !Whole(*Row,TEXT("z"),P.Z,-30000,30000) || !Whole(*Row,TEXT("turn"),P.Turn,0,3) ||
            !(*Row)->TryGetStringField(TEXT("builder"),R.Builder) || R.Builder.IsEmpty() ||
            !Whole(*Row,TEXT("wood"),R.Wood,0,999) || !Whole(*Row,TEXT("stone"),R.Stone,0,999)) return false;
        P.Kind=Kit.FindShape(Kind);
        P.Pattern=Kit.FindPattern(Pattern);
        if (!Kit.Has(P.Kind,P.Pattern)) { Strange.Add(V); continue; }
        (*Row)->TryGetBoolField(TEXT("open"),P.Open);
        if (!Build::OnLattice(P) || (P.Open && !Build::Opens(P.Kind))) return false;
        Pieces.push_back(P);
        Paid.Add(P.Id,R);
    }
    return true;
}

namespace Works
{
double Soil(double X,double Y)
{
    const Vale::XY P{X*.01,Y*.01};
    return Vale::InsideGlen(P)?0.:100.*Vale::Ground(P);
}
const Build::Piece* Find(const std::vector<Build::Piece>& All,int32 Id)
{
    if (Id>0) for (const auto& P:All) if (P.Id==Id) return &P;
    return nullptr;
}
std::vector<Build::Piece> Nearby(const std::vector<Build::Piece>& All,FVector At,double Radius)
{
    std::vector<Build::Piece> Out;
    for (const auto& P:All)
        if (FMath::Abs(P.X*Build::Side-At.X)<Radius && FMath::Abs(P.Y*Build::Side-At.Y)<Radius) Out.push_back(P);
    return Out;
}

static FRotator Turned(int32 Turn) { return FRotator(0,90.*Turn,0); }
FTransform BodyPose(const Build::Piece& P)
{
    const FRotator Turn=Turned(P.Turn);
    FVector At=ToWorld(P.At());
    if (!Build::Opens(P.Kind))
    {
        // A floor on a wall shares its top with it. A hair's width keeps them apart.
        if (P.Kind==Build::Floor) At.Z+=.4;
        return FTransform(Turn,At);
    }
    // Doors and gates are modelled from the hinge.
    At+=Turn.RotateVector(FVector(0,P.Kind==Build::Door?-59.:-90.,0));
    return FTransform(FRotator(0,90.*P.Turn+(P.Open?88.:0.),0),At);
}
static FTransform Pose(const FTransform& Home,const Build::Box& B)
{
    return FTransform(FRotator(B.Pitch,B.Yaw,0),ToWorld(B.At),ToWorld(B.Size)*.01)*Home;
}
TArray<FTransform> Boxes(const Build::Piece& P)
{
    TArray<FTransform> Out;
    const FTransform Home(Turned(P.Turn),ToWorld(P.At()));
    Build::Solids(P,[&](const Build::Box& B){ Out.Add(Pose(Home,B)); });
    return Out;
}
bool Touches(const Build::Piece& P,FVector Pawn)
{
    if (FVector::DistSquared2D(ToWorld(P.At()),Pawn)>FMath::Square(320.)) return false;
    for (const auto& Box:Boxes(P)) for (double Z:{-52.,0.,52.})
    {
        const FVector Local=Box.GetRotation().UnrotateVector(Pawn+FVector(0,0,Z)-Box.GetLocation());
        const FVector Half=Box.GetScale3D()*50.;
        if ((Local.GetAbs()-Half).ComponentMax(FVector::ZeroVector).SizeSquared()<36.*36.) return true;
    }
    return false;
}
double Gap(const Build::Piece& P,FVector At)
{
    const FVector D=Turned(P.Turn).UnrotateVector(At-ToWorld(P.At())).GetAbs();
    FVector2D Half(10,100);
    if (P.Kind==Build::Floor || Build::Slope(P.Kind)) Half={100,100};
    else if (P.Kind==Build::Stairs) Half={200,95};
    else if (P.Kind==Build::Pillar || P.Kind==Build::Lantern) Half={15,15};
    return FVector2D(FMath::Max(0.,D.X-Half.X),FMath::Max(0.,D.Y-Half.Y)).Size();
}
bool Covers(const std::vector<Build::Piece>& All,FVector At,double Reach)
{
    for (const auto& P:All) if (P.Z*Build::Step<At.Z+420. && Gap(P,At)<Reach) return true;
    return false;
}
FVector Free(const std::vector<Build::Piece>& All,FVector Pawn)
{
    const auto Near=Nearby(All,Pawn,500.);
    auto Stuck=[&](FVector P)
    {
        for (const auto& B:Near) if (Touches(B,P)) return true;
        return false;
    };
    // Straight up always ends on a floor or a roof.
    for (int32 I=0;I<90;++I,Pawn.Z+=20.) if (!Stuck(Pawn)) break;
    return Pawn;
}

const TCHAR* Site(const Build::Piece& P)
{
    const auto Earth=Build::Beneath(P,Soil);
    const double Z=P.Z*Build::Step;
    if (Z-Earth.Low>FBuildKit::Get().Ceiling) return TEXT("That's as high as it goes.");
    if (P.Kind==Build::Floor && Earth.High>Z+3.) return TEXT("The ground is too high here.");
    const FTransform Home(Turned(P.Turn),ToWorld(P.At()));
    const double X=P.Kind==Build::Stairs?200.:P.Kind==Build::Floor || Build::Slope(P.Kind)?100.:10.;
    const double Y=P.Kind==Build::Pillar || P.Kind==Build::Lantern?15.:100.;
    const auto& Land=Vale::Land();
    for (int32 I=-1;I<=1;++I) for (int32 J=-1;J<=1;++J)
    {
        const FVector W=Home.TransformPosition(FVector(I*X,J*Y,0));
        const Vale::XY Q{W.X*.01,W.Y*.01};
        if (Q.Box()>905.) return TEXT("The valley ends here.");
        if (Vale::InsideGlen(Q,1.)) return TEXT("This ground belongs to the village. Walk a little farther out.");
        if (Vale::OnBridge(Q,1.2) || Vale::OnPier(Q,1.2) || Vale::InMill(Q,1.5) || Vale::InGorge(Q) ||
            (Q-Vale::Beacon).Len()<13. || (Q-Vale::StoneRing).Len()<12. || (Q-Vale::WindWell).Len()<11. ||
            (Q-Vale::SaltRack).Len()<6. || (Q-Vale::ReedHide).Len()<8.) return TEXT("Leave some room around this place.");
        // An upper floor may reach over a path or the edge of a pond.
        if (Z>100.*Vale::Ground(Q)+215.) continue;
        if (Land.Sample(Q,&Vale::Vertex::Bank)<.65) return TEXT("Too close to the water.");
        if (Vale::PathEdge(Q)<.28) return TEXT("Leave the path open.");
    }
    return nullptr;
}

FString Refuse(const ACampState& State,const ACamper& Player,const Build::Piece& P)
{
    const auto& Kit=FBuildKit::Get();
    if (!State.Field.bOpen || !Kit.Has(P.Kind,P.Pattern)) return TEXT("You can't build that yet.");
    const auto& Pattern=Kit.Patterns[P.Pattern];
    if (!Pattern.Known(Player.Skills.Level(TEXT("building")),State.Story.Hunt.For(Player.Slot).Patterns) && Pattern.Found.Len())
        return Pattern.Name+TEXT(" has to be found in the Deep Wood first.");
    if (Player.Skills.Level(TEXT("building"))<Pattern.Level)
        return FString::Printf(TEXT("%s needs Building level %d."),*Pattern.Name,Pattern.Level);
    if (int32(State.Works.size())>=Kit.Limit) return TEXT("The village has all the pieces it can hold.");
    if (FVector::Dist(Player.GetActorLocation(),ToWorld(Build::Handle(P)))>Kit.Reach) return TEXT("Move closer.");
    const auto Near=Nearby(State.Works,ToWorld(P.At()),900.);
    if (!Build::Held(P,Near,Soil)) return P.Kind==Build::Door?TEXT("A door needs a doorway."):TEXT("It needs something to stand on.");
    switch (Build::Conflict(P,Near))
    {
    case Build::Taken: return TEXT("There's already something here.");
    case Build::HasDoor: return TEXT("This doorway has a door.");
    case Build::Headroom: return TEXT("Leave the stairs open above.");
    case Build::Attic: return TEXT("The roof is in the way.");
    default: break;
    }
    if (const auto* Reason=Site(P)) return Reason;

    const FVector At=ToWorld(P.At());
    const TCHAR* Growing=nullptr;
    auto Look=[&](const FGatherSite& S)
    {
        if (S.Damage<0 || Growing || !(S.Tree() || S.Rock()) || At.Z>S.Point.Z+(S.Tree()?420.:110.*S.DisplayScale())) return;
        if (Gap(P,S.Point)<S.Width()+12.) Growing=S.Tree()?TEXT("Clear that tree first."):TEXT("Clear that rock first.");
    };
    for (const auto& S:State.Field.Sites) Look(S);
    const auto& Grove=FValleyGrove::Get();
    Grove.Around(At,420.,[&](int32 I){ Look(State.Field.At(State.Field.Sites.Num()+I)); });
    if (Growing) return Growing;
    if (P.Z*Build::Step<Soil(At.X,At.Y)+200.)
    {
        for (const auto& Bush:Grove.Berries) if (Gap(P,Bush)<69.) return TEXT("Leave the berries room to grow.");
        for (const auto& Bed:State.Story.Farm.Beds) if (Gap(P,Bed.At)<Bed.Extent()+4.) return TEXT("Leave the garden clear.");
    }
    // A new floor lifts whoever is standing on the grass. Nothing else does.
    if (P.Kind!=Build::Floor)
        for (TActorIterator<ACamper> It(State.GetWorld());It;++It)
            if (It->Slot && !It->bInWood && Touches(P,It->GetActorLocation())) return TEXT("Someone is standing there.");
    const int32 Wood=Kit.Wood(P.Kind,P.Pattern),Stone=Kit.Stone(P.Kind,P.Pattern);
    if (State.Field.Wood<Wood) return FString::Printf(TEXT("Needs %d wood. The village has %d."),Wood,State.Field.Wood);
    if (State.Field.Stone<Stone) return FString::Printf(TEXT("Needs %d stone. The village has %d."),Stone,State.Field.Stone);
    return {};
}

FString MeshName(int32 Trim,const Build::Piece& P)
{
    static const TCHAR* Trims[Build::Trims]={TEXT(""),TEXT("footing"),TEXT("post"),TEXT("gable"),TEXT("rise"),TEXT("eave"),
        TEXT("eavehip"),TEXT("verge_l"),TEXT("verge_r"),TEXT("verge_le"),TEXT("verge_re"),TEXT("ridge"),TEXT("ridge_l"),TEXT("ridge_r")};
    const auto& Kit=FBuildKit::Get();
    const auto& Pattern=Kit.Patterns[P.Pattern];
    if (Trim==Build::Footing) return TEXT("BK_footing_stone");
    if (Trim==Build::Post) return TEXT("BK_post_")+Pattern.Post;
    return TEXT("BK_")+(Trim==Build::Body?Kit.Shapes[P.Kind].Id:FString(Trims[Trim]))+TEXT("_")+Pattern.Id;
}
}
