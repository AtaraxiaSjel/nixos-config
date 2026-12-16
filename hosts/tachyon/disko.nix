{
  lib,
  pkgs,
  ...
}:
{
  # --- Диск: GPT с зазором 16M под Rockchip-загрузчик ---
  # SPL грузится с фиксированных LBA (idbloader ~32K, u-boot ~8M),
  # поэтому первый раздел стартует с 16M.
  # p1 FAT32 /boot — u-boot не читает btrfs, extlinux+ядро+initrd только тут.
  # p2 btrfs — сабволюмы в стиле hosts/redshift (имена 1:1, опции под SD).
  # ВАЖНО: label заданы явно. Дефолт disko — "<type>-<disk>-<раздел>"
  # (здесь вышло бы gpt-main-root), а mkImage и initrd ждут disk-main-*.
  # Эта декларация — для живой системы (fileSystems) и живых
  # переустановок (disko --mode / nixos-anywhere): зазор 0–16M вне
  # разделов, загрузчик их переживает. Заводской образ собирается
  # board-функцией lib.mkImage с той же геометрией (см. шапку файла).
  # disko.imageBuilder здесь намеренно НЕТ: его VM-флоу несовместим
  # с lite-config (см. шапку), фабрика — только через mkImage.
  disko.devices.disk.main =
    let
      # SD-опции: как redshift, но без autodefrag (лишняя запись на флеш)
      # и ssd (на SD автораспознаётся); discard=async обязателен для флеша.
      sdMountOpts = [
        "compress=zstd"
        "noatime"
        "discard=async"
      ];
      blank-snapshots =
        subvolumes:
        lib.concatStringsSep "\n" (
          lib.mapAttrsToList (
            name: _value: "btrfs subvolume snapshot -r /mnt${name} /mnt/snapshots${name}-blank"
          ) subvolumes
        );
    in
    {
      type = "disk";
      # На этой плате SD видна как mmcblk1 (см. commands-logs.txt);
      # важно для disko --mode destroy,format,mount / nixos-anywhere.
      device = "/dev/mmcblk1";
      imageSize = "4G";
      imageName = "tachyon";
      content = {
        type = "gpt";
        partitions.boot = {
          label = "disk-main-boot";
          start = "16M";
          size = "512M";
          type = "0700";
          content = {
            type = "filesystem";
            format = "vfat";
            mountpoint = "/boot";
            mountOptions = [ "umask=0077" ];
          };
        };
        partitions.root = {
          label = "disk-main-root";
          size = "100%";
          content = rec {
            type = "btrfs";
            extraArgs = [ "-f" ];
            postCreateHook = ''
              mount -t btrfs /dev/disk/by-partlabel/disk-main-root /mnt
            ''
            + blank-snapshots subvolumes
            + ''
              umount /mnt
            '';
            subvolumes = {
              "/snapshots" = { };
              "/rootfs" = {
                mountpoint = "/";
                mountOptions = sdMountOpts;
              };
              "/homefs" = {
                mountpoint = "/home";
                mountOptions = sdMountOpts;
              };
              "/persist" = { };
              "/persist/nix" = {
                mountpoint = "/nix";
                mountOptions = sdMountOpts;
              };
              "/persist/impermanence" = {
                mountpoint = "/persist";
                mountOptions = sdMountOpts;
              };
              # Workload state must survive rootfs rollbacks: dedicated
              # top-level subvolume (sibling of rootfs, never snapshotted
              # for blank, never rolled back). Snapshots/send-receive for
              # backups are an operational layer on top, not disko.
              "/incus" = {
                mountpoint = "/var/lib/incus";
                mountOptions = sdMountOpts;
              };
            };
          };
        };
      };
    };

  # --- First-boot: плоский заводской btrfs → сабволюмы + откат rootfs ---
  # Заводской образ плоский (сабволюмы офлайн не создать), а fileSystems
  # выше монтируют subvol=/rootfs — без конвертации первая загрузка
  # упала бы. Конвертация — отдельным initrd-юнитом ПЕРЕД sysroot.mount
  # (в systemd stage-1, а он здесь дефолт, postDeviceCommands запрещён
  # ассёртом — только services, паттерн erase-модуля filesystems/btrfs).
  # Раз: если /rootfs нет — создаём раскладку снапшотом плоского top'а
  # (стор переезжает COW-разделяемо за O(1), копирования нет) и снимаем
  # read-only rootfs-blank. Два: если раскладка есть — откатываем
  # rootfs к blank (erase-your-darlings, только rootfs; /nix живёт отдельно
  # и переживает откат вместе с профилями). Живые disko-установки получают
  # сабволюмы+blank'и штатно через disko — первая ветка тогда no-op.
  # Принцип для роутера — деградация вместо падения: нет blank'а,
  # грузимся как есть, с предупреждением в журнал.
  boot.initrd.systemd.services.tachyon-btrfs-layout = {
    description = "Convert flat factory btrfs to subvolume layout, roll back rootfs to blank";
    wantedBy = [ "initrd.target" ];
    # Ждать девайс явно: иначе гонка с udev (by-partlabel ещё нет).
    # Имя — systemd-escape -p /dev/disk/by-partlabel/disk-main-root.
    requires = [ ''dev-disk-by\x2dpartlabel-disk\x2dmain\x2droot.device'' ];
    after = [ ''dev-disk-by\x2dpartlabel-disk\x2dmain\x2droot.device'' ];
    before = [ "sysroot.mount" ];
    unitConfig.DefaultDependencies = "no";
    path = with pkgs; [
      btrfs-progs
      coreutils
      util-linux
    ];
    serviceConfig.Type = "oneshot";
    script = ''
      tachyonRootDev=/dev/disk/by-partlabel/disk-main-root
      mkdir -p /mnt-tachyon-mig
      mount -t btrfs -o subvolid=5 "$tachyonRootDev" /mnt-tachyon-mig
      if [ ! -e /mnt-tachyon-mig/rootfs ]; then
        echo "tachyon: flat factory root detected, creating subvolume layout..."
        # Снапшотим весь плоский top (стор включается COW-разделяемо за
        # O(1)) и ПЛЮЩИМ содержимое: поднимаем всё из S/nix/ в сам S, затем
        # переименовываем S в /persist/nix. Все три операции — rename внутри
        # одного сабволюма / переименование сабволюма: O(1), новых инодов
        # почти нет. Кросс-сабволюмные перемещения НЕЛЬЗЯ: btrfs отдаёт
        # EXDEV, mv тихо падает в рекурсивное копирование (в QEMU доказано:
        # mv nix-new/nix persist/nix → ENOSPC на метаданных, как и
        # cp --reflink: ~500k новых инодов заводской ФС не тянет).
        btrfs subvolume snapshot /mnt-tachyon-mig /mnt-tachyon-mig/nix-new
        rm /mnt-tachyon-mig/nix-new/nix-path-registration /mnt-tachyon-mig/nix-new/README.factory-image.txt
        shopt -s dotglob
        if [ -n "$(ls -A /mnt-tachyon-mig/nix-new/nix)" ]; then
          mv /mnt-tachyon-mig/nix-new/nix/* /mnt-tachyon-mig/nix-new/
        fi
        shopt -u dotglob
        rmdir /mnt-tachyon-mig/nix-new/nix
        btrfs subvolume create /mnt-tachyon-mig/rootfs
        btrfs subvolume create /mnt-tachyon-mig/homefs
        btrfs subvolume create /mnt-tachyon-mig/persist
        btrfs subvolume create /mnt-tachyon-mig/persist/impermanence
        btrfs subvolume create /mnt-tachyon-mig/snapshots
        mv /mnt-tachyon-mig/nix-new /mnt-tachyon-mig/persist/nix
        mv /mnt-tachyon-mig/nix-path-registration /mnt-tachyon-mig/rootfs/nix-path-registration
        mkdir -p /mnt-tachyon-mig/rootfs/boot /mnt-tachyon-mig/rootfs/home /mnt-tachyon-mig/rootfs/nix /mnt-tachyon-mig/rootfs/persist /mnt-tachyon-mig/rootfs/snapshots /mnt-tachyon-mig/rootfs/srv /mnt-tachyon-mig/rootfs/etc /mnt-tachyon-mig/rootfs/var/log /mnt-tachyon-mig/rootfs/var/lib/incus /mnt-tachyon-mig/rootfs/tmp /mnt-tachyon-mig/rootfs/root /mnt-tachyon-mig/rootfs/mnt /mnt-tachyon-mig/rootfs/media
        chmod 1777 /mnt-tachyon-mig/rootfs/tmp
        chmod 700 /mnt-tachyon-mig/rootfs/root
        btrfs subvolume snapshot -r /mnt-tachyon-mig/rootfs /mnt-tachyon-mig/snapshots/rootfs-blank
        rm -rf /mnt-tachyon-mig/nix /mnt-tachyon-mig/README.factory-image.txt
        echo "tachyon: subvolume layout ready"
      elif [ -e /mnt-tachyon-mig/snapshots/rootfs-blank ]; then
        echo "tachyon: rolling rootfs back to blank snapshot..."
        btrfs subvolume list -o /mnt-tachyon-mig/rootfs | cut -f9 -d' ' | while read -r subvolume; do
          btrfs subvolume delete "/mnt-tachyon-mig/$subvolume"
        done || true
        btrfs subvolume delete /mnt-tachyon-mig/rootfs
        btrfs subvolume snapshot /mnt-tachyon-mig/snapshots/rootfs-blank /mnt-tachyon-mig/rootfs
      else
        echo "tachyon: WARNING: no rootfs-blank snapshot, booting rootfs as-is"
      fi
      # Idempotent for all three cases above (flat, rolled-back,
      # already-converted): disks converted before the incus subvolume
      # existed must gain it, or the /var/lib/incus mount fails the boot.
      if [ ! -e /mnt-tachyon-mig/incus ]; then
        echo "tachyon: creating missing incus subvolume..."
        btrfs subvolume create /mnt-tachyon-mig/incus
      fi
      umount /mnt-tachyon-mig
    '';
  };
}
