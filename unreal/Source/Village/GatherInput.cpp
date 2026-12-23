#include "Camp.h"
#include "Engine/Canvas.h"
#include "Engine/Engine.h"
#include "Engine/World.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "GameFramework/PlayerController.h"

void ACamper::GatherPress()
{
    auto* PC=Cast<APlayerController>(GetController());
    auto* GS=GetWorld()->GetGameState<ACampState>();
    if (InOpening() || Crossing() || bInWood || !Locked.IsEmpty() || !PC || FitView || PC->bShowMouseCursor || !GS)
    {
        Locked.Reset();
        return;
    }
    if (GS->Story.CanPetSoot(GetActorLocation()) || (GS->Story.Day!=1 && GS->Baxter && GS->Dog.CanPet(GS->StageTime(),GetActorLocation())))
    {
        ServerPet();
        return;
    }
    const int I=GS->Field.Nearest(GetActorLocation());
    if (I!=INDEX_NONE)
    {
        const auto& Site=GS->Field.At(I);
        if (!Skills.Gate(Site.Requirement).IsEmpty() || !GS->Story.ToolGate(Site.Id,Slot).IsEmpty()) return;
        Locked=Site.Id;
        NextRequest=0;
        ApproachTime=0;
    }
}
void ACamper::GatherTick(float Dt)
{
    auto* GS=GetWorld()->GetGameState<ACampState>();
    if (GS && GS->bNeedLayout && !bRequestedClearing && Slot && GetController())
    {
        bRequestedClearing=true;
        ServerRequestClearing();
    }
#if !UE_BUILD_SHIPPING
    if (Session.Expected>0 && FParse::Param(FCommandLine::Get(),TEXT("GatherProof"))) GatherProof(Dt);
#endif
    auto* PC=Cast<APlayerController>(GetController());
    if (Locked.IsEmpty()) return;
    const int I=GS?GS->Field.Find(Locked):INDEX_NONE;
    if (!PC || FitView || PC->bShowMouseCursor || I==INDEX_NONE || !GS->Field.At(I).InReach(GetActorLocation()) ||
        PC->IsInputKeyDown(EKeys::W) || PC->IsInputKeyDown(EKeys::A) ||
        PC->IsInputKeyDown(EKeys::S) || PC->IsInputKeyDown(EKeys::D) || GetCharacterMovement()->IsFalling())
    {
        Locked.Reset();
        return;
    }
    const FGatherSite& Site=GS->Field.At(I);
    if (!Site.Loose() && NextRequest==0)
    {
        const FVector Offset=Site.Point-GetActorLocation();
        const double Range=Offset.Size2D();
        const double Ideal=Site.Contact(I,GetActorLocation()).Stance;
        const double Gap=Range-Ideal;
        // Step to the working side of the target, without teleporting through
        // another camper or locking the player in a blocked approach.
        ApproachTime+=Dt;
        if (FMath::Abs(Gap)>1.35 && ApproachTime<1.1)
        {
            const float Limit=FMath::Max(1.f,GetCharacterMovement()->MaxWalkSpeed);
            const float Drive=FMath::Clamp(float(Gap*10.)/Limit,-.65f,.84f);
            AddMovementInput(Offset.GetSafeNormal2D(),Drive);
            return;
        }
        if (FMath::Abs(Gap)>12.)
        {
            Locked.Reset();
            return;
        }
    }
    const double Now=GetWorld()->GetTimeSeconds();
    if (Now>=NextRequest)
    {
        NextRequest=Now+CampRules::SwingInterval;
        ServerGather(Locked);
    }
}
void ACamper::ServerGather_Implementation(const FString& Id)
{
    if (InOpening() || Crossing() || bInWood) return;
    if (auto* Host=GetWorld()->GetAuthGameMode<ACampMode>()) Host->Gather(this,Id);
}
void ACampHUD::DrawGather(const ACampState& State,const ACamper& Local)
{
    const auto& F=State.Field;
    const auto& Map=FVillagePlan::Get();
    const auto Here=Local.GetActorLocation();
    const int Cell=FClearing::MeadowCell(Here);
    const bool Outside=F.bOpen && !Map.OnGround(Here,2990);
    if (!Outside && !F.Areas.IsValidIndex(Cell)) return;
    const float W=Canvas->SizeX,H=Canvas->SizeY;
    const FLinearColor Ink(.039f,.017f,.009f,.94f),Gold=FLinearColor::FromSRGBColor(FColor::FromHex(TEXT("ffd48a")));
    const float X=W-230;
    DrawRect(Ink,X,16,214,60);
    DrawRect(Gold,X,16,3,60);
    const bool Lane=Here.X>Map.Entrance() && Here.X< -Map.KeepClear &&
        FMath::Abs(Here.Y-Map.Centre.Y)<Map.Road*.5;
    const FString Area=Outside?TEXT("Open Valley"):Map.Inside(Here)?TEXT("Market Street"):Lane?TEXT("Village Lane"):
        FClearing::Cell(Here)==INDEX_NONE?TEXT("Open meadow"):F.Areas[Cell];
    DrawText(Area,Gold,X+15,22,GEngine->GetSmallFont(),1.04f);
    DrawText(FString::Printf(TEXT("Wood   %d      Stone   %d"),F.Wood,F.Stone),FLinearColor::White,X+15,46,GEngine->GetSmallFont(),1.13f);
    if (State.Story.HasForge())
    {
        const auto& Bag=State.Story.Forge.Bag(Local.Slot);
        DrawRect(Ink,X,76,214,27);
        DrawRect(Gold,X,76,3,27);
        DrawText(FString::Printf(TEXT("Iron   %d      Geodes   %d"),F.Iron,Bag.Geodes),Gold,X+15,78,GEngine->GetSmallFont(),1.08f);
    }
    if (Local.bFence || Local.AtMarker() || Local.HasBowOut() || Local.UsingPost()) return;
    const FString Key=Local.Skills.Waiting(Local.GetActorLocation(),State.Story);
    const auto* Friend=Key.IsEmpty()?State.Story.Revisit(Local.GetActorLocation()):nullptr;
    const FString Teacher=Friend?Friend->Giver:Key.IsEmpty()?FString():FSkillBook::Get().Workshop.Teachers[Key].Name;
    if (!Teacher.IsEmpty())
    {
        const FString Talk=TEXT("G   Talk to ")+Teacher;
        // Wren's own lessons put a line at 162 of their scaled pixels.
        const float Top=State.Story.HasHunt()?H-162*FMath::Clamp(FMath::Min(W/1080.f,H/655.f),.7f,1.34f)-46:H-111;
        DrawRect(Ink,W*.5f-115,Top,230,32);
        DrawText(Talk,Gold,W*.5f-100,Top+7,GEngine->GetSmallFont(),1.12f);
    }
    if (Local.Paddling()) return;
    if (State.Story.HasFarm() && Local.Locked.IsEmpty() && Local.GardenUse(State.Story,false).Action) return;
    const bool Cat=State.Story.CanPetSoot(Local.GetActorLocation());
    if (Cat || (State.Story.Day!=1 && State.Baxter && Local.Locked.IsEmpty() && State.Dog.CanPet(State.StageTime(),Local.GetActorLocation())))
    {
        const FString Pet=FString(Local.GetVelocity().Size2D()>20. ? TEXT("Stop to pet ") : TEXT("E   Pet "))+(Cat?TEXT("Soot"):TEXT("Baxter"));
        float TW,TH;
        GetTextSize(Pet,TW,TH,GEngine->GetSmallFont(),1.12f);
        DrawRect(Ink,(W-TW)/2-18,H-64,TW+36,TH+16);
        DrawText(Pet,Gold,(W-TW)/2,H-56,GEngine->GetSmallFont(),1.12f);
        return;
    }
    const int Index=Local.Locked.IsEmpty()?F.Nearest(Local.GetActorLocation()):F.Find(Local.Locked);
    const FGatherSite* S=Index>=0?&F.At(Index):nullptr;
    if (!S || S->Damage<0) return;
    FString Label;
    const bool Active=!Local.Locked.IsEmpty();
    if (S)
    {
        FVector2D Pin;
        if (PlayerOwner->ProjectWorldLocationToScreen(S->Point+FVector(0,0,S->Loose()?38.:S->Tree()?112.:156.*S->Size),Pin))
        {
            for (int J=0;J<4;++J)
            {
                const FVector2D Offsets[]={{0,-7},{7,0},{0,7},{-7,0}};
                const auto A=Pin+Offsets[J],B=Pin+Offsets[(J+1)%4];
                DrawLine(A.X,A.Y,B.X,B.Y,Ink,4.f);
                DrawLine(A.X,A.Y,B.X,B.Y,Gold,2.f);
            }
        }
        const bool Ore=State.Story.HasForge() && FForgeRules::Get().Outcrop.Contains(S->Id);
        const TCHAR* Action=Ore?TEXT("Mine iron"):S->Action();
        FString Gate=Local.Skills.Gate(S->Requirement);
        if (Gate.IsEmpty()) Gate=State.Story.ToolGate(S->Id,Local.Slot);
        Label=!Gate.IsEmpty()?Gate:Active?TEXT("E   Stop gathering"):FString::Printf(TEXT("E   /   Left click     %s"),Action);
    }
    float Width,Height;
    GetTextSize(Label,Width,Height,GEngine->GetSmallFont(),1.12f);
    DrawRect(Ink,(W-Width)/2-18,H-66,Width+36,39);
    DrawText(Label,S?Gold:FLinearColor::White,(W-Width)/2,H-56,GEngine->GetSmallFont(),1.12f);
    if (S && !S->Loose())
    {
        const float Step=(Width+36)/S->Strength();
        for (int J=0;J<S->Strength();++J)
            DrawRect(J<S->Damage?Gold:FLinearColor(.19f,.27f,.25f),(W-Width)/2-18+J*Step,H-30,Step-2,4);
    }
}
