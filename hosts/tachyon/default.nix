# tachyon — NanoPi R3S-LTS (RK3566), экспериментальный хост.
# Минимальный модуль: board-support из nixos-nanopi-r3s + disko с 16M
# зазором под Rockchip-загрузчик.
#
# Раскладка (и в disko ниже, и в заводском образе — менять только парой
# с дефолтами lib.mkImage: partStart/bootSizeMiB/bootLabel/partLabel):
#   зазор 0–16M: idbloader (32K) + u-boot.itb (8M)
#   p1 16M→528M, FAT32, disk-main-boot  → /boot (extlinux+ядро+initrd)
#   p2 остаток, btrfs, disk-main-root   → сабволюмы (см. disko ниже)
# Отдельный /boot обязателен: inindev u-boot читает ext4/FAT, но НЕ btrfs
# (проверено strings по u-boot.itb — ноль упоминаний), так что /boot как
# каталог на btrfs не загрузился бы: u-boot не нашёл бы extlinux.conf.
# Имена сабволюмов — как в hosts/redshift (rootfs/homefs/persist/nix),
# чтобы rollback-паттерн переносился 1:1; опции SD-настроены
# (compress=zstd,noatime,discard=async — без autodefrag/ssd от redshift,
# на флеше autodefrag лишь добавляет write amplification).
#
# Заводской образ — плоский btrfs-корень (сабволюмы офлайн создать
# нельзя: make-btrfs-fs не монтирует ФС), поэтому initrd при первой
# загрузке конвертирует его в сабволюм-раскладку disko и снимает
# read-only rootfs-blank; все следующие загрузки — откат rootfs к blank
# (erase-your-darlings, только rootfs; /nix живёт отдельно и переживает
# откат вместе с профилями). Живые переустановки (disko --mode /
# nixos-anywhere) получают те же сабволюмы+blank'и штатно через disko
# (subvolumes + postCreateHook) — initrd-миграция тогда no-op.
#
# Что берём из board-репо (и только это):
# - nixosModules.r3s-lts: DTB, консоль ttyS2, initrd-модули, firmware,
#   переименование NIC wan0/lan0 (см. PLAN-R3S.md, commands-logs.txt).
# - nixosModules.register-nix-paths: first-boot регистрация store для
#   ЗАВОДСКОГО образа (не nixos-install). FS-agnostic; на живых системах
#   no-op (ConditionPathExists=/nix-path-registration). Идемпотентен,
#   поэтому переживает и initrd-миграцию, и откаты rootfs к blank
#   (blank содержит файл регистрации, сервис отрабатывает заново).
# modules/image.nix и boot.nix из board-репо НЕ импортим: там жёстко
# ext4 + resize2fs, нам нужен btrfs сразу.
#
# Заводской образ собирается НЕ disko imageBuilder (его VM-флоу несовместим
# с lite-config: явный _module.args.pkgs гасит hostPlatform-форсинг
# systemToInstallNative, в x86_64 VM едут aarch64-тулзы), а board-функцией
# lib.mkImage (FAT через mkdosfs+mtools, btrfs через make-btrfs-fs, sfdisk
# GPT + dd загрузчика, без VM):
#   nix build --impure --expr '
#     let cfg = builtins.getFlake "/home/ataraxia/nixos-config";
#     in cfg.inputs.nixos-nanopi-r3s.lib.mkImage {
#       pkgs = cfg.inputs.nixpkgs.legacyPackages.x86_64-linux;
#       model = "r3s-lts";
#       system = cfg.nixosConfigurations.tachyon;
#       fs = "btrfs"; imageName = "tachyon";
#     }'
{
  lib,
  pkgs,
  inputs,
  ...
}:
{
  imports = [
    ./disko.nix
    ./fixes.nix
    # ./incus.nix
    ./kernel.nix
    ./minimal.nix
    inputs.nixos-nanopi-r3s.nixosModules.r3s-lts
    inputs.nixos-nanopi-r3s.nixosModules.register-nix-paths
    inputs.disko.nixosModules.disko

    inputs.srvos.nixosModules.common
    inputs.srvos.nixosModules.mixins-nix-experimental
    inputs.srvos.nixosModules.mixins-trusted-nix-caches
  ];

  # Не включаем ataraxia-роль server/base: base тянет
  # ataraxia.defaults.boot (limine + xanmod под x86) и hardware-микрокод,
  # что противоречит extlinux + дефолтному aarch64-ядру платы.
  ataraxia.defaults.role = "none";
  # === roles ===
  ataraxia.profiles.hardened = true;
  ataraxia.profiles.minimal = true;
  fonts.enableDefaultPackages = false;
  fonts.fontconfig.enable = false;
  nix.optimise.automatic = false;
  persist.enable = true;
  time.timeZone = "Etc/UTC";
  zramSwap.enable = true;
  services.speechd.enable = false;
  services.userborn.enable = true;
  ataraxia.defaults.run0.enable = true;
  ataraxia.defaults.ssh.enable = true;

  srvos.registerSelf = false;
  srvos.update-diff.enable = false;
  environment = {
    systemPackages = [ pkgs.micro ];
    variables.EDITOR = lib.getExe pkgs.micro;
  };
  # === end roles ===

  # Board уже переименовал NIC в wan0/lan0 через systemd.link
  systemd.network.enable = true;
  networking.nftables.enable = true;
  networking.useNetworkd = true;
  networking.useDHCP = false;
  networking.firewall.enable = true;
  systemd.network.networks = {
    "10-wan" = {
      matchConfig.Name = "wan0";
      networkConfig.DHCP = "yes";
    };
    "20-lan" = {
      matchConfig.Name = "lan0";
      networkConfig.DHCP = "yes";
    };
  };

  # Unprivileged containers use root's allocation (incusd runs as root, so a
  # same-name `incus` user would be ignored); 100000:262144 = four 64k slices.
  # newuidmap opens /etc/subuid with O_NOFOLLOW, so write real files directly.
  system.activationScripts.subuid-materialize = {
    deps = [ "etc" ];
    text = ''
      rm -f /etc/subuid /etc/subgid
      printf '%s\n' 'root:100000:262144' > /etc/subuid
      printf '%s\n' 'root:100000:262144' > /etc/subgid
      chmod 0644 /etc/subuid /etc/subgid
    '';
  };

  # --- Минимум записей на SD ---
  fileSystems."/var/log" = {
    fsType = "tmpfs";
    options = [
      "nodev"
      "nosuid"
      "mode=0755"
    ];
  };
  boot.tmp.useTmpfs = true;
  services.journald.storage = "volatile";
  services.journald.settings.Journal = {
    SystemMaxUse = "8M";
    Compress = true;
  };
  services.logrotate.enable = lib.mkForce false;

  users.users.root.initialHashedPassword = "$y$j9T$jpOuNmz7hPJPWPyT05FAZ/$0iFlDbkW4IetmbTWkq0/cdnXkQ.JDBDZgzz52sueLt3";
  services.openssh.enable = true;

  system.stateVersion = "26.05";
}
