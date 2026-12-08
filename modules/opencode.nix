{
  provider,
  enabled,
  instructions,
  skills,
}: {
  lib,
  pkgs,
  ...
}: let
  format = pkgs.formats.json {};
  # OpenCode only reads AGENTS.md from the user config directory, so the managed config references this one.
  instructionsPath = "/etc/opencode/AGENTS.md";
  settings =
    provider.settings
    // lib.optionalAttrs (instructions != "") {
      instructions = provider.settings.instructions or [] ++ [instructionsPath];
    };
in {
  options.programs.t3code.providers.opencode = {
    settings = lib.mkOption {
      type = format.type;
      default = {};
      description = "Managed settings that apply to every user and override their own settings.";
    };
  };

  config = lib.mkIf enabled {
    environment.systemPackages = [provider.package];
    environment.etc =
      lib.optionalAttrs (settings != {}) {
        "opencode/opencode.json".source = format.generate "opencode.json" settings;
      }
      // lib.optionalAttrs (instructions != "") {
        "opencode/AGENTS.md".text = instructions;
      }
      // lib.mapAttrs' (name: content:
        lib.nameValuePair "opencode/skills/${name}/SKILL.md" {text = content;})
      skills;
  };
}
