# Bubblewrap-песочница для OpenCode через jail.nix: entry-скрипт, инструменты
# и комбинаторы монтирования. Общие части не зависят от варианта (oc / oc-nix),
# поэтому подняты из функции-варианта наверх.
{
  pkgs,
  lib,
  config,
  jail,
  agent-browser,
  agentBrowser,
  opencodePkg,
  skills,
  prompts,
  settings,
  notifyTuiPluginDir,
}:

let
  inherit (skills) globalSkillsDir;
  inherit (prompts)
    globalAgentsMd
    orchestratorAppendMd
    globalCommandsDir
    ;
  inherit (settings)
    jailFontsConfig
    jailGitConfig
    omoSlimConfig
    mkOpencodeConfig
    ;

  # CLI-конфиг (cli.json) для TUI-плагинов: env мержится поверх файла, поэтому
  # внимание встроенного плагина выключено жёстко, а массив plugins заменяет
  # пользовательский целиком. Встроенный opencode.notifications остаётся
  # включённым ради тоста "Session failed" в самом TUI.
  cliConfig = builtins.toJSON {
    attention = {
      notifications = false;
      sound = false;
    };
    plugins = [
      { package = notifyTuiPluginDir; }
    ];
  };

  # Обёртка-точка входа: гарантирует --standalone и сохраняет PATH хоста (devenv)
  opencodeStandaloneEntry = pkgs.writeShellScript "opencode-jailed-entry" ''
    mkdir -p "$HOME/.local/jail-shims" "$HOME/.config/opencode" "$HOME/.local/share/engram"
    cat > "$HOME/.local/jail-shims/xdg-open" <<'EOF'
    #!/bin/sh
    exec browserchannel "$@"
    EOF
    chmod +x "$HOME/.local/jail-shims/xdg-open"
    if [ -n "''${_HOST_DEVEL_PATH:-}" ]; then
      export PATH="$HOME/.local/jail-shims:$_HOST_DEVEL_PATH:$PATH"
      unset _HOST_DEVEL_PATH
    fi
    if [ -r /run/secrets/gh_token ]; then
      export GH_TOKEN="$(tr -d '\r\n' < /run/secrets/gh_token)"
    fi
    export FONTCONFIG_FILE="''${FONTCONFIG_FILE:-${jailFontsConfig}}"
    exec ${lib.getExe opencodePkg} --standalone "$@"
  '';

  jailInputrc = pkgs.writeText "jail-inputrc" (builtins.readFile ./assets/inputrc);

  jailBashrc = pkgs.writeText "jail-bashrc" ''
    # Не грузиться в неинтерактивных bash -c вызовах самого агента
    [[ $- != *i* ]] && return

    export HISTFILE="$HOME/.bash_history"
    export HISTSIZE=10000
    export HISTFILESIZE=20000
    export HISTCONTROL=ignoreboth:erasedups
    shopt -s histappend checkwinsize globstar

    if [ -r "${pkgs.bash-completion}/share/bash-completion/bash_completion" ]; then
      source "${pkgs.bash-completion}/share/bash-completion/bash_completion"
    fi

    alias ls='ls --color=auto'
    alias ll='ls -la'
    alias grep='grep --color=auto'

    # Показываем [oc] и [devenv], если зашли из проекта
    if [ -n "''${DEVENV_ROOT:-}" ]; then
      PS1='\[\e[36m\][oc:devenv]\[\e[0m\] \[\e[32m\]\w\[\e[0m\]\$ '
    else
      PS1='\[\e[36m\][oc]\[\e[0m\] \[\e[32m\]\w\[\e[0m\]\$ '
    fi
  '';

  # Базовые утилиты, доступные агенту даже за пределами devenv
  jailDeps = [
    agent-browser
  ]
  ++ builtins.attrValues {
    inherit (pkgs)
      _7zip-zstd-rar
      bash-completion
      bashInteractive
      bun
      engram
      fontconfig
      gh
      git
      nodejs_26
      openssh
      openssl
      pnpm
      python3
      rtk
      ruff
      tree-sitter
      ty
      uv
      wl-clipboard
      yq
      zstd
      # rtk deps + utils
      ast-grep
      coreutils
      curl
      diffutils
      dnsutils
      fd
      file
      findutils
      gawk
      gnugrep
      gnupatch
      gnused
      gnutar
      iproute2
      jq
      less
      procps
      ripgrep
      rsync
      sqlite
      strace
      tree
      unzip
      util-linux
      wget
      which
      xz
      zip
      ;
  }
  ++ builtins.attrValues {
    inherit (config.nix) package;
    inherit (pkgs)
      deadnix
      devenv
      nix-diff
      nix-tree
      nix-update
      nixfmt
      statix
      ;
  };
in
{
  # Варианты клетки: oc (без nix) и oc-nix (с доступом к демону nix).
  mkJailedOpencode =
    {
      name,
      enableNix,
    }:
    let
      opencodeConfig = mkOpencodeConfig enableNix;
    in
    jail name "${opencodeStandaloneEntry}" (
      with jail.combinators;
      [
        # Сбрасываем дефолтные basePermissions (чтобы убрать bind-nix-store-runtime-closure)
        reset
        base
        fake-passwd
        (ro-bind "/nix/store" "/nix/store")

        # Обязательно для корректной работы клавиатуры в TUI
        no-new-session
        # Сеть нужна для OpenCode Go API и доступа к 127.0.0.1 (devenv/gateway/CDP)
        network
        # Рабочая папка проекта (rw) + сохранение git-истории
        # mount-cwd
        # Для поддержки clipboard
        wayland
        # Изолированный постоянный $HOME в ~/.local/share/jail.nix/home/opencode
        # Хранит opencode.db (сессии и авторизацию), engram.db, кэши uv/pnpm/npm-плагинов
        (persist-home "opencode")
        time-zone
        open-urls-in-browser

        # Базовые инструменты клетки
        (add-pkg-deps jailDeps)
      ]
      # Передаём только безопасные переменные из devenv / direnv
      # (секреты .env не прокидываем по умолчанию)
      ++ map try-fwd-env [
        "DEVENV_ROOT"
        "UV_PYTHON_PREFERENCE"
        "FONTCONFIG_FILE"
        "OPENCODE_ENABLE_EXA"
        "SSL_CERT_FILE"
        "NIX_SSL_CERT_FILE"
        "COLORTERM"
        "UV_PYTHON"
        "NIXOS_OZONE_WL"
      ]
      # nix-ld support
      ++ [
        (try-ro-bind "/lib64" "/lib64")
        (try-ro-bind "/run/current-system/sw/share/nix-ld" "/run/current-system/sw/share/nix-ld")
      ]
      ++ map try-fwd-env [
        "NIX_LD"
        "NIX_LD_LIBRARY_PATH"
        "LD_LIBRARY_PATH"
      ]
      ++ [
        # Жёсткие настройки OpenCode v2 внутри клетки
        (set-env "LOCALE_ARCHIVE" "${pkgs.glibcLocalesUtf8}/lib/locale/locale-archive")
        (set-env "LANG" "en_US.UTF-8")
        (set-env "OPENCODE_DISABLE_AUTOUPDATE" "1")
        (set-env "OPENCODE_CONFIG" "${opencodeConfig}")
        (set-env "OPENCODE_CLI_CONFIG_CONTENT" cliConfig)
        (set-env "RTK_BIN" "${lib.getExe pkgs.rtk}")
        (set-env "SHELL" "${lib.getExe pkgs.bashInteractive}")
        (set-env "GIT_CONFIG_GLOBAL" "${jailGitConfig}")
        (set-env "PAGER" "cat")
        (set-env "GIT_PAGER" "cat")
        (set-env "GH_PAGER" "cat")
        (set-env "TMPDIR" "/tmp/opencode")
        (set-env "XDG_RUNTIME_DIR" "/run/user/1000")
        (ro-bind "${pkgs.coreutils}/bin/env" "/usr/bin/env")
        (ro-bind "${pkgs.bashInteractive}/bin/bash" "/bin/bash")

        # Browsers
        (set-env "AGENT_BROWSER_EXECUTABLE_PATH" "${lib.getExe agentBrowser}")
        (set-env "AGENT_BROWSER_ARGS" "--no-sandbox,--disable-dev-shm-usage")
        (add-runtime "RUNTIME_ARGS+=(--dev-bind /dev/shm /dev/shm)")

        # Сокет уведомлений живёт на хосте. Юнит поднимаем здесь же: логин и
        # запуск oc расходятся по времени, а bind несуществующего файла уронил
        # бы bwrap. В клетку попадает только сам сокет — без D-Bus и звука.
        (add-runtime ''
          ${pkgs.systemd}/bin/systemctl --user start opencode-notify.socket >/dev/null 2>&1 || true
          if [ -S "$XDG_RUNTIME_DIR/opencode-notify.sock" ]; then
            RUNTIME_ARGS+=(
              --ro-bind "$XDG_RUNTIME_DIR/opencode-notify.sock" "$XDG_RUNTIME_DIR/opencode-notify.sock"
            )
          fi
        '')

        # secrets
        (try-ro-bind config.sops.secrets.context7-apikey.path "/run/secrets/context7_api_key")
        (try-ro-bind config.sops.secrets.gh-token.path "/run/secrets/gh_token")
      ]
      ++ lib.optionals enableNix [
        (ro-bind "/etc/nix" "/etc/nix")
        (ro-bind "/nix/var/nix/db" "/nix/var/nix/db")
        (try-ro-bind "/nix/var/nix/profiles" "/nix/var/nix/profiles")
        (rw-bind "/nix/var/nix/daemon-socket" "/nix/var/nix/daemon-socket")
        (set-env "NIX_REMOTE" "daemon")
        (set-env "NIX_CONFIG" "experimental-features = nix-command flakes")
      ]
      # Монтируем декларативные конфиги/скиллы/плагины (read-only) внутрь persist-home,
      # оставляя сам $HOME/.config/opencode доступным на запись для cli.json
      # и сохраняем PATH из devenv через _HOST_DEVEL_PATH
      ++ [
        (add-runtime ''
          if [ "$PWD" != "$HOME" ] && [ "$PWD" != "/" ]; then
            RUNTIME_ARGS+=(
              --bind "$PWD" "$PWD"
              --chdir "$PWD"
            )
          fi
          RUNTIME_ARGS+=(
            --setenv _HOST_DEVEL_PATH "$PATH"
            --ro-bind "${globalAgentsMd}" "$HOME/.config/opencode/AGENTS.md"
            --ro-bind "${omoSlimConfig}" "$HOME/.config/opencode/oh-my-opencode-slim.json"
            --ro-bind "${orchestratorAppendMd}" "$HOME/.config/opencode/oh-my-opencode-slim/orchestrator_append.md"
            --ro-bind "${globalSkillsDir}" "$HOME/.config/opencode/skills"
            --ro-bind "${globalCommandsDir}" "$HOME/.config/opencode/commands"
            --ro-bind "${jailBashrc}" "$HOME/.bashrc"
            --ro-bind "${jailInputrc}" "$HOME/.inputrc"
          )
        '')
        # --bind PATH (rw) / --ro-bind PATH (ro) монтируют путь хоста в клетку
        # по тому же абсолютному пути; флаги вырезаются, чтобы не попасть в opencode.
        (add-runtime ''
          JAIL_ARGV=()
          while [ "$#" -gt 0 ]; do
            case "$1" in
              --bind | --ro-bind)
                if [ "$#" -lt 2 ] || [ ! -e "$2" ]; then
                  echo "oc: $1: path does not exist" >&2
                  exit 2
                fi
                P="$(realpath -e -- "$2")"
                if [ "$1" = "--bind" ]; then
                  RUNTIME_ARGS+=(--bind "$P" "$P")
                else
                  RUNTIME_ARGS+=(--ro-bind "$P" "$P")
                fi
                shift 2
                ;;
              *)
                JAIL_ARGV+=("$1")
                shift
                ;;
            esac
          done
          set -- "''${JAIL_ARGV[@]}"
        '')
      ]
    );
}
