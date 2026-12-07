{
  config,
  lib,
  pkgs,
  inputs,
  secretsDir,
  customLib,
  ...
}:
let
  wrapExtraPkgs = customLib.wrappers.withExtraPath pkgs;
  llm-agents = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system};
  toRelativeHome = path: lib.removePrefix "/" (lib.removePrefix config.home.homeDirectory path);

  python3withPackages = (
    pkgs.python3.withPackages (
      ps: with ps; [
        numpy
        pillow
        virtualenv
      ]
    )
  );
  extraPkgs = builtins.attrValues {
    inherit (pkgs)
      ast-grep
      ffmpeg
      nodejs
      pandoc
      rtk
      uv
      ;
    inherit python3withPackages;
  };
  getWrapped = pkg: wrapExtraPkgs pkg extraPkgs;

  gatewayPort = config.services.mcp-gateway.settings.server.port or 39400;
  piConfigDir = "${config.xdg.configHome}/pi/agent";
in
{
  imports = [
    inputs.ataraxiasjel-nur.homeManagerModules.mcp-gateway
    ./opencode.nix
  ];

  home.packages =
    with llm-agents;
    [
      (getWrapped opencode2)
      (getWrapped opencode2-desktop)
      (getWrapped pi)
      (getWrapped command-code)
      (getWrapped zcode)
      (openchamber.override { opencode2 = (getWrapped opencode2); })
    ]
    ++ [ pkgs.rustingstrata ];
  home.sessionVariables = {
    PI_CODING_AGENT_DIR = piConfigDir;
  };

  sops.secrets.nordrouter-apikey.sopsFile = secretsDir + /ai.yaml;
  sops.secrets.commandcode-apikey.sopsFile = secretsDir + /ai.yaml;
  sops.secrets.mcp-gateway.sopsFile = secretsDir + /ai.yaml;

  virtualisation.quadlet.containers.cc-proxy = {
    autoStart = true;
    serviceConfig = {
      RestartSec = "10";
      Restart = "always";
    };
    containerConfig = {
      image = "ghcr.io/maxeaglet/commandcode-proxy:release";
      environments.PORT = "3050";
      autoUpdate = "registry";
      publishPorts = [ "127.0.0.1:3050:3050/tcp" ];
    };
  };

  programs.opencode = {
    enable = true;
    enableMcpIntegration = true;
    package = getWrapped llm-agents.opencode2;
    settings = {
      # "$schema" = "https://opencode.ai/config.json";
      model = "opencode-go/deepseek-v4.1-flash";
      agents = {
        title = {
          model = "opencode/deepseek-v4.1-flash-free";
        };
      };
      plugins = [
        "opencode-models-discovery@latest"
      ];
      compaction = {
        auto = true;
        buffer = 8192;
      };
      # Если секция mcp у вас тоже в settings — в V2 серверы лежат под mcp.servers:
      # mcp = {
      #   servers = {
      #     gateway = {
      #       type = "remote";
      #       url = "http://127.0.0.1:39400/mcp";
      #     };
      #   };
      # };
      providers = {
        rustingstrata = {
          name = "RustingStrata (local)";
          package = "@opencode/ai/providers/openai-compatible";
          settings = {
            apiKey = "local";
            baseURL = "http://127.0.0.1:9932/v1";
          };
          models = {
            qwen4-35b = {
              name = "Qwen4 35B-A3B (IQ4_XS, 256K)";
              settings = {
                reasoningEffort = "high";
              };
              compatibility = {
                reasoningField = "reasoning_content";
                requireReasoning = true;
              };
              limit = {
                context = 262144;
                output = 131072;
              };
              capabilities = {
                input = [ "text" ];
                output = [ "text" ];
                temperature = true;
                tools = true;
                reasoning = {
                  supported = true;
                  effort = [
                    "none"
                    "low"
                    "high"
                    "xhigh"
                  ];
                };
              };
              variants = [
                {
                  id = "none";
                  settings = {
                    reasoningEffort = "none";
                  };
                }
                {
                  id = "low";
                  settings = {
                    reasoningEffort = "low";
                  };
                }
                {
                  id = "high";
                  settings = {
                    reasoningEffort = "high";
                  };
                }
                {
                  id = "xhigh";
                  settings = {
                    reasoningEffort = "xhigh";
                  };
                }
              ];
            };
          };
        };
        llama-cpp = {
          name = "llama.cpp (local)";
          package = "@opencode/ai/providers/openai-compatible";
          settings = {
            baseURL = "http://localhost:9931/v1";
            apiKey = "local";
            modelsDiscovery = {
              enabled = true;
              smartModelName = true;
              modelInfoFormat = "models.dev";
            };
          };
        };
        commandcode = {
          name = "CommandCode";
          package = "aisdk:@ai-sdk/openai-compatible";
          settings = {
            apiKey = "{env:COMMANDCODE_API_KEY}";
            baseURL = "http://localhost:3050/v1";
          };
          models = {
            "deepseek/deepseek-v4.1-flash" = {
              name = "DeepSeek V4.1 Flash";
              settings = {
                reasoningEffort = "high";
              };
              limit = {
                context = 262144;
                output = 65536;
              };
              cost = {
                input = 0.15;
                output = 0.6;
                cache = {
                  read = 0.003;
                };
              };
              capabilities = {
                reasoning = {
                  supported = true;
                  effort = [
                    "none"
                    "low"
                    "high"
                    "max"
                  ];
                };
              };
              variants = [
                {
                  id = "none";
                  settings = {
                    reasoningEffort = "none";
                  };
                }
                {
                  id = "low";
                  settings = {
                    reasoningEffort = "low";
                  };
                }
                {
                  id = "high";
                  settings = {
                    reasoningEffort = "high";
                  };
                }
                {
                  id = "max";
                  settings = {
                    reasoningEffort = "max";
                  };
                }
              ];
            };
            "meta/muse-spark-1.3-contributor" = {
              name = "Muse Spark 1.3 Contributor";
              settings = {
                reasoningEffort = "high";
              };
              limit = {
                context = 262144;
                output = 65536;
              };
              cost = {
                input = 0.1;
                output = 0.2;
                cache = {
                  read = 0.002;
                };
              };
              capabilities = {
                reasoning = {
                  supported = true;
                  effort = [
                    "none"
                    "low"
                    "medium"
                    "high"
                    "xhigh"
                  ];
                };
              };
              variants = [
                {
                  id = "none";
                  settings = {
                    reasoningEffort = "none";
                  };
                }
                {
                  id = "low";
                  settings = {
                    reasoningEffort = "low";
                  };
                }
                {
                  id = "medium";
                  settings = {
                    reasoningEffort = "medium";
                  };
                }
                {
                  id = "high";
                  settings = {
                    reasoningEffort = "high";
                  };
                }
                {
                  id = "xhigh";
                  settings = {
                    reasoningEffort = "xhigh";
                  };
                }
              ];
            };
            "z-ai/glm-5.3-flash" = {
              name = "GLM-5.3 Flash";
              settings = {
                reasoningEffort = "high";
              };
              limit = {
                context = 262144;
                output = 65536;
              };
              cost = {
                input = 0.15;
                output = 0.5;
                cache = {
                  read = 0.03;
                };
              };
              capabilities = {
                reasoning = {
                  supported = true;
                  effort = [
                    "none"
                    "low"
                    "high"
                    "max"
                  ];
                };
              };
              variants = [
                {
                  id = "none";
                  settings = {
                    reasoningEffort = "none";
                  };
                }
                {
                  id = "low";
                  settings = {
                    reasoningEffort = "low";
                  };
                }
                {
                  id = "high";
                  settings = {
                    reasoningEffort = "high";
                  };
                }
                {
                  id = "max";
                  settings = {
                    reasoningEffort = "max";
                  };
                }
              ];
            };
          };
        };
      };
    };
    # agents = {};
    # context = "";
    # commands = {};
    # skills = {};
    # tools = {};
  };

  services.mcp-gateway = {
    enable = true;
    environmentFile = config.sops.secrets.mcp-gateway.path;
    stateDir = "${config.xdg.stateHome}/mcp-gateway";
    settings = {
      server = {
        host = "127.0.0.1";
        port = 39400;
      };
      meta_mcp = {
        enabled = true;
        cache_tools = true;
      };
      backends = {
        cargo-doc = {
          command = lib.getExe pkgs.cargo-doc-mcp;
          description = "Access cargo doc";
        };
        context7 = {
          http_url = "https://mcp.context7.com/mcp";
          description = "Documentation lookup";
          streamable_http = true;
          headers.CONTEXT7_API_KEY = "\${CONTEXT7_API_KEY}";
        };
        fetch = {
          command = lib.getExe pkgs.mcp-server-fetch;
          description = "Fetch URLs as markdown";
        };
        git = {
          command = lib.getExe pkgs.mcp-server-git;
          description = "Git operations";
        };
        github = {
          command = "${lib.getExe pkgs.github-mcp-server} stdio";
          description = "GitHub MCP Server";
          env.GITHUB_PERSONAL_ACCESS_TOKEN = "env:GITHUB_MCP_PAT";
        };
        nixos = {
          command = lib.getExe pkgs.mcp-nixos;
          description = "NixOS options and packages";
        };
        searxng = {
          command = lib.getExe pkgs.mcp-server-searxng;
          description = "SearXNG search";
          env.SEARXNG_INSTANCES = "https://search.ataraxiadev.com";
        };
        skim = {
          http_url = "https://skim.perch-app.workers.dev/mcp";
          description = "URL to markdown";
          streamable_http = true;
        };
        timezone = {
          command = lib.getExe pkgs.mcp-server-time;
          description = "Timezone conversion";
        };
      };
    };
  };

  programs.mcp = {
    enable = true;
    servers = {
      gateway = {
        url = "http://127.0.0.1:${toString gatewayPort}/mcp";
      };
    };
  };

  persist.state.directories = [
    ".commandcode"
    ".zcode"

    ".cache/rusting_strata"
    ".config/ai.opencode.desktop"
    ".config/opencode"
    ".local/share/opencode"
  ]
  ++ (map (x: toRelativeHome x) [
    piConfigDir
    config.services.mcp-gateway.stateDir
  ]);

  # https://github.com/nix-community/home-manager/issues/9397
  # xdg.configFile."opencode/opencode.json".enable = false;
  # home.activation.opencodeMutableConfig = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
  #   configFile=${lib.escapeShellArg opencodeConfigPath}
  #   staticJson="$(mktemp)"
  #   existingJson="$(mktemp)"
  #   mergedJson="$(mktemp)"

  #   existingConfig=/dev/null
  #   if [ -f "$configFile" ] && [ ! -L "$configFile" ]; then
  #     existingConfig="$configFile"
  #   fi

  #   cp ${lib.escapeShellArg config.xdg.configFile."opencode/opencode.json".source} "$staticJson"

  #   # /dev/null → null in jq; default to {} so merge still works
  #   if [ ! -s "$existingJson" ]; then
  #     echo '{}' > "$existingJson"
  #   fi

  #   ${lib.getExe pkgs.jq} -s '.[0] * .[1]' "$existingJson" "$staticJson" > "$mergedJson"
  #   install -Dm644 "$mergedJson" "$configFile"
  #   rm -f "$existingJson" "$staticJson" "$mergedJson"
  # '';
}
