using UnrealBuildTool;

public class Village : ModuleRules
{
    public Village(ReadOnlyTargetRules Target) : base(Target)
    {
        if (Target.Configuration != UnrealTargetConfiguration.Shipping)
            PrivateDependencyModuleNames.AddRange(new[] { "RHI", "AudioMixerCore", "NonRealtimeAudioRenderer", "ImageCore" });
        PrivateDependencyModuleNames.AddRange(new[] { "ProceduralMeshComponent", "AudioMixer" });
        // These translation units use independent helpers in anonymous namespaces.
        bUseUnity = false;
        PCHUsage = PCHUsageMode.UseExplicitOrSharedPCHs;
        PublicDependencyModuleNames.AddRange(new[] { "Core", "CoreUObject", "Engine", "InputCore", "Json", "JsonUtilities", "Slate", "SlateCore" });
    }
}
