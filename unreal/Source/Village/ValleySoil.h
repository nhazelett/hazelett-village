#pragma once
#include "ValleyPaths.h"

// Survey coordinates and distances are metres here. The same footprint
// checks drive the green placement outline, host and saved-bed validation.
namespace Vale
{
inline bool Arable(XY P,double HeightMetres,double Radius,double Radians)
{
    if(!(P.Box()<=910. && Radius>0. && Radius<=2.))return false;
    if(OnBridge(P,Radius*1.42+.6) || OnPier(P,Radius*1.42+.6) || InMill(P,Radius*1.42+.6) ||
       InGorge(P) || (P-Beacon).Len()<13. || (P-StoneRing).Len()<12. ||
       (P-WindWell).Len()<11. || (P-SaltRack).Len()<6. || (P-ReedHide).Len()<8.)return false;
    const auto& A=Land();
    if(!(std::abs(HeightMetres-Ground(P))<.005))return false;
    const XY Forward{std::cos(Radians)*Radius,std::sin(Radians)*Radius};
    const XY Right=Forward.Turn();
    for(int I=-1;I<=1;++I)for(int J=-1;J<=1;++J)
    {
        const auto Q=P+Forward*I+Right*J;
        if(Q.Box()>910. || A.Sample(Q,&Vertex::Bank)<.65 || PathEdge(Q)<.28 ||
           std::abs(Ground(Q)-HeightMetres)>.088)return false;
    }
    return true;
}
}
