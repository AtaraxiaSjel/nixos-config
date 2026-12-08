# Глобальные промпт-ассеты OpenCode: правила AGENTS.md, надстройка оркестратора
# и кастомные команды. Содержимое живёт в assets/ как обычные файлы,
# чтобы линтеры markdown работали по ним как по первоклассным файлам.
{ pkgs }:

let
  globalAgentsMd = pkgs.writeText "AGENTS.md" (builtins.readFile ./assets/AGENTS.md);

  orchestratorAppendMd = pkgs.writeText "orchestrator_append.md" (
    builtins.readFile ./assets/orchestrator_append.md
  );

  cmdGrillSpec = pkgs.writeText "grill-spec.md" (builtins.readFile ./assets/commands/grill-spec.md);

  cmdSlice = pkgs.writeText "slice.md" (builtins.readFile ./assets/commands/slice.md);

  globalCommandsDir = pkgs.linkFarm "opencode-global-commands" [
    {
      name = "grill-spec.md";
      path = cmdGrillSpec;
    }
    {
      name = "slice.md";
      path = cmdSlice;
    }
  ];
in
{
  inherit
    globalAgentsMd
    orchestratorAppendMd
    globalCommandsDir
    ;
}
