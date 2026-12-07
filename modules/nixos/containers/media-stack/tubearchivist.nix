{
  config,
  lib,
  pkgs,
  secretsDir,
  ...
}:
let
  inherit (lib) mkEnableOption mkIf;
  inherit (config.virtualisation.quadlet) containers pods;

  cfg = config.ataraxia.containers.media-stack;

  nas-path = "/media/nas/media-stack";
  proxy = "http://10.10.10.6:8888";

  apply-proxy = pkgs.writeScript "applyproxy.sh" ''
    #!/bin/bash
    set -e
    echo "Applying proxy to yt-dlp..."
    find /app/ -iname 'yt_dlp_base.py' -exec sed -i 's; "retries": 10,;"proxy": "${proxy}","retries": 10,;g' {} \;

    echo "Starting tubearchivist..."
    exec /app/run.sh
  '';
in
{
  options.ataraxia.containers.media-stack = {
    tubearchivist = mkEnableOption "Enable tubearchivist container";
  };

  config = mkIf cfg.tubearchivist {
    sops.secrets.tubearchivist-env = {
      sopsFile = secretsDir + /${cfg.sopsDir}/tubearchivist.yaml;
      restartUnits = [
        "archivist-es.service"
        "tubearchivist.service"
      ];
    };
    virtualisation.quadlet.containers = {
      tubearchivist = {
        autoStart = true;
        containerConfig = {
          # Tags: v0.6.1
          image = "docker.io/bbilly1/tubearchivist@sha256:f316baf5263588f47f63343e9145c59c59c1b37489249c2c303f5ea8c430a9e6";
          pod = pods.media-stack.ref;
          entrypoint = "/applyproxy.sh";
          user = "1000:100";
          environments = {
            TZ = "Europe/Moscow";
            ES_URL = "http://archivist-es:9200";
            REDIS_CON = "redis://archivist-redis:6379";
            TA_PORT = "8000";
            TA_HOST = "https://tube.ataraxiadev.com";
            TA_USERNAME = "ataraxia";
            TA_AUTO_UPDATE_YTDLP = "release";
            # LDAP
            TA_LOGIN_AUTH_MODE = "ldap";
            TA_LDAP_SERVER_URI = "ldap://lldap:3890";
            TA_LDAP_BIND_DN = "uid=ldap-search,ou=people,dc=ataraxiadev,dc=com";
            TA_LDAP_USER_BASE = "ou=people,dc=ataraxiadev,dc=com";
            TA_LDAP_USER_FILTER = "(&(objectClass=person)(memberOf=cn=Homelab Users,ou=groups,dc=ataraxiadev,dc=com))";
            TA_LDAP_PROMOTE_USERNAMES_TO_SUPERUSER = "ataraxiadev";
          };
          environmentFiles = [ config.sops.secrets.tubearchivist-env.path ];
          healthCmd = "curl -f http://localhost:8000/api/health/";
          healthInterval = "2m";
          healthRetries = 3;
          healthStartPeriod = "30s";
          healthTimeout = "10s";
          volumes = [
            "${nas-path}/configs/tubearchivist/cache:/cache"
            "${nas-path}/media/youtube:/youtube"
            "${apply-proxy}:/applyproxy.sh:ro"
          ];
        };
        unitConfig = rec {
          After = [
            containers.archivist-es.ref
            containers.archivist-redis.ref
          ];
          Requires = After;
        };
      };
      archivist-es = {
        autoStart = true;
        containerConfig = {
          # Tags: 9.5.5
          image = "docker.io/bbilly1/tubearchivist-es@sha256:9513a22cd332402cb6fd6ef69844f4f78717190ba9e2e08cb72b3288839d84fa";
          pod = pods.media-stack.ref;
          environments = {
            ES_JAVA_OPTS = "-Xms1g -Xmx1g";
            "xpack.security.enabled" = "true";
            "discovery.type" = "single-node";
            "path.repo" = "/usr/share/elasticsearch/data/snapshot";
          };
          environmentFiles = [ config.sops.secrets.tubearchivist-env.path ];
          ulimits = [ "memlock=-1:-1" ];
          volumes = [ "${nas-path}/configs/tubearchivist/es:/usr/share/elasticsearch/data" ];
        };
      };
      archivist-redis = {
        autoStart = true;
        containerConfig = {
          # Tags: alpine3.23, alpine, 8.8.0-alpine3.23
          image = "docker.io/library/redis@sha256:09160599abd229764c0fb44cb6be640294e1d360a54b19985ab4843dcf2d90f1";
          pod = pods.media-stack.ref;
          volumes = [ "${nas-path}/configs/tubearchivist/redis:/data" ];
        };
      };
    };
  };
}
