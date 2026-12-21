#include "ValleyGrove.h"
#include "ValleyScene.h"
#include "ValleyGuides.h"
#include "ValleyLife.h"

namespace
{
using namespace ValeView;
static int RillTree(XY P,int Kind,double Angle)
{
    // Use a fresh spatial sample so choosing a birch never advances a
    // seed shared with another tree, a boulder or a foraging clearing.
    if (P.Y>-485. || P.X<200. || P.X>575.)return Kind;
    const double Line=Vale::Creek(1,P.Y);
    const double GroveEdge=FMath::Max(Vale::Hill(P,401.,-672.,112.,92.,.09),
        Vale::Hill(P,338.,-639.,69.,86.,-.16));
    const double Bank=Vale::Smooth(111.,31.,FMath::Abs(P.X-Line))*Vale::Smooth(-508.,-643.,P.Y)
        *Vale::Smooth(-837.,-735.,P.Y)*Vale::Smooth(575.,527.,P.X);
    const double Mass=FMath::Max(GroveEdge*1.25,Bank);
    const double Edge=Mass+FMath::Min(1.,Mass*3.)*Vale::Noise(P,24.)*.25;
    const double Pick=.5+.5*Vale::Hash(FMath::FloorToInt(P.X),FMath::FloorToInt(P.Y));
    if(Pick>=Edge || Mass<.093)return Kind;
    if(Kind==OakTree)return BirchCoppice;
    const double Patch=Vale::Noise(P,49.)+.42*FMath::Sin(Angle*.093);
    return Patch<-.45?BirchGold:Patch<.12?BirchSilver:BirchRiver;
}
}

const FValleyGrove& FValleyGrove::Get()
{
    static const FValleyGrove Grove;
    return Grove;
}

FValleyGrove::FValleyGrove()
{
    using namespace ValeView;
    const auto& A=Vale::Land();
    auto Add=[&](FGatherSite S)
    {
        if (S.Id.IsEmpty())
            S.Id=FString::Printf(TEXT("valley-%s-%d-%d"),S.Tree()?TEXT("tree"):TEXT("rock"),
                FMath::RoundToInt32(S.Point.X),FMath::RoundToInt32(S.Point.Y));
        check(!Keys.Contains(S.Id));
        Keys.Add(S.Id,Sites.Num());
        Grid.Add(Cell(S.Point),Sites.Num());
        Sites.Add(MoveTemp(S));
    };
    auto Tree=[&](XY P,int Type,double K,double Tall,double Angle)
    {
        FGatherSite S;
        S.Kind=TEXT("pine");
        S.Point=Land(P);
        S.Yaw=-FMath::DegreesToRadians(float(Angle));
        const int Kind=RillTree(P,Type,Angle);
        S.Variant=Kind>=BirchSilver?4+Kind-BirchSilver:Kind==Spruce?2:Kind==FirTree?0:Kind==YoungFir?1:3;
        S.Size=FMath::Clamp(float(K),.78f,S.Variant==3?2.62f:1.65f);
        S.Rise=FMath::Max(.83f,float(K*Tall));
        Add(MoveTemp(S));
    };
    auto Stone=[&](XY P,int Type,double K,double Angle)
    {
        FGatherSite S;
        S.Kind=TEXT("boulder");
        S.Point=Land(P);
        S.Yaw=-FMath::DegreesToRadians(float(Angle));
        S.Variant=Type==SlateBed?0:Type==CragBed?1:4;
        S.Size=FMath::Clamp(float(K),.82f,1.54f);
        Add(MoveTemp(S));
    };
    for(int TileX=-6;TileX<6;++TileX)for(int TileY=-6;TileY<6;++TileY)
    {
        FRandomStream R(660177+TileX*5317+TileY*157);
        const XY Root{TileX*160.,TileY*160.};
        // Candidate spacing stays irregular within a continuous density
        // field. The boundary of a stand follows the watershed, never a tile.
        for(int I=0;I<32;++I)for(int J=0;J<32;++J)
        {
            const XY P=Root+XY{5*I+R.FRandRange(.28,4.72),5*J+R.FRandRange(.28,4.72)};
            const double D=P.Box();
            if(D>910 || Vale::InsideGlen(P,1.) || Vale::OnBridge(P,7.) || Vale::OnPier(P,4.))continue;
            const double Path=Vale::PathEdge(P);
            if(Vale::InGorge(P) || Path<1.64 || (P-Vale::Beacon).Len()<29 || (P-Vale::Oak).Len()<43 ||
                (P-Vale::MillHouse).Len()<23 || (P-Vale::Cairns).Len()<21)continue;
            if((P-Vale::StoneRing).Len()<14. || Vale::WindWellClearing(P) ||
                (P-Vale::SaltRack).Len()<7.)continue;
            // A few gaps for the wells, stooks and rails among the pasture trees.
            if((P-XY{-185.,220.}).Box()<22. || (P-XY{-150.,139.}).Box()<14. ||
                (P-XY{2.,-214.}).Box()<24. || (P-XY{22.,-159.}).Box()<10. ||
                (P-XY{517.,-138.}).Box()<11.)continue;
            if(P.Y>0 && P.Y<198 && FMath::Abs(P.X)<9)continue;
            bool AtFork=false;
            if(Path<9.) for(const auto& Sign:Vale::Boards())
                if((Sign.Site-P).Sq()<22.) {AtFork=true;break;}
            if(AtFork || (P-XY{-323.,-375.7}).Sq()<128.)continue;
            const double Shore=A.Sample(P,&Vale::Vertex::Bank);
            if(Shore<1.4 || (D<65 && Path<4.3))continue;
            const double Fir=A.Sample(P,&Vale::Vertex::Conifer);
            const double Deciduous=A.Sample(P,&Vale::Vertex::Orchard);
            const double Thicket=FMath::Max(Fir,Deciduous);
            const double Bend=Vale::Noise(P,31.);
            const double High=Vale::Smooth(390.,870.,D);
            const double Stand=Thicket*(.52+.34*Bend)+.028+High*.064+
                (D<64?.175:.0)+(Shore<10?.081:0.);
            const double Kind=R.FRand();
            const double K=R.FRandRange(.79,1.44);
            const double Angle=R.FRandRange(0.,360.);
            if(Kind<Stand)
            {
                const bool Leaf=(Deciduous>Fir || (Thicket<.3 && R.FRand()<.52));
                if(Leaf && (Path<3.1 || R.FRand()<.34))continue;
                const int Type=Leaf?3:R.RandRange(0,9)%3;
                const double Scale=K*(Type==3?.83:1.+.33*Fir);
                const auto Tall=R.FRandRange(.95,1.28)+(Type==0?.26:0.);
                if(ValeLife::Clearing(P))continue;
                // A narrow line from the last uphill bend to the flag.
                // Test after the final random draw so every other tree, rock
                // and trunk collision stays put, even on an older save.
                const double Approach=Vale::Beacon.X-P.X;
                if(Approach>25. && Approach<102. &&
                    FMath::Abs(P.Y-(Vale::Beacon.Y-.047*Approach))<6.9)continue;
                Tree(P,Type,Scale,Tall,Angle);
                if(Bend>.14)
                    Brush.Emplace(FRotator(0,Angle,0),Land(P+XY{.87,.57},-.12),FVector(1.74*K));
            }
            else if(Kind<Stand+.029+High*.038+Thicket*.039 && Path>2.3)
            {
                const int Type=4+R.RandRange(0,2);
                const double Scale=K*(.85+1.78*High+.72*Thicket);
                // Keep the original random stream even though tool faces now
                // sit upright on the ground, with a calibrated working height.
                R.FRandRange(-9,9);
                R.FRandRange(-6,6);
                if(ValeLife::Clearing(P))continue;
                Stone(P,Type,Scale,Angle);
            }
            else if(Kind<Stand+.13+Thicket*.1 && !ValeLife::Clearing(P))
                Brush.Emplace(FRotator(0,Angle,0),Land(P,-.112),FVector(1.59*K));
        }
    }
    Tree(Vale::Oak,OakTree,2.62,1.16,36.);
    FirstLoose=Sites.Num();
    ValeForage::Visit([&](const ValeForage::Find& Item)
    {
        FGatherSite S;
        S.Id=FString::Printf(TEXT("valley-%s-%04d-%d"),Item.Wood?TEXT("stick"):TEXT("stone"),Item.Key,Item.Index);
        S.Kind=Item.Wood?TEXT("fallen_stick"):TEXT("loose_stone");
        S.Point=FVector(FMath::RoundToInt(Item.P.X*100.),FMath::RoundToInt(Item.P.Y*100.),FMath::RoundToInt(Item.Z*100.));
        S.Yaw=FMath::DegreesToRadians(float(Item.Degrees));
        S.Variant=Item.Shape;
        S.Size=.92f+float((Item.Key+Item.Index*11)%17)*.01f;
        Add(MoveTemp(S));
    });

    // Give each trail patch its own berry bush, tucked beside the path.
    // Reserve their order in Picked, after Hazel's original village bushes.
    auto Berry=[&](XY Centre,int Key)
    {
        for(int I=0;I<144;++I)
        {
            const double Angle=Key*.83+I*2.399963;
            const XY P=Centre+XY{FMath::Cos(Angle),FMath::Sin(Angle)}*(2.7+I*.065);
            const double Path=Vale::PathEdge(P);
            if(Path<1.2 || Path>6. || A.Sample(P,&Vale::Vertex::Bank)<2. ||
                Vale::OnPier(P,2.) || Vale::OnBridge(P,3.) || Vale::InMill(P,3.))continue;
            const FVector Here=Land(P);
            bool Free=true;
            Around(Here,485.,[&](int32 Index)
            {
                const auto& S=Sites[Index];
                if(FVector::DistSquared2D(S.Point,Here)<FMath::Square(S.Width()+310.))Free=false;
            });
            if(!Free)continue;
            Berries.Add(Here);
            return;
        }
        // Maintain the identity of every later entry, even if a future
        // change to a landmark takes all the available ground.
        Berries.Add(Land(Centre));
    };
    Berry({0.,44.},1);
    Berry({43.,0.},2);
    Berry({0.,-48.},3);
    Berry({-54.,39.},4);
    for(const auto& Patch:ValeForage::Verges)Berry({Patch.North,Patch.East},Patch.Key);
}

int32 FClearing::Find(const FString& Id) const
{
    const int32 Local=Sites.IndexOfByPredicate([&](const FGatherSite& S){return S.Id==Id;});
    if(Local==INDEX_NONE && bOpen && Id.StartsWith(TEXT("valley-")))
        if(const auto* I=FValleyGrove::Get().Keys.Find(Id))return Sites.Num()+*I;
    return Local;
}

bool FClearing::Has(int32 I) const
{
    return Sites.IsValidIndex(I) || (bOpen && I>=Sites.Num() && FValleyGrove::Get().Sites.IsValidIndex(I-Sites.Num()));
}

const FGatherSite& FClearing::At(int32 I) const
{
    if(Sites.IsValidIndex(I))return Sites[I];
    if(const auto* Worked=Changed.Find(I))return *Worked;
    return FValleyGrove::Get().Sites[I-Sites.Num()];
}

FGatherSite& FClearing::Edit(int32 I)
{
    if(Sites.IsValidIndex(I))return Sites[I];
    if(auto* Worked=Changed.Find(I))return *Worked;
    return Changed.Add(I,FValleyGrove::Get().Sites[I-Sites.Num()]);
}

bool FClearing::Room(FVector P,double Half,double Facing) const
{
    const FRotator R(0,Facing,0);
    bool Clear=true;
    auto Check=[&](const FGatherSite& S)
    {
        if(S.Damage<0 || !(S.Tree() || S.Rock() || S.Loose()))return;
        const FVector D=R.UnrotateVector(S.Point-P).GetAbs();
        const double Radius=S.Loose()?30.:S.Width()+17.;
        if(FMath::Square(FMath::Max(0.,D.X-Half))+FMath::Square(FMath::Max(0.,D.Y-Half))<Radius*Radius)Clear=false;
    };
    for(const auto& S:Sites)Check(S);
    if(bOpen)FValleyGrove::Get().Around(P,Half*1.42+170.,[&](int32 I){Check(At(Sites.Num()+I));});
    return Clear;
}
