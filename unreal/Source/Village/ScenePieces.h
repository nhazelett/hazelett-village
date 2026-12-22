#pragma once
#include "Camp.h"
#include "CampScenery.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/StaticMesh.h"

// Local art follows changes in a replicated collection. A stable key reuses
// its component until the corresponding item leaves the scene.
struct FScenePieces
{
    ACampState& State;
    TMap<FString,UStaticMeshComponent*>& Models;
    TSet<FString> Seen;
    ~FScenePieces()
    {
        for (auto It=Models.CreateIterator();It;++It)
            if (!Seen.Contains(It.Key()))
            {
                It.Value()->DestroyComponent();
                It.RemoveCurrent();
            }
    }
    void Part(const FString& Id,const FString& Model,const FTransform& Pose,const TCHAR* Tint=TEXT("d68c38"),
        const TCHAR* Form=TEXT("Sphere"),FVector Fallback=FVector(.27))
    {
        const auto Key=Id+TEXT("/")+Model+Tint;
        Seen.Add(Key);
        auto*& Piece=Models.FindOrAdd(Key);
        if (!Piece)
        {
            Piece=CampScenery::Piece(State,Model,Pose,Form,Tint);
            Piece->SetMobility(EComponentMobility::Movable);
        }
        if (!Model.IsEmpty() && Piece->GetStaticMesh() && Piece->GetStaticMesh()->GetFName()!=FName(Model))
        {
            auto P=Pose;
            P.SetScale3D(Fallback*Pose.GetScale3D());
            Piece->SetWorldTransform(P);
        }
        else if (!Piece->GetComponentTransform().Equals(Pose)) Piece->SetWorldTransform(Pose);
    }
    // The real model when this build has it. Otherwise the caller draws simple shapes.
    bool Real(const FString& Id,const TCHAR* Name,FVector P,float Yaw,FVector Size=FVector(1.))
    {
        static TMap<FString,bool> Known;
        const bool* Have=Known.Find(Name);
        if (!Have) Have=&Known.Add(Name,CampScenery::Model(Name)!=nullptr);
        // These models face along Y.
        if (*Have) Part(Id,Name,FTransform(FRotator(0,Yaw-90.f,0),P,Size));
        return *Have;
    }
    void Shape(const FString& Id,FVector P,FVector Size,const TCHAR* Hue,FRotator Turn=FRotator::ZeroRotator,
        const TCHAR* Kind=TEXT("Cube"))
    {
        Part(Id,TEXT(""),FTransform(Turn,P,Size*.01),Hue,Kind);
    }
};
