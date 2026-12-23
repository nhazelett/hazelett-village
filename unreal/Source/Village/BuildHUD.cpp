#include "Building.h"
#include "Camp.h"
#include "CampScenery.h"
#include "Camera/CameraTypes.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/Canvas.h"
#include "Engine/Engine.h"
#include "Engine/StaticMesh.h"
#include "Engine/Texture2D.h"
#include "Engine/World.h"
#include "GameFramework/PlayerController.h"
#include "GameFramework/SpringArmComponent.h"
#include "Materials/MaterialInstanceDynamic.h"

namespace
{
// One picture for each pattern, then one for each kind of piece.
constexpr int32 Across=10,Down=8;
// The menu is laid out on a 960 by 620 board and scaled to the window.
float BoardScale(FVector2D S) { return float(FMath::Min(S.X/1000.,S.Y/650.)); }

void ShowCursor(APlayerController& PC,bool Show)
{
    PC.bShowMouseCursor=Show;
    if (Show)
    {
        PC.SetInputMode(FInputModeGameAndUI().SetLockMouseToViewportBehavior(EMouseLockMode::DoNotLock)
            .SetHideCursorDuringCapture(false));
        int32 W=0,H=0;
        PC.GetViewportSize(W,H);
        PC.SetMouseLocation(W/2,H/2);
    }
    else PC.SetInputMode(FInputModeGameOnly());
}
}

void Works::Layout(FVector2D Screen,int32 Kind,TArray<FBuildHot>& Out)
{
    Out.Reset();
    const auto& Kit=FBuildKit::Get();
    const float Z=BoardScale(Screen);
    const FVector2f Base(float(Screen.X)*.5f-480*Z,float(Screen.Y)*.5f-310*Z);
    auto Add=[&](float X,float Y,float W,float H,int32 K,int32 P)
    {
        const FVector2f A=Base+FVector2f(X,Y)*Z;
        Out.Add({FBox2f(A,A+FVector2f(W,H)*Z),K,P});
    };
    for (int32 K=0;K<Build::Shapes;++K) Add(16,62+35.5f*K,168,33,K,INDEX_NONE);
    float Y=62;
    for (int32 F=0;F<Kit.Families.Num();++F)
    {
        int32 N=0;
        for (int32 P=0;P<Kit.Patterns.Num();++P)
        {
            if (!Kit.Has(Kind,P) || Kit.Patterns[P].Family!=F) continue;
            if (!N) Y+=17;
            Add(200+74.f*(N%10),Y+63.f*(N/10),68,60,INDEX_NONE,P);
            ++N;
        }
        if (N) Y+=63.f*((N+9)/10)+4;
    }
}

void ACamper::BuildOpen()
{
    auto* PC=Cast<APlayerController>(GetController());
    if (!PC || PC->bShowMouseCursor || InOpening() || Crossing() || bInWood || FitView || !FBuildKit::Get().Valid) return;
    if (bJournal) Journal();
    Locked.Reset();
    bFence=true;
    Builder.On=true;
    if (!Builder.Chosen)
    {
        // Begin with something every new builder can afford.
        const auto& Kit=FBuildKit::Get();
        for (int32 K=0;K<Build::Shapes;++K) Builder.Style[K]=Kit.First(K);
        Builder.Pattern=Builder.Style[Builder.Kind];
        Builder.Chosen=true;
    }
    BuildMenu(true);
}
void ACamper::BuildClose()
{
    if (Builder.Menu) BuildMenu(false);
    Builder.On=Builder.Good=false;
    Builder.Target=0;
    Builder.Held=0;
    bFence=false;
    if (auto* Ghost=Builder.Ghost.Get()) Ghost->SetVisibility(false);
}
void ACamper::BuildMenu(bool Show)
{
    if (Builder.Menu==Show) return;
    Builder.Menu=Show;
    Builder.Held=0;
    if (auto* PC=Cast<APlayerController>(GetController())) ShowCursor(*PC,Show);
}
void ACamper::BuildPick(int32 Kind,int32 Pattern)
{
    const auto& Kit=FBuildKit::Get();
    if (Kind>=0 && Kind<Build::Shapes && Kind!=Builder.Kind)
    {
        Builder.Kind=Kind;
        Builder.Turn=0;
        // Stay with the pattern in hand when the new piece comes in it.
        if (!Kit.Has(Kind,Builder.Pattern)) Builder.Pattern=Builder.Style[Kind];
    }
    if (Kit.Has(Builder.Kind,Pattern)) Builder.Pattern=Pattern;
    for (int32 K=0;K<Build::Shapes;++K) if (Kit.Has(K,Builder.Pattern)) Builder.Style[K]=Builder.Pattern;
}
void ACamper::BuildCycle(int32 Way)
{
    const auto& Kit=FBuildKit::Get();
    const int32 N=Kit.Patterns.Num();
    const int64 Level=Skills.Level(TEXT("building"));
    const auto* State=GetWorld()->GetGameState<ACampState>();
    if (!State) return;
    const auto& Learned=State->Story.Hunt.For(Slot).Patterns;
    for (int32 I=1;I<=N;++I)
    {
        const int32 P=(Builder.Pattern+Way*I+N*I)%N;
        if (!Kit.Has(Builder.Kind,P) || !Kit.Patterns[P].Known(Level,Learned)) continue;
        BuildPick(Builder.Kind,P);
        return;
    }
}
void ACamper::BuildClick()
{
    auto* PC=Cast<APlayerController>(GetController());
    if (!PC) return;
    if (!Builder.Menu)
    {
        if (Builder.Good) ServerBuild(Works::Place,FBuiltPiece(Builder.Plan));
        return;
    }
    float X=0,Y=0;
    int32 W=0,H=0;
    PC->GetViewportSize(W,H);
    if (!PC->GetMousePosition(X,Y)) return;
    TArray<FBuildHot> Spots;
    Works::Layout(FVector2D(W,H),Builder.Kind,Spots);
    for (const auto& Hot:Spots)
        if (Hot.Area.IsInside(FVector2f(X,Y)))
        {
            BuildPick(Hot.Kind,Hot.Pattern);
            const auto* State=GetWorld()->GetGameState<ACampState>();
            if (State && Hot.Pattern!=INDEX_NONE && FBuildKit::Get().Patterns[Hot.Pattern].Known(
                Skills.Level(TEXT("building")),State->Story.Hunt.For(Slot).Patterns))
                BuildMenu(false);
            return;
        }
}
int32 ACamper::NearDoor() const
{
    const auto* State=GetWorld()->GetGameState<ACampState>();
    if (!State || bInWood) return 0;
    int32 Best=0;
    double Near=230.;
    for (const auto& P:State->Works)
        if (Build::Opens(P.Kind))
        {
            const FVector D=Works::ToWorld(P.At())+FVector(0,0,92)-GetActorLocation();
            if (FMath::Abs(D.Z)<100. && D.Size2D()<Near) { Near=D.Size2D(); Best=P.Id; }
        }
    return Best;
}

void ACamper::BuildTick(float Dt)
{
    auto* PC=Cast<APlayerController>(GetController());
    auto* State=GetWorld()->GetGameState<ACampState>();
    if (!PC || !State || !Builder.On) return;
    // The journal, a cutscene or the trail puts the tools away.
    if (!bFence || !State->Field.bOpen) { BuildClose(); return; }
    if (PC->WasInputKeyJustPressed(EKeys::RightMouseButton)) BuildMenu(!Builder.Menu);
    if (Builder.Menu)
    {
        Builder.Good=false;
        BuildGhost();
        return;
    }
    if (PC->bShowMouseCursor) return;
    if (PC->WasInputKeyJustPressed(EKeys::R)) Builder.Turn=(Builder.Turn+1)&3;
    if (PC->WasInputKeyJustPressed(EKeys::MouseScrollUp)) BuildCycle(-1);
    if (PC->WasInputKeyJustPressed(EKeys::MouseScrollDown)) BuildCycle(1);
    if (PC->WasInputKeyJustPressed(EKeys::Q)) BuildPick((Builder.Kind+Build::Shapes-1)%Build::Shapes,INDEX_NONE);
    if (PC->WasInputKeyJustPressed(EKeys::E)) BuildPick((Builder.Kind+1)%Build::Shapes,INDEX_NONE);

    FVector Eye;
    FRotator Facing;
    PC->GetPlayerViewPoint(Eye,Facing);
    FHitResult Hit;
    const FVector Ray=Facing.Vector();
    // Start past the player's own shoulder, so a wall behind them is ignored.
    const double Skip=FMath::Max(0.,FVector::DotProduct(GetActorLocation()-Eye,Ray)-60.);
    const FVector From=Eye+Ray*Skip;
    const double Far=FBuildKit::Get().Reach+200.;
    const bool Seen=GetWorld()->LineTraceSingleByChannel(Hit,From,From+Ray*Far,ECC_Visibility,
        FCollisionQueryParams(SCENE_QUERY_STAT(BuildAim),false,this));
    const FVector At=Seen?Hit.ImpactPoint:From+Ray*Far;
    Builder.Target=Seen && State->WorksView?State->WorksView->Hit(Hit):0;
    if (const auto* Copy=Works::Find(State->Works,Builder.Target); Copy && PC->WasInputKeyJustPressed(EKeys::F))
        BuildPick(Copy->Kind,Copy->Pattern);

    const auto Near=Works::Nearby(State->Works,GetActorLocation(),Far+700.);
    Build::Look View{Works::ToSpot(From),Works::ToSpot(At),Builder.Turn,!Seen};
    Builder.Plan=Build::Piece();
    Builder.Good=false;
    // A place that can be built beats one that can't close by, so the reason
    // still shows when the player means it. Out of reach is never meant.
    auto Snag=[&](const Build::Piece& P)
    {
        if (FVector::Dist(GetActorLocation(),Works::ToWorld(Build::Handle(P)))>FBuildKit::Get().Reach) return 400.;
        return Works::Refuse(*State,*this,P).IsEmpty()?0.:90.;
    };
    if (Build::Suggest(Builder.Kind,Builder.Pattern,View,Near,Works::Soil,Snag,Builder.Plan))
    {
        Builder.Hint=Works::Refuse(*State,*this,Builder.Plan);
        Builder.Good=Builder.Hint.IsEmpty();
    }
    else
    {
        Builder.Plan.Kind=INDEX_NONE;
        Builder.Hint=Builder.Kind==Build::Door?TEXT("Look at a doorway."):Build::Slope(Builder.Kind)?
            TEXT("Look just above the top of a wall."):TEXT("Look at the ground or at something you've built.");
    }
    BuildGhost();

    if (Builder.Target && PC->IsInputKeyDown(EKeys::X))
    {
        Builder.Held+=Dt;
        if (Builder.Held>=Works::HoldSeconds && !Builder.Spent)
        {
            FBuiltPiece Request;
            Request.Id=Builder.Target;
            ServerBuild(Works::Remove,Request);
            Builder.Spent=true;
        }
    }
    else { Builder.Held=0; Builder.Spent=false; }
}

// Looking up at a roof swings the usual camera down into the grass. While
// building it stays above the meadow and level with the player's head. Around
// buildings it also drifts back out after a doorway instead of snapping.
void ACamper::BuildCamera(float Dt,FMinimalViewInfo& View)
{
    Builder.Lift=FMath::FInterpTo(Builder.Lift,Building()?1.f:0.f,Dt,9.f);
    if (Builder.Lift<.005f) Builder.Lift=0;
    const auto* Arm=FindComponentByClass<USpringArmComponent>();
    const auto* State=GetWorld()->GetGameState<ACampState>();
    if (!Arm || !State || bInWood || FitView || InOpening() ||
        (!Builder.Lift && !Works::Covers(State->Works,GetActorLocation(),500.)))
    {
        Builder.Room=-1;
        return;
    }
    const FVector Pivot=Arm->GetComponentLocation()+Arm->TargetOffset;
    FVector Eye=Pivot-View.Rotation.Vector()*Arm->TargetArmLength+View.Rotation.RotateVector(Arm->SocketOffset);
    const double Lowest=FMath::Max(Works::Soil(Eye.X,Eye.Y)+165.,GetActorLocation().Z+60.);
    if (Builder.Lift && Eye.Z<Lowest)
    {
        const double Back=FMath::Max(150.,double(Arm->TargetArmLength)*FMath::Cos(FMath::DegreesToRadians(double(View.Rotation.Pitch))));
        FVector High=Pivot-FRotator(0,View.Rotation.Yaw,0).Vector()*Back;
        High.Z=Lowest;
        Eye=FMath::Lerp(Eye,High,double(Builder.Lift));
    }
    FHitResult Hit;
    const float Room=GetWorld()->SweepSingleByChannel(Hit,Pivot,Eye,FQuat::Identity,Arm->ProbeChannel,
        FCollisionShape::MakeSphere(Arm->ProbeSize),FCollisionQueryParams(SCENE_QUERY_STAT(BuildCamera),false,this))?Hit.Time:1.f;
    // In at once, so a wall is never seen through, and slowly back out.
    Builder.Room=Room<Builder.Room || Builder.Room<0?Room:FMath::FInterpTo(Builder.Room,Room,Dt,5.f);
    View.Location=FMath::Lerp(Pivot,Eye,double(Builder.Room));
}

// With a wall close behind, the camera ends up at the back of the head. The
// player's own body steps out of their view until there is room again.
void ACamper::BuildClear(APlayerController& PC,const FMinimalViewInfo& View)
{
    auto* State=GetWorld()->GetGameState<ACampState>();
    const double Gap=FVector::Dist(View.Location,GetActorLocation()+FVector(0,0,68));
    const bool Close=State && !bInWood && !FitView && !InOpening() && Gap<(Builder.Close?150.:125.) &&
        (Building() || Works::Covers(State->Works,GetActorLocation(),60.));
    Builder.Close=Close;
    // Anything put away or swapped while hidden is given back as well.
    for (const auto& Part:Builder.Hidden) PC.HiddenPrimitiveComponents.Remove(Part);
    Builder.Hidden.Reset();
    if (!Close) return;
    TArray<AActor*> All;
    GetAttachedActors(All,true,true);
    All.Add(this);
    for (auto* Actor:All)
    {
        TInlineComponentArray<UPrimitiveComponent*> Parts(Actor);
        for (auto* Part:Parts)
        {
            if (Part==Builder.Ghost.Get()) continue;
            PC.HiddenPrimitiveComponents.Add(Part);
            Builder.Hidden.Add(Part);
        }
    }
}

// The piece itself, standing where it would go.
void ACamper::BuildGhost()
{
    auto* Ghost=Builder.Ghost.Get();
    const bool Show=!Builder.Menu && Builder.Plan.Kind>=0 && !Builder.Held;
    if (!Ghost)
    {
        if (!Show) return;
        Ghost=NewObject<UStaticMeshComponent>(this);
        Ghost->SetUsingAbsoluteLocation(true);
        Ghost->SetUsingAbsoluteRotation(true);
        Ghost->SetUsingAbsoluteScale(true);
        Ghost->SetCollisionProfileName(TEXT("NoCollision"));
        Ghost->SetCastShadow(false);
        Ghost->SetupAttachment(GetRootComponent());
        Ghost->RegisterComponent();
        Builder.Ghost=Ghost;
        Builder.GhostName.Reset();
    }
    Ghost->SetVisibility(Show);
    if (!Show) return;
    const FString Name=Works::MeshName(Build::Body,Builder.Plan)+(Builder.Good?TEXT("+"):TEXT("-"));
    if (Name!=Builder.GhostName)
    {
        Builder.GhostName=Name;
        auto* Model=CampScenery::Model(Name.LeftChop(1));
        Ghost->SetStaticMesh(Model);
        Ghost->EmptyOverrideMaterials();
        // A place that won't work turns the whole piece red.
        if (auto* Red=!Builder.Good && Model?CampScenery::Shader(TEXT("M_BuildNo")):nullptr)
            for (int32 I=0;I<Ghost->GetNumMaterials();++I) Ghost->SetMaterial(I,Red);
    }
    auto Pose=Works::BodyPose(Builder.Plan);
    Pose.SetScale3D(FVector(1.002));
    Ghost->SetWorldTransform(Pose);
}

void ACampHUD::BuildPicture(int32 Tile,float X,float Y,float Size,float Shade)
{
    if (!BuildSheet) BuildSheet=LoadObject<UTexture2D>(nullptr,TEXT("/Game/Firelight/Land/T_BuildSheet.T_BuildSheet"),nullptr,LOAD_NoWarn | LOAD_Quiet);
    if (!BuildSheet) { DrawRect(FLinearColor(.24f*Shade,.17f*Shade,.10f*Shade,1),X,Y,Size,Size); return; }
    DrawTexture(BuildSheet,X,Y,Size,Size,float(Tile%Across)/Across,float(Tile/Across)/Down,1.f/Across,1.f/Down,
        FLinearColor(Shade,Shade,Shade,1),BLEND_Opaque);
}

namespace
{
const FLinearColor Leather(.024f,.014f,.009f,.965f),Hide(.075f,.043f,.024f,1),Gold(.89f,.55f,.20f),Cream(1,.90f,.70f),
    Dim(.55f,.47f,.36f),Good(.42f,.93f,.55f),Bad(1,.42f,.28f);
}

void ACampHUD::DrawBuildMenu(const ACampState& State,const ACamper& Camper)
{
    const auto& Kit=FBuildKit::Get();
    const auto& B=Camper.Builder;
    const FVector2D Screen(Canvas->SizeX,Canvas->SizeY);
    const float Z=BoardScale(Screen);
    const float L=float(Screen.X)*.5f-480*Z,T=float(Screen.Y)*.5f-310*Z;
    auto* Font=GEngine->GetSmallFont();
    auto Write=[&](const FString& S,float X,float Y,FLinearColor C,float Size){ DrawText(S,C,L+X*Z,T+Y*Z,Font,Size*Z); };
    DrawRect(Gold,L-3*Z,T-3*Z,966*Z,626*Z);
    DrawRect(Leather.CopyWithNewOpacity(1),L,T,960*Z,620*Z);
    Write(TEXT("Village workshop"),18,14,Gold,1.7f);
    Write(TEXT("Pick a piece on the left, then a pattern. Everything you take down is paid back in full."),236,22,Cream,1.f);

    float MX=-1,MY=-1;
    PlayerOwner->GetMousePosition(MX,MY);
    TArray<FBuildHot> Spots;
    Works::Layout(Screen,B.Kind,Spots);
    const int64 Level=Camper.Skills.Level(TEXT("building"));
    const auto& Learned=State.Story.Hunt.For(Camper.Slot).Patterns;
    int32 Shown=B.Pattern,Family=INDEX_NONE;
    for (const auto& Hot:Spots)
    {
        const auto A=Hot.Area.Min;
        const auto Size=Hot.Area.GetSize();
        const bool Over=Hot.Area.IsInside(FVector2f(MX,MY));
        if (Hot.Kind!=INDEX_NONE)
        {
            const bool Mine=Hot.Kind==B.Kind;
            DrawRect(Mine?Gold:Over?Hide*1.9f:Hide,A.X,A.Y,Size.X,Size.Y);
            BuildPicture(Kit.Patterns.Num()+Hot.Kind,A.X+2*Z,A.Y+2*Z,29*Z);
            DrawText(Kit.Shapes[Hot.Kind].Name,Mine?Leather.CopyWithNewOpacity(1):Cream,A.X+40*Z,A.Y+9*Z,Font,1.05f*Z);
            continue;
        }
        const auto& P=Kit.Patterns[Hot.Pattern];
        if (P.Family!=Family)
        {
            Family=P.Family;
            DrawText(Kit.Families[Family].Name,Gold,A.X,A.Y-16*Z,Font,1.f*Z);
        }
        const bool Locked=!P.Known(Level,Learned);
        if (Over) Shown=Hot.Pattern;
        if (Over || Hot.Pattern==B.Pattern) DrawRect(Hot.Pattern==B.Pattern?Gold:Cream,A.X-2*Z,A.Y-2*Z,Size.X+4*Z,Size.Y+4*Z);
        DrawRect(Hide,A.X,A.Y,Size.X,Size.Y);
        BuildPicture(Hot.Pattern,A.X+4*Z,A.Y,60*Z,Locked?.22f:1.f);
        if (Locked)
        {
            const FString Mark=P.Found.Len()?FString(TEXT("Find it")):FString::Printf(TEXT("Lv %d"),P.Level);
            float W=0,H=0;
            GetTextSize(Mark,W,H,Font,1.f*Z);
            DrawText(Mark,Cream,A.X+(Size.X-W)*.5f,A.Y+(Size.Y-H)*.5f,Font,1.f*Z);
        }
    }
    const auto& P=Kit.Patterns[Shown];
    const bool Locked=!P.Known(Level,Learned);
    const int32 Wood=Kit.Wood(B.Kind,Shown),Stone=Kit.Stone(B.Kind,Shown);
    FString Line=FString::Printf(TEXT("%s        %d wood    %d stone"),*Kit.Title(B.Kind,Shown),Wood,Stone);
    if (Locked && P.Found.Len()) Line=Kit.Title(B.Kind,Shown)+TEXT("        The Old Stump can teach you this one");
    else if (Locked) Line+=FString::Printf(TEXT("        Opens at Building level %d"),P.Level);
    Write(Line,200,590,Locked?Dim:Cream,1.2f);
    Write(FString::Printf(TEXT("Village stock   %d wood   %d stone"),State.Field.Wood,State.Field.Stone),690,592,Gold,1.f);
}

void ACampHUD::DrawBuilder(const ACampState& State,const ACamper& Camper)
{
    const auto& B=Camper.Builder;
    auto* Font=GEngine->GetSmallFont();
    const float W=Canvas->SizeX,H=Canvas->SizeY,Z=FMath::Max(.8f,FMath::Min(W/1180.f,H/700.f));
    auto Middle=[&](const FString& S,float Y,FLinearColor C,float Size)
    {
        float TW=0,TH=0;
        GetTextSize(S,TW,TH,Font,Size*Z);
        DrawRect(Leather,(W-TW)*.5f-14*Z,Y-6*Z,TW+28*Z,TH+12*Z);
        DrawText(S,C,(W-TW)*.5f,Y,Font,Size*Z);
    };
    if (!Camper.Building())
    {
        if (Camper.bFence || PlayerOwner->bShowMouseCursor) return;
        if (const auto* Door=Works::Find(State.Works,Camper.NearDoor()))
            Middle(Door->Open?TEXT("E   Close"):TEXT("E   Open"),H-132*Z,Cream,1.15f);
        if (B.Until>GetWorld()->GetTimeSeconds() && !B.Note.IsEmpty()) Middle(B.Note,H-168*Z,Gold,1.1f);
        return;
    }
    if (B.Menu) { DrawBuildMenu(State,Camper); return; }

    const auto& Kit=FBuildKit::Get();
    const auto* Take=B.Held>0?Works::Find(State.Works,B.Target):nullptr;
    // An outline reads at any distance and in any light.
    if (Take || B.Plan.Kind>=0)
    {
        const auto Tint=Take?Gold:B.Good?Good:Bad;
        for (const auto& Box:Works::Boxes(Take?*Take:B.Plan))
        {
            FVector2D C[8];
            bool Whole=true;
            for (int32 I=0;I<8;++I)
                Whole&=PlayerOwner->ProjectWorldLocationToScreen(Box.TransformPosition(FVector(I&1?50:-50,I&2?50:-50,I&4?50:-50)),C[I]);
            if (!Whole) continue;
            for (int32 I=0;I<8;++I) for (int32 M:{1,2,4})
                if (!(I&M)) DrawLine(C[I].X,C[I].Y,C[I|M].X,C[I|M].Y,Tint.CopyWithNewOpacity(.8f),1.6f*Z);
        }
    }
    DrawRect(Cream,W*.5f-7*Z,H*.5f-Z,14*Z,2*Z);
    DrawRect(Cream,W*.5f-Z,H*.5f-7*Z,2*Z,14*Z);

    // Every kind of piece along the bottom, with the one in hand lit up.
    constexpr float Cell=44,Whole=Cell*int32(Build::Shapes);
    const float Left=W*.5f-Whole*Z*.5f,Row=H-104*Z;
    DrawRect(Leather,Left-8*Z,Row-34*Z,Whole*Z+16*Z,Cell*Z+42*Z);
    for (int32 K=0;K<Build::Shapes;++K)
    {
        const float X=Left+Cell*Z*K;
        if (K==B.Kind) DrawRect(Gold,X,Row,Cell*Z,Cell*Z);
        BuildPicture(Kit.Patterns.Num()+K,X+3*Z,Row+3*Z,(Cell-6)*Z,K==B.Kind?1.f:.55f);
    }
    BuildPicture(B.Pattern,Left,Row-30*Z,26*Z);
    const int32 Wood=Kit.Wood(B.Kind,B.Pattern),Stone=Kit.Stone(B.Kind,B.Pattern);
    const bool Enough=State.Field.Wood>=Wood && State.Field.Stone>=Stone;
    DrawText(Kit.Title(B.Kind,B.Pattern),Cream,Left+34*Z,Row-25*Z,Font,1.15f*Z);
    const FString Cost=FString::Printf(TEXT("%d wood   %d stone      Village stock   %d   /   %d"),Wood,Stone,State.Field.Wood,State.Field.Stone);
    float CW=0,CH=0;
    GetTextSize(Cost,CW,CH,Font,1.f*Z);
    DrawText(Cost,Enough?Cream:Bad,Left+Whole*Z-CW-4*Z,Row-24*Z,Font,1.f*Z);
    Middle(TEXT("Click  Place     Wheel  Pattern     Q  E  Piece     R  Turn     F  Copy     Hold X  Take down     Right click  All patterns     B  Done"),
        H-36*Z,Cream,.95f);

    const bool Fresh=B.Until>GetWorld()->GetTimeSeconds() && !B.Note.IsEmpty();
    const FString Line=Take?TEXT("Taking it down"):Fresh?B.Note:B.Hint;
    if (!Line.IsEmpty()) Middle(Line,Row-74*Z,Take || Fresh?Gold:Bad,1.15f);
    if (Take) DrawRect(Gold,W*.5f-90*Z,Row-46*Z,180*Z*FMath::Min(1.f,B.Held/Works::HoldSeconds),4*Z);
}
