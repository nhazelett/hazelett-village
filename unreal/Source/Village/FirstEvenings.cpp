#include "Camp.h"
#include "Workshop.h"
#include "LotWork.h"
#include "CampScenery.h"
#include "Engine/World.h"
#include "Components/PoseableMeshComponent.h"
#include "Components/PointLightComponent.h"
#include "Components/StaticMeshComponent.h"

namespace
{
FVector Place(const TCHAR* Name)
{
    const auto* Step=FStoryBook::Get().Task(Name);
    return Step?Step->Place.Point:FVector::ZeroVector;
}

}

void FVillageScene::HideCast(bool Hide)
{
    if (Mayor.Body) Mayor.Body->SetVisibility(!Hide);
    if (Ox.Body) Ox.Body->SetVisibility(!Hide);
    if (Cart.IsValid()) Cart->SetVisibility(!Hide);
}

void FVillageScene::Show(ACampState& State)
{
    using namespace CampScenery;
    const auto& Story=State.Story;
    const auto& Town=Story.Town;
    const auto& Plan=FVillagePlan::Get();
    const auto* Mark=Story.Current();
    const auto Step=Mark?Mark->Key:FString();
    const auto* Dyes=Story.Find(TEXT("pick_ribbon"));
    const bool Night=Story.Phase==FFamilyStory::Night || Story.Phase==FFamilyStory::Sleep;
    const bool Nap=Story.Day==2 && Night;
    const bool Nailing=Step==TEXT("steady_wall");
    const bool Moving=Town.Inspected<Town.Homes.Num() || !Town.Mayor.Equals(Plan.Mayor,2.);
    const double T=State.StageTime();
    FString Key=FString::FromInt(Story.Day)+Story.PhaseName()+Step+FString::FromInt(Town.Homes.Num());
    Key+=FString::FromInt(Town.Crooked);
    if (Dyes) for (int32 I:Dyes->Picks) Key+=FString::FromInt(I);
    if (Shown!=Key)
    {
        Shown=Key;
        for (auto Part:Parts) if (Part.IsValid()) Part->DestroyComponent();
        Parts.Reset();
        auto Block=[&](FVector P,FVector Size,const TCHAR* Hue,FRotator R=FRotator::ZeroRotator)
        {
            auto* M=Shape(State,TEXT("Cube"),P,Size*.01,Hue,R);
            Parts.Add(M);
            return M;
        };
        auto Mobile=[&](FVector Size,const TCHAR* Hue)
        {
            auto* M=Block(FVector::ZeroVector,Size,Hue);
            M->SetMobility(EComponentMobility::Movable);
            return M;
        };
        auto Lantern=[&](FVector P,float Radius,float Intensity)
        {
            auto* Light=NewObject<UPointLightComponent>(&State);
            Light->SetWorldLocation(P);
            Light->SetCastShadows(false);
            Light->SetAttenuationRadius(Radius);
            Light->SetLightColor(FLinearColor(1.f,.61f,.31f));
            Light->SetIntensity(Intensity);
            Light->RegisterComponent();
            Parts.Add(Light);
        };
        const bool Lamps=Night || Story.Phase==FFamilyStory::Dusk;
        if (Lamps)
            for (const auto& Lot:Story.Sites.Lots)
                if (Lot.Stage>=2 && (Lot.Id==TEXT("cabin") || Lot.Id==TEXT("cottage") ||
                    (Lot.Stage==3 && (Lot.Id.EndsWith(TEXT("_home")) || Lot.Id==TEXT("town_hall")))))
                    Lantern(Lot.Plot().Local(Lot.Plot().Depth*.5+92,0,168),315,510);
        if (Story.Done(TEXT("build_bed")) || Story.Day>1)
        {
            const auto Garden=Place(TEXT("build_bed"));
            if (Model(TEXT("garden_bed")))
            {
                Parts.Add(Piece(State,TEXT("garden_bed"),FTransform(FRotator(0,6,0),Garden,FVector(1.4))));
                if (Model(TEXT("VegRows")))
                    Parts.Add(Piece(State,TEXT("VegRows"),FTransform(FRotator(0,6,0),Garden+FVector(0,0,40),FVector(1.31))));
                if (Model(TEXT("Picket")))
                    Parts.Add(Piece(State,TEXT("Picket"),FTransform(FRotator(0,5,0),Garden+FVector(0,146,0),FVector(.77))));
            }
            else
            {
                Block(Garden+FVector(0,0,18),{182,96,36},TEXT("ab7245"));
                Block(Garden+FVector(0,0,37),{164,81,6},TEXT("4b3324"));
            }
            if (Story.Find(TEXT("seed_pouch")) && !Story.Done(TEXT("seed_pouch")))
            {
                const auto At=Place(TEXT("seed_pouch"))+FVector(-58,61,0);
                Parts.Add(Shape(State,TEXT("Sphere"),At+FVector(0,0,14),{.32,.28,.3},TEXT("d6ad77")));
                Block(At+FVector(0,0,28),{19,15,6},TEXT("536842"));
            }
        }
        if (Step==TEXT("first_wall") || Nailing)
        {
            Wall=NewObject<UStaticMeshComponent>(&State);
            Wall->SetMobility(EComponentMobility::Movable);
            Wall->SetCollisionProfileName(TEXT("NoCollision"));
            Wall->RegisterComponent();
            Parts.Add(Wall.Get());
            LotWork::Sill(State,*Wall.Get(),Nailing,Parts);
        }
        if (Nailing)
        {
            Handle=Mobile({82,5,5},TEXT("8b543b"));
            Head=Mobile({17,20,32},TEXT("4e6370"));
        }
        for (const auto& H:Town.Homes)
        {
            const FRotator R(0,H.Facing,0);
            auto Board=[&](FVector P,FVector S,const TCHAR* C)
            {
                Block(H.Mailbox()+R.RotateVector(P),S,C,R);
            };
            Board({0,0,67},{11,11,134},TEXT("76432b"));
            Board({0,0,121},{36,47,24},TEXT("3b727b"));
            Board({0,0,137},{41,53,8},TEXT("e9b862"));
            Board({21,0,125},{4,29,5},TEXT("25232e"));
            Board({0,26,142},{4,4,34},TEXT("b83b29"));
            Board({0,26,158},{17,4,10},TEXT("ee6549"));
            Board({0,41,61},{9,9,122},TEXT("ce965a"));
            Board({0,41,104},{10,10,17},CampRules::Colors[H.Seat-1]);
        }
        if (Story.Day>=2 || (Story.Day==1 && Night))
        {
            if (!Tried)
            {
                Tried=true;
                Mayor.Make(State,TEXT("VillageHale"),Plan.Mayor,180);
                Ox.Make(State,TEXT("Ox"),Plan.Wagon,100);
                Hammer.Read(TEXT("Mine1"));
                Rest.Read(TEXT("VillageHale"));
                Seated.Read(TEXT("BenchHale"));
                Stage.Read(TEXT("Stage"));
            }
            if (Story.Day==6 && Night && !Tally.Count()) Tally.Read(TEXT("VillageCount"));
            auto CartPose=Stage.At(Stage.Find(TEXT("Cart")),CampOpening::Dawn);
            auto OxPose=Stage.At(Stage.Find(TEXT("Ox")),CampOpening::Dawn);
            if (Town.Porch || Story.Day>=3)
            {
                // Park across the meadow instead of pointing the ox
                // into the Band House. Rotate the traces with the cart.
                const FQuat Park=FRotator(0,-90,0).Quaternion();
                const auto Hitch=OxPose.GetLocation()-CartPose.GetLocation();
                const auto Bay=Plan.Wagon+FVector(0,177,0);
                CartPose.SetTranslation(Bay);
                OxPose.SetTranslation(Bay+Park.RotateVector(Hitch));
                OxPose.SetRotation(Park*OxPose.GetRotation());
                CartPose.SetRotation(Park*CartPose.GetRotation());
            }
            if (Model(TEXT("OpenWagon"))) Cart=Piece(State,TEXT("OpenWagon"),CartPose);
            if (Cart.IsValid()) Parts.Add(Cart.Get());
            if (Ox.Body)
            {
                OxPose.SetScale3D(FVector(1.91/1.63));
                Ox.Body->SetWorldTransform(OxPose);
            }
        }
        if (Story.Day>=2)
        {
            Block(Plan.Bench+FVector(0,0,44),{184,56,12},TEXT("875030"));
            for (int32 Side:{-1,1})
                Block(Plan.Bench+FVector(71*Side,0,21),{14,49,42},TEXT("593422"));
            if (Story.Done(TEXT("flag_d")) || Story.Day>2)
            {
                // The Mayor's notes and the garden records use the same board.
                const auto Board=Plan.Board;
                const auto Facing=(FVector(Plan.Entrance(),Plan.Centre.Y,0)-Board).Rotation().Yaw;
                const FTransform Pose(FRotator(0,Facing-90.,0),Board,FVector(1.13));
                if (Lamps) Lantern(Pose.TransformPosition({0,58,129}),178,435);
                if (Model(TEXT("PostedNotes")))
                {
                    Parts.Add(Piece(State,TEXT("PostedNotes"),Pose));
                }
                else
                {
                    for (int32 Side:{-1,1})
                    {
                        Block(Board+FVector(-4,Side*64,88),{14,13,176},TEXT("663722"));
                        Block(Board+FVector(-4,Side*64,19),{17,16,38},TEXT("432c23"));
                        Block(Board+FVector(0,Side*69,121),{16,10,100},TEXT("b57036"));
                        Block(Board+FVector(12*Side,0,179),{32,167,7},TEXT("28534e"),FRotator(-24*Side,0,0));
                    }
                    for (int I=0;I<5;++I)
                        Block(Board+FVector(1,0,86+I*17),{8,133,16},I%2?TEXT("8c502b"):TEXT("995a30"));
                    Block(Board+FVector(1,0,75),{24,154,9},TEXT("c68243"));
                    Block(Board+FVector(2,0,167),{19,156,12},TEXT("cd8b4b"));
                    Block(Board+FVector(0,0,186),{10,172,7},TEXT("b87940"));
                    auto Notice=[&](int Y,int Z,int Width,int Height,int Tilt,const TCHAR* Paper,const TCHAR* Pin)
                    {
                        const FRotator R(0,0,Tilt);
                        const auto C=Board+FVector(6,Y,Z);
                        Block(C,{1.,double(Width),double(Height)},Paper,R);
                        for (int I=0;I<3;++I)
                            Block(C+R.RotateVector({.7,0.,Height*(.13-I*.17)}),
                                {.6,Width*(.56+.1*(I%2)),1.3},TEXT("986742"),R);
                        Parts.Add(Shape(State,TEXT("Sphere"),C+R.RotateVector({1.8,0.,Height*.36}),
                            {.05,.05,.05},Pin));
                    };
                    Notice(-31,123,50,59,4,TEXT("ffe4ac"),TEXT("a02c20"));
                    Notice(29,138,49,35,-6,TEXT("fff1ce"),TEXT("22766b"));
                    Notice(24,99,38,27,5,TEXT("d2d794"),TEXT("ab3622"));
                }
            }
        }
        if (Dyes)
        {
            const TCHAR* Corners[]={TEXT("flag_a"),TEXT("flag_b"),TEXT("flag_c"),TEXT("flag_d")};
            const auto& Cloth=FStoryBook::Get().Task(TEXT("pick_ribbon"))->Pictures;
            TArray<int32> Picks;
            for (int32 Pick:Dyes->OldColours.Num()?Dyes->OldColours:Dyes->Picks)
                if (Cloth.IsValidIndex(Pick-1)) Picks.Add(Pick-1);
            for (int32 I=0;I<4;++I)
            {
                const auto Post=Place(Corners[I]);
                Block(Post+FVector(0,0,134),{9,9,268},TEXT("835337"));
                if (!Story.Done(Corners[I]) || Picks.IsEmpty()) continue;
                const auto A=Post+FVector(0,0,263),B=Place(Corners[(I+1)%4])+FVector(0,0,263);
                const auto Along=(B-A).Rotation();
                FVector Last=A;
                for (int32 J=0;J<12;++J)
                {
                    const double U=(J+1.)/12.;
                    const auto At=FMath::Lerp(A,B,U)-FVector(0,0,117*U*(1-U));
                    Block((At+Last)*.5,{(At-Last).Size()+1,2,2},TEXT("ffdc90"),(At-Last).Rotation());
                    const auto* Hue=*Cloth[Picks[((12*I+J)*Picks.Num())/48]];
                    const auto Centre=(At+Last)*.5;
                    const FRotator Fold(0,Along.Yaw,180+(J%3-1)*8);
                    Parts.Add(Shape(State,TEXT("Cone"),Centre-FVector(0,0,17),{.31,.028,.36},Hue,Fold,false));
                    Last=At;
                }
            }
        }
    }
    if (Wall.IsValid() && Mark)
    {
        const auto& Lot=Plan.Lots.FindChecked(FStoryBook::Get().Task(Step)->Place.Lot);
        const double Angle=Nailing?Plan.Lean*Town.Crooked*.001:0.;
        const double Up=Nailing?1.:double(Mark->Score(1))/Mark->Need;
        auto Hinge=Lot.WallLift(Up);
        if (Nailing) Hinge.SetRotation(FRotator(0,Lot.Facing,Angle).Quaternion());
        Wall->SetWorldLocationAndRotation(Hinge.TransformPosition({0,0,99}),Hinge.GetRotation());
    }
    if (Ox.Body && Ox.Take.Length()>0) Ox.Take.Apply(*Ox.Body,FMath::Fmod(T,Ox.Take.Length()));
    if (!Mayor.Body) return;
    if (Story.Day==1 && Rest.Count())
    {
        Mayor.Body->SetWorldTransform(Stage.At(Stage.Find(TEXT("Hale")),CampOpening::Dawn));
        Rest.Apply(*Mayor.Body,FMath::Fmod(T,7.));
        Workshop::Rest(*Mayor.Body,T);
    }
    else if (Nap && Seated.Length()>0)
    {
        Mayor.Locate(Plan.Bench,90);
        Seated.Apply(*Mayor.Body,FMath::Fmod(T,Seated.Length()));
    }
    else if (Nap)
    {
        Mayor.Locate(Plan.Bench+FVector(128,0,0),110);
        Mayor.Take.Apply(*Mayor.Body,FMath::Fmod(T,132./60));
    }
    else if (Story.Day==6 && Night)
    {
        Mayor.Locate(Plan.Mayor,-90);
        const auto Start=Story.Kitchen.Evening;
        const double Since=T-Start-Story.Page()->Fade;
        if (Start>=0 && Since>=0 && Since<Tally.Length()) Tally.Apply(*Mayor.Body,Since);
        else Mayor.Take.Apply(*Mayor.Body,FMath::Fmod(T,132./60));
    }
    else if (Nailing && Hammer.Count())
    {
        const auto& Lot=Plan.Lots.FindChecked(TEXT("cottage"));
        Mayor.Locate(Lot.Local(Lot.Depth*.5+112,112,0),Lot.Facing+180);
        const double At=.7*15+FMath::Fmod(T*.78,.68);
        Hammer.Apply(*Mayor.Body,At);
        const auto Tool=Hammer.At(Hammer.Find(TEXT("Instrument")),At)*Mayor.Body->GetComponentTransform();
        Handle->SetWorldLocationAndRotation(Tool.TransformPosition({40,0,0}),Tool.GetRotation());
        Head->SetWorldLocationAndRotation(Tool.TransformPosition({76,0,0}),Tool.GetRotation());
    }
    else
    {
        auto P=Story.Teacher(TEXT("Mayor Hale"));
        if (Story.HasHunt() && Story.Day==4 && Story.Done(TEXT("spin_post")))
        {
            const double Since=T-Story.Hunt.Arrival;
            const auto Road=FHuntRules::Wren()+FVector(125,-48,0);
            if (!Story.Done(TEXT("feather_map")) || Since<6.)
            {
                Mayor.Locate(Road,Since>=0 && Since<6.?150.:-70.);
                Mayor.Take.Apply(*Mayor.Body,FMath::Fmod(T,132./60));
                LastAt=Road;
                return;
            }
            P=FMath::Lerp(Road,P,FMath::SmoothStep(6.,10.,Since));
        }
        const bool Arriving=Story.HasHunt() && Story.Hunt.Arrival>=0 && T-Story.Hunt.Arrival<10.;
        if (!Arriving && !Moving)
        {
            State.StoryScene.Stage.Attend(State,TEXT("Mayor Hale"),Mayor,175.f);
            LastAt=Mayor.Body->GetComponentLocation();
            return;
        }
        const bool Walk=(Moving && !Town.Homes.IsEmpty()) || Arriving;
        const auto Offset=P-LastAt;
        if (!Offset.IsNearlyZero()) LastYaw=Offset.Rotation().Yaw;
        Mayor.Locate(P,Walk?LastYaw:175.f);
        LastAt=P;
        Mayor.Take.Apply(*Mayor.Body,Walk?140./60+FMath::Fmod(T*Plan.Walk/154.,59./60):FMath::Fmod(T,132./60));
    }
}
