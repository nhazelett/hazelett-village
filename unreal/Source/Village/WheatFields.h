#pragma once
#include "ValleyPaths.h"

// Field centres and cutting widths in survey metres. One section is small
// enough to reach its centre from any corner. IDs belong to the land, not
// to the order in which a particular client's scenery is built.
namespace Grain
{
using Vale::XY;
struct Field
{
    int Key;
    XY Centre;
    int Across,Along;
    double Width,Length;
    XY Right;

    constexpr int Count() const { return Across*Along; }
    constexpr int Id(int I) const { return Key*100+I; }
    constexpr XY At(int I) const
    {
        return Centre+Right*((I%Across+.5-.5*Across)*Width)
            +Right.Turn()*((I/Across+.5-.5*Along)*Length);
    }
    bool Contains(XY P,double Margin=0.) const
    {
        const XY D=P-Centre;
        if (D.Box()>Width*Across+Length*Along+Margin) return false;
        return std::abs(D.Dot(Right))<=Width*Across*.5+Margin &&
               std::abs(D.Dot(Right.Turn()))<=Length*Along*.5+Margin;
    }
};

constexpr Field Fields[]={
    // The near three strips supply the three shared cuts on day five.
    {1,{-62.2,17.55},3,2,1.8,3.1,{1.,0.}},
    // Wagon road, Hearthmeadow, Old Orchard, Pebble Ford, watermill, Sunward Downs.
    {2,{-6.38,46.4},2,5,2.4,3.1,{1.,0.}},
    {3,{-158.45,135.4},3,4,2.5,3.,{.919145,.393919}},
    {4,{-4.8,-214.},6,11,2.8,3.,{.996802,-.079915}},
    {5,{-174.,228.},4,5,3.,3.,{.900447,.434966}},
    {6,{346.2,317.2},5,3,3.,3.,{.995953,.089879}},
    {7,{304.,789.},7,4,3.,3.,{.988771,.149438}}
};
constexpr const Field* Find(int Id)
{
    for (const auto& F:Fields)
        if (Id>=F.Id(0) && Id<F.Id(F.Count())) return &F;
    return nullptr;
}
inline bool Cultivated(XY P,double Margin)
{
    for (const auto& F:Fields)
        if (F.Contains(P,Margin)) return true;
    return false;
}
}
