{
  config,
  lib,
  pkgs,
  inputs,
  secretsDir,
  ...
}:

let
  jail = inputs.jail-nix.lib.init pkgs;
  llm-agents = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system};
  opencodePkg = llm-agents.opencode2;
  agent-browser = llm-agents.agent-browser;

  # agentBrowser = pkgs.ungoogled-chromium;
  agentBrowser = lib.findFirst (
    p: lib.hasPrefix "chromium" (p.pname or p.name or "")
  ) pkgs.chromium llm-agents.agent-browser.buildInputs;

  ai-browser = pkgs.writeShellScriptBin "ai-browser" ''
    data="''${XDG_DATA_HOME:-$HOME/.local/share}/ai-browser"
    mkdir -p "$data/profile" "$data/cache"
    exec ${lib.getExe agentBrowser} \
      --user-data-dir="$data/profile" \
      --disk-cache-dir="$data/cache" \
      --password-store=basic \
      --no-first-run \
      --no-default-browser-check \
      --remote-debugging-address=127.0.0.1 \
      --remote-debugging-port=9333 \
      "$@"
  '';

  mkJailedOpencode =
    {
      name ? "oc",
      enableNix ? false,
    }:
    let
      # ---------------------------------------------------------------------------
      # 1. Декларативная сборка внешних скиллов из GitHub (100% reproducible)
      # При первом rebuild Nix скажет точный hash вместо lib.fakeHash
      # ---------------------------------------------------------------------------
      deepseekStackSrc = pkgs.fetchFromGitHub {
        owner = "aicodeking";
        repo = "deepseek-stack";
        rev = "d4f1ebe72e8314c3a0c6135bb82f623c650f7218";
        hash = "sha256-3ORa9zIBZs8Jmqyxg4AqlzM4cCWzZwZHdrn636fs5X8=";
      };

      mattpocockSkillsSrc = pkgs.fetchFromGitHub {
        owner = "mattpocock";
        repo = "skills";
        rev = "c31e1691f9d22911b0819d8bf8e4624fdf190a9f";
        hash = "sha256-nfoE6Ln3GUQe/+L4xl2GcPo+1ARXD05MtlVMKDvfRm8=";
      };

      # Собираем папку глобальных скиллов в /nix/store
      globalSkillsDir = pkgs.runCommand "opencode-global-skills" { } ''
        mkdir -p $out
        if [ -d "${deepseekStackSrc}/skills" ]; then
          cp -r --no-preserve=mode "${deepseekStackSrc}/skills/"* "$out/"
        fi
        if [ -d "${agent-browser}/share/agent-browser/skills" ]; then
          cp -r --no-preserve=mode "${agent-browser}/share/agent-browser/skills/"* "$out/"
        fi
        for s in grilling grill-me handoff; do
          if [ -d "${mattpocockSkillsSrc}/skills/productivity/$s" ]; then
            cp -r --no-preserve=mode "${mattpocockSkillsSrc}/skills/productivity/$s" "$out/$s"
          fi
        done
        for s in code-review improve-codebase-architecture; do
          if [ -d "${mattpocockSkillsSrc}/skills/engineering/$s" ]; then
            cp -r --no-preserve=mode "${mattpocockSkillsSrc}/skills/engineering/$s" "$out/$s"
          fi
        done
      '';

      # ---------------------------------------------------------------------------
      # 3. Локальный v2-плагин RTK (в OpenCode v2 плагины обязаны быть папкой с index.ts)
      # Включает перехват bash-вызовов через `rtk rewrite`
      # ---------------------------------------------------------------------------
      # Генерируем плагин прямо из pkgs.rtk во время сборки (всегда актуален под версию rtk из nixpkgs)
      rtkPluginDir =
        pkgs.runCommand "opencode-rtk-plugin"
          {
            nativeBuildInputs = [
              pkgs.rtk
              opencodePkg
            ];
          }
          ''
            export HOME=$(mktemp -d)
            mkdir -p "$HOME/.config/opencode/plugins" "$out"
            rtk init -g --opencode </dev/null
            if [ -f "$HOME/.config/opencode/plugins/rtk.ts" ]; then
              cp "$HOME/.config/opencode/plugins/rtk.ts" "$out/index.ts"
            elif [ -f "$HOME/.config/opencode/plugins/rtk/index.ts" ]; then
              cp "$HOME/.config/opencode/plugins/rtk/index.ts" "$out/index.ts"
            else
              echo "ERROR: rtk init did not generate plugin" >&2
              exit 1
            fi
          '';

      notifyPluginDir = pkgs.writeTextDir "index.ts" ''
        import { appendFileSync } from "node:fs";
        function ring(title: string, body: string) {
          try {
            // \x07 — standart BEL (sound/urgent window); OSC 9 — notification (WezTerm/Foot/Ghostty/iTerm2)
            // For kitty - use OSC 99 (\x1b]99;i=1:d=0;...\x1b\\)
            appendFileSync("/dev/tty", `\x07\x1b]9;''${title}: ''${body}\x07`);
          } catch {
            process.stderr.write("\x07");
          }
        }
        export default {
          id: "tui-notify",
          async setup(ctx: any) {
            await ctx?.event?.subscribe?.((evt: any) => {
              const type = evt?.type ?? "";
              if (type === "session.execution.succeeded") {
                ring("OpenCode", "Task completed");
              } else if (type === "session.execution.failed" || type === "session.error") {
                ring("OpenCode", "Runtime error");
              } else if (
                type === "permission.asked" ||
                type === "permission.v2.asked" ||
                type === "question.asked" ||
                type === "question.v2.asked"
              ) {
                ring("OpenCode", "Need your attention");
              }
            });
          },
        };
      '';

      # ---------------------------------------------------------------------------
      # 4. Глобальный AGENTS.md (короткий, с правилами экономии и ссылками на скиллы)
      # ---------------------------------------------------------------------------
      globalAgentsMd = pkgs.writeText "AGENTS.md" ''
        # Global Engineering Rules

        ## Communication
        - Reply in the same language the user uses (Russian if addressed in Russian).
        - Be concise and factual; skip filler, preambles, and restating the obvious.

        ## Workflow & Memory
        - Ambiguous or multi-file design task: run `grilling` or `ds-plan-loop` before editing; during `grilling`, NEVER write code or edit files without explicit user approval.
        - After code changes, run real checks (typecheck, linter, relevant tests) via `ds-verify-loop`. Never claim success without running them.
        - Same failure twice in a row: stop retrying, use `ds-unstick` to test your hidden assumption and switch approach.
        - Save non-obvious project decisions and recurring gotchas to Engram (`mem_save`), never secrets (wrap sensitive values in `<private>...</private>`).

        ## Code Comments (High Signal Only)
        - Write comments for an engineer reading the code in 6 months, never as spec or audit commentary.
        - NEVER reference specs, tasks, plans, requirements, tickets, or review rounds in comments (no `Per SPEC §3.2`, `TASK-14`, `FR-2`, `Added per review`, or spec-lawyer phrasing). Specs belong in docs and commits, not source code.
        - NEVER write "what" comments or docstrings that merely restate the signature or obvious logic (`# Increment counter`, `# Return item`).
        - DO write brief "why" comments ONLY at non-obvious places: subtle invariants, concurrency/locking assumptions, ordering constraints, magic numbers, or external dependency workarounds.
        - Follow the project's comment language if specified (default: English).

        ## Testing Discipline (No Test Theatre)
        - NEVER add or expand automated tests for purely visual, layout, styling, copy, or UI positioning changes. Verify those with build, typecheck, and visual/browser inspection instead.
        - NEVER test framework internals, trivial getters/field assignments, constants, or mock behavior (do not assert that a mock returned what the test itself stubbed).
        - DO write focused tests for real behavior: non-trivial business logic, parsers/generators, state transitions, API contracts, boundary/error cases, and bug regressions.
        - Prefer concise parametrized tests over copy-pasted boilerplate.

        ## NixOS & Environment Dependencies
        - This is NixOS inside an isolated sandbox. NEVER run `sudo`, `apt`, `brew`, or global `pip install` / `npm install -g`.
        - Add project dependencies only through the project's own manifest/lockfile workflow.
        - If a system binary, compiler toolchain, shared `.so` library, or ad-hoc `nix shell` dependency is missing or had to be worked around: NEVER install/download opaque binaries silently. Always finish with a dedicated `## Missing Environment Dependencies` section listing the exact missing binary/library, error output, and suggested `pkgs.*` package for the project shell / NixOS config.

        ## Integrity (Never Do)
        - Never silence errors with empty catch/except blocks, weaken assertions, or delete failing tests to make checks pass.
        - Never bypass typecheckers or linters (`# type: ignore`, `# ty: ignore`, `@ts-ignore`, `any`) without explicit user permission.
        - Never silently alter requirements or contracts to fit broken code; if a requirement is contradictory or impossible, stop and report it.
      '';

      jailInputrc = pkgs.writeText "jail-inputrc" ''
        set completion-ignore-case on
        set show-all-if-ambiguous on
        set colored-stats on
        set visible-stats on
        # Ctrl+Left / Ctrl+Right
        "\e[1;5C": forward-word
        "\e[1;5D": backward-word
        "\e[A": history-search-backward
        "\e[B": history-search-forward
      '';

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

      # ---------------------------------------------------------------------------
      # 5. Декларативный конфиг oh-my-opencode-slim (v3.x под OpenCode v2)
      # ---------------------------------------------------------------------------
      omoSlimConfig = (pkgs.formats.json { }).generate "oh-my-opencode-slim.json" {
        preset = "opencode-go-balanced";
        presets = {
          opencode-go-balanced = {
            orchestrator = {
              model = "opencode-go/deepseek-v4.1-flash";
              variant = "max";
            };
            explorer = {
              model = "opencode-go/deepseek-v4.1-flash";
              variant = "high";
            };
            fixer = {
              model = "opencode-go/deepseek-v4.1-flash";
              variant = "max";
            };
            designer = {
              model = "opencode-go/deepseek-v4.1-flash";
              variant = "max";
            };
            # Тяжёлая модель строго для архитектуры, ревью и выхода из тупиков
            oracle = {
              model = "opencode-go/glm-5.3";
              variant = "max";
            };
          };
        };
      };

      # ---------------------------------------------------------------------------
      # 6. Декларативный opencode.json (нативный формат OpenCode v2!)
      # ---------------------------------------------------------------------------
      opencodeConfig = (pkgs.formats.json { }).generate "opencode.json" {
        "$schema" = "https://opencode.ai/config.json";
        model = "opencode-go/deepseek-v4.1-flash";
        shell = "${lib.getExe pkgs.bashInteractive}";
        plugins = [
          "oh-my-opencode-slim@latest"
          notifyPluginDir
          rtkPluginDir
        ];
        # Глобальные разрешения OpenCode v2 (минимизируем шум и риски)
        permissions = [
          {
            action = "external_directory";
            resource = "*";
            effect = "ask";
          }
          {
            action = "external_directory";
            resource = "~/.local/share/opencode/*";
            effect = "allow";
          }
          {
            action = "external_directory";
            resource = "/tmp/*";
            effect = "allow";
          }
          {
            action = "shell";
            resource = "git push*";
            effect = "deny";
          }
          {
            action = "shell";
            resource = "sudo *";
            effect = "deny";
          }
          {
            action = "shell";
            resource = "run0 *";
            effect = "deny";
          }
        ]
        ++ lib.optionals enableNix [
          {
            action = "shell";
            resource = "*nixos-rebuild*";
            effect = "deny";
          }
          {
            action = "shell";
            resource = "*nh os *";
            effect = "deny";
          }
          {
            action = "shell";
            resource = "*/run/current-system/bin*";
            effect = "deny";
          }
        ];
        # Только нужные MCP (Code Mode в OpenCode v2 включён по умолчанию)
        mcp = {
          servers = {
            context7 = {
              type = "remote";
              url = "https://mcp.context7.com/mcp";
              headers = {
                CONTEXT7_API_KEY = "{file:/run/secrets/context7_api_key}";
              };
            };
            engram = {
              type = "local";
              command = [
                "${lib.getExe pkgs.engram}"
                "mcp"
              ];
            };
          };
        };

        agents = {
          # Отдельный специализированный субагент для проверки UI/Electron через Playwright
          # qa-ui = {
          #   description = "UI & Electron E2E verifier using Playwright MCP and vision";
          #   mode = "subagent";
          #   model = "opencode-go/deepseek-v4.1-flash";
          #   permissions = [
          #     {
          #       action = "edit";
          #       resource = "*";
          #       effect = "deny";
          #     }
          #   ];
          # };
        };
      };

      # ---------------------------------------------------------------------------
      # 7. Обёртка-точка входа: гарантирует --standalone и сохраняет PATH хоста (devenv)
      # ---------------------------------------------------------------------------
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
        exec ${lib.getExe opencodePkg} --standalone "$@"
      '';

      # Базовые утилиты, доступные агенту даже за пределами devenv
      jailDeps = [
        agent-browser
      ]
      ++ builtins.attrValues {
        inherit (pkgs)
          ast-grep
          bash-completion
          bashInteractive
          bun
          coreutils
          engram
          fd
          git
          jq
          nodejs_22
          ripgrep
          rtk
          sqlite
          uv
          ;
      }
      ++ builtins.attrValues {
        inherit (pkgs) deadnix nixfmt statix;
        inherit (config.nix) package;
      };
    in
    # ---------------------------------------------------------------------------
    # 8. Собираем саму bubblewrap-песочницу через jail.nix
    # ---------------------------------------------------------------------------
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
        # Изолированный постоянный $HOME в ~/.local/share/jail.nix/home/opencode
        # Хранит opencode.db (сессии и авторизацию), engram.db, кэши uv/pnpm/npm-плагинов
        (persist-home "opencode")
        time-zone
        open-urls-in-browser

        # Базовые инструменты клетки
        (add-pkg-deps jailDeps)

        # Передаём только безопасные переменные из devenv / direnv (секреты .env не прокидываем по умолчанию)
        (try-fwd-env "DEVENV_ROOT")
        (try-fwd-env "UV_PYTHON_PREFERENCE")
        (try-fwd-env "FONTCONFIG_FILE")
        (try-fwd-env "OPENCODE_ENABLE_EXA")
        (try-fwd-env "SSL_CERT_FILE")
        (try-fwd-env "NIX_SSL_CERT_FILE")
        (try-fwd-env "COLORTERM")
        (try-fwd-env "UV_PYTHON")
        (try-fwd-env "NIXOS_OZONE_WL")

        # nix-ld support
        (try-ro-bind "/lib64" "/lib64")
        (try-ro-bind "/run/current-system/sw/share/nix-ld" "/run/current-system/sw/share/nix-ld")
        (try-fwd-env "NIX_LD")
        (try-fwd-env "NIX_LD_LIBRARY_PATH")
        (try-fwd-env "LD_LIBRARY_PATH")

        # Жёсткие настройки OpenCode v2 внутри клетки
        (set-env "LOCALE_ARCHIVE" "${pkgs.glibcLocalesUtf8}/lib/locale/locale-archive")
        (set-env "LANG" "en_US.UTF-8")
        (set-env "OPENCODE_DISABLE_AUTOUPDATE" "1")
        (set-env "OPENCODE_CONFIG" "${opencodeConfig}")
        (set-env "RTK_BIN" "${lib.getExe pkgs.rtk}")
        (set-env "SHELL" "${lib.getExe pkgs.bashInteractive}")

        # Browsers
        # (set-env "AGENT_BROWSER_EXECUTABLE_PATH" "${lib.getExe agentBrowser}")
        (set-env "AGENT_BROWSER_ARGS" "--no-sandbox,--disable-dev-shm-usage")
        (add-runtime ''
          RUNTIME_ARGS+=(--dev-bind /dev/shm /dev/shm)
        '')

        # secrets
        (try-ro-bind config.sops.secrets.context7-apikey.path "/run/secrets/context7_api_key")
      ]
      ++ lib.optionals enableNix [
        (ro-bind "/etc/nix" "/etc/nix")
        (ro-bind "/nix/var/nix/db" "/nix/var/nix/db")
        (try-ro-bind "/nix/var/nix/profiles" "/nix/var/nix/profiles")
        (rw-bind "/nix/var/nix/daemon-socket" "/nix/var/nix/daemon-socket")
        (set-env "NIX_REMOTE" "daemon")
      ]
      ++ [
        # Монтируем декларативные конфиги/скиллы/плагины (read-only) внутрь persist-home,
        # оставляя сам $HOME/.config/opencode доступным на запись для cli.json
        # и сохраняем PATH из devenv через _HOST_DEVEL_PATH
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
            --ro-bind "${globalSkillsDir}" "$HOME/.config/opencode/skills"
            --ro-bind "${jailBashrc}" "$HOME/.bashrc"
            --ro-bind "${jailInputrc}" "$HOME/.inputrc"
          )
        '')
      ]
    );
in
{
  sops.secrets.context7-apikey.sopsFile = secretsDir + /ai.yaml;
  home.packages = [
    agent-browser
    ai-browser
    (mkJailedOpencode {
      name = "oc";
      enableNix = false;
    })
    (mkJailedOpencode {
      name = "oc-nix";
      enableNix = true;
    })
  ];
  persist.state.directories = [ ".local/share/jail.nix" ];
}
