using UnrealBuildTool;

public class Village : ModuleRules
{
    public Village(ReadOnlyTargetRules Target) : base(Target)
    {
        if (Target.Configuration != UnrealTargetConfiguration.Shipping) PrivateDependencyModuleNames.AddRange(new[] { "RHI", "AudioMixer", "ImageCore" });
        PCHUsage = PCHUsageMode.UseExplicitOrSharedPCHs;
        PublicDependencyModuleNames.AddRange(new[] { "Core", "CoreUObject", "Engine", "InputCore", "Json", "Slate", "SlateCore" });
    }
}
