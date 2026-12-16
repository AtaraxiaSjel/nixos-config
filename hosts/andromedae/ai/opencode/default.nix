# Зажатый в bubblewrap OpenCode v2 (llm-agents.opencode2) с декларативными
# скиллами, плагинами и конфигами. Разбивка файлов:
#   skills.nix    — глобальные скиллы (fetchFromGitHub + сборка каталога)
#   plugins.nix   — плагины (rtk, tui-notify)
#   prompts.nix   — AGENTS.md, надстройка оркестратора, команды
#   settings.nix  — opencode.json, presets oh-my-opencode-slim, gitconfig
#   sandbox.nix   — jail-обёртка, инструменты клетки, комбинаторы монтирования
{
  config,
  lib,
  pkgs,
  inputs,
  secretsDir,
  ...
}:

let
  llm-agents = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system};

  opencodePkg = llm-agents.opencode2;
  agent-browser = llm-agents.agent-browser;

  # agent-browser приносит chromium внутри buildInputs; для запуска нужен именно он
  # agentBrowser = pkgs.ungoogled-chromium;
  agentBrowser = lib.findFirst (
    p: lib.hasPrefix "chromium" (p.pname or p.name or "")
  ) pkgs.chromium llm-agents.agent-browser.buildInputs;

  # Отдельный профиль chromium под AI-задачи: свой data-dir и CDP-порт для agent-browser
  ai-browser = pkgs.writeShellScriptBin "ai-browser" ''
    data="''${XDG_DATA_HOME:-$HOME/.local/share}/ai-browser"
    mkdir -p "$data/profile" "$data/cache"
    exec ${lib.getExe agentBrowser} \
      --user-data-dir="$data/profile" \
      --disk-cache-dir="$data/cache" \
      --password-store=basic \
      --no-first-run \
      --no-default-browser-check \
      --remote-debugging-address=127.0.0.1 \
      --remote-debugging-port=9333 \
      "$@"
  '';

  jail = inputs.jail-nix.lib.init pkgs;

  skills = import ./skills.nix { inherit pkgs agent-browser; };
  plugins = import ./plugins.nix { inherit pkgs opencodePkg; };
  prompts = import ./prompts.nix { inherit pkgs; };
  settings = import ./settings.nix {
    inherit
      pkgs
      lib
      config
      ;
    inherit (plugins) rtkPluginDir;
  };

  sandbox = import ./sandbox.nix {
    inherit
      pkgs
      lib
      config
      jail
      agent-browser
      agentBrowser
      opencodePkg
      skills
      prompts
      settings
      ;
    inherit (plugins) notifyTuiPluginDir;
  };
in
{
  imports = [ ./notify-bridge.nix ];

  sops.secrets.context7-apikey.sopsFile = secretsDir + /shared/ai.yaml;
  sops.secrets.gh-token.sopsFile = secretsDir + /shared/misc.yaml;

  home.packages = [
    agent-browser
    ai-browser
    (sandbox.mkJailedOpencode {
      name = "oc";
      enableNix = false;
    })
    (sandbox.mkJailedOpencode {
      name = "oc-nix";
      enableNix = true;
    })
  ];

  persist.state.directories = [ ".local/share/jail.nix" ];
}
