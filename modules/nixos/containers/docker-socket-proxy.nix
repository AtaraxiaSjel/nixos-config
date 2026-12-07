{ config, lib, ... }:
let
  inherit (lib) mkEnableOption mkIf;
  inherit (config.virtualisation.quadlet) networks;
  inherit (config.ataraxia.lists) ports;

  cfg = config.ataraxia.containers.docker-socket-proxy;
in
{
  options.ataraxia.containers.docker-socket-proxy = {
    enable = mkEnableOption "Enable docker-socket-proxy container";
  };

  config = mkIf cfg.enable {
    virtualisation.quadlet.networks = {
      dockerproxy.networkConfig = {
        internal = true;
        ipv6 = false;
      };
    };

    virtualisation.quadlet.containers.dockerproxy = {
      autoStart = true;
      containerConfig = {
        environments = {
          CONTAINERS = "1";
          SERVICES = "1";
          TASKS = "0";
          POST = "0";
        };
        healthCmd = "wget --spider http://localhost:2375/version || exit 1";
        healthInterval = "30s";
        healthRetries = 3;
        healthStartPeriod = "20s";
        healthTimeout = "5s";
        # Tags: latest, lts
        image = "docker.io/tecnativa/docker-socket-proxy@sha256:2f1c79c16e1fb537eefaa200fb0a849a2c0356b73222f94cde252fa9de8dcfc4";
        networks = [ networks.dockerproxy.ref ];
        publishPorts = [ "127.0.0.1:${ports.docker-socket-proxy.str}:2375/tcp" ];
        volumes = [
          "/var/run/docker.sock:/var/run/docker.sock"
        ];
      };
    };
  };
}
