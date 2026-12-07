{
  config,
  lib,
  ...
}:
let
  inherit (lib) mkEnableOption mkIf;
  cfg = config.ataraxia.programs.devenv;
in
{
  options.ataraxia.programs.devenv = {
    enable = mkEnableOption "Enable devenv program";
  };

  config = mkIf cfg.enable {
    programs.devenv.enable = true;
  };
}
