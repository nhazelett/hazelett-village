#include "Camp.h"
#include "Engine/World.h"
#include "Engine/Canvas.h"
#include "Engine/Engine.h"
#include "GameFramework/PlayerController.h"
#include "CanvasItem.h"
#include "GlobalRenderResources.h"
#include "DrawDebugHelpers.h"

using namespace Timber;
namespace
{
int Hover(APlayerController* PC)
{
    int W,H;
    PC->GetViewportSize(W,H);
    float X=0,Y=0;
    if (!PC->GetMousePosition(X,Y)) return -1;
    const double L=W*.5-290, T=H*.5-110;
    if (X>=L && X<L+580 && Y>=T-50 && Y<T-8) return Count+int((X-L)/194);
    if (X<L || X>=L+580 || Y<T || Y>=T+264) return -1;
    const int Index=int((X-L)/290)+2*int((Y-T)/44);
    return Index<Count?Index:-1;
}
void Cursor(APlayerController* PC,bool Show)
{
    PC->bShowMouseCursor=Show;
    if (Show)
    {
        PC->SetInputMode(FInputModeGameAndUI().SetHideCursorDuringCapture(false));
        int W,H;
        PC->GetViewportSize(W,H);
        PC->SetMouseLocation(W/2,H/2);
    }
    else PC->SetInputMode(FInputModeGameOnly());
}
}
void ACamper::BuildMenu()
{
    auto* PC=Cast<APlayerController>(GetController());
    if (!PC || (PC->bShowMouseCursor && !Builder.Menu)) return;
    if (Builder.Active) {BuildClose(); return;}
    Locked.Reset();
    Builder.Active=Builder.Menu=true;
    Builder.Until=0;
    Cursor(PC,true);
}
void ACamper::BuildClose()
{
    if (!Builder.Active) return;
    if (auto* PC=Cast<APlayerController>(GetController())) Cursor(PC,false);
    Builder=FCursor();
}
void ACamper::BuildSelect(int32 Kind)
{
    if (Kind<0 || Kind>=CatalogSize) return;
    Builder.Plan.Hint=TEXT("Aim at a building spot");
    Builder.Kind=Kind;
    Builder.Turn=0;
    Builder.Active=true;
    if (Builder.Menu)
    {
        Builder.Menu=false;
        if (auto* PC=Cast<APlayerController>(GetController())) Cursor(PC,false);
    }
    Builder.Until=0;
}
void ACamper::BuildClick()
{
    if (!Builder.Active) {GatherPress();return;}
    if (Builder.Menu)
    {
        if (auto* PC=Cast<APlayerController>(GetController()))
        {
            const int Index=Hover(PC);
            if (Index>=Count) Builder.Kind=(Index-Count)*Count+Builder.Kind%Count;
            else if (Index>=0) BuildSelect(Builder.Kind/Count*Count+Index);
        }
    }
    else SubmitPiece();
}
void ACamper::SubmitPiece()
{
    if (!Builder.Plan.Allowed()) return;
    ServerBuild(Place,Builder.Kind,Builder.Turn,Builder.Aim,Builder.Target,Builder.Plan.Piece.Pack());
}
void ACamper::UseNearby()
{
    if (Builder.Menu) return;
    if (auto* GS=GetWorld()->GetGameState<ACampState>())
        if (auto* P=Find(GS->Parts,Builder.DoorId))
        {
            ServerBuild(Toggle,0,0,FVector::ZeroVector,P->Id,P->Pack());
            return;
        }
    if (!Builder.Active) GatherPress();
}
void ACamper::BuildTick(float Dt)
{
    auto* PC=Cast<APlayerController>(GetController());
    auto* GS=GetWorld()->GetGameState<ACampState>();
    if (!PC || !GS || GS->Kit.Prices.Num()!=CatalogSize) return;
#if !UE_BUILD_SHIPPING
    if (Session.Expected && FParse::Param(FCommandLine::Get(),TEXT("BuildProof"))) {BuildProof(Dt);return;}
#endif
    Builder.DoorId=0;
    double Near=275;
    for (const auto& P:GS->Parts)
        if (P.Kind==Door)
        {
            const double D=FVector::Distance(P.At()+FVector(0,0,95),GetActorLocation());
            if (D<Near) { Near=D; Builder.DoorId=P.Id; }
        }
    if (!Builder.Active) return;
    if (PC->WasInputKeyJustPressed(EKeys::M))
    {
        Builder.Kind=(Builder.Kind+Count)%CatalogSize;
        Builder.Turn=0;
    }
    const int Tab=Builder.Kind/Count*Count;
    const FKey Keys[]={EKeys::One,EKeys::Two,EKeys::Three,EKeys::Four,EKeys::Five,EKeys::Six,EKeys::Seven,
        EKeys::Eight,EKeys::Nine,EKeys::Zero,EKeys::L,EKeys::F};
    for (int K=0;K<Count;++K) if (PC->WasInputKeyJustPressed(Keys[K])) BuildSelect(Tab+K);
    if (PC->WasInputKeyJustPressed(EKeys::RightMouseButton))
    {
        Builder.Menu=!Builder.Menu;
        Builder.Pickup=0;
        Cursor(PC,Builder.Menu);
    }
    // Visible in the picker and while aiming, without placing claim posts in the world.
    for (int I=0;I<192;++I)
    {
        const FVector Center(GS->Kit.VillageCenter,0);
        const FVector P=Center+FRotator(0,I*1.875,0).Vector()*GS->Kit.Radius;
        if (FVector::Dist2D(GetActorLocation(),P)>1800) continue;
        const FVector Q=Center+FRotator(0,(I+1)*1.875,0).Vector()*GS->Kit.Radius;
        DrawDebugLine(GetWorld(),P+FVector(0,0,14),Q+FVector(0,0,14),FColor(236,174,76),false,0,0,3);
    }
    if (Builder.Menu) return;
    if (PC->WasInputKeyJustPressed(EKeys::R)) Builder.Turn=(Builder.Turn+1)%4;
    if (PC->WasInputKeyJustPressed(EKeys::MouseScrollUp)) BuildSelect(Tab+(Builder.Kind+Count-1)%Count);
    if (PC->WasInputKeyJustPressed(EKeys::MouseScrollDown)) BuildSelect(Tab+(Builder.Kind+1)%Count);
    FVector Eye;
    FRotator Facing;
    PC->GetPlayerViewPoint(Eye,Facing);
    FHitResult Hit;
    const FVector Ray=Facing.Vector();
    FCollisionQueryParams Query(SCENE_QUERY_STAT(BuildAim),false,this);
    Query.bReturnFaceIndex=true;
    const bool HasHit=GetWorld()->LineTraceSingleByChannel(Hit,Eye,Eye+Ray*1750,ECC_Visibility,Query);
    Builder.Target=HasHit?GS->HitPiece(Hit):0;
    Builder.Aim=HasHit?Hit.ImpactPoint:Eye+Ray*1500;
    Builder.Plan=Check(*GS,*this,Builder.Kind,Builder.Turn,Builder.Aim,Builder.Target);
    if (!HasHit) Builder.Plan.Hint=TEXT("Aim down at a building spot");
    if (PC->WasInputKeyJustPressed(EKeys::N))
    {
        if (auto* HUD=Cast<ACampHUD>(PC->GetHUD())) HUD->OpenCarving(Builder.Target);
        return;
    }
    if (Builder.Target && PC->IsInputKeyDown(EKeys::X))
    {
        if (Builder.Pickup!=Builder.Target)
        {
            Builder.Pickup=Builder.Target;
            Builder.Held=0;
            ServerBuild(BeginPickup,0,0,FVector::ZeroVector,Builder.Target,0);
        }
        const double Before=Builder.Held;
        Builder.Held+=Dt;
        if (Before<.8 && Builder.Held>=.8) ServerBuild(Remove,0,0,FVector::ZeroVector,Builder.Target,0);
    }
    else { Builder.Pickup=0; Builder.Held=0; }
}

void ACampHUD::DrawBuilder(const ACampState& State,const ACamper& Local)
{
    const auto& B=Local.Builder;
    if (State.Kit.Prices.Num()!=CatalogSize) return;
    const float W=Canvas->SizeX,H=Canvas->SizeY;
    const FLinearColor Ink(.016,.032,.027,.94),Gold(1,.68f,.27f),Cream(1,.94f,.78f),Mint(.36f,1,.70f);
    auto Text=[&](FString S,float X,float Y,FLinearColor C,float Scale=1.f)
    {DrawText(S,C,X,Y,GEngine->GetSmallFont(),Scale);};
    auto Center=[&](FString S,float Y,FLinearColor C)
    {
        float Width,Height;
        GetTextSize(S,Width,Height,GEngine->GetSmallFont(),1.08f);
        DrawRect(Ink,(W-Width)*.5f-14,Y-7,Width+28,32);
        Text(S,(W-Width)*.5f,Y,C,1.08f);
    };
    if (!B.Menu && !State.Signs.IsEmpty())
    {
        FVector Eye;
        FRotator View;
        PlayerOwner->GetPlayerViewPoint(Eye,View);
        for (const auto& Sign:State.Signs)
        {
            const auto* WallPart=Find(State.Parts,Sign.Piece);
            if (!WallPart || FVector::DistSquared(WallPart->At(),Local.GetActorLocation())>1500.*1500.) continue;
            const FVector Anchor=WallPart->At()+WallPart->Normal()*19+FVector(0,0,WallPart->Kind==Wall?158.:224.);
            if (FVector::DotProduct(Eye-Anchor,WallPart->Normal())<=0) continue;
            FVector2D At;
            if (!PlayerOwner->ProjectWorldLocationToScreen(Anchor,At)) continue;
            FHitResult Hit;
            if (GetWorld()->LineTraceSingleByChannel(Hit,Eye,Anchor,ECC_Visibility,
                FCollisionQueryParams(SCENE_QUERY_STAT(SignSight),false,&Local)) && State.HitPiece(Hit)!=Sign.Piece) continue;
            const float Scale=FMath::Clamp(945./FVector::Dist(Eye,Anchor),.65,1.4);
            float TW,TH;
            GetTextSize(Sign.Name,TW,TH,GEngine->GetSmallFont(),Scale);
            const float L=At.X-TW/2-16*Scale,T=At.Y-TH/2-6*Scale;
            DrawRect(FLinearColor(.07,.027,.012,1),L-2,T-2,TW+32*Scale+4,TH+12*Scale+4);
            DrawRect(FLinearColor(.29,.105,.032,1),L,T,TW+32*Scale,TH+12*Scale);
            for (float DX:{6*Scale,TW+23*Scale}) DrawRect(Gold,L+DX,At.Y-2,3*Scale,3*Scale);
            Text(Sign.Name,At.X-TW/2,At.Y-TH/2,Cream,Scale);
        }
    }
    if (B.Active)
    {
        const FVector2D Here(Local.GetActorLocation());
        const double Left=State.Kit.Radius-(Here-State.Kit.VillageCenter).Size();
        const bool Fire=(Here-State.Kit.BonfireCenter).Size()<=State.Kit.BonfireRadius;
        if (Left>=0 || Fire)
        {
            const double Meters=FMath::Max(Left,State.Kit.BonfireRadius-(Here-State.Kit.BonfireCenter).Size());
            Center(FString::Printf(TEXT("%s   |   Walk outward %.0f m to open land"),Fire?TEXT("Bonfire reserve"):TEXT("Village reserve"),FMath::CeilToDouble(Meters/100)),85,Gold);
        }
        else Center(TEXT("Open land   |   Build together"),85,Mint);
    }
    if (B.Menu)
    {
        const float X=W*.5f-290,Y=H*.5f-110;
        DrawRect(Ink,X-16,Y-98,612,406);
        DrawRect(Gold,X-16,Y-98,612,3);
        Text(TEXT("Village workshop"),X,Y-84,Gold,1.44f);
        Text(TEXT("M   Material        B   Close"),X+367,Y-79,Cream);
        const int32 Hot=Hover(PlayerOwner);
        const int Tier=B.Kind/Count;
        const TCHAR* Labels[]={TEXT("Wood    /    2 storeys"),TEXT("Timber    /    3 storeys"),TEXT("Stone    /    4 storeys")};
        for (int I=0;I<TierCount;++I)
        {
            const float Left=X+194*I;
            DrawRect(Tier==I?Gold:Hot==Count+I?FLinearColor(.09,.25,.19):FLinearColor(.055,.092,.08),Left,Y-50,188,40);
            Text(Labels[I],Left+12,Y-39,Tier==I?Ink:Cream,1.03f);
        }
        for (int I=0;I<Count;++I)
        {
            const auto& C=State.Kit.Prices[Tier*Count+I];
            const float Left=X+290*(I%2),Top=Y+44*(I/2);
            DrawRect(Hot==I?FLinearColor(.09,.25,.19,.98):FLinearColor(.045,.074,.064,.99),Left,Top,284,39);
            const FString K=I==11?TEXT("F"):I==10?TEXT("L"):FString::FromInt((I+1)%10);
            Text(K,Left+10,Top+10,Gold,1.05f);
            Text(C.Label,Left+33,Top+10,Cream,1.04f);
            const bool Enough=State.Field.Wood>=C.Wood && State.Field.Stone>=C.Stone;
            Text(FString::Printf(TEXT("%dw   %ds"),C.Wood,C.Stone),Left+210,Top+11,Enough?Mint:FLinearColor(1,.44f,.34f));
        }
        Text(TEXT("w   wood     s   stone"),X,Y+274,Cream);
        Text(TEXT("N   Aim at a wall or entry to carve a sign"),X+230,Y+274,Gold);
        return;
    }
    if (B.Active)
    {
        const auto& Cost=State.Kit.Prices[B.Kind];
        const bool OK=B.Plan.Allowed();
        FLinearColor Shade=OK?FLinearColor(.08,1,.45,.18):FLinearColor(1,.08,.035,.2);
        const auto* Pick=B.Pickup?Find(State.Parts,B.Pickup):nullptr;
        if (Pick) Shade=Gold;
        const auto& P=Pick?*Pick:B.Plan.Piece;
        for (const auto& Box:Boxes(P))
        {
            FVector2D Points[8];
            bool Show=true;
            for (int I=0;I<8;++I)
            {
                const FVector Sign(I&1?.5:-.5,I&2?.5:-.5,I&4?.5:-.5);
                Show&=PlayerOwner->ProjectWorldLocationToScreen(Box.Center+Box.Rot.RotateVector(Box.Size*Sign),Points[I]);
            }
            if (!Show) continue;
            TArray<FCanvasUVTri> Triangles;
            for (int Mask:{1,2,4})
            {
                const int A=Mask==1?2:1,C=Mask==4?2:4;
                for (int Start:{0,Mask})
                    for (int Mid:{A,C})
                    {
                        auto& Tri=Triangles.AddDefaulted_GetRef();
                        Tri.V0_Pos=Points[Start];
                        Tri.V1_Pos=Points[Start|Mid];
                        Tri.V2_Pos=Points[Start|A|C];
                        Tri.V0_Color=Tri.V1_Color=Tri.V2_Color=Shade.CopyWithNewOpacity(.16f);
                    }
            }
            FCanvasTriangleItem Faces(Triangles,GWhiteTexture);
            Faces.BlendMode=SE_BLEND_Translucent;
            Canvas->DrawItem(Faces);
            for (int I=0;I<8;++I) for (int M:{1,2,4}) if (!(I&M))
                DrawLine(Points[I].X,Points[I].Y,Points[I|M].X,Points[I|M].Y,Shade.CopyWithNewOpacity(.97f),1.7f);
        }
        DrawRect(Cream,W/2-7,H/2-1,14,2);
        DrawRect(Cream,W/2-1,H/2-7,2,14);
        Center(FString::Printf(TEXT("%s     %d wood    %d stone     |     %s"),*Cost.Label,Cost.Wood,Cost.Stone,
            Pick?TEXT("Reclaiming"):OK?TEXT("Click to place"):*B.Plan.Hint),H-79,Pick?Gold:OK?Mint:FLinearColor(1,.55,.41));
        if (Pick) DrawRect(Gold,W*.5-108,H-55,216*FMath::Min(1.,B.Held/.8),4);
        Center(TEXT("M  Material    Wheel  Piece    R  Rotate    N  Sign    Hold X  Refund    Right click  Menu    B  Exit"),H-36,Cream);
    }
    if (B.Until>GetWorld()->GetTimeSeconds()) Center(B.Message,H-120,Gold);
    else if (B.DoorId && !B.Active)
    {
        if (auto* P=Find(State.Parts,B.DoorId))
            Center(P->Open?TEXT("E   Close door"):TEXT("E   Open door"),H-48,Gold);
    }
}
