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
in {
  options.programs.t3code.providers.claudeCode = {
    settings = lib.mkOption {
      type = format.type;
      default = {};
      description = "Managed settings that apply to every user and override their own settings.";
    };
  };

  config = lib.mkIf enabled {
    environment.systemPackages = [provider.package];
    environment.etc =
      lib.optionalAttrs (provider.settings != {}) {
        "claude-code/managed-settings.json".source = format.generate "managed-settings.json" provider.settings;
      }
      // lib.optionalAttrs (instructions != "") {
        "claude-code/CLAUDE.md".text = instructions;
      }
      // lib.mapAttrs' (name: content:
        lib.nameValuePair "claude-code/.claude/skills/${name}/SKILL.md" {text = content;})
      skills;
  };
}
