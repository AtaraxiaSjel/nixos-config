{
  config,
  pkgs,
  lib,
  inputs,
  secretsDir,
  flake-self,
  ...
}:
let
  inherit (lib) getName getVersion mkForce;
  defaultUser = config.ataraxia.defaults.users.defaultUser;
  gh-token-nix = config.sops.secrets.gh-token-nix.path;

  lanAddress = "10.10.10.100";

  niks3-wrapped = pkgs.symlinkJoin {
    inherit (pkgs.niks3) meta version;
    name = "${getName pkgs.niks3}-wrapped-${getVersion pkgs.niks3}";
    paths = [ pkgs.niks3 ];
    preferLocalBuild = true;
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram $out/bin/niks3 \
        --set-default NIKS3_SERVER_URL "https://nix-cache.ataraxiadev.com" \
        --set-default NIKS3_AUTH_TOKEN_FILE "${config.sops.secrets.niks3-api-token.path}"
    '';
  };
in
{
  imports = [
    ./hardware-configuration.nix
    ./boot.nix
    ./mitmproxy
    ./looking-glass.nix
    # ./nspawn.nix

    inputs.catppuccin.nixosModules.catppuccin
    inputs.lsfg-vk.nixosModules.default
  ];

  nixpkgs.overlays = [
    (final: prev: (import (flake-self + /overlays/andromedae.nix) inputs) final prev)
  ];
  sops.secrets.nix-secret-key.sopsFile = secretsDir + /${config.networking.hostName}/nix.yaml;
  sops.secrets.context7-apikey = {
    sopsFile = secretsDir + /shared/ai.yaml;
    owner = defaultUser;
  };
  sops.secrets.gh-token = {
    sopsFile = secretsDir + /shared/misc.yaml;
    owner = defaultUser;
  };
  sops.secrets.mcp-gateway = {
    sopsFile = secretsDir + /shared/ai.yaml;
    owner = defaultUser;
  };
  sops.secrets.niks3-api-token = {
    sopsFile = secretsDir + /shared/misc.yaml;
    owner = defaultUser;
  };
  # Github api token for rate-limiting
  sops.secrets.gh-token-nix = {
    sopsFile = secretsDir + /shared/misc.yaml;
    owner = defaultUser;
    group = "root";
    mode = "440";
  };
  nix.extraOptions = ''
    !include ${gh-token-nix}
  '';
  nix.settings.secret-key-files = [ config.sops.secrets.nix-secret-key.path ];

  catppuccin.enable = true;
  catppuccin.autoEnable = true;
  catppuccin.accent = "mauve";
  catppuccin.flavor = "mocha";
  catppuccin.cache.enable = true;

  ataraxia.defaults.role = "desktop";
  ataraxia.defaults.hardware.cpuVendor = "amd";
  ataraxia.defaults.hardware.gpuVendor = "amd";
  # Impermanence
  ataraxia.filesystems.zfs.enable = true;
  ataraxia.filesystems.zfs.eraseOnBoot.enable = true;
  ataraxia.filesystems.zfs.eraseOnBoot.snapshots = [
    "rpool/nixos/root@empty"
    "rpool/user/home@empty"
  ];
  ataraxia.filesystems.zfs.mountpoints = [
    "/media/libvirt"
    "/nix"
    "/persist"
    "/srv"
    "/var/lib/containers"
    "/var/lib/docker"
    "/var/lib/libvirt"
    "/var/lib/postgresql"
    "/var/log"
  ];

  ataraxia.networkmanager.enable = false;
  networking.networkmanager.enable = false;
  ataraxia.networkd = {
    enable = true;
    ifname = "enp10s0";
    mac = "10:ff:e0:e1:8d:13";
    bridge.enable = true;
    ipv4 = [
      {
        address = "${lanAddress}/24";
        gateway = "10.10.10.1";
      }
    ];
  };

  boot.binfmt.addEmulatedSystemsToNixSandbox = true;
  boot.binfmt.emulatedSystems = [
    "aarch64-linux"
    "riscv32-linux"
    "riscv64-linux"
  ];
  boot.kernelParams = [
    "zfs.zfs_arc_max=${toString (4 * 1024 * 1024 * 1024)}"
    "zfs.zfs_arc_min=${toString (512 * 1024 * 1024)}"
    "zfs.zfs_arc_sys_free=${toString (1 * 1024 * 1024 * 1024)}"
  ];

  boot.kernelModules = [ "amneziawg" ];
  boot.extraModulePackages = with config.boot.kernelPackages; [ amneziawg ];

  # Home-manager
  home-manager.users.${defaultUser} = { config, lib, ... }: {
    imports = [ ./ai ];
    nix.extraOptions = ''
      !include ${gh-token-nix}
    '';
    # TODO: remove after migrate to use lua config
    catppuccin.alacritty.enable = false;
    catppuccin.hyprland.enable = false;
    catppuccin.qt5ct.enable = false;
    catppuccin.kvantum.enable = false;
    ataraxia.theme.catppuccin.enable = true;
    # ataraxia.theme.catppuccin.gtk = false;
    ataraxia.wayland.waybar.enable = false;

    ataraxia.defaults.role = "desktop";
    ataraxia.programs.atuin.enable = true;
    ataraxia.programs.brave.enable = true;
    ataraxia.programs.cadence.enable = true;
    ataraxia.programs.devenv.enable = true;
    ataraxia.programs.element-desktop.enable = true;
    ataraxia.programs.emulators.enable = true;
    ataraxia.programs.gaming.enable = true;
    ataraxia.programs.mangohud.enable = true;
    ataraxia.programs.mangohud.fpsLimit = 165;
    ataraxia.programs.nushell.enable = true;
    ataraxia.programs.umu-launcher.enable = true;
    ataraxia.programs.winboat.enable = true;
    ataraxia.programs.zed-editor.enable = true;
    ataraxia.programs.zen-browser.enable = true;
    ataraxia.services.modprobed-db.enable = true;

    programs.nh.enable = true;
    programs.nh.osFlake = "${config.home.homeDirectory}/nixos-config";

    programs.ssh = {
      enable = true;
      enableDefaultConfig = false;
      settings = {
        "*" = {
          ServerAliveInterval = 60;
          ServerAliveCountMax = 3;
          # Multiplexing: second and subsequent connections to the same server
          # open instantly, reusing the first socket
          ControlMaster = "auto";
          ControlPath = "~/.ssh/master-%r@%n:%p";
          ControlPersist = "10m";
        };
        orion.HostName = "orion.lan";
        vega.HostName = "vega.lan";
        pulsar.HostName = "pulsar.lan";
        tachyon.HostName = "tachyon.lan";
        cloverleaf = {
          HostName = "panel.ataraxiadev.com";
          Port = 32323;
        };
        redshift = {
          HostName = "drive.ataraxiadev.com";
          Port = 32323;
        };
        blueshift = {
          HostName = "disk.ataraxiadev.com";
          Port = 32323;
        };
        cygnus = {
          HostName = "memo.ataraxiadev.com";
          Port = 32323;
        };
        platformio = {
          HostName = "10.10.10.190";
          LocalForward = "127.0.0.1:8080 127.0.0.1:8080";
        };
        armbian-x86_64 = {
          HostName = "10.10.10.248";
        };
      };
    };

    wayland.windowManager.hyprland.settings = {
      monitor = mkForce [
        "DP-3,2560x1440@164.998993,0x0,1,bitdepth,10,cm,srgb,vrr,1"
        "HDMI-A-1,1920x1080@60,-1920x360,1,vrr,0"
        ",highres,auto,1"
      ];
      misc.vrr = 1;
    };

    home.packages = with pkgs; [
      android-tools
      anydesk
      appimage-run
      arkivist
      awscli2
      bubblewrap
      ccache
      dnsutils
      ffmpeg
      freerdp
      handbrake
      llama-cpp
      lsof
      modprobed-db
      ncdu
      nfs-utils
      nix-diff
      nix-graph
      nix-init
      nix-tree
      nix-update
      nix-update-docker-image
      nixd
      nixfmt
      nixos-anywhere
      openshot-qt
      quadpin
      radeontop
      rust-analyzer
      sqlitebrowser
      sshfs
      tigervnc
      tokei
      via
      winbox4
      zfs-dedup

      libreoffice-qt
      # onlyoffice-desktopeditors

      niks3-wrapped

      # dbeaver-bin
      # dig.dnsutils
      # distrobox
      # exercism
      # freerdp
      # kdePackages.merkuro
      # libsForQt5.ark
      # libsForQt5.dolphin
      # maa-cli
      # mitmproxy
      # mkvtoolnix
      # packwiz
      # piper
      # streamrip
      # wayvnc
      # winbox
      # yt-archivist
    ];

    home.sessionVariables = {
      WAYLANDDRV_PRIMARY_MONITOR = "DP-3";
      AWS_CONFIG_FILE = "${config.xdg.configHome}/aws/config";
      AWS_SHARED_CREDENTIALS_FILE = "${config.xdg.configHome}/aws/credentials";
    };

    xdg.configFile."uwsm/env".text = ''
      export WAYLANDDRV_PRIMARY_MONITOR="DP-3"
    '';

    home.activation.cadenceScripts =
      let
        script = pkgs.writeShellScript "arkivist-sync.sh" ''
          exec ${lib.getExe pkgs.arkivist} sync
        '';
      in
      lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        TARGET_DIR="${config.xdg.configHome}/cadence/scripts/1d"
        $DRY_RUN_CMD mkdir -p $VERBOSE_ARG "$TARGET_DIR"
        $DRY_RUN_CMD install -m 755 $VERBOSE_ARG ${script} "$TARGET_DIR/arkivist-sync.sh"
      '';

    startupApplications = [
      "${pkgs.xrandr}/bin/xrandr --output DP-3 --primary"
    ];

    persist.state.directories = [
      ".anydesk"
      ".config/aws"
      ".config/ghb"
      ".config/image-updater"
      ".config/lsfg-vk"
      ".config/nix-init"
      ".config/obs-studio"
      ".config/OpenRGB"
      ".config/openshot_qt"
      ".config/quadpin"
      ".config/rustdesk"
      ".config/sops/age"
      ".local/share/modpack-backup"
      "nixos-config"
      "projects"

      ".config/arkivist"
      ".local/share/arkivist"
    ];

    home.stateVersion = "26.05";
  };

  # TODO: move to its own module
  programs.nix-ld = {
    enable = true;
    libraries = with pkgs; [
      # Base for native extensions and GUI toolkits
      glib
      fontconfig
      freetype
      dbus
      expat
      libGL
      mesa
      libdrm
      libgbm
      libxkbcommon
      # Chromium / Electron / Playwright runtime
      nss
      nspr
      alsa-lib
      cups
      atk
      at-spi2-atk
      at-spi2-core
      pango
      cairo
      gdk-pixbuf
      gtk3
      # X11
      libx11
      libxcb
      libxcomposite
      libxdamage
      libxext
      libxfixes
      libxrandr
      libxshmfence
      libxtst
    ];
  };

  hardware.uinput.enable = true;
  hardware.keyboard.qmk.enable = true;
  services.udev.packages = [ pkgs.via ];

  # Services
  hardware.i2c.enable = true;
  services.hardware.openrgb.enable = true;
  services.postgresql.settings = {
    full_page_writes = "off";
    wal_init_zero = "off";
    wal_recycle = "off";
  };
  programs.extra-container.enable = true;
  programs.obs-studio.enable = true;
  programs.obs-studio.package =
    inputs.ataraxiasjel-builds.packages.${pkgs.stdenv.hostPlatform.system}.obs-studio;

  ataraxia.virtualisation.libvirt = true;
  ataraxia.virtualisation.podman = true;

  ataraxia.defaults.bluetooth.enable = true;
  ataraxia.programs.lact.enable = true;
  ataraxia.programs.steam.enable = false;
  ataraxia.programs.moon-crab.enable = true;
  ataraxia.programs.waydroid.enable = true;
  ataraxia.services.lanotifica.enable = true;
  ataraxia.vpn.sing-box.enable = true;
  ataraxia.vpn.sing-box.config = "ataraxia-singbox";
  ataraxia.vpn.amnezia-vpn.enable = true;

  networking.firewall.trustedInterfaces = [
    "virbr-lan"
    "virbr-wan"
  ];

  networking.firewall = {
    allowedTCPPorts = [
      3724
      8085
      30980
    ];
    allowedUDPPorts = [
      5555
      30980
    ];
  };

  # Mesa from unstable channel
  # hardware.graphics.package = pkgs.mesaUnstable;
  # hardware.graphics.package32 = pkgs.mesaUnstablei686;
  # programs.hyprland.package = pkgs.hyprlandUnstable;
  # programs.hyprland.portalPackage = pkgs.hyprlandPortalUnstable;
  services.lsfg-vk.enable = true;
  services.lsfg-vk.ui.enable = true;

  # Secure boot
  environment.systemPackages = builtins.attrValues {
    inherit (pkgs) sbctl tor;
  };
  boot.loader.limine.secureBoot.enable = true;
  boot.loader.limine.extraEntries = ''
    /Windows
    //Windows 10
            protocol: efi
            # This tells the efi protocol to call the specified EFI file and load it.
            path: boot():/EFI/Microsoft/Boot/bootmgfw.efi
            comment: Boot Microsoft Windows
  '';

  # dufs lan share
  services.dufs = {
    enable = true;
    bindAddresses = [ lanAddress ];
    port = 5000;
    openFirewall = true;
    user = defaultUser;
    group = "users";
    servePath = "/srv/share";
    settings = {
      allow-delete = true;
      allow-upload = true;
      compress = "low";
      hidden = [ "*.tmp" ];
    };
  };
  # Auto-mount lan nfs share
  fileSystems =
    let
      options = [
        "uid=${toString config.users.users.${defaultUser}.uid}"
        "gid=${toString config.users.groups.users.gid}"
        "user"
        "noatime"
        "windows_names"
        # "hide_hid_files"
        # "big_writes"
        "dmask=022"
        "fmask=022"
        "nofail"
      ];
    in
    {
      "/media/files" = {
        fsType = "ntfs";
        device = "/dev/disk/by-partuuid/15fa11a1-a6d8-4962-9c03-74b209d7c46a";
        inherit options;
      };
      "/media/extra" = {
        fsType = "ntfs";
        device = "/dev/disk/by-partuuid/1f526099-6092-4006-8dfa-22c0cc1e45db";
        inherit options;
      };
      "/media/local-nfs" = {
        device = "10.10.10.11:/";
        fsType = "nfs4";
        options = [
          "nfsvers=4.2"
          "noauto"
          "x-systemd.automount"
          "x-systemd.idle-timeout=600"
          "users"
        ];
      };
    };

  persist.state.directories = [
    "/var/lib/OpenRGB"
    "/var/lib/sbctl"
  ];

  system.stateVersion = "26.05";
}
