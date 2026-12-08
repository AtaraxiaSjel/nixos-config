{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib) mkDefault mkEnableOption mkIf;
  cfg = config.ataraxia.programs.gaming;
in
{
  options.ataraxia.programs.gaming = {
    enable = mkEnableOption "Enable some games";
  };

  config = mkIf cfg.enable {
    home.packages = with pkgs; [
      faugus-launcher
      freesmlauncher
      osu-lazer-bin
      prefix-cleaner
      protonplus
      realrtcw
      stalker-gamma-cli
      vcmi
      voidrun
    ];

    persist.state.directories = [
      ".config/faugus-launcher"
      ".config/stalker-gamma"
      ".config/vcmi"
      ".config/WarThunder"
      ".local/share/faugus-launcher"
      ".local/share/ficsit"
      ".local/share/FreesmLauncher"
      ".local/share/osu"
      ".local/share/vcmi"
    ];

    # Assetto Corsa url handler
    xdg.desktopEntries.assetto-corsa = {
      name = "Assetto Corsa";
      genericName = "Racing simulator";
      comment = "Assetto Corsa via Content Manager (Steam/Proton)";
      exec = "steam -applaunch 244210 %u";
      icon = "steam_icon_244210";
      terminal = false;
      categories = [ "Game" ];
      mimeType = [ "x-scheme-handler/acmanager" ];
      settings.Keywords = "assetto;corsa;content manager;racing;";
    };
    xdg.mimeApps = {
      enable = mkDefault true;
      defaultApplications."x-scheme-handler/acmanager" = "assetto-corsa.desktop";
      associations.added."x-scheme-handler/acmanager" = "assetto-corsa.desktop";
    };
  };
}
