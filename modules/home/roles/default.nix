{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:
let
  inherit (lib)
    mkDefault
    mkIf
    mkMerge
    mkOption
    recursiveUpdate
    types
    ;

  role = config.ataraxia.defaults.role;
in
{
  options.ataraxia.defaults = {
    role = mkOption {
      type = types.enum [
        "none"
        "base"
        "server"
        "desktop"
        "laptop"
      ];
      default = "none";
    };
  };

  imports = [
    inputs.nix-index-database.homeModules.nix-index
  ];

  config =
    let
      baseRole = {
        ataraxia.defaults.git.enable = mkDefault true;
        ataraxia.defaults.gpg.enable = mkDefault true;
        ataraxia.defaults.locale.enable = mkDefault true;
        ataraxia.defaults.zsh.enable = mkDefault true;
        ataraxia.programs.direnv.enable = mkDefault true;
        ataraxia.programs.eza.enable = mkDefault true;
        ataraxia.programs.nnn.enable = mkDefault true;
        ataraxia.security.pass-secret-service.enable = mkDefault true;
        ataraxia.security.password-store.enable = mkDefault true;

        programs.micro.enable = mkDefault true;
        programs.nix-index.enable = mkDefault true;
        programs.nix-index-database.comma.enable = mkDefault true;

        home.preferXdgDirectories = true;
        nix.assumeXdg = true;

        news.display = "silent";
        # Supress options.json store path warning
        # https://github.com/nix-community/home-manager/issues/7935
        manual.manpages.enable = false;

        persist.enable = mkDefault true;
        persist.cache.clean.enable = mkDefault true;
        # Cargo cache
        home.sessionVariables = {
          CARGO_HOME = mkDefault "${config.xdg.dataHome}/cargo";
        };
        persist.cache.directories = [
          ".local/share/cargo"
        ];

        xdg.configFile."nixpkgs/config.nix".text = mkDefault ''
          { allowUnfree = true; android_sdk.accept_license = true; }
        '';
        xdg.userDirs = {
          enable = true;
          createDirectories = true;
          setSessionVariables = false;
          desktop = config.home.homeDirectory;
          publicShare = config.home.homeDirectory;
          templates = config.home.homeDirectory;
          projects = config.home.homeDirectory;
        };

        # Does not do anything until quadlet is enabled
        virtualisation.quadlet.autoUpdate.enable = mkDefault true;
      };
      serverRole = recursiveUpdate baseRole {
        # TODO: add user for containers
        virtualisation.quadlet.enable = mkDefault true;
      };
      desktopRole = recursiveUpdate baseRole {
        ataraxia.defaults.cursor.enable = mkDefault true;
        ataraxia.defaults.fonts.enable = mkDefault true;
        ataraxia.defaults.sound.enable = mkDefault true;
        ataraxia.programs.alacritty.enable = mkDefault true;
        ataraxia.programs.aria2.enable = mkDefault true;
        ataraxia.programs.cliphist.enable = mkDefault true;
        ataraxia.programs.default.enable = mkDefault true;
        ataraxia.programs.firefox.enable = mkDefault true;
        ataraxia.programs.gammastep.enable = mkDefault true;
        ataraxia.programs.jellyfin-mpv-shim.enable = mkDefault true;
        ataraxia.programs.mimeapps.enable = mkDefault true;
        ataraxia.programs.mpv.enable = mkDefault true;
        ataraxia.programs.rofi.enable = mkDefault false;
        ataraxia.programs.spotify.enable = mkDefault true;
        ataraxia.programs.supersonic.enable = mkDefault true;
        ataraxia.programs.telegram.enable = mkDefault true;
        ataraxia.programs.thunderbird.enable = mkDefault true;
        ataraxia.programs.vesktop.enable = mkDefault true;
        ataraxia.programs.vscode.enable = mkDefault true;
        ataraxia.programs.walker.enable = mkDefault false;
        ataraxia.programs.zathura.enable = mkDefault true;
        ataraxia.wayland.enable = mkDefault true;
        ataraxia.wayland.hyprland.enable = mkDefault true;
        ataraxia.wayland.waybar.enable = mkDefault true;
        ataraxia.wayland.wlogout.enable = mkDefault true;

        ataraxia.wayland.noctalia.enable = mkDefault true;
        ataraxia.wayland.mako.enable = mkDefault false;

        home.sessionVariables = {
          BROWSER = "xdg-open";
        };
        home.packages = [ pkgs.xdg-utils ];
      };
      laptopRole = recursiveUpdate desktopRole {
        ataraxia.wayland.waybar.laptopWidgets = true;
      };
    in
    mkMerge [
      (mkIf (role == "base") baseRole)
      (mkIf (role == "server") serverRole)
      (mkIf (role == "desktop") desktopRole)
      (mkIf (role == "laptop") laptopRole)
    ];
}
