#include "ScenePieces.h"
#include "Components/PoseableMeshComponent.h"
#include "Components/PointLightComponent.h"
#include "Components/TextRenderComponent.h"
#include "EngineUtils.h"
#include "Engine/World.h"
#include "GameFramework/PlayerController.h"

namespace
{
void KitchenCart(FScenePieces& V,FCampPerformer& Cook,double Clock)
{
    const auto& S=V.State.Story;
    const auto& K=S.Kitchen;
    const auto& R=FKitchenRules::Get();
    const auto Start=FStoryBook::Get().Task(TEXT("push_cart"))->Place.Point+FVector(-159,-174,0);
    // She is still on the road until the morning's film brings her in.
    const auto* Film=V.State.StoryScene.Stage.Find(TEXT("cart"));
    const bool Coming=S.Day==6 && !S.Find(TEXT("push_cart"));
    if (Cook.Body && Cook.Body->IsVisible()==Coming) Cook.Body->SetVisibility(!Coming);
    if (Coming) return;
    // The cart is parked on the ground her own house goes up on. It is put
    // away once the building starts.
    const auto* Home=S.Sites.Find(TEXT("mags_home"));
    if (!Film && Home && Home->Stage>0 && S.Done(TEXT("stall_3"))) return;
    const auto* Push=S.Find(TEXT("push_cart"));
    const double Ratio=Push?double(Push->Score(1))/Push->Need:0.;
    const auto Path=R.CartPark.At();
    const auto Out=Start-FVector(143,0,0);
    auto Drive=[&](double X)
    {
        const auto A=FMath::Lerp(Out,FVector(Path.X+481,Out.Y,0),X);
        const auto B=FMath::Lerp(FVector(Path.X+481,Out.Y,0),FVector(Path.X+933,Path.Y,0),X);
        const auto C=FMath::Lerp(FVector(Path.X+933,Path.Y,0),Path,X);
        return FMath::Lerp(FMath::Lerp(A,B,X),FMath::Lerp(B,C,X),X);
    };
    const double U=K.Rolled<0?0.:FMath::Clamp((Clock-K.Rolled)/R.RollSeconds,0.,1.);
    const double Progress=U*(1.19-.19*U);
    const auto At=U>0?Drive(Progress):Start-FVector(143*Ratio,0,14*(1.-Ratio));
    const auto Forward=(Drive(Progress+.002)-Drive(Progress-.002)).GetSafeNormal2D();
    const double Angle=U>0?(Forward*-1).Rotation().Yaw:0;
    // The near wheel drops into the puddle over the last few steps.
    const double Sunk=Film?1.-FMath::SmoothStep(10.,95.,FVector::Dist2D(Film->At,Start)):0.;
    // Two good heaves lift the bar end. The wheel stays where it is.
    double Rock=0.;
    if (const auto* Her=V.State.StoryScene.Stage.Find(TEXT("Mags")); Film && Her && Her->Act==TEXT("Heave"))
    {
        const double Age=V.State.StageTime()-Her->ActAt;
        const double Grip=FMath::SmoothStep(.45,.8,Age)*(1.-FMath::SmoothStep(2.7,3.,Age));
        Rock=Grip*(4.2+2.2*FMath::Sin((Age-.75)*2*PI/.98-PI*.5));
    }
    const auto Pose=Film?FTransform(FRotator(Film->Moving?.7*FMath::Sin(Film->Travelled/37.):Rock,Film->Yaw+180.,-6*Sunk),
        Film->At-FVector(0,0,14*Sunk)):FTransform(FRotator(0,Angle,-6*(1-Ratio)),At);
    V.Part(TEXT("cart"),TEXT("KitchenCart"),Pose,TEXT("734126"),TEXT("Cube"),{2.96,1.89,1.36});
    V.Shape(TEXT("pushbar"),Pose.TransformPosition({162,0,108}),{9,172,9},TEXT("764629"),Pose.Rotator());
    for (int Sgn:{-1,1})
        V.Shape(TEXT("bracket")+FString::FromInt(Sgn),Pose.TransformPosition({143,70.*Sgn,108}),
            {39,9,9},TEXT("542d21"),Pose.Rotator());
    double Distance=Film?Film->Travelled:143*Ratio;
    for (int N=0;N<12 && Progress>0;++N)
        Distance+=FVector::Dist2D(Drive(Progress*N/12.),Drive(Progress*(N+1)/12.));
    for (int X:{-1,1}) for (int Y:{-1,1})
    {
        const auto Wheel=FTransform(FRotator(Distance*180/(57*UE_DOUBLE_PI),0,0),FVector(X*93.6,Y*68,57));
        V.Part(FString::Printf(TEXT("wheel%d%d"),X,Y),TEXT("StreetWheel"),Wheel*Pose,TEXT("a16938"));
    }
    // Leave the ruts on the verge as the cart rolls out onto the lane.
    if (!S.Done(TEXT("stall_3")))
    {
        V.Shape(TEXT("mud"),Start+FVector(0,0,1),{408,219,8},TEXT("4b3323"),FRotator(0,-5,0),TEXT("Sphere"));
        for (int I=0;I<7;++I)
        {
            const auto Id=TEXT("rut")+FString::FromInt(I);
            V.Shape(Id,Start+FVector(-145+54*I,67*FMath::Cos(17.*I),2),{118,86,9},
                I%2?TEXT("5b3d2a"):TEXT("422a1d"),FRotator(0,47*I,0),TEXT("Sphere"));
            V.Shape(Id+TEXT("spot"),Start+FVector(296-12*I,102*FMath::Sin(9.*I),2),
                {16.+6*(I%3),12,5},TEXT("745034"),FRotator(0,-17*I,0),TEXT("Sphere"));
        }
        // Standing water round the wheel that went in.
        V.Shape(TEXT("puddle"),Start+FVector(-70,-74,1),{250,130,23},TEXT("6c8a94"),FRotator(0,-6,0),TEXT("Sphere"));
        V.Shape(TEXT("ripple"),Start+FVector(-64,-80,2),{165,80,23.5},TEXT("a8c1c7"),FRotator(0,9,0),TEXT("Sphere"));
        for (int I:{-1,1})
            V.Shape(TEXT("track")+FString::FromInt(I),Start+FVector(79,68*I,5),
                {342,15,6},TEXT("513526"),FRotator::ZeroRotator,TEXT("Sphere"));
    }
    if (Cook.Body && U<1 && !S.Done(TEXT("stall_3")))
    {
        const auto Point=At-Forward*211+FVector(0,0,-At.Z)+Pose.GetUnitAxis(EAxis::Y)*(-48.);
        Cook.Locate(Point,Forward.Rotation().Yaw);
        const double Cycle=FMath::Fmod(V.State.StageTime()*(U>0?1.86:1.24),1.);
        Cook.Take.Apply(*Cook.Body,U>0 || S.Hands?178.+Cycle:178.);
    }
}

void ServeSupper(FScenePieces& V,FCampPerformer& Cook)
{
    const auto Point=FKitchenRules::Get().SupperTable.At();
    const auto Face=(-Point).Rotation().Yaw;
    if (Cook.Body)
    {
        Cook.Locate(Point,Face);
        Cook.Take.Apply(*Cook.Body,171.+FMath::Fmod(V.State.StageTime(),4.));
        V.Part(TEXT("supperPie"),TEXT("HearthPie"),FTransform(FQuat::Identity,FVector(0,38.4,106),FVector(1.31))*
            Cook.Body->GetComponentTransform());
    }
    const auto Root=FTransform(FRotator(0,Face-90,0),Point,FVector(1.27));
    auto Table=[&](const FString& Id,FVector At,FVector Size,const TCHAR* Colour)
    {
        V.Shape(Id,Root.TransformPosition(At),Size*1.27,Colour,Root.Rotator());
    };
    Table(TEXT("rail"),{0,63,68},{118,53,7},TEXT("a8673c"));
    for (int S:{1,-1})
    {
        const auto Id=FString::FromInt(S);
        Table(Id+TEXT("leg"),{42.*S,63,34},{9,42,68},TEXT("663726"));
        for (int32 I=0;I<2;++I)
            V.Part(Id+TEXT("bowl")+FString::FromInt(I),TEXT("BrothCup"),
                FTransform(FQuat::Identity,FVector((17.+I*26)*S,63,71.5),FVector(.86))*Root);
    }
    const auto Bench=FVillagePlan::Get().Bench;
    for (int J=-2;J<=2;++J)
        V.Part(FString::FromInt(J)+TEXT("supper"),TEXT("BrothCup"),
            FTransform(FRotator(0,14*J,0),Bench+FVector(35*J,4,50)));
}

void Stall(FScenePieces& V,const FPlot& Lot,const FVector& Stove,const FVector& Pot)
{
    const auto& S=V.State.Story;
    const auto& K=S.Kitchen;
    const auto& R=FKitchenRules::Get();
    const auto Now=V.State.StageTime();
    const auto Turn=FRotator(0,Lot.Facing-90,0);
    auto Fixture=[&](const TCHAR* Name,FVector At,double Size)
    {
        V.Part(Name,Name,FTransform(Turn,At,FVector(Size)),TEXT("985332"),TEXT("Cube"),{1.65,1.3,2.});
    };
    // LotView has already raised the chosen stall around this shelf.
    Fixture(TEXT("BreadOven"),Stove,1.14);
    Fixture(TEXT("SoupKettle"),Pot,.71);
    Fixture(TEXT("KettleFrame"),Pot,.71);
    V.Shape(TEXT("soup"),Pot+FVector(0,0,81),{70,70,4},TEXT("df7828"),Turn,TEXT("Cylinder"));
    for (int J=0;J<5;++J)
    {
        const double U=FMath::Fmod(Now*.7+.2*J,1.);
        V.Shape(TEXT("simmer")+FString::FromInt(J),Pot+FVector(13*FMath::Sin(Now+J),4*J-9,84+45*U),
            FVector(2+6*FMath::Sin(UE_DOUBLE_PI*.5*U)),TEXT("ffe6ad"),Turn,TEXT("Sphere"));
    }
    auto& Scene=V.State.StoryScene.Kitchen;
    if (!Scene.Lantern)
    {
        auto* Lamp=Scene.Lantern=NewObject<UPointLightComponent>(&V.State);
        Lamp->SetMobility(EComponentMobility::Movable);
        Lamp->SetCastShadows(false);
        Lamp->SetWorldLocation(Lot.Local(239,0,186));
        Lamp->SetLightColor({1.f,.69f,.34f});
        Lamp->SetAttenuationRadius(397.f);
        Lamp->SetIntensity(994.f);
        Lamp->RegisterComponent();
    }
    const int32 Rows=(R.ShelfSize+3)/4;
    while (Scene.Tags.Num()>K.Shelf.Num()) Scene.Tags.Pop()->DestroyComponent();
    for (int J=0;J<Rows;++J)
        V.Shape(TEXT("shelf")+FString::FromInt(J),Lot.Local(173,0,71+J*47),{56,272,6},TEXT("a7602c"),FRotator(0,Lot.Facing,0));
    for (int Side:{-1,1})
        V.Shape(TEXT("frame")+FString::FromInt(Side),Lot.Local(173,Side*132,Rows*24+17),
            {47,8,Rows*48.+34},TEXT("643520"),FRotator(0,Lot.Facing,0));
    for (int J=0;J<K.Shelf.Num();++J)
    {
        const auto Id=TEXT("sale")+FString::FromInt(J);
        const auto* B=R.Patch(K.Shelf[J].Fruit);
        if (!B) continue;
        const auto Y=(J%4-1.5)*62;
        const auto Z=74+J/4*47;
        V.Part(Id,B->Model,FTransform(Turn,Lot.Local(175,Y,Z),FVector(1.46)),*B->Colour);
        const auto Face=FRotator(0,Lot.Facing,0);
        V.Shape(Id+TEXT("card"),Lot.Local(202,Y,Z-5),{2,54,16},TEXT("ffe1a4"),Face);
        for (int Pin:{-1,1})
            V.Shape(Id+TEXT("pin")+FString::FromInt(Pin),Lot.Local(203,Y+24*Pin,Z-1),FVector(2.6),
                TEXT("b67028"),Face,TEXT("Sphere"));
        if (Scene.Tags.Num()<=J)
        {
            auto* Tag=NewObject<UTextRenderComponent>(&V.State);
            Tag->SetHorizontalAlignment(EHorizTextAligment::EHTA_Center);
            Tag->SetVerticalAlignment(EVerticalTextAligment::EVRTA_TextCenter);
            Tag->SetTextRenderColor(FColor(55,29,23));
            Tag->SetWorldLocationAndRotation(Lot.Local(203.4,Y,Z-5),Face);
            Tag->SetCastShadow(false);
            Tag->SetText(FText::GetEmpty());
            Tag->RegisterComponent();
            Scene.Tags.Add(Tag);
        }
        auto* Tag=Scene.Tags[J];
        if (Tag->Text.ToString()!=K.Shelf[J].Maker)
        {
            Tag->SetWorldSize(12.f);
            Tag->SetText(FText::FromString(K.Shelf[J].Maker));
            const double Size=Tag->GetTextLocalSize().Y;
            if (Size>45.) Tag->SetWorldSize(12.*45./Size);
        }
    }
    const auto* PC=V.State.GetWorld()->GetFirstPlayerController();
    const auto* Person=PC?Cast<ACamper>(PC->GetPawn()):nullptr;
    for (int J=0;J<R.Berries.Num();++J)
    {
        const auto& Patch=R.Berries[J];
        const auto Id=TEXT("fruit")+FString::FromInt(J);
        V.Part(Id,TEXT("bush_wild"),FTransform(FRotator(0,J*34,0),Patch.At.At(),FVector(1.35)),TEXT("396838"));
        const auto& When=K.For(Person?Person->Slot:0).NewGrowth;
        if (When.IsValidIndex(J) && When[J]>K.Time) continue;
        for (int I=0;I<12;++I)
            V.Shape(Id+TEXT("_")+FString::FromInt(I),Patch.At.At()+
                FVector(43*FMath::Cos(I*2.4),43*FMath::Sin(I*2.4),46+I%4*9),
                FVector(13),*Patch.Colour,Turn,TEXT("Sphere"));
    }
}
}

void FKitchenScene::Show(ACampState& State)
{
    const auto& S=State.Story;
    const auto& K=S.Kitchen;
    const auto& R=FKitchenRules::Get();
    const auto& Plan=FVillagePlan::Get();
    const auto& Lot=Plan.Lots[TEXT("kitchen")];
    if (!Loaded)
    {
        Loaded=true;
        Mags.Make(State,TEXT("VillageMags"),R.SupperTable.At(),0);
        if (Mags.Body) Mags.Body->SetWorldScale3D(FVector(1.27));
    }
    const double Now=State.StageTime();
    if (Last!=K.Time) { Last=K.Time; Received=Now; }
    const double Clock=K.Time+FMath::Clamp(Now-Received,0.,.3);
    FScenePieces V{State,Models,{}};
    KitchenCart(V,Mags,Clock);
    Supper=S.Phase==FFamilyStory::Night || S.Phase==FFamilyStory::Sleep;
    if (Supper) ServeSupper(V,Mags);
    else if (Mags.Body && (S.Done(TEXT("stall_3")) || (K.Rolled>=0 && Clock-K.Rolled>=R.RollSeconds)))
    {
        const bool Raising=!S.Done(TEXT("stall_3"));
        Mags.Locate(Lot.Local(218,-214,0),Lot.Facing+(Raising?138:27));
        Mags.Take.Apply(*Mags.Body,Raising?180.+FMath::Fmod(Now,1.):171.+FMath::Fmod(Now,4.));
        if (!Raising)
            V.Part(TEXT("sample"),TEXT("HearthPie"),FTransform(FQuat::Identity,FVector(0,38.4,106),FVector(1.31))*
                Mags.Body->GetComponentTransform());
    }
    if (S.Done(TEXT("stall_3")))
        Stall(V,Lot,FStoryBook::Get().Task(TEXT("bake_pie"))->Place.Point,FStoryBook::Get().Task(TEXT("first_pot"))->Place.Point);
}

void FKitchenScene::Warmth(ACampState& State)
{
    if (!FApp::CanEverRender() || State.GetNetMode()==NM_DedicatedServer) return;
    const auto& K=State.Story.Kitchen;
    TSet<int32> Seen;
    for (TActorIterator<ACamper> It(State.GetWorld());It;++It)
    {
        if (It->bInWood!=State.bWoodView || K.For(It->Slot).FedUntil<=K.Time) continue;
        Seen.Add(It->Slot);
        auto*& Lamp=Glow.FindOrAdd(It->Slot);
        if (!Lamp)
        {
            Lamp=NewObject<UPointLightComponent>(&State);
            Lamp->SetCastShadows(false);
            Lamp->SetMobility(EComponentMobility::Movable);
            Lamp->SetAttenuationRadius(145);
            Lamp->SetLightColor(FLinearColor(1.f,.51f,.14f));
            Lamp->SetIntensity(245.f);
            Lamp->RegisterComponent();
        }
        Lamp->SetWorldLocation(It->GetActorLocation()+It->GetActorForwardVector()*50+FVector(0,0,27));
    }
    for (auto It=Glow.CreateIterator();It;++It)
        if (!Seen.Contains(It.Key())) { It.Value()->DestroyComponent(); It.RemoveCurrent(); }
}
