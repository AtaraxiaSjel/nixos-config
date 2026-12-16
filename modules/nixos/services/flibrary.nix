{
  config,
  lib,
  inputs,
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

  cfg = config.ataraxia.services.flibrary-opds;
  nginx = config.ataraxia.services.nginx;
  flibrary-user = users.flibrary.name;
  domain = "books.ataraxiadev.com";
in
{
  imports = [ inputs.ataraxiasjel-nur.nixosModules.flibrary-opds ];

  options.ataraxia.services.flibrary-opds = {
    enable = mkEnableOption "Enable flibrary service";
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
    services.flibrary-opds = {
      enable = true;
      host = "127.0.0.1";
      port = ports.flibrary.int;
      user = flibrary-user;
      group = flibrary-user;
      library = "/media/nas/media-stack/media/flibusta";
      inpx = "/media/nas/media-stack/media/flibusta/fb2.flibusta.lib.rus.ec.7z.inpx";
    };

    # Pin uid and gid
    users.users.${flibrary-user}.uid = users.flibrary.uid;
    users.groups.${flibrary-user}.gid = users.flibrary.gid;

    services.nginx.virtualHosts = mkIf cfg.nginxHost {
      ${domain} = recursiveUpdate nginx.tinyauthSettings {
        locations."/" = {
          proxyPass = "http://127.0.0.1:${ports.flibrary.str}";
          proxyWebsockets = true;
          extraConfig = ''
            allow 127.0.0.1/32;
            allow 100.64.0.0/16;
            allow 10.10.10.0/24;
            allow fd7a:115c:a1e0::/64;
            deny all;

            auth_request /tinyauth;
            auth_request_set $redirection_url $upstream_http_x_tinyauth_location;
            error_page 401 403 =302 $redirection_url;
          '';
        };
      };
    };

    persist.state.directories = [ config.services.flibrary-opds.stateDir ];
  };
}
