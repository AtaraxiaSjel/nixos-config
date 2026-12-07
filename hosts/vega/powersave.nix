{
  config,
  lib,
  ...
}:
let
  defaultUser = config.ataraxia.defaults.users.defaultUser;
in
{
  services.tuned = {
    ppdSettings.profiles = {
      power-saver = "laptop-battery-powersave";
      balanced = "balanced";
      performance = "throughput-performance";
    };
    settings.sleep_interval = 10;
  };
  services.scx-loader.config.scheds.scx_lavd.auto_mode = [
    "--autopower"
    "--pinned-slice-us"
    "500"
  ];

  boot.blacklistedKernelModules = [ "thunderbolt" ];
  boot.kernelParams = [
    "nowatchdog"
    "pcie_aspm.policy=powersupersave"
    "zfs.zfs_txg_timeout=30"
    # "mitigations=off"
  ];
  boot.extraModprobeConfig = ''
    options snd_hda_intel power_save=1 power_save_controller=Y
    options iwlwifi power_save=Y
    options btusb enable_autosuspend=Y
    # options snd_intel_dspcfg dsp_driver=1
  '';
  boot.kernel.sysctl = {
    "vm.dirty_writeback_centisecs" = 1500;
    "vm.dirty_expire_centisecs" = 3000;
    "vm.dirty_background_ratio" = lib.mkForce 5;
  };

  # Network / radios
  networking.networkmanager.wifi.powersave = true;
  hardware.bluetooth.powerOnBoot = false;

  # ZFS: autotrim=on
  services.zfs.trim.enable = lib.mkForce false;

  # --- Timers ---
  systemd.timers."systemd-timesyncd".timerConfig.OnCalendar = lib.mkForce "daily";

  # --- Battery care (Dell, kernel >= 6.12) ---
  systemd.services."dell-battery-care" = {
    description = "Dell battery charge thresholds";
    wantedBy = [ "multi-user.target" ];
    serviceConfig.Type = "oneshot";
    script = ''
      for bat in /sys/class/power_supply/BAT*; do
        [ -w "$bat/charge_control_end_threshold" ] || continue
        echo 80 > "$bat/charge_control_end_threshold" || true
      done
    '';
  };

  # --- Noctalia---
  home-manager.users.${defaultUser}.programs.noctalia.settings = {
    idle = {
      behavior_order = [
        "screen-off"
        "lock"
        "suspend"
      ];
      behavior = {
        "screen-off" = {
          action = "screen_off";
          enabled = true;
          timeout = 600;
        };
        lock = {
          action = "lock";
          enabled = true;
          timeout = 1800;
        };
        suspend = {
          action = "lock_and_suspend";
          enabled = true;
          timeout = 2700;
        };
      };
    };
    wallpaper.automation.enabled = lib.mkForce false;
  };
}
