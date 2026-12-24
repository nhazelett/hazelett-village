#include "Camp.h"
#include "Workshop.h"
#include "LaterDays.h"
#include "CampScenery.h"
#include "Components/AudioComponent.h"
#include "Components/PointLightComponent.h"
#include "Components/PoseableMeshComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/StaticMesh.h"
#include "Materials/MaterialInstanceDynamic.h"

void FForgeScene::Show(ACampState& State)
{
    using namespace CampScenery;
    const auto& Story=State.Story;
    const auto& Rules=FForgeRules::Get();
    const auto& Forge=Story.Forge;
    const auto& Lot=*Story.Sites.Find(TEXT("forge"));
    const auto& Plot=Lot.Plot();
    const auto& Mail=FVillagePlan::Get().Lots.FindChecked(TEXT("cottage"));
    const auto T=State.StageTime();
    const bool Night=Story.Phase==FFamilyStory::Night || Story.Phase==FFamilyStory::Sleep;
    auto Mobile=[](UStaticMeshComponent* M)
    {
        M->SetMobility(EComponentMobility::Movable);
        return M;
    };
    if (!Ready)
    {
        Ready=true;
        auto Block=[&](double X,double Y,double Z,FVector Size,const TCHAR* Hue)
        {
            return Shape(State,TEXT("Cube"),Plot.Local(X,Y,Z),Size*.01,Hue,FRotator(0,Plot.Facing,0));
        };
        const TCHAR* Slate=TEXT("363949");
        const TCHAR* Copper=TEXT("cf6437");
        const TCHAR* Oak=TEXT("784630");
        // Only the temporary forge needs a block chimney.
        for (auto* Section:{Block(-106,-79,214,{83,74,416},Slate),
                            Block(-106,-79,416,{99,91,20},Copper),
                            Block(-106,-79,435,{79,75,22},Slate)})
            Chimney.Add(Section);
        // Coal bed with the bellows on one side and anvil on the other.
        Block(244,164,36,{63,92,72},Slate);
        for (int S:{-1,1}) Block(244,164+44*S,81,{64,10,19},Copper);
        Coal=Block(244,164,78,{54,80,15},TEXT("c94e1d"));
        for (int32 I=0;I<13;++I)
        {
            const double X=228+(I%3)*16.+FMath::Sin(11.*I)*6.;
            const double Y=137+(I%5)*13.;
            Shape(State,TEXT("Sphere"),Plot.Local(X,Y,84),{.17,.14,.12},
                I%3?TEXT("522825"):TEXT("2f2430"),FRotator(16*I,23*I,0));
        }
        Block(265,78,47,{53,58,10},Oak);
        for (int32 I=0;I<7;++I)
            Pleats.Add(Mobile(Block(267,75,59,{50,57,2},I%2?TEXT("572c26"):TEXT("9b472d"))));
        Arm=Mobile(Block(267,75,72,{55,69,9},Oak));
        auto Rod=[&](FVector Size,const TCHAR* Hue)
        {
            return Mobile(Shape(State,TEXT("Cylinder"),Plot.Centre,Size*.01,Hue));
        };
        Grip=Rod({5.4,5.4,136},TEXT("65321e"));
        for (int32 I=0;I<6;++I)
            Ferrules.Add(Rod({6.3,6.3,I<2?4.:2.1},TEXT("d69048")));
        for (int32 I=0;I<2;++I)
            Ferrules.Add(Mobile(Block(267,75,80,{7,6,9},Slate)));
        if (Model(TEXT("Ashgrove")))
            Piece(State,TEXT("Ashgrove"),FTransform(FRotator(0,Plot.Facing,0),Plot.Local(278,-93,0)));
        else
        {
            Block(278,-93,25,{45,46,50},Oak);
            Block(278,-93,56,{36,49,12},Slate);
            Block(278,-93,69,{30,32,19},Slate);
            Block(278,-93,81,{36,71,13},TEXT("546171"));
            Block(278,-132,82,{23,19,9},TEXT("75808a"));
        }
        Heat=NewObject<UPointLightComponent>(&State);
        Heat->SetMobility(EComponentMobility::Movable);
        Heat->SetWorldLocation(Plot.Local(287,154,122));
        Heat->SetAttenuationRadius(477);
        Heat->SetCastShadows(false);
        Heat->RegisterComponent();
        if (auto* Vapor=Shader(TEXT("M_HearthWisp")))
            for (int32 I=0;I<11;++I)
            {
                auto* Wisp=Mobile(Shape(State,TEXT("Sphere"),Plot.Centre,FVector(.4),TEXT("b39d8d"),FRotator::ZeroRotator,false));
                Wisp->SetCastShadow(false);
                Wisp->CreateDynamicMaterialInstance(0,Vapor);
                Smoke.Add(Wisp);
            }
        for (int32 I=0;I<6;++I)
        {
            Sparks.Add(Mobile(Shape(State,TEXT("Sphere"),Plot.Centre,FVector(.014),TEXT("ff9c45"),FRotator::ZeroRotator,false)));
            if (auto* Ember=Shader(TEXT("M_Ember"))) Sparks.Last()->SetMaterial(0,Ember);
        }
        Stone=Mobile(Block(0,0,0,{57,61,40},TEXT("777986")));
        PaintedOre=Model(TEXT("IronVein"))!=nullptr;
        if (!Soot.Make(State,TEXT("SootTabby"),Story.Soot(),Plot.Facing))
        {
            Cat=Mobile(Piece(State,TEXT("Soot"),FTransform::Identity,TEXT("Sphere"),TEXT("cf6e32")));
            Head=Mobile(Piece(State,TEXT("SootHead"),FTransform::Identity,TEXT("Sphere"),TEXT("ef9f4a")));
            Tail=Mobile(Piece(State,TEXT("SootTail"),FTransform::Identity,TEXT("Sphere"),TEXT("cf6e32")));
        }
        if (Model(TEXT("TobinPack"))) Pack=Mobile(Piece(State,TEXT("TobinPack"),FTransform::Identity));
        Tobin.Make(State,TEXT("VillageTobin"),Rules.Stage,Rules.Facing,TEXT("VillageBass"));
        if (Tobin.Body)
        {
            Tobin.Body->SetWorldScale3D(FVector(.83));
            Bellows.Read(TEXT("HelpBellows"));
            if (Trio.Read(TEXT("VillageTrio")))
                Bass=Mobile(Piece(State,TEXT("VillageUpright"),FTransform::Identity));
        }
        const auto R=FRotator(0,Mail.Facing,0);
        Shape(State,TEXT("Cube"),Mail.Local(Mail.Depth*.5+112,77,50),{.1,.1,1},Oak,R);
        Shape(State,TEXT("Cube"),Mail.Local(Mail.Depth*.5+112,77,111),{.46,.37,.32},TEXT("276166"),R);
        Shape(State,TEXT("Cube"),Mail.Local(Mail.Depth*.5+135,77,116),{.052,.29,.058},TEXT("e8b557"),R);
    }
    if (Pack)
    {
        // Everything he walked in with, set down beside him while they talk.
        Pack->SetWorldTransform(FTransform(FRotator(0,-62,0),FVector(-6912,-1048,0),FVector(.83)));
        Pack->SetVisibility(Story.Day==3 && State.StoryScene.Stage.Find(TEXT("Tobin")) && State.StoryScene.Stage.Find(TEXT("Mayor Hale")));
    }
    const bool Built=State.StoryScene.Village.Exteriors.Contains(TEXT("forge"));
    for (auto* Section:Chimney)
        if (Section->bHiddenInGame!=Built) Section->SetHiddenInGame(Built);
    const auto StoneAt=Story.Soot();
    Stone->SetWorldLocation(StoneAt+FVector(0,0,20));
    const auto Purr=Forge.Purr>=0?FMath::Clamp(1.-(T-Forge.Purr)/2.,0.,1.):0.;
    const auto Pose=FTransform(FRotator(0,Plot.Facing-90,0),StoneAt+FVector(0,0,40));
    if (Soot.Body)
    {
        Soot.Body->SetWorldTransform(Pose);
        // Both takes keep the seated cat on the next stone.
        Soot.Take.Apply(*Soot.Body,Purr>0.?4.+2.*(1.-Purr):FMath::Fmod(T,4.));
    }
    else
    {
        Cat->SetWorldTransform(Pose);
        Head->SetWorldTransform(FTransform(FRotator(0,17*FMath::Sin(T*.93),-23*Purr+4*FMath::Cos(T*1.7)),{0,7,31.2})*Pose);
        Tail->SetWorldTransform(FTransform(FRotator(0,(9+22*Purr)*FMath::Sin(3*T),0),{0,-12,6.86})*Pose);
    }
    if (!PaintedOre)
    {
        for (const auto& Id:Rules.Outcrop)
        {
            const int32 I=State.Field.Find(Id);
            if (I<0) continue;
            const auto& Site=State.Field.Sites[I];
            auto& Parts=Veins.FindOrAdd(Id);
            if (Parts.IsEmpty())
            {
                const double K=Site.DisplayScale();
                for (int32 J=-1;J<=1;++J)
                {
                    const auto R=FRotator(17+10*J,35*I+29*J,-10+23*J);
                    Parts.Add(Shape(State,TEXT("Cube"),Site.Point+FVector(J*27,20*J,74)*K,
                        FVector(.16,.24,.87-.13*FMath::Abs(J))*K,J?TEXT("c26436"):TEXT("fbb368"),R));
                }
            }
            for (auto* Part:Parts) Part->SetVisibility(Site.Damage>=0);
        }
    }
    const auto* Pump=Story.Find(TEXT("bellows"));
    const double Hot=Pump?double(Pump->Score(1))/Pump->Need:0.;
    const bool Pumping=Pump && !Pump->Closed && Story.Hands && Story.Current()==Pump;
    const double Push=Pumping?Workshop::Stroke(T):0.;
    const FTransform Lever(FRotator(0,Plot.Facing,8-15*Push),Plot.Local(267,75,76-15*Push));
    // Trigger once on the downstroke. A stopped or lifted handle is quiet.
    const double Valve=Plot.Local(267,75,73).Z;
    if (Pumping && Arm->GetComponentLocation().Z>Valve && Lever.GetLocation().Z<=Valve)
        CampScenery::Play(State,TEXT("BladeWind"),Lever.GetLocation(),.41f,.52f);
    Arm->SetWorldLocationAndRotation(Lever.GetLocation(),Lever.GetRotation());
    // Both fitted poses and the smith's smaller rig put their four
    // hands on the same line, from -99 to +15 along this lever.
    const auto Along=Lever.GetRotation()*FRotator(0,0,90).Quaternion();
    Grip->SetWorldLocationAndRotation(Lever.TransformPosition({19,-43,11}),Along);
    const double Bands[]={-109.,23.,-92.,-68.,-8.,8.};
    for (int32 I=0;I<6;++I)
        Ferrules[I]->SetWorldLocationAndRotation(Lever.TransformPosition({19,Bands[I],11}),Along);
    for (int32 I=0;I<2;++I)
        Ferrules[6+I]->SetWorldLocationAndRotation(Lever.TransformPosition({19,I?21.:-28.,8}),Lever.GetRotation());
    for (int32 I=0;I<Pleats.Num();++I)
    {
        const double Fold=(I+.5)/Pleats.Num();
        const double Height=Lever.GetLocation().Z-55.;
        auto* Rib=Pleats[I];
        Rib->SetWorldLocationAndRotation(Plot.Local(267,75,51+Height*Fold),
            FRotator(0,Plot.Facing,Lever.Rotator().Roll*Fold));
        const double Extra=I%2?0.:.054+.062*Push;
        Rib->SetWorldScale3D({.46+Extra,.52+Extra,(Height/Pleats.Num()+.53)*.01});
    }
    const double Breath=Hot+.29*Push;
    const auto Glow=FLinearColor(1.+.78*Push,.065+.44*Breath,.012+.14*Breath);
    Heat->SetLightColor(Glow);
    Heat->SetIntensity((210.+Breath*1130.)*(1.+.07*FMath::Sin(T*14.)));
    if (auto* Mat=Cast<UMaterialInstanceDynamic>(Coal->GetMaterial(0))) Mat->SetVectorParameterValue(TEXT("Color"),Glow);
    for (int32 I=0;I<Smoke.Num();++I)
    {
        const auto U=FMath::Frac(T*.21+I/double(Smoke.Num()));
        const auto Drift=U*FMath::Sin(T*1.7-6.*U);
        Smoke[I]->SetWorldLocation(Plot.Local(-106+U*U*145+22*Drift,-79+25*Drift,444+U*208));
        Smoke[I]->SetWorldScale3D(FVector(.47+1.09*U,.46+U,.71+.74*U));
        if (auto* Mat=Cast<UMaterialInstanceDynamic>(Smoke[I]->GetMaterial(0)))
        {
            Mat->SetScalarParameterValue(TEXT("Density"),Hot*.27*FMath::SmoothStep(0.,.07,U)*(1.-U));
            Mat->SetVectorParameterValue(TEXT("Tint"),Night?FLinearColor(.11f,.11f,.13f):FLinearColor(.41f,.35f,.30f));
        }
    }
    for (int32 I=0;I<Sparks.Num();++I)
    {
        const auto V=FMath::Frac(T*1.1+I*.17);
        Sparks[I]->SetWorldLocation(Plot.Local(244+15*FMath::Cos(I+V*4),164+24*FMath::Sin(I+V*6),87+(60+64*Breath)*V));
        const double Size=.004+.013*FMath::Sin(PI*V);
        Sparks[I]->SetWorldScale3D(FVector(Size,Size,Size*2.1));
    }
    if (!Tobin.Body) return;
    auto Feet=Rules.Stage;
    float Yaw=Rules.Facing;
    double Song=0.;
    const bool Band=State.Concert.BassTime(State,Song,Feet,Yaw);
    if (Bass) Bass->SetVisibility(Band);
    if (Band && Bass)
    {
        Tobin.Locate(Feet,Yaw);
        Trio.Apply(*Tobin.Body,Song);
        Bass->SetWorldTransform(Trio.At(Trio.Find(TEXT("Instrument")),Song)*Tobin.Body->GetComponentTransform());
        Playing=true;
    }
    else
    {
        Playing=false;
        if (Night && Bass)
        {
            Tobin.Locate(Rules.Stage,Rules.Facing);
            Tobin.Take.Apply(*Tobin.Body,FMath::Fmod(T,132./60));
            FCampTake::Stow(*Tobin.Body);
            return;
        }
        const auto* Step=Story.Current();
        if (Step && Step->Key==TEXT("sharpen") && Story.Hands && Bellows.Length()>0.)
        {
            Tobin.Locate(LaterDays::Grindstone()+FVector(-17,80,0),-90);
            Bellows.Apply(*Tobin.Body,(.79-.21*FMath::Sin(4.68*T))*Bellows.Length());
            Workshop::Crank(*Tobin.Body,T);
            return;
        }
        const auto P=Plot.Local(Rules.Smith.X,Rules.Smith.Y,Rules.Smith.Z);
        if (Pump && !Pump->Closed && (Pumping || Story.Working(Pump,1)) && Bellows.Length()>0.)
        {
            Tobin.Locate(Plot.Local(286+48.4*.83,75,0),Plot.Facing+180);
            Bellows.Apply(*Tobin.Body,Push*Bellows.Length());
            return;
        }
        const float Facing=Plot.Facing+(Lot.Quarters<4?FRotator::NormalizeAxis((StoneAt-P).Rotation().Yaw-Plot.Facing)*.38:0);
        State.StoryScene.Stage.Attend(State,TEXT("Tobin"),Tobin,Facing);
    }
}
