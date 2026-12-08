{
  pkgs,
  ...
}:

let
  # Один файл на все события: различать их по звуку не нужно.
  soundFile = "${pkgs.sound-theme-freedesktop}/share/sounds/freedesktop/stereo/message-new-instant.oga";

  bridge = pkgs.writeShellApplication {
    name = "opencode-notify-bridge";
    runtimeInputs = with pkgs; [
      coreutils
      jq
      libnotify
      pipewire
    ];
    text = builtins.readFile ./assets/notify-bridge.sh;
  };
in
{
  systemd.user.sockets.opencode-notify = {
    Socket = {
      ListenStream = "%t/opencode-notify.sock";
      SocketMode = "0600";
      Accept = true;
      RemoveOnStop = true;
    };
    Install.WantedBy = [ "sockets.target" ];
  };

  # Accept=yes: systemd сам поднимает инстанс на каждое соединение. Само
  # соединение приходит как socket-fd, поэтому StandardInput=socket обязателен:
  # без него обработчик читает /dev/null и молча выходит.
  systemd.user.services."opencode-notify@" = {
    Unit = {
      Description = "OpenCode notification bridge";
      CollectMode = "inactive-or-failed";
    };
    Service = {
      ExecStart = "${bridge}/bin/opencode-notify-bridge ${soundFile}";
      StandardInput = "socket";
      NoNewPrivileges = true;
    };
  };
}
