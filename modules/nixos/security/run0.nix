{
  config,
  lib,
  ...
}:
let
  inherit (lib) mkEnableOption mkIf;
  cfg = config.ataraxia.defaults.run0;
in
{
  options.ataraxia.defaults.run0 = {
    enable = mkEnableOption "Use run0 by default";
  };

  config = mkIf cfg.enable {
    security.sudo.enable = false;
    security.run0.enableSudoAlias = true;
    security.run0.persistentAuth.enable = true;
    security.run0.persistentAuth.enableRemote = true;
    system.tools.nixos-rebuild.enableRun0Elevation = true;
  };
}
