#include "ValleyForage.h"
#include "ValleyGrove.h"
#include "ValleyScene.h"
#include "Camp.h"

namespace
{
using ValeView::Dye;
using ValeView::Mesh;

void Triangle(Mesh& M,FVector A,FVector B,FVector C,FColor Ink)
{
    const auto Normal=FVector::CrossProduct(B-A,C-A).GetSafeNormal();
    const int I=M.Add(A,Normal,Ink,{0,0});
    M.Add(B,Normal,Ink,{1,0});
    M.Add(C,Normal,Ink,{0,1});
    M.Indices.Append({I,I+2,I+1});
}

// Taper each fork between two real broken ends. The lighter sapwood
// and the line of darker heartwood stay legible at normal camera height.
void Fork(Mesh& M,FVector A,FVector B,double Thick,double Tip,int Style)
{
    const auto N=(B-A).GetSafeNormal();
    const auto U=FVector::CrossProduct(FVector::UpVector,N).GetSafeNormal();
    const auto V=FVector::CrossProduct(N,U);
    const FColor Bark[]={Dye(TEXT("603921")),Dye(TEXT("915134")),Dye(TEXT("75442a")),
        Dye(TEXT("925b37")),Dye(TEXT("754630")),Dye(TEXT("b67844")),Dye(TEXT("55331e"))};
    const FColor Core=Dye(TEXT("b97236")),Sap=Dye(TEXT("f8ce86"));
    auto Point=[&](int J)
    {
        const double T=UE_TWO_PI*(J%7)/7.;
        return U*FMath::Cos(T)+V*FMath::Sin(T);
    };
    for(int I=0;I<7;++I)
    {
        const auto X=Point(I),Y=Point(I+1);
        M.Quad(A+X*Thick,A+Y*Thick,B+Y*Tip,B+X*Tip,Bark[(I+Style)%7]);
        const auto P=A+X*Thick*.65,Q=A+Y*Thick*.65;
        M.Quad(P,Q,A+Y*Thick,A+X*Thick,Sap);
        Triangle(M,A,Q,P,Core);
        Triangle(M,B,B+X*Tip,B+Y*Tip,Sap);
    }
}

void Branch(Mesh& M,int Shape)
{
    const double Side=Shape==0?-1.:1.;
    const double Length=Shape==1?48.:43.;
    const FVector Knee(-7.,2.*Side,6.);
    Fork(M,{-Length,0,5.9},Knee+FVector(1,0,0),6.1,5.3,Shape);
    Fork(M,Knee,{Length,Side*(Shape==1?10.:5.),5.4},5.25,3.82,Shape);
    const FVector Split(12.,Side*18.,12.);
    Fork(M,Knee,Split,3.5,2.84,Shape+1);
    Fork(M,Split-FVector(.5,.2*Side,.3),{32.,Side*(Shape==2?27.:21.),18.},2.84,1.9,Shape);
    Fork(M,{14.,3.*Side,6.},{25.,-8.*Side,Shape==1?9.:15.},2.6,1.88,Shape+2);
    if(Shape==1) Fork(M,{-24.,0.,6.},{-29.,-10.,15.},2.9,1.4,1);
    if(Shape==2) Fork(M,Split,{16.,26.,23.},1.9,1.2,4);
}

// A pale vein wraps around a rounded river cobble. Flat facets on the
// lower half pick up the darker soil colour and sit partly under the bank.
void Cobble(Mesh& M,int Shape)
{
    const FColor Slab[]={Dye(TEXT("697779")),Dye(TEXT("a2998f")),Dye(TEXT("869393")),
        Dye(TEXT("516567")),Dye(TEXT("9d9d93")),Dye(TEXT("829196")),Dye(TEXT("718386"))};
    const FColor Vein=Dye(TEXT("e5d1a2")),Cap=Dye(TEXT("b7b2a5"));
    const FVector Top(4.,-2.,Shape==1?21.:17.);
    auto Rim=[&](int J,int Ring)
    {
        const int I=J%7;
        const double T=UE_TWO_PI*I/7.;
        const double R=.92+.09*FMath::Cos(T*3.+Shape*2.);
        const double Width=Shape==0?26.:22.;
        const double H=FMath::Cos(T+Shape)*3.+FMath::Sin(T*3.);
        const FVector P(Width*FMath::Cos(T)*R,18.*FMath::Sin(T)*R,0.);
        if(Ring==0) return P*.84+FVector(0,0,-5.);
        if(Ring==1) return P+FVector(0,0,6.+H);
        if(Ring==2) return P*.98+FVector(.2,-.2,8.2+H);
        return P*.61+FVector(3.,-.6,Top.Z-2.8+H*.36);
    };
    for(int I=0;I<7;++I)
    {
        for(int R=0;R<3;++R)
            M.Quad(Rim(I,R),Rim(I+1,R),Rim(I+1,R+1),Rim(I,R+1),
                R==1?Vein:Slab[(I+R+Shape)%7]);
        Triangle(M,Rim(I,3),Rim(I+1,3),Top,I%3?Cap:Slab[(I+Shape)%7]);
    }
}

FTransform OnGround(const FGatherSite& S)
{
    const Vale::XY Q{S.Point.X*.01,S.Point.Y*.01};
    const auto Rise=[&](Vale::XY Step)
    {
        return (Vale::Ground(Q+Step)-Vale::Ground(Q-Step))/.84;
    };
    const FVector Normal(-Rise({.42,0}),-Rise({0,.42}),1.);
    const FVector Along(FMath::Cos(S.Yaw),FMath::Sin(S.Yaw),0.);
    const auto Tilt=FRotationMatrix::MakeFromZX(Normal,Along);
    return FTransform(Tilt.ToQuat(),S.Point-FVector(0,0,.6),FVector(S.Size));
}
}

struct FValleyForageView
{
    static constexpr int Slots=12;
    UProceduralMeshComponent* Models[Slots]{};
    int32 Which[Slots]{};
};

void FValleyScene::PrepareForage(ACampState& State)
{
    // Within thirty metres only one patch can be visible. Its five finds
    // need at most two of any one shape. No tick or collider per item.
    Forage=MakeShared<FValleyForageView>();
    for(int I=0;I<FValleyForageView::Slots;++I)
    {
        Mesh Art;
        if(I<6) Branch(Art,I%3);
        else Cobble(Art,I%3);
        auto* Body=Art.Build(State,*FString::Printf(TEXT("ValleyFind_%02d"),I),ValeView::Surface::Paint);
        Forage->Models[I]=Body;
        Forage->Which[I]=INDEX_NONE;
        if(Body) Body->SetVisibility(false);
    }
}

void FValleyScene::VisitForage(const ACampState& State,const FVector* Viewer)
{
    if(!Forage) return;
    int32 Next[FValleyForageView::Slots];
    for(auto& H:Next) H=INDEX_NONE;
    if(Viewer && Viewer->Size2D()>8000.)
    {
        FValleyGrove::Get().Around(*Viewer,3000.,[&](int32 Extra)
        {
            const int32 I=Extra+State.Field.Sites.Num();
            const auto& S=State.Field.At(I);
            if(!S.Loose() || S.Damage<0 || FVector::DistSquared2D(*Viewer,S.Point)>3000.*3000.)return;
            const int First=(S.Wood()?0:6)+S.Variant%3;
            Next[First+(Next[First]==INDEX_NONE?0:3)]=I;
        });
    }
    for(int I=0;I<FValleyForageView::Slots;++I)
    {
        auto* Body=Forage->Models[I];
        if(!Body || Next[I]==Forage->Which[I]) continue;
        Forage->Which[I]=Next[I];
        if(Next[I]!=INDEX_NONE)
            Body->SetWorldTransform(OnGround(State.Field.At(Next[I])));
        Body->SetVisibility(Next[I]!=INDEX_NONE);
    }
}

bool FValleyScene::ShowingFind(int32 Index) const
{
    if(Forage && Index>=0)
        for(int I=0;I<FValleyForageView::Slots;++I)
            if(Forage->Which[I]==Index && Forage->Models[I] && Forage->Models[I]->IsVisible() &&
               Forage->Models[I]->GetCollisionEnabled()==ECollisionEnabled::NoCollision) return true;
    return false;
}
