#include "LaterDays.h"
#include "Workshop.h"
#include "VillageSquare.h"
#include "TowerLens.h"
#include "CampWardrobe.h"
#include "Camera/PlayerCameraManager.h"
#include "GameFramework/PlayerController.h"
#include "ScenePieces.h"
#include "TrailRules.h"
#include "Components/PointLightComponent.h"
#include "Components/PoseableMeshComponent.h"
#include "Engine/World.h"
#include "EngineUtils.h"

namespace
{
using Tint=const TCHAR*;
const FVector TowerOffset(-54.,-279.,0);

// Simple upright figures. One height each, facing along X.
struct FFigure
{
    FScenePieces& View;
    FString Id;
    FVector Feet;
    float Yaw;
    FVector At(double X,double Y,double Z) const { return Feet+FRotator(0,Yaw,0).RotateVector(FVector(X,Y,Z)); }
    void Bit(const TCHAR* Name,FVector P,FVector Size,Tint Hue,Tint Kind=TEXT("Sphere"),FRotator Turn=FRotator::ZeroRotator)
    {
        View.Shape(Id+Name,At(P.X,P.Y,P.Z),Size,Hue,FRotator(Turn.Pitch,Turn.Yaw+Yaw,Turn.Roll),Kind);
    }
    void Stand(Tint Skin,Tint Coat,Tint Legs,Tint Hair,bool Skirt,double Lift)
    {
        for (int32 Side:{-1,1})
        {
            const TCHAR* Leg=Side<0?TEXT("legl"):TEXT("legr");
            const TCHAR* Shoe=Side<0?TEXT("shoel"):TEXT("shoer");
            const TCHAR* Arm=Side<0?TEXT("arml"):TEXT("armr");
            const TCHAR* Hand=Side<0?TEXT("handl"):TEXT("handr");
            Bit(Leg,{0,Side*9.,43},{13,13,78},Legs,TEXT("Cylinder"));
            Bit(Shoe,{5,Side*9.,5},{25,11,10},TEXT("4a2c22"));
            Bit(Arm,{3,Side*25.,112},{11,11,51},Coat,TEXT("Cylinder"),{0,0,Side*-13.f});
            Bit(Hand,{6,Side*31.,84},{10,10,12},Skin);
        }
        if (Skirt) Bit(TEXT("skirt"),{0,0,70},{54,54,80},Coat,TEXT("Cone"));
        Bit(TEXT("body"),{0,0,112},{31,40,58},Coat);
        Bit(TEXT("neck"),{0,0,140},{11,11,14},Skin,TEXT("Cylinder"));
        Bit(TEXT("head"),{1,0,157+Lift},{22,20,27},Skin);
        Bit(TEXT("hair"),{-4,0,162+Lift},{23,23,25},Hair);
        for (int32 Side:{-1,1})
            Bit(Side<0?TEXT("eyel"):TEXT("eyer"),{11.4,Side*4.3,158+Lift},{2.5,3,3.6},TEXT("241a18"));
        Bit(TEXT("smile"),{11,0,151+Lift},{2,7,1.7},TEXT("8f3f3a"));
    }
};

float Toward(FVector From,FVector To) { return float((To-From).Rotation().Yaw); }

// A newcomer with a finished body stands, walks and talks like the rest.
bool Living(FScenePieces& View,const TCHAR* Name,FVector Feet,float Yaw,double T,bool Walking=false)
{
    auto* Guest=View.State.StoryScene.Later.Guests.Find(Name);
    if (!Guest || !Guest->Body) return false;
    View.State.StoryScene.Later.Here.Add(Name);
    Guest->Locate(Feet,Yaw);
    const double Stride=(Guest->WalkCmPerSecond>0.f?Guest->WalkCmPerSecond:154.)*Guest->Body->GetComponentScale().Z;
    Guest->Take.Apply(*Guest->Body,Walking?140./60+FMath::Fmod(T*235./Stride,59./60):FMath::Fmod(T,132./60));
    Guest->Body->RefreshBoneTransforms();
    return true;
}

// A still figure sways a little as it talks or walks, so it never looks parked.
bool Statue(FScenePieces& View,const TCHAR* Id,const TCHAR* Model,FVector Feet,float Yaw,double T,const FSceneActor* Actor)
{
    if (!CampScenery::Model(Model)) return false;
    const bool Step=Actor && Actor->Moving && !Actor->Vehicle;
    const double Beat=Step?Actor->Travelled/31.:T*1.5;
    const FRotator Turn(Step?-2.:FMath::Sin(Beat)*.7,Yaw-90.+FMath::Sin(Beat*.7)*(Step?3.:1.6),FMath::Sin(Beat)*(Step?3.:.8));
    View.Part(Id,Model,FTransform(Turn,Feet+FVector(0,0,Step?FMath::Abs(FMath::Sin(Beat))*2.5:0.),
        FVector(1,1,1+FMath::Sin(T*1.7)*.003)));
    return true;
}

void Ezgi(FScenePieces& View,const FFamilyStory& S,double T,float Yaw)
{
    if (S.Day==7 && !S.Find(TEXT("meet_ezgi"))) return;
    const auto& Film=View.State.StoryScene.Stage;
    const auto* Rolling=Film.Find(TEXT("wagon"));
    const double Rock=Rolling && Rolling->Moving?FMath::Sin(Rolling->Travelled/43.)*.9:0.;
    const FVector Van=Rolling?Rolling->At:FVector(-5500,-1020,0);
    const FRotator Course(Rock*.5,Rolling?Rolling->Yaw:0.f,Rock);
    auto Block=[&](const TCHAR* Id,FVector P,FVector Size,Tint Hue,Tint Kind=TEXT("Cube"),FRotator Turn=FRotator::ZeroRotator)
    {
        View.Shape(FString(TEXT("van-"))+Id,Van+Course.RotateVector(P),Size,Hue,
            (Course.Quaternion()*Turn.Quaternion()).Rotator(),Kind);
    };
    auto& Later=View.State.StoryScene.Later;
    if (Later.Ox.Body)
    {
        // One very patient ox, still in his traces. From the next morning he
        // grazes beyond the wagon, out of the practice ring.
        Later.Here.Add(TEXT("ox"));
        const bool Loose=S.Day>7;
        Later.Ox.Locate(Loose?Van+FVector(1330,389,0):Van+FRotator(0,Course.Yaw,0).RotateVector({352,0,0}),
            Loose?180.f:float(Course.Yaw));
        Later.Ox.Body->SetWorldScale3D(FVector(1.12));
        if (Rolling && Rolling->Moving && Later.OxWalk.Count())
            Later.OxWalk.Apply(*Later.Ox.Body,FMath::Frac(Rolling->Travelled/165.)*Later.OxWalk.Length());
        else Later.Ox.Take.Apply(*Later.Ox.Body,FMath::Fmod(T,FMath::Max(.1,Later.Ox.Take.Length())));
        const bool Shafts=CampScenery::Model(TEXT("EzgiWagon"))!=nullptr;
        if (!Loose) for (int32 Side:{-1,1})
            Block(Side<0?TEXT("tracel"):TEXT("tracer"),{Shafts?321.:276.,Side*44.,72},{Shafts?172.:262.,7,7},TEXT("95673c"));
    }
    if (CampScenery::Model(TEXT("EzgiWagon")) && CampScenery::Model(TEXT("EzgiWagonWheel")))
    {
        // The coach faces along Y, with the door on its right as it travels.
        const FTransform Coach(Course.Quaternion()*FRotator(0,-90,0).Quaternion(),Van);
        View.Part(TEXT("coach"),TEXT("EzgiWagon"),Coach);
        const FQuat Roll=FRotator(0,0,Rolling?FMath::Fmod(FMath::RadiansToDegrees(Rolling->Travelled/39.),360.):0.).Quaternion();
        for (int32 I=0;I<4;++I)
            View.Part(FString::Printf(TEXT("coachwheel%d"),I),TEXT("EzgiWagonWheel"),
                FTransform(Roll,FVector(I%2?84:-84,I<2?-92:92,39))*Coach);
    }
    else
    {
        for (int32 I=0;I<4;++I)
        {
            const double Turned=Rolling?FMath::RadiansToDegrees(Rolling->Travelled/39.):0.;
            const FVector Hub(I%2?92.:-92.,I<2?-84.:84.,39);
            for (int32 J=0;J<3;++J)
                Block(*FString::Printf(TEXT("spoke%d%d"),I,J),Hub+FVector(0,I<2?-6.5:6.5,0),{70,2,7},TEXT("a8762c"),TEXT("Cube"),
                    FRotator(-Turned+60*J,0,0));
        }
        Block(TEXT("floor"),{0,0,62},{296,150,14},TEXT("b98a3d"));
        Block(TEXT("box"),{0,0,143},{276,134,150},TEXT("e59bb0"));
        Block(TEXT("belt"),{0,0,106},{282,140,8},TEXT("e8bd5c"));
        Block(TEXT("crown"),{0,0,222},{300,158,11},TEXT("e8bd5c"));
        Block(TEXT("roof"),{0,0,229},{282,144,54},TEXT("c56a88"),TEXT("Sphere"));
        Block(TEXT("door"),{25,69,133},{67,7,126},TEXT("8d4260"));
        Block(TEXT("knob"),{49,75,132},{7,7,7},TEXT("ffdc84"),TEXT("Sphere"));
        Block(TEXT("window"),{-75,69,154},{74,7,57},TEXT("ffe2a0"));
        Block(TEXT("sill"),{-75,75,121},{87,19,7},TEXT("e8bd5c"));
        Block(TEXT("step"),{10,103,19},{92,54,38},TEXT("b98a3d"));
        Block(TEXT("shaft"),{190,0,58},{104,10,10},TEXT("95673c"));
        for (int32 I=0;I<4;++I)
            Block(*FString::Printf(TEXT("wheel%d"),I),{I%2?92.:-92.,I<2?-84.:84.,39},{78,78,11},TEXT("e8bd5c"),
                TEXT("Cylinder"),{0,0,90});
        for (int32 I=0;I<7;++I)
            Block(*FString::Printf(TEXT("fringe%d"),I),{-126.+I*42,81,209},{27,5,20},I%2?TEXT("fff0ce"):TEXT("d4708f"));
    }

    const auto* Lady=Film.Find(TEXT("Ezgi"));
    FSceneActor Off;
    FVector Feet=Lady?Lady->At:FVector::ZeroVector;
    if (Lady && Lady->Moving) Yaw=Lady->Yaw;
    const bool Dry=S.Done(TEXT("stones_c"));
    if (S.Day==7 && Dry && Later.Waiting && Later.StepDown.Count() && Later.Guests.Contains(TEXT("Ezgi"))) Later.StepAt=T;
    Later.Waiting=S.Day==7 && !Dry;
    const double Since=T-Later.StepAt;
    const bool Stepping=!Lady && S.Day==7 && Later.Stepping(T);
    // Facing out of the door the whole way down, then round to whoever is there.
    if (Stepping) Yaw=90;
    if (!Lady)
    {
        // She walks over when the next job is somewhere else.
        const auto& Way=View.State.StoryScene.Stage.Stroll(TEXT("Ezgi"),LaterDays::Spot(TEXT("Ezgi"),S),Yaw,T,
            Stepping || (S.Window(1).Task!=nullptr && !(Since>=0 && Since<6)));
        Feet=Way.At;
        Yaw=Way.Yaw;
        Off.Moving=Way.Walking;
        Off.Travelled=T*235.;
        Lady=&Off;
    }
    if (Stepping)
    {
        auto& Her=Later.Guests[TEXT("Ezgi")];
        Later.Here.Add(TEXT("Ezgi"));
        // The motion starts up on the step. Its last frame stands on the stone.
        Her.Locate(Van+FVector(-7,108,38),90);
        Later.StepDown.Apply(*Her.Body,Since);
    }
    else if (!Living(View,TEXT("Ezgi"),Feet,Yaw,T,Lady==&Off && Off.Moving) && !Statue(View,TEXT("ezgi"),TEXT("GuestEzgi"),Feet,Yaw,T,Lady))
    {
        FFigure Her{View,TEXT("ezgi-"),Feet,Yaw};
        Her.Stand(TEXT("d9a07c"),TEXT("d15f86"),TEXT("7c3a57"),TEXT("33211f"),true,FMath::Sin(T*1.7)*.7);
        Her.Bit(TEXT("curl"),{-11,0,141},{23,29,42},TEXT("33211f"));
        Her.Bit(TEXT("scarf"),{2,0,137},{25,27,11},TEXT("f0c662"));
        Her.Bit(TEXT("brooch"),{16,0,133},{5,8,8},TEXT("6fc4c0"));
    }

    // Six flat stones. Two go down with each step.
    const TCHAR* Steps[]={TEXT("stones_a"),TEXT("stones_b"),TEXT("stones_c")};
    for (int32 I=0;I<3;++I)
    {
        const auto* Step=FStoryBook::Get().Task(Steps[I]);
        if (!Step) continue;
        const bool Down=S.Done(Steps[I]);
        for (int32 J=0;J<2;++J)
        {
            const FVector P=Step->Place.Point+FVector(J?27:-24,J?-37:34,Down?LaterDays::StoneTop-6.5:1);
            View.Shape(FString::Printf(TEXT("stone%d%d-%d"),I,J,int(Down)),P,Down?FVector(83,68,13):FVector(98,83,3),
                Down?J?TEXT("9ba29c"):TEXT("88918e"):TEXT("6a4c36"),FRotator(0,31*I+17*J,0),TEXT("Cylinder"));
        }
    }
}

void Claws(FScenePieces& View,const FFamilyStory& S)
{
    const TCHAR* Trees[]={TEXT("claws_a"),TEXT("claws_b"),TEXT("claws_c")};
    const double Heights[]={55,132,231};
    for (int32 I=0;I<3;++I)
    {
        const auto* Step=FStoryBook::Get().Task(Trees[I]);
        if (!Step) continue;
        const FVector P=Step->Place.Point+FVector(0,112,0);
        const FString Id=FString::Printf(TEXT("claw%d"),I);
        // Use the same split conifers as the trail. Bend the three
        // scratches around each trunk at the original clue height.
        const FString Kind=FString::FromInt(I);
        const FString Foot=TEXT("Roots")+Kind,Top=TEXT("Crown")+Kind;
        const FRotator Turn(0,40*I,0);
        if (CampScenery::Model(Foot) && CampScenery::Model(Top))
        {
            const double K=1.10+.05*I;
            View.Part(Id+TEXT("roots"),Foot,FTransform(Turn,P,FVector(K,K,1.28)));
            View.Part(Id+TEXT("boughs"),Top,FTransform(Turn,P+FVector(0,0,73.*1.28),FVector(K,K,1.15)));
        }
        else
        {
            View.Shape(Id+TEXT("trunk"),P+FVector(0,0,205),{62,62,410},TEXT("65493a"),Turn,TEXT("Cylinder"));
            for (int H=0;H<3;++H)
                View.Shape(Id+TEXT("needle")+FString::FromInt(H),P+FVector(0,0,422.+112.*H),
                    {338.-63.*H,338.-63.*H,327.},TEXT("244f39"),Turn,TEXT("Cone"));
        }
        for (int32 J=-1;J<=1;++J)
        {
            const FString Mark=Id+FString::FromInt(J);
            const FVector Out=FRotator(0,J*25.-90.,0).Vector();
            const FVector At=P+Out*(I==0?31.:27.)+FVector(0,0,Heights[I]+J*5);
            const FRotator R(15.+J*4.,J*25.,0);
            const double H=(I==2?74.:46.)-FMath::Abs(J)*5.;
            View.Shape(Mark+TEXT("cut"),At,{10.3,17.,H+5.},TEXT("60341e"),R,TEXT("Sphere"));
            View.Shape(Mark,At+Out*3.,{6.6,14.,H},TEXT("ffcd82"),R,TEXT("Sphere"));
        }
    }
}

void Forge(FScenePieces& View,const FFamilyStory& S,double T)
{
    const FVector P=LaterDays::Grindstone();
    const auto* Step=S.Current();
    const bool Turning=Step && Step->Key==TEXT("sharpen") && S.Hands;
    for (int32 Side:{-1,1})
    {
        View.Shape(FString::Printf(TEXT("grindpost%d"),Side),P+FVector(0,Side*18,36),{14,9,72},TEXT("725039"));
        View.Shape(FString::Printf(TEXT("grindfoot%d"),Side),P+FVector(0,Side*18,5),{72,13,10},TEXT("5a3527"));
        for (int32 Brace:{-1,1})
            View.Shape(FString::Printf(TEXT("grindbrace%d%d"),Side,Brace),P+FVector(Brace*15,Side*18,23),
                {46,8,8},TEXT("a4633f"),FRotator(-Brace*51,0,0));
    }
    const auto Along=FRotator(0,0,90);
    const FVector Hub=P+FVector(0,0,71);
    View.Shape(TEXT("grindwheel"),Hub,{61,61,17},TEXT("908d83"),Along,TEXT("Cylinder"));
    View.Shape(TEXT("grindface"),Hub,{55,55,17.5},TEXT("bdb7a6"),Along,TEXT("Cylinder"));
    View.Shape(TEXT("grindhub"),Hub,{27,27,19},TEXT("664634"),Along,TEXT("Cylinder"));
    View.Shape(TEXT("grindaxle"),Hub,{10,10,57},TEXT("4b4c58"),Along,TEXT("Cylinder"));
    const FVector Pin=Workshop::Pin(Turning?T:0.);
    const auto Radial=Pin-Hub-FVector(0,58,0);
    const FRotator Angle(FMath::RadiansToDegrees(FMath::Atan2(Radial.Z,Radial.X)),0,0);
    for (int32 I=0;I<5;++I)
    {
        const FRotator Turn(Angle.Pitch+72.*I,Angle.Yaw,0);
        const auto Line=Turn.Vector();
        View.Shape(FString::Printf(TEXT("grindbolt%d"),I),Hub+Line*10.,{3,3,20.5},
            TEXT("d59649"),Along,TEXT("Cylinder"));
        View.Shape(FString::Printf(TEXT("grindmark%d"),I),Hub+Line*(19+I),{8,18.2,1.15},
            TEXT("8d8879"),Turn);
    }
    View.Shape(TEXT("grindcrank"),Hub+FVector(0,27,0)+.5*Radial,{16,6,6},TEXT("a46637"),Angle);
    View.Shape(TEXT("grindhandle"),Pin-FVector(0,12,0),{5.4,5.4,40},TEXT("512a22"),Along,TEXT("Cylinder"));
    View.Shape(TEXT("grindcap"),Pin+FVector(0,8,0),{6.9,6.9,3},TEXT("ce863c"),Along,TEXT("Cylinder"));
    View.Shape(TEXT("grindpail"),P+FVector(-49,-8,15),{31,31,30},TEXT("845b3d"),FRotator::ZeroRotator,TEXT("Cylinder"));
    View.Shape(TEXT("grindwater"),P+FVector(-49,-8,30),{27,27,1},TEXT("65858c"),FRotator::ZeroRotator,TEXT("Cylinder"));
}

void Pavilion(FScenePieces& View,const FFamilyStory& S,double T,FLaterScene& Scene)
{
    const auto& Plot=FVillagePlan::Get().Lots.FindChecked(TEXT("pavilion"));
    const TCHAR* Lights[]={TEXT("rope_a"),TEXT("rope_b")};
    // The finished pavilion is a stone stage with a high ceiling.
    const bool Tall=CampScenery::Model(TEXT("NamingPavilion"))!=nullptr;
    const bool Wide=VillageSquare::ClearRear(View.State);
    const double Decor=Wide?1.:.5;
    auto At=[&](double X,double Y,double Z)
    {
        return Wide?VillageSquare::Local(Plot,X,Y,Z):Plot.Local(X,Y,Z);
    };
    const double Door=Tall?278.:376.,Lift=Tall?201.:182.;
    // Two standing lanterns light the front steps.
    for (int32 I=0;I<2;++I)
    {
        const auto* Step=FStoryBook::Get().Task(Lights[I]);
        if (!Step || !S.Done(Lights[I])) continue;
        const FVector P=Step->Place.Point;
        const FString Id=FString::Printf(TEXT("stagelight%d"),I);
        View.Shape(Id+TEXT("foot"),P+FVector(0,0,11),{58,58,22},TEXT("8b9390"),FRotator::ZeroRotator,TEXT("Cylinder"));
        View.Shape(Id+TEXT("pole"),P+FVector(0,0,120),{13,13,210},TEXT("6d4329"),FRotator::ZeroRotator,TEXT("Cylinder"));
        View.Shape(Id+TEXT("shelf"),P+FVector(0,0,226),{45,45,7},TEXT("4b2f22"));
        View.Shape(Id+TEXT("glow"),P+FVector(0,0,250),{29,29,42+1.5*FMath::Sin(T*7+I)},TEXT("ffb550"));
        for (int32 J=0;J<4;++J)
            View.Shape(Id+FString::FromInt(J),P+FVector(J%2?17:-17,J<2?17:-17,250),{4,4,44},TEXT("4b2f22"));
        View.Shape(Id+TEXT("cap"),P+FVector(0,0,285),{57,57,29},TEXT("527277"),FRotator::ZeroRotator,TEXT("Cone"));
    }
    if (S.Done(TEXT("roof_ribbon")))
    {
        // A bow over the steps, small enough to leave the bell in view.
        const double Tie=Tall?366.:355.;
        const FRotator Front(0,Plot.Facing,0);
        View.Shape(TEXT("bowknot"),At(Door+3,0,Tie),FVector(22,28,28)*Decor,TEXT("f1c75d"),Front,TEXT("Sphere"));
        for (int32 Side:{-1,1})
        {
            const FString Id=Side<0?TEXT("bowl"):TEXT("bowr");
            View.Shape(Id+TEXT("loop"),At(Door,Side*20,Tie+5),FVector(14,72,40)*Decor,TEXT("c14f45"),FRotator(0,Plot.Facing,Side*-17.f),TEXT("Sphere"));
            View.Shape(Id+TEXT("tail"),At(Door,Side*9,Tie-17),FVector(5,18,62)*Decor,TEXT("c14f45"),
                FRotator(0,Plot.Facing,Side*(16.f+3.f*float(FMath::Sin(T*1.6+Side)))));
        }
    }
    if (!S.Done(TEXT("thumbprint"))) return;
    const bool Ring=S.Day==9 && (S.Phase==FFamilyStory::Night || S.Phase==FFamilyStory::Sleep);
    if (Ring && Scene.RangAt<0)
    {
        Scene.RangAt=T;
        CampScenery::Play(View.State,TEXT("IronBell"),At(45,0,190+Lift),1.f,.5f);
    }
    if (!Ring) Scene.RangAt=-1;
    const double Age=Ring?T-Scene.RangAt:99;
    const double Swing=Age<9?FMath::Sin(Age*4.2)*23.*FMath::Exp(-Age*.35):0;
    const auto Hang=[&](double Z){ return At(45,FMath::Sin(FMath::DegreesToRadians(Swing))*(236-Z),Z+Lift); };
    View.Shape(TEXT("bellrope"),Hang(224),FVector(8,8,58)*Decor,TEXT("dfbc80"));
    View.Shape(TEXT("bell"),Hang(191),FVector(98,98,112)*Decor,TEXT("b38742"),FRotator(0,Plot.Facing,Swing),TEXT("Cone"));
    View.Shape(TEXT("belllip"),Hang(165),FVector(110,110,18)*Decor,TEXT("d7a957"),FRotator(0,Plot.Facing,Swing),TEXT("Cylinder"));
    View.Shape(TEXT("bellclapper"),Hang(158),FVector(26,26,30)*Decor,TEXT("5c4630"),FRotator::ZeroRotator,TEXT("Sphere"));
}

void Balloon(FScenePieces& View,const FFamilyStory& S,double T,float Yaw)
{
    // Until the balloon lands it is a speck on the horizon, coming this way.
    const auto& Film=View.State.StoryScene.Stage;
    const auto* Craft=Film.Find(TEXT("balloon"));
    const bool Far=!S.Find(TEXT("meet_balloon"));
    const FVector P=Craft?Craft->At:Far?FVector(1900+90*FMath::Sin(T*.05),2700,1850+40*FMath::Sin(T*.21)):FVector(-5480,690,0);
    const double Bob=FMath::Sin(T*.8)*7;
    const auto* Flyer=Film.Find(TEXT("The Balloonist"));
    auto& Later=View.State.StoryScene.Later;
    if (CampScenery::Model(TEXT("BalloonBasket")) && CampScenery::Model(TEXT("BalloonEnvelope")))
    {
        View.Part(TEXT("wicker"),TEXT("BalloonBasket"),FTransform(FRotator(0,LaterDays::BasketYaw-90,0),P));
        // The ropes give a little in the wind and hang still for the climb.
        Later.Sway=FMath::FInterpTo(Later.Sway,Flyer && Flyer->Busy>0?0.f:1.f,View.State.GetWorld()->GetDeltaSeconds(),2.f);
        View.Part(TEXT("envelope"),TEXT("BalloonEnvelope"),FTransform(FRotator(Later.Sway*FMath::Sin(T*.8),
            LaterDays::BasketYaw-90,Later.Sway*FMath::Sin(T*.57+1)),P+FVector(0,0,98)));
    }
    else
    {
        View.Shape(TEXT("basket"),P+FVector(0,0,49),{124,124,90},TEXT("a87443"),FRotator::ZeroRotator,TEXT("Cylinder"));
        View.Shape(TEXT("basketrim"),P+FVector(0,0,96),{136,136,11},TEXT("704326"),FRotator::ZeroRotator,TEXT("Cylinder"));
        const TCHAR* Dyes[]={TEXT("cf5747"),TEXT("f3cf7c"),TEXT("47817f"),TEXT("f3cf7c")};
        for (int32 I=0;I<4;++I)
        {
            const double A=PI*(.25+.5*I);
            const FVector From=P+FVector(FMath::Cos(A)*57,FMath::Sin(A)*57,97);
            const FVector To=P+FVector(FMath::Cos(A)*109,FMath::Sin(A)*109,344+Bob);
            View.Shape(FString::Printf(TEXT("stay%d"),I),(From+To)*.5,{FVector::Distance(From,To),4,4},TEXT("e4c68e"),(To-From).Rotation());
            View.Shape(FString::Printf(TEXT("panel%d"),I),P+FVector(0,0,535+Bob),{432,190,472},Dyes[I],FRotator(0,45*I,0),TEXT("Sphere"));
        }
        for (int32 I=0;I<2;++I)
            View.Shape(I?TEXT("burnbarb"):TEXT("burnbara"),P+FVector(0,0,205),{160,5,5},TEXT("5b4a40"),FRotator(0,I?135:45,0));
        View.Shape(TEXT("burnpot"),P+FVector(0,0,213),{27,27,17},TEXT("5b4a40"),FRotator::ZeroRotator,TEXT("Cylinder"));
        View.Shape(TEXT("burner"),P+FVector(0,0,235),{20,20,27+5*FMath::Sin(T*9)},TEXT("ffb35c"),FRotator::ZeroRotator,TEXT("Cone"));
    }
    const FVector Feet=Flyer?Flyer->At:Far?P+FVector(0,0,9):LaterDays::Spot(TEXT("The Balloonist"),S);
    if (Flyer?Flyer->Steady() || (Flyer->Moving && !Flyer->Vehicle):Far) Yaw=Flyer?Flyer->Yaw:LaterDays::BasketYaw;
    if (Living(View,TEXT("The Balloonist"),Feet,Yaw,T)) return;
    const double Hop=Flyer && Flyer->Moving && !Flyer->Vehicle?FMath::Abs(FMath::Sin(Flyer->Travelled/31.))*2.5:0.;
    FFigure Pilot{View,TEXT("pilot-"),Feet+FVector(0,0,Hop),Yaw};
    Pilot.Stand(TEXT("9b6548"),TEXT("8b5b34"),TEXT("44546a"),TEXT("6b3a24"),false,FMath::Sin(T*2)*.6);
    Pilot.Bit(TEXT("cap"),{-2,0,169},{27,26,16},TEXT("6d4327"));
    Pilot.Bit(TEXT("strap"),{-2,0,169},{28,27,4},TEXT("3f2a20"),TEXT("Cylinder"));
    for (int32 Side:{-1,1})
        Pilot.Bit(Side<0?TEXT("lensl"):TEXT("lensr"),{10,Side*5.,170},{6,9,8},TEXT("a9d3d6"));
    Pilot.Bit(TEXT("scarf"),{3,0,138},{26,27,10},TEXT("e8e0c8"));
    Pilot.Bit(TEXT("scarftail"),{-17,9,125},{5,11,43},TEXT("e8e0c8"),TEXT("Cube"),{-24.f+7.f*float(FMath::Sin(T*2.2)),0,0});
    if (S.Done(TEXT("sell_one"))) Pilot.Bit(TEXT("bought"),{14,33,88},{7,6,49},TEXT("aab4b7"),TEXT("Cube"),{0,0,22});
}

void Festival(FScenePieces& View,const FFamilyStory& S,double T)
{
    // The finished hall mesh includes the board inside the open doors.
    if (S.Done(TEXT("hang_records")) && !View.State.StoryScene.Village.Exteriors.Contains(TEXT("town_hall")))
    {
        const auto& Hall=FVillagePlan::Get().Lots.FindChecked(TEXT("town_hall"));
        const FRotator Turn(0,Hall.Facing,0);
        const double X=Hall.Depth*.5+24,Y=Hall.Width*.5-65;
        View.Shape(TEXT("records"),Hall.Local(X,Y,151),{10,96,76},TEXT("70452f"),Turn);
        View.Shape(TEXT("recordsheet"),Hall.Local(X+6,Y,151),{5,83,63},TEXT("f3dfb2"),Turn);
        for (int32 I=0;I<4;++I)
        {
            View.Shape(FString::Printf(TEXT("record%d"),I),Hall.Local(X+10,Y-7,172-I*14),{3,I%2?47.:59.,4},TEXT("614633"),Turn);
            View.Shape(FString::Printf(TEXT("seal%d"),I),Hall.Local(X+10,Y+33,172-I*14),{3,9,9},
                I%2?TEXT("467f7c"):TEXT("b64a3b"),Turn,TEXT("Sphere"));
        }
    }
    const bool Lit=S.Phase>=FFamilyStory::Dusk;
    const TCHAR* Strings[]={TEXT("string_a"),TEXT("string_b"),TEXT("string_c")};
    const TCHAR* Dyes[]={TEXT("f0ba52"),TEXT("c95846"),TEXT("5a9d97")};
    for (int32 I=0;I<3;++I)
    {
        const auto* Step=FStoryBook::Get().Task(Strings[I]);
        if (!Step) continue;
        const FVector P=Step->Place.Point;
        for (int32 Side:{-1,1})
            View.Shape(FString::Printf(TEXT("pole%d%d"),I,Side),P+FVector(0,Side*247,152),{12,12,304},TEXT("74492f"),
                FRotator::ZeroRotator,TEXT("Cylinder"));
        if (!S.Done(Strings[I])) continue;
        FVector Last=P+FVector(0,-247,297);
        for (int32 J=1;J<=8;++J)
        {
            const double U=J/8.;
            const FVector Next=P+FVector(FMath::Sin(T*1.1+J+I)*3,FMath::Lerp(-247.,247.,U),297-170*U*(1-U));
            View.Shape(FString::Printf(TEXT("cord%d%d"),I,J),(Last+Next)*.5,{FVector::Distance(Last,Next)+2,3,3},TEXT("4d3728"),(Next-Last).Rotation());
            if (J<8) View.Shape(FString::Printf(TEXT("lamp%d%d%d"),I,J,int(Lit)),Next-FVector(0,0,15),{21,21,26},
                Lit?TEXT("ffd98a"):Dyes[J%3],FRotator::ZeroRotator,TEXT("Sphere"));
            Last=Next;
        }
    }
}

// Mayor Hale, Wren and Hazel lead. The band keeps its own places and plays.
void Ring(ACampState& State,FScenePieces& View,double T)
{
    FCampPerformer* Dancers[]={&State.StoryScene.OpeningDays.Mayor,&State.StoryScene.Hunting.Wren,&State.StoryScene.Garden.Hazel};
    for (int32 I=0;I<3;++I)
    {
        if (!Dancers[I]->Body) continue;
        // The trays, supper bench and two lamps reach to 4.42 m from
        // the fire. Step outside the circle of seats on the clear grass.
        // The nearest boulder starts at 5.60 m on the other side.
        constexpr double Radius=514., Turn=.335;
        const double A=T*Turn+I*.46;
        auto& Guest=*Dancers[I];
        Guest.Locate(FVector(FMath::Cos(A),FMath::Sin(A),0)*Radius,float(FMath::RadiansToDegrees(A)+90));
        const auto Walk=CampWardrobe::Clip(CampWardrobe::Gait::Walk,I!=0);
        const double Stride=T*Turn*Radius/Walk.Speed+I*.18;
        Guest.Take.Apply(*Guest.Body,Walk.First/60.+FMath::Fmod(Stride,Walk.Frames/60.));
    }
    for (TActorIterator<ACamper> It(State.GetWorld());It;++It)
        for (int32 I=0;I<9;++I)
        {
            const double A=T*(.4+.05*I)+I*2.4;
            View.Shape(FString::Printf(TEXT("fly%d-%d"),It->Slot,I),It->GetActorLocation()+FVector(FMath::Cos(A)*(55+I*7),
                FMath::Sin(A*1.13)*(55+I*7),-20+13*I+FMath::Sin(T*1.4+I)*13),
                FVector(3.4+1.2*FMath::Sin(T*3+I)),TEXT("eaff9a"),FRotator::ZeroRotator,TEXT("Sphere"));
        }
    // One lit window, a long way off, on something that is walking.
    const FVector Far(-1200+FMath::Fmod(T*9.,2600.),-9300,690+FMath::Sin(T*1.1)*9);
    View.Shape(TEXT("farwindow"),Far,{40,12,57},TEXT("ffca70"));
}

void Tortoise(FScenePieces& View,const FFamilyStory& S,double T,float Yaw)
{
    if (S.Day==11 && !S.Find(TEXT("meet_ambrose"))) return;
    const auto& Film=View.State.StoryScene.Stage;
    const auto* Beast=Film.Find(TEXT("tortoise"));
    const bool Walking=Beast && Beast->Moving;
    const FVector Home=LaterDays::Tower();
    // Long slow steps. The whole tower leans into each one.
    constexpr double SizeUp=2.;
    const double Tread=Beast?Beast->Travelled/(58.*SizeUp):0.;
    const FVector P=Beast?Beast->At+FVector(0,0,Walking?FMath::Abs(FMath::Sin(Tread))*7.:0.):Home;
    const double Breath=FMath::Sin(T*.6)*3;
    // The engine pose, tower and smoke scale together. The bench,
    // the stove and the person at the door still fit a human hand.
    bool Tower=true;
    auto Part=[&](const TCHAR* Id,FVector At,FVector Size,Tint Hue,Tint Kind=TEXT("Sphere"),FRotator Turn=FRotator::ZeroRotator)
    {
        const auto Scale=Tower?SizeUp:1.;
        View.Shape(FString(TEXT("tortoise-"))+Id,P+(Tower?TowerOffset:FVector::ZeroVector)+At*Scale,Size*Scale,Hue,Turn,Kind);
    };
    bool Real=false,Moves=false;
    auto& Later=View.State.StoryScene.Later;
    if (auto* Alive=Later.Guests.Find(TEXT("tortoise")); Alive && Alive->Body)
    {
        Real=Moves=true;
        Later.Here.Add(TEXT("tortoise"));
        // The motion carries its own weight, so the feet stay on the ground.
        Alive->Locate((Beast?Beast->At:Home)+TowerOffset,180);
        // Mirrored, so the tower door opens toward the village.
        Alive->Body->SetWorldScale3D(FVector(-SizeUp,SizeUp,SizeUp));
        const double Rest=Beast?T-Beast->ActAt:99.;
        // One full stride now covers 211.2 cm over the four second walk.
        double At=8.+FMath::Fmod(FMath::Max(0.,T-Later.Asleep),6.);
        if (Beast && !Beast->Down) At=FMath::Fmod(Beast->Travelled/(26.4*SizeUp),4.);
        else if (Beast && Beast->Act==TEXT("Lie") && Rest<4.)
        {
            At=4.+Rest;
            Later.Asleep=T;
        }
        else if (Beast && Beast->Act==TEXT("Blink") && Rest<4.) At=14.+Rest;
        Alive->Take.Apply(*Alive->Body,At);
    }
    else if (CampScenery::Model(TEXT("TortoiseTower")))
    {
        Real=true;
        View.Part(TEXT("tortoise"),TEXT("TortoiseTower"),FTransform(FRotator(Walking?FMath::Sin(Tread)*1.6:0.,90.,
            Walking?FMath::Sin(Tread*2.)*1.1:0.),P+TowerOffset,FVector(1,1,1+Breath*.002)*SizeUp));
    }
    if (!Real)
    {
        Part(TEXT("shell"),{0,0,109+Breath},{448,284,206},TEXT("66704d"));
        Part(TEXT("rim"),{0,0,83+Breath},{470,302,58},TEXT("8b8054"));
        for (int32 I=0;I<4;++I)
            Part(*FString::Printf(TEXT("foot%d"),I),{I%2?142.:-142.,I<2?-104.:104.,37},{86,77,79},TEXT("87966b"));
        // Asleep, chin down, in the direction of the fire.
        Part(TEXT("neck"),{-227,13,58},{119,63,59},TEXT("87966b"));
        Part(TEXT("face"),{-291,18,46+Breath*.4},{104,78,71},TEXT("96a376"));
        for (int32 Side:{-1,1}) Part(Side<0?TEXT("lidl"):TEXT("lidr"),{-320,18.+Side*31,60+Breath*.4},{25,9,6},TEXT("5c6a48"));
        Part(TEXT("moss"),{57,34,199+Breath},{162,98,27},TEXT("789a4f"));
        Part(TEXT("tower"),{41,0,310+Breath},{137,137,240},TEXT("a79f91"),TEXT("Cylinder"),{0,0,4});
        Part(TEXT("towerband"),{41,-9,427+Breath},{155,155,15},TEXT("6e5241"),TEXT("Cylinder"),{0,0,4});
        Part(TEXT("roof"),{41,-15,499+Breath},{188,188,141},TEXT("545080"),TEXT("Cone"),{0,0,7});
        Part(TEXT("door"),{41,70,254+Breath},{49,9,87},TEXT("6b3e2a"),TEXT("Cube"));
        Part(TEXT("window"),{41,66,369+Breath},{38,8,47},TEXT("ffd486"),TEXT("Cube"));
        Part(TEXT("pipe"),{93,0,389+Breath},{18,18,113},TEXT("4f5454"),TEXT("Cylinder"));
    }
    const FVector Flue=Moves?FVector(143,-55,382):Real?FVector(160,50,405):FVector(93,0,452);
    if (S.Done(TEXT("pick_object")))
        for (int32 I=0;I<4;++I)
        {
            const double U=FMath::Frac(T*.13+I*.25);
            Part(*FString::Printf(TEXT("smoke%d"),I),Flue+FVector(U*43,FMath::Sin(T+I)*9,U*170),FVector(16+U*39),TEXT("d9d2e6"));
        }
    Tower=false;
    if (Moves && (!Beast || (Beast->Down && Beast->Act!=TEXT("Lie"))))
    {
        // A narrow boarding step below the higher doorway keeps the
        // original knock and lean within speaking distance of visitors.
        Part(TEXT("landing"),{54,56,184},{124,68,12},TEXT("895230"),TEXT("Cube"));
        Part(TEXT("lip"),{54,89,183},{133,5,16},TEXT("d29948"),TEXT("Cube"));
        for (int I=0;I<10;++I)
            Part(*FString::Printf(TEXT("stair%d"),I),{54,13.-I*18.,195.+I*19.},{93,22,9},TEXT("87502c"),TEXT("Cube"));
        for (double Sign:{-1.,1.})
        {
            Part(Sign>0?TEXT("right"):TEXT("left"),{54+44*Sign,-64,271},{7,247,14},TEXT("5b3b29"),TEXT("Cube"),{0,0,46});
            Part(Sign>0?TEXT("rpost"):TEXT("lpost"),{54+54*Sign,80,207},{9,9,89},TEXT("704226"),TEXT("Cube"));
        }
    }
    // The stove and the bench stand on the grass for visitors, once he has
    // stopped and somebody has carried them out.
    if (!Beast)
    {
        const bool Hot=S.Done(TEXT("pick_object"));
        const auto Iron=TEXT("38414b"),Trim=TEXT("bd8044"),Shadow=TEXT("24272e");
        auto Round=[&](const TCHAR* Key,FVector Offset,FVector Dimensions,Tint Colour)
        {
            Part(Key,FVector(133,205,0)+Offset,Dimensions,Colour,TEXT("Cylinder"));
        };
        for (int I=0;I<4;++I)
            Part(*FString::Printf(TEXT("stove-foot%d"),I),{133+(I%2?20.:-20.),205+(I<2?16.:-16.),10},
                {8,8,20},Shadow,TEXT("Cube"),{0,0,I<2?-12.:12.});
        Round(TEXT("tray"),{0,0,20},{67,60,8},Shadow);
        Round(TEXT("stove"),{0,0,45},{61,55,49},Iron);
        Round(TEXT("brassfoot"),{0,0,26},{63,57,4},Trim);
        Round(TEXT("brassrim"),{0,0,65},{63,57,4},Trim);
        Round(TEXT("stovetop"),{0,0,72},{69,62,9},Shadow);
        Round(TEXT("elbow"),{22,-11,79},{13,13,10},Trim);
        Round(TEXT("flue"),{22,-11,109},{10,10,55},Shadow);
        Round(TEXT("collar"),{22,-11,128},{13,13,7},Trim);
        Part(TEXT("cowl"),{155,194,142},{25,25,16},Iron,TEXT("Cone"));
        // The firebox faces the lane. A brass latch and three dark
        // rails keep the lit coals visible from either side.
        Part(TEXT("frame"),{133,231,46},{39,9,33},Trim,TEXT("Cube"));
        Part(TEXT("stovedoor"),{133,236,46},{32,4,25},Hot?TEXT("ff9c4c"):Shadow,TEXT("Cube"));
        for (int I=0;I<3;++I)
            Part(*FString::Printf(TEXT("grate%d"),I),{125.+8*I,239,46},{2.5,2,25},Iron,TEXT("Cube"));
        Part(TEXT("catch"),{112,237,46},{10,7,7},Trim,TEXT("Cube"));
        // Keep a warm copper kettle and its curved handle at hand.
        Part(TEXT("kettle"),{125,208,85},{31,26,23},TEXT("b6623b"));
        Round(TEXT("lid"),{-8,3,96},{21,21,4},Trim);
        Part(TEXT("spout"),{110,208,91},{7,7,21},Trim,TEXT("Cylinder"),{0,-90,48});
        for (int I=0;I<5;++I)
        {
            const auto A=(I+.5)*PI/5;
            Part(*FString::Printf(TEXT("bail%d"),I),{125,208+14.*FMath::Cos(A),88+21.*FMath::Sin(A)},
                {3,3,13},Shadow,TEXT("Cylinder"),{0,0,A*180./PI});
        }
        Part(TEXT("benchtop"),{-73,191,61},{151,49,8},TEXT("9b6a43"),TEXT("Cube"));
        for (int32 I=0;I<2;++I) Part(I?TEXT("benchr"):TEXT("benchl"),{I?-10.:-136.,191,28},{9,43,57},TEXT("6f4730"),TEXT("Cube"));
        const auto* Pick=S.Find(TEXT("pick_object"));
        const int32 Taken=Pick && Pick->Closed && Pick->Picks.Num()?Pick->Picks[0]:0;
        auto Object=[&](int32 Number,const TCHAR* Id,const TCHAR* Name,double X)
        {
            return Taken==Number || View.Real(FString(TEXT("object-"))+Id,Name,P+FVector(X,191,65),90.f);
        };
        if (!Object(1,TEXT("match"),TEXT("CrackedMatch"),-126))
        {
            Part(TEXT("match"),{-126,191,68},{21,3,3},TEXT("e5bd84"),TEXT("Cube"));
            Part(TEXT("matchhead"),{-115,191,68},{6,5,5},TEXT("c9432f"));
        }
        if (!Object(2,TEXT("whistle"),TEXT("LonelyWhistle"),-90)) Part(TEXT("whistle"),{-90,193,69},{22,7,7},TEXT("eee2c4"),TEXT("Cylinder"),{90,0,0});
        if (!Object(3,TEXT("seed"),TEXT("StubbornSeed"),-55)) Part(TEXT("seed"),{-55,191,69},{9,8,11},TEXT("775239"));
        if (!Object(4,TEXT("candle"),TEXT("SlowCandle"),-21)) Part(TEXT("candle"),{-21,191,74},{9,9,18},TEXT("f3e7c9"),TEXT("Cylinder"));

    }

    const auto* Scholar=Film.Find(TEXT("Ambrose"));
    // He is indoors until he leans out of the door to say hello.
    if (Beast && (!Scholar || Scholar->Hidden() || (Scholar->Vehicle && !Moves))) return;
    const FVector Feet=Scholar?Scholar->At:LaterDays::Spot(TEXT("Ambrose"),S);
    if (Scholar && (Scholar->Moving || Scholar->Steady())) Yaw=Scholar->Yaw;
    if (Living(View,TEXT("Ambrose"),Feet,Yaw,T) ||
        Statue(View,TEXT("ambrose"),TEXT("GuestAmbrose"),Feet,Yaw,T,Scholar)) return;
    FFigure Him{View,TEXT("ambrose-"),Feet,Yaw};
    Him.Stand(TEXT("d8a88a"),TEXT("635e95"),TEXT("494365"),TEXT("d9d4ca"),true,FMath::Sin(T*1.2)*.6);
    Him.Bit(TEXT("beard"),{10,0,138},{15,19,37},TEXT("e5e0d5"));
    Him.Bit(TEXT("hatbrim"),{0,0,171},{45,45,5},TEXT("494577"),TEXT("Cylinder"));
    Him.Bit(TEXT("hat"),{-3,0,191},{29,29,42},TEXT("494577"),TEXT("Cone"),{9,0,0});
    Him.Bit(TEXT("cup"),{17,31,88},{11,11,10},TEXT("77a4aa"),TEXT("Cylinder"));
}

// What stands in the way depends on which object was picked. The last step
// is the same for everybody: do it on purpose.
void OddPlace(FScenePieces& View,const FFamilyStory& S,double T)
{
    const auto* Step=FStoryBook::Get().Task(TEXT("cast_first"));
    const auto* Pick=S.Find(TEXT("pick_object"));
    if (!Step || !Pick || !Pick->Closed || !Pick->Picks.Num()) return;
    const FVector P=Step->Place.Point;
    const bool Open=S.Done(TEXT("cast_first"));
    const int32 School=FMath::Clamp(Pick->Picks[0]-1,0,3);
    for (int32 I=0;I<9;++I)
    {
        const double A=I*TWO_PI/9.;
        View.Shape(FString::Printf(TEXT("odd%d"),I),P+FVector(FMath::Cos(A)*235,FMath::Sin(A)*235,14+I%3*6),
            {51.+I%2*17,39,43.+I%3*18},TEXT("80878b"),FRotator(0,40*I,9),TEXT("Sphere"));
    }
    auto Block=[&](const FString& Id,FVector Q,FVector Size,Tint Hue,Tint Kind=TEXT("Sphere"),FRotator Turn=FRotator::ZeroRotator)
    {
        View.Shape(TEXT("knot-")+Id,P+Q,Size,Hue,Turn,Kind);
    };
    if (School==0)
    {
        if (!Open)
            for (int32 I=0;I<8;++I)
                Block(FString::Printf(TEXT("thorn%d"),I),{(I%4-1.5)*46,(I/4-.5)*43,49},{21,21,132},TEXT("493c36"),TEXT("Cone"),
                    FRotator(17*(I%3-1),I*39,19*(I%2?1:-1)));
        else Block(TEXT("embers"),{0,0,4},{187,111,7},TEXT("e77334"));
    }
    else if (School==1)
    {
        // A small lost thing in the hollow, too shy to come out by itself.
        const double Hop=Open?FMath::Abs(FMath::Sin(T*4))*19:0;
        Block(TEXT("hollow"),{0,57,49},{168,96,101},TEXT("654c3b"));
        const double X=Open?-13.:0.,Y=Open?-61.:3.;
        Block(TEXT("kit"),{X,Y,27+Hop},{49,29,31},TEXT("f0d9b0"));
        Block(TEXT("kithead"),{X-26,Y,42+Hop},{26,23,24},TEXT("f0d9b0"));
        for (int32 Side:{-1,1}) Block(Side<0?TEXT("earl"):TEXT("earr"),{X-25,Y+Side*7,57+Hop},{8,7,17},TEXT("dc9d64"),TEXT("Cone"));
    }
    else if (School==2)
    {
        Block(TEXT("stem"),{0,0,Open?74.:21.},{15,15,Open?148.:42.},Open?TEXT("598743"):TEXT("796852"),TEXT("Cylinder"),{0,0,Open?0.f:39.f});
        for (int32 I=0;I<8 && Open;++I)
        {
            const double A=I*TWO_PI/8;
            Block(FString::Printf(TEXT("petal%d"),I),{FMath::Cos(A)*30,FMath::Sin(A)*30,151},{42,25,12},I%2?TEXT("f2d5e1"):TEXT("dc8eae"),
                TEXT("Sphere"),FRotator(-23,45*I,0));
        }
        if (Open) Block(TEXT("heart"),{0,0,154},{29,29,18},TEXT("f3c451"));
    }
    else
        for (int32 I=0;I<2;++I)
        {
            // The same door in two places. Only one is there at a time.
            const bool Here=Open?I==1:(int32(T*1.3)%2)==I;
            if (!Here) continue;
            const FString Id=FString::FromInt(I);
            Block(Id+TEXT("door"),{I?73.:-73.,0,78},{67,10,155},TEXT("756197"),TEXT("Cube"));
            Block(Id+TEXT("crack"),{I?73.:-73.,-7,78},{Open?51.:7.,4,141},TEXT("ffe3a0"),TEXT("Cube"));
        }
}

struct FFriend { Tint Trade, Coat, Belly, Nose; double Size; };
constexpr FFriend Friends[]={
    {TEXT("farming"),TEXT("f1ede2"),TEXT("ffffff"),TEXT("ec9443"),1.},
    {TEXT("building"),TEXT("7d5135"),TEXT("aa7950"),TEXT("33251f"),.96},
    {TEXT("hunting"),TEXT("8a6042"),TEXT("ead9b4"),TEXT("e5b042"),.8},
    {TEXT("mining"),TEXT("cdb48e"),TEXT("f3e5c7"),TEXT("6a4538"),.82},
    {TEXT("smithing"),TEXT("3d3432"),TEXT("f58b3d"),TEXT("ffc34d"),.85},
    {TEXT("cooking"),TEXT("d58a45"),TEXT("f7dfb7"),TEXT("e49b9a"),.9},
    {TEXT("tailoring"),TEXT("f5f0e1"),TEXT("fffaf0"),TEXT("4d4140"),1.1},
};

void Follow(FScenePieces& View,const ACamper& Owner,FLaterScene::FPet& Pet,float Dt,double T)
{
    const FFriend* Kind=nullptr;
    for (const auto& Row:Friends) if (Owner.Skills.Specialty==Row.Trade) Kind=&Row;
    if (!Kind) return;
    const double Floor=Owner.GetActorLocation().Z-88;
    FVector Goal=Owner.GetActorLocation()-Owner.GetActorForwardVector()*91.+Owner.GetActorRightVector()*77.;
    Goal.Z=Floor;
    const double Gap=FVector::Dist2D(Goal,Pet.At);
    if (Pet.At.IsZero() || Gap>900) Pet.At=Goal;
    const bool Going=Gap>38;
    if (Going)
    {
        Pet.Yaw=float(FMath::RInterpTo(FRotator(0,Pet.Yaw,0),FRotator(0,Toward(Pet.At,Goal),0),Dt,8).Yaw);
        Pet.At=FMath::VInterpTo(Pet.At,Goal,Dt,2.6f);
    }
    Pet.At.Z=Floor;
    const bool Hawk=!FCString::Strcmp(Kind->Trade,TEXT("hunting")),Goose=!FCString::Strcmp(Kind->Trade,TEXT("farming"));
    const double Hop=(Going?FMath::Abs(FMath::Sin(T*9))*5:0)+(Hawk?127+FMath::Sin(T*2)*9:0),K=Kind->Size;
    FFigure Body{View,FString::Printf(TEXT("pet%d-%s-"),Owner.Slot,Kind->Trade),Pet.At+FVector(0,0,Hop),Pet.Yaw};
    Body.Bit(TEXT("trunk"),{0,0,28*K},{54*K,30*K,31*K},Kind->Coat);
    Body.Bit(TEXT("belly"),{5*K,0,22*K},{39*K,25*K,22*K},Kind->Belly);
    const double Neck=Goose?62*K:43*K;
    if (Goose) Body.Bit(TEXT("neck"),{23*K,0,46*K},{10*K,10*K,39*K},Kind->Coat,TEXT("Cylinder"),{-9,0,0});
    Body.Bit(TEXT("face"),{30*K,0,Neck},{24*K,22*K,21*K},Kind->Coat);
    Body.Bit(TEXT("nose"),{43*K,0,Neck-2},{Goose || Hawk?15*K:7*K,8*K,6*K},Kind->Nose);
    for (int32 Side:{-1,1})
    {
        Body.Bit(Side<0?TEXT("eyel"):TEXT("eyer"),{37*K,Side*8*K,Neck+4*K},FVector(3.6*K),TEXT("1f1818"));
        const double Stride=Going?FMath::Sin(T*9)*Side*7:0;
        if (Hawk) Body.Bit(Side<0?TEXT("wingl"):TEXT("wingr"),{0,Side*35*K,31*K},{31*K,55*K,6*K},Kind->Coat,TEXT("Sphere"),
            {0,0,Side*float(FMath::Sin(T*7))*21.f});
        else
        {
            Body.Bit(Side<0?TEXT("legl"):TEXT("legr"),{12*K+Stride,Side*9*K,8*K},{7*K,7*K,17*K},Kind->Nose,TEXT("Cylinder"));
            if (!Goose) Body.Bit(Side<0?TEXT("backl"):TEXT("backr"),{-14*K-Stride,Side*9*K,8*K},{7*K,7*K,17*K},Kind->Nose,TEXT("Cylinder"));
            if (!Goose) Body.Bit(Side<0?TEXT("earl"):TEXT("earr"),{25*K,Side*8*K,Neck+12*K},{6*K,7*K,11*K},Kind->Coat);
        }
    }
    const bool Beaver=!FCString::Strcmp(Kind->Trade,TEXT("building"));
    Body.Bit(TEXT("tail"),{-37*K,0,(Beaver?17:33)*K},Beaver?FVector(35,23,5)*K:FVector(33,8,8)*K,Beaver?TEXT("503428"):Kind->Coat,
        TEXT("Sphere"),{Beaver?0.f:-21.f+6.f*float(FMath::Sin(T*3)),0,0});
}

void Sign(FScenePieces& View,const ACamper& Player,double T)
{
    // What the fire notices about each school after dark.
    const int32 School=Spells::Index(Player.Skills.School);
    if (School<0) return;
    const TCHAR* Dyes[]={TEXT("ff9246"),TEXT("9cd8ed"),TEXT("f1a6bf"),TEXT("bdafe8")};
    for (int32 I=0;I<6;++I)
    {
        const double A=T*.7+I*TWO_PI/6,U=FMath::Frac(T*.21+I*.17);
        const FVector Around(FMath::Cos(A)*61,FMath::Sin(A)*61,School==1?-86.:-76.+U*142.);
        const double Fade=School==1?1:FMath::Sin(U*PI);
        const FVector Size=School==0?FVector(4):School==1?FVector(15,11,2):School==2?FVector(10,7,2):FVector(27,2,2);
        View.Shape(FString::Printf(TEXT("sign%d-%d"),Player.Slot,I),Player.GetActorLocation()+Around,Size*FMath::Max(.05,Fade),Dyes[School],
            FRotator(School==2?float(T*60+I*40):0.f,FMath::RadiansToDegrees(A)+90,0),TEXT("Sphere"));
    }
}

void Flash(FScenePieces& View,const FCastMark& Mark,int32 Number,double Age)
{
    const FString Id=FString::Printf(TEXT("cast%d-"),Number);
    const FVector Way=(Mark.To-Mark.From).GetSafeNormal2D();
    const FVector Side(-Way.Y,Way.X,0);
    const double Reach=FVector::Dist2D(Mark.From,Mark.To),U=FMath::Clamp(Age/.75,0.,1.),Fade=FMath::Max(.04,1-U);
    if (Mark.School==0)
        for (int32 I=0;I<14;++I)
        {
            const double Lane=(I%5-2)*.22,Far=FMath::Min(1.,U*1.8)*Reach*(.35+.05*I);
            View.Shape(Id+FString::FromInt(I),Mark.From+Way*Far+Side*Far*Lane+FVector(0,0,-20+I%3*17+U*31),
                FVector(47,47,61)*Fade,I%3?TEXT("ff7e2e"):TEXT("ffd56b"),FRotator(0,I*31,0),TEXT("Sphere"));
        }
    else if (Mark.School==1)
    {
        // Out, a bite, and home again.
        const double There=FMath::Sin(U*PI);
        const FVector P=FMath::Lerp(Mark.From+Way*51,Mark.To,There)+FVector(0,0,-49+FMath::Abs(FMath::Sin(Age*15))*15);
        const FRotator Turn=(U<.5?Way:-Way).Rotation();
        View.Shape(Id+TEXT("fox"),P,{71,27,29},TEXT("a8dcec"),Turn,TEXT("Sphere"));
        View.Shape(Id+TEXT("head"),P+Turn.RotateVector({41,0,15}),{30,24,23},TEXT("d6f1f7"),Turn,TEXT("Sphere"));
        View.Shape(Id+TEXT("tail"),P+Turn.RotateVector({-51,0,10}),{59,16,17},TEXT("d6f1f7"),Turn,TEXT("Sphere"));
    }
    else if (Mark.School==2)
        for (int32 I=0;I<16;++I)
        {
            const double A=I*TWO_PI/16,R=(120+I%4*103)*FMath::Min(1.,U*2.4);
            View.Shape(Id+FString::FromInt(I),Mark.From+FVector(FMath::Cos(A)*R,FMath::Sin(A)*R,-88+51*FMath::Sin(U*PI)),
                {19,19,103*FMath::Max(.05,FMath::Sin(U*PI))},I%4?TEXT("5d7e41"):TEXT("e69ab8"),FRotator(17,FMath::RadiansToDegrees(A),0),TEXT("Cone"));
        }
    else
        for (int32 I=0;I<10;++I)
        {
            const FVector P=I<5?Mark.From:Mark.To;
            const double A=I*TWO_PI/5;
            View.Shape(Id+FString::FromInt(I),P+FVector(FMath::Cos(A),FMath::Sin(A),0)*(29+U*71)+FVector(0,0,-31+I%3*31),
                FVector(39)*Fade,I%2?TEXT("b7a6e6"):TEXT("f3e1ad"),FRotator::ZeroRotator,TEXT("Sphere"));
        }
}
}

bool UTowerLens::ModifyCamera(float DeltaTime,FMinimalViewInfo& View)
{
    const auto* Viewer=CameraOwner?Cast<ACamper>(CameraOwner->GetViewTarget()):nullptr;
    if (!Viewer || Viewer->bInWood || !Viewer->IsLocallyControlled()) return false;
    const auto* State=Viewer->GetWorld()->GetGameState<ACampState>();
    if (!State || State->Story.Day!=11) return false;
    const auto& Film=State->StoryScene.Stage;
    const auto* Guest=Film.Find(TEXT("tortoise"));
    if (!Guest) return false;
    const auto Page=Viewer->LessonWindow(State->Story);
    if (!Page.Scene || !Page.Speech || Viewer->SceneBeat!=Page.Index) return false;

    // Stay wide enough for the cottage, then come down with the
    // animal. Cut back to the usual camera for every spoken line.
    const auto& Line=*Page.Speech;
    if (!Line.Speaker.IsEmpty()) return false;
    const double Mix=FMath::SmoothStep(0.,Line.Length(),Film.Age());
    const auto Base=Guest->At+TowerOffset;
    if (Line.Moves.Contains(TEXT("tortoise")))
    {
        View.Location=Base+FVector(-870.+295.*Mix,1370.-108.*Mix,326.+86.*Mix);
        View.Rotation=(Base+FVector(-48.,0,398.)-View.Location).Rotation();
        View.FOV=69.f;
    }
    else if (Line.Acts.FindRef(TEXT("tortoise"))==TEXT("Lie"))
    {
        View.Location=Base+FVector(-924.+92.*Mix,1248.-138.*Mix,454.-108.*Mix);
        View.Rotation=(Base+FVector(-99.,0,390.-99.*Mix)-View.Location).Rotation();
        View.FOV=72.f;
    }
    return false;
}

void FLaterScene::Arrive(ACampState& State)
{
    if (Tried) return;
    Tried=true;
    for (const auto& Row:{TPair<const TCHAR*,const TCHAR*>(TEXT("Ezgi"),TEXT("VillageEzgi")),
        TPair<const TCHAR*,const TCHAR*>(TEXT("The Balloonist"),TEXT("VillageBalloonist")),
        TPair<const TCHAR*,const TCHAR*>(TEXT("Ambrose"),TEXT("VillageAmbrose")),
        TPair<const TCHAR*,const TCHAR*>(TEXT("tortoise"),TEXT("VillageTortoise"))})
    {
        FCampPerformer Guest;
        if (Guest.Make(State,Row.Value,FVector::ZeroVector,90))
        {
            if (Row.Key==FString(TEXT("Ezgi"))) Guest.Body->SetWorldScale3D(FVector(LaterDays::EzgiScale));
            Guests.Add(Row.Key,Guest);
        }
    }
    if (Ox.Make(State,TEXT("Ox"),FVector::ZeroVector,0)) OxWalk.Read(TEXT("OxWalk"));
    StepDown.Read(TEXT("SceneStepDownEzgi"));
}

void FLaterScene::Leave()
{
    auto Seen=[this](const FString& Name,FCampPerformer& Guest)
    {
        if (Guest.Body && Guest.Body->IsVisible()!=Here.Contains(Name)) Guest.Body->SetVisibility(Here.Contains(Name));
    };
    for (auto& Row:Guests) Seen(Row.Key,Row.Value);
    Seen(TEXT("ox"),Ox);
}

void FLaterScene::Show(ACampState& State,float Dt)
{
    if (!CampScenery::Visible(State)) return;
    Arrive(State);
    Here.Reset();
    const auto& S=State.Story;
    const double T=State.StageTime();
    FScenePieces View{State,Models};
    Casts.RemoveAll([T](const FCastMark& Mark){ return T-Mark.Start>.75 || T<Mark.Start-1; });
    for (int32 I=0;I<Casts.Num();++I) Flash(View,Casts[I],I,FMath::Max(0.,T-Casts[I].Start));
    const bool Night=S.Phase==FFamilyStory::Night || S.Phase==FFamilyStory::Sleep;
    const ACamper* Viewer=nullptr;
    for (TActorIterator<ACamper> It(State.GetWorld());It;++It)
    {
        if (!It->Skills.Specialty.IsEmpty()) Follow(View,**It,Pets.FindOrAdd(It->Slot),Dt,T);
        if (Night && S.Day>=11) Sign(View,**It,T);
        if (It->IsLocallyControlled()) Viewer=*It;
    }
    if (State.bWoodView)
    {
        if (S.Day==8 || S.Done(TEXT("claws_a"))) Claws(View,S);
        if (S.Day>=11) OddPlace(View,S,T);
        Leave();
        return;
    }
    auto Look=[&](const TCHAR* Name)
    {
        if (Facing==Name && T-FacedAt<.4) return Turned;
        const FVector At=LaterDays::Spot(Name,S);
        return Viewer && FVector::Dist2D(Viewer->GetActorLocation(),At)<620.?Toward(At,Viewer->GetActorLocation()):90.f;
    };
    if (S.Day==11 && Viewer)
    {
        auto* Local=Cast<APlayerController>(Viewer->GetController());
        if (auto* Camera=Local?Local->PlayerCameraManager.Get():nullptr)
        {
            auto* Lens=Camera->FindCameraModifierByClass(UTowerLens::StaticClass());
            const bool Filming=State.StoryScene.Stage.Find(TEXT("tortoise"))!=nullptr;
            if (Filming && !Lens) Camera->AddNewCameraModifier(UTowerLens::StaticClass());
            if (!Filming && Lens) Camera->RemoveCameraModifier(Lens);
        }
    }
    Ezgi(View,S,T,Look(TEXT("Ezgi")));
    if (S.Day>=8) Forge(View,S,T);
    if (S.Day>=9) Pavilion(View,S,T,*this);
    // The Balloonist leaves in the morning.
    if (S.Day==10) Balloon(View,S,T,Look(TEXT("The Balloonist")));
    if (S.Day>=10) Festival(View,S,T);
    if (S.Day==10 && Night) Ring(State,View,T);
    if (S.Day>=11) Tortoise(View,S,T,Look(TEXT("Ambrose")));
    Leave();

    const bool Lit=S.Day>=10 && S.Phase>=FFamilyStory::Dusk && S.Done(TEXT("string_c"));
    if (Lit && !Lamps.Num())
        for (const TCHAR* Key:{TEXT("string_a"),TEXT("string_b"),TEXT("string_c")})
        {
            auto* Light=NewObject<UPointLightComponent>(&State);
            Light->SetWorldLocation(FStoryBook::Get().Task(Key)->Place.Point+FVector(0,0,231));
            Light->SetCastShadows(false);
            Light->SetAttenuationRadius(560);
            Light->SetLightColor(FLinearColor(1.f,.69f,.36f));
            Light->SetIntensity(720);
            Light->RegisterComponent();
            Lamps.Add(Light);
        }
    else if (!Lit && Lamps.Num())
    {
        for (const auto& Light:Lamps) if (Light.IsValid()) Light->DestroyComponent();
        Lamps.Reset();
    }
}
