{ lib, ... }:
let
  inherit (lib) mkDefault;
  # defaultUser = config.ataraxia.defaults.users.defaultUser;
in
{
  imports = [

  ];

  ataraxia.defaults.role = "desktop";
  ### lightweight. rewrite desktop role ###
  ataraxia.defaults.boot.enable = false;
  ataraxia.defaults.determinate-nix.enable = false;
  ataraxia.defaults.hardware.enable = false;
  system.etc.overlay.enable = true;
  ataraxia.defaults.hardware.graphics = false;
  ataraxia.wayland.enable = mkDefault false;
  ataraxia.wayland.hyprland.enable = mkDefault false;
}
