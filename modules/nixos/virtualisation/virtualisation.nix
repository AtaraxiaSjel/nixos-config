{
  config,
  lib,
  pkgs,
  inputs,
  useHomeManager,
  ...
}:
let
  inherit (lib)
    attrNames
    genAttrs
    mkEnableOption
    mkIf
    mkMerge
    optional
    ;
  cfg = config.ataraxia.virtualisation;
  inherit (config.virtualisation.quadlet) networks;

  defaultUser = config.ataraxia.defaults.users.defaultUser;
in
{
  imports = [ inputs.ataraxiasjel-builds.nixosModules.podman-zfs-shim ];

  options.ataraxia.virtualisation = {
    docker = mkEnableOption "Enable docker";
    libvirt = mkEnableOption "Enable libvirt";
    podman = mkEnableOption "Enable podman";
  };

  config = mkMerge [
    {
      virtualisation = {
        oci-containers.backend = if (!cfg.podman && cfg.docker) then "docker" else "podman";
        containers.containersConf.settings = {
          network = {
            dns_servers = [
              "10.10.10.1"
              "host"
            ];
          };
        };
        containers.storage.settings = {
          storage = {
            # TODO: add rootless
            rootful = {
              driver = "overlay";
              graphroot = "/var/lib/containers/storage";
              runroot = "/run/containers/storage";
            };
          };
        };
        quadlet = {
          enable = cfg.podman;
          autoEscape = true;
          autoUpdate.enable = true;
          networks = {
            br-services.networkConfig = {
              disableDns = false;
              dns = [
                "10.10.10.9"
                "10.10.10.1"
              ];
              driver = "bridge";
              ipamDriver = "host-local";
              ipv6 = false;
              name = "br-services";
              podmanArgs = [ "--interface-name=br-services" ];
              subnets = [ "10.99.0.0/16" ];
            };
          };
        };
      };

      networking.firewall = {
        trustedInterfaces =
          optional cfg.libvirt "virbr0" ++ optional (networks ? "br-services") "br-services";
        interfaces = (
          genAttrs ([ "podman*" ] ++ attrNames config.virtualisation.quadlet.networks) (_: {
            allowedUDPPorts = [
              53
              5353
            ];
            allowedTCPPorts = [
              53
              5353
            ];
          })
        );
      };
    }

    (mkIf (cfg.podman || cfg.docker) {
      users.users.${defaultUser} = {
        subUidRanges = [
          {
            startUid = 100000;
            count = 65536;
          }
        ];
        subGidRanges = [
          {
            startGid = 100000;
            count = 65536;
          }
        ];
      };
    })

    (mkIf cfg.libvirt {
      virtualisation = {
        libvirtd = {
          enable = true;
          qemu = {
            runAsRoot = false;
            swtpm.enable = true;
            vhostUserPackages = [ pkgs.virtiofsd ];
          };
          onBoot = "ignore";
          onShutdown = "shutdown";
        };
        spiceUSBRedirection.enable = true;
      };

      users.users."qemu-libvirtd" = mkIf cfg.libvirt {
        extraGroups = lib.optionals (!config.virtualisation.libvirtd.qemu.runAsRoot) [
          "input"
          "kvm"
          "libvitrd"
        ];
      };

      persist.state.directories = [ "/var/lib/libvirt" ];

      home-manager = mkIf useHomeManager {
        users.${defaultUser}.home.file.".config/libvirt/libvirt.conf".text = ''
          uri_default = "qemu:///system"
        '';
      };
    })

    (mkIf cfg.docker {
      virtualisation.docker = {
        enable = true;
        daemon.settings = {
          features = {
            buildkit = true;
          };
        };
        storageDriver = "overlay2";
      };

      environment.systemPackages = [ pkgs.docker-compose ];

      persist.state.directories = [ "/var/lib/docker" ];
    })

    (mkIf cfg.podman {
      virtualisation.podman = {
        enable = true;
        defaultNetwork.settings.dns_enabled = true;
        dockerCompat = !config.virtualisation.docker.enable;
        dockerSocket.enable = !config.virtualisation.docker.enable;
      };

      environment.systemPackages = [ pkgs.podman-compose ];

      persist.state.directories = [ "/var/lib/containers" ];

      home-manager = mkIf useHomeManager {
        users.${defaultUser} = {
          home.file.".config/containers/storage.conf".text = ''
            [storage]
            driver = "overlay"
          '';
          persist.state.directories = [
            ".config/containers"
            ".local/share/containers"
          ];
        };
      };
    })
  ];
}
