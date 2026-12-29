#include "Camp.h"
#include "CampJournal.h"
#include "CampScenery.h"
#include "RestStop.h"
#include "TrailRules.h"
#include "Components/InstancedStaticMeshComponent.h"
#include "Components/PointLightComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Components/TextRenderComponent.h"
#include "Engine/Canvas.h"
#include "Engine/Engine.h"
#include "Engine/World.h"
#include "GameFramework/PlayerController.h"
#include "Materials/MaterialInterface.h"

namespace
{
using namespace CampScenery;
using FGrove=UInstancedStaticMeshComponent;

// Benches leave the trail and the places where people get up clear.
constexpr double Benches[]={56.,304.};

FVector There(double X,double Y,double Z=0) { return FVector(TrailRules::Offset+X,Y,Z); }

// Trunks, hedge and stones stand here on every machine, art or not. The seed
// is the same everywhere, so the ground you walk on is too.
FGrove* Solid(AActor& State,const TCHAR* Name,const TCHAR* Form,bool Camera)
{
    auto* M=NewObject<FGrove>(&State,Name);
    M->SetStaticMesh(LoadObject<UStaticMesh>(nullptr,*FString::Printf(TEXT("/Engine/BasicShapes/%s.%s"),Form,Form)));
    M->SetCollisionProfileName(TEXT("BlockAll"));
    M->SetCollisionResponseToChannel(ECC_Camera,Camera?ECR_Block:ECR_Ignore);
    M->SetGenerateOverlapEvents(false);
    M->SetCanEverAffectNavigation(false);
    M->SetHiddenInGame(true);
    M->RegisterComponent();
    return M;
}

FGrove* Bed(AActor& State,const TCHAR* Name,int Range,bool Shadow=false,UMaterialInterface* Parent=nullptr)
{
    if (!Model(Name)) return nullptr;
    auto* M=NewObject<FGrove>(&State);
    M->SetCollisionProfileName(TEXT("NoCollision"));
    M->SetGenerateOverlapEvents(false);
    M->SetCanEverAffectNavigation(false);
    M->SetCastShadow(Shadow);
    Dress(*M,Name,Parent);
    M->SetCullDistances(Range-500,Range);
    M->RegisterComponent();
    return M;
}

struct FPlanting
{
    TMap<FGrove*,TArray<FTransform>> Rows;
    void Put(FGrove* M,FVector P,double Yaw,double K,double Tall=1.)
    {
        if (M) Rows.FindOrAdd(M).Add(FTransform(FRotator(0,Yaw,0),P,FVector(K,K,Tall*K)));
    }
    void Finish() { for (auto& Row:Rows) Row.Key->AddInstances(Row.Value,false,false); }
};
}

struct FDeepView
{
    int32 Grown=0;
    bool Shown=false;
    FGrove *Hedge=nullptr,*Stones=nullptr;
    // One tangle across the trail out of each clearing, and one on the gate.
    UStaticMeshComponent* Bars[DeepWood::Stops]={};
    TArray<UStaticMeshComponent*> Knots[DeepWood::Stops+1];
    float Shut[DeepWood::Stops+1]={};
    TArray<FGrove*> Beds;
    FGrove *Tree[3]={},*Bluff=nullptr,*Rock=nullptr,*Shrub=nullptr;
    FGrove *Grass=nullptr,*Bents=nullptr,*Fern=nullptr,*Leaf=nullptr,*Violet=nullptr,*Gravel=nullptr;
    FGrove *Trail=nullptr,*Mud=nullptr;
    // Props that move with each new map, reused from trip to trip.
    TArray<UActorComponent*> Props;
    TArray<UStaticMeshComponent*> Flames,Fruit[2];
    UPointLightComponent* Fire=nullptr;
    FVector Hearth=FVector::ZeroVector;

    void Begin(ACampState& State);
    void Clear();
    void Grow(ACampState& State,const DeepWood::Map& M);
    void Decorate(ACampState& State,const DeepWood::Map& M);
    void Landmarks(ACampState& State,const DeepWood::Map& M,FRandomStream& R,FPlanting& Plants);
    void Tangle(ACampState& State,int32 Index,FVector At,double Yaw,double Wide);
    UPointLightComponent* Glow(ACampState& State,FVector P,FLinearColor Color,float Power,float Range);
    void Lamp(ACampState& State,FVector P,double Yaw);
    void Sign(ACampState& State,FVector P,double Yaw,const TCHAR* Words);
    void Update(ACampState& State,float Dt);
};

UPointLightComponent* FDeepView::Glow(ACampState& State,FVector P,FLinearColor Color,float Power,float Range)
{
    auto* L=NewObject<UPointLightComponent>(&State);
    L->SetMobility(EComponentMobility::Movable);
    L->SetWorldLocation(P);
    L->SetLightColor(Color);
    L->SetIntensity(Power);
    L->SetAttenuationRadius(Range);
    L->SetCastShadows(false);
    L->RegisterComponent();
    Props.Add(L);
    return L;
}

void FDeepView::Lamp(ACampState& State,FVector P,double Yaw)
{
    const FVector D=FRotator(0,Yaw,0).Vector();
    if (Model(TEXT("lantern_post"))) Props.Add(Piece(State,TEXT("lantern_post"),FTransform(FRotator(0,Yaw,0),P)));
    else
    {
        Props.Add(Shape(State,TEXT("Cylinder"),P+FVector(0,0,120),{.2,.2,2.4},TEXT("724730")));
        Props.Add(Shape(State,TEXT("Cube"),P+D*37+FVector(0,0,211),{.21,.21,.36},TEXT("ffd478")));
    }
    Glow(State,P+D*37+FVector(0,0,212),{1,.43f,.13f},2160,560);
}

void FDeepView::Sign(ACampState& State,FVector P,double Yaw,const TCHAR* Words)
{
    const FRotator Face(0,Yaw,0);
    auto Board=[&](FVector At,FVector Size,const TCHAR* Hue)
    {
        Props.Add(Shape(State,TEXT("Cube"),P+Face.RotateVector(At),Size,Hue,Face));
    };
    Board({0,0,95},{.18,.18,1.9},TEXT("634029"));
    Board({11,0,150},{.1,2.1,.6},TEXT("69422a"));
    Board({16.5,0,150},{.025,2.,.49},TEXT("174743"));
    auto* Letters=NewObject<UTextRenderComponent>(&State);
    Letters->SetWorldLocationAndRotation(P+Face.RotateVector(FVector(19,0,150)),Face);
    Letters->SetHorizontalAlignment(EHorizTextAligment::EHTA_Center);
    Letters->SetVerticalAlignment(EVerticalTextAligment::EVRTA_TextCenter);
    Letters->SetWorldSize(22);
    Letters->SetTextRenderColor(FColor(255,229,163));
    Letters->SetText(FText::FromString(Words));
    Letters->SetCastShadow(false);
    Letters->RegisterComponent();
    Props.Add(Letters);
}

void FDeepView::Tangle(ACampState& State,int32 Index,FVector At,double Yaw,double Wide)
{
    FRandomStream R(411+Index);
    const FRotator Face(0,Yaw,0);
    // Crossed canes with a few thorn balls caught in them.
    for (int32 I=0;I<15;++I)
    {
        const FVector P=At+Face.RotateVector(FVector(R.FRandRange(-26,26),Wide*(I/14.-.5),R.FRandRange(48,118)));
        auto* Cane=Shape(State,TEXT("Cylinder"),P,{.17,.17,R.FRandRange(1.7,2.7)},I%3?TEXT("6b4a2e"):TEXT("7d6238"),
            FRotator(R.FRandRange(-20,20),Yaw,R.FRandRange(28,62)*(I%2?1.:-1.)));
        Knots[Index].Add(Cane);
    }
    for (int32 I=0;I<9;++I)
    {
        const FVector P=At+Face.RotateVector(FVector(R.FRandRange(-24,24),Wide*((I+.5)/9.-.5),R.FRandRange(0,26)));
        const double K=R.FRandRange(.95,1.4);
        Knots[Index].Add(Piece(State,I%2?TEXT("bush_wild"):TEXT("ThornDry"),
            FTransform(FRotator(0,R.FRandRange(0,360),0),P,FVector(K)),TEXT("Sphere"),TEXT("3f5a2d")));
    }
}

void FDeepView::Begin(ACampState& State)
{
    auto* Floor=Block(State,TEXT("DeepFloor"),TEXT("Cube"),There(0,DeepWood::MidY,-60),
        {DeepWood::HalfX*.02+8.,DeepWood::HalfY*.02+8.,1.2});
    Floor->SetCollisionResponseToChannel(ECC_Camera,ECR_Block);
    Hedge=Solid(State,TEXT("DeepHedge"),TEXT("Cube"),false);
    // Cover never blocks the camera. It is low enough to look over instead.
    Stones=Solid(State,TEXT("DeepStones"),TEXT("Cylinder"),false);
    for (int32 I=0;I<DeepWood::Stops;++I)
    {
        Bars[I]=Block(State,FName(*FString::Printf(TEXT("DeepBriar_%d"),I)),TEXT("Cube"),There(0,DeepWood::MidY,-900),{.6,3.8,4});
        Bars[I]->SetCollisionEnabled(ECollisionEnabled::NoCollision);
    }
    // The marker at the end of the old path stands in the wood you already know.
    const FVector G=There(DeepWood::GateX,DeepWood::GateY);
    for (int32 I=0;I<2;++I)
    {
        auto* Stone=Block(State,FName(*FString::Printf(TEXT("DeepGate_%d"),I)),TEXT("Cylinder"),
            G+FVector(70,I?212.:-212.,159),{1.3,1.3,3.18});
        Stone->SetCollisionResponseToChannel(ECC_Camera,ECR_Block);
    }
    if (!Visible(State)) return;
    Shown=true;
    if (auto* Surface=Shader(TEXT("M_WhisperFloor")))
    {
        Floor->SetHiddenInGame(false);
        Floor->SetMaterial(0,Surface);
    }
    else Shape(State,TEXT("Cube"),There(0,DeepWood::MidY,-60),{DeepWood::HalfX*.02+8.,DeepWood::HalfY*.02+8.,1.2},TEXT("3c5b43"));
    auto* Canopy=Shader(TEXT("M_TrailCanopy"));
    auto Take=[&](const TCHAR* Name,int Range,bool Shadow,UMaterialInterface* Parent=nullptr)
    {
        auto* M=Bed(State,Name,Range,Shadow,Parent);
        if (M) Beds.Add(M);
        return M;
    };
    Tree[0]=Take(TEXT("forest_spruce"),8300,true,Canopy);
    Tree[1]=Take(TEXT("forest_fir"),7940,true,Canopy);
    Tree[2]=Take(TEXT("forest_young_fir"),6450,true,Canopy);
    Bluff=Take(TEXT("rock_stack"),7700,true);
    Rock=Take(TEXT("rock_slate"),5700,true);
    Shrub=Take(TEXT("bush_wild"),4600,true);
    Grass=Take(TEXT("Grass"),2420,false);
    Bents=Take(TEXT("Bents"),3300,false);
    Fern=Take(TEXT("Sorrel"),2350,false);
    Leaf=Take(TEXT("LeafLitter"),2220,false);
    Violet=Take(TEXT("Violets"),2150,false);
    Gravel=Take(TEXT("Shingle"),2100,false);
    auto Ground=[&](const TCHAR* Name)->FGrove*
    {
        auto* Surface=Shader(Name);
        if (!Surface) return nullptr;
        auto* M=NewObject<FGrove>(&State);
        M->SetStaticMesh(LoadObject<UStaticMesh>(nullptr,TEXT("/Engine/BasicShapes/Plane.Plane")));
        M->SetMaterial(0,Surface);
        M->SetCollisionProfileName(TEXT("NoCollision"));
        M->SetCanEverAffectNavigation(false);
        M->SetCastShadow(false);
        M->RegisterComponent();
        Beds.Add(M);
        return M;
    };
    Trail=Ground(TEXT("M_DeepPath"));
    Mud=Ground(TEXT("M_DeepMud"));
    for (int32 I=0;I<2;++I)
    {
        const FVector P=G+FVector(70,I?212.:-212.,0);
        const FRotator Lean(0,0,I?9.:-10.);
        if (Model(TEXT("rock_crag"))) Piece(State,TEXT("rock_crag"),FTransform(Lean,P-FVector(0,0,28),FVector(1.,1.,I?2.3:2.1)));
        else Shape(State,TEXT("Cube"),P+FVector(0,0,145),{1.2,1.2,3.4},TEXT("655d54"),Lean);
    }
    Lamp(State,G+FVector(-60,-262,0),135);
    // In front of the stone, and low enough to read under the last trail lamp.
    Sign(State,G+FVector(-125,205,-55),180,TEXT("Deep Wood"));
    Props.Reset();
    Tangle(State,DeepWood::Stops,G+FVector(80,0,0),0,330);
}

void FDeepView::Clear()
{
    if (Hedge) Hedge->ClearInstances();
    if (Stones) Stones->ClearInstances();
    for (auto* M:Beds) M->ClearInstances();
    for (auto* Part:Props) if (IsValid(Part)) Part->DestroyComponent();
    Props.Reset();
    Flames.Reset();
    for (auto& Patch:Fruit) Patch.Reset();
    Fire=nullptr;
    for (int32 I=0;I<DeepWood::Stops;++I)
    {
        Bars[I]->SetCollisionEnabled(ECollisionEnabled::NoCollision);
        for (auto* Part:Knots[I]) if (IsValid(Part)) Part->DestroyComponent();
        Knots[I].Reset();
        Shut[I]=0;
    }
}

void FDeepView::Grow(ACampState& State,const DeepWood::Map& M)
{
    TArray<FTransform> Posts,Rocks;
    for (const auto& W:M.Walls)
        Posts.Add(FTransform(FRotator(0,FMath::RadiansToDegrees(W.Yaw),0),There(W.At.X,W.At.Y,250),{1.4,.6,5.}));
    for (const auto& R:M.Rocks)
        Rocks.Add(FTransform(FRotator::ZeroRotator,There(R.At.X,R.At.Y,110),{1.4*R.Size,1.4*R.Size,2.2}));
    for (const auto& G:M.Glades)
        if (G.Kind==DeepWood::Fire)
        {
            const FVector P=There(G.At.X,G.At.Y);
            Rocks.Add(FTransform(FRotator::ZeroRotator,P+FVector(0,0,45),{1.8,1.8,.9}));
            CAMP_LOG(Display,TEXT("REST_STOP %.0f %.0f"),P.X,P.Y);
            // The cooking pot is solid too.
            Rocks.Add(FTransform(FRotator::ZeroRotator,RestStop::Pot(P)+FVector(0,0,45),{.6,.6,.9}));
            for (double Turn:Benches)
                Posts.Add(FTransform(FRotator(0,Turn+90,0),P+FRotator(0,Turn,0).Vector()*265+FVector(0,0,23),{1.4,.44,.46}));
        }
    Hedge->AddInstances(Posts,false,true);
    Stones->AddInstances(Rocks,false,true);
    for (int32 I=0;I<DeepWood::Stops-1;++I)
    {
        if (!DeepWood::Fight(M.Glades[I].Kind)) continue;
        const auto B=M.Briar(I);
        Bars[I]->SetWorldLocationAndRotation(There(B.At.X,B.At.Y,200),FRotator(0,FMath::RadiansToDegrees(B.Yaw),0));
        if (Shown) Tangle(State,I,There(B.At.X,B.At.Y),FMath::RadiansToDegrees(B.Yaw),350);
    }
    if (Shown) Decorate(State,M);
}

void FDeepView::Decorate(ACampState& State,const DeepWood::Map& M)
{
    FRandomStream R(State.Deep.Seed);
    FPlanting Plants;
    // The hedge itself: low, dense and easy to read as the edge of the trail.
    for (int32 I=0;I<int32(M.Walls.size());++I)
    {
        const auto& W=M.Walls[I];
        const FVector P=There(W.At.X+R.FRandRange(-18,18),W.At.Y+R.FRandRange(-18,18));
        if (I%2==0) Plants.Put(Shrub,P,R.FRandRange(0,360),R.FRandRange(1.05,1.6),R.FRandRange(1.,1.35));
        else if (I%7==1) Plants.Put(Rock,P-FVector(0,0,8),R.FRandRange(0,360),R.FRandRange(.6,.95));
        else Plants.Put(Fern,P,R.FRandRange(0,360),R.FRandRange(1.8,2.6));
    }
    const int32 Wide=int32(DeepWood::HalfX/430.),Long=int32(DeepWood::HalfY/430.);
    for (int32 I=-Wide;I<=Wide;++I)
        for (int32 J=-Long;J<=Long;++J)
        {
            const double X=I*430.+R.FRandRange(-150,150),Y=DeepWood::MidY+J*430.+R.FRandRange(-150,150);
            const int32 Kind=R.RandRange(0,6)%3;
            const double K=R.FRandRange(1.,2.),A=R.FRandRange(0,360),Odd=R.FRand();
            const double Edge=M.Margin({X,Y});
            // Wide firs stand back so their branches stay out of the view.
            if (Edge<150.+K*130. || Edge>2300. || Odd<.1) continue;
            const FVector P=There(X,Y);
            if (Odd<.2) { Plants.Put(Bluff,P-FVector(0,0,24),A,1.4*K); continue; }
            if (Tree[Kind]) Plants.Put(Tree[Kind],P-FVector(0,0,13),A,K,1.22);
            else if (Edge<900.)
            {
                Props.Add(Shape(State,TEXT("Cylinder"),P+FVector(0,0,226),{K*.48,K*.48,4.6},TEXT("574436")));
                Props.Add(Shape(State,TEXT("Cone"),P+FVector(0,0,496),{3.1*K,3.1*K,8.8},TEXT("184537")));
            }
            if (Odd<.6) Plants.Put(Shrub,P+FVector(70,-55,0),A,K*.8);
        }
    const int32 Across=int32(DeepWood::HalfX/125.),Down=int32(DeepWood::HalfY/125.);
    for (int32 I=-Across;I<=Across;++I)
        for (int32 J=-Down;J<=Down;++J)
        {
            const double X=I*125.+R.FRandRange(-46,46),Y=DeepWood::MidY+J*125.+R.FRandRange(-46,46);
            const double A=R.FRandRange(0,360),K=R.FRandRange(.67,1.52),Pick=R.FRand();
            const double Edge=M.Margin({X,Y});
            if (Edge>620.) continue;
            const FVector P=There(X,Y);
            // Trodden down the middle, softer toward the trees.
            if (Edge<-70.)
            {
                if (Pick<.13) Plants.Put(Gravel,P,A,K*.84);
                else if (Pick<.32) Plants.Put(Leaf,P,A,K);
                else if (Pick<.38) Plants.Put(Grass,P,A,K*.95,.6);
                continue;
            }
            Plants.Put(Grass,P,A,K*1.29,.85);
            if (Pick<.45) Plants.Put(Bents,P,A,K*1.34,.7);
            else if (Pick<.68) Plants.Put(Fern,P,A,K*1.5);
            else if (Pick<.78) Plants.Put(Violet,P,A,K*1.37);
        }
    for (const auto& Stone:M.Rocks)
    {
        const FVector P=There(Stone.At.X,Stone.At.Y,-20);
        if (Bluff) Plants.Put(Bluff,P,R.FRandRange(0,360),1.05*Stone.Size,.6);
        else Props.Add(Shape(State,TEXT("Cube"),P+FVector(0,0,120),{1.2,1.2,2.3},TEXT("655d54"),FRotator(0,33,5)));
    }
    // Bare earth where feet have been: all along the trail and in the open.
    auto Worn=[&](FGrove* Patch,double X,double Y,double Size,double Up=.8)
    {
        Plants.Put(Patch,There(X,Y,Up),0,Size*.01);
    };
    for (double X=M.Glades.front().At.X-300.;X<M.Glades.back().At.X;X+=140.) Worn(Trail,X,M.Path(X),430.);
    for (const auto& G:M.Glades) Worn(Trail,G.At.X,G.At.Y,G.Radius*1.75);
    for (const auto& K:M.Pockets)
    {
        const auto& From=M.Glades[K.From].At;
        const double Way=K.At.Y>From.Y?1.:-1.;
        for (double Y=0;Y<FMath::Abs(K.At.Y-From.Y);Y+=140.) Worn(Trail,From.X,From.Y+Way*Y,310.);
    }
    Worn(Trail,M.Glades.back().At.X+DeepWay::Out-90.,M.Glades.back().At.Y,520.);
    Landmarks(State,M,R,Plants);
    Plants.Finish();
    if (auto* Mist=Shader(TEXT("M_WhisperMist")))
        for (double X=DeepWood::First;X<9400;X+=900.)
        {
            // The faded lower rim rests on the ground. Any deeper and the mist
            // ends in a hard line where the sheet meets the floor.
            auto* Veil=Shape(State,TEXT("Plane"),There(X,M.Path(X)+R.FRandRange(-700,700),146),{26,2.9,1},TEXT("83999d"),
                FRotator(0,R.FRandRange(-62,62)+79,89),false);
            Veil->SetMaterial(0,Mist);
            Veil->SetCullDistance(4700);
            Props.Add(Veil);
        }

    // Lamps mark the way on, always on the same side of the trail.
    for (int32 I=0;I+1<DeepWood::Stops;++I)
    {
        const double X=(M.Glades[I].At.X+M.Glades[I+1].At.X)*.5;
        Lamp(State,There(X,M.Path(X)-DeepWood::Lane-78.),90.+FMath::RadiansToDegrees(FMath::Atan(M.Slope(X))));
    }
    const auto &A=M.Glades.front().At,&Z=M.Glades.back().At;
    // Off to the side, so it is not the first thing in front of the camera.
    Sign(State,There(A.X-290.,A.Y-255.),35,TEXT("Whisperwood"));
    Sign(State,There(Z.X+DeepWay::Out+70.,Z.Y),180,TEXT("Hazelett Village"));
    Lamp(State,There(Z.X+DeepWay::Out+20.,Z.Y-190.),135);
    if (Model(TEXT("Roots")))
        for (int32 I=0;I<5;++I)
        {
            const double Turn=I*1.2566+.5;
            Props.Add(Piece(State,TEXT("Roots"),FTransform(FRotator(0,I*70,0),
                There(Z.X+FMath::Cos(Turn)*790.,Z.Y+FMath::Sin(Turn)*790.),FVector(1.3))));
        }

    for (const auto& G:M.Glades)
    {
        if (G.Kind!=DeepWood::Fire) continue;
        Hearth=There(G.At.X,G.At.Y);
        if (Model(TEXT("hearth_pit_2_ring"))) Props.Add(Piece(State,TEXT("hearth_pit_2_ring"),FTransform(Hearth)));
        else
            for (int32 I=0;I<12;++I)
                Props.Add(Shape(State,TEXT("Sphere"),Hearth+FRotator(0,I*30,0).Vector()*80,{.4,.4,.45},TEXT("796b5c")));
        for (double Around:Benches)
        {
            const FRotator Turn(0,Around,0);
            const FVector P=Hearth+Turn.Vector()*265;
            if (Model(TEXT("log_bench"))) Props.Add(Piece(State,TEXT("log_bench"),FTransform(FRotator(0,Turn.Yaw+90,0),P)));
            else Props.Add(Shape(State,TEXT("Cylinder"),P+FVector(0,0,22),{.42,.42,1.7},TEXT("6d4a30"),FRotator(0,Turn.Yaw+90,90)));
        }
        if (Model(TEXT("firewood_stack")))
            Props.Add(Piece(State,TEXT("firewood_stack"),FTransform(FRotator(0,200,0),Hearth+FVector(-85,392,0))));
        RestStop::Furnish(State,Hearth,Props);
        auto* Blaze=Shader(TEXT("M_Ember"));
        for (int32 I=0;I<17;++I)
        {
            const double High=R.FRandRange(28,56)+(I<5?22:0),W=R.FRandRange(.138,.29);
            auto* Tongue=Shape(State,TEXT("Cone"),Hearth+FRotator(0,I*137,0).Vector()*(I<5?11:32)+FVector(0,0,21+High*.5),
                {W,W,High*.01},I%2?TEXT("ff771b"):TEXT("ffba2d"),FRotator(R.FRandRange(-12,16),I*137,0),false);
            if (Blaze) Tongue->SetMaterial(0,Blaze);
            Tongue->SetVisibility(false);
            Props.Add(Tongue);
            Flames.Add(Tongue);
        }
        Fire=Glow(State,Hearth+FVector(0,0,105),{1,.42f,.12f},0,1150);
    }
    for (int32 I=0;I<2 && I<int32(M.Pockets.size());++I)
    {
        const auto& K=M.Pockets[I];
        for (int32 N=0;N<3;++N)
        {
            const FVector P=There(K.At.X,K.At.Y)+FRotator(0,N*120+20,0).Vector()*62;
            Props.Add(Piece(State,TEXT("bush_wild"),FTransform(FRotator(0,N*75,0),P,FVector(.85)),TEXT("Sphere"),TEXT("37582f")));
            for (int32 B=0;B<9;++B)
            {
                const FVector At=P+FRotator(R.FRandRange(10,70),R.FRandRange(0,360),0).Vector()*R.FRandRange(38,55);
                auto* Berry=Shape(State,TEXT("Sphere"),At+FVector(0,0,12),FVector(.075),B%3?TEXT("a32447"):TEXT("4a3a8f"),FRotator::ZeroRotator,false);
                Props.Add(Berry);
                Fruit[I].Add(Berry);
            }
        }
        Glow(State,There(K.At.X,K.At.Y,140),{.55f,.9f,.62f},900,520);
    }
}

// Something to know each clearing by. All of it stays at the edges or flat on
// the ground, and none of it can be bumped into.
void FDeepView::Landmarks(ACampState& State,const DeepWood::Map& M,FRandomStream& R,FPlanting& Plants)
{
    auto Glowcaps=[&](FVector P,int32 Count)
    {
        for (int32 I=0;I<Count;++I)
        {
            const FVector At=P+FRotator(0,R.FRandRange(0,360),0).Vector()*R.FRandRange(0,58);
            const double High=R.FRandRange(14,44),Cap=High*.0125;
            Props.Add(Shape(State,TEXT("Cylinder"),At+FVector(0,0,High*.5),{.045,.045,High*.01},TEXT("d6dcc0"),FRotator::ZeroRotator,false));
            Props.Add(Shape(State,TEXT("Sphere"),At+FVector(0,0,High),{Cap,Cap,Cap*.55},I%3?TEXT("63d9c8"):TEXT("a2f0d4"),FRotator::ZeroRotator,false));
        }
        Glow(State,P+FVector(0,0,62),{.16f,.86f,.72f},1300,420);
    };
    for (int32 I=0;I<DeepWood::Stops;++I)
    {
        const auto& G=M.Glades[I];
        const FVector P=There(G.At.X,G.At.Y);
        auto Rim=[&](double Turn,double In) { return P+FRotator(0,Turn,0).Vector()*(G.Radius-In); };
        if (G.Kind==DeepWood::Lights)
            for (double Turn:{62.,118.,241.,299.}) Glowcaps(Rim(Turn+R.FRandRange(-9,9),35),7);
        else if (G.Kind==DeepWood::Tangle)
        {
            Glowcaps(Rim(90,35),6);
            for (double Turn:{50.,74.,108.,132.,228.,252.,288.,312.})
                Plants.Put(Shrub,Rim(Turn,15),R.FRandRange(0,360),R.FRandRange(1.7,2.2),1.25);
        }
        else if (G.Kind==DeepWood::Tusks || G.Kind==DeepWood::Herd)
        {
            // Mud where a Mossback has been rolling.
            const int32 Pools=G.Kind==DeepWood::Herd?3:1;
            for (int32 N=0;N<Pools;++N)
            {
                const FVector At=P+FRotator(0,N*120+40,0).Vector()*(Pools>1?G.Radius*.34:0.);
                Plants.Put(Mud,At+FVector(0,0,1.7),0,Pools>1?4.6:6.4);
            }
            for (double Turn:{70.,250.}) Plants.Put(Bluff,Rim(Turn,-190)-FVector(0,0,24),R.FRandRange(0,360),1.9);
        }
        if (G.Kind!=DeepWood::Briars && G.Kind!=DeepWood::Herd) continue;
        // A woven ring around each burrow, with the canes leaning outward.
        const auto Full=DeepWood::Make(uint32(State.Deep.Seed),State.Deep.Level);
        for (const auto& F:Full.Foes)
        {
            if (F.Stop!=I || F.Kind!=DeepWood::Thornling) continue;
            for (int32 N=0;N<13;++N)
            {
                const FRotator Around(0,N*27.7,0);
                Props.Add(Shape(State,TEXT("Cylinder"),There(F.At.X,F.At.Y,13)+Around.Vector()*82,
                    {.07,.07,R.FRandRange(.55,.95)},N%3?TEXT("5a4029"):TEXT("76592f"),
                    FRotator(R.FRandRange(-22,-6),Around.Yaw,R.FRandRange(48,74)*(N%2?1.:-1.)),false));
            }
        }
    }
}

void FDeepView::Update(ACampState& State,float Dt)
{
    const auto& Run=State.Deep;
    const int32 Want=Run.Level?Run.Seed:0;
    if (Want!=Grown)
    {
        const double Began=FPlatformTime::Seconds();
        Clear();
        Grown=Want;
        if (Want)
        {
            const auto& M=Run.Map();
            Grow(State,M);
            for (int32 I=0;I<DeepWood::Stops-1;++I) Shut[I]=DeepWood::Fight(M.Glades[I].Kind) && !Run.Won(I);
        }
        CAMP_LOG(Display,TEXT("DEEP_GROWN seed=%d posts=%d took=%.2f"),Want,Hedge->GetInstanceCount(),FPlatformTime::Seconds()-Began);
    }
    if (Want)
        for (int32 I=0;I<DeepWood::Stops-1;++I)
        {
            const bool Closed=DeepWood::Fight(Run.Map().Glades[I].Kind) && !Run.Won(I);
            const auto Now=Closed?ECollisionEnabled::QueryAndPhysics:ECollisionEnabled::NoCollision;
            if (Bars[I]->GetCollisionEnabled()!=Now) Bars[I]->SetCollisionEnabled(Now);
        }
    if (!Shown || !State.bWoodView) return;
    for (int32 I=0;I<=DeepWood::Stops;++I)
    {
        if (Knots[I].IsEmpty()) continue;
        const bool Closed=I==DeepWood::Stops?!State.DeepOpen():DeepWood::Fight(Run.Map().Glades[I].Kind) && !Run.Won(I);
        const float Before=Shut[I];
        Shut[I]=FMath::FInterpConstantTo(Shut[I],Closed?1.f:0.f,Dt,.8f);
        if (Shut[I]==Before && Shut[I]>0 && Shut[I]<1) continue;
        // Sink into the ground instead of vanishing.
        for (auto* Part:Knots[I])
        {
            const bool Up=Shut[I]>.01f;
            if (Part->IsVisible()!=Up) Part->SetVisibility(Up);
            if (Shut[I]!=Before) Part->AddWorldOffset(FVector(0,0,(Shut[I]-Before)*210.));
        }
    }
    if (!Want) return;
    const double T=State.StageTime();
    for (int32 I=0;I<Flames.Num();++I)
    {
        if (Flames[I]->IsVisible()!=Run.Lit) Flames[I]->SetVisibility(Run.Lit);
        if (Run.Lit) Flames[I]->SetWorldRotation(FRotator(8.*FMath::Sin(T*3.1+I),I*137.,7.*FMath::Sin(T*4.3+I*2)));
    }
    if (Fire) Fire->SetIntensity(Run.Lit?3410.f+260.f*float(FMath::Sin(7.7*T)+.6*FMath::Sin(12.4*T)):0.f);
    for (int32 I=0;I<2;++I)
        for (auto* Berry:Fruit[I])
            if (Berry->IsVisible()==bool(Run.Picked & (1<<I))) Berry->SetVisibility(!(Run.Picked & (1<<I)));
}

void ACampState::UpdateDeep(float Dt)
{
    const auto* Host=GetWorld()->GetAuthGameMode<ACampMode>();
    if (Host && Host->bTitle) return;
    if (!DeepScene)
    {
        DeepScene=MakeShared<FDeepView>();
        DeepScene->Begin(*this);
    }
    DeepScene->Update(*this,Dt);
    auto* PC=GetWorld()->GetFirstPlayerController();
    const auto* Local=PC && PC->IsLocalController()?Cast<ACamper>(PC->GetPawn()):nullptr;
    const bool Under=Local && Local->InDeep();
    if (Under==bDeepView) return;
    bDeepView=Under;
    ForestLight(bWoodView);
}

void ACampHUD::DrawDeep(const ACampState& State,const ACamper& Local)
{
    const auto& Run=State.Deep;
    const float W=Canvas->SizeX,H=Canvas->SizeY;
    const float Scale=FMath::Clamp(FMath::Min(W/1120.f,H/630.f),.82f,1.4f);
    const FLinearColor Ink(.004f,.018f,.021f,.9f),Gold(1.f,.72f,.3f);
    const uint8 Use=Local.DeepUse();
    if (Use && !Local.Blade.Down() && !Local.Blade.Helping)
    {
        const FString Line=Use==DeepWay::Enter?FString::Printf(TEXT("Into the Deep Wood    Level %d"),
                Run.Level?Run.Level:Local.DeepLevel()):
            Use==DeepWay::Leave?FString(TEXT("Back to the Whisperwood")):
            Use==DeepWay::Rest?FString(Run.Lit?TEXT("Rest by the fire"):TEXT("Light the fire")):
            Use==DeepWay::Pick?FString(TEXT("Pick the berries")):FString(TEXT("Home to Hazelett Village"));
        float TW,TH;
        auto* Font=GEngine->GetSmallFont();
        GetTextSize(Line,TW,TH,Font,1.3f*Scale);
        const float CX=W*.5f,CY=H-90*Scale,Half=TW*.5f+38*Scale;
        DrawRect(Ink,CX-Half,CY-22*Scale,2*Half,44*Scale);
        DrawRect(Gold,CX-Half+13*Scale,CY-13*Scale,26*Scale,26*Scale);
        DrawText(TEXT("E"),Ink,CX-Half+21*Scale,CY-TH*.5f,Font,1.3f*Scale);
        DrawText(Line,Gold,CX-Half+52*Scale,CY-TH*.5f,Font,1.3f*Scale);
        if (Use==DeepWay::Enter)
        {
            // How ready you are, and the choice while nobody has gone in yet.
            TArray<TPair<FString,FLinearColor>,TInlineAllocator<2>> Rows;
            const FLinearColor Cream(1.f,.93f,.78f);
            if (State.Story.HasHunt())
            {
                const auto& Hunter=State.Story.Hunt.For(Local.Slot);
                Rows.Emplace(FString::Printf(TEXT("Your sword is level %d and your trail vest is level %d"),Hunter.Edge+1,Hunter.Vest+1),Cream);
            }
            if (!Run.Level && Run.Hardest()>1)
            {
                const int32 Pick=Local.DeepLevel();
                Rows.Emplace(Pick==Run.Hardest()?TEXT("1    Easier"):Pick==1?TEXT("2    Harder"):TEXT("1    Easier        2    Harder"),Gold);
            }
            float Up=CY-22*Scale;
            for (int32 I=Rows.Num()-1;I>=0;--I)
            {
                float RW,RH;
                GetTextSize(Rows[I].Key,RW,RH,Font,1.08f*Scale);
                Up-=RH+12*Scale;
                DrawRect(Ink,CX-RW*.5f-16*Scale,Up,RW+32*Scale,RH+9*Scale);
                DrawText(Rows[I].Key,Rows[I].Value,CX-RW*.5f,Up+4.5f*Scale,Font,1.08f*Scale);
            }
        }
    }
    if (!Local.InDeep() || !Run.Level) return;

    // Point at the next clearing that still has something in it.
    const auto& M=Run.Map();
    int32 Won=0,Fights=0,Next=INDEX_NONE;
    const FVector P=Local.GetActorLocation();
    for (int32 I=0;I<DeepWood::Stops;++I)
    {
        const auto Kind=M.Glades[I].Kind;
        if (DeepWood::Fight(Kind)) { ++Fights; Won+=Run.Won(I); }
        const bool Todo=Kind==DeepWood::Fire?!Run.Lit:DeepWood::Fight(Kind) && !Run.Won(I);
        if (Todo && Next==INDEX_NONE) Next=I;
    }
    static const TCHAR* Names[]={TEXT("the trail"),TEXT("Thornling nest"),TEXT("Wisp hollow"),TEXT("Mossback ground"),
        TEXT("a cold campfire"),TEXT("the thicket"),TEXT("the wallow"),TEXT("the Old Stump")};
    const auto& Z=M.Glades.back().At;
    const FVector Goal=Next==INDEX_NONE?FDeepRun::Point({Z.X+DeepWay::Out,Z.Y}):FDeepRun::Point(M.Glades[Next].At);
    // Nobody gives the Old Stump away before it stands up.
    const bool Asleep=State.Pack.ContainsByPredicate([](const FThorn& T){ return T.Wild() && T.Buried(); });
    const FString Where=Next==INDEX_NONE?TEXT("the way home"):Next==DeepWood::Stops-1 && Asleep?
        TEXT("a quiet clearing"):Names[M.Glades[Next].Kind];
    const float Wide=262*Scale,Tall=74*Scale,Px=W-Wide-16,Py=16;
    DrawRect(Ink,Px,Py,Wide,Tall);
    DrawRect(Gold,Px,Py,3*Scale,Tall);
    auto* Font=GEngine->GetSmallFont();
    DrawText(FString::Printf(TEXT("THE DEEP WOOD    LEVEL %d"),Run.Level),Gold,Px+14*Scale,Py+8*Scale,Font,1.05f*Scale);
    DrawText(FString::Printf(TEXT("Next: %s    %d m"),*Where,FMath::RoundToInt32(FVector::Dist2D(Goal,P)*.01)),
        FLinearColor(1.f,.93f,.78f),Px+14*Scale,Py+29*Scale,Font,1.05f*Scale);
    for (int32 I=0;I<Fights;++I)
        DrawRect(I<Won?FLinearColor(.4f,.87f,.67f):FLinearColor(.2f,.22f,.2f),Px+(14+38*I)*Scale,Py+55*Scale,32*Scale,6*Scale);
    // A small arrow keeps the trail's direction clear in the mist.
    const float Turn=FMath::UnwindDegrees(float((Goal-P).Rotation().Yaw-PlayerOwner->GetControlRotation().Yaw));
    const FVector2D Dir=FVector2D(0,-1).GetRotated(Turn),Side(-Dir.Y,Dir.X),Pivot(Px+Wide-24*Scale,Py+24*Scale);
    for (int S:{-1,1})
    {
        const auto Tip=Pivot+Dir*11.*Scale,Wing=Pivot-Dir*6.*Scale+Side*7.*S*Scale;
        DrawLine(Tip.X,Tip.Y,Wing.X,Wing.Y,Gold,2.5f*Scale);
        DrawLine(Wing.X,Wing.Y,Pivot.X,Pivot.Y,Gold,2.f*Scale);
    }
}
