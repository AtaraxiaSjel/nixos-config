{
  config,
  lib,
  inputs,
  secretsDir,
  ...
}:
let
  inherit (lib)
    mkEnableOption
    mkIf
    mkOption
    recursiveUpdate
    ;
  inherit (lib.types) bool str;
  inherit (config.ataraxia.lists) ports users;

  cfg = config.ataraxia.services.ytqueue;
  nginx = config.ataraxia.services.nginx;
  domain = "ytqueue.ataraxiadev.com";
  upstream = "http://127.0.0.1:${ports.ytqueue.str}";
  ytqueue-user = users.ytqueue.name;
  ytqueue-group = users.ytqueue.name;
in
{
  imports = [ inputs.ytqueue.nixosModules.default ];

  options.ataraxia.services.ytqueue = {
    enable = mkEnableOption "Enable ytqueue service";
    sopsDir = mkOption {
      type = str;
      default = config.networking.hostName;
      description = ''
        Name for sops secrets directory. Defaults to hostname.
      '';
    };
    nginxHost = mkOption {
      type = bool;
      default = config.ataraxia.services.nginx.enable;
      description = "Enable nginx vHost integration";
    };
  };

  config = mkIf cfg.enable {
    sops.secrets.ytqueue-ext-token = {
      sopsFile = secretsDir + /${cfg.sopsDir}/ytqueue.yaml;
      owner = ytqueue-user;
      restartUnits = [ "ytqueue.service" ];
    };

    services.ytqueue = {
      enable = true;
      user = ytqueue-user;
      group = ytqueue-group;
      port = ports.ytqueue.int;
      extTokenFile = config.sops.secrets.ytqueue-ext-token.path;
      queues = {
        ataraxia = "Ataraxia";
        kpoxa = "Kpoxa";
      };
    };

    # Pin uid and gid
    users.users.${ytqueue-user} = {
      description = "ytqueue service user";
      isSystemUser = true;
      group = ytqueue-group;
      uid = users.ytqueue.uid;
    };
    users.groups.${ytqueue-group}.gid = users.ytqueue.gid;

    services.nginx.virtualHosts = mkIf cfg.nginxHost {
      ${domain} = recursiveUpdate nginx.tinyauthSettings {
        # /api/ext/* bypasses Tinyauth by design, so the network allowlist is
        # its only gate and has to cover the whole vhost, not just the UI.
        extraConfig = ''
          allow 127.0.0.1/32;
          allow ::1;
          allow 100.64.0.0/16;
          allow 10.10.10.0/24;
          allow fd7a:115c:a1e0::/64;
          deny all;
          client_max_body_size 64k;
          add_header Referrer-Policy "strict-origin-when-cross-origin" always;
        '';
        locations = {
          "/" = {
            proxyPass = upstream;
            extraConfig = ''
              auth_request /tinyauth;
              auth_request_set $redirection_url $upstream_http_x_tinyauth_location;
              error_page 401 403 =302 $redirection_url;

              proxy_http_version 1.1;
              proxy_set_header Connection "";
            '';
          };
          # API calls must answer 401 instead of a 302: the open UI tab reads it
          # as an expired session and shows the re-login banner.
          "/api/" = {
            proxyPass = upstream;
            extraConfig = ''
              auth_request /tinyauth;

              proxy_http_version 1.1;
              proxy_set_header Connection "";
            '';
          };
          # SSE: same auth, but unbuffered and with timeouts well above the 25 s
          # heartbeat. A regex location does not inherit the /api/ block.
          "~ ^/api/queues/[^/]+/events$" = {
            proxyPass = upstream;
            extraConfig = ''
              auth_request /tinyauth;

              proxy_http_version 1.1;
              proxy_set_header Connection "";

              proxy_buffering off;
              proxy_cache off;
              gzip off;
              proxy_read_timeout 1h;
              proxy_send_timeout 1h;
            '';
          };
          # Extension API: no auth_request; the Go binary checks X-Ext-Token.
          "/api/ext/" = {
            proxyPass = upstream;
            extraConfig = ''
              proxy_http_version 1.1;
              proxy_set_header Connection "";
              proxy_set_header X-Ext-Token $http_x_ext_token;
            '';
          };
          "= /healthz" = {
            proxyPass = upstream;
            extraConfig = ''
              allow 127.0.0.1/32;
              allow ::1;
              deny all;
            '';
          };
        };
      };
    };

    persist.state.directories = [ "/var/lib/ytqueue" ];
  };
}
