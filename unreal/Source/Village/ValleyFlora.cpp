#include "ValleyScene.h"
#include "WheatFields.h"
#include "ValleyFalls.h"
#include "ValleyGrove.h"
#include "ValleyLife.h"
#include "Camp.h"
#include "CampJournal.h"
#include "CampScenery.h"
#include "Components/InstancedStaticMeshComponent.h"
#include "Engine/StaticMesh.h"
#include "Materials/MaterialInstanceDynamic.h"

namespace ValeView
{
using Bed=UInstancedStaticMeshComponent;

static Bed* Garden(ACampState& State,const TCHAR* Name,int Distance,bool Shadow=false,
    UMaterialInterface* Parent=nullptr,bool* UsePrimitive=nullptr)
{
    auto* M=NewObject<Bed>(&State);
    M->SetCanEverAffectNavigation(false);
    M->SetCollisionProfileName(TEXT("NoCollision"));
    M->SetGenerateOverlapEvents(false);
    M->SetCastShadow(Shadow);
    if(!CampScenery::Dress(*M,Name,Parent))
    {
        if(!UsePrimitive)return nullptr;
        *UsePrimitive=true;
        const bool Tree=FStringView(Name).StartsWith(TEXT("Crown"));
        M->SetStaticMesh(LoadObject<UStaticMesh>(nullptr,Tree?TEXT("/Engine/BasicShapes/Cone.Cone"):
            TEXT("/Engine/BasicShapes/Sphere.Sphere")));
        auto* Base=LoadObject<UMaterialInterface>(nullptr,TEXT("/Engine/BasicShapes/BasicShapeMaterial.BasicShapeMaterial"));
        if(auto* Color=M->CreateDynamicMaterialInstance(0,Base))
            Color->SetVectorParameterValue(TEXT("Color"),Tree?FLinearColor(.06f,.19f,.09f):FLinearColor(.22f,.23f,.21f));
    }
    M->SetCullDistances(FMath::Max(Distance-700,0),Distance);
    M->RegisterComponent();
    return M;
}

static void Trunk(Mesh& Wall,FVector P,double Radius,double Height)
{
    // A single query mesh per grove, shared by headless peers. No tick, body
    // or replicated actor per tree. Caps stay above a standing jump.
    constexpr int Sides=7;
    const int Base=Wall.Points.Num();
    for(int I=0;I<Sides;++I)
    {
        const double A=2.*UE_DOUBLE_PI*I/Sides;
        const FVector Foot=P+FVector(FMath::Cos(A)*Radius,FMath::Sin(A)*Radius,-64);
        Wall.Points.Add(Foot);
        Wall.Points.Add(Foot+FVector(0,0,Height+64));
        const int S=Base+I*2,T=Base+((I+1)%Sides)*2;
        Wall.Indices.Append({S,T+1,T,S,S+1,T+1});
        if(I>=2) Wall.Indices.Append({Base+1,S+1,S-1});
    }
}

} // namespace ValeView

// A standing wood is instanced. Only a small ring around the camera needs
// individual crowns, cut surfaces and animation. Collision is authoritative
// even on machines that never draw a tree.
struct FValleyTimber
{
    struct FTile
    {
        TArray<int32> Sites;
        UProceduralMeshComponent *Wall=nullptr,*Far=nullptr;
    };
    TMap<FIntPoint,FTile> Tiles;
    TSet<int32> Near,Cleared;
    TArray<int32> Slots;
    UInstancedStaticMeshComponent* Tops[13]{};
    UInstancedStaticMeshComponent* Bases[8]{};
    bool Primitive[13]{};
    static int Kind(const FGatherSite& Site){return Site.Variant+(Site.Rock()?8:0);}
    FTransform ScenePose(const FGatherSite& S) const
    {
        if(!Primitive[Kind(S)])return S.BodyTransform();
        // A checkout without the private meshes still shows every resource
        // before the player gets close enough for its individual animation.
        const double K=S.DisplayScale();
        const auto Size=(S.Tree()?FVector(3.4,3.4,7.):FVector(1.74,1.62,1.48))*K;
        return FTransform(FQuat::Identity,S.Point+FVector(0,0,(S.Tree()?350.:38.)*K),Size);
    }
    static FIntPoint Tile(const FGatherSite& S)
    {
        return {FMath::FloorToInt32(S.Point.X/16000.),FMath::FloorToInt32(S.Point.Y/16000.)};
    }
    void Show(int32 I)
    {
        if(!Slots.IsValidIndex(I))return;
        const auto& S=FValleyGrove::Get().Sites[I];
        // Never remove an ISM entry. Other trees must keep their indices
        // when a group of players works in the same batch.
        const bool Hide=Near.Contains(I) || Cleared.Contains(I);
        auto Set=[&](UInstancedStaticMeshComponent* Batch,FTransform Pose)
        {
            if(!Batch)return;
            if(Hide)Pose.SetScale3D(FVector::ZeroVector);
            Batch->UpdateInstanceTransform(Slots[I],Pose,false,true,true);
        };
        Set(Tops[Kind(S)],ScenePose(S));
        if(S.Tree())Set(Bases[S.Variant],S.FootTransform());
    }
    void Rebuild(ACampState& State,FIntPoint Key)
    {
        using namespace ValeView;
        FTile& Patch=Tiles.FindChecked(Key);
        Mesh Hit,Distance;
        for(int32 I:Patch.Sites)
        {
            if(Cleared.Contains(I))continue;
            const auto& S=FValleyGrove::Get().Sites[I];
            Trunk(Hit,S.Point,S.Width(),S.Tree()?405.:105.*S.DisplayScale());
            if(!State.Valley->Backdrop || !S.Tree() || S.Size>2.f)continue;
            constexpr double Height[]={836.,671.,837.,886.,782.,698.,845.,955.};
            constexpr double Width[]={173.,254.,184.,442.,213.,191.,206.,342.};
            const double R=Width[S.Variant]*S.Size,T=(Height[S.Variant]-73.)*S.Rise+73.*S.Bole();
            const FColor Hue(S.Variant==3?255:0,uint8(-S.Yaw*40.1),S.Variant>=4?255:0);
            const int B=Distance.Points.Num();
            for(const auto& Side:{FVector2D(-1.,0.),FVector2D(1.,0.),FVector2D(1.,1.),FVector2D(-1.,1.)})
            {
                const double H=Side.Y*T,Y=Side.X*R;
                Distance.Add(S.Point+FVector(0,Y,H),FVector::ForwardVector,Hue,{(Side.X+1.)*.5,Side.Y},{Y,H});
            }
            Distance.Indices.Append({B,B+2,B+1,B,B+3,B+2});
        }
        auto Refresh=[&](Mesh& Data,UProceduralMeshComponent*& Component,bool Solid)
        {
            if(!Component)
            {
                const auto Id=FString::Printf(TEXT("%s_%d_%d"),Solid?TEXT("Bark"):TEXT("Distant"),Key.X,Key.Y);
                Component=Data.Build(State,*Id,Solid?Surface::Hidden:Surface::Paint,Solid,false);
                if(!Component)return;
                if(Solid)Component->CanCharacterStepUpOn=ECB_No;
                else
                {
                    Component->SetMaterial(0,State.Valley->Backdrop);
                    Component->SetCullDistance(166000.f);
                }
            }
            else if(Data.Indices.IsEmpty())Component->ClearMeshSection(0);
            else Component->CreateMeshSection(0,Data.Points,Data.Indices,Data.Normals,Data.UV,Data.Detail,
                Data.Trail,{},Data.Color,Data.Tangents,Solid);
        };
        Refresh(Hit,Patch.Wall,true);
        if(State.Valley->Backdrop)Refresh(Distance,Patch.Far,false);
    }
};

void FValleyScene::SyncTimber(ACampState& State)
{
    if(!Timber)return;
    TSet<int32> Next;
    for(const auto& Pair:State.Field.Changed)
        if(Pair.Value.Damage<0 && !Pair.Value.Loose())Next.Add(Pair.Key-State.Field.Sites.Num());
    TSet<int32> Changed=Next.Difference(Timber->Cleared);
    Changed.Append(Timber->Cleared.Difference(Next));
    Timber->Cleared=MoveTemp(Next);
    TSet<FIntPoint> Dirty;
    for(int32 I:Changed)
    {
        Timber->Show(I);
        Dirty.Add(FValleyTimber::Tile(FValleyGrove::Get().Sites[I]));
    }
    for(const auto& Tile:Dirty)Timber->Rebuild(State,Tile);
}

void FValleyScene::CloseUp(int32 Site,bool Show)
{
    if(!Timber || Timber->Near.Contains(Site)==Show)return;
    if(Show)Timber->Near.Add(Site);
    else Timber->Near.Remove(Site);
    Timber->Show(Site);
}

bool FValleyScene::IsFelled(int32 Site) const
{
    return Timber && Timber->Cleared.Contains(Site);
}

static bool InWheat(const FVector& At) { return Grain::Cultivated({At.X*.01,At.Y*.01},1.); }

void FValleyScene::Prune(const ACampState& State,const TArray<FVector>& Changed)
{
    auto* M=Bushes.Get();
    if(!M || Changed.IsEmpty())return;
    const auto& All=FValleyGrove::Get().Brush;
    bool Moved=false;
    for(int32 I=0;I<All.Num();++I)
    {
        const FVector At=All[I].GetLocation();
        bool Close=false;
        for(const auto& P:Changed)if(FVector::DistSquared2D(P,At)<FMath::Square(420.)){Close=true;break;}
        if(!Close)continue;
        FTransform Pose=All[I];
        if(InWheat(At) || Works::Covers(State.Works,At,95.))Pose.SetScale3D(FVector(.001));
        M->UpdateInstanceTransform(I,Pose,false,false,true);
        Moved=true;
    }
    if(Moved)M->MarkRenderStateDirty();
}

namespace ValeView
{
void Woods(ACampState& State)
{
    const auto& A=FValleyGrove::Get();
    const bool Show=CampScenery::Visible(State);
    State.Valley->Timber=MakeShared<FValleyTimber>();
    auto& Forest=*State.Valley->Timber;
    TArray<FTransform> Plant[13],Roots[8];
    if(Show)
    {
        if(auto* Far=CampScenery::Shader(TEXT("M_ValeFar")))
            State.Valley->Backdrop=UMaterialInstanceDynamic::Create(Far,&State);
        auto* Brush=CampScenery::Shader(TEXT("M_ValeHedge"));
        if(auto* Bushes=Garden(State,TEXT("bush_wild"),6800,false,Brush))
        {
            // Prune finds a bush by its number, so a bush in the wheat
            // shrinks away and keeps its place in the list.
            auto Shrubs=A.Brush;
            for(auto& Placement:Shrubs)if(InWheat(Placement.GetLocation()))Placement.SetScale3D(FVector(.001));
            Bushes->AddInstances(Shrubs,false,false,false);
            State.Valley->Bushes=Bushes;
        }
        Forest.Slots.SetNum(A.FirstLoose);
    }
    int32 RockCount=0;
    for(int32 I=0;I<A.FirstLoose;++I)
    {
        const auto& S=A.Sites[I];
        Forest.Tiles.FindOrAdd(FValleyTimber::Tile(S)).Sites.Add(I);
        if(S.Rock())++RockCount;
        if(!Show)continue;
        const int K=Forest.Kind(S);
        if(Plant[K].IsEmpty())
        {
            if(S.Tree())
            {
                Forest.Bases[K]=Garden(State,*(TEXT("Roots")+FString::FromInt(S.Variant)),17500,true);
                Forest.Tops[K]=Garden(State,*S.ModelName(),28700,true,nullptr,&Forest.Primitive[K]);
            }
            else Forest.Tops[K]=Garden(State,*S.ModelName(),15900,true,nullptr,&Forest.Primitive[K]);
        }
        if(S.Tree())Roots[K].Add(S.FootTransform());
        Forest.Slots[I]=Plant[K].Add(Forest.ScenePose(S));
    }
    if(Show)
    {
        for(int32 K=0;K<13;++K)if(Forest.Tops[K])Forest.Tops[K]->AddInstances(Plant[K],false,false,false);
        for(int32 K=0;K<8;++K)if(Forest.Bases[K])Forest.Bases[K]->AddInstances(Roots[K],false,false,false);
    }
    for(const auto& Tile:Forest.Tiles)Forest.Rebuild(State,Tile.Key);
    CAMP_LOG(Display,TEXT("VALLEY grove trunks=%d stones=%d finds=%d tiles=%d"),
        A.FirstLoose-RockCount,RockCount,A.Sites.Num()-A.FirstLoose,Forest.Tiles.Num());
}

static void Sow(FValleyScene::Patch& Patch,FIntPoint Cell,const ACampState& State)
{
    Patch.Cell=Cell;
    TArray<FTransform> Clumps[8];
    const auto& A=Vale::Land();
    FRandomStream R(57113+Cell.X*122411+Cell.Y*8779);
    Patch.Dirty=false;
    const XY Root={Cell.X*24.,Cell.Y*24.};
    TArray<FBox> Foundations;
    const FVector Center=At(Root+XY{12.,12.},0.);
    for(const auto& Bed:State.Story.Farm.Beds)
    {
        if(FVector::DistSquared2D(Bed.At,Center)>FMath::Square(2350.))continue;
        const FVector Size(Bed.Side*FFarmRules::Get().Square*.71+14.);
        Foundations.Emplace(Bed.At-Size,Bed.At+Size);
    }
    for(const auto& Piece:State.Works)
    {
        const FVector Spot=Works::ToWorld(Piece.At());
        if(FMath::Abs(Spot.X-Center.X)>1500. || FMath::Abs(Spot.Y-Center.Y)>1500. ||
            Spot.Z>Works::Soil(Spot.X,Spot.Y)+190.)continue;
        const bool Wide=Piece.Kind==Build::Floor || Piece.Kind==Build::Stairs;
        if(!Wide && !Build::Edge(Piece.Kind))continue;
        const double Along=Piece.Kind==Build::Stairs?200.:Wide?100.:9.;
        const FVector Size=Piece.Turn%2?FVector(100.,Along,100.):FVector(Along,100.,100.);
        Foundations.Emplace(Spot-Size,Spot+Size);
    }
    for(int I=0;I<22;++I)for(int J=0;J<22;++J)
    {
        // Independent seeds keep nearby tufts still when a floor is placed.
        R.Initialize(57113+Cell.X*122411+Cell.Y*8779+I*27179+J*433);
        const XY P=Root+XY{(I+R.FRandRange(.1,.9))*24./22.,(J+R.FRandRange(.1,.9))*24./22.};
        if(Grain::Cultivated(P,.26) || Vale::InsideGlen(P,-.35) || Vale::Scoured(P) || Vale::OnBridge(P,1.) || Vale::OnPier(P,.51) || (P-Vale::Beacon).Len()<5.25 || Vale::InMill(P,.35))continue;
        if (Foundations.ContainsByPredicate([&](const FBox& B)
            {return P.X*100.>=B.Min.X && P.X*100.<=B.Max.X && P.Y*100.>=B.Min.Y && P.Y*100.<=B.Max.Y;})) continue;
        const double Path=Vale::PathEdge(P);
        const double Bank=A.Sample(P,&Vale::Vertex::Bank);
        const double Wild=Vale::Noise(P,6.)+.5*Vale::Noise(P,2.7);
        const double Pine=A.Sample(P,&Vale::Vertex::Conifer);
        const double Leaf=A.Sample(P,&Vale::Vertex::Orchard);
        const double Soil=Vale::Ground(P);
        const double Dx=Vale::Ground(P+XY{.5,0})-Vale::Ground(P-XY{.5,0});
        const double Dy=Vale::Ground(P+XY{0,.5})-Vale::Ground(P-XY{0,.5});
        const auto Normal=FVector(-Dx,-Dy,1).GetSafeNormal();
        const FQuat Rot=FQuat::FindBetweenNormals(FVector::UpVector,Normal);
        const bool Grazed=ValeLife::Clearing(P,true);
        auto Place=[&](int Type,double Spread,double Height)
        {
            const FQuat Turn(FVector::UpVector,R.FRandRange(-UE_DOUBLE_PI,UE_DOUBLE_PI));
            if(Type==7 && ValeLife::Clearing(P))return;
            // Break up the identical dome outlines along the old building
            // meadow. Do this after drawing the angle to preserve the next
            // flower's seed, and bound the final plant before placing it.
            const double Twist=Type==7?Vale::Hash(Cell.X*22+I,Cell.Y*22+J):0.;
            const double Wide=Type==7?.79+.16*Twist:1.;
            const double Back=Type==7?.68-.177*Twist:1.;
            const double Tip=Type==7?.63+.255*Twist:Grazed?.31:1.;
            const FTransform Model(Rot*Turn,At(P,Soil-.014),FVector(Spread*Wide,Spread*Back,Height*Tip));
            if(!Foundations.IsEmpty() && Patch.Beds[Type] && Patch.Beds[Type]->GetStaticMesh())
            {
                // A daisy can poke through the edge of a floor even when its
                // root is outside the foundation. Bound every rotated stem.
                const auto Bounds=Patch.Beds[Type]->GetStaticMesh()->GetBoundingBox().TransformBy(Model);
                if(Foundations.ContainsByPredicate([&](const FBox& Box){return Box.IntersectXY(Bounds);}))return;
            }
            Clumps[Type].Add(Model);
        };
        const double K=R.FRandRange(.74,1.29);
        if(Bank<-.85) continue;
        if(Bank<1.17+Wild*.45 || Path<Wild*.36+R.FRandRange(-.25,.32))
        {
            if(R.FRand()<(Bank<1.2?.59:.14)) Place(5,K*1.31,K*1.19);
            if(Bank>-.32 && Bank<1.1 && Wild>.25 && Path>1.4)Place(1,K*1.46,K*4.3);
            if(Path>-.7 && Pine+Leaf>.37 && R.FRand()<.68)Place(6,K,K);
            continue;
        }
        const double Thick=K*(1.+.31*Wild)*(1.-.39*Pine);
        if(R.FRand()<.93-.31*Pine) Place(0,K*1.38,Thick);
        if(R.FRand()<.68-.19*Leaf)Place(1,K*1.59,Thick*(Bank<3.?2.54:1.11));
        if(Wild>.25 && R.FRand()<.43+.25*Pine)Place(2,K*1.28,K*(1.+.51*Pine));
        const bool Clearing=P.Box()<115. && P.Len()>53.;
        const double Bloom=Wild+.28*Vale::Noise(P,18.)+.26*Vale::Noise(P,1.4)+(Clearing?.18:0.);
        if(Bloom>.13 && R.FRand()<.24+.47*Bloom)
        {
            const int Species=(Leaf>.4 || Pine>.45 || (P.X<0 && Vale::Noise(P,28.)<.47))?4:3;
            Place(Species,K*(1.35+.55*Bloom),K*(1.23+.48*Bloom));
            if (Bloom>.56 && Path>1.1) Place(Species,K*1.27,K*1.52);
        }
        if (Clearing && Path>3.6 && Vale::Noise(P,17.)>.08 && R.FRand()<.041)
            Place(7,K*2.4,K*2.33);
        if((Pine+Leaf>.31 || Path<1.) && R.FRand()<.42)Place(6,K*1.2,K);
        if(Path>2. && Wild>.36 && R.FRand()<.068+.09*Pine)Place(7,K*1.3,K*1.1);
    }
    for(int I=0;I<8;++I)
    {
        if(auto* M=Patch.Beds[I])
        {
            M->ClearInstances();
            if(!Clumps[I].IsEmpty()) M->AddInstances(Clumps[I],false,false,false);
        }
    }
}

void Meadow(ACampState& State,FValleyScene& View,XY P)
{
    // Only the local viewer needs individual blades. Recycle a bounded ring
    // just outside the cull range. Collision never depends on the ring.
    FIntPoint Here(FMath::FloorToInt(P.X/24.),FMath::FloorToInt(P.Y/24.));
    if(View.Meadow.Num()==25)
    {
        FIntPoint Centre(0,0);
        for(const auto& Patch:View.Meadow)Centre+=Patch.Cell;
        Centre.X/=25;
        Centre.Y/=25;
        // The last instance is culled at 45.7 m. Only recycle the 48 m
        // edge after the walker has left the seam by at least 1.7 m.
        if(FMath::Abs(P.X-(Centre.X+.5)*24.)<13.7)Here.X=Centre.X;
        if(FMath::Abs(P.Y-(Centre.Y+.5)*24.)<13.7)Here.Y=Centre.Y;
    }
    auto Visible=[&](FIntPoint K){return FMath::Max(FMath::Abs(Here.X-K.X),FMath::Abs(Here.Y-K.Y))<=2;};
    constexpr const TCHAR* Kinds[]={TEXT("Grass"),TEXT("Bents"),TEXT("Sorrel"),TEXT("Daisies"),
        TEXT("Violets"),TEXT("Shingle"),TEXT("LeafLitter"),TEXT("bush_wild")};
    constexpr int Dist[]={4150,4250,4150,4220,4220,2200,2400,4570};
    for (auto& Patch:View.Meadow) if (Patch.Dirty && Visible(Patch.Cell)) Sow(Patch,Patch.Cell,State);
    for(int X=-2;X<=2;++X)for(int Y=-2;Y<=2;++Y)
    {
        const FIntPoint K=Here+FIntPoint(X,Y);
        if(View.Meadow.ContainsByPredicate([&](const auto& E){return E.Cell==K;}))continue;
        auto* Slot=View.Meadow.FindByPredicate([&](const auto& E){return !Visible(E.Cell);});
        if(!Slot)
        {
            Slot=&View.Meadow.AddDefaulted_GetRef();
            auto* Sward=CampScenery::Shader(TEXT("M_ValeSward"));
            auto* Bloom=CampScenery::Shader(TEXT("M_ValeBloom"));
            auto* Brush=CampScenery::Shader(TEXT("M_ValeBrush"));
            for(int I=0;I<8;++I)
                Slot->Beds.Add(Garden(State,Kinds[I],Dist[I],false,I<3?Sward:I<5?Bloom:I==7?Brush:nullptr));
        }
        Sow(*Slot,K,State);
    }
}
}
