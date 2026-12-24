#include "Camp.h"
#include "LotWork.h"
#include "VillageSquare.h"
#include "CampJournal.h"
#include "CampScenery.h"
#include "Components/PoseableMeshComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Components/InstancedStaticMeshComponent.h"
#include "Engine/SkeletalMesh.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "GameFramework/PlayerController.h"
#include "Camera/PlayerCameraManager.h"
#include "Materials/MaterialInterface.h"
#include "Misc/PackageName.h"

// Garden beds, cottages and fences in an older save may occupy the
// newly covered ground. In that case keep the original stage and its
// steps until that ground is free. Both layouts have the same entrance.
bool VillageSquare::ClearRear(const ACampState& State)
{
    const auto* Plot=FVillagePlan::Get().Lots.Find(TEXT("pavilion"));
    if (!Plot) return false;
    const auto Centre=Orchestra(*Plot);
    constexpr double Reach=Radius*Across+22.;
    for (const auto& Bed:State.Story.Farm.Beds)
    {
        const auto Delta=FRotator(0,Bed.Facing,0).UnrotateVector(Centre-Bed.At).GetAbs()-FVector(Bed.Extent());
        if (Delta.ComponentMax(FVector::ZeroVector).SizeSquared2D()<=Reach*Reach) return false;
    }
    for (const auto& Fence:State.Trade.Fences)
    {
        const auto Half=Fence.Along();
        const auto P=Fence.Point();
        if (FMath::PointDistToSegmentSquared(Centre,P-Half,P+Half)<=FMath::Square(Reach+10.)) return false;
    }
    for (const auto& Home:State.Story.Town.Homes)
        if (FVector::DistSquared2D(Home.At,Centre)<=FMath::Square(Reach+214.)) return false;
    return true;
}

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
    FString Key=Staff+FString::FromInt(Story.Town.Porch)+(Story.Campaign()?TEXT("C"):TEXT("P"));
    const bool Compact=Story.Day>=9 && !VillageSquare::ClearRear(State);
    if (Compact) Key+=TEXT("small");
    if (Story.Done(TEXT("push_cart"))) Key+=TEXT("+");
    if (const auto* Vote=Story.Find(TEXT("pick_shingles")))
        for (int Pick:Vote->Picks) Key+=FString::FromInt(Pick);
    for (const auto& Lot:Sites.Lots)
    {
        Key+=FString::Printf(TEXT("/%s%d%d"),*Lot.Id,Lot.Stage,Lot.Quarters);
        if (const auto* Look=Story.Look(Lot.Plot())) Key+=Look->Id;
    }
    if (Shown!=Key)
    {
        Shown=Key;
        // Keep the rest of the street in place while one site changes.
        TMap<FString,FLotAppearance> Next;
        TArray<const FLotState*> Rebuild;
        auto Include=[&](const FLotState& Lot)
        {
            const auto* Look=Story.Look(Lot.Plot());
            const bool Sign=!Story.Campaign() && &Lot==Sites.Sign();
            if (!Story.Campaign() && !Lot.Stage && !Lot.Plot().Repair && !Sign && Staff!=Lot.Id && !Look) return;
            if (Lot.Id==TEXT("kitchen") && !Story.Done(TEXT("push_cart"))) return;
            FString Stamp=FString::Printf(TEXT("%d%d%d%d%d"),Lot.Stage,Lot.Quarters,int(Sign),
                int(Staff==Lot.Id),int(Story.Campaign()));
            if (Look) Stamp+=Look->Id;
            if (Compact && Lot.Id==TEXT("pavilion")) Stamp+=TEXT("small");
            if (Lot.Id==TEXT("band_house")) Stamp+=FString::FromInt(Story.Town.Porch);
            if (Lot.Id==TEXT("cabin"))
                if (const auto* Vote=Story.Find(TEXT("pick_shingles")))
                    for (int Pick:Vote->Picks) Stamp+=FString::FromInt(Pick);
            if (Drawn.FindRef(Lot.Id).Key!=Stamp) Rebuild.Add(&Lot);
            Next.Add(Lot.Id,FLotAppearance{Stamp,LotWork::Finished(Lot)});
        };
        FLotState Old;
        Old.Id=TEXT("forge");
        if (Story.Campaign() && !Sites.Find(Old.Id) && FVillagePlan::Get().Lots.Contains(Old.Id)) Include(Old);
        for (const auto& Lot:Sites.Lots)
            if (FVillagePlan::Get().Lots.Contains(Lot.Id)) Include(Lot);
        for (const auto& Pair:Drawn)
        {
            if (Next.FindRef(Pair.Key).Key==Pair.Value.Key) continue;
            const auto* Lot=Sites.Find(Pair.Key);
            if (Story.Campaign() && Lot && LotWork::Finished(*Lot) && !Pair.Value.Done)
                Reveal(State,Pair.Key);
            const FName Id(*Pair.Key);
            for (int I=Parts.Num()-1;I>=0;--I)
            {
                auto* Part=Parts[I].Get();
                if (Part && !Part->ComponentHasTag(Id)) continue;
                if (Part && !LotWork::Retain(*this,Pair.Key,*Part)) Part->DestroyComponent();
                Parts.RemoveAtSwap(I);
            }
            Exteriors.Remove(Pair.Key);
            if (Body.IsValid() && Body->ComponentHasTag(Id))
            {
                Body->DestroyComponent();
                Body.Reset();
            }
        }
        Drawn=MoveTemp(Next);
        for (const auto* Lot:Rebuild)
            Build(State,*Lot,!Story.Campaign() && Lot==Sites.Sign(),Staff==Lot->Id);
    }
    LotWork::Update(State,*this);
    // The camera behind a player can fall inside a house or behind one. Clear
    // away any house it lands in and any that stands between them and the lens.
    if (Story.HasHunt())
    {
        const auto* PC=State.GetWorld()->GetFirstPlayerController();
        const auto* Pawn=PC && PC->IsLocalController()?Cast<ACamper>(PC->GetPawn()):nullptr;
        TSet<FName> Obscuring;
        if (Pawn && PC->PlayerCameraManager && PC->GetViewTarget()==Pawn)
        {
            const auto Eye=PC->PlayerCameraManager->GetCameraLocation();
            const bool Aiming=Pawn->HasBowOut();
            const auto Chest=Pawn->GetActorLocation()+FVector(0,0,48);
            for (const auto& Lot:Sites.Lots)
            {
                const auto& Plot=Lot.Plot();
                const auto Facing=Plot.Facing+(Lot.Id==TEXT("band_house")?Story.Town.Porch*FVillagePlan::Get().Porch:0.);
                const FRotator Turn(0,Facing,0);
                const auto From=Turn.UnrotateVector(Eye-Plot.Centre);
                const auto To=Turn.UnrotateVector(Chest-Plot.Centre);
                // Porches and eaves reach a little past the walls.
                const double Reach=Aiming?19.:48.;
                const auto Roof=FVector(0,0,Lot.Id==TEXT("town_hall")?845.:450.);
                const FVector Margin(Plot.Depth*.5+Reach,Plot.Width*.5+Reach,0);
                const FBox Bounds(-Margin,Margin+Roof);
                // Open sides need no clearing, and nobody indoors loses the room they are in.
                // Standing right against a wall is still outside.
                const FVector Walls(Plot.Depth*.5,Plot.Width*.5,0);
                // The kitchen has a roof and shelves to hide behind, so it clears even for a cook inside.
                const bool Stall=Lot.Id==TEXT("kitchen");
                const bool Open=Lot.Id==TEXT("pavilion") ||
                    (!Stall && FBox(-Walls,Walls+Roof).IsInside(To));
                // A talk is framed on purpose, so a house behind the speaker stays.
                // Both shoulders count, or a corner could cover all but a sliver of the player.
                const FVector Eaves=Stall?FVector(30,30,0):FVector::ZeroVector;
                const FBox Core(-Walls-Eaves,Walls+Eaves+Roof);
                const FVector Shoulder=FVector::CrossProduct(To-From,FVector::UpVector).GetSafeNormal()*20.;
                bool Behind=false;
                if (!Pawn->InLesson && Pawn->TalkBlend<=0)
                    for (double Side:{-1.,0.,1.})
                    {
                        const auto Edge=To+Shoulder*Side;
                        Behind|=FMath::LineBoxIntersection(Core,From,Edge,Edge-From);
                        // The awning hangs out over the counter, above the heads of the customers.
                        if (Stall) Behind|=FMath::LineBoxIntersection(FBox(FVector(Walls.X,-Walls.Y-30,175),
                            FVector(Walls.X+110,Walls.Y+30,330)),From,Edge,Edge-From);
                    }
                if (Aiming?Bounds.IsInside(From) || FMath::LineBoxIntersection(Bounds,From,To,To-From):!Open && (Bounds.IsInside(From) || Behind))
                    Obscuring.Add(FName(*Lot.Id));
            }
        }
        for (const auto& Part:Parts)
            if (Part.IsValid() && Part->ComponentTags.Num())
            {
                const bool Hide=Obscuring.Contains(Part->ComponentTags[0]);
                if (Hide!=bool(Part->bHiddenInGame)) Part->SetHiddenInGame(Hide);
            }
        // Nor should the lens end up inside a villager. A talk sets its own distance.
        const bool Roaming=Pawn && PC->PlayerCameraManager && PC->GetViewTarget()==Pawn && !Pawn->InLesson && Pawn->TalkBlend<=0;
        const auto Lens=Roaming?PC->PlayerCameraManager->GetCameraLocation():FVector::ZeroVector;
        TArray<UPoseableMeshComponent*> People;
        State.GetComponents(People);
        for (auto* Person:People)
        {
            const auto Gap=Lens-Person->GetComponentLocation();
            const double Big=FMath::Max(1.,Person->GetComponentScale().Z);
            const bool Inside=Roaming && Gap.Size2D()<90.*Big && Gap.Z>-20. && Gap.Z<230.*Big;
            if (Inside!=bool(Person->bHiddenInGame)) Person->SetHiddenInGame(Inside);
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

void FLotScene::Harden(ACampState& State)
{
    constexpr double Inset=12, Tall=400;
    const auto& Story=State.Story;
    if (!Story.Campaign()) return;
    // The original floor and sloped entrance are the front of the
    // stage. Add the same solid walk and rear deck on every machine,
    // including the headless host. No test for the private art here.
    if (State.StageFloor.Num()>=2 && !VillageSquare::ClearRear(State))
    {
        // Replication may put the garden or fences one frame behind
        // the building. Leave the original floor and ramp in place.
        while (State.StageFloor.Num()>2) State.StageFloor.Pop()->DestroyComponent();
    }
    else if (State.StageFloor.Num()==2)
    {
        using namespace VillageSquare;
        const auto& Plot=FVillagePlan::Get().Lots.FindChecked(TEXT("pavilion"));
        const double Z=LaterDays::Stage;
        const auto Back=Orchestra(Plot);
        const auto Bridge=Plot.Local((WalkStart+WalkEnd)*.5,0,Z*.5);
        auto* Deck=CampScenery::Block(State,TEXT("StageBack"),TEXT("Cylinder"),Back+FVector(0,0,Z*.5),
            FVector(Radius*Along*.02,Radius*Across*.02,Z*.01));
        auto* Walk=CampScenery::Block(State,TEXT("StageWalk"),TEXT("Cube"),Bridge,
            FVector(WalkStart-WalkEnd,WalkWidth,Z)*.01);
        const FRotator Facing(0,Plot.Facing,0);
        Deck->SetWorldRotation(Facing);
        Walk->SetWorldRotation(Facing);
        State.StageFloor.Add(Deck);
        State.StageFloor.Add(Walk);
        if (State.HasAuthority())
        {
            for (TActorIterator<ACamper> It(State.GetWorld());It;++It)
            {
                const auto Here=It->GetActorLocation();
                if (Here.Z<0. || Here.Z>=Z+60) continue;
                const auto D=Facing.UnrotateVector(Here-Back);
                const auto W=Facing.UnrotateVector(Here-Bridge).GetAbs();
                if (FMath::Square(D.X/Along)+FMath::Square(D.Y/Across)<FMath::Square(Radius+28.) ||
                    (W.X<(WalkStart-WalkEnd)*.5+28. && W.Y<WalkWidth*.5+28.))
                    It->SetActorLocation({Here.X,Here.Y,Here.Z+Z+2.},false,nullptr,ETeleportType::TeleportPhysics);
            }
        }
    }
    for (const auto& Lot:Story.Sites.Lots)
    {
        // The kitchen and the pavilion are open, and the old shed is a ruin.
        if (Lot.Stage<3 || Lot.Id==TEXT("kitchen") || Lot.Id==TEXT("pavilion") || Lot.Id==TEXT("old_shed") ||
            !FVillagePlan::Get().Lots.Contains(Lot.Id)) continue;
        const auto& Plot=Lot.Plot();
        const FRotator Turn(0,Plot.Facing+(Lot.Id==TEXT("band_house")?Story.Town.Porch*FVillagePlan::Get().Porch:0.),0);
        const FVector Half(Plot.Depth*.5-Inset,Plot.Width*.5-Inset,Tall*.5);
        auto& Wall=Solid.FindOrAdd(Lot.Id);
        if (!Wall.IsValid())
            Wall=CampScenery::Block(State,FName(*(TEXT("LotWall_")+Lot.Id)),TEXT("Cube"),
                Plot.Centre+FVector(0,0,Half.Z),Half*.02);
        if (!Wall->GetComponentRotation().Equals(Turn,.1)) Wall->SetWorldRotation(Turn);
        if (!State.HasAuthority()) continue;
        // Anybody caught inside, by the last nail or by an older save, is put on the doorstep.
        for (TActorIterator<ACamper> It(State.GetWorld());It;++It)
        {
            const FVector P=Turn.UnrotateVector(It->GetActorLocation()-Plot.Centre);
            if (FMath::Abs(P.X)>=Half.X || FMath::Abs(P.Y)>=Half.Y || P.Z<0 || P.Z>=Tall) continue;
            const FVector Step=Plot.Door+Turn.RotateVector(FVector(0,FMath::Clamp(P.Y,-150.,150.),0));
            It->SetActorLocation(FVector(Step.X,Step.Y,It->GetActorLocation().Z+4),false,nullptr,ETeleportType::TeleportPhysics);
        }
    }
}

void FLotScene::Build(ACampState& State,const FLotState& Lot,bool Sign,bool Staff)
{
    auto Plot=Lot.Plot();
    // Four posts and a roof, open on every side.
    const bool Market=Lot.Id==TEXT("kitchen") || Lot.Id==TEXT("pavilion");
    if (Lot.Id==TEXT("kitchen") && !State.Story.Done(TEXT("push_cart"))) return;
    // The frame goes up by hand. Once the roof is on, show the finished pavilion.
    if (Lot.Id==TEXT("pavilion") && State.Story.Campaign() && Lot.Stage>=2)
    {
        if (VillageSquare::ClearRear(State))
        {
            LotWork::Stage(State,*this,Plot);
            return;
        }
        if (CampScenery::Model(TEXT("NamingPavilion")))
        {
            auto* Real=CampScenery::Piece(State,TEXT("NamingPavilion"),FTransform(FRotator(0,Plot.Facing-90,0),
                Plot.Local(45,0,0),FVector(1.75,1.75,1.35)));
            Real->ComponentTags.Add(FName(*Lot.Id));
            Parts.Add(Real);
            CAMP_LOG(Display,TEXT("LOT pavilion kept clear for saved work"));
            return;
        }
    }
    if (Lot.Id==TEXT("band_house")) Plot.Facing+=State.Story.Town.Porch*FVillagePlan::Get().Porch;
    const double D=Plot.Depth*.5,W=Plot.Width*.5;
    // Batch the stationary timbers by paint. Each batch still belongs to
    // one building, so the camera can hide just that building while aiming.
    TMap<FString,UInstancedStaticMeshComponent*> Kits;
    auto Block=[&](double X,double Y,double Z,double A,double B,double C,const TCHAR* Hue,double Roll=0.)
    {
        auto*& Part=Kits.FindOrAdd(FString(Hue));
        if (!Part)
        {
            Part=NewObject<UInstancedStaticMeshComponent>(&State);
            Part->SetCollisionProfileName(TEXT("NoCollision"));
            Part->SetGenerateOverlapEvents(false);
            Part->SetCanEverAffectNavigation(false);
            CampScenery::GroundShape(*Part,Hue);
            Part->ComponentTags.Add(FName(*Lot.Id));
            Part->RegisterComponent();
            Parts.Add(Part);
        }
        Part->AddInstance(FTransform(FRotator(0,Plot.Facing,Roll),Plot.Local(X,Y,Z),FVector(A,B,C)*.01));
    };
    const TCHAR *Oak=TEXT("815033"),*Birch=TEXT("dcaa6d"),*Slate=TEXT("526871"),*Eave=TEXT("703f2b");
    // The gable slopes away beneath the owl. Project a short oak
    // landing from the ridge and brace its outer end on the rafter.
    if (Lot.Stage==3 && Lot.Id==TEXT("band_house"))
    {
        Block(D+19,44,345,47,53,8,Oak);
        Block(D+32,47,350,13,31,4,Birch);
        Block(D+23,25,326,13,12,44,Eave);
        Block(D+23,44,323,11,54,8,Oak, -40.);
        for (double Side:{33.,61.}) Block(D+32,Side,349,15,3,6,Slate);
    }
    const bool Ruin=Plot.Repair>0;
    const TCHAR* Shingle=TEXT("426467");
    const auto* Design=State.Story.Look(Plot);
    // Earlier checkpoints and direct chapter previews can have the
    // finished lot without a vote. Never write a choice into that save.
    if (State.Story.Campaign() && Lot.Stage==3 && !Design && !Plot.Looks.IsEmpty())
        Design=&Plot.Looks[0];
    if (State.Story.Campaign() && LotWork::Draw(State,*this,Lot,Plot,Design))
    {
        if (Staff) Worker(State,Plot);
        return;
    }
    if (Design)
    {
        Birch=*Design->Wall;
        Shingle=*Design->Roof;
        Eave=*Design->Trim;
    }
    // The host already saves and replicates the choice and build stage.
    // The optional art pack is visual only. Preserve signs, work and fallback shapes.
    if (Lot.Stage==3 && Design && !Sign && !Staff)
    {
        const FString Asset=TEXT("VillageLot_")+Design->Id;
        if (auto* Model=CampScenery::Model(Asset))
        {
            auto* Exterior=NewObject<UStaticMeshComponent>(&State);
            Exterior->SetCollisionProfileName(TEXT("NoCollision"));
            Exterior->SetGenerateOverlapEvents(false);
            Exterior->SetCanEverAffectNavigation(false);
            Exterior->SetStaticMesh(Model);
            const auto Scale=Lot.Id==TEXT("town_hall")?
                FVector(VillageSquare::HallDepth,VillageSquare::HallScale,VillageSquare::HallScale):FVector::OneVector;
            Exterior->SetWorldTransform(FTransform(FRotator(0,Plot.Facing,0),Plot.Centre,Scale));
            Exterior->ComponentTags.Add(FName(*Lot.Id));
            Exterior->RegisterComponent();
            Parts.Add(Exterior);
            Exteriors.Add(Lot.Id);
            CAMP_LOG(Display,TEXT("LOT exterior %s %s"),*Lot.Id,*Asset);
            return;
        }
    }
    const bool Loft=Design && Design->Shape==TEXT("loft");
    const bool Double=Design && Design->Shape==TEXT("double");
    const bool Crooked=Design && Design->Shape==TEXT("crooked");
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
    if (Lot.Stage || Ruin) Block(0,0,9,2*D+10,2*W+10,18,Ruin?Slate:Oak);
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
        // Leave the stall open so the pie shelf and its makers remain visible.
        if (Market)
        {
            Block(0,Side*W,240,D*2+24,17,16,Eave);
            Block(Side*D,0,241,17,W*2+10,17,Eave);
            Block(D,Side*W,75,20,20,29,Birch);
            Block(-D,Side*W*.5,53,15,W,75,Oak);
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
            Block(0,Side*W,Lot.Stage==1?79:129,D*2,12,Lot.Stage==1?81:213,Birch);
            if (Lot.Stage>=2)
            {
                for (int I:{-1,1})
                {
                    const double X=D*.5*I;
                    Block(X,Side*(W+7),151,81,9,90,Eave);
                    for (int Pane:{-1,1})
                        Block(X+Pane*18,Side*(W+12),151,29,5,73,TEXT("e4a455"));
                    Block(X,Side*(W+15),156,75,5,6,Oak);
                    Block(X,Side*(W+13),105,98,27,9,Oak);
                }
                Block(0,Side*(W+7),41,2*D,11,9,Eave);
            }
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
                Block(D+9,Y,156,8,79,84,Eave);
                for (int32 I:{-1,1})
                {
                    Block(D+14,Y+I*17,156,5,28,67,Lot.Stage==3?TEXT("ffbe5e"):TEXT("ae916d"));
                    Block(D+11,Y+I*48,156,8,15,81,Shingle);
                    Block(D+17,Y+I*48,181,5,14,6,Oak);
                }
                Block(D+17,Y,161,7,72,6,Oak);
                Block(D+15,Y,113,32,105,9,Eave);
                Block(D+11,Y,199,17,91,8,Oak);
                Block(D+10,Y,45,12,W-63,9,Eave);
                if (Lot.Stage==3 && !Ruin)
                {
                    Block(D+27,Y,119,17,75,11,Oak);
                    for (int I=-2;I<=2;++I)
                    {
                        const int Z=129+(I%2)*4;
                        Block(D+26,Y+I*14,Z,13,13,14,TEXT("64794c"),I*14);
                        Block(D+27,Y+I*14,Z+8,8,8,9,I%2?TEXT("ffdda3"):TEXT("bc5f50"),I*26);
                    }
                }
            }
        }
    }
    if (Lot.Stage>=2)
    {
        // Shape the roof to the chosen card and the actual width of the lot.
        // The two gables meet in a valley. A loft has a raised knee wall.
        const double Base=Market?287.:244.;
        const double Lift=Loft?76.:0.;
        const double Eaves=Base+Lift;
        for (int Side:{-1,1})
        {
            if (Eaves>244.)
            {
                const double Z=(Eaves+244.)*.5;
                Block(Side*D,0,Z,16,W*2,Eaves-244.,Birch);
                Block(0,Side*W,Z,D*2,16,Eaves-244.,Birch);
                for (int J:{-1,1}) Block(Side*D,Side*W*J,Z,21,21,Eaves-238.,Eave);
            }
            Block(0,Side*W,Eaves,2*D+48,17,17,Eave);
            Block(Side*(D+6),0,Eaves,18,2*W,14,Eave);
            if (Market)
                for (int I=-5;I<=5;++I)
                    Block(Side*(D+13),I*W/5.5,237,14,2*W/11.,I%2?29:36,I%2?Shingle:Birch);
        }
        for (int I=0;I<(Double?2:1);++I)
        {
            const double Span=Double?W*.5:W;
            const double Centre=Double?Span*(2*I-1):0.;
            const double Peak=Centre+(Crooked?W*.28:0.);
            const double Rise=Double?90.+24.*I:Loft?89.:W*.64;
            const double Ridge=Eaves+Rise;
            for (int Side:{-1,1})
            {
                const bool Outer=!Double || (I==0)==(Side<0);
                const double Run=Span+Side*(Centre-Peak);
                const double Angle=FMath::RadiansToDegrees(FMath::Atan2(Rise,Run));
                const double Extra=Outer?29.:0.;
                const double Pitch=Rise/Run;
                const double Length=(Run+Extra)*FMath::Sqrt(1.+Pitch*Pitch);
                const double Mid=Peak+Side*(Run+Extra)*.5,Z=Ridge-(Run+Extra)*Pitch*.5;
                Block(0,Mid,Z+3,2*D+67,Length+3,17,Shingle,Side*Angle);
                for (int End:{-1,1})
                {
                    Block(End*(D+34),Mid,Z,11,Length+10,23,Eave,Side*Angle);
                    Block(End*(D+40),Mid,Z+2,4,Length+8,5,Birch,Side*Angle);
                }
                if (Outer) Block(0,Peak+Side*(Run+Extra),Eaves-Extra*Pitch,2*D+78,13,18,Eave);
                for (int Band=1;Band<5;++Band)
                {
                    const double Offset=(Run+Extra)*Band/5.;
                    Block(0,Peak+Side*Offset,Ridge+14-Offset*Pitch,2*D+64,5,9,Shingle,Side*Angle);
                }
                for (int Strip=0;Strip<10;++Strip)
                {
                    const double U=Strip*.1;
                    Block(Side*D,FMath::Lerp(Centre,Peak,U),Eaves+(U+.05)*Rise,14,
                        2*Span*(1.-U),Rise*.1+1,Birch);
                }
                Block(Side*(D+9),Peak,Eaves+Rise*.46,10,13,Rise*.93,Eave);
            }
            Block(0,Peak,Ridge+12,2*D+81,21,17,Eave);
            const double Pane=Loft?Eaves-40:Eaves+Rise*.33;
            Block(D+17,Peak,Pane,8,42,42,Eave,45);
            Block(D+22,Peak,Pane,5,29,29,TEXT("ffcc78"),45);
            for (int Angle:{0,90}) Block(D+26,Peak,Pane,4,5,40,Oak,Angle);
        }
        if (!Ruin && !Market)
        {
            Block(-D*.58,W*.52,Eaves+85,45,51,181,Slate);
            Block(-D*.58,W*.52,Eaves+167,56,64,15,TEXT("40515a"));
        }
    }
    if (Lot.Stage==3 && !Market)
    {
        Block(D,0,118,15,99,211,Eave);
        for (int I=-2;I<=2;++I) Block(D+6,I*18,118,8,17,203,Shingle);
        for (int I:{-1,1}) Block(D+11,-19,122+I*71,9,44,8,Eave);
        Block(D+12,0,220,24,126,12,Eave);
        Block(D+13,31,114,12,10,10,TEXT("e9ac47"));
        Block(D+24,0,10,61,126,19,Oak);
        Block(D+50,0,5,42,151,10,Slate);
    }
    if (!Staff) return;
    Block(D+53,W*.74,38,54,84,76,Oak);
    Block(D+53,W*.74,81,67,104,12,Birch);
    Worker(State,Plot);
}

void FLotScene::Worker(ACampState& State,const FPlot& Plot)
{
    const TCHAR *Oak=TEXT("815033"),*Slate=TEXT("526871");
    const double D=Plot.Depth*.5,W=Plot.Width*.5;
    FString MeshName=TEXT("/Game/Firelight/Stride/river1/river1");
    if (!FPackageName::DoesPackageExist(MeshName)) MeshName=TEXT("/Game/Settlers/river1/river1");
    if (!FPackageName::DoesPackageExist(MeshName) || !FPackageName::DoesPackageExist(TEXT("/Game/Settlers/M_Weave"))
        || (!Swing.Count() && !Swing.Read(TEXT("Mine1"))) || Swing.Find(TEXT("Instrument"))==INDEX_NONE) return;
    const FString Bramble=TEXT("/Game/Firelight/Villagers/VillageBramble/VillageBramble");
    const auto Path=Plot.Id==TEXT("kitchen") && FPackageName::DoesPackageExist(Bramble)?
        Bramble+TEXT(".VillageBramble"):MeshName+TEXT(".river1");
    auto* Model=LoadObject<USkeletalMesh>(nullptr,*Path);
    auto* Mat=LoadObject<UMaterialInterface>(nullptr,TEXT("/Game/Settlers/M_Weave.M_Weave"));
    if (!Model || !Mat) return;
    Body=NewObject<UPoseableMeshComponent>(&State);
    Body->ComponentTags.Add(FName(*Plot.Id));
    Body->SetSkinnedAssetAndUpdate(Model);
    Body->SetCollisionEnabled(ECollisionEnabled::NoCollision);
    Body->SetBoundsScale(2);
    for (int32 I=0;I<Model->GetMaterials().Num();++I) Body->SetMaterial(I,Mat);
    Body->SetWorldLocationAndRotation(Plot.Local(D+152,W*.74,0),FRotator(0,Plot.Facing+90,0));
    Body->RegisterComponent();
    Handle=CampScenery::Shape(State,TEXT("Cube"),Plot.Centre,{.82,.05,.05},Oak);
    Head=CampScenery::Shape(State,TEXT("Cube"),Plot.Centre,{.14,.17,.33},Slate);
    Handle->ComponentTags.Add(FName(*Plot.Id));
    Head->ComponentTags.Add(FName(*Plot.Id));
    Parts.Add(Handle.Get());
    Parts.Add(Head.Get());
    Handle->SetMobility(EComponentMobility::Movable);
    Head->SetMobility(EComponentMobility::Movable);
    CAMP_LOG(Display,TEXT("LOT builder at %s with %d joints"),*Plot.Id,Swing.Count());
}
