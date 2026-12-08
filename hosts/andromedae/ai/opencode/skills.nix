# Декларативная сборка глобальных скиллов OpenCode: pinned-ревизии с GitHub
# плюс скиллы agent-browser и deepseek-stack, склеенные в один каталог в /nix/store.
# При обновлении rev Nix подскажет точный hash вместо lib.fakeHash.
{
  pkgs,
  agent-browser,
}:

let
  anthropicsSkillsSrc = pkgs.fetchFromGitHub {
    owner = "anthropics";
    repo = "skills";
    rev = "c82f95bc9d46711013adb11f692bcd915f559ce0";
    hash = "sha256-nRGOpLtU+chTbXIm5j9nKTLWFhGz4I16NF3f0GAZibU=";
  };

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

  vercelLabsSkillsSrc = pkgs.fetchFromGitHub {
    owner = "vercel-labs";
    repo = "agent-skills";
    rev = "5a37a6329fbad3666c3207392a6a7c0110e92efb";
    hash = "sha256-gGacyJJnu1wf2y1CKGVjIyVbTOBnkly2ouYQSbgPb0E=";
  };

  globalSkillsDir = pkgs.runCommand "opencode-global-skills" { } ''
    mkdir -p $out
    copy_skill() {
      if [ ! -d "$1" ]; then
        echo "missing skill source: $1" >&2
        exit 1
      fi
      cp -r --no-preserve=mode "$1" "$out/$2"
    }
    if [ -d "${agent-browser}/share/agent-browser/skills" ]; then
      cp -r --no-preserve=mode "${agent-browser}/share/agent-browser/skills/"* "$out/"
    fi
    if [ ! -d "${deepseekStackSrc}/skills" ]; then
      echo "missing skill source: ${deepseekStackSrc}/skills" >&2
      exit 1
    fi
    cp -r --no-preserve=mode "${deepseekStackSrc}/skills/"* "$out/"
    copy_skill "${anthropicsSkillsSrc}/skills/frontend-design" frontend-design
    copy_skill "${mattpocockSkillsSrc}/skills/productivity/grilling" grilling
    copy_skill "${mattpocockSkillsSrc}/skills/productivity/grill-me" grill-me
    copy_skill "${mattpocockSkillsSrc}/skills/productivity/handoff" handoff
    copy_skill "${mattpocockSkillsSrc}/skills/engineering/code-review" code-review
    copy_skill "${mattpocockSkillsSrc}/skills/engineering/improve-codebase-architecture" improve-codebase-architecture
    copy_skill "${vercelLabsSkillsSrc}/skills/web-design-guidelines" web-design-guidelines
  '';
in
{
  inherit globalSkillsDir;
}
