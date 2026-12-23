#include "Camp.h"
#include "WheatFields.h"
#include "ValleyScene.h"
#include "CampScenery.h"
#include "Materials/MaterialInstanceDynamic.h"

namespace Garden
{
// An existing or moved garden bed takes precedence over the public crop.
// Neither planting nor moving one resets the day's harvest.
bool UnderBed(const FFamilyFarm& Farm,const Grain::Field& Field,int32 I)
{
    const auto P=Field.At(I);
    for (const auto& Bed:Farm.Beds)
    {
        const auto D=Vale::XY{Bed.At.X*.01,Bed.At.Y*.01}-P;
        if (D.Box()>4.) continue;
        const auto Axis=FRotator(0,Bed.Facing,0).Vector();
        const Vale::XY A{Axis.X,Axis.Y};
        const auto B=Field.Right;
        const double U=FMath::Abs(A.Dot(B)),V=FMath::Abs(A.Dot(B.Turn()));
        const double Half=Bed.Extent()*.01+.09,X=Field.Width*.5,Y=Field.Length*.5;
        if (FMath::Abs(D.Dot(B))<=X+Half*(U+V) && FMath::Abs(D.Dot(B.Turn()))<=Y+Half*(U+V) &&
            FMath::Abs(D.Dot(A))<=Half+X*U+Y*V && FMath::Abs(D.Dot(A.Turn()))<=Half+X*V+Y*U)
            return true;
    }
    return false;
}

// Anything a player builds takes the ground from the public crop too.
bool UnderWorks(const FWorks& All,const Grain::Field& Field,int32 I)
{
    const auto P=Field.At(I);
    const FVector At(P.X*100.,P.Y*100.,Field.Key==1?0.:Vale::Ground(P)*100.);
    const double Reach=50.*FMath::Sqrt(Field.Width*Field.Width+Field.Length*Field.Length);
    for (const auto& Piece:All)
    {
        const auto Spot=Works::ToWorld(Piece.At());
        if (FMath::Abs(Spot.X-At.X)<450. && FMath::Abs(Spot.Y-At.Y)<450. &&
            Spot.Z<At.Z+420. && Works::Gap(Piece,At)<Reach) return true;
    }
    return false;
}

bool Cut(const FFamilyStory& S,const Grain::Field& Field,int32 I)
{
    if (Field.Key==1 && S.Day==5)
        if (const auto* Work=S.Find(TEXT("cut_straw")); Work && I<Work->Score(1)) return true;
    return S.Farm.Reaped.Contains(Field.Id(I));
}

bool StandingWheat(const FFamilyStory& S,const FWorks& Works,const Grain::Field& Field,int32 I)
{
    return !Cut(S,Field,I) && !UnderBed(S.Farm,Field,I) && !UnderWorks(Works,Field,I);
}

int32 RipeWheat(const FFamilyStory& S,const FWorks& Works,FVector Here,bool Open)
{
    if (!S.Done(TEXT("show_harvest"))) return 0;
    const Vale::XY P{Here.X*.01,Here.Y*.01};
    const double Reach=FFarmRules::Get().Reach*.01;
    double Best=Reach*Reach;
    int32 Result=0;
    for (const auto& Field:Grain::Fields)
    {
        if ((!Open && Field.Key!=1) || !Field.Contains(P,Reach)) continue;
        for (int32 I=0;I<Field.Count();++I)
        {
            const auto Centre=Field.At(I);
            const double Range=(Centre-P).Sq();
            if (Range>Best || !StandingWheat(S,Works,Field,I)) continue;
            const double Ground=Field.Key==1?0.:100.*Vale::Ground(Centre);
            if (FMath::Abs(Here.Z-92.-Ground)>125.) continue;
            Best=Range;
            Result=Field.Id(I);
        }
    }
    return Result;
}
}

namespace
{
using Vale::XY;
using ValeView::Dye;
using ValeView::Mesh;
const FVector Up=FVector::UpVector;
const FColor Roots=Dye(TEXT("725423")), Straw=Dye(TEXT("bc8323")), Leaf=Dye(TEXT("92802c"));
const FColor Honey=Dye(TEXT("d59427")), Oat=Dye(TEXT("e5ad42")), Chaff=Dye(TEXT("f3c86b"));
const FColor Furrow=Dye(TEXT("5f3f29")), Ridge=Dye(TEXT("785132")), Earth=Dye(TEXT("69452a"));

// Each stalk is a pair of crossing culms, long tapering leaves and a
// pointed ear with alternating kernels. Keep all of it in one mesh per
// cutting, with one wind phase all the way from the foot to the awns.
struct FSpike
{
    Mesh& M;
    FVector Root;
    double Phase;

    int Vertex(FVector P,FColor Colour)
    {
        return M.Add(P,Up,Colour,{(P.Z-Root.Z)*.01,Phase});
    }
    void Ribbon(FVector A,FVector B,FVector W,double Tip,FColor Low,FColor High)
    {
        const int I=Vertex(A-W,Low);
        Vertex(A+W,Low);
        Vertex(B+W*Tip,High);
        Vertex(B-W*Tip,High);
        M.Indices.Append({I,I+2,I+1,I,I+3,I+2});
    }
    void Blade(FVector A,FVector Bend,FVector B,FVector W,FColor Low,FColor High)
    {
        const int I=Vertex(A,Low);
        Vertex(Bend+W,Low);
        Vertex(B,High);
        Vertex(Bend-W,High);
        M.Indices.Append({I,I+2,I+1,I,I+3,I+2});
    }
    void Grow(double H,const FVector& D,double Lean,double Shade,bool Cut,bool Close)
    {
        const auto Side=Up.Cross(D);
        const FColor Tint=Shade<.22?Straw:Shade<.76?Honey:Oat;
        if (Cut)
        {
            const auto End=Root+Up*(H*.17)+D*2.3;
            Ribbon(Root,End,Side*1.54,.64,Roots,Straw);
            Ribbon(Root,End,D*1.54,.64,Roots,Straw);
            return;
        }
        const FVector Neck=Root+Up*(H*.78)+D*Lean;
        const FVector Ear=Up*(H*.21)+D*(Lean*.61);
        if (!Close)
        {
            Ribbon(Root,Neck,Side*10.,.64,Roots,Straw);
            Ribbon(Root,Neck,D*10.,.64,Leaf,Straw);
            Blade(Neck-Up*10.,Neck+Ear*.37,Neck+Ear,Side*10.,Tint,Oat);
            Blade(Neck-Up*10.,Neck+Ear*.37,Neck+Ear,D*10.,Tint,Oat);
            return;
        }
        Ribbon(Root,Neck,Side*1.26,.53,Roots,Oat);
        Ribbon(Root,Neck,D*1.26,.53,Roots,Straw);
        const auto Base=Root+(Neck-Root)*.28;
        Blade(Base,Base+Up*24.+Side*6.,Base+Up*32.+Side*19.,D*3.5,Leaf,Straw);
        const auto Flag=Root+(Neck-Root)*.53;
        Blade(Flag,Flag+Up*16.-D*7.,Flag+Up*23.-D*20.,Side*2.7,Straw,Tint);
        const auto Tip=Neck+Ear;
        Blade(Neck,Neck+Ear*.43,Tip+Up*6.,D*3.4,Tint,Chaff);
        Blade(Neck,Neck+Ear*.43,Tip+Up*6.,Side*3.4,Tint,Chaff);
        for (int K=0;K<5;++K)
        {
            const double Sign=K%2?1.:-1.;
            const auto Point=Neck+Ear*(.158*K);
            Blade(Point,Point+Ear*.17+Side*(2.36*Sign),Point+Ear*.45+Side*(4.3*Sign),
                D*2.+Side*1.36,K%2?Straw:Tint,K%2?Honey:Oat);
        }
    }
};

void Strip(Mesh& M,const Grain::Field& F,int32 Index,bool Cut,bool Close)
{
    const auto Centre=F.At(Index);
    const auto X=F.Right,Y=X.Turn();
    FRandomStream R(F.Id(Index)*947);
    const int Columns=FMath::RoundToInt(F.Width/(Close?.265:.42));
    const int Stalks=FMath::RoundToInt(F.Length/(Close?.105:.245));
    auto Foot=[&](double U,double V,double Lift)
    {
        const XY P=Centre+X*((U-.5)*F.Width)+Y*((V-.5)*F.Length);
        return ValeView::At(P,(F.Key==1?0.:Vale::Ground(P))+Lift);
    };
    // The regular mesh helper maps UV0 from 0 to 1, which would
    // animate the earth along with the stalks. Pin all four corners.
    auto Soil=[&](FVector A,FVector B,FVector C,FVector D,FColor Ink)
    {
        const int First=M.UV.Num();
        M.Quad(A,B,C,D,Ink);
        for (int I=First;I<M.UV.Num();++I) M.UV[I]=FVector2D::ZeroVector;
    };
    for (int C=0;C<Columns;++C)
    {
        // Raised rows follow the actual walking surface.
        const double Mid=(C+.5)/Columns;
        const double Half=.5/Columns;
        const int Segments=Close?6:3;
        for (int J=0;J<Segments;++J)
        {
            const double A=double(J)/Segments,B=double(J+1)/Segments;
            const int Patch=(Index*13+C*5+J*3)%11;
            Soil(Foot(Mid-Half,A,.013),Foot(Mid,A,.038),Foot(Mid,B,.038),Foot(Mid-Half,B,.013),Patch<3?Earth:Ridge);
            Soil(Foot(Mid,A,.038),Foot(Mid+Half,A,.013),Foot(Mid+Half,B,.013),Foot(Mid,B,.038),Patch>7?Earth:Furrow);
        }
        const double Gap=(C==0 || C==Columns-1)?.22:0.;
        for (int J=0;J<Stalks;++J)
        {
            const double U=Mid+(R.FRand()-.5)*.64/Columns;
            const double V=(J+.5+(R.FRand()-.5)*.8)/Stalks;
            if (R.FRand()<Gap || V<.027 || V>.973) continue;
            const FVector P=Foot(U,V,.016);
            const double Phase=.013*P.X+.018*P.Y+.64*R.FRand();
            const double Height=90.+R.FRand()*22.+7.*FMath::Sin(Phase*.33);
            const auto D=FRotator(0,R.FRand()*360.,0).Vector();
            const double Lean=3.+12.*R.FRand();
            FSpike{M,P,Phase}.Grow(Height,D,Lean,R.FRand(),Cut,Close);
        }
    }
}

// During Hazel's lesson, each cut leaves its own tied sheaf on the
// stubble. Use the stalk colours and the same split straw as the valley.
void Sheaf(Mesh& M,XY P,int Index)
{
    const auto Centre=ValeView::At(P,.22);
    const auto Axis=FRotator(0,57.*Index,0).Vector();
    const auto Side=Up.Cross(Axis);
    auto Radial=[&](double A){return Up*FMath::Sin(A)+Side*FMath::Cos(A);};
    FRandomStream Rand(365+Index);
    const int First=M.UV.Num();
    for (int I=0;I<38;++I)
    {
        const auto Offset=Radial(I*2.40)*FMath::Sqrt((I+.5)/38.);
        const auto Waist=Centre+Offset*10.;
        const auto Tip=Centre+Offset*14.+Axis*(25.+Rand.FRand()*8.);
        const auto End=Centre+Offset*16.-Axis*(34.+Rand.FRand()*9.);
        M.Beam(End,Waist,3.7,3.7,I%3?Straw:Honey);
        M.Beam(Waist,Tip,3.8,3.8,I%4?Honey:Oat);
        M.Beam(Tip,Tip+Axis*(11.+Rand.FRand()*6.)+Offset*3.,4.3,4.3,I%3?Oat:Chaff);
    }
    const auto Twine=Dye(TEXT("83402a"));
    for (int I=0;I<16;++I)
    {
        const auto A=Centre+Radial(UE_TWO_PI*I/16.)*13.;
        const auto B=Centre+Radial(UE_TWO_PI*(I+1)/16.)*13.;
        M.Beam(A,B,8.,2.6,Twine);
    }
    // The entire bundle is tied down, including the ears.
    for (int I=First;I<M.UV.Num();++I) M.UV[I]=FVector2D::ZeroVector;
}

void BedStalks(Mesh& M,const FGardenBed& Bed)
{
    const double Unit=FFarmRules::Get().Square;
    const auto Face=FRotator(0,Bed.Facing,0);
    FRandomStream R(Bed.Id);
    for (int I=0;I<Bed.Plants;++I)
    {
        const auto Offset=FVector((.5+I/Bed.Side)*Unit-Bed.Extent(),(.5+I%Bed.Side)*Unit-Bed.Extent(),18.);
        const auto At=Bed.At+Face.RotateVector(Offset);
        for (int J=0;J<14;++J)
        {
            const auto D=FRotator(0,J*137.51+Bed.Facing,0).Vector();
            const auto P=At+D*(4.+J*1.22);
            const double H=(63.+19.*R.FRand())*(1.+.24*Bed.Grades[I]);
            FSpike{M,P,P.X*.013+P.Y*.018}.Grow(H,D,8.,R.FRand(),false,true);
        }
    }
}
}

struct FWheatView
{
    struct FSection
    {
        UProceduralMeshComponent* Model=nullptr;
        bool Close=false,Cut=false,Bundle=false,Visible=false;
        FVector At=FVector::ZeroVector;
        float Facing=0;
        TArray<int32> Grades;
    };
    TMap<int32,FSection> Sections;
    double Next=0.;
};

void FGardenScene::ShowWheat(ACampState& State,const ACamper* Local)
{
    if (!Local || !CampScenery::Visible(State)) return;
    if (!Wheat) Wheat=MakeShared<FWheatView>();
    const double Now=State.StageTime();
    if (Now<Wheat->Next) return;
    Wheat->Next=Now+.095;
    const auto& S=State.Story;
    const auto Here=Local->GetActorLocation();
    const XY Viewer{Here.X*.01,Here.Y*.01};
    auto& Sections=Wheat->Sections;
    for (auto& Entry:Sections) Entry.Value.Visible=false;
    auto Show=[&](FWheatView::FSection& Part,Mesh& M)
    {
        if (Part.Model) Part.Model->DestroyComponent();
        Part.Model=M.Build(State,NAME_None,ValeView::Surface::Paint,false,false);
        if (Part.Model)
        {
            if (auto* Wind=CampScenery::Shader(TEXT("M_Wheat"))) Part.Model->SetMaterial(0,Wind);
            else if (auto* Plain=Cast<UMaterialInstanceDynamic>(Part.Model->GetMaterial(0)))
                Plain->SetVectorParameterValue(TEXT("Color"),Part.Cut?FLinearColor(.34f,.18f,.06f):FLinearColor(.88f,.49f,.06f));
            Part.Model->SetBoundsScale(1.16f);
        }
    };
    // Spread a cold start or an approach to the large orchard field
    // over frames. An existing section being cut always updates at once.
    int Budget=12;
    for (const auto& F:Grain::Fields)
    {
        if ((F.Key!=1 && !State.Field.bOpen) || !F.Contains(Viewer,165.)) continue;
        for (int32 I=0;I<F.Count();++I)
        {
            const double Distance=(F.At(I)-Viewer).Sq();
            if (Distance>165.*165. || Garden::UnderBed(S.Farm,F,I) || Garden::UnderWorks(State.Works,F,I)) continue;
            auto& Part=Sections.FindOrAdd(F.Id(I));
            Part.Visible=true;
            const bool Close=Distance<(Part.Close?38.*38.:32.*32.);
            const bool Cut=Garden::Cut(S,F,I);
            const bool Bundle=F.Key==1 && I<3 && Cut && S.Day==5 && !S.Done(TEXT("raise_crow"));
            if (Part.Model && Part.Cut==Cut && Part.Close==Close && Part.Bundle==Bundle) continue;
            if (Budget<=0 && !(Part.Model && (Part.Cut!=Cut || Part.Bundle!=Bundle)))
            {
                Wheat->Next=Now;
                continue;
            }
            Budget-=Close && !Cut ? 4 : 1;
            Part.Close=Close;
            Part.Cut=Cut;
            Part.Bundle=Bundle;
            Mesh M;
            Strip(M,F,I,Cut,Close);
            if (Bundle) Sheaf(M,F.At(I),I);
            Show(Part,M);
        }
    }
    for (const auto& Bed:S.Farm.Beds)
    {
        if (Bed.Crop!=Garden::Wheat || !Bed.Grown() || Bed.Grades.Num()!=Bed.Plants ||
            FVector::DistSquared2D(Bed.At,Here)>FMath::Square(7200.)) continue;
        auto& Part=Sections.FindOrAdd(-Bed.Id);
        Part.Visible=true;
        if (Part.Model && Part.At==Bed.At && Part.Facing==Bed.Facing && Part.Grades==Bed.Grades) continue;
        Part.At=Bed.At;
        Part.Facing=Bed.Facing;
        Part.Grades=Bed.Grades;
        Mesh M;
        BedStalks(M,Bed);
        Show(Part,M);
    }
    for (auto It=Sections.CreateIterator();It;++It)
        if (!It.Value().Visible)
        {
            if (It.Value().Model) It.Value().Model->DestroyComponent();
            It.RemoveCurrent();
        }
}
