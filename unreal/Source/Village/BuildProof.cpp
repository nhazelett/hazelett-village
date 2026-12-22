#include "Building.h"
#include "Camp.h"
#include "CampJournal.h"
#include "ValleyGrove.h"
#include "Camera/PlayerCameraManager.h"
#include "Engine/World.h"
#include "GameFramework/PlayerController.h"
#include "Misc/CommandLine.h"
#include "Misc/FileHelper.h"
#include "Misc/Parse.h"
#include "Misc/Paths.h"

#if !UE_BUILD_SHIPPING
namespace
{
bool ReadPiece(const TArray<FString>& Words,int32 From,Build::Piece& P)
{
    const auto& Kit=FBuildKit::Get();
    if (Words.Num()<From+6) return false;
    P.Kind=Kit.FindShape(Words[From]);
    P.Pattern=Kit.FindPattern(Words[From+1]);
    P.X=FCString::Atoi(*Words[From+2]);
    P.Y=FCString::Atoi(*Words[From+3]);
    P.Z=FCString::Atoi(*Words[From+4]);
    P.Turn=FCString::Atoi(*Words[From+5])&3;
    return Kit.Has(P.Kind,P.Pattern) && Build::OnLattice(P);
}

// The nearest open ground to From, clear of trees and rocks for Room
// centimetres, where every piece of the plan can stand.
bool FindPlot(const ACampState& State,FVector From,double Room,const std::vector<Build::Piece>& Plan,Build::Piece& Out)
{
    const auto& Grove=FValleyGrove::Get();
    const int32 X=4*FMath::RoundToInt32(From.X/200.),Y=4*FMath::RoundToInt32(From.Y/200.);
    for (int32 Ring=0;Ring<90;++Ring) for (int32 I=-Ring;I<=Ring;++I) for (int32 J=-Ring;J<=Ring;++J)
    {
        if (FMath::Max(FMath::Abs(I),FMath::Abs(J))!=Ring) continue;
        Build::Piece Q;
        Q.X=X+4*I;
        Q.Y=Y+4*J;
        Q.Z=Build::Settle(Q,Build::Beneath(Q,Works::Soil));
        if (Works::Site(Q)) continue;
        const FVector At=Works::ToWorld(Q.At());
        bool Clear=true;
        auto Look=[&](const FGatherSite& S){ if ((S.Tree() || S.Rock()) && FVector::Dist2D(S.Point,At)<Room+S.Width()) Clear=false; };
        for (const auto& S:State.Field.Sites) Look(S);
        if (Clear) Grove.Around(At,Room+300.,[&](int32 N){ Look(State.Field.At(State.Field.Sites.Num()+N)); });
        for (size_t N=0;Clear && N<Plan.size();++N)
        {
            Build::Piece P=Plan[N];
            P.X+=Q.X;
            P.Y+=Q.Y;
            P.Z+=Q.Z;
            // Level enough that no floor needs a tall footing.
            Clear=!Works::Site(P) && !(P.Kind==Build::Floor && !Plan[N].Z && Build::Beneath(P,Works::Soil).Low<P.Z*Build::Step-45.);
        }
        if (Clear) { Out=Q; return true; }
    }
    return false;
}
}

// Commands for the solo building test. They go through the same requests,
// checks and prices as a player's own clicks.
void ACamper::BuildOp(const TArray<FString>& Words)
{
    if (Words.Num()<2) return;
    const FString& Op=Words[1];
    const auto* State=GetWorld()->GetGameState<ACampState>();
    if (Op==TEXT("build"))
    {
        Build::Piece P;
        if (ReadPiece(Words,2,P)) ServerBuild(Works::Place,FBuiltPiece(P));
        else UE_LOG(LogTemp,Error,TEXT("BUILD_REPLY bad request"));
    }
    if ((Op==TEXT("unbuild") || Op==TEXT("door")) && Words.Num()==3)
    {
        FBuiltPiece Request;
        Request.Id=FCString::Atoi(*Words[2]);
        ServerBuild(Op==TEXT("door")?Works::Toggle:Works::Remove,Request);
    }
    if (Op==TEXT("plot") && State)
    {
        // Test worlds are played by the host, who may simply stand there.
        Build::Piece Q;
        std::vector<Build::Piece> Yard;
        for (int32 I=-1;I<=1;++I) for (int32 J=-1;J<=1;++J) { Q.X=4*I; Q.Y=4*J; Yard.push_back(Q); }
        const bool Found=FindPlot(*State,GetActorLocation(),700.,Yard,Q);
        if (Found && HasAuthority()) SetActorLocation(Works::ToWorld(Q.At())+FVector(-360,0,110),false,nullptr,ETeleportType::TeleportPhysics);
        UE_LOG(LogTemp,Display,TEXT("BUILD_PLOT %d %d %d %d %d"),int32(FCString::Atoi(*Words[0])),int(Found),Q.X,Q.Y,Q.Z);
    }
    if (Op==TEXT("knock")) Interact();
    if (Op==TEXT("builder") && Words.Num()==3)
    {
        if (Words[2]==TEXT("menu")) BuildMenu(!Builder.Menu);
        else if (Words[2]==TEXT("click")) BuildClick();
        else if (Words[2]==TEXT("next")) BuildCycle(1);
        else FencePress();
    }
    if (Op==TEXT("choose") && Words.Num()==4)
        BuildPick(FBuildKit::Get().FindShape(Words[2]),FBuildKit::Get().FindPattern(Words[3]));
    if (Op==TEXT("works") && State)
    {
        const auto& P=Builder.Plan;
        UE_LOG(LogTemp,Display,TEXT("WORKS_SAMPLE %d %d pieces=%d on=%d menu=%d good=%d kind=%d x=%d y=%d z=%d turn=%d wood=%d stone=%d feet=%.0f soil=%.1f"),
            Slot,int32(FCString::Atoi(*Words[0])),int32(State->Works.size()),int(Building()),int(Builder.Menu),int(Builder.Good),
            P.Kind,P.X,P.Y,P.Z,P.Turn,State->Field.Wood,State->Field.Stone,GetActorLocation().Z,
            Works::Soil(GetActorLocation().X,GetActorLocation().Y));
    }
}

// Builds a house from a list, the way a player would: walk around it, look at
// each place and click. It counts how often the game picked the right place
// from the look alone. Used for films and as a check on the snapping.
struct FBuildPilot
{
    std::vector<Build::Piece> List;
    FVector Middle=FVector::ZeroVector;
    double Radius=0,Rest=.45,Began=-1,Since=0,Stuck=0,Lap=0,Was=0;
    int32 At=0,Aimed=0,Asked=0,Stage=0;
    bool Sent=false,Good=true;
};

void ACamper::BuildPilot(float Dt)
{
    static const bool Wanted=FParse::Param(FCommandLine::Get(),TEXT("BuildPilot"));
    FString Test;
    if (!Wanted || !ACampMode::TestWorld(Test)) return;
    auto* PC=Cast<APlayerController>(GetController());
    auto* State=GetWorld()->GetGameState<ACampState>();
    if (!PC || !State || Crossing() || InOpening()) return;
    const double Now=State->StageTime();
    if (!Mason)
    {
        Mason=MakeShared<FBuildPilot>();
        TArray<FString> Lines;
        FFileHelper::LoadFileToStringArray(Lines,*(FPaths::ProjectSavedDir()/TEXT("Tests")/Test/TEXT("house.txt")));
        FBox Bounds(ForceInit);
        for (const auto& Line:Lines)
        {
            TArray<FString> Words;
            Line.ParseIntoArrayWS(Words);
            Build::Piece P;
            if (Words.IsEmpty()) continue;
            if (!ReadPiece(Words,0,P)) { UE_LOG(LogTemp,Error,TEXT("BUILD_STEP bad line %s"),*Line); Mason->Good=false; continue; }
            Mason->List.push_back(P);
            Bounds+=Works::ToWorld(P.At());
        }
        FParse::Value(FCommandLine::Get(),TEXT("BuildRest="),Mason->Rest);
        Build::Piece Plot;
        const double Reach=Bounds.GetExtent().Size2D();
        if (Mason->List.empty() || (!FindPlot(*State,GetActorLocation(),Reach+760.,Mason->List,Plot) &&
            !FindPlot(*State,GetActorLocation(),Reach+430.,Mason->List,Plot)))
        {
            UE_LOG(LogTemp,Error,TEXT("BUILD_STEP no room"));
            FPlatformMisc::RequestExitWithStatus(false,5);
            return;
        }
        for (auto& Row:Mason->List) { Row.X+=Plot.X; Row.Y+=Plot.Y; Row.Z+=Plot.Z; }
        const FVector Home=Works::ToWorld(Plot.At());
        Mason->Middle=Bounds.GetCenter()+Home;
        UE_LOG(LogTemp,Display,TEXT("BUILD_STEP plot %d %d %d pieces=%d"),Plot.X,Plot.Y,Plot.Z,int32(Mason->List.size()));
        const FVector Start=Mason->Middle-FVector(Reach+200.,0,0);
        SetActorLocation(FVector(Start.X,Start.Y,Works::Soil(Start.X,Start.Y)+110.),false,nullptr,ETeleportType::TeleportPhysics);
        PC->SetControlRotation(FRotator(-10,0,0));
        Mason->Radius=Bounds.GetExtent().Size2D()+200.;
        Mason->Began=Now;
    }
    auto& M=*Mason;
    if (Now-M.Began<2.) return;
    const FVector P=GetActorLocation();
    auto Look=[&](FVector To,float Rate)
    {
        const FVector Eye=PC->PlayerCameraManager?PC->PlayerCameraManager->GetCameraLocation():P;
        FRotator Want=(To-Eye).Rotation();
        Want.Pitch=FMath::ClampAngle(Want.Pitch,-48.,58.);
        PC->SetControlRotation(FMath::RInterpTo(PC->GetControlRotation(),Want,Dt,Rate));
        return FMath::Abs(FRotator::NormalizeAxis(PC->GetControlRotation().Yaw-Want.Yaw))+FMath::Abs(FRotator::NormalizeAxis(PC->GetControlRotation().Pitch-Want.Pitch))<2.5;
    };
    // Keep to a ring around the house, so nothing half built is in the way.
    auto Ring=[&](double Angle,double Radius)
    {
        const FVector D=P-M.Middle;
        const double Here=FMath::RadiansToDegrees(FMath::Atan2(D.Y,D.X)),Turn=FRotator::NormalizeAxis(Angle-Here);
        const FVector Out=D.GetSafeNormal2D(),Side(-Out.Y,Out.X,0);
        const double Off=Radius-D.Size2D();
        const bool There=FMath::Abs(Turn)<14. && FMath::Abs(Off)<90.;
        if (!There) AddMovementInput((Side*FMath::Clamp(Turn/18.,-1.,1.)+Out*FMath::Clamp(Off/120.,-1.,1.)).GetClampedToMaxSize(1.));
        return There;
    };
    auto Next=[&](int32 Stage)
    {
        M.Stage=Stage;
        M.Since=Now;
        UE_LOG(LogTemp,Display,TEXT("BUILD_STEP stage %d %.1f pieces=%d"),Stage,Now-M.Began,int32(State->Works.size()));
    };
    if (M.Stage==0)
    {
        if (!Builder.On) { BuildOpen(); M.Since=Now; return; }
        if (Builder.Menu) { if (Now-M.Since>2.2) { BuildMenu(false); Next(1); } return; }
        Next(1);
        return;
    }
    if (M.Stage==1)
    {
        if (M.At>=int32(M.List.size()))
        {
            BuildClose();
            UE_LOG(LogTemp,Display,TEXT("BUILD_STEP done asked=%d aimed=%d"),M.Asked,M.Aimed);
            Next(2);
            return;
        }
        const auto& Want=M.List[M.At];
        if (M.Sent)
        {
            // Wait for the piece itself, so a refusal is never skipped over.
            for (const auto& Row:State->Works) if (Row.Same(Want)) { M.Sent=false; ++M.At; M.Since=Now; return; }
            if (Now-M.Since>3.)
            {
                UE_LOG(LogTemp,Error,TEXT("BUILD_STEP refused %d %s %s %d %d %d %d: %s"),M.At,*FBuildKit::Get().Shapes[Want.Kind].Id,
                    *FBuildKit::Get().Patterns[Want.Pattern].Id,Want.X,Want.Y,Want.Z,Want.Turn,*Builder.Note);
                FPlatformMisc::RequestExitWithStatus(false,3);
            }
            return;
        }
        if (Builder.Kind!=Want.Kind || Builder.Pattern!=Want.Pattern) BuildPick(Want.Kind,Want.Pattern);
        const FVector To=Works::ToWorld(Build::Handle(Want));
        FVector Out=To-M.Middle;
        if (Build::Edge(Want.Kind)) Out=FVector(Build::Dir(Want.Turn).X,Build::Dir(Want.Turn).Y,0)*1000.;
        const double Angle=Out.Size2D()<60.?FMath::RadiansToDegrees(FMath::Atan2(P.Y-M.Middle.Y,P.X-M.Middle.X)):
            FMath::RadiansToDegrees(FMath::Atan2(Out.Y,Out.X));
        const bool There=Ring(Angle,M.Radius),Seen=Look(To,7.f);
        const auto& Plan=Builder.Plan;
        const bool Same=Builder.Good && Plan.Kind==Want.Kind && Plan.X==Want.X && Plan.Y==Want.Y && Plan.Z==Want.Z;
        if (Same && Plan.Turn!=Want.Turn && Now-M.Stuck>.12) { Builder.Turn=(Builder.Turn+1)&3; M.Stuck=Now; return; }
        const bool Ready=Same && Plan.Same(Want) && Now-M.Since>M.Rest;
        if (Ready || (There && Seen && Now-M.Since>M.Rest+1.4))
        {
            ++M.Asked;
            if (Ready) { ++M.Aimed; BuildClick(); }
            else
            {
                UE_LOG(LogTemp,Display,TEXT("BUILD_STEP by hand %d %s: plan %d %d %d %d turn %d good %d, want %d %d %d turn %d"),M.At,
                    *FBuildKit::Get().Shapes[Want.Kind].Id,Plan.Kind,Plan.X,Plan.Y,Plan.Z,Plan.Turn,int(Builder.Good),Want.X,Want.Y,Want.Z,Want.Turn);
                ServerBuild(Works::Place,FBuiltPiece(Want));
            }
            M.Sent=true;
            M.Since=Now;
            Builder.Turn=0;
        }
        return;
    }
    // Once around the finished house, then in through the front door.
    const Build::Piece* Door=nullptr;
    for (const auto& Row:State->Works) if (Row.Kind==Build::Door && (!Door || Row.Id<Door->Id)) Door=&Row;
    const auto Front=Door?Build::Dir(Door->Turn):Build::Way{1,0};
    const FVector Outside(Front.X,Front.Y,0);
    const double Face=FMath::RadiansToDegrees(FMath::Atan2(Outside.Y,Outside.X));
    if (M.Stage==2)
    {
        // Lead by a little from wherever the walk has got to, all the way
        // round, then stop square to the door.
        const double Here=FMath::RadiansToDegrees(FMath::Atan2(P.Y-M.Middle.Y,P.X-M.Middle.X));
        if (Now-M.Since>.05) M.Lap+=FRotator::NormalizeAxis(Here-M.Was);
        M.Was=Here;
        const bool Round=M.Lap>330.;
        const bool Square=Ring(Round?Face:Here+25.,M.Radius+300.) && Round;
        Look(M.Middle+FVector(0,0,60),3.f);
        if (Square) Next(Door?3:6);
        else if (Now-M.Since>70.) { UE_LOG(LogTemp,Error,TEXT("BUILD_STEP lost on the lap %.0f"),M.Lap); FPlatformMisc::RequestExitWithStatus(false,4); }
        return;
    }
    if (M.Stage<6 && Door)
    {
        const FVector Sill=Works::ToWorld(Door->At());
        const FVector Goal=M.Stage==3?Sill+Outside*175.:Sill-Outside*118.;
        FVector Way=(Goal-P).GetSafeNormal2D();
        const bool There=FVector::Dist2D(P,Goal)<32.;
        if (!There && M.Stage!=5) AddMovementInput(Way,.62f);
        Look(M.Stage==5?P-FVector(Outside).RotateAngleAxis((Now-M.Since)*42.,FVector::UpVector)*300.+FVector(0,0,70):Sill-Outside*300.+FVector(0,0,100),3.f);
        if (M.Stage==3 && There) { if (!Door->Open) Interact(); Next(4); }
        else if (M.Stage==4 && There)
        {
            UE_LOG(LogTemp,Display,TEXT("BUILD_STEP inside feet=%.0f floor=%.0f"),P.Z-90.,Sill.Z);
            Next(5);
        }
        else if (M.Stage==5 && Now-M.Since>8.6) Next(6);
        else if (Now-M.Since>16.) { UE_LOG(LogTemp,Error,TEXT("BUILD_STEP lost at stage %d"),M.Stage); FPlatformMisc::RequestExitWithStatus(false,4); }
        return;
    }
    if (Now-M.Since>1.) FPlatformMisc::RequestExitWithStatus(false,M.Good?0:2);
}
#endif
