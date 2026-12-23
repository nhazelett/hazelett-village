#include "ValleyScene.h"
#if !UE_BUILD_SHIPPING
#include "Camp.h"
#include "ValleyGrove.h"
#include "WheatFields.h"
#include "ValleyMovement.h"
#include "EngineUtils.h"
#include "Engine/World.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"

// Read-only observations in the existing isolated TrailPeers test harness.
// There are no test teleports, clock controls or inventory grants here.
void ValeView::Probe(ACampState& State,int32 Slot,int32 Serial,const TArray<FString>& Words,
    const FString& Dir,const FVector& Here,const FString& Locked)
{
    const auto& Field=State.Field;
    if (Words[1]==TEXT("river") && State.Valley)
    {
        int32 Swimmers=0;
        for (TActorIterator<ACamper> It(State.GetWorld());It;++It)
            if (It->Paddling()) Swimmers|=CampRules::Roster::Bit(It->Slot);
        const ValleyTravel::FWater Water(Here);
        const Vale::XY At{Here.X*.01,Here.Y*.01};
        UE_LOG(LogTemp,Display,TEXT("RIVER_SAMPLE %d %d %d %.2f %.2f %.2f %.3f"),
            Slot,Serial,Swimmers,Water.Surface,Water.Depth,Vale::FloorHeight(At)*100.,State.ValleySeconds());
        return;
    }
    if(Words[1]==TEXT("survey") && Field.bOpen && State.Valley && State.HasAuthority())
    {
        const auto& Grove=FValleyGrove::Get();
        FString Rows;
        for(const auto& Site:Grove.Sites)
            Rows+=FString::Printf(TEXT("%s,%s,%d,%.2f,%.2f,%.2f,%.2f,%.3f,%d\n"),
                *Site.Id,*Site.Kind,Site.Variant,Site.Point.X,Site.Point.Y,Site.Point.Z,Site.Width(),Site.Size,Site.Strength());
        for(int32 I=0;I<Grove.Berries.Num();++I)
        {
            const auto& P=Grove.Berries[I];
            Rows+=FString::Printf(TEXT("bush-%d,bush,0,%.2f,%.2f,%.2f,0,1,1\n"),
                I+FFarmRules::Get().Bushes.Num(),P.X,P.Y,P.Z);
        }
        FFileHelper::SaveStringToFile(Rows,*(Dir/TEXT("grove.csv")),FFileHelper::EEncodingOptions::ForceUTF8WithoutBOM);
        Rows.Reset();
        for (const auto& F:Grain::Fields)
            for (int I=0;I<F.Count();++I)
            {
                const auto P=Land(F.At(I));
                Rows+=FString::Printf(TEXT("%d,%.2f,%.2f,%.2f,%.2f,%.2f,%.6f,%.6f\n"),
                    F.Id(I),P.X,P.Y,P.Z,F.Width*50.,F.Length*50.,F.Right.X,F.Right.Y);
            }
        FFileHelper::SaveStringToFile(Rows,*(Dir/TEXT("wheat.csv")),FFileHelper::EEncodingOptions::ForceUTF8WithoutBOM);
    }
    const int32 Nearest=Field.Nearest(Here);
    const int32 I=Words.Num()==3?Field.Find(Words[2]):Nearest;
    const FGatherSite* S=Field.Has(I)?&Field.At(I):nullptr;
    bool Blocked=false,Cut=false,Showing=false;
    if(S && S->Outside() && State.Valley)
    {
        Cut=State.Valley->IsFelled(I-Field.Sites.Num());
        Showing=State.Valley->ShowingFind(I);
        auto To=S->Point+FVector(0,0,56.);
        const FVector From=To+FVector(S->Width()+28.,0,0);
        FHitResult Hit;
        if(State.GetWorld()->LineTraceSingleByChannel(Hit,From,To,ECC_Visibility) && Hit.GetComponent())
            Blocked=Hit.GetComponent()->GetName().StartsWith(TEXT("Bark_"));
    }
    UE_LOG(LogTemp,Display,TEXT("GROVE_SAMPLE %d %d %d %d %d %d %d %d %d %d %d %s %s"),Slot,Serial,
        int(State.Valley.IsValid()),S?S->Damage:-2,S?int(S->Cut):0,int(Cut),int(Blocked),int(Showing),
        Field.Wood,Field.Stone,Field.Changed.Num(),Nearest==INDEX_NONE?TEXT("-"):*Field.At(Nearest).Id,
        Locked.IsEmpty()?TEXT("-"):*Locked);
}
#endif
