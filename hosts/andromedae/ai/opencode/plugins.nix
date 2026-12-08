# Плагины OpenCode v2: серверные — папка с index.ts, TUI — папка с tui.ts.
{
  pkgs,
  opencodePkg,
}:

let
  # Генерируем плагин прямо из pkgs.rtk во время сборки,
  # поэтому он всегда актуален под версию rtk из nixpkgs.
  rtkPluginDir =
    pkgs.runCommand "opencode-rtk-plugin"
      {
        nativeBuildInputs = [
          pkgs.rtk
          opencodePkg
        ];
      }
      ''
        export HOME=$(mktemp -d)
        mkdir -p "$HOME/.config/opencode/plugins" "$out"
        rtk init -g --opencode </dev/null
        if [ -f "$HOME/.config/opencode/plugins/rtk.ts" ]; then
          cp "$HOME/.config/opencode/plugins/rtk.ts" "$out/index.ts"
        elif [ -f "$HOME/.config/opencode/plugins/rtk/index.ts" ]; then
          cp "$HOME/.config/opencode/plugins/rtk/index.ts" "$out/index.ts"
        else
          echo "ERROR: rtk init did not generate plugin" >&2
          exit 1
        fi
      '';

  # TUI-уведомления: каталог без package.json, поэтому вход резолвится как
  # tui.ts. package.json с name/exports переключил бы резолв на имя пакета.
  notifyTuiPluginDir = pkgs.runCommand "opencode-tui-notify" { } ''
    mkdir -p "$out"
    cp ${./assets/notify-tui.ts} "$out/tui.ts"
  '';
in
{
  inherit
    rtkPluginDir
    notifyTuiPluginDir
    ;
}
