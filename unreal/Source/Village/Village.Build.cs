using UnrealBuildTool;

public class Village : ModuleRules
{
    public Village(ReadOnlyTargetRules Target) : base(Target)
    {
        PCHUsage = PCHUsageMode.UseExplicitOrSharedPCHs;
        PublicDependencyModuleNames.AddRange(new[] { "Core", "CoreUObject", "Engine", "InputCore", "Json", "Slate", "SlateCore", "OnlineSubsystem", "OnlineSubsystemUtils" });
        AddEngineThirdPartyPrivateStaticDependencies(Target, "Steamworks");
    }
}
