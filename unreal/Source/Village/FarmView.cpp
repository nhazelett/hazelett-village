#include "Camp.h"
#include "ScenePieces.h"
#include "ValleyPaths.h"
#include "Camera/CameraTypes.h"
#include "Components/StaticMeshComponent.h"
#include "Components/PoseableMeshComponent.h"
#include "EngineUtils.h"
#include "Engine/StaticMesh.h"
#include "Engine/World.h"
#include "GameFramework/PlayerController.h"

namespace
{
struct FFieldView : FScenePieces
{
    void Vegetable(const FString& Id,int32 Crop,int32 Grade,FVector P,double Yaw,double Scale=1.)
    {
        const auto& Rules=FFarmRules::Get();
        const auto& C=Rules.Crops[Crop-1];
        auto Turn=FRotator(0,Yaw,0);
        Part(Id,C.Name,FTransform(Turn,P,FVector(Scale*Rules.Scale(Grade))),
            Grade==Garden::Prize?TEXT("ffbc34"):Grade==Garden::Fine?TEXT("94ce59"):TEXT("589347"));
    }
    void Plot(const FGardenBed& B,bool Close)
    {
        const FString Id=FString::Printf(TEXT("plot%d"),B.Id);
        const FRotator Turn(0,B.Facing,0);
        const double W=B.Extent(),D=2*W;
        auto Place=[&](double X,double Y,double Z){return B.At+Turn.RotateVector({X,Y,Z});};
        Shape(Id,Place(0,0,10),{D-4,D-4,18},B.Watered?TEXT("43291e"):TEXT("835336"),Turn);
        for (int J:{-1,1})
        {
            const auto N=Id+FString::FromInt(J);
            Shape(N+TEXT("a"),Place(J*(W-3),0,12),{6,D,24},TEXT("945933"),Turn);
            Shape(N+TEXT("b"),Place(0,J*(W-3),12),{D-12,6,24},TEXT("b97948"),Turn);
            for (int K:{-1,1})
                Shape(N+FString::FromInt(K),Place(J*(W-5),K*(W-5),13),{10,10,26},TEXT("825031"),Turn);
        }
        if (!B.Grown() && !Close) return;
        for (int32 J=0;J<B.Plants;++J)
        {
            const float Unit=FFarmRules::Get().Square;
            const auto At=B.Mystery?Place(0,0,16):Place((.5+J/B.Side)*Unit-W,(.5+J%B.Side)*Unit-W,16);
            const auto Key=Id+TEXT("veg")+FString::FromInt(J);
            if (B.Grown() && B.Grades.IsValidIndex(J))
            {
                Vegetable(Key,B.Crop,B.Grades[J],At,42*J+B.Facing,B.Mystery?1.58:1.04);
                continue;
            }
            // A row of fresh mounds, then paired seed leaves. The yield
            // remains hidden until the host sends the ripe crop and grades.
            Shape(Key+TEXT("soil"),At+FVector(0,0,2),{33,27,11},
                B.Watered?TEXT("583923"):TEXT("a86d44"),Turn,TEXT("Sphere"));
            if (!B.Watered) continue;
            const double Size=B.Mystery?1.38:.91+.12*(J%3);
            const auto Stem=At+FVector(0,0,6);
            for (int K=0;K<3;++K)
            {
                const auto Dir=FRotator(0,42*J+B.Facing+120*K,0);
                const auto Tip=Stem+Dir.RotateVector(FVector(6,0,5+2*K)*Size);
                Shape(Key+TEXT("leaf")+FString::FromInt(K),Tip,FVector(21,10,4)*Size,
                    K==0?TEXT("58933c"):K==1?TEXT("9db93a"):TEXT("79ad46"),
                    (Tip-Stem).Rotation(),TEXT("Sphere"));
            }
        }
    }
    void Basket(const FString& Id,const FTransform& Pose)
    {
        Part(Id,TEXT("Bushel"),Pose);
        const int32 Crops[]={1,3,4,3};
        for (int I=0;I<4;++I)
            Vegetable(Id+FString::FromInt(I),Crops[I],0,Pose.TransformPosition({(I%2-.5)*14,(I/2-.5)*14,8.}),I*67,.67);
    }
    // The first market stand in the village. It faces the road.
    void Display(FVector P)
    {
        for (int I:{-1,1})
        {
            const auto Id=TEXT("stand")+FString::FromInt(I);
            Shape(Id+TEXT("back"),P+FVector(84*I,38,110),{9,9,220},TEXT("674222"));
            Shape(Id+TEXT("front"),P+FVector(84*I,-38,98),{9,9,196},TEXT("674222"));
            Shape(Id+TEXT("side"),P+FVector(84*I,0,46),{6,70,58},TEXT("8e562e"));
        }
        Shape(TEXT("standtop"),P+FVector(0,0,80),{186,84,8},TEXT("b97948"));
        Shape(TEXT("standlip"),P+FVector(0,-42,86),{186,5,10},TEXT("825031"));
        Shape(TEXT("standfront"),P+FVector(0,-36,46),{162,5,58},TEXT("a35f32"));
        for (int I=-2;I<=2;++I)
            Shape(TEXT("awning")+FString::FromInt(I),P+FVector(39*I,-4,210),{39,112,5},
                I%2?TEXT("fff0d2"):TEXT("5f8a58"),FRotator(0,0,-15));
    }
    void Crate(const FString& Id,FVector P,const FPantry& Bag,bool Painted)
    {
        const auto Facing=(FVector::ZeroVector-P).Rotation().Yaw;
        const FTransform Pose(FRotator(0,Facing-90.,0),P);
        if (Painted) Part(Id,TEXT("DoorCrate"),Pose);
        else
        {
            Shape(Id,P+FVector(0,0,17),{71,56,34},TEXT("8e562e"));
            Shape(Id+TEXT("rim"),P+FVector(0,0,34),{76,61,6},TEXT("bc7b3c"));
        }
        int Shown=0;
        for (const auto& Item:Bag.Goods)
        {
            const int Crop=FFarmRules::Get().Index(Item.Item);
            if (!Crop) continue;
            for (int I=0;I<Item.Count;++I)
            {
                const auto At=Pose.TransformPosition({(Shown%3-1)*21.,(Shown/3-.5)*22.,Painted?28.:36.});
                Vegetable(Id+FString::FromInt(Shown),Crop,0,At,39*Shown,.79);
                if (++Shown==6) return;
            }
        }
    }
};

void Goat(FFieldView& View,double Now,FCampPerformer& Billy,const TCHAR* Hat)
{
    const auto& S=View.State.Story;
    const auto& F=S.Farm;
    const auto& R=FFarmRules::Get();
    const auto Crow=FStoryBook::Get().Task(TEXT("raise_crow"))->Place.Point;
    const auto Ribbon=R.Bunting.At();
    const double Age=F.Arrived>=0 ? Now-F.Arrived : 0.;
    const bool Night=S.Day==5 && (S.Phase==FFamilyStory::Night || S.Phase==FFamilyStory::Sleep);
    const bool Entrance=S.Day==5 && S.Phase==FFamilyStory::Morning && !S.Finished;
    const bool Lunch=F.Nibble>=0 && Now-F.Nibble<R.ChewSeconds && !S.Done(TEXT("mend_hat"));
    const auto* Bed=F.Find(1);
    const auto* Sow=S.Find(TEXT("sow_pouch"));
    double Walk=0,Curl=0,Jaw=0,Lean=0,Face=154,Scale=1.17;
    auto At=Crow+FVector(43,103,0);
    const auto* Film=View.State.StoryScene.Stage.Find(TEXT("goat"));
    const bool Bunting=Film && (Film->Act==TEXT("Eat") || (Film->Moving && Film->Act==TEXT("Steal")));
    if (Film)
    {
        At=Film->At;
        Face=Film->Yaw;
        Walk=Film->Moving?Film->Pace>260?1.:.6:0.;
        Jaw=Film->Act==TEXT("Eat");
    }
    else if (Entrance)
    {
        const double U=FMath::Clamp(Age/R.ScoutSeconds,0.,1.);
        At=FMath::Lerp(R.Road.At(),Ribbon,U);
        Face=(Ribbon-R.Road.At()).Rotation().Yaw;
        Walk=U<1.;
        Lean=U<1.?0.:-25;
        if (U>=1.) Jaw=1.;
    }
    else if (Night)
    {
        const auto& Dog=CampDog::Stops[2];
        At=FVector(Dog.X+38,Dog.Y+21,0);
        Face=120;
        Curl=1.;
        Lean=22;
        if (!Billy.Body) At.Z=-24;
    }
    else if (Lunch)
    {
        At=Crow+FVector(-81,-14,0);
        Face=0.;
        Jaw=1.;
        Lean=-23;
    }
    else if (Bed && Sow && !Sow->Scene && !S.Done(TEXT("sow_pouch")))
    {
        // He has decided Hazel built it for him.
        At=Bed->At+FVector(0,0,20);
        Face=-133;
    }
    else if (!S.Done(TEXT("raise_crow")))
    {
        const double U=FMath::Fmod(FMath::Max(0.,Age),9.)/9.*UE_TWO_PI;
        At=Crow+FVector(88*FMath::Cos(U),104*FMath::Sin(U),0);
        Walk=.34;
        Face=90+FMath::RadiansToDegrees(U);
    }
    if (!Billy.Body) At.Z+=Walk*4*FMath::Abs(FMath::Sin(18*Now));
    const FTransform Pose(FRotator(0,Face-90.,0),At,FVector(Scale));
    FVector Mouth;
    if (Billy.Body)
    {
        // Four seconds idle, one each walking, running and chewing, then
        // four seconds tucked up by the fire. Keep samples within each take.
        const auto Time=Night?7.+FMath::Fmod(Now,4.):Jaw?6.+FMath::Fmod(Now,.98):
            Walk>.5?5.+FMath::Fmod(3.19*Now,.98):Walk?4.+FMath::Fmod(1.46*Now,.98):FMath::Fmod(Now,3.98);
        Billy.Body->SetWorldTransform(Pose);
        Billy.Take.Apply(*Billy.Body,Time);
        const auto Chin=Billy.Take.At(Billy.Take.Find(TEXT("Jaw")),Time);
        Mouth=Pose.TransformPosition(Chin.TransformPosition({0,32.,50.}));
    }
    else
    {
        View.Part(TEXT("goat"),TEXT("Buttons"),Pose,TEXT("f8ead6"),TEXT("Sphere"),{.23,.5,.33});
        const auto Head=FTransform(FRotator(6*FMath::Sin(1.69*Now),Curl*67+12*FMath::Sin(1.33*Now),
            Lean+4*FMath::Sin(2.7*Now)),{0,20.5,60})*Pose;
        View.Part(TEXT("head"),TEXT("ButtonsHead"),Head,TEXT("fff6df"));
        View.Part(TEXT("chin"),TEXT("ButtonsJaw"),FTransform(FRotator(0,0,Jaw*(12+10*FMath::Sin(19*Now))),
            {0,4.4,-1.7})*Head,TEXT("f8efd3"),TEXT("Sphere"),FVector(.06));
        View.Part(TEXT("tail"),TEXT("ButtonsTail"),FTransform(FRotator(19*FMath::Sin(8*Now),0,Curl*35),{0,-20.5,44})*Pose,
            TEXT("fff0d2"),TEXT("Sphere"),FVector(.11));
        for (int32 Side:{-1,1})
            for (int32 End:{-1,1})
            {
                const auto Label=FString(End>0?TEXT("ButtonsFront"):TEXT("ButtonsBack"))+(Side>0?TEXT("R"):TEXT("L"));
                const double Roll=End*(Walk*Side*36*FMath::Sin(18*Now)+Curl*74);
                View.Part(Label,Label,FTransform(FRotator(0,0,Roll),{Side*6.,End>0?15.:-14.,36})*Pose,
                    TEXT("edd8b5"),TEXT("Cylinder"),{.09,.09,.38});
            }
        Mouth=Head.TransformPosition({0,16,0});
    }
    if ((Entrance && Jaw) || Bunting)
    {
        // A torn end of the Mayor's bunting: a cord with little cloth flags.
        const TCHAR* Cloth[]={TEXT("d9574a"),TEXT("ecc15a"),TEXT("4f8f86")};
        const FVector Along=FRotator(0,Face,0).Vector();
        const FVector Across(-Along.Y,Along.X,0);
        for (int32 I=0;I<5;++I)
        {
            const double Hang=(I-1)*10.;
            const FVector P=Mouth+Across*Hang-Along*(FMath::Abs(Hang)*.35)-FVector(0,0,1+Hang*Hang*.017);
            const double Flap=9*FMath::Sin(Now*11+I*1.3);
            View.Shape(TEXT("cord")+FString::FromInt(I),P,{1.2,10.6,1.2},TEXT("f3e6c8"),FRotator(0,Face,0));
            View.Shape(TEXT("flag")+FString::FromInt(I),P-FVector(0,0,6),{1.2,8.6,11},Cloth[I%3],
                FRotator(Flap,Face,180),TEXT("Cone"));
        }
    }
    if (Lunch)
    {
        const double U=FMath::SmoothStep(0.,R.ChewSeconds*.41,Now-F.Nibble);
        // Lift clear of the straw head and sleeve before the hat falls.
        const auto P=FMath::Lerp(Crow+FVector(0,0,150),Mouth,U)+FVector(-37,-12,31)*FMath::Sin(UE_PI*U);
        const auto Size=1.-.94*FMath::SmoothStep(.45*R.ChewSeconds,double(R.ChewSeconds),Now-F.Nibble);
        const auto Turn=FRotator(6*U,90+18*U,72*U);
        // Take a bite out of the brim. Keep its edge at the mouth as the crown shrinks.
        const auto Edge=Turn.RotateVector({0,29.*Size*U,0});
        View.Part(TEXT("eaten"),Hat,FTransform(Turn,P-Edge,FVector(Size)));
    }
}
}

void FGardenScene::Show(ACampState& State)
{
    const auto& S=State.Story;
    const auto& F=S.Farm;
    const auto& R=FFarmRules::Get();
    const auto Now=State.StageTime();
    const auto Tent=R.Tent.At(), Seed=R.SeedTable.At();
    const auto Crow=FStoryBook::Get().Task(TEXT("raise_crow"))->Place.Point;
    const auto Table=Garden::Stand();
    const bool First=S.Day==5 && S.Phase==FFamilyStory::Morning && !S.Finished;
    const bool Night=S.Day>=5 && (S.Phase==FFamilyStory::Night || S.Phase==FFamilyStory::Sleep || S.Phase==FFamilyStory::Dusk);
    if (Fixtures.IsEmpty())
    {
        Hazel.Make(State,TEXT("VillageHazel"),Seed,180);
        Buttons.Make(State,TEXT("ButtonsBilly"),Crow,154);
        HasCrate=CampScenery::Model(TEXT("DoorCrate"))!=nullptr;
        HasStrawHat=CampScenery::Model(TEXT("DaisyHat"))!=nullptr;
        auto Block=[&](FVector P,FVector Scale,const TCHAR* Hue)
        {
            Fixtures.Add(CampScenery::Shape(State,TEXT("Cube"),P,Scale*.01,Hue,FRotator::ZeroRotator));
        };
        for (int I:{-1,1})
        {
            Fixtures.Add(CampScenery::Shape(State,TEXT("Cube"),Tent+FVector(0,65*I,95),{2.94,2.31,.09},
                I>0?TEXT("dd9c42"):TEXT("d48b38"),FRotator(0,0,54*I)));
            Block(Tent+FVector(0,128*I,8),{294,17,16},TEXT("774932"));
            Block(Tent+FVector(132*I,0,94),{8,10,189},TEXT("674222"));
            Block(Seed+FVector(0,55*I,37),{59,12,74},TEXT("754121"));
        }
        Block(Tent+FVector(0,0,187),{316,13,14},TEXT("643a2b"));
        Block(Tent+FVector(-41,0,6),{170,90,12},TEXT("285856"));
        Block(Seed+FVector(0,0,77),{84,160,9},TEXT("a35f32"));
        for (auto* Part:Fixtures)
            if (FVector::Dist2D(Part->GetComponentLocation(),Tent)<205.) Canvas.Add(Part);
    }
    // The tent comes down as soon as her house has a look of its own.
    const auto* House=S.Sites.Find(TEXT("hazel_home"));
    const bool Camp=!House || (!House->Stage && !S.Look(House->Plot()));
    if (Camp!=Tented)
    {
        Tented=Camp;
        for (auto* Part:Canvas) Part->SetVisibility(Camp);
    }
    FFieldView V{{State,Models,{}}};
    if (Hazel.Body)
    {
        const auto Stop=R.Bunting.At()+FVector(98,40,0);
        double Walk=0;
        FVector Point=Seed+FVector(-84,57,0);
        double Heading=147;
        if (First)
        {
            const double U=FMath::Clamp((Now-F.Arrived-.59)/(S.Page()->Fade-1.32),0.,1.);
            Point=FMath::Lerp(R.Road.At(),Stop,U);
            Heading=(R.Bunting.At()-Point).Rotation().Yaw;
            Walk=U<1.;
        }
        else if (Night || Garden::AtDisplay(S)) { Point=Garden::Evening(S); Heading=Garden::AtDisplay(S)?-30:55; }
        else if (!S.Done(TEXT("show_harvest"))) { Point=Crow+FVector(-20,-181,0); Heading=154; }
        Hazel.Locate(Point,Heading);
        Hazel.Take.Apply(*Hazel.Body,Walk?140./60+FMath::Fmod(Now*1.64,59./60):FMath::Fmod(Now,132./60));
    }
    // Dry soil runs out of her hand and back onto the field. The hand's path
    // comes from the motion, measured from her feet.
    if (const auto* Actor=State.StoryScene.Stage.Find(TEXT("Hazel")); Actor && Actor->Act==TEXT("Soil") && Hazel.Body)
    {
        const TArray<FVector> Palm={{-4.6,51.1,72.1},{-2.9,52.2,70.},{-2.1,51.8,64.6},{-4.5,50.3,52.6}};
        for (int32 I=0;I<18;++I)
        {
            const double U=I/18.*3.;
            const double Age=Now-Actor->ActAt-(3.08+U*.18);
            if (Age<0 || Age>.6) continue;
            const int32 Step=FMath::Min(int32(U),2);
            FVector Grain=FMath::Lerp(Palm[Step],Palm[Step+1],U-Step);
            Grain+=FVector(3.5*FMath::Sin(I*2.4)*(1+2*Age),3.*FMath::Cos(I*3.1)*(1+2*Age),-3.-490*Age*Age);
            if (Grain.Z<1.) continue;
            V.Shape(TEXT("grain")+FString::FromInt(I),Actor->Placed.TransformPosition(Grain),FVector(1.6+.9*FMath::Sin(I*1.7)),
                TEXT("8d7355"),FRotator::ZeroRotator,TEXT("Sphere"));
        }
    }
    V.Basket(TEXT("bushel"),FTransform(Seed+FVector(6,37,82)));
    V.Part(TEXT("can"),TEXT("WateringCan"),FTransform(FRotator(0,162,0),Seed+FVector(2,-38,82)));
    if (First)
    {
        // A low swag across the road, one pennant in Buttons' mouth.
        for (int I:{-1,1})
            V.Shape(TEXT("pin")+FString::FromInt(I),R.Bunting.At()+FVector(157*I,146,88),{6,6,176},TEXT("805333"));
        for (int I=-5;I<=5;++I)
        {
            const auto Tag=TEXT("flag")+FString::FromInt(I);
            const auto At=R.Bunting.At()+FVector(I*29,146,117.+I*I*1.66);
            V.Shape(Tag,At+FVector(0,0,11),{32,2,2},TEXT("efa758"),FRotator(I*6,0,0));
            if (I!=-1) V.Shape(Tag+TEXT("cloth"),At-FVector(0,0,6),{24,3,32},
                I%3==0?TEXT("ffc249"):I%3==1?TEXT("32837c"):TEXT("c74433"),
                FRotator(0,0,180+7*FMath::Sin(Now*3+I)),TEXT("Cone"));
        }
    }
    if (S.Done(TEXT("show_harvest")))
        V.Crate(TEXT("share"),FVillagePlan::Get().Basket,S.Hunt.Stock,HasCrate);
    const TCHAR* Hat=HasStrawHat?TEXT("DaisyHat"):TEXT("StrawHat");
    // Long dry grass at the edge of the field, then three tied bundles.
    const auto* Straw=FStoryBook::Get().Task(TEXT("cut_straw"));
    if (Straw && S.Day==5 && !S.Done(TEXT("raise_crow")))
    {
        const auto* Work=S.Find(TEXT("cut_straw"));
        const int32 Cut=Work?Work->Score(1):0;
        for (int32 I=0;I<3;++I)
        {
            const double Turn=I*UE_TWO_PI/3+.4;
            const auto P=Straw->Place.Point+FVector(FMath::Cos(Turn)*92,FMath::Sin(Turn)*92,0);
            const auto Tag=TEXT("straw")+FString::FromInt(I);
            if (I<Cut)
            {
                V.Shape(Tag+TEXT("sheaf"),P+FVector(0,0,15),{31,31,92},TEXT("dcb95f"),FRotator(90,57*I,0),TEXT("Cylinder"));
                V.Shape(Tag+TEXT("tie"),P+FVector(0,0,15),{34,34,9},TEXT("8a5b30"),FRotator(90,57*I,0),TEXT("Cylinder"));
                continue;
            }
            for (int32 J=0;J<11;++J)
            {
                const double Around=J*2.4,Reach=6.+J*2.7,High=74.+J%4*13;
                const auto Foot=P+FVector(FMath::Cos(Around)*Reach,FMath::Sin(Around)*Reach,High*.5);
                V.Shape(Tag+FString::FromInt(J),Foot,{7,7,High},J%3?TEXT("d3b159"):TEXT("e6cb7c"),
                    FRotator(9*FMath::Cos(Around)+3*FMath::Sin(Now*1.3+J),0,9*FMath::Sin(Around)),TEXT("Cone"));
            }
        }
    }
    if (S.Done(TEXT("raise_crow")))
    {
        const FTransform Base(FRotator(0,90,0),Crow);
        V.Part(TEXT("friend"),TEXT("FieldFriend"),Base,TEXT("327580"),TEXT("Cylinder"),{.4,.4,1.5});
        if (!S.Done(TEXT("dress_crow")) || F.HatBack)
            V.Part(TEXT("hat"),Hat,FTransform(FVector(0,0,150))*Base);
        else if (S.Done(TEXT("mend_hat")))
        {
            V.Shape(TEXT("patch"),Crow+FVector(0,0,156),{47,47,24},TEXT("c44932"),FRotator::ZeroRotator,TEXT("Cone"));
            V.Shape(TEXT("brim"),Crow+FVector(0,0,150),{52,52,5},TEXT("ffcd75"),FRotator::ZeroRotator,TEXT("Cylinder"));
        }
        for (int I=0;I<8;++I)
        {
            const auto& Gift=F.People[I].Gift;
            if (!Gift.Count) continue;
            const auto Id=TEXT("gift")+FString::FromInt(I);
            const int32 Side=I%2?1:-1;
            const auto At=Crow+FVector(-8,(28+I/2*16)*Side,92);
            V.Shape(Id+TEXT("tie"),At+FVector(0,0,11),{1,1,24},TEXT("f9c775"));
            // One coloured tie per giver. Keep the item under the sleeve
            // identifiable even at the far end of the field.
            const auto Hue=CampRules::Colors[I];
            const int32 Seeds=Gift.Item.EndsWith(TEXT(" seeds"))?R.Index(Gift.Item.LeftChop(6)):0;
            if (Gift.Item==TEXT("Geode"))
            {
                V.Shape(Id,At,{11,15,15},TEXT("515465"),FRotator::ZeroRotator,TEXT("Sphere"));
                for (int J=-1;J<=1;++J)
                    V.Shape(Id+FString::FromInt(J),At+FVector(-6,3*J,-1),{5,4,8},
                        J?TEXT("a36ec9"):TEXT("dec4f4"),FRotator(-34,0,19*J),TEXT("Cone"));
            }
            else if (Seeds)
            {
                V.Shape(Id,At,{3,12,16},TEXT("ffdc8e"));
                V.Vegetable(Id+TEXT("seed"),Seeds,0,At+FVector(-3,0,-5),0,.31);
            }
            else if (Gift.Item==TEXT("Long tail feather") || Gift.Item==TEXT("Fern ears"))
            {
                for (int J=0;J<2;++J)
                    V.Shape(Id+FString::FromInt(J),At+FVector(-1,3*J,-1),{4,6,24.-5*J},
                        Gift.Item==TEXT("Fern ears")?TEXT("7aaf4d"):J?TEXT("9d4936"):TEXT("115949"),
                        FRotator(0,0,Side*(J?25:-5)),TEXT("Sphere"));
            }
            else if (Gift.Item==TEXT("Antlers") || Gift.Item==TEXT("Tusk"))
            {
                V.Shape(Id,At,{9,9,21},TEXT("fff2c8"),FRotator(0,0,-24*Side),TEXT("Cone"));
                if (Gift.Item==TEXT("Antlers"))
                    V.Shape(Id+TEXT("prong"),At+FVector(0,-3*Side,2),{5,6,16},
                        TEXT("eab16c"),FRotator(0,0,31*Side),TEXT("Cone"));
            }
            else
            {
                const bool Tuft=Gift.Item==TEXT("Tail tuft");
                V.Shape(Id,At,{12,14,16},Tuft?TEXT("fff3dc"):TEXT("a55332"),FRotator::ZeroRotator,TEXT("Sphere"));
                if (!Tuft)
                    V.Shape(Id+TEXT("knot"),At+FVector(0,0,7),{13,14,4},TEXT("d3b069"));
            }
            V.Shape(Id+TEXT("ribbon"),At+FVector(-3,0,8),{11,14,3},Hue);
            V.Shape(Id+TEXT("charm"),At+FVector(-8,0,7),FVector(4),
                Gift.Fine?TEXT("ffce3d"):Hue,FRotator(0,0,45));
        }
    }
    const auto* PC=State.GetWorld()->GetFirstPlayerController();
    const auto* Local=PC?Cast<ACamper>(PC->GetPawn()):nullptr;
    auto Close=[&](const FVector& At){return Local && FVector::DistSquared2D(Local->GetActorLocation(),At)<FMath::Square(4800.);};
    for (int32 J=0;J<F.Patches.Num();++J)
    {
        const auto& Patch=F.Patches[J];
        if (!Close(Patch.At)) continue;
        const double Age=Patch.Spread(F.Day);
        const double D=Patch.Side*R.Square*(.65+.26*Age);
        const auto Name=TEXT("moss")+FString::FromInt(J);
        for (int K=0;K<7;++K)
        {
            const auto Turn=FRotator(0,K*360./7+J*31.,0);
            auto Here=Patch.At+Turn.Vector()*D;
            if (State.Field.bOpen) Here.Z=100.*Vale::Ground({Here.X*.01,Here.Y*.01});
            const bool Flower=Patch.Healed && (K+J)%3==0;
            V.Part(Name+TEXT("_")+FString::FromInt(K),Flower?TEXT("Daisies"):TEXT("Sorrel"),
                FTransform(Turn,Here,FVector(.27+.37*Age,.24+.24*Age,.32+.45*Age)),TEXT("75983f"),
                TEXT("Sphere"),{.49,.39,.07});
        }
    }
    for (const auto& B:F.Beds) V.Plot(B,Close(B.At));
    Goat(V,Now,Buttons,Hat);
    if (S.Done(TEXT("show_harvest")))
        for (int J=0;J<F.Picked.Num();++J)
        {
            const auto P=R.Bush(J);
            if(J>=R.Bushes.Num() && (!Local || FVector::DistSquared2D(Local->GetActorLocation(),P)>FMath::Square(4800.)))continue;
            const auto Id=TEXT("shrub")+FString::FromInt(J);
            V.Part(Id,TEXT("bush_wild"),FTransform(FRotator(0,J*71.,0),P,FVector(1.15)),TEXT("427037"));
            if (F.Picked[J]<FMath::FloorToInt(F.Day))
                for (int K=0;K<18;++K)
                    V.Shape(Id+TEXT("berry")+FString::FromInt(K),P+FVector(34*FMath::Sin(K*1.4),35*FMath::Cos(K*1.4),52-4*(K%6)),
                        FVector(7),TEXT("d43253"),FRotator::ZeroRotator,TEXT("Sphere"));
        }
    for (int J=0;J<F.People.Num();++J)
        if (!F.People[J].Delivery.Goods.IsEmpty())
        {
            const auto P=Garden::Delivery(S,J+1);
            V.Crate(TEXT("delivery")+FString::FromInt(J),P,F.People[J].Delivery,HasCrate);
        }
    const auto* Shown=S.Find(TEXT("show_harvest"));
    // Hazel puts her display up while the crops are growing.
    if (S.Done(TEXT("mend_hat"))) V.Display(Table);
    if (F.Trophy) V.Vegetable(TEXT("prize"),F.Trophy,Garden::Prize,Table+FVector(0,0,84),32,1.49);
    for (int32 I=0;I<8;++I)
        if (Shown && F.People[I].Harvest && I+1!=F.Winner && Shown->Score(I+1))
            V.Vegetable(TEXT("shown")+FString::FromInt(I),F.People[I].Harvest,F.People[I].Quality,
                Table+FVector((I%4-1.5)*42,I<4?-22:22,84),32*I,.8);
    for (TActorIterator<ACamper> It(State.GetWorld());It;++It)
    {
        if (!It->Slot || It->bInWood) continue;
        const double Age=Now-It->StrokeAt;
        if (It->bWatering && Age>.41 && Age<1.33)
        {
            const auto Id=FString::Printf(TEXT("water%d_"),It->Slot);
            FVector From;
            // In builds without the private animation, show only the splash.
            if (!It->CanSpout(From)) From=It->PourTarget+FVector(0,0,43);
            const auto NearEdge=(From-It->PourTarget).GetClampedToMaxSize2D(42.);
            for (int J=0;J<24;++J)
            {
                const double T=(Age-.41)/.34;
                const double U=FMath::Fmod(T+J/24.,1.);
                if (U>T || T-U>1.7) continue;
                const auto End=It->PourTarget+FVector(NearEdge.X+26*FMath::Sin(15.*J),NearEdge.Y+21*FMath::Cos(7.*J),20);
                const FVector Drop(0,0,53.);
                const auto Launch=End-From+Drop;
                V.Shape(Id+FString::FromInt(J),From+Launch*U-Drop*(U*U),{1.9,1.9,5.8},
                    J%3?TEXT("77d4ed"):TEXT("bee9f7"),FRotationMatrix::MakeFromZ(Launch-Drop*(2*U)).Rotator(),TEXT("Sphere"));
            }
        }
        const auto& Person=F.People[It->Slot-1];
        if (Person.Harvest && (!Shown || Shown->Owed(It->Slot)))
        {
            const auto Pose=It->GetActorTransform();
            const auto Id=TEXT("carry")+FString::FromInt(It->Slot);
            V.Part(Id,TEXT("Bushel"),FTransform(FVector(20,37,-20))*Pose);
            V.Vegetable(Id+TEXT("veg"),Person.Harvest,Person.Quality,Pose.TransformPosition({20,37,-9}),20,.84);
        }
    }
    if (!Local || PC->bShowMouseCursor || Local->bJournal || Local->bFence) return;
    const auto Use=Local->GardenUse(S,true);
    if (Use.Action!=Garden::Place && Use.Action!=Garden::Move) return;
    const FRotator Rot(0,Local->GetControlRotation().Yaw,0);
    const auto Here=Local->GetActorLocation();
    const auto At=R.Ahead(Here,Rot.Yaw,Use.Option,State.Field.bOpen);
    const bool Ok=FMath::Abs(Here.Z-92.-At.Z)<125. && F.Space(State.Field,At,Rot.Yaw,Use.Option,Use.Id);
    const auto W=R.Square*Use.Option;
    for (int I=0;I<4;++I)
    {
        const auto Turn=Rot+FRotator(0,I*90,0);
        V.Shape(TEXT("preview")+FString::FromInt(I),At+Turn.RotateVector({.5*W,0,19}),{4,W,6},
            Ok?TEXT("97ed75"):TEXT("ca5d4a"),Turn);
    }
}

// Let everyone see Buttons even when all eight campers are crowded round
// the scarecrow. No input locks or view targets. Moving ends the shot.
void ACamper::CalcCamera(float DeltaSeconds,FMinimalViewInfo& Out)
{
    auto* PC=Cast<APlayerController>(GetController());
    if (PC && !ShotHidden.IsEmpty())
    {
        for (auto Player:ShotHidden) if (Player.IsValid()) PC->HiddenActors.Remove(Player.Get());
        ShotHidden.Reset();
    }
    bStoryShot=false;
    ShotCaption.Reset();
    Super::CalcCamera(DeltaSeconds,Out);
    if (PC && IsLocallyControlled()) { EaseBladeCamera(DeltaSeconds,Out); BuildCamera(DeltaSeconds,Out); BuildClear(*PC,Out); }
    auto* State=GetWorld()->GetGameState<ACampState>();
    if (PC && State && bInWood && IsLocallyControlled() && RiseCamera(*State,Out)) return;
    if (!PC || !State || bInWood || InOpening() || !IsLocallyControlled()) return;
    if (LessonCamera(*State,DeltaSeconds,Out)) return;
    if (WorkshopCamera(Out)) return;
    const auto& S=State->Story;
    const double Now=State->StageTime();
    auto Shot=[&](double Start,double Length,FVector Eye,FVector Target,float Lens)
    {
        if (Start<0 || Now<Start || Now-Start>=Length || Start<=StoryCut) return;
        if (GetVelocity().Size2D()>24 || FitView || bJournal || bFence || HasBowOut())
        {
            StoryCut=Start;
            return;
        }
        // Hide only on this camera. Other campers can still move, and
        // their own view returns as soon as they leave the close-up.
        for (TActorIterator<ACamper> It(GetWorld());It;++It)
        {
            if (PC->HiddenActors.Contains(*It)) continue;
            PC->HiddenActors.Add(*It);
            ShotHidden.Add(*It);
        }
        bStoryShot=true;
        Out.Location=Eye;
        Out.Rotation=(Target-Eye).Rotation();
        Out.FOV=Lens;
    };
    // Only the player who stroked Soot gets the reaction shot. Cancel
    // it on movement and never pull another player away from their work.
    if (Slot && S.Forge.Petter==Slot && S.Forge.Purr>=0 && Now-S.Forge.Purr<2. && S.CanPetSoot(GetActorLocation()))
    {
        const auto At=S.Soot();
        const auto Aim=FRotator(0,S.Sites.Find(TEXT("forge"))->Plot().Facing,0);
        Shot(S.Forge.Purr,2.,At+Aim.RotateVector({114,-34,91}),At+FVector(0,0,62),52.f);
        if (bStoryShot) ShotCaption=TEXT("Tobin     ")+FForgeRules::Get().Pet;
        return;
    }
    if (S.Day==6 && S.HasKitchen())
    {
        const auto& K=S.Kitchen;
        if (S.Phase==FFamilyStory::Morning && !S.Finished)
        {
            const auto At=FStoryBook::Get().Task(TEXT("push_cart"))->Place.Point;
            Shot(K.Arrived,S.Page()->Fade,At+FVector(-96,227,164),At+FVector(-82,-174,143),63);
            if (bStoryShot) ShotCaption=TEXT("Mags     ")+S.Page()->Entrance;
        }
        else if (S.Phase==FFamilyStory::Night)
        {
            const auto At=FKitchenRules::Get().SupperTable.At();
            Shot(K.Evening,S.Page()->Fade,At+FVector(-348,143,202),At+FVector(0,32,153),57);
            const auto& Lines=FStoryBook::Get().Task(TEXT("taste_stew"))->DoneLines;
            if (bStoryShot && Lines.Num()) ShotCaption=TEXT("Mags     ")+Lines[0].Line;
            // Leave the pair of shots together. Moving during the first
            // one also declines the Mayor's close-up on this player's screen.
            else if (K.Evening>=0 && StoryCut<K.Evening)
            {
                const auto& Town=State->StoryScene.OpeningDays;
                const double Start=K.Evening+S.Page()->Fade;
                const auto Mark=FVillagePlan::Get().Mayor;
                if (Town.Mayor.Body)
                    Shot(Start,Town.Tally.Length(),Mark+FVector(55,-152,153),Mark+FVector(0,-14,147),47);
                if (bStoryShot)
                {
                    FString First,Last;
                    if (!S.Page()->Night.Split(TEXT(". "),&First,&Last)) ShotCaption=S.Page()->Night;
                    else ShotCaption=TEXT("Mayor Hale     ")+(Now-Start<S.Page()->Fade?First+TEXT("."):Last);
                }
            }
        }
        return;
    }
    if (S.Day!=5 || !S.HasFarm()) return;
    const auto& F=S.Farm;
    const auto& R=FFarmRules::Get();
    if (S.Phase==FFamilyStory::Morning && !S.Finished)
    {
        const double Age=Now-F.Arrived;
        const auto At=FMath::Lerp(R.Road.At(),R.Bunting.At(),FMath::Clamp(Age/R.ScoutSeconds,0.,1.));
        const double U=FMath::SmoothStep(.90*R.ScoutSeconds,1.29*R.ScoutSeconds,Age);
        Shot(F.Arrived,S.Page()->Fade,At+FVector(-124-8*U,-177-117*U,71+46*U),
            At+FVector(-6+44*U,22*U,49+38*U),56.f);
        if (bStoryShot) ShotCaption=TEXT("Hazel     ")+S.Page()->Entrance;
    }
    else if (S.Phase==FFamilyStory::Night)
    {
        const auto Table=Garden::Stand();
        const auto& Spot=CampDog::Stops[2];
        const auto Age=(Now-F.Goodnight)/S.Page()->Fade;
        if (Age<.5)
            Shot(F.Goodnight,S.Page()->Fade,Table+FVector(188,-178+34*Age,164),
                Table+FVector(-29,-17,112),58.f);
        else
            Shot(F.Goodnight,S.Page()->Fade,{Spot.X+7,Spot.Y+187-15*Age,80},
                {Spot.X+18,Spot.Y+12,49},56.f);
    }
    else if (S.Phase==FFamilyStory::Daytime)
    {
        const auto Crow=FStoryBook::Get().Task(TEXT("raise_crow"))->Place.Point;
        if (S.Done(TEXT("dress_crow")) && !S.Done(TEXT("mend_hat")))
        {
            const double U=FMath::SmoothStep(.1,1.65,Now-F.Nibble);
            Shot(F.Nibble,R.ChewSeconds,Crow+FVector(-149,-240,151-42*U),Crow+FVector(-34,0,128-38*U),62.f);
            if (bStoryShot) ShotCaption=TEXT("Hazel     ")+FStoryBook::Get().Task(TEXT("dress_crow"))->Line;
        }
        else if (F.Winner && F.Reveal>=0)
        {
            const auto* Bed=S.Farm.Find(F.People[F.Winner-1].FirstBed);
            if (Bed && Bed->Mystery)
            {
                const auto Aim=FRotator(0,Bed->Facing,0);
                Shot(F.Reveal,R.ScoutSeconds,Bed->At+Aim.RotateVector({94,160,161}),
                    Bed->At+FVector(0,0,58),58.f);
            }
        }
    }
}
