{ config, lib, ... }:
let
  inherit (lib) mkEnableOption mkIf;
  inherit (config.ataraxia.lists) ports;

  cfg = config.ataraxia.containers.media-stack;
  pods = config.virtualisation.quadlet.pods;

  nas-path = "/media/nas/media-stack";
in
{
  options.ataraxia.containers.media-stack = {
    tunarr = mkEnableOption "Enable tunarr container";
  };

  config = mkIf cfg.tunarr {
    virtualisation.quadlet.containers.tunarr = {
      autoStart = true;
      containerConfig = {
        # updater: strategy=semver-best, semver=>=1.0,<2.0
        # Tags: 2026.11.3, latest
        image = "docker.io/chrisbenincasa/tunarr@sha256:2652fda0d1058975e586916c32943562dd846cc13416fec727ac7aee181825d9";
        pod = pods.media-stack.ref;
        devices = [ "/dev/dri/renderD128" ];
        environments = {
          TZ = "Europe/Moscow";
          TUNARR_SERVER_PORT = ports.tunarr.str;
          TUNARR_LOG_LEVEL = "warn";
        };
        volumes = [ "${nas-path}/configs/tunarr:/config/tunarr" ];
      };
    };
  };
}
