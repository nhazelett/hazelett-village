#include "Building.h"
#include "Camp.h"
#include "CampJournal.h"
#include "CampScenery.h"
#include "ValleyScene.h"
#include "Components/InstancedStaticMeshComponent.h"
#include "Components/PointLightComponent.h"
#include "Engine/StaticMesh.h"
#include "Materials/MaterialInstanceDynamic.h"

FWorksView::FWorksView(ACampState& Owner):State(Owner)
{
    Solid.Mesh=Make(TEXT("BuiltSolid"),true);
    Trim.Mesh=Make(TEXT("BuiltTrim"),true);
}

UInstancedStaticMeshComponent* FWorksView::Make(FName Name,bool Hard)
{
    auto* M=NewObject<UInstancedStaticMeshComponent>(&State,Name);
    M->SetMobility(EComponentMobility::Movable);
    M->SetCanEverAffectNavigation(false);
    M->SetGenerateOverlapEvents(false);
    M->SetCollisionProfileName(Hard?TEXT("BlockAll"):TEXT("NoCollision"));
    if (Hard)
    {
        M->SetNetAddressable();
        M->SetStaticMesh(LoadObject<UStaticMesh>(nullptr,TEXT("/Engine/BasicShapes/Cube.Cube")));
        M->SetHiddenInGame(true);
        M->SetCastShadow(false);
        M->CanCharacterStepUpOn=ECB_Yes;
        M->ComponentTags.Add(TEXT("Built"));
    }
    M->RegisterComponent();
    return M;
}

// Change only what moved, so a new wall never makes the floor under someone's
// feet blink out for a frame.
void FWorksView::Sync(FBatch& Batch,const TArray<FTransform>& Next)
{
    auto* M=Batch.Mesh.Get();
    if (!M) return;
    auto& Old=Batch.Drawn;
    const int32 Shared=FMath::Min(Old.Num(),Next.Num());
    bool Moved=false;
    for (int32 I=0;I<Shared;++I)
        if (!Old[I].Equals(Next[I],.001))
        {
            M->UpdateInstanceTransform(I,Next[I],true,false,true);
            Moved=true;
        }
    for (int32 I=Old.Num()-1;I>=Next.Num();--I) M->RemoveInstance(I);
    if (Next.Num()>Shared)
        M->AddInstances(TArray<FTransform>(Next.GetData()+Shared,Next.Num()-Shared),false,true,false);
    if (Moved) M->MarkRenderStateDirty();
    Old=Next;
}

int32 FWorksView::Hit(const FHitResult& Trace) const
{
    return Trace.GetComponent() && Trace.GetComponent()==Solid.Mesh.Get() && Ids.IsValidIndex(Trace.Item)?Ids[Trace.Item]:0;
}

void FWorksView::Refresh()
{
    const auto& All=State.Works;
    TArray<FTransform> Hard,Ends;
    Ids.Reset();
    for (const auto& P:All) for (const auto& Box:Works::Boxes(P)) { Hard.Add(Box); Ids.Add(P.Id); }

    TMap<FString,TArray<FTransform>> Next;
    TMap<int32,FVector> Lamps,Earth;
    TSet<int32> Wisps;
    const bool Seen=CampScenery::Visible(State);
    auto Show=[&](const FString& Name,const FTransform& Pose)
    {
        if (!Seen) return false;
        const bool* Known=HasArt.Find(Name);
        if (!(Known?*Known:HasArt.Add(Name,CampScenery::Model(Name)!=nullptr))) return false;
        Next.FindOrAdd(Name).Add(Pose);
        return true;
    };
    TSet<uint64> Floors;
    for (const auto& P:All) if (P.Kind==Build::Floor) Floors.Add(Build::Plan::Key(P.X,P.Y,P.Z));
    TMap<int32,double> Kept;
    for (const auto& P:All)
    {
        // Plain blocks stand in when the kit's models are not installed.
        if (!Show(Works::MeshName(Build::Body,P),Works::BodyPose(P)) && Seen)
            Next.FindOrAdd(FString::Printf(TEXT("Plain_%d"),FBuildKit::Get().Patterns[P.Pattern].Family)).Append(Works::Boxes(P));
        const FVector At=Works::ToWorld(P.At());
        if (P.Kind==Build::Lantern)
        {
            const auto& Name=FBuildKit::Get().Patterns[P.Pattern].Id;
            const FVector Flame=Name==TEXT("post") || Name==TEXT("wisplight")?FVector(0,34,160):Name==TEXT("beacon")?FVector(0,0,140):FVector(0,0,188);
            if (Name==TEXT("wisplight")) Wisps.Add(P.Id);
            Lamps.Add(P.Id,At+FRotator(0,90.*P.Turn,0).RotateVector(Flame));
        }
        if (!Build::OnGround(P.Kind) || P.Kind==Build::Lantern) continue;
        const double* Known=Ground.Find(P.Id);
        const double Low=Kept.Add(P.Id,Known?*Known:Build::Beneath(P,Works::Soil).Low);
        // A wall on a floor has no grass of its own to clear.
        bool Indoors=false;
        if (Build::Edge(P.Kind))
            for (const int32 Side:{0,2})
            {
                const auto D=Build::Dir(P.Turn+Side);
                Indoors|=Floors.Contains(Build::Plan::Key(P.X+2*D.X,P.Y+2*D.Y,P.Z));
            }
        if (At.Z<Low+190. && !Indoors) Earth.Add(P.Id,At);
        if (P.Kind!=Build::Floor) continue;
        // A raised first floor stands on stone. A balcony doesn't.
        const double Drop=At.Z-Build::Skirt-Low;
        bool First=Drop>3. && Drop<=222.;
        for (int32 Z=P.Z-24;First && Z>P.Z-60;--Z) First=!Floors.Contains(Build::Plan::Key(P.X,P.Y,Z));
        if (!First) continue;
        for (double Z=0;Z<Drop;Z+=100.) Show(Works::MeshName(Build::Footing,P),FTransform(At-FVector(0,0,Build::Skirt+Z)));
        Ends.Add(FTransform(FRotator::ZeroRotator,At-FVector(0,0,Build::Skirt+Drop*.5),FVector(1.94,1.94,Drop*.01)));
    }
    Ground=MoveTemp(Kept);
    Build::Join(All,[&](const Build::Part& P)
    {
        const FTransform Home(FRotator(0,90.*P.Turn,0),Works::ToWorld(P.At));
        Show(Works::MeshName(P.Kind,All[P.From]),Home);
        Build::Solids(P,[&](const Build::Box& B)
            { Ends.Add(FTransform(FRotator::ZeroRotator,Works::ToWorld(B.At),Works::ToWorld(B.Size)*.01)*Home); });
    });
    Sync(Solid,Hard);
    Sync(Trim,Ends);

    // Wild grass gives way to a floor and comes back when it is taken up.
    if (State.Valley)
    {
        TArray<FVector> Changed;
        for (const auto& Row:Soil) if (!Earth.Contains(Row.Key)) Changed.Add(Row.Value);
        for (const auto& Row:Earth) if (!Soil.Contains(Row.Key)) Changed.Add(Row.Value);
        for (const auto& At:Changed) State.Valley->BuiltAt(At);
        State.Valley->Prune(State,Changed);
        Soil=MoveTemp(Earth);
    }
    if (!Seen) return;

    for (auto& Row:Next)
    {
        auto* Batch=Batches.Find(Row.Key);
        if (!Batch)
        {
            Batch=&Batches.Add(Row.Key);
            auto* M=Make(FName(*Row.Key),false);
            Batch->Mesh=M;
            if (Row.Key.StartsWith(TEXT("Plain_")))
            {
                static const TCHAR* Hues[]={TEXT("b07c4a"),TEXT("8f8b82"),TEXT("e6d9b8"),TEXT("a4553f")};
                CampScenery::GroundShape(*M,Hues[FCString::Atoi(*Row.Key.Mid(6))&3]);
                CAMP_LOG(Warning,TEXT("BUILD_ART missing, showing %s"),*Row.Key);
            }
            else M->SetStaticMesh(CampScenery::Model(Row.Key));
        }
        Sync(*Batch,Row.Value);
    }
    for (auto& Row:Batches) if (!Next.Contains(Row.Key)) Sync(Row.Value,{});

    for (auto It=Lights.CreateIterator();It;++It)
        if (!Lamps.Contains(It.Key()))
        {
            if (It.Value().IsValid()) It.Value()->DestroyComponent();
            It.RemoveCurrent();
        }
    for (const auto& Row:Lamps)
    {
        if (Lights.Contains(Row.Key)) continue;
        auto* Light=NewObject<UPointLightComponent>(&State);
        Light->SetMobility(EComponentMobility::Movable);
        Light->SetWorldLocation(Row.Value);
        Light->SetLightColor(Wisps.Contains(Row.Key)?FLinearColor(.30f,1.f,.72f):FLinearColor(1,.483f,.135f));
        Light->SetIntensity(2600.f);
        Light->SetAttenuationRadius(720.f);
        Light->SetCastShadows(false);
        Light->MaxDrawDistance=6000.f;
        Light->MaxDistanceFadeRange=1200.f;
        Light->RegisterComponent();
        Lights.Add(Row.Key,Light);
    }
}

void ACampState::RefreshBuilt()
{
    if (!HasActorBegunPlay() && !IsActorBeginningPlay()) return;
    if (Built.IsEmpty() && !WorksView) return;
    Works.clear();
    Works.reserve(Built.Num());
    for (const auto& Row:Built) Works.push_back(Row.Open());
    if (!WorksView) WorksView=MakeShared<FWorksView>(*this);
    WorksView->Refresh();
}
