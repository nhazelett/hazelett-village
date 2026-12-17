using UnrealBuildTool;

public class Village : ModuleRules
{
    public Village(ReadOnlyTargetRules Target) : base(Target)
    {
        PCHUsage = PCHUsageMode.UseExplicitOrSharedPCHs;
        PublicDependencyModuleNames.AddRange(new[] { "Core", "CoreUObject", "Engine", "InputCore", "Json", "RenderCore", "Slate", "SlateCore", "OnlineSubsystem", "OnlineSubsystemUtils" });
        RuntimeDependencies.Add("$(ProjectDir)/World/clearing.json", StagedFileType.NonUFS);
        RuntimeDependencies.Add("$(ProjectDir)/World/wood.json", StagedFileType.NonUFS);
        AddEngineThirdPartyPrivateStaticDependencies(Target, "Steamworks");
    }
}
