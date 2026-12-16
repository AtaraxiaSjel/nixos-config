{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib) mkEnableOption mkIf;
  cfg = config.ataraxia.defaults.git;
in
{
  options.ataraxia.defaults.git = {
    enable = mkEnableOption "Default git settings";
  };

  config = mkIf cfg.enable {
    home.packages = [ pkgs.gh ];
    programs = {
      git = {
        enable = true;
        lfs.enable = true;
        settings = {
          core = {
            editor = "code --wait";
          };
          init = {
            defaultBranch = "dev";
          };
          pull.rebase = true;
          safe.directory = "*";
          user = {
            email = "ataraxiadev@ataraxiadev.com";
            name = "Dmitriy Kholkin";
          };
          url."git@github.com:".insteadOf = [
            "https://github.com/"
            "git://github.com/"
          ];
        };
        signing = {
          signByDefault = true;
          key = "922DA6E758A0FE4CFAB4E4B2FD266B810DF48DF2";
        };
        ignores = [
          ".direnv"
          "*~"
          ".#*"
          "#*#"
        ];
      };
      difftastic = {
        enable = true;
        git.enable = true;
        options = {
          background = "dark";
          color = "always";
          # display = "inline";
        };
      };
    };

    persist.state.directories = [ ".config/gh" ];
  };
}
