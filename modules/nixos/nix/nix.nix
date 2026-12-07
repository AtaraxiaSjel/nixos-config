{
  config,
  lib,
  inputs,
  flake-nixpkgs,
  flake-self,
  ...
}:
let
  inherit (lib) mkEnableOption mkIf mkOption;
  inherit (lib.types) bool;
  cfg = config.ataraxia.defaults.nix;
in
{
  options.ataraxia.defaults.nix = {
    enable = mkEnableOption "Nix defaults";
    pinToRegistry = mkOption {
      type = bool;
      default = true;
      description = ''
        Pin config flake and nixpkgs inputs to registry and filesystem.
        Can be disabled to save space on disk (for example, for containers).
      '';
    };
  };

  config = mkIf cfg.enable {
    environment.etc.nixpkgs = mkIf cfg.pinToRegistry {
      source = flake-nixpkgs.outPath;
    };
    environment.etc.self = mkIf cfg.pinToRegistry {
      source = flake-self.outPath;
    };
    nix = {
      channel.enable = false;
      extraOptions = ''
        keep-outputs = true
        keep-derivations = true
        # Prevent Nix from fetching the registry every time
        flake-registry = ${inputs.flake-registry}/flake-registry.json
      '';
      gc = {
        automatic = true;
        dates = "weekly";
        options = "--delete-older-than 90d";
      };
      registry.ataraxia = mkIf cfg.pinToRegistry {
        flake = flake-self;
      };
      registry.nixpkgs-unstable = mkIf cfg.pinToRegistry {
        flake = inputs.nixpkgs-unstable;
      };
      settings = {
        auto-optimise-store = true;
        experimental-features = [
          "nix-command"
          "flakes"
        ];
        require-sigs = true;
        extra-substituters = [
          "https://nix-cache.ataraxiadev.com"
          "https://nix-community.cachix.org"
          "https://hyprland.cachix.org"
          "https://ataraxiadev-foss.cachix.org"
          "https://ataraxia-builds.cachix.org"
          "https://cache.numtide.com"
          "https://devenv.cachix.org"
          "https://cache.xinux.uz"
          # "https://attic.xuyh0120.win/lantian"
        ];
        extra-trusted-public-keys = [
          "andromedae:ES7JqlM1nQRUXTv/oHbslnYyJjYfwSprVQq6sLVMR8g="
          "niks3-cache-1:mWjWeKHFjNzVi16l+ytwBdEZtyJAJnuCkEPnTCioNwc="
          "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
          "hyprland.cachix.org-1:a7pgxzMz7+chwVL3/pzj6jIBMioiJM7ypFP8PwtkuGc="
          "ataraxiadev-foss.cachix.org-1:ws/jmPRUF5R8TkirnV1b525lP9F/uTBsz2KraV61058="
          "ataraxia-builds.cachix.org-1:TlyNIeTzx4a3Zh3ZCSF10u3O0wLbB31aL2h8xHudDRg="
          "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
          "devenv.cachix.org-1:w1cLUi8dv3hnoSPGAuibQv+f9TZLr6cv/Hm9XgU50cw="
          "cache.xinux.uz:BXCrtqejFjWzWEB9YuGB7X2MV4ttBur1N8BkwQRdH+0="
          # "lantian:EeAUQ+W+6r7EtwnmYjeVwx5kOGEBpjlBfPlzGlTNvHc="
        ];
        trusted-users = [ "root" ];
        use-xdg-base-directories = true;
      };
    };
  };
}
