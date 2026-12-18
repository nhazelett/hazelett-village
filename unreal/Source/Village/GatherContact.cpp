#include "Gather.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"

namespace
{
// Optional art calibration. 256 directions per shape, each storing the
// radius and height of a solid patch in millimetres at unit scale.
constexpr int Directions=256;
constexpr int Shapes=7;
constexpr int ContactHeaderBytes=4;
constexpr int Stride=4;

TArray<uint8> ReadSurfaces()
{
    TArray<uint8> Bytes;
    const auto File=FPaths::ProjectContentDir()/TEXT("Firelight/Tracks/WorkSites.bin");
    if (!FFileHelper::LoadFileToArray(Bytes,*File) ||
        Bytes.Num()!=ContactHeaderBytes+Shapes*Directions*Stride || FMemory::Memcmp(Bytes.GetData(),"HVC1",ContactHeaderBytes))
        return {};
    return Bytes;
}
}

FWorkContact FGatherSite::Contact(int32 Index,const FVector& Worker) const
{
    const bool Woodcut=Tree();
    double Radius=Woodcut ? 27. : 61.;
    double Height=Woodcut ? 73. : 83.;
    const int Shape=Woodcut ? Variant : 3+Index%4;
    static const TArray<uint8> Table=ReadSurfaces();
    if (Table.Num() && Shape>=0 && Shape<Shapes)
    {
        const FVector Local=Worker-Point;
        const double Angle=FMath::Atan2(Local.Y,Local.X)+Yaw;
        const int Bin=FMath::RoundToInt(Angle*(Directions/(2.*UE_DOUBLE_PI)))&(Directions-1);
        const auto* Pair=Table.GetData()+ContactHeaderBytes+(Shape*Directions+Bin)*Stride;
        const double R=(Pair[0]+256*Pair[1])*.1;
        const double H=(Pair[2]+256*Pair[3])*.1;
        if (R>=10. && R<=105. && H>=35. && H<=130.)
        {
            Radius=R;
            Height=H;
        }
    }
    const double K=DisplayScale();
    return {Radius*K,Height*K,Radius*K+(Woodcut?114.:120.)};
}
