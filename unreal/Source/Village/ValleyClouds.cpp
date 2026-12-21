#include "ValleyScene.h"
#include "Camp.h"
#include "CampScenery.h"
#include "Materials/MaterialInstanceDynamic.h"

namespace
{
struct FPuff
{
    FVector Mid;
    double Radius,Depth;
};

void Convection(ValeView::Mesh& M,FRandomStream& Dice,double Bearing,double Radius,double Height,double Size,int Count,double Tall)
{
    const FVector Out=FRotator(0.,Bearing,0.).Vector();
    const FVector Tangent(-Out.Y,Out.X,0.);
    const FVector Up=FVector::UpVector;
    const auto Range=[&](double A,double B){return double(Dice.FRandRange(float(A),float(B)));};
    const auto Base=Out*Radius+Up*Height;
    TArray<FPuff,TInlineAllocator<16>> Billow;
    const double Crest=Range(-.25,.25)*Count;
    const double Secondary=Range(2.1,3.9)*(Crest>0.?-1.:1.);
    const double Tail=Range(-.045,.045);
    const double Roll=Range(.64,1.17);
    for(int I=0;I<Count;I++)
    {
        // Low sheets overlap more than towers. Fill gaps between
        // isolated beads at the thin end of a distant bank.
        const double Drift=(Tall<.52?.63:.711)*(I-.5*Count+.5);
        const double Tower=FMath::Exp(-FMath::Square((Drift-Crest)*Roll))+
            .64*FMath::Exp(-FMath::Square((Drift-Crest-Secondary)*.74));
        const double R=Size*Range(.77,1.14)*(.46+.59*Tower+.126*FMath::Sin(I*2.12+.83));
        const double Depth=Tall*Range(.47,.69);
        const auto Point=Base+Tangent*(Drift+Range(-.16,.16))*Size+
            Out*Range(-.24,.25)*Size+Up*(R*Depth*.42+Tail*Drift*Size*Tall);
        Billow.Add({Point,Tall<.52?FMath::Max(.55*Size,R):R,Depth});
        if(Tower>.39 && Tall>.52)
        {
            const auto Crown=Point+Up*R*(.36+.26*Tower)*Tall+Tangent*R*Range(-.48,.48)-Out*R*.26;
            Billow.Add({Crown,R*Range(.46,.79),Tall*Range(.69,.97)});
        }
        if(I%2==0 || R>Size*.74)
        {
            const auto Near=Point-Out*R*.63+Tangent*R*.44-Up*R*.118*Tall;
            Billow.Add({Near,R*Range(.4,.68),.41*Tall});
            if(Tall>.78)
                Billow.Add({Point-Out*R*.69-Tangent*R*.437+Up*R*.178*Tall,
                    R*Range(.35,.55),Tall*Range(.44,.73)});
        }
    }
    constexpr int Sides=12,Rings=8;
    for(const auto& Puff:Billow)
    {
        const int32 Start=M.Points.Num();
        const double Phase=Range(0,6.);
        for(int T=0;T<=Rings;T++)for(int K=0;K<Sides;K++)
        {
            const double A=UE_DOUBLE_PI*(K*2.+(T&1))/Sides;
            const double B=UE_DOUBLE_PI*T/Rings;
            const double Speed=FMath::Sin(B);
            const double Variation=1.+Speed*(.044*FMath::Sin(A*4.+Phase+B*2.)+.027*FMath::Cos(A*3.-B*4.));
            const FVector N=Out*FMath::Cos(A)*Speed+Tangent*FMath::Sin(A)*Speed+Up*FMath::Cos(B);
            FVector Spot=Puff.Mid+Puff.Radius*Variation*FVector(N.X,N.Y,N.Z*Puff.Depth);
            // Give a single cloud a shared, slightly scalloped lower edge.
            const double Pad=Height-Size*.104*Tall;
            if(Spot.Z<Pad)Spot.Z=Pad+(Spot.Z-Pad)*.22;
            FVector Normal=FVector(N.X,N.Y,N.Z/Puff.Depth).GetSafeNormal();
            double Cover=0.;
            for(const auto& Other:Billow)
            {
                if(&Other==&Puff)continue;
                auto Q=(Spot-Other.Mid)/Other.Radius;
                Q.Z/=Other.Depth;
                const double Near=Vale::Smooth(1.36,.86,Q.Size());
                if(Near<.001)continue;
                Q.Z/=Other.Depth;
                Normal+=Q.GetSafeNormal()*(.67*Near);
                Cover=FMath::Max(Cover,Near);
            }
            const auto Shift=Spot-Base;
            const double High=Vale::Sat(.15+Shift.Z/(1.75*Size*FMath::Max(.44,Tall)));
            M.Add(Spot*100.,Normal.GetSafeNormal(),FColor::White,{High,Cover},{Shift.X,Shift.Y});
            M.Trail.Emplace(Shift.Z,Height);
            if(!T)continue;
            const auto L=Start+(T-1)*Sides+K;
            const auto R=Start+(T-1)*Sides+(K+1)%Sides;
            // At mid-latitudes the staggered azimuth alternates the
            // diagonal so the facets stay nearly equilateral.
            if(T&1)
            {
                if(T>1)M.Indices.Append({L,R,L+Sides});
                if(T<Rings)M.Indices.Append({L+Sides,R,R+Sides});
            }
            else
            {
                if(T>1)M.Indices.Append({L,R,R+Sides});
                if(T<Rings)M.Indices.Append({L,R+Sides,L+Sides});
            }
        }
    }
}
}

void FValleyScene::BuildBillows(ACampState& State)
{
    auto* Base=CampScenery::Shader(TEXT("M_ValeBillow"));
    if(!Base)
    {
        UE_LOG(LogTemp,Warning,TEXT("Far bank material unavailable"));
        return;
    }
    ValeView::Mesh M;
    FRandomStream Dice(41067);
    // Shape a few broad fronts with torn-off streaks below, alternating
    // with open views. The tall eastern and western banks catch sunlight
    // first. A gap over Old Oak also leaves room for the morning rainbow.
    struct FBank{double Bearing,Slope,Size,Tall;int Count;};
    const FBank Banks[]={
        {-18.,.153,317.,.36,13}, {2.,.158,217.,.47,6},
        {26.,.234,385.,1.57,11}, {18.,.201,201.,.31,8}, {42.,.289,152.,.84,5},
        {59.,.412,311.,.43,13}, {76.,.191,201.,.57,9},
        {103.,.148,347.,.94,11}, {119.,.163,224.,.38,11},
        {142.,.421,226.,.29,9}, {162.,.309,396.,1.2,12},
        {166.,.264,214.,.26,12}, {187.,.304,154.,.62,5},
        {217.,.183,342.,.46,15}, {234.,.241,363.,1.16,9},
        {244.,.163,245.,.35,9}, {279.,.497,185.,.51,10},
        {305.,.2,367.,1.16,15}, {319.,.216,165.,.56,5}
    };
    for(const auto& Bank:Banks)
    {
        // Keep the whole bank outside the 3.67 km exponential fog cutoff,
        // even from the outer hills. The outer sky shell begins at 8.2 km.
        const double Radius=Dice.FRandRange(5940.f,6360.f);
        Convection(M,Dice,Bank.Bearing,Radius,Radius*Bank.Slope,Bank.Size,Bank.Count,Bank.Tall);
    }
    Billows=M.Build(State,TEXT("FarClouds"),ValeView::Surface::Paint,false,false);
    if(!Billows)return;
    Billows->SetVisibility(false);
    Billows->SetBoundsScale(1.13f);
    Vapour=Billows->CreateDynamicMaterialInstance(0,Base);
#if !UE_BUILD_SHIPPING
    double Near=1.e7,Far=0.;
    for(const FVector& P:M.Points){Near=FMath::Min(Near,P.Size2D());Far=FMath::Max(Far,P.Size());}
    UE_LOG(LogTemp,Display,TEXT("RIDGE_CLOUDS %d triangles near=%.0fm far=%.0fm material=%d"),
        M.Indices.Num()/3,.01*Near,.01*Far,Vapour!=nullptr);
#endif
}
