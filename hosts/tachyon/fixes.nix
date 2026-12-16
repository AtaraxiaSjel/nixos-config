{
  config,
  pkgs,
  ...
}:
{
  # --- Factory image: repair /nix top-level ownership (S0 finding) --------
  # mkImage populates the btrfs image as the build user, so /nix ships
  # owned by UID 1000. systemd-tmpfiles then refuses EVERY rule under /nix
  # ("unsafe path transition" guard) -> /nix/var/nix/daemon-socket is never
  # created -> nix-daemon.socket stays dead (ConditionPathIsReadWrite
  # unmet), and the gcroots current-system/booted-system links are missing.
  # A nixos-install never hits this (root-owned /nix from the start).
  # Idempotent one-shot before tmpfiles-setup: no-op on healthy systems,
  # self-heals factory images on first (and every) boot. Non-recursive on
  # purpose: everything below /nix is already root-owned.
  systemd.services.nix-store-ownership = {
    description = "Repair /nix top-level ownership from factory images";
    wantedBy = [ "sysinit.target" ];
    before = [ "systemd-tmpfiles-setup.service" ];
    # DefaultDependencies MUST stay off: the implicit After=basic.target
    # closes an ordering cycle (tmpfiles-setup -> this unit -> basic ->
    # sockets -> nix-daemon.socket -> tmpfiles-setup) and systemd deletes
    # tmpfiles-setup's start job to break it — silently skipping ALL
    # tmpfiles rules (/var/empty, /var/run, daemon-socket). Seen live in
    # the S1 slot: sshd+nscd dead on the affected boots. after=local-fs
    # instead: guarantees /nix is mounted, cannot cycle (local-fs has no
    # path back into sysinit).
    unitConfig.DefaultDependencies = false;
    after = [ "local-fs.target" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${pkgs.coreutils}/bin/chown 0:0 /nix";
    };
  };

  # --- Switch-safety: re-run userborn in activation (S1 finding) -----------
  # userborn owns ALL users (sysusers is disabled) and runs as a boot-only
  # service. Switching generations remounts /etc (overlay, fresh empty
  # upper): the new tree has no passwd/group/shadow until userborn re-runs,
  # and switch restarts only CHANGED units — so without this, every switch
  # kills SSH (sshd user gone) until the next reboot. Seen live in S1.
  # (Referencing the toplevel in restartTriggers would recurse; activation
  # is the correct hook — it runs on every switch, after the etc remount.)
  # The re-run is idempotent (userborn already runs at every boot, right
  # after this activation). Persist bind-mounts (machine-id) need no help:
  # the etc snippet re-binds /etc submounts into the new tree itself.
  system.activationScripts.userborn-resync = {
    deps = [ "etc" ];
    text = config.systemd.services.userborn.serviceConfig.ExecStart;
  };

  # NOTE: subuid/subgid real files (newuidmap needs O_NOFOLLOW-safe regular
  # files) are written by incus.nix's subuid-materialize activation, not via
  # environment.etc (that would only produce store symlinks).
}
