using UnrealBuildTool;

public class Village : ModuleRules
{
    public Village(ReadOnlyTargetRules Target) : base(Target)
    {
        if (Target.Configuration != UnrealTargetConfiguration.Shipping) PrivateDependencyModuleNames.Add("RHI");
        PCHUsage = PCHUsageMode.UseExplicitOrSharedPCHs;
        PublicDependencyModuleNames.AddRange(new[] { "Core", "CoreUObject", "Engine", "InputCore", "Json", "Slate", "SlateCore" });
    }
}
