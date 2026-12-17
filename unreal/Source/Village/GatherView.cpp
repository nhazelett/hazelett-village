#include "Camp.h"
#include "Components/AudioComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/Canvas.h"
#include "Engine/Engine.h"
#include "Engine/StaticMesh.h"
#include "Engine/World.h"
#include "GameFramework/PlayerController.h"
#include "Kismet/GameplayStatics.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "Net/UnrealNetwork.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"
#include "Sound/SoundWaveProcedural.h"

namespace
{
using Mesh=UStaticMeshComponent;
struct FSiteArt
{
    USceneComponent* Pivot=nullptr;
    Mesh* Solid=nullptr;
    TArray<Mesh*> Scars,Logs,Stones;
    float Age=5,Angle=0;
    bool Falling=false;
    int32 Previous=-2;
};
struct FSwingArt
{
    USceneComponent* Handle=nullptr;
    Mesh* Pop=nullptr;
    FVector Start,End;
    float Age=0;
    TArray<Mesh*> Chips;
    FVector Contact;
};
FLinearColor Color(const TCHAR* Hex) {return FLinearColor::FromSRGBColor(FColor::FromHex(Hex));}

// Original mono synthesis. A short noise impulse excites wood or two inharmonic stone partials.
void Knock(UWorld* World,FVector P,bool Wood,bool Heavy,bool Loose)
{
    bool Capture=false;
#if !UE_BUILD_SHIPPING
    int32 TestId=0;
    Capture=FParse::Param(FCommandLine::Get(),TEXT("GatherFilm")) &&
        FParse::Value(FCommandLine::Get(),TEXT("CampTest="),TestId) && TestId>0;
#endif
    if (!Capture && (!World->AllowAudioPlayback() || !World->GetAudioDeviceRaw())) return;
    constexpr int32 Rate=24000;
    const float Duration=Loose?.14f:(Heavy?.56f:.26f);
    auto* Wave=NewObject<USoundWaveProcedural>();
    Wave->SetSampleRate(Rate);
    Wave->NumChannels=1;
    Wave->Duration=Duration;
    Wave->bLooping=false;
    TArray<int16> Data;
    FRandomStream R(301);
    float Low=0;
    const float Hz=Loose?790.f:(Wood?(Heavy?78.f:178.f):(Heavy?143.f:470.f));
    for (int32 I=0;I<int32(Rate*Duration);++I)
    {
        const float T=float(I)/Rate;
        const float Noise=R.FRandRange(-1,1);
        Low+=.21f*(Noise-Low);
        const float A=T*2*PI*Hz;
        const float Body=.53f*FMath::Sin(A)+.22f*FMath::Sin(A*(Wood?1.55f:2.61f));
        const float Mix=(Body+(Wood?Low:Noise)*.48f)*FMath::Exp(-T*5/Duration)
            +Noise*.34f*FMath::Exp(-T*90);
        Data.Add(int16(21000*Mix));
    }
#if !UE_BUILD_SHIPPING
    if (Capture)
    {
        const FString File=FPaths::ProjectSavedDir()/TEXT("Tests")/FString::FromInt(TestId)/
            FString::Printf(TEXT("impact-%lld.pcm"),FMath::RoundToInt(World->GetTimeSeconds()*Rate));
        FFileHelper::SaveArrayToFile(TArrayView<const uint8>(reinterpret_cast<const uint8*>(Data.GetData()),Data.Num()*2),*File);
        if (!World->AllowAudioPlayback()) return;
    }
#endif
    Wave->QueueAudio(reinterpret_cast<const uint8*>(Data.GetData()),Data.Num()*2);
    const auto* PC=World->GetFirstPlayerController();
    const double D=PC && PC->GetPawn()?FVector::Dist2D(P,PC->GetPawn()->GetActorLocation()):0;
    if (auto* Voice=UGameplayStatics::SpawnSoundAtLocation(World,Wave,P,FRotator::ZeroRotator,
        float(.85*FMath::Clamp(1.-D/1800.,0.,1.)))) Voice->FadeOut(Duration,0.f);
}
}

struct FClearingView
{
    ACampState* Owner;
    UStaticMesh* Cylinder=LoadObject<UStaticMesh>(nullptr,TEXT("/Engine/BasicShapes/Cylinder.Cylinder"));
    UStaticMesh* Cube=LoadObject<UStaticMesh>(nullptr,TEXT("/Engine/BasicShapes/Cube.Cube"));
    UStaticMesh* Cone=LoadObject<UStaticMesh>(nullptr,TEXT("/Engine/BasicShapes/Cone.Cone"));
    UStaticMesh* Sphere=LoadObject<UStaticMesh>(nullptr,TEXT("/Engine/BasicShapes/Sphere.Sphere"));
    TArray<FSiteArt> Art;
    TArray<FSwingArt> Swings;
    TMap<FString,TWeakObjectPtr<UMaterialInstanceDynamic>> Colors;
    explicit FClearingView(ACampState* InOwner):Owner(InOwner){}
    USceneComponent* Pivot(FVector P,double Angle,float Scale=1)
    {
        auto* Root=NewObject<USceneComponent>(Owner);
        Root->SetWorldTransform(FTransform(FRotator(0,Angle,0),P,FVector(Scale)));
        Root->RegisterComponent();
        return Root;
    }
    Mesh* Part(USceneComponent* Root,UStaticMesh* Asset,FVector P,FVector Scale,
        const TCHAR* Tint,FRotator Rot=FRotator::ZeroRotator,int32 SolidIndex=-1)
    {
        const FName Key=SolidIndex<0?NAME_None:FName(*FString::Printf(TEXT("GatherCollision_%d"),SolidIndex));
        auto* M=NewObject<Mesh>(Owner,Key);
        if (Root) M->SetupAttachment(Root);
        M->SetStaticMesh(Asset);
        M->SetRelativeTransform(FTransform(Rot,P,Scale));
        M->SetCollisionProfileName(SolidIndex<0?TEXT("NoCollision"):TEXT("BlockAll"));
        if (SolidIndex>=0)
        {
            M->SetNetAddressable();
            M->SetCollisionResponseToChannel(ECC_Camera,ECR_Ignore);
            M->CanCharacterStepUpOn=ECB_No;
            M->SetHiddenInGame(true);
        }
        else
        {
            auto& Mat=Colors.FindOrAdd(Tint);
            if (!Mat.IsValid())
            {
                Mat=UMaterialInstanceDynamic::Create(LoadObject<UMaterialInterface>(nullptr,
                    TEXT("/Engine/BasicShapes/BasicShapeMaterial.BasicShapeMaterial")),Owner);
                Mat->SetVectorParameterValue(TEXT("Color"),Color(Tint));
            }
            M->SetMaterial(0,Mat.Get());
        }
        M->RegisterComponent();
        return M;
    }
    void Build(const FGatherSite& S,int32 I)
    {
        FSiteArt& A=Art[I];
        if (S.Kind==TEXT("campfire")) return;
        A.Angle=-FMath::RadiansToDegrees(S.Yaw);
        const FVector Base=S.Point;
        auto* Root=A.Pivot=Pivot(Base+FVector(0,0,S.Tree()?34*S.Size:0),A.Angle,S.Size);
        if (S.Tree())
        {
            A.Solid=Part(nullptr,Cylinder,Base+FVector(0,0,121)*S.Size,FVector(.64,.64,2.42)*S.Size,TEXT(""),{},I);
            Part(nullptr,Cylinder,Base+FVector(0,0,16)*S.Size,FVector(.72,.72,.33)*S.Size,TEXT("67422e"));
            Part(nullptr,Cylinder,Base+FVector(0,0,33)*S.Size,FVector(.6,.6,.028)*S.Size,TEXT("e5b070"));
            Part(Root,Cylinder,{0,0,165},{.57,.57,3.35},TEXT("805139"));
            for (int N=0;N<6;++N)
            {
                const FRotator R(0,60*N,0);
                Part(Root,Cylinder,R.Vector()*26+FVector(0,0,130+13.*N),{.115,.115,.78},
                    TEXT("593728"),FRotator(46,R.Yaw,0));
            }
            const double H=1+.11*S.Variant;
            const TCHAR* Needles[]={TEXT("18473e"),TEXT("256050"),TEXT("32765a"),TEXT("4d8960")};
            for (int L=0; L<4; ++L)
            {
                double R=3.46-.54*L;
                Part(Root,Cone,{0,0,(314+82*L)*H},{R,R,(2.9-.24*L)*H},Needles[L]);
                for (int J=0;J<5 && L<3;++J)
                {
                    const double Yaw=L*32+J*72;
                    const FVector Offset=FRotator(0,Yaw,0).Vector()*R*28;
                    Part(Root,Cone,Offset+FVector(0,0,(263+L*82+7*(J%3))*H),
                        {R*.42,R*.44,1.73},Needles[L],FRotator(-17,Yaw,0));
                }
            }
            for (int J=0;J<4;++J)
                A.Scars.Add(Part(Root,Cylinder,{0,0,38+J*5.},{.591,.591,.043},TEXT("e9b375")));
        }
        else if (S.Rock())
        {
            A.Solid=Part(nullptr,Cylinder,Base+FVector(0,0,50)*S.Size,FVector(1.52,1.52,1)*S.Size,TEXT(""),{},I);
            Part(Root,Sphere,{0,0,31},{1.99,1.59,1.48},TEXT("737680"),FRotator(11,8,0));
            Part(Root,Sphere,{11,1,60},{1.38,1.33,.93},TEXT("91949c"));
            Part(Root,Sphere,{-55,32,22},{.94,1.35,.78},TEXT("606674"));
            Part(Root,Sphere,{65,-14,16},{.87,1.15,.82},TEXT("848493"));
            // Trace three irregular seams across the crown. Segments follow its ellipsoid.
            for (int J=0;J<3;++J)
            {
                FVector Last(11,1,106.5);
                for (int K=1;K<=6;++K)
                {
                    const double V=K*.23, U=J*2.094+(K%2?.125:-.065);
                    const FVector End(11+69*FMath::Cos(U)*FMath::Sin(V),1+66.5*FMath::Sin(U)*FMath::Sin(V),60+46.5*FMath::Cos(V));
                    A.Scars.Add(Part(Root,Cube,(Last+End)*.5,{(End-Last).Size()*.01+.018,.046,.044},
                        TEXT("31313b"),(End-Last).Rotation()));
                    Last=End;
                }
            }
        }
        else if (S.Kind==TEXT("crate"))
        {
            for (int J=-1;J<=1;++J)
            {
                for (double Side:{-1.,1.})
                {
                    Part(Root,Cube,{Side*52,0,34+J*21.},{.1,1.66,.19},TEXT("a66b39"));
                    Part(Root,Cube,{0,Side*78,34+J*21.},{1.10,.1,.19},TEXT("bd824a"));
                }
            }
            for (double X:{-52.,52.}) for (double Y:{-78.,78.})
            {
                Part(Root,Cube,{X,Y,37},{.15,.15,.74},TEXT("64432a"));
                Part(Root,Cube,{X,Y,66},{.16,.16,.10},TEXT("39404c"));
            }
            Part(Root,Cube,{0,0,12},{1.1,1.6,.15},TEXT("593928"));
            for (int J=0;J<9;++J)
            {
                const double Height=57.+J/3*22;
                A.Logs.Add(Part(Root,Cylinder,{0,-64.+J%3*22,Height},{.215,.215,1.16},TEXT("cf9355"),FRotator(90,0,0)));
                A.Stones.Add(Part(Root,Sphere,{(J%3-1)*28.,37.+(J%2)*12,Height},{.42,.49,.36},TEXT("8e95a4")));
            }
        }
        else if (S.Wood())
        {
            Part(Root,Cylinder,{0,0,5},{.084,.084,.91},TEXT("9b6334"),FRotator(90,0,0));
            Part(Root,Cylinder,{9,10,6},{.063,.063,.48},TEXT("cb8a46"),FRotator(90,35,0));
        }
        else
        {
            Part(Root,Sphere,{0,0,8},{.44,.34,.25},TEXT("b6bdc5"));
            Part(Root,Sphere,{20,8,5},{.25,.2,.19},TEXT("8993a3"));
        }
    }
    void Sync()
    {
        const auto& Field=Owner->Field;
        if (Art.IsEmpty())
        {
            Art.SetNum(Field.Sites.Num());
            for (int I=0;I<Art.Num();++I) Build(Field.Sites[I],I);
        }
        for (int I=0;I<Art.Num();++I)
        {
            auto& A=Art[I];
            const auto& S=Field.Sites[I];
            if (!A.Pivot) continue;
            for (int N=0;N<A.Logs.Num();++N)
            {
                A.Logs[N]->SetVisibility(N<Field.Wood);
                A.Stones[N]->SetVisibility(N<Field.Stone);
            }
            if (A.Previous==S.Damage) continue;
            A.Previous=S.Damage;
            if (!A.Falling) A.Pivot->SetVisibility(S.Damage>=0,true);
            for (int N=0;N<A.Scars.Num();++N) A.Scars[N]->SetVisibility((S.Rock()?N/6:N)<S.Damage);
            if (A.Solid) A.Solid->SetCollisionEnabled(S.Damage<0?ECollisionEnabled::NoCollision:ECollisionEnabled::QueryOnly);
            if (S.Rock() && S.Damage>=0)
            {
                const double K=S.Size*(1-S.Damage*.075);
                A.Pivot->SetWorldScale3D(FVector(K));
                A.Solid->SetWorldScale3D(FVector(1.52,1.52,1)*K);
            }
        }
    }

    void Impact(int I,FVector P,bool Finish)
    {
        if (!Art.IsValidIndex(I)) return;
        const auto& S=Owner->Field.Sites[I];
        auto& A=Art[I];
        if (!A.Pivot) return;
        A.Age=0;
        A.Falling=Finish && S.Tree();
        if (A.Falling)
        {
            A.Angle=(S.Point-P).Rotation().Yaw;
            A.Pivot->SetVisibility(true,true);
        }
        Knock(Owner->GetWorld(),S.Point,S.Wood(),Finish && S.Rock(),S.Loose());
        auto& F=Swings.AddDefaulted_GetRef();
        F.Start=S.Point+FVector(0,0,S.Loose()?16:78);
        F.End=P;

        if (!S.Loose())
        {
            const FRotator Aim(0,(F.Start-P).Rotation().Yaw,0);
            const double Reach=FMath::Clamp(FVector::Dist2D(P,S.Point)-43-(S.Tree()?21:44)*S.Size,48.,203.);
            const FVector Grip=P+Aim.RotateVector(FVector(43,9,6));
            F.Handle=Pivot(Grip,Aim.Yaw);
            Part(F.Handle,Cylinder,{0,0,(Reach-26)*.5},{.085,.085,(Reach+32)*.01},TEXT("ae7343"));
            Part(F.Handle,Cube,{0,0,Reach},S.Tree()?FVector(.43,.18,.32):FVector(.74,.16,.14),TEXT("3f4858"));
            Part(F.Handle,Cube,{0,0,Reach-6},{.12,.16,.095},TEXT("e6c28d"));
            if (S.Tree()) Part(F.Handle,Cube,{15,0,Reach-1},{.12,.155,.31},TEXT("89919e"));
            F.Contact=Grip+Aim.Vector()*Reach-FVector(0,0,18);
            for (int N=0; N<6; ++N)
            {
                auto* Chip=Part(nullptr,Cube,F.Contact,{.043,.061,.094},S.Tree()?TEXT("eac185"):TEXT("b5becf"));
                Chip->SetVisibility(false);
                F.Chips.Add(Chip);
            }
        }
        if (Finish) F.Pop=Part(nullptr,S.Wood()?Cylinder:Sphere,F.Start,{.25,.25,.37},
            S.Wood()?TEXT("f4b968"):TEXT("bdcbe1"));
    }
    void Tick(float Dt)
    {
        for (int I=0;I<Art.Num();++I)
        {
            auto& A=Art[I];
            if (!A.Pivot || A.Age>=2) continue;
            const auto& S=Owner->Field.Sites[I];
            const double T=A.Age+=Dt;
            if (A.Falling)
            {
                const double K=FMath::Clamp((T-.14)/.96,0.,1.);
                A.Pivot->SetWorldRotation(FRotator(-88*K*K,A.Angle,0));
                if (K>=1)
                {
                    A.Falling=false;
                    Knock(Owner->GetWorld(),S.Point,true,true,false);
                    A.Pivot->SetVisibility(false,true);
                    A.Angle=-FMath::RadiansToDegrees(S.Yaw);
                    A.Pivot->SetWorldRotation(FRotator(0,A.Angle,0));
                    A.Age=5;
                }
            }
            else
            {
                const double K=T<.39 ? FMath::Sin(T*40)*FMath::Exp(-T*8):0.;
                A.Pivot->SetWorldRotation(FRotator(0,A.Angle,(S.Tree()?5:10)*K));
                if (T>=.39) A.Age=5;
            }
        }
        for (int I=Swings.Num()-1;I>=0;--I)
        {
            auto& F=Swings[I];
            const float T=F.Age+=Dt;
            if (F.Handle)
            {
                auto R=F.Handle->GetComponentRotation();
                const float Sweep=FMath::Clamp(T/.2f,0.f,1.f);
                R.Pitch=-17-85*Sweep*Sweep+50*FMath::Clamp((T-.25f)/.37f,0.f,1.f);
                F.Handle->SetWorldRotation(R);
                const double V=FMath::Clamp((T-.19)/.43,0.,1.);
                for (int N=0;N<F.Chips.Num();++N)
                {
                    Mesh* Chip=F.Chips[N];
                    Chip->SetVisibility(V>0);
                    Chip->SetWorldLocation(F.Contact+FRotator(0,N*137.,0).Vector()*(64+N*11)*V+
                        FVector(0,0,V*(194+18*N-376*V)));
                    Chip->SetWorldRotation(FRotator(V*270,N*49+V*451,0));
                }
            }
            if (F.Pop)
            {
                const double K=FMath::Clamp((T-.18)/.44,0.,1.);
                F.Pop->SetWorldLocation(FMath::Lerp(F.Start,F.End,K)+FVector(0,0,95*4*K*(1-K)));
                F.Pop->SetWorldRotation(FRotator(110*K,320*K,0));
            }
            if (T>=.62)
            {
                if (F.Handle)
                {
                    TArray<USceneComponent*> Bits;
                    F.Handle->GetChildrenComponents(false,Bits);
                    for (auto* B:Bits) B->DestroyComponent();
                    F.Handle->DestroyComponent();
                }
                for (Mesh* Chip:F.Chips) Chip->DestroyComponent();
                if (F.Pop) F.Pop->DestroyComponent();
                Swings.RemoveAtSwap(I);
            }
        }
    }
};
ACampState::ACampState()
{
    PrimaryActorTick.bCanEverTick=true;
    PrimaryActorTick.bStartWithTickEnabled=true;
}
void ACampState::GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const
{
    Super::GetLifetimeReplicatedProps(OutLifetimeProps);
    DOREPLIFETIME(ACampState,Field);
    DOREPLIFETIME(ACampState,Kit);
    DOREPLIFETIME(ACampState,Signs);
    DOREPLIFETIME(ACampState,CarvingKit);
    DOREPLIFETIME(ACampState,Buildings);
}
void ACampState::Refresh()
{
    if (Field.Sites.IsEmpty() || (!HasActorBegunPlay() && !IsActorBeginningPlay())) return;
    if (!View) View=MakeShared<FClearingView>(this);
    View->Sync();
}
void ACampState::Tick(float Dt)
{
    Super::Tick(Dt);
    if (View) View->Tick(Dt);
}
void ACampState::Impact_Implementation(int32 Index,int32 PlayerSlot,FVector Origin,bool bFinish)
{
    if (View) View->Impact(Index,Origin,bFinish);
}

void ACamper::GatherPress()
{
    auto* PC=Cast<APlayerController>(GetController());
    auto* GS=GetWorld()->GetGameState<ACampState>();
    if (!Locked.IsEmpty() || !PC || PC->bShowMouseCursor || !GS)
    {
        Locked.Reset();
        return;
    }
    const int I=GS->Field.Nearest(GetActorLocation());
    if (I!=INDEX_NONE)
    {
        Locked=GS->Field.Sites[I].Id;
        NextRequest=0;
    }
}
void ACamper::GatherTick(float Dt)
{
#if !UE_BUILD_SHIPPING
    if (Session.Expected>0 && FParse::Param(FCommandLine::Get(),TEXT("GatherProof"))) GatherProof(Dt);
#endif
    auto* PC=Cast<APlayerController>(GetController());
    auto* GS=GetWorld()->GetGameState<ACampState>();
    if (Locked.IsEmpty()) return;
    const int I=GS?GS->Field.Nearest(GetActorLocation()):INDEX_NONE;
    if (!PC || PC->bShowMouseCursor || I==INDEX_NONE || Locked!=GS->Field.Sites[I].Id)
    {
        Locked.Reset();
        return;
    }
    const double Now=GetWorld()->GetTimeSeconds();
    if (Now>=NextRequest)
    {
        NextRequest=Now+.68;
        ServerGather(Locked);
    }
}
void ACamper::ServerGather_Implementation(const FString& Id)
{
    if (auto* Host=GetWorld()->GetAuthGameMode<ACampMode>()) Host->Gather(this,Id);
}
void ACampHUD::DrawGather(const ACampState& State,const ACamper& Local)
{
    const auto& F=State.Field;
    const int Cell=FClearing::Cell(Local.GetActorLocation());
    if (!F.Areas.IsValidIndex(Cell)) return;
    const float W=Canvas->SizeX,H=Canvas->SizeY;
    const FLinearColor Ink(.012,.032,.027,.91),Gold=Color(TEXT("ffd48a"));
    const float X=W-230;
    DrawRect(Ink,X,16,214,60);
    DrawRect(Gold,X,16,3,60);
    DrawText(F.Areas[Cell],Gold,X+15,22,GEngine->GetSmallFont(),1.04f);
    DrawText(FString::Printf(TEXT("Wood   %d      Stone   %d"),F.Wood,F.Stone),FLinearColor::White,X+15,46,GEngine->GetSmallFont(),1.13f);
    DrawBuilder(State,Local);
    if (Local.Builder.Active || Local.Builder.DoorId || Local.Builder.Until>GetWorld()->GetTimeSeconds()) return;
    const int Index=F.Nearest(Local.GetActorLocation());
    const FGatherSite* S=Index>=0?&F.Sites[Index]:nullptr;
    FString Label=TEXT("E   Gather       B   Build");
    const bool Active=!Local.Locked.IsEmpty();
    if (S)
    {
        const TCHAR* Action=S->Tree()?TEXT("Chop pine"):S->Rock()?TEXT("Mine boulder"):
            S->Wood()?TEXT("Pick up stick"):TEXT("Pick up stone");
        Label=Active?TEXT("E   Stop gathering"):FString::Printf(TEXT("E   /   Left click     %s"),Action);
    }
    float Width,Height;
    GetTextSize(Label,Width,Height,GEngine->GetSmallFont(),1.12f);
    DrawRect(Ink,(W-Width)/2-18,H-66,Width+36,39);
    DrawText(Label,S?Gold:FLinearColor::White,(W-Width)/2,H-56,GEngine->GetSmallFont(),1.12f);
    if (S && !S->Loose())
    {
        const float Step=(Width+36)/S->Strength();
        for (int J=0;J<S->Strength();++J)
            DrawRect(J<S->Damage?Gold:FLinearColor(.19,.27,.25),(W-Width)/2-18+J*Step,H-30,Step-2,4);
    }
}
