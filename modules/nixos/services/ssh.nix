{ config, lib, ... }:
let
  inherit (lib) mkIf mkEnableOption mkOption;
  inherit (lib.types) listOf int;
  cfg = config.ataraxia.defaults.ssh;
in
{
  options.ataraxia.defaults.ssh = {
    enable = mkEnableOption "Root on zfs";
    ports = mkOption {
      type = listOf int;
      default = [ 22 ];
      description = "OpenSSH ports to listen";
    };
  };

  config = mkIf cfg.enable {
    services.openssh = {
      enable = true;
      settings.PasswordAuthentication = false;
      settings.PermitRootLogin = "no";
      settings.X11Forwarding = false;
      settings.KexAlgorithms = [
        "mlkem768x25519-sha256"
        "sntrup761x25519-sha512"
        "sntrup761x25519-sha512@openssh.com"
      ];
      extraConfig = "StreamLocalBindUnlink yes";
      ports = cfg.ports;
    };
  };
}
