{
  config,
  lib,
  secretsDir,
  ...
}:
let
  inherit (lib) mkEnableOption mkIf;

  cfg = config.ataraxia.containers.media-stack;
  pods = config.virtualisation.quadlet.pods;

  nas-path = "/media/nas/media-stack";
in
{
  options.ataraxia.containers.media-stack = {
    recyclarr = mkEnableOption "Enable recyclarr container";
  };

  config = mkIf cfg.recyclarr {
    sops.secrets.recyclarr-api-key.sopsFile = secretsDir + /${cfg.sopsDir}/recyclarr.yaml;
    sops.templates.recyclarr-env = {
      content = "RECYCLARR_API_KEY=${config.sops.placeholder.recyclarr-api-key}";
      restartUnits = [ "recyclarr.service" ];
    };

    virtualisation.quadlet.containers.recyclarr = {
      autoStart = true;
      containerConfig = {
        # updater: strategy=semver-best, semver=>=9,<10
        # Tags: 9
        image = "ghcr.io/recyclarr/recyclarr@sha256:4973d11b18b5ef09fb226f4161eecb16434ff7e6b43c56d50fceb52fb22c66c7";
        pod = pods.media-stack.ref;
        user = "1000:100";
        environments.TZ = "Europe/Moscow";
        environmentFiles = [ config.sops.templates.recyclarr-env.path ];
        volumes = [ "${nas-path}/configs/recyclarr:/config" ];
      };
    };
  };
}
