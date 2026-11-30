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

  cfg = config.ataraxia.services.memos;
  domain = "memos.ataraxiadev.com";
  nginx = config.ataraxia.services.nginx;
  memos-user = users.memos.name;
  nginx-user = config.services.nginx.user;

  memos-sops-defaults = {
    sopsFile = secretsDir + /${cfg.sopsDir}/memos.yaml;
    owner = memos-user;
    restartUnits = [ "memos.service" ];
  };
in
{
  imports = [ inputs.ataraxiasjel-nur.nixosModules.memos ];
  disabledModules = [ "services/misc/memos.nix" ];

  options.ataraxia.services.memos = {
    enable = mkEnableOption "Enable memos service";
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
    sops.secrets.memos-admin-password = memos-sops-defaults;
    sops.secrets.memos-oidc-client-secret = memos-sops-defaults;

    services.memos = {
      enable = true;
      user = memos-user;
      group = memos-user;
      openFirewall = false;
      environment = {
        MEMOS_DEMO = "false";
        MEMOS_ADDR = "127.0.0.1";
        MEMOS_PORT = ports.memos.str;
        MEMOS_DRIVER = "sqlite";
        MEMOS_INSTANCE_URL = "https://${domain}";
        MEMOS_LOG_LEVEL = "warn";
      };
      settings = {
        instanceSettings = [
          {
            name = "instance/settings/GENERAL";
            generalSetting = {
              disallowUserRegistration = false;
              disallowPasswordAuth = true;
            };
          }
        ];
        identityProviders = [
          {
            name = "identity-providers/pocket-id";
            type = "OAUTH2";
            title = "Pocket ID";
            config.oauth2Config = {
              clientId = "8ba6e986-fc6e-48a1-a9cf-ab1cf28c97a9";
              clientSecret = "\${file:${config.sops.secrets.memos-oidc-client-secret.path}}";
              authUrl = "https://id.ataraxiadev.com/authorize";
              tokenUrl = "https://id.ataraxiadev.com/api/oidc/token";
              userInfoUrl = "https://id.ataraxiadev.com/api/oidc/userinfo";
              scopes = [
                "openid"
                "profile"
                "email"
              ];
              fieldMapping = {
                identifier = "sub";
                displayName = "preferred_username";
                email = "email";
                avatarUrl = "picture";
              };
            };
          }
        ];
        users = [
          {
            name = "users/ataraxiadev";
            username = "ataraxiadev";
            role = "ADMIN";
            password = "\${file:${config.sops.secrets.memos-admin-password.path}}";
          }
        ];
        lifecycle = [
          {
            resource = "users/ataraxiadev";
            preventDestroy = true;
            writeOnlyVersion = 1;
          }
        ];
      };
    };

    # Pin uid and gid
    users.users.${memos-user}.uid = users.memos.uid;
    users.groups.${memos-user}.gid = users.memos.gid;
    users.users.${nginx-user}.extraGroups = [ memos-user ];

    services.nginx.virtualHosts = mkIf cfg.nginxHost {
      ${domain} = recursiveUpdate nginx.defaultSettings {
        locations."/" = {
          proxyPass = "http://127.0.0.1:${ports.memos.str}";
          proxyWebsockets = true;
        };
      };
    };

    persist.state.directories = [ config.services.memos.dataDir ];
  };
}
