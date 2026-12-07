{ config, lib, ... }:
let
  inherit (lib)
    mkEnableOption
    mkIf
    mkOption
    recursiveUpdate
    ;
  inherit (lib.types) bool;
  inherit (config.virtualisation.quadlet) networks;
  inherit (config.ataraxia.lists) ports users;

  cfg = config.ataraxia.containers.uptime-kuma;
  nginx = config.ataraxia.services.nginx;
  domain = "uptime.ataraxiadev.com";
in
{
  options.ataraxia.containers.uptime-kuma = {
    enable = mkEnableOption "Enable uptime-kuma container";
    nginxHost = mkOption {
      type = bool;
      default = config.ataraxia.services.nginx.enable;
      description = "Enable nginx vHost integration";
    };
  };

  config = mkIf cfg.enable {
    virtualisation.quadlet.containers.uptime-kuma = {
      autoStart = true;
      containerConfig = {
        user = "${users.uptime-kuma.uidStr}:${users.uptime-kuma.gidStr}";
        # updater: strategy=semver-best, semver=>=2.0,<3.0, variant=-slim-rootless
        # Tags: 2.5.13-slim-rootless
        image = "docker.io/louislam/uptime-kuma@sha256:fcd08ebd043fbd3ab05a5d58d908d64fe72d05afab67aa0616aa7e623c4bd227";
        networks = [
          networks.br-services.ref
          networks.dockerproxy.ref
        ];
        publishPorts = [ "127.0.0.1:${ports.uptime-kuma.str}:3001/tcp" ];
        volumes = [
          "/srv/uptime-kuma/data:/app/data"
        ];
      };
    };

    services.nginx.virtualHosts = mkIf cfg.nginxHost {
      ${domain} = recursiveUpdate nginx.tinyauthSettings {
        locations."/" = {
          proxyPass = "http://127.0.0.1:${ports.uptime-kuma.str}";
          proxyWebsockets = true;
        };
      };
    };

    users.users.${users.uptime-kuma.name} = {
      isSystemUser = true;
      group = users.uptime-kuma.name;
      uid = users.uptime-kuma.uid;
    };
    users.groups.${users.uptime-kuma.name}.gid = users.uptime-kuma.gid;

    systemd.tmpfiles.rules = [
      "d /srv/uptime-kuma 0700 ${users.uptime-kuma.uidStr} ${users.uptime-kuma.gidStr} -"
      "d /srv/uptime-kuma/data 0700 ${users.uptime-kuma.uidStr} ${users.uptime-kuma.gidStr} -"
    ];
  };
}
