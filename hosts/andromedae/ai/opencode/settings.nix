# Декларативные конфиги OpenCode v2: opencode.json, presets oh-my-opencode-slim
# и глобальный gitconfig для клетки.
{
  pkgs,
  lib,
  config,
  notifyPluginDir,
  rtkPluginDir,
}:

let
  mkPerm = action: resource: effect: {
    inherit
      action
      resource
      effect
      ;
  };
  denyShell = resource: mkPerm "shell" resource "deny";
  allowExternalDir = resource: mkPerm "external_directory" resource "allow";
  askExternalDir = resource: mkPerm "external_directory" resource "ask";

  # Роль субагента = модель + reasoning-вариант.
  mkAgent = model: variant: {
    model = "opencode-go/${model}";
    inherit variant;
  };

  jailFontsConfig = pkgs.writeText "jail-fonts.conf" ''
    <?xml version="1.0"?>
    <!DOCTYPE fontconfig SYSTEM "fonts.dtd">
    <fontconfig>
      <dir>${pkgs.dejavu_fonts}</dir>
      <dir>${pkgs.liberation_ttf}</dir>
      <cachedir prefix="xdg">fontconfig</cachedir>
    </fontconfig>
  '';

  jailGitConfig = pkgs.writeText "gitconfig" ''
    [user]
      name = "${config.programs.git.settings.user.name}"
      email = "${config.programs.git.settings.user.email}"
    [safe]
      directory = "*"
    [init]
      defaultBranch = "dev"
    [pull]
      rebase = true
  '';

  omoSlimConfig = (pkgs.formats.json { }).generate "oh-my-opencode-slim.json" {
    preset = "opencode-go-balanced";
    presets = {
      opencode-go-balanced = {
        orchestrator = mkAgent "deepseek-v4.1-flash" "max";
        explorer = mkAgent "deepseek-v4.1-flash" "high";
        fixer = mkAgent "deepseek-v4.1-flash" "max";
        designer = mkAgent "deepseek-v4.1-flash" "max";
        oracle = mkAgent "glm-5.3" "max";
      };
      opencode-go-glm-lead = {
        orchestrator = mkAgent "glm-5.3" "high";
        explorer = mkAgent "deepseek-v4.1-flash" "high";
        fixer = mkAgent "deepseek-v4.1-flash" "max";
        designer = mkAgent "deepseek-v4.1-flash" "max";
        oracle = mkAgent "glm-5.3" "max";
      };
    };
  };

  # Разрешения и MCP зависят от варианта клетки (enableNix добавляет
  # запрет на вызовы системного nix из обычной клетки).
  mkOpencodeConfig =
    enableNix:
    (pkgs.formats.json { }).generate "opencode.json" {
      "$schema" = "https://opencode.ai/config.json";
      model = "opencode-go/deepseek-v4.1-flash";
      shell = "${lib.getExe pkgs.bashInteractive}";
      plugins = [
        "oh-my-opencode-slim@latest"
        notifyPluginDir
        rtkPluginDir
      ];
      # Глобальные разрешения OpenCode v2 (минимизируем шум и риски)
      permissions = [
        (askExternalDir "*")
        (allowExternalDir "~/.config/opencode/*")
        (allowExternalDir "~/.local/share/opencode/*")
        (allowExternalDir "/tmp/*")
        (denyShell "git push*")
        (denyShell "sudo *")
        (denyShell "run0 *")
      ]
      ++ lib.optionals enableNix [
        (denyShell "*nixos-rebuild*")
        (denyShell "*nh os *")
        (denyShell "*/run/current-system/bin*")
      ];
      # Только нужные MCP (Code Mode в OpenCode v2 включён по умолчанию)
      mcp = {
        servers = {
          context7 = {
            type = "remote";
            url = "https://mcp.context7.com/mcp";
            headers = {
              CONTEXT7_API_KEY = "{file:/run/secrets/context7_api_key}";
            };
          };
          engram = {
            type = "local";
            command = [
              "${lib.getExe pkgs.engram}"
              "mcp"
            ];
          };
        };
      };

      agents = {
        # Отдельный специализированный субагент для проверки UI/Electron через Playwright
        # qa-ui = {
        #   description = "UI & Electron E2E verifier using Playwright MCP and vision";
        #   mode = "subagent";
        #   model = "opencode-go/deepseek-v4.1-flash";
        #   permissions = [
        #     {
        #       action = "edit";
        #       resource = "*";
        #       effect = "deny";
        #     }
        #   ];
        # };
      };
    };
in
{
  inherit
    jailFontsConfig
    jailGitConfig
    omoSlimConfig
    mkOpencodeConfig
    ;
}
