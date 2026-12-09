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
  gateway = provider.gateway;
  hasInstructions = instructions != "";
  hasSkills = skills != {};
  instructionsFile = pkgs.writeText "antigravity-AGENTS.md" instructions;
  skillsDir = pkgs.linkFarm "antigravity-skills" (
    lib.mapAttrsToList (name: content: {
      name = "${name}/SKILL.md";
      path = pkgs.writeText "${name}-SKILL.md" content;
    })
    skills
  );
  skillsFile = format.generate "antigravity-skills.json" {
    entries = [{path = toString skillsDir;}];
  };
  coreutils = pkgs.coreutils;
  parseArgsScript = ''
    subcmd=""
    default_gemini_dir="''${HOME:+$HOME/.gemini}"
    gemini_dir="$default_gemini_dir"
    acp_help=0
    parse_args() {
      while [ "$#" -gt 0 ]; do
        case "$1" in
          --) shift; break ;;
          -?*) ;;
          *) break ;;
        esac
        name="''${1#-}"
        name="''${name#-}"
        case "''${name%%=*}" in
          version) [ "$name" != version ] || return 0 ;;
          add-dir|agent|conversation|effort|i|prompt-interactive|input-format|json-schema|log-file|mode|model|output-format|p|print|print-timeout|project|prompt|settings)
            if [[ "$name" != *=* ]]; then shift; fi ;;
          c|continue|dangerously-skip-permissions|disable-slash-commands|new-project|remote-agent|remote-control|sandbox) ;;
          *) return 0 ;;
        esac
        [ "$#" -gt 0 ] || return 0
        shift
      done
      subcmd="''${1-}"
      [ "$subcmd" = acp ] || return 0
      shift
      while [ "$#" -gt 0 ]; do
        case "$1" in --|-|""|[!-]*) break ;; esac
        name="''${1#-}"
        name="''${name#-}"
        case "$name" in
          h|help|h=1|h=t|h=T|h=true|h=TRUE|h=True|help=1|help=t|help=T|help=true|help=TRUE|help=True) acp_help=1 ;;
          h=0|h=f|h=F|h=false|h=FALSE|h=False|help=0|help=f|help=F|help=false|help=FALSE|help=False) acp_help=0 ;;
          gemini-dir=*|gemini_dir=*)
            gemini_dir="''${name#*=}"
            gemini_dir="''${gemini_dir:-$default_gemini_dir}" ;;
          gemini-dir|gemini_dir)
            shift
            gemini_dir="''${1:-$default_gemini_dir}" ;;
          *)
            case "''${name%%=*}" in
              add-dir|agent|app-data-dir|app_data_dir|cli_dir_name|cli_log_file|cloud_code_endpoint|ide-mcp-port|ide_mcp_port|log-file|override_user_agent_name)
                if [[ "$name" != *=* ]]; then shift; fi ;;
              dangerously-skip-permissions|disable-telemetry|disable_telemetry|include-default-customizations|is_google3_workspace|is_google_internal|login|process-per-session|sandbox|stdio|use_stubby_auth|worker) ;;
              *) gemini_dir="$default_gemini_dir"; break ;;
            esac ;;
        esac
        if [ "$#" -eq 0 ]; then gemini_dir="$default_gemini_dir"; break; fi
        shift
      done
      if [ "$acp_help" -eq 1 ]; then gemini_dir="$default_gemini_dir"; fi
    }
    parse_args "$@"
  '';
  customizationsScript = ''
    case "$gemini_dir" in
      ""|/*) ;;
      *)
        if [ -n "''${HOME-}" ]; then
          gemini_dir="$HOME/$gemini_dir"
        else
          gemini_dir=""
        fi
        ;;
    esac
    link_managed() {
      if [ "$("${lib.getExe' coreutils "readlink"}" -f "$2" 2>/dev/null)" != "$1" ]; then
        "${lib.getExe' coreutils "mkdir"}" -p "$config_dir"
        "${lib.getExe' coreutils "ln"}" -sfnT "$1" "$2"
      fi
    }
    # Removes only a link left by earlier managed configuration.
    unlink_managed() {
      case "$("${lib.getExe' coreutils "readlink"}" "$2" 2>/dev/null)" in
        $1) "${lib.getExe' coreutils "rm"}" -f "$2" ;;
      esac
    }
    sync_dir() {
      config_dir="$1/config"
      ${
      if hasInstructions
      then ''link_managed ${lib.escapeShellArg (toString instructionsFile)} "$config_dir/AGENTS.md"''
      else ''unlink_managed "${builtins.storeDir}/*-antigravity-AGENTS.md" "$config_dir/AGENTS.md"''
    }
      ${
      if hasSkills
      then ''link_managed ${lib.escapeShellArg (toString skillsFile)} "$config_dir/skills.json"''
      else ''unlink_managed "${builtins.storeDir}/*-antigravity-skills.json" "$config_dir/skills.json"''
    }
    }
    if [ -n "$default_gemini_dir" ] && [ "$gemini_dir" != "$default_gemini_dir" ]; then
      (sync_dir "$default_gemini_dir") 2>/dev/null || true
    fi
    if [ -n "$gemini_dir" ]; then
      (sync_dir "$gemini_dir") 2>/dev/null || true
    fi
  '';
  gatewayScript = lib.optionalString (gateway != null) ''
    if [ "$subcmd" != "acp" ]; then
      if gateway_api_key="$("${lib.getExe' coreutils "cat"}" ${lib.escapeShellArg gateway.apiKeyFile} 2>/dev/null)"; then
        export AGY_LLM_GATEWAY_URL=${lib.escapeShellArg gateway.url}
        export AGY_LLM_GATEWAY_WIRE_PROTOCOL=genai
        export AGY_LLM_GATEWAY_MODELS=${lib.escapeShellArg (lib.concatStringsSep "," gateway.models)}
        export AGY_LLM_GATEWAY_API_KEY="$gateway_api_key"
      else
        echo ${lib.escapeShellArg "agy: warning: failed to read gateway apiKeyFile ${gateway.apiKeyFile}"} >&2
      fi
    fi
  '';
  acpApiKeyScript = lib.optionalString (provider.apiKeyFile != null) ''
    if [ "$subcmd" = "acp" ] && [ "$acp_help" -eq 0 ]; then
      if acp_api_key="$("${lib.getExe' coreutils "cat"}" ${lib.escapeShellArg provider.apiKeyFile} 2>/dev/null)"; then
        export GEMINI_API_KEY="$acp_api_key"
      else
        echo ${lib.escapeShellArg "agy: warning: failed to read apiKeyFile ${provider.apiKeyFile}"} >&2
      fi
    fi
  '';
in {
  options.programs.t3code.providers.antigravity = {
    apiKeyFile = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = "Path to the Gemini API key exported as GEMINI_API_KEY for ACP sessions, read at launch.";
    };
    gateway = lib.mkOption {
      default = null;
      type = lib.types.nullOr (lib.types.submodule {
        options = {
          url = lib.mkOption {
            type = lib.types.str;
            description = "Base URL of a Gemini-compatible model gateway.";
          };
          apiKeyFile = lib.mkOption {
            type = lib.types.path;
            description = "Path to the gateway API key, read at launch.";
          };
          models = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            description = "Model identifiers exposed by the gateway.";
          };
        };
      });
      description = "Gateway settings for terminal agy invocations. ACP sessions select authentication over the protocol instead.";
    };
    finalPackage = lib.mkOption {
      type = lib.types.package;
      readOnly = true;
      internal = true;
      description = "Antigravity CLI with its managed configuration.";
    };
  };

  config = lib.mkIf enabled {
    programs.t3code.providers.antigravity.finalPackage = pkgs.symlinkJoin {
      name = "antigravity-cli-configured";
      paths = [provider.package];
      nativeBuildInputs = [pkgs.makeWrapper];
      postBuild = ''
        # Wrap the original store path directly so /proc/<pid>/comm stays "agy" instead of ".agy-wrapped".
        rm "$out/bin/agy"
        makeWrapper "${lib.getExe' provider.package "agy"}" "$out/bin/agy" \
          --run ${lib.escapeShellArg (parseArgsScript + customizationsScript + gatewayScript + acpApiKeyScript)}
      '';
      meta = provider.package.meta;
    };
    environment.systemPackages = [provider.finalPackage];
  };
}
