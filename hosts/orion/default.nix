{
  lib,
  pkgs,
  inputs,
  ...
}:
let
  inherit (lib) concatLists unique;
in
{
  imports = [
    inputs.srvos.nixosModules.server
    inputs.srvos.nixosModules.mixins-terminfo

    ./backups.nix
    ./boot.nix
    ./disk-config.nix
    ./nginx.nix
  ];

  ataraxia.defaults.role = "server";
  ataraxia.defaults.hardware.cpuVendor = "intel";
  ataraxia.defaults.hardware.graphics = true;
  # Impermanence
  ataraxia.filesystems.zfs.enable = true;
  ataraxia.filesystems.zfs.eraseOnBoot.enable = true;
  ataraxia.filesystems.zfs.eraseOnBoot.snapshots = [
    "rpool/nixos/root@empty"
    "rpool/user/home@empty"
  ];
  ataraxia.filesystems.zfs.mountpoints = [
    "/etc/secrets"
    "/media/libvirt"
    "/nix"
    "/persist"
    "/srv"
    "/srv/garage"
    "/var/lib/containers"
    "/etc/secrets"
    "/var/lib/docker"
    "/var/lib/libvirt"
    "/var/lib/nixos-containers"
    "/var/lib/postgresql"
    "/var/log"
    "/vol"
  ];

  ataraxia.networkd = {
    enable = true;
    domain = "home.ataraxiadev.com";
    ifname = "enp2s0";
    mac = "d4:3d:7e:26:a8:af";
    bridge.enable = true;
    ipv4 = [
      {
        address = "10.10.10.10/24";
        gateway = "10.10.10.1";
      }
    ];
  };
  systemd.network = {
    netdevs = {
      "10-br66" = {
        netdevConfig = {
          Kind = "bridge";
          Name = "br66";
        };
      };
      "20-vlan66" = {
        netdevConfig = {
          Kind = "vlan";
          Name = "vlan66";
        };
        vlanConfig = {
          Id = 66;
        };
      };
    };
    networks = {
      "30-wired" = {
        vlan = [ "vlan66" ];
      };
      "20-vlan66" = {
        matchConfig.Name = "vlan66";
        networkConfig = {
          Bridge = "br66";
          LinkLocalAddressing = "no";
          IPv6AcceptRA = false;
        };
      };
      "30-br66" = {
        matchConfig.Name = "br66";
        networkConfig = {
          LinkLocalAddressing = "no";
          IPv6AcceptRA = false;
        };
        linkConfig = {
          ActivationPolicy = "up";
        };
      };
    };
  };

  security.lockKernelModules = lib.mkForce false;
  environment.memoryAllocator.provider = lib.mkForce "libc";

  # Services
  services.postgresql.enable = true;
  services.postgresql.settings = {
    full_page_writes = "off";
    wal_init_zero = "off";
    wal_recycle = "off";
  };

  # Auto-mount lan nfs share
  fileSystems."/media/local-nfs" = {
    device = "10.10.10.11:/";
    fsType = "nfs4";
    options = [
      "nfsvers=4.2"
      "x-systemd.automount"
      "noauto"
    ];
  };

  environment.systemPackages = with pkgs; [
    _7zip-zstd-rar
    bat
    bottom
    dnsutils
    fd
    kitty.terminfo
    micro
    mkvtoolnix-cli
    nfs-utils
    nh
    nnn
    pwgen
    ripgrep
    rsync
    rustic
    smartmontools

    javaPackages.compiler.temurin-bin.jre-21
  ];

  ataraxia.containers.docker-socket-proxy.enable = true;
  ataraxia.containers.filestash.enable = true;
  ataraxia.containers.flaresolverr.enable = true;
  ataraxia.containers.garage-webui.enable = true;
  ataraxia.containers.home-assistant.enable = true;
  ataraxia.containers.kasmweb.enable = true;
  ataraxia.containers.lampac.enable = true;
  ataraxia.containers.lldap.enable = true;
  ataraxia.containers.media-stack.enable = true;
  ataraxia.containers.pocket-id.enable = true;
  ataraxia.containers.remnawave.enable = true;
  ataraxia.containers.remnawave-node.enable = true;
  ataraxia.containers.remnawave-node.port = 46812;
  ataraxia.containers.sing-box-filter.enable = true;
  ataraxia.containers.tinyauth.enable = true;
  ataraxia.containers.tinyproxy.enable = true;
  ataraxia.containers.tor.enable = true;
  ataraxia.containers.uptime-kuma.enable = true;
  ataraxia.security.acme.enable = true;
  ataraxia.services.endfield-daily.enable = true;
  ataraxia.services.flibrary-opds.enable = true;
  ataraxia.services.forgejo.enable = true;
  ataraxia.services.garage.enable = true;
  ataraxia.services.kiwix-serve.enable = true;
  ataraxia.services.memogram.enable = true;
  ataraxia.services.memos.enable = true;
  ataraxia.services.niks3.enable = true;
  ataraxia.services.ntfy-sh.enable = true;
  ataraxia.services.rustdesk.enable = true;
  ataraxia.services.searxng.enable = true;
  ataraxia.services.slskd.enable = true;
  ataraxia.services.suwayomi.enable = true;
  ataraxia.services.syncyomi.enable = true;
  ataraxia.services.vaultwarden.enable = true;
  ataraxia.services.ytqueue.enable = true;
  ataraxia.services.headscale.enable = true;
  ataraxia.services.headscale.extraDns = unique (
    concatLists (
      map
        (name: [
          {
            inherit name;
            type = "A";
            value = "100.64.0.1";
          }
          {
            inherit name;
            type = "AAAA";
            value = "fd7a:115c:a1e0::1";
          }
        ])
        [
          "api.ataraxiadev.com"
          "auth.ataraxiadev.com"
          "cache.ataraxiadev.com"
          "cal.ataraxiadev.com"
          "code.ataraxiadev.com"
          "desk.ataraxiadev.com"
          "dns.ataraxiadev.com"
          "docs.ataraxiadev.com"
          "element.ataraxiadev.com"
          "files.ataraxiadev.com"
          "git.ataraxiadev.com"
          "home-hypervisor"
          "home.ataraxiadev.com"
          "id.ataraxiadev.com"
          "incus.ataraxiadev.com"
          "jellyfin.ataraxiadev.com"
          "joplin.ataraxiadev.com"
          "kavita.ataraxiadev.com"
          "ldap.ataraxiadev.com"
          "ldap.ataraxiadev.com"
          "lib.ataraxiadev.com"
          "matrix.ataraxiadev.com"
          "medusa.ataraxiadev.com"
          "music.ataraxiadev.com"
          "net.ataraxiadev.com"
          "ntfy.ataraxiadev.com"
          "openbooks.ataraxiadev.com"
          "pdf.ataraxiadev.com"
          "prowlarr.ataraxiadev.com"
          "qbit.ataraxiadev.com"
          "radarr.ataraxiadev.com"
          "restic.ataraxiadev.com"
          "s3.ataraxiadev.com"
          "sonarr.ataraxiadev.com"
          "stats.ataraxiadev.com"
          "sub.ataraxiadev.com"
          "sync.ataraxiadev.com"
          "tinyauth.ataraxiadev.com"
          "tools.ataraxiadev.com"
          "tube.ataraxiadev.com"
          "turn.ataraxiadev.com"
          "uptime.ataraxiadev.com"
          "vault.ataraxiadev.com"
          "vw.ataraxiadev.com"
          "wave.ataraxiadev.com"
          "wg.ataraxiadev.com"
          "wiki.ataraxiadev.com"
        ]
    )
  );

  ataraxia.virtualisation.guests = {
    omv = {
      autoStart = true;
      user = "root";
      group = "root";
      xmlFile = ./vm/omv.xml;
    };
  };

  networking.firewall.allowedTCPPorts = [
    9050
    25565
  ];

  system.stateVersion = "25.05";
}
