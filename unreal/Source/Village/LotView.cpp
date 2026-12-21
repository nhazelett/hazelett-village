#include "Camp.h"
#include "CampJournal.h"
#include "CampScenery.h"
#include "Components/PoseableMeshComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/SkeletalMesh.h"
#include "Engine/World.h"
#include "GameFramework/PlayerController.h"
#include "Camera/PlayerCameraManager.h"
#include "Materials/MaterialInterface.h"
#include "Misc/PackageName.h"

void ACamper::ShowBundle()
{
    const auto* State=GetWorld()->GetGameState<ACampState>();
    if (!State || !CampScenery::Visible(*this)) return;
    const auto& Story=State->Story;
    if (!Story.Sites.Load(Slot) || !Story.Current() || bInWood)
    {
        if (Bundle.IsValid())
        {
            TArray<USceneComponent*> Trims;
            Bundle->GetChildrenComponents(false,Trims);
            for (auto* Part:Trims) Part->DestroyComponent();
            Bundle->DestroyComponent();
        }
        Bundle.Reset();
        return;
    }
    if (Bundle.IsValid()) return;
    const auto* Step=FStoryBook::Get().Task(Story.Current()->Key);
    const bool Logs=Step && Step->Material==TEXT("wood");
    Bundle=CampScenery::Shape(*this,Logs?TEXT("Cylinder"):TEXT("Cube"),GetActorLocation(),
        Logs?FVector(.155,.155,.72):FVector(.23,.43,.32),Logs?TEXT("8a4c29"):TEXT("97a5ac"));
    Bundle->SetMobility(EComponentMobility::Movable);
    Bundle->AttachToComponent(GetRootComponent(),FAttachmentTransformRules::KeepWorldTransform);
    Bundle->SetRelativeLocationAndRotation({-29,0,Logs?19.:25.},FRotator(0,0,Logs?70:0));
    if (!Logs) return;
    auto Trim=[&](double Y,double Z,double Width,double Length,const TCHAR* Hue)
    {
        const auto& Pose=Bundle->GetComponentTransform();
        auto* Part=CampScenery::Shape(*this,TEXT("Cylinder"),Pose.TransformPositionNoScale({0,Y,Z}),
            FVector(Width,Width,Length)*.01,Hue,Pose.Rotator());
        Part->SetMobility(EComponentMobility::Movable);
        Part->AttachToComponent(Bundle.Get(),FAttachmentTransformRules::KeepWorldTransform);
    };
    const bool Pair=Story.Sites.Load(Slot)>1;
    if (Pair) Trim(-14,0,14,68,TEXT("905731"));
    for (int Side:{-1,1})
    {
        Trim(0,Side*36,13,1,TEXT("e3ac70"));
        if (Pair) Trim(-14,Side*34,11,1,TEXT("edb57c"));
        Trim(0,Side*21,16.5,4,TEXT("e2b578"));
        if (Pair) Trim(-14,Side*21,15,4,TEXT("e2b578"));
    }
}

void FLotScene::Refresh(ACampState& State)
{
    const auto& Story=State.Story;
    const auto& Sites=Story.Sites;
    const auto Staff=Story.Posted();
    FString Key=Staff+FString::FromInt(Story.Town.Porch)+TEXT("/")+FString::FromInt(Story.Town.Crooked);
    for (const auto& Lot:Sites.Lots)
        Key+=FString::Printf(TEXT("/%s%d%d"),*Lot.Id,Lot.Stage,Lot.Quarters);
    if (Story.Done(TEXT("town_plan"))) Key+=TEXT("/plan");
    if (Shown!=Key)
    {
        Shown=Key;
        for (const auto& Part:Parts) if (Part.IsValid()) Part->DestroyComponent();
        Parts.Reset();
        if (Body.IsValid()) Body->DestroyComponent();
        Body.Reset();
        for (const auto& Lot:Sites.Lots)
        {
            if (!FVillagePlan::Get().Lots.Contains(Lot.Id) ||
                (Lot.Id==TEXT("band_house") && Story.Day==2 && !Story.Done(TEXT("town_plan")))) continue;
            const bool Sign=&Lot==Sites.Sign();
            if (Lot.Stage || Lot.Plot().Repair || Sign) Build(State,Lot,Sign,Staff==Lot.Id);
        }
    }
    // The shoulder camera can fall inside the cottage while aiming out
    // into the meadow. Only clear the archer's own sightline to their pawn.
    if (Story.HasHunt())
    {
        const auto* PC=State.GetWorld()->GetFirstPlayerController();
        const auto* Pawn=PC && PC->IsLocalController()?Cast<ACamper>(PC->GetPawn()):nullptr;
        TSet<FName> Obscuring;
        if (Pawn && PC->PlayerCameraManager && PC->GetViewTarget()==Pawn && Pawn->HasBowOut())
        {
            const auto Eye=PC->PlayerCameraManager->GetCameraLocation();
            const auto Chest=Pawn->GetActorLocation()+FVector(0,0,48);
            for (const auto& Lot:Sites.Lots)
            {
                const auto& Plot=Lot.Plot();
                const auto Facing=Plot.Facing+(Lot.Id==TEXT("band_house")?Story.Town.Porch*FVillagePlan::Get().Porch:0.);
                const FRotator Turn(0,Facing,0);
                const auto From=Turn.UnrotateVector(Eye-Plot.Centre);
                const auto To=Turn.UnrotateVector(Chest-Plot.Centre);
                const FVector Margin(Plot.Depth*.5+19,Plot.Width*.5+19,0);
                const FBox Bounds(-Margin,Margin+FVector(0,0,365));
                if (Bounds.IsInside(From) || FMath::LineBoxIntersection(Bounds,From,To,To-From))
                    Obscuring.Add(FName(*Lot.Id));
            }
        }
        for (const auto& Part:Parts)
            if (Part.IsValid() && Part->ComponentTags.Num())
            {
                const bool Hide=Obscuring.Contains(Part->ComponentTags[0]);
                if (Hide!=bool(Part->bHiddenInGame)) Part->SetHiddenInGame(Hide);
            }
    }
    if (!Body.IsValid()) return;
    const double T=.7*15+FMath::Fmod(State.StageTime()*.78,.68);
    Swing.Apply(*Body.Get(),T);
    FCampTake::Stow(*Body.Get());
    const auto Tool=Swing.At(Swing.Find(TEXT("Instrument")),T)*Body->GetComponentTransform();
    Handle->SetWorldLocationAndRotation(Tool.TransformPosition({40,0,0}),Tool.GetRotation());
    Head->SetWorldLocationAndRotation(Tool.TransformPosition({76,0,0}),Tool.GetRotation());
}

void FLotScene::Build(ACampState& State,const FLotState& Lot,bool Sign,bool Staff)
{
    auto Plot=Lot.Plot();
    if (Lot.Id==TEXT("kitchen") && (Lot.Stage==3 || !State.Story.Done(TEXT("push_cart")))) return;
    if (Lot.Id==TEXT("band_house")) Plot.Facing+=State.Story.Town.Porch*FVillagePlan::Get().Porch;
    const double Tilt=Lot.Id==TEXT("cottage")?State.Story.Town.Crooked*.001*FVillagePlan::Get().Lean:0.;
    const double D=Plot.Depth*.5,W=Plot.Width*.5;
    auto Block=[&](double X,double Y,double Z,double A,double B,double C,const TCHAR* Hue,double Roll=0.)
    {
        const auto P=FRotator(0,0,Tilt).RotateVector({X,Y,Z});
        auto* Part=CampScenery::Shape(State,TEXT("Cube"),Plot.Local(P.X,P.Y,P.Z),
            FVector(A,B,C)*.01,Hue,FRotator(0,Plot.Facing,Roll+Tilt));
        Part->ComponentTags.Add(FName(*Lot.Id));
        Parts.Add(Part);
        return Part;
    };
    const TCHAR *Oak=TEXT("815033"),*Birch=TEXT("dcaa6d"),*Slate=TEXT("526871"),*Eave=TEXT("703f2b");
    const bool Ruin=Plot.Repair>0;
    const TCHAR* Shingle=TEXT("426467");
    if (const auto* Vote=State.Story.Find(TEXT("pick_shingles")); Vote && Lot.Id==TEXT("cabin"))
    {
        int32 SlateVotes=0;
        for (int32 Pick:Vote->Picks) SlateVotes+=(Pick==2)-(Pick==1);
        if (SlateVotes>0) Shingle=TEXT("4f526a");
    }
    if (Sign)
    {
        Block(D+20,-W*.33,55,10,10,110,Oak);
        Block(D+20,-W*.33,100,11,94,34,Birch);
    }
    if (Lot.Stage || Ruin)
        Block(0,0,9,2*D+10,2*W+10,18,Ruin?Slate:Oak);
    for (int32 Side:{-1,1})
    {
        const int32 N=Side<0?1:2;
        for (int32 Back:{-1,1})
        {
            const bool Tall=Lot.Stage || (Ruin && Lot.Quarters>=(Back<0?N:N+2));
            const int32 H=Tall?245:Ruin?63:75;
            Block(Back*D,Side*W,H*.5,16,16,H,Tall?Eave:Ruin?Slate:Oak);
            if (!Tall && !Ruin) Block(Back*D,Side*W,H-12,17,17,10,TEXT("f2b744"));
        }
        if (!Lot.Stage && !Ruin)
        {
            Block(0,Side*W,49,D*2,3,3,Birch);
            Block(Side*D,0,49,3,W*2,3,Birch);
            continue;
        }
        const bool Wall=Lot.Stage || Lot.Quarters>=N;
        const bool Front=Lot.Stage || Lot.Quarters>=N+2;
        Block(0,Side*W,30,2*D,14,24,Wall?Oak:Slate);
        Block(-D,Side*W*.5,31,15,W,26,Wall?Oak:Slate);
        if (Wall)
        {
            Block(0,Side*W,239,D*2+20,20,16,Eave);
            Block(0,Side*W,120,16,16,218,Oak);
            Block(-D,Side*W*.5,128,12,W,215,Birch);
            Block(0,Side*W,Lot.Stage==1?79:129,D*2,12,Lot.Stage==1?81:213,TEXT("b87649"));
        }
        if (Front)
        {
            const double Y=Side*(W+53)*.5;
            Block(D,Y,73,14,W-53,110,Birch);
            Block(D,Side*54,125,18,16,231,Oak);
            Block(D,Side*W*.5,235,23,W,17,Eave);
            if (Lot.Stage!=1)
            {
                Block(D,Y,175,13,W-53,99,Birch);
                Block(D+9,Y,156,8,74,75,Oak);
                for (int32 I:{-1,1})
                    Block(D+14,Y+I*17,156,5,28,62,Lot.Stage==3?TEXT("ffbe5e"):Slate);
            }
        }
        if (Lot.Stage>=2)
        {
            Block(0,Side*(W+32)*.5,295,2*D+81,(W+33)*1.105,20,Shingle,Side*25.);
            Block(0,Side*(W+32),237,D*2+86,13,17,Eave);
            for (int32 I=0;I<5;++I)
                Block(Side*D,0,253+I*20,13,(W+10)*(2.-I*.4),22,Oak);
        }
    }
    if (Lot.Stage==3)
    {
        Block(D,0,118,15,96,211,TEXT("34716f"));
        Block(D+13,31,114,12,10,10,TEXT("e9ac47"));
        Block(D+24,0,10,61,126,19,Birch);
        if (Lot.Id!=TEXT("forge")) // The smith already has a working chimney.
        {
            Block(-D*.58,W*.52,316,45,51,159,Slate);
            Block(-D*.58,W*.52,389,56,64,15,TEXT("40515a"));
        }
    }
    if (!Staff) return;
    Block(D+53,W*.74,38,54,84,76,Oak);
    Block(D+53,W*.74,81,67,104,12,Birch);
    FString MeshName=TEXT("/Game/Firelight/Stride/river1/river1");
    if (!FPackageName::DoesPackageExist(MeshName)) MeshName=TEXT("/Game/Settlers/river1/river1");
    if (!FPackageName::DoesPackageExist(MeshName) || !FPackageName::DoesPackageExist(TEXT("/Game/Settlers/M_Weave"))
        || (!Swing.Count() && !Swing.Read(TEXT("Mine1"))) || Swing.Find(TEXT("Instrument"))==INDEX_NONE) return;
    const FString Bramble=TEXT("/Game/Firelight/Villagers/VillageBramble/VillageBramble");
    const auto Path=Lot.Id==TEXT("kitchen") && FPackageName::DoesPackageExist(Bramble)?
        Bramble+TEXT(".VillageBramble"):MeshName+TEXT(".river1");
    auto* Model=LoadObject<USkeletalMesh>(nullptr,*Path);
    auto* Mat=LoadObject<UMaterialInterface>(nullptr,TEXT("/Game/Settlers/M_Weave.M_Weave"));
    if (!Model || !Mat) return;
    Body=NewObject<UPoseableMeshComponent>(&State);
    Body->SetSkinnedAssetAndUpdate(Model);
    Body->SetCollisionEnabled(ECollisionEnabled::NoCollision);
    Body->SetBoundsScale(2);
    for (int32 I=0;I<Model->GetMaterials().Num();++I) Body->SetMaterial(I,Mat);
    Body->SetWorldLocationAndRotation(Plot.Local(D+152,W*.74,0),FRotator(0,Plot.Facing+90,0));
    Body->RegisterComponent();
    Handle=Block(0,0,0,82,5,5,Oak);
    Head=Block(0,0,0,14,17,33,Slate);
    Handle->SetMobility(EComponentMobility::Movable);
    Head->SetMobility(EComponentMobility::Movable);
    CAMP_LOG(Display,TEXT("LOT builder at %s with %d joints"),*Lot.Id,Swing.Count());
}
