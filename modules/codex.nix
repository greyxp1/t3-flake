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
  format = pkgs.formats.toml {};
  instructionsFile = pkgs.writeText "codex-AGENTS.md" instructions;
in {
  options.programs.t3code.providers.codex = {
    settings = lib.mkOption {
      type = format.type;
      default = {};
      description = "System-wide Codex settings.";
    };
    finalPackage = lib.mkOption {
      type = lib.types.package;
      readOnly = true;
      internal = true;
      description = "Codex with its managed instructions.";
    };
  };

  config = lib.mkIf enabled {
    programs.t3code.providers.codex.finalPackage = pkgs.symlinkJoin {
      name = "codex-configured";
      paths = [provider.package];
      nativeBuildInputs = [pkgs.makeWrapper];
      postBuild = ''
        # Wrap the original store path directly so /proc/<pid>/comm stays "codex" instead of ".codex-wrapped".
        rm "$out/bin/codex"
        makeWrapper "${lib.getExe' provider.package "codex"}" "$out/bin/codex" --run ${lib.escapeShellArg ''
          codex_home="''${CODEX_HOME:-$HOME/.codex}"
          agents_target="$(${pkgs.coreutils}/bin/readlink "$codex_home/AGENTS.md" 2>/dev/null)" || true
          ${
            if instructions == ""
            # Remove only a link left by earlier managed instructions.
            then ''
              case "$agents_target" in
                ${builtins.storeDir}/*-codex-AGENTS.md) ${pkgs.coreutils}/bin/rm -f "$codex_home/AGENTS.md" ;;
              esac
            ''
            else ''
              if [ "$agents_target" != ${lib.escapeShellArg (toString instructionsFile)} ]; then
                ${pkgs.coreutils}/bin/mkdir -p "$codex_home"
                ${pkgs.coreutils}/bin/ln -sfnT ${instructionsFile} "$codex_home/AGENTS.md"
              fi
            ''
          }
        ''}
      '';
      meta = provider.package.meta;
    };
    environment.systemPackages = [provider.finalPackage];
    environment.etc =
      {
        "codex/config.toml".source = format.generate "codex-system-config.toml" provider.settings;
      }
      # The /etc layout is part of the contract: Codex discovers each skill as a directory containing SKILL.md.
      // lib.mapAttrs' (name: content:
        lib.nameValuePair "codex/skills/${name}" {
          source = pkgs.writeTextDir "SKILL.md" content;
        })
      skills;
  };
}
