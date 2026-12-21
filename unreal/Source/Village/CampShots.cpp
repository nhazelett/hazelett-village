#include "CampOpening.h"
#include "Camp.h"
#include "Camera/CameraActor.h"
#include "Camera/CameraComponent.h"
#include "Camera/PlayerCameraManager.h"
#include "GameFramework/PlayerController.h"

namespace
{
struct FSubject
{
    const TCHAR* Role=nullptr;
    const TCHAR* Lot=nullptr;
    const TCHAR* Step=nullptr;
    FSubject(const TCHAR* Actor=nullptr) : Role(Actor) {}
};
FSubject LotShot(const TCHAR* Name) { FSubject S; S.Lot=Name; return S; }
FSubject StepShot(const TCHAR* Name) { FSubject S; S.Step=Name; return S; }
struct FAngle
{
    double Start;
    FVector Eye,Target;
    double Lens;
    FVector EyeTravel=FVector::ZeroVector,Follow=FVector::ZeroVector;
    // A moving shot uses horizontal coordinates relative to its subject.
    FSubject Subject{};
};
const FAngle Views[]={
    {0,{25,-38,105},{264,49,116},43,{31,54,12},{0,0,8}},
    {2.94,{275,-141,42},{64,-21,56},43,{-27,152,13},{0,137,27},TEXT("Cart")},
    {4.89,{-140,269,65},{0,1280,161},47,{-32,22,29},{0,-584,-16}},
    {7.15,{296,-397,146},{15,-110,198},49,{-32,36,13},{0,0,17},TEXT("Cart")},
    {8.96,{121,236,148},{261,50,127},34,{12,-16,5}},
    {9.95,{534,320,128},{96,719,165},56,{24,-32,-19},{58,-19,-67}},
    {11.17,{282,411,142},{155,694,135},41,{-103,53,14},{6,0,3}},
    {14.61,{314,445,239},{-759,-213,166},50,{-113,3,33},{78,41,-29},LotShot(TEXT("cabin"))},
    {17.23,{91,263,129},{261,48,118},39,{-13,-13,5}},
    {19.47,{152,431,124},{163,691,137},38,{43,22,11}},
    {22.15,{324,-123,129},{-3,0,104},53,{-18,270,-31},{0,0,5},TEXT("Clem")},
    {25.68,{-36,-418,113},{188,12,101},54,{19,33,24},{30,-59,-17}},
    {28.94,{21,-139,116},{258,-26,91},61,{20,23,-3},{0,0,0}},
    {30.02,{61,803,199},{-21,874,144},43,{-14,11,-5},{-1,1,3}},
    {32.17,{64,-209,101},{263,-102,109},37,{37,35,4}},
    {35.81,{-11,-101,107},{263,-25,94},62,{23,125,17}},
    {40.86,{86,-62,121},{261,49,121},41,{23,17,6}},
    {44.66,{-324,-225,175},{135,8,102},53,{-23,115,72},{-42,20,20}},
    {47.71,{0,0,850},{-410,856,1190},60,{0,0,48},{-153,84,84}},
    {50.91,{-318,48,310},{0,649,138},48,{128,106,-62}},
    {53.37,{56,833,192},{-22,878,148},64,{11,-58,-25},{34,-42,21}},
    {55.14,{562,211,91},{87,793,172},54,{-6,34,28},{92,12,-42}},
    {57.83,{453,618,136},{212,808,139},38,{-51,-14,10}},
    {59.24,{-417,396,69},{-19,718,148},46,{-27,-14,6},{-23,7,7}},
    {60.66,{-307,485,61},{-178,615,58},42,{-22,-18,2},{0,0,4}},
    // Stay outside the right lantern, then follow Baxter inside the garden fence.
    {62.19,{272,-322,92},{-16,0,111},47,{-4,13,37},{0,0,13},TEXT("Hale")},
    {64.74,{-385,75,64},{-194,266,39},55,{-10,-85,11},{62,-119,-5}},
    {66.74,{-373,-137,133},{19,157,101},47,{34,7,9},{-52,-7,-3}},
    {69.31,{-38,63,131},{246,27,100},42,{17,-47,-11},{17,21,11}},
    {72.09,{-232,-76,138},{0,145,133},37,{34,31,17}},
    {76.38,{-252,55,155},{-1,145,142},36,{32,-51,-9}},
    {79.21,{-332,23,76},{-123,127,66},37,{21,19,-13}},
    {81.5,{83,442,315},{-828,-190,147},56,{-86,-16,-18},{82,32,-47},LotShot(TEXT("cabin"))},
    {83.46,{-257,76,139},{-521,-44,39},38,{-39,39,7},{0,4,2},StepShot(TEXT("build_bed"))},
    {87.66,{-103,353,227},{-232,717,215},46,{-99,69,-30},{29,36,-14}},
    {90.11,{-274,-77,141},{-2,146,133},36,{44,36,11}},
    {92.17,{-163,14,192},{-33,118,129},38,{21,4,-11},{0,0,-9}},
    {94.65,{-211,-18,153},{-11,124,158},39,{29,23,1},{0,-3,-1}},
    {98.1,{-295,-53,122},{-4,144,132},34,{38,24,18}},
    {101.13,{-197,-45,151},{-4,145,151},27,{24,22,4}},
    {104.78,{-343,64,113},{-44,137,103},50,{-43,-45,41},{2,-4,1}},
    {108.11,{454,655,199},{-17,792,149},43,{-26,-39,-11},{-7,58,-15}},
    {110.42,{-194,-114,125},{-2,146,126},41,{-24,64,31}},
    {113.24,{-244,-1,134},{-5,141,137},39,{21,-14,9}},
    {116.46,{-349,-115,109},{-34,103,92},51,{73,2,51},{16,0,15}},
    {119.06,{-124,-172,166},{-1,147,129},38,{-33,36,-21}},
    {121.6,{-247,-50,145},{-1,144,125},43,{-48,20,9}},
    {124.25,{-341,-317,176},{-9,50,92},54,{-172,-149,238},{19,-62,4}},
    {FCampOpening::Length,{}, {},54}
};
}

bool FCampChapter::HasSubjects(bool Campaign) const
{
    for (const auto& V:Views)
    {
        const auto& S=V.Subject;
        if (S.Role && Stage.Find(S.Role)<0) return false;
        if (Campaign && S.Lot && !FVillagePlan::Get().Lots.Contains(S.Lot)) return false;
        if (Campaign && S.Step && !FStoryBook::Get().Task(S.Step)) return false;
    }
    return true;
}

void FCampChapter::Frame(const ACampState& State,APlayerController& PC,double At)
{
    int32 I=0;
    while (I+2<UE_ARRAY_COUNT(Views) && At>=Views[I+1].Start) ++I;
    const auto& V=Views[I];
    const double Duration=Views[I+1].Start-V.Start;
    const double A=(At-V.Start)/Duration;
    const double Blend=FMath::Lerp(A,FMath::SmoothStep(0.,1.,A),.52);
    FVector Offset=FVector::ZeroVector;
    if (V.Subject.Role)
    {
        Offset=Stage.At(Stage.Find(V.Subject.Role),At).GetLocation();
        Offset.Z=0;
    }
    FVector Origin=Offset+V.Eye+V.EyeTravel*Blend;
    CloseToFire=Origin.Size2D()<151.;
    FVector Look=Offset+V.Target+V.Follow*Blend;
    // In the standalone wagon review the set is beside the fire. In the
    // story, use the actual street and the garden that the players made.
    if (State.Story.Campaign())
    {
        if (V.Subject.Lot)
        {
            const auto& Plot=FVillagePlan::Get().Lots.FindChecked(V.Subject.Lot);
            const bool Evening=V.Start<CampOpening::Dawn;
            Origin=Evening?Plot.Local(1090-88*Blend,665-127*Blend,425-44*Blend):
                Plot.Local(941-39*Blend,-381+103*Blend,335-21*Blend);
            Look=Plot.Local(38,Evening?149.-48*Blend:0.,160.);
        }
        else if (V.Subject.Step)
        {
            const auto Here=FStoryBook::Get().Task(V.Subject.Step)->Place.Point;
            Origin=Here+FVector(219-78*Blend,-352+21*Blend,235-39*Blend);
            Look=Here+FVector(0,0,41);
        }
    }
    if (V.Start==9.95)
        Look.Z+=18.*(1.-FMath::SmoothStep(10.37,10.84,At));
    if (V.Start==53.37)
    {
        // Keep the mayor's face in the shot as he climbs onto the step.
        const double Lift=29.*FMath::SmoothStep(54.08,54.5,At);
        Origin.Z+=Lift;
        Look.Z+=Lift*1.21;
    }
    if (V.Start==59.24)
    {
        // Lead the leap, then follow his feet to the road.
        const double Air=FMath::SmoothStep(59.73,60.53,At);
        Look+=FVector(-139*Air,-101*Air,22*FMath::SmoothStep(59.58,60.,At)-117*FMath::SmoothStep(60.06,60.61,At));
    }
    Camera->SetActorLocationAndRotation(Origin,(Look-Origin).Rotation());
    Camera->GetCameraComponent()->SetFieldOfView(V.Lens);
    if (PC.GetViewTarget()!=Camera) PC.SetViewTarget(Camera);
    if (PC.PlayerCameraManager)
    {
        if (Shot!=I) PC.PlayerCameraManager->SetGameCameraCutThisFrame();
        PC.PlayerCameraManager->UpdateCamera(0.f);
    }
    Shot=I;
}
