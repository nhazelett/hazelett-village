#include "ValleyScene.h"
#include "WheatFields.h"
#include "ValleyFalls.h"
#include "ValleyLife.h"
#include "Camp.h"
#include "CampScenery.h"
#include "Materials/MaterialInstanceDynamic.h"

namespace
{
using namespace ValeView;
// Three complete cells separate the player from any recycling. The distant
// blades are fully below ground before the edge at 132 m. They are visual
// only and do not enter the collision, placement, save or replication paths.
constexpr int Ring=3, Side=2*Ring+1, Rows=21;
constexpr double Span=44., Step=Span/Rows;
struct FParcel
{
    FIntPoint Cell;
    UProceduralMeshComponent* Cover=nullptr;
    bool Refresh=true;
    int Planted=0;
    bool Near(const FVector& P) const
    {
        return FMath::Abs((Cell.X+.5)*Span*100.-P.X)<2680. &&
               FMath::Abs((Cell.Y+.5)*Span*100.-P.Y)<2680.;
    }
};

void Fringe(Mesh& M,XY Center,XY Arm,double H,double Bloom,FColor Tint,double Lean)
{
    // Root both ends on the real collision triangles, even on a hillside.
    // Two intersecting sprays cover each tuft from side views and above.
    const auto A=Land(Center-Arm,-.083),B=Land(Center+Arm,-.083);
    const auto Tip=Axis(Arm.Turn())*Lean+FVector::UpVector*H;
    const auto Normal=FVector::UpVector;
    const FVector2D Seed(H,Bloom);
    const int I=M.Add(A,Normal,Tint,{0.,0.},Seed);
    M.Add(B,Normal,Tint,{1.,0.},Seed);
    M.Add(B+Tip,Normal,Tint,{1.,1.},Seed);
    M.Add(A+Tip,Normal,Tint,{0.,1.},Seed);
    M.Indices.Append({I,I+2,I+1,I,I+3,I+2});
}

void Grow(FParcel& Plot,const ACampState& State)
{
    Mesh M;
    const auto& A=Vale::Land();
    TArray<FBox> Blocks;
    for(const auto& Bed:State.Story.Farm.Beds)
    {
        if(!Plot.Near(Bed.At))continue;
        const FVector Size(Bed.Side*FFarmRules::Get().Square*.71+85.);
        Blocks.Emplace(Bed.At-Size,Bed.At+Size);
    }
    for(const auto& Piece:State.Works)
    {
        const FVector Spot=Works::ToWorld(Piece.At());
        if((Piece.Kind!=Build::Floor && Piece.Kind!=Build::Stairs && !Build::Edge(Piece.Kind)) || !Plot.Near(Spot) ||
            Spot.Z>Works::Soil(Spot.X,Spot.Y)+190.)continue;
        const FVector Size(Piece.Kind==Build::Stairs?250.:170.);
        Blocks.Emplace(Spot-Size,Spot+Size);
    }
    const auto Root=XY{Plot.Cell.X*Span,Plot.Cell.Y*Span};
    for(int I=0;I<Rows;I++)for(int J=0;J<Rows;J++)
    {
        const int X=Plot.Cell.X*Rows+I,Y=Plot.Cell.Y*Rows+J;
        const double Coin=Vale::Hash(X-125,Y+84);
        const XY P=Root+XY{(I+.5+.437*Vale::Hash(X,Y))*Step,(J+.5+.434*Vale::Hash(X+158,Y-81))*Step};
        if(Grain::Cultivated(P,.68) || Vale::InsideGlen(P,1.5) || P.Box()>906. || Vale::Scoured(P) || Vale::InMill(P,1.86) || (P-Vale::Beacon).Len()<7.1)continue;
        if(A.Sample(P,&Vale::Vertex::Bank)<1.75 || Vale::OnBridge(P,1.8) || Vale::OnPier(P,1.8))continue;
        if(A.Sample(P,&Vale::Vertex::Path)<5.3 && Vale::PathEdge(P)<1.25)continue;
        if(Blocks.ContainsByPredicate([&](const auto& B)
            {return P.X*100.>=B.Min.X && P.X*100.<=B.Max.X && P.Y*100.>=B.Min.Y && P.Y*100.<=B.Max.Y;}))continue;
        const double Pine=A.Sample(P,&Vale::Vertex::Conifer);
        const double Tree=FMath::Max(Pine,.75*A.Sample(P,&Vale::Vertex::Orchard));
        const double Ruffle=Vale::Noise(P,6.)+.53*Vale::Noise(P,2.7);
        const double Bank=Vale::Noise(P,18.);
        const double Growth=.67*Ruffle+.33*Bank;
        if(Coin>.79+.32*Growth-.82*Tree)continue;
        const double Sun=A.Sample(P,&Vale::Vertex::Gold);
        const double Gold=Vale::Sat(.14+.27*Bank+.85*Sun-.173*Tree);
        const double Tint=.5+.49*Vale::Hash(Y-238,X+416);
        const double Flowers=Ruffle+.28*Bank+.26*Vale::Noise(P,1.4);
        const bool Small=ValeLife::Clearing(P,true);
        const bool Show=Flowers>.23 && !Small && Coin<Flowers-.19;
        const double Bloom=Show?(Pine>.49 || (P.X<0 && Sun<.55)?.96:.75):.16;
        const double Height=(48.+11.*Growth+15.*Tint+6.*Show)*(1.-.21*Tree)*(Small?.51:1.);
        const double Face=Vale::Hash(X-43,Y+16)*UE_DOUBLE_PI;
        const XY Along{std::cos(Face),std::sin(Face)};
        const double Width=1.08+.246*Tint+.091*Growth;
        const auto Ink=FColor(uint8(255.*Gold),uint8(255.*Vale::Sat(Tree)),uint8(Tint*255.));
        Fringe(M,P,Along*Width,Height,Bloom,Ink,13.*Coin);
        Fringe(M,P+Along*.17,Along.Turn()*Width*.87,Height*(.78+.16*Tint),Bloom,
            FColor(Ink.R,Ink.G,uint8(255-Ink.B)),-7.*Coin);
    }
    Plot.Refresh=false;
    Plot.Planted=M.Points.Num()/8;
    if(Plot.Planted)
        Plot.Cover->CreateMeshSection(0,M.Points,M.Indices,M.Normals,M.UV,M.Detail,{},{},M.Color,M.Tangents,false);
    else Plot.Cover->ClearMeshSection(0);
}
}

struct FValleyField
{
    FParcel Plots[Side*Side];
    UMaterialInstanceDynamic* Air=nullptr;
    FIntPoint Current;
    bool HasCell=false;
    bool Changed=false;
};

void FValleyScene::PrepareField(ACampState& State)
{
#if !UE_BUILD_SHIPPING
    if(FParse::Param(FCommandLine::Get(),TEXT("ValleyNearOnly")))return;
#endif
    auto* Material=CampScenery::Shader(TEXT("M_ValeSheaf"));
    if(!Material)return;
    Field=MakeShared<FValleyField>();
    Field->Air=UMaterialInstanceDynamic::Create(Material,&State);
    for(auto& Plot:Field->Plots)
    {
        auto* Mesh=NewObject<UProceduralMeshComponent>(&State);
        Mesh->SetCanEverAffectNavigation(false);
        Mesh->SetGenerateOverlapEvents(false);
        Mesh->SetCollisionProfileName(TEXT("NoCollision"));
        Mesh->SetCastShadow(false);
        Mesh->SetMaterial(0,Field->Air);
        Mesh->RegisterComponent();
        Plot.Cover=Mesh;
    }
}

void FValleyScene::BendField(const ACampState& State)
{
    if(Field && Field->Air)
        Field->Air->SetScalarParameterValue(TEXT("ValeTime"),float(State.ValleySeconds()));
}

void FValleyScene::ClearField(const FVector& P)
{
    if(!Field || !Field->HasCell)return;
    for(auto& Plot:Field->Plots)
        if(Plot.Near(P))
        {
            Field->Changed=true;
            Plot.Refresh=true;
        }
}

void FValleyScene::VisitField(ACampState& State,Vale::XY P)
{
    if(!Field)return;
    FValleyField& F=*Field;
    // The wagon road straddles the central seam. A small buffer avoids
    // rebuilding both edges of the meadow on every bend in that road.
    auto Centre=[](double V,int Prior)
    {
        return FMath::Abs(V-(Prior+.5)*Span)<Span*.5+4.5 ? Prior:FMath::FloorToInt(V/Span);
    };
    const FIntPoint Origin(Centre(P.X,F.HasCell?F.Current.X:0),Centre(P.Y,F.HasCell?F.Current.Y:0));
    if(F.HasCell && F.Current==Origin && !F.Changed)return;
    auto Index=[](int I){return (I%Side+Side)%Side;};
#if !UE_BUILD_SHIPPING
    const double Start=FPlatformTime::Seconds();
#endif
    bool Deferred=false;
    int Count=0,Total=0,Bad=0;
    for(int X=Origin.X-Ring;X<=Origin.X+Ring;X++)
        for(int Y=Origin.Y-Ring;Y<=Origin.Y+Ring;Y++)
        {
            auto& Plot=F.Plots[Index(X)*Side+Index(Y)];
            if(!F.HasCell || Plot.Refresh || Plot.Cell!=FIntPoint(X,Y))
            {
                // A new outside row enters fully buried, beyond the last
                // 123 m of visible blades. Spread its work across updates.
                // Initial loads, jumps and nearby edits finish immediately.
                const double Distance=(P-Vale::XY{(X+.5)*Span,(Y+.5)*Span}).Box()-Span*.5;
                if(!Plot.Refresh && F.HasCell && Count>=2 && Distance>124.)
                    Deferred=true;
                else
                {
                    Plot.Cell=FIntPoint(X,Y);
                    Grow(Plot,State);
                    ++Count;
                }
            }
            Total+=Plot.Planted;
            if(Plot.Cover->GetCollisionEnabled()!=ECollisionEnabled::NoCollision ||
               Plot.Cover->GetGenerateOverlapEvents())++Bad;
        }
    F.HasCell=true;
    F.Current=Origin;
    F.Changed=Deferred;
#if !UE_BUILD_SHIPPING
    if(FParse::Param(FCommandLine::Get(),TEXT("ValleyField")))
        UE_LOG(LogTemp,Display,TEXT("FIELD_VISIT %d %d changed=%d plots=%d tufts=%d solid=%d ms=%.3f"),
            Origin.X,Origin.Y,Count,Side*Side,Total,Bad,(FPlatformTime::Seconds()-Start)*1000.);
#endif
}
