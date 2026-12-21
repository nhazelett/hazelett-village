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

TArray<uint8> ReadSurfaces(bool Grove)
{
    TArray<uint8> Bytes;
    const auto File=FPaths::ProjectContentDir()/TEXT("Firelight/Tracks")/(Grove?TEXT("Woodland.bin"):TEXT("WorkSites.bin"));
    if (!FFileHelper::LoadFileToArray(Bytes,*File) ||
        Bytes.Num()!=ContactHeaderBytes+(Grove?6:Shapes)*Directions*Stride ||
        FMemory::Memcmp(Bytes.GetData(),Grove?"HVG1":"HVC1",ContactHeaderBytes))
        return {};
    return Bytes;
}
}

double FGatherSite::Width() const
{
    if(Loose())return 0.;
    if(Rock())return 72.*DisplayScale();
    if(Variant==3)return 40.*Size;
    if(Variant==7)return 58.*Size;
    return (Variant>=4?23.:29.5)*Size;
}

const TCHAR* FGatherSite::Action() const
{
    if(!Tree())return Rock()?TEXT("Mine boulder"):Wood()?TEXT("Pick up stick"):TEXT("Pick up stone");
    if(!Outside())return TEXT("Chop pine");
    return Variant==3?TEXT("Chop oak"):Variant>=4?TEXT("Chop birch"):Variant==2?TEXT("Chop spruce"):TEXT("Chop fir");
}

FString FGatherSite::ModelName() const
{
    if(Tree())return TEXT("Crown")+FString::FromInt(Variant);
    static const TCHAR* Stones[]={TEXT("rock_slate"),TEXT("rock_crag"),TEXT("boulder"),TEXT("rock_stack"),TEXT("rock_granite")};
    return Stones[Variant];
}

FTransform FGatherSite::FootTransform() const
{
    return FTransform(FRotator(0,-FMath::RadiansToDegrees(Yaw),0),Point,FVector(Size,Size,Bole()));
}

FTransform FGatherSite::BodyTransform() const
{
    const auto R=FRotator(0,-FMath::RadiansToDegrees(Yaw),0);
    if(Tree())return FTransform(R,Point+FVector(0,0,73.*Bole()),FVector(Size,Size,Outside()?Rise:Size));
    return FTransform(R,Point-FVector(0,0,8.*DisplayScale()),FVector(DisplayScale()));
}

FWorkContact FGatherSite::Contact(int32 Index,const FVector& Worker) const
{
    const bool Woodcut=Tree();
    double Radius=Woodcut ? (Variant==3?38.:Variant==7?51.:Variant>=4?21.:27.) : 61.;
    double Height=Woodcut ? 73. : 83.;
    const bool Grove=Outside() && (Woodcut?Variant>=3:Variant==4);
    const int Shape=Grove?(Woodcut?Variant-3:5):Woodcut?Variant:3+(Outside()?Variant:Index%4);
    static const TArray<uint8> Original=ReadSurfaces(false);
    static const TArray<uint8> Valley=ReadSurfaces(true);
    const auto& Table=Grove?Valley:Original;
    if (Table.Num() && Shape>=0 && Shape<(Grove?6:Shapes))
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
    return {Radius*K,Height*(Woodcut?Bole():K),Radius*K+(Woodcut?114.:120.)};
}
