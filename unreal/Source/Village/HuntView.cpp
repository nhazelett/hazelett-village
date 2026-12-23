#include "Camp.h"
#include "CampScenery.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Components/StaticMeshComponent.h"
#include "Components/AudioComponent.h"
#include "Components/PointLightComponent.h"
#include "Components/PoseableMeshComponent.h"
#include "Components/SkeletalMeshComponent.h"
#include "GameFramework/PlayerController.h"

void FHuntScene::Edge(ACampState& State)
{
    using namespace CampScenery;
    const auto& S=State.Story;
    const auto At=FVillagePlan::Get().Border;
    if (Runes.IsEmpty())
    {
        // Wren's runes are set into the foot of her sign, off the road.
        const FVector Slab=At+FVector(-62,0,53);
        Shape(State,TEXT("Cube"),Slab,{.67,.56,1.06},TEXT("475662"));
        Shape(State,TEXT("Cube"),Slab+FVector(0,0,53),{.77,.69,.095},TEXT("77826c"));
        for (int32 I=0;I<8;++I)
        {
            const auto P=Slab+FVector((I%2-.5)*28,-28,34-I/2*22);
            const auto Turn=FRotator(45,0,0);
            Shape(State,TEXT("Cube"),P,{.135,.035,.135},TEXT("162439"),Turn);
            Runes.Add(Shape(State,TEXT("Cube"),P-FVector(0,3,0),{.10,.046,.10},TEXT("fff290"),Turn,false));
        }
        for (int32 I=0;I<16;++I)
        {
            const auto P=At+FVector(-90+31*I,59-4*(I%4),57+13*(I%5));
            Briars.Add(Shape(State,TEXT("Cube"),P,{.19,.24,1.78},I%2?TEXT("43312e"):TEXT("72412c"),
                FRotator(I%2?-33.:45.,0.,(I%5)*8.)));
            Briars.Add(Shape(State,TEXT("Sphere"),P+FVector(14,0,24),{.86,.93,1.05},
                I%3?TEXT("2c4b3a"):TEXT("4c6e42")));
        }
    }
    const auto* Stone=S.Find(TEXT("waystone"));
    for (int32 I=0;I<Runes.Num();++I) Runes[I]->SetVisibility(Stone?Stone->Score(I+1)>0:S.Day>4);
    for (auto* Stem:Briars) Stem->SetVisibility(Stone?!Stone->Closed:S.Day<=4);
}

namespace
{
struct FProps
{
    ACampState& State;
    TMap<FString,UStaticMeshComponent*>& Parts;
    TSet<UStaticMeshComponent*> Used;
    ~FProps()
    {
        for (const auto& Pair:Parts)
            if (!Used.Contains(Pair.Value) && Pair.Value->IsVisible()) Pair.Value->SetVisibility(false);
    }
    void At(const FString& Id,const FString& Mesh,FVector P,FRotator R,FVector Scale,
        const TCHAR* Tint=TEXT("b56933"),const TCHAR* Fallback=TEXT("Sphere"))
    {
        auto*& Piece=Parts.FindOrAdd(Id);
        if (!Piece)
        {
            Piece=CampScenery::Piece(State,Mesh,FTransform::Identity,Fallback,Tint);
            Piece->SetMobility(EComponentMobility::Movable);
        }
        Piece->SetWorldTransform(FTransform(R,P,Scale));
        if (!Piece->IsVisible()) Piece->SetVisibility(true);
        Used.Add(Piece);
    }
};
void Pip(FProps& View,FVector Seat,double Yaw,double Time,double Flight)
{
    const FRotator Face(0,Yaw-90.+18*FMath::Pow(.5+.5*FMath::Sin(3*Time),9.),0);
    Seat.Z+=Flight*.47*FMath::Sin(5*Time);
    View.At(TEXT("Owl"),TEXT("Pip"),Seat,Face,FVector(1));
    for (int32 Side:{-1,1})
    {
        const auto Name=Side<0?TEXT("PipL"):TEXT("PipR");
        const double Angle=Side*(6+Flight*(34+37*FMath::Sin(29*Time))+1.2*FMath::Sin(4*Time));
        View.At(Name,Name,Seat+Face.RotateVector({Side*5.46,-.42,12.39}),FRotator(Angle,Face.Yaw,0),FVector(1));
    }
}
// One to four flecks on each haunch. The tag uses the same count and
// colour as the actual animal. Fit them to the different meshes in cm.
void Coat(FProps& View,const FWildlife& Animal,const FTransform& Pose)
{
    const auto& Id=Animal.Kind().Id;
    const bool Hare=Id==TEXT("hare") || Id==TEXT("fernhopper");
    const bool Bird=Id==TEXT("pheasant"),Boar=Id==TEXT("boar") || Id==TEXT("wood_boar");
    const FVector Centre=Hare?FVector(8,9.7,13):Bird?FVector(3,12.5,30):
        Boar?FVector(16,25.4,55):FVector(26,18.4,84);
    const double Size=Hare?2.7:Bird?3.7:Boar?8.8:6.2;
    const bool Pale=Animal.Mark<=4;
    const FVector Offset[]={{0,0,0},{1.08,-.17,.55},{-.72,-.22,.89},{.46,-.04,-.86}};
    for (int I=0;I<1+(Animal.Mark-1)%4;++I)
        for (int Side:{-1,1})
        {
            auto At=Centre+Offset[I]*Size;
            At.Y*=Side;
            const auto Token=Animal.Id+FString::Printf(TEXT("-%c%+d"),Pale?'a':'b',Side*(I+1));
            View.At(Token,TEXT(""),Pose.TransformPosition(At),Pose.Rotator(),
                FVector(1.,1.11,.73)*(.01*Size*Pose.GetScale3D().X),Pale?TEXT("f7d7a2"):TEXT("492c27"));
        }
}
bool DeerOrBoar(ACampState& State,FProps& View,FHuntScene::FAnimalView& Rig,const FWildlife& Animal,
    const FVector& Here,double Yaw,double Now,bool Moving)
{
    const bool Doe=Animal.Id==TEXT("doe");
    const double Scale=Animal.Kind().Height/(Doe?148.:89.);
    if (!Rig.Tried)
    {
        Rig.Tried=true;
        const FString Name=Doe?TEXT("MeadowDoe"):TEXT("MeadowBoar");
        if (Rig.Run.Read(Name+TEXT("Run")) && Rig.Model.Make(State,Name,Here,Yaw))
            Rig.Model.Body->SetWorldScale3D(FVector(Scale));
    }
    auto* Body=Rig.Model.Body;
    if (!Body) return false;
    if (!Body->IsVisible()) Body->SetVisibility(true);
    Rig.Model.Locate(Here,Yaw);
    const auto& Clip=Moving?Rig.Run:Rig.Model.Take;
    const auto Seconds=FMath::Fmod(FMath::Max(0.,Moving?Now-Animal.Changed:Now),Clip.Length());
    Clip.Apply(*Body,Seconds);
    // These sample points follow the skinned flanks. The number and shade
    // still come from the host's field-guide mark, including on respawn.
    const bool Pale=Animal.Mark<=4;
    for (int32 I=0;I<2*(1+(Animal.Mark-1)%4);++I)
    {
        const auto Anchor=Clip.Find(FName(*FString::Printf(TEXT("Dapple%d"),I)));
        if (Anchor<0) continue;
        const auto Spot=Body->GetComponentTransform().TransformPosition(Clip.At(Anchor,Seconds).GetLocation());
        const FString Key=Animal.Id+FString::Printf(TEXT("-%c%d"),Pale?'a':'b',I);
        View.At(Key,TEXT(""),Spot,Body->GetComponentRotation(),FVector(.5,1.,.78)*Scale*(Doe?.061:.079),
            Pale?TEXT("f7d7a2"):TEXT("492c27"));
    }
    return true;
}
void Tracks(FProps& View,FString Key,FVector From,FVector To,double Size)
{
    const auto R=(To-From).Rotation();
    // Scuffed earth under the feet, so the marks stand out from the grass.
    View.At(Key+TEXT("scuff"),TEXT(""),From-FVector(0,0,.5),R,FVector(.42*Size,.28*Size,.02),TEXT("7a5a38"),TEXT("Cylinder"));
    for (int32 I=0;I<4;++I)
    {
        const auto P=From+R.RotateVector({I<2?13.:-13.,(I%2?1.:-1.)*(I<2?7.:4.),-.2});
        View.At(Key+FString::FromInt(I),TEXT(""),P,R,FVector((I<2?.21:.12)*Size,.08*Size,.02),TEXT("382418"),TEXT("Cylinder"));
    }
}
}

void FHuntScene::WalkHome(ACampState& State)
{
    auto& Band=State.Concert;
    const auto& S=State.Story;
    if (S.Day!=4 || S.Phase!=FFamilyStory::Dusk)
    {
        if (OnRoad)
        {
            Band.ReturnToFire();
            if (auto* Body=State.StoryScene.Smithy.Tobin.Body) Body->SetVisibility(true);
        }
        OnRoad=false;
        return;
    }
    auto& Smith=State.StoryScene.Smithy;
    if (!Ready || !Band.Players[0].Body || !Band.Players[1].Body || !Smith.Tobin.Body ||
        !March[0].Count() || !March[1].Count()) return;
    const auto& Rules=FHuntRules::Get();
    const auto& Plan=FVillagePlan::Get();
    auto Hall=Plan.Lots.FindChecked(TEXT("band_house"));
    Hall.Facing+=Plan.Porch*S.Town.Porch;
    const double Elapsed=State.StageTime()-S.Hunt.OutTheDoor;
    const double Spread=.085*Rules.Procession,Span=Rules.Procession-2.*Spread;
    const FVector Seats[]={{264,-100,0},{264,48,0},FForgeRules::Get().Stage};
    OnRoad=true;
    for (int I=0;I<3;++I)
    {
        auto& Musician=I==2?Smith.Tobin:Band.Players[I];
        const double Seconds=Elapsed-I*Spread;
        Musician.Body->SetVisibility(Seconds>=0);
        if (I<2 && Musician.Voice) Musician.Voice->SetVolumeMultiplier(.31f);
        if (Seconds<0.) continue;
        FVector From=Hall.Local(Hall.Depth*.5+27.,0,19);
        double Length=0;
        for (const auto& P:Rules.WalkHome) { Length+=FVector::Distance(From,P); From=P; }
        Length+=FVector::Distance(From,Seats[I]);
        double Distance=Length*FMath::Clamp(Seconds/Span,0.,1.);
        From=Hall.Local(Hall.Depth*.5+27.,0,19);
        for (int32 N=0;N<=Rules.WalkHome.Num();++N)
        {
            const auto To=Rules.WalkHome.IsValidIndex(N)?Rules.WalkHome[N]:Seats[I];
            const double Leg=FVector::Distance(From,To);
            if (Distance<=Leg || N==Rules.WalkHome.Num())
            {
                Musician.Locate(FMath::Lerp(From,To,Distance/FMath::Max(1.,Leg)),(To-From).Rotation().Yaw);
                break;
            }
            From=To;
            Distance-=Leg;
        }
        if (I==2) Musician.Take.Apply(*Musician.Body,140./60+FMath::Fmod(Seconds*Length/(Span*154.),59./60));
        else March[I].Apply(*Musician.Body,FMath::Frac(Seconds*Length/(Span*154.)));
    }
}

void FHuntScene::Show(ACampState& State)
{
    using namespace CampScenery;
    if (!Visible(State)) return;
    const auto& S=State.Story;
    const auto& H=S.Hunt;
    const auto& R=FHuntRules::Get();
    const double T=State.StageTime();
    const bool Wood=State.bWoodView;
    const bool Night=S.Phase==FFamilyStory::Night || S.Phase==FFamilyStory::Sleep ||
        (S.Day==4 && S.Phase==FFamilyStory::Dusk);
    const bool Met=S.Find(TEXT("feather_map")) || S.Day>4;
    const bool Seated=S.Day>=8 && Night;
    const auto Stop=S.Day==4 || Seated?S.Teacher(TEXT("Wren")):R.Wren(),Pole=R.Post();
    auto Hall=FVillagePlan::Get().Lots.FindChecked(TEXT("band_house"));
    Hall.Facing+=FVillagePlan::Get().Porch*S.Town.Porch;
    const auto& Forge=FVillagePlan::Get().Lots.FindChecked(TEXT("forge"));
    FProps View{State,Parts,{}};
    TSet<FString> Lit;
    auto Light=[&](const FString& Key,FVector At,FLinearColor Colour,float Power,float Reach)
    {
        auto*& Lamp=Glow.FindOrAdd(Key);
        if (!Lamp)
        {
            Lamp=NewObject<UPointLightComponent>(&State);
            Lamp->SetMobility(EComponentMobility::Movable);
            Lamp->SetCastShadows(false);
            Lamp->SetLightColor(Colour);
            Lamp->SetAttenuationRadius(Reach);
            Lamp->RegisterComponent();
        }
        Lamp->SetWorldLocation(At);
        Lamp->SetIntensity(Power);
        if (!Lamp->IsVisible()) Lamp->SetVisibility(true);
        Lit.Add(Key);
    };
    if (!Ready)
    {
        Ready=true;
        Wren.Make(State,TEXT("VillageWren"),Stop,98);
        Rest.Read(TEXT("VillagePerch"));
        March[0].Read(TEXT("VillageMarch0"));
        March[1].Read(TEXT("VillageMarch1"));
        Piece(State,TEXT("Tongs"),FTransform(FRotator(0,Forge.Facing-90,0),Forge.Local(189,-307,0)));
        if (Model(TEXT("IronOne")))
            for (int J=0;J<3;++J)
                Piece(State,TEXT("IronOne"),FTransform(FRotator(-12.,Forge.Facing,164.),
                    Forge.Local(224,-295-17*J,99),FVector(.97)));
        Piece(State,TEXT("Quintain"),FTransform(FRotator::ZeroRotator,Pole));
    }
    const auto* PC=State.GetWorld()->GetFirstPlayerController();
    const auto* Guest=PC?Cast<ACamper>(PC->GetPawn()):nullptr;
    const auto* Task=Guest?S.Focus(Guest->Slot):nullptr;
    const bool CatchingUp=Task && Task->Key==TEXT("take_bow");
    // She finishes what she is saying at the lamp before she climbs up to her perch.
    const auto* Word=Guest?S.Window(Guest->Slot).Speech:nullptr;
    const bool Speaking=Word && Word->Speaker==TEXT("Wren");
    const bool Roof=Night && !CatchingUp && !Seated && !Speaking;
    const FVector Perch=Hall.Local(Hall.Depth*.5+34,0,359);
    if (Night && !Wood)
    {
        const auto Front=Hall.Depth*.5;
        Light(TEXT("gable"),Hall.Local(Front+139,33,387),{1,.68f,.34f},1780,289);
        Light(TEXT("lamp"),Hall.Local(Front+133,-17,174),{1,.48f,.21f},1850,338);
        const FRotator Turn(0,Hall.Facing,0);
        for (int I:{-1,1})
        {
            const auto At=Hall.Local(Front+33,I*73.,192);
            const FString Key=FString::FromInt(I);
            View.At(TEXT("pane")+Key,TEXT(""),At,Turn,{.15,.18,.31},TEXT("ffe59c"),TEXT("Cube"));
            for (int End:{-1,1})
                View.At(TEXT("rim")+Key+FString::FromInt(End),TEXT(""),At+FVector(0,0,End*17.),
                    Turn,{.24,.24,.04},TEXT("744322"),TEXT("Cube"));
        }
    }
    if (Wren.Body)
    {
        Wren.Body->SetVisibility(!Wood && Met);
        if (!Wood && Met)
        {
            const double Age=T-H.Arrival;
            const double U=1.;
            const FVector Here=Roof?Perch:Stop+FVector(0,105*(1.-U),0);
            Wren.Locate(Here,Roof?Hall.Facing:Seated?18.f:-78.f);
            if (Roof && Rest.Length()>0) Rest.Apply(*Wren.Body,FMath::Fmod(T,Rest.Length()));
            else Wren.Take.Apply(*Wren.Body,U<1?FMath::Fmod(FMath::Max(0.,Age),1.):1.01+.07*FMath::Sin(T*2));
        }
    }
    FVector Owl=Roof?Hall.Local(Hall.Depth*.5+32,47,351):Stop+FVector(-67,26,132);
    double Yaw=Roof?Hall.Facing:-62.,Flight=0.;
    if (const auto* Bird=S.Day==4?State.StoryScene.Stage.Find(TEXT("owl")):nullptr)
    {
        Owl=Bird->At;
        Yaw=Bird->Yaw;
        Flight=Bird->Moving?1.:0.;
    }
    if (!Wood)
    {
        if (Met && !Roof)
            View.At(TEXT("OwlPost"),TEXT(""),Stop+FVector(-67,26,66),FRotator::ZeroRotator,{.17,.17,1.32},TEXT("855131"),TEXT("Cylinder"));
        if (Met && !Roof)
        {
            // A forked branch lashed across the top gives him something to grip.
            const FVector Top=Stop+FVector(-67,26,128);
            View.At(TEXT("OwlBar"),TEXT(""),Top,FRotator(0,28,0),{.075,.62,.075},TEXT("6d4128"));
            for (int32 Side:{-1,1})
                View.At(FString::Printf(TEXT("OwlFork%d"),Side),TEXT(""),Top+FRotator(0,28,0).RotateVector(FVector(0,Side*15.,-14)),
                    FRotator(0,28,Side*47.),{.055,.38,.055},TEXT("7a4a2d"));
            View.At(TEXT("OwlRope"),TEXT(""),Top-FVector(0,0,3),FRotator::ZeroRotator,{.2,.2,.09},TEXT("cda873"),TEXT("Cylinder"));
        }
        // The prints Wren is reading when we first see her, down the bare middle
        // of the road. Everything stays nearly flush, so they read as pressed in.
        if (S.Day==4 && State.StoryScene.Stage.Find(TEXT("Wren")))
        {
            const FRotator Way(0,97,0);
            auto Dent=[&](const TCHAR* Part,int32 I,double Along,double Across,FVector2D Size)
            {
                const FVector Foot=FVector(-105,1105,0)+Way.RotateVector(FVector(Along,Across,0));
                const FString Key=Part+FString::FromInt(I);
                View.At(Key+TEXT("rim"),TEXT(""),Foot+FVector(0,0,-.6),Way,FVector(Size.X+.022,Size.Y+.022,.02),
                    TEXT("9a6b45"),TEXT("Cylinder"));
                View.At(Key,TEXT(""),Foot+FVector(0,0,-.35),Way,FVector(Size.X,Size.Y,.02),TEXT("3f2a1d"),TEXT("Cylinder"));
            };
            for (int32 I=0;I<8;++I)
            {
                Dent(TEXT("sole"),I,I*34.,I%2?11.:-11.,{.19,.105});
                Dent(TEXT("heel"),I,I*34.-15.,I%2?11.:-11.,{.085,.09});
            }
            // The dog wanders from one side of the boots to the other.
            for (int32 I=0;I<11;++I)
                Dent(TEXT("paw"),I,I*23.,34.*FMath::Sin(I*1.1)+(I%2?5.:-5.),{.062,.056});
        }
        if (Met && !S.Done(TEXT("watch_hare")) && !State.StoryScene.Stage.Find(TEXT("Wren")))
            for (int32 I=1;I<R.Prints.Num();++I)
            {
                // One set of prints for each hop, close enough to follow by eye.
                const FVector From=R.Prints[I-1],Way=R.Prints[I]-From;
                const int32 Hops=FMath::Max(1,FMath::RoundToInt(Way.Size2D()/58.));
                const FVector Across=FVector(-Way.Y,Way.X,0).GetSafeNormal();
                for (int32 J=0;J<Hops;++J)
                {
                    // No two hops are quite alike.
                    const double Odd=FMath::Sin(I*7.3+J*2.4), Even=FMath::Cos(I*3.1+J*4.7);
                    const FVector Foot=From+Way*((J+.2*Even)/Hops)+Across*(8.*Odd);
                    Tracks(View,FString::Printf(TEXT("print%d_%d_"),I,J),Foot,Foot+Way+Across*(Way.Size2D()*.3*Even),.94+.12*Odd);
                }
            }
        const double Elapsed=T-H.Spin;
        const double Turn=FMath::Clamp(Elapsed/R.Turn,0.,1.);
        const auto Spin=FRotator(0,H.Heading+360*(Turn-R.Impact/R.Turn),0);
        View.At(TEXT("sack"),TEXT("Sandbag"),Pole,Spin,FVector(1));
        if (H.Spin>LastHit && Elapsed>=0)
        {
            LastHit=H.Spin;
            Play(State,TEXT("ShieldStars"),Pole,.42f,1.1f);
        }
    }
    for (TActorIterator<ACamper> It(State.GetWorld());It;++It)
    {
        if (!It->Slot || It->bInWood!=Wood) continue;
        const auto& A=H.For(It->Slot);
        const auto Label=FString::FromInt(It->Slot);
        const auto Body=It->GetActorTransform();
        const double Age=T-H.Arrival;
        if (!Wood && Met && It->Slot==H.Perch && Age<8 && !Night)
        {
            const double U=FMath::SmoothStep(0.,1.18,Age)*(1.-FMath::SmoothStep(6.6,8.,Age));
            const auto Shoulder=It->GetMesh()->DoesSocketExist(TEXT("UpperArmL"))?
                It->GetMesh()->GetSocketLocation(TEXT("UpperArmL"))+FVector(0,0,4.5):Body.TransformPosition({0,-21,51});
            Owl=FMath::Lerp(Owl,Shoulder,U)+FVector(0,0,73*FMath::Sin(PI*U));
            Flight=FMath::Sin(PI*U);
            Yaw=It->GetActorRotation().Yaw-9.;
        }
        if (!Wood && A.Contest && It->IsLocallyControlled())
        {
            FVector Centre;
            float Lift=0;
            if (A.Target(T,Centre,Lift)>=0)
                View.At(TEXT("mark"),TEXT("Archer"),Centre,FRotator(0,(It->GetActorLocation()-Centre).Rotation().Yaw-90,0),
                    FVector(1),TEXT("f59943"),TEXT("Cylinder"));
        }
        if (A.Drawn && !It->Paddling())
        {
            const auto& Mesh=It->GetMesh()->GetComponentTransform();
            const auto Pose=!It->BowGrip.GetLocation().IsNearlyZero()?It->BowGrip*Mesh:
                FTransform(Body.GetRotation(),Body.TransformPosition({44,-21,44}));
            const auto Hand=Pose.GetLocation();
            View.At(Label+TEXT("bow"),TEXT("Yew"),Hand,Pose.Rotator(),Pose.GetScale3D());
            const auto Resting=Pose.TransformPosition({-16,0,0});
            const auto Draw=FMath::SmoothStep(.13,.5,T-A.LastArrow);
            const auto Nock=It->StringGrip.IsNearlyZero()?Resting:
                FMath::Lerp(Resting,Mesh.TransformPosition(It->StringGrip),Draw);
            auto Rod=[&](const FString& Key,FVector From,FVector To,double Width,const TCHAR* Colour)
            {
                View.At(Label+Key,TEXT(""),(From+To)*.5,(To-From).Rotation(),
                    {(To-From).Size()*.01,Width,Width},Colour,TEXT("Cube"));
            };
            Rod(TEXT("top"),Nock,Pose.TransformPosition({-8,0,68}),.006,TEXT("eddebb"));
            Rod(TEXT("lower"),Nock,Pose.TransformPosition({-8,0,-68}),.006,TEXT("eddebb"));
            if (Draw>.28)
            {
                const auto Axis=(Hand+FVector(0,0,3)-Nock).GetSafeNormal();
                Rod(TEXT("arrow"),Nock,Nock+Axis*78,.014,TEXT("9a582c"));
                Rod(TEXT("fletch"),Nock+Axis*3,Nock+Axis*15,.028,TEXT("eee5bf"));
            }
        }
        const auto Arrow=A.ArrowTo-A.ArrowFrom;
        const double Elapsed=T-A.LastArrow;
        if (Arrow.Size()>1 && Elapsed>=0 && Elapsed<Arrow.Size()/R.Speed)
        {
            const auto At=A.ArrowFrom+Arrow.GetSafeNormal()*Elapsed*R.Speed;
            View.At(Label+TEXT("shaft"),TEXT(""),At,Arrow.Rotation(),{.79,.017,.017},TEXT("ffeabc"),TEXT("Cube"));
        }
    }
    if (!Wood && Met) Pip(View,Owl,Yaw,T,Flight);
    for (const auto& Animal:H.Animals)
    {
        const auto& Kind=Animal.Kind();
        if (!H.Visible(Animal,S) || Kind.Wood!=Wood || Kind.Id==TEXT("owl"))
        {
            if (const auto* Rig=Herd.Find(Animal.Id); Rig && Rig->Model.Body && Rig->Model.Body->IsVisible())
                Rig->Model.Body->SetVisibility(false);
            continue;
        }
        const auto& Key=Animal.Id;
        const auto Here=Animal.At(T);
        auto Trail=Animal.Escape()-Animal.Home();
        const bool Moving=FVector::Dist2D(Here,Animal.Away?Animal.Escape():Animal.Home())>2.;
        const double Phase=(T-Animal.Changed)*12.7;
        const double Bounce=Moving?FMath::Abs(FMath::Sin(Phase))*Kind.Height*.19:0.;
        auto Face=Trail.Rotation();
        if (!Animal.Away) Face.Yaw+=180.;
        const auto Id=Kind.Id;
        const bool Rigged=(Id==TEXT("doe") || Id==TEXT("boar") || Id==TEXT("wood_boar")) &&
            DeerOrBoar(State,View,Herd.FindOrAdd(Key),Animal,Here,Face.Yaw,T,Moving);
        const FVector P=Here+FVector(0,0,Rigged?0.:Bounce);
        if (!Rigged)
        {
            const bool Bunny=Kind.Id==TEXT("hare") || Kind.Id==TEXT("fernhopper");
            const FString Mesh=Bunny?TEXT("Leveret"):Id==TEXT("pheasant")?TEXT("Pheasant"):
                Id==TEXT("doe")?TEXT("Doe"):Id==TEXT("stag")?TEXT("Stag"):Id==TEXT("mossdeer")?TEXT("Mossdeer"):
                Id==TEXT("fox_kit")?TEXT("Kit"):TEXT("Bristle");
            const auto Scale=Kind.Height/(Bunny?54.:Id==TEXT("wood_boar")?89.:Kind.Height);
            Face.Yaw+=180.;
            Face.Pitch=Moving?8.*FMath::Sin(Phase):.68*FMath::Sin(4*T);
            const FVector BodyScale(Scale,Scale,Scale*(Moving?1.:1.+.012*FMath::Sin(4.*T)));
            View.At(Key,Mesh,P,Face,BodyScale);
            if (!Animal.Lesson() && Kind.Shots) Coat(View,Animal,FTransform(Face,P,BodyScale));
        }
        if (Id==TEXT("fernhopper"))
            for (int32 Side:{-1,1}) View.At(Key+FString::FromInt(Side),TEXT(""),P+Face.RotateVector({-11,Side*6.,47}),
                FRotator(24,Face.Yaw,20*Side),{.072,.123,.36},TEXT("75a847"));
        if (Animal.Fine)
        {
            Light(Key,P+FVector(0,0,Kind.Height*.85),{1,.79f,.34f},float(570.+75.*FMath::Sin(T*2)),202);
            for (int I=0;I<6;++I)
            {
                const double Angle=T*2+I*PI/3;
                View.At(Key+TEXT("spark")+FString::FromInt(I),TEXT(""),
                    P+FVector(FMath::Cos(Angle)*38,FMath::Sin(Angle)*38,Kind.Height*(.83+.28*FMath::Cos(Angle+T))),
                    FRotator(45,0,0),FVector(.046+.025*FMath::Sin(Angle+T*3)),TEXT("fff28a"),TEXT("Cube"));
            }
        }
        const auto Fade=1.-FMath::SmoothStep(R.Fade*.57,R.Fade,T-Animal.Spooked);
        if (Fade>0)
            for (int I=0;I<6;++I)
            {
                const auto Place=Animal.Home()+Trail*(I/6.);
                if ((Place-Here|Trail)<=0)
                    Tracks(View,Key+TEXT("track")+FString::FromInt(I),Place,Animal.Escape(),Fade);
            }
    }
    for (const auto& Pair:Glow)
        if (!Lit.Contains(Pair.Key) && Pair.Value->IsVisible()) Pair.Value->SetVisibility(false);
}
