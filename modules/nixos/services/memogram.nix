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
    ;
  inherit (lib.types) str;
  inherit (config.ataraxia.lists) ports users;

  cfg = config.ataraxia.services.memogram;
  memogram-user = users.memogram.name;

  memogram-sops-defaults = {
    sopsFile = secretsDir + /${cfg.sopsDir}/memogram.yaml;
    owner = memogram-user;
    restartUnits = [ "memogram.service" ];
  };
in
{
  imports = [ inputs.ataraxiasjel-nur.nixosModules.memogram ];

  options.ataraxia.services.memogram = {
    enable = mkEnableOption "Enable memogram service";
    sopsDir = mkOption {
      type = str;
      default = config.networking.hostName;
      description = ''
        Name for sops secrets directory. Defaults to hostname.
      '';
    };
  };

  config = mkIf cfg.enable {
    sops.secrets.memogram-bot-token = memogram-sops-defaults;
    sops.secrets.memogram-allowed-usernames = memogram-sops-defaults;
    sops.templates.memogram-env = {
      content = ''
        BOT_TOKEN=${config.sops.placeholder.memogram-bot-token}
        ALLOWED_USERNAMES=${config.sops.placeholder.memogram-allowed-usernames}
      '';
      restartUnits = [ "memogram.service" ];
    };

    services.memogram = {
      enable = true;
      user = memogram-user;
      group = memogram-user;
      serverAddr = "http://127.0.0.1:${ports.memos.str}";
      # allowedUsernames = [ ];
      # botProxyAddr = null;
      # environment = { };
      environmentFiles = [ config.sops.templates.memogram-env.path ];
    };

    # Pin uid and gid
    users.users.${memogram-user}.uid = users.memogram.uid;
    users.groups.${memogram-user}.gid = users.memogram.gid;

    persist.state.directories = [ config.services.memogram.dataDir ];
  };
}
