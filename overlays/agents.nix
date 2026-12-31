{ inputs, system, ... }:
final: prev:
let
  llm = inputs.llm-agents.packages.${system};
  wrap = prev.callPackage ../pkgs/native-wrapper.nix { };
in
{
  claude-code = wrap {
    package = llm.claude-code;
    bin = "claude";
    source = ../pkgs/claude-wrapper.c;
    buildInputs = [ prev.jansson ];
    # Suppress the agent_summary timer for background agents.
    defines.PRELOAD = ../pkgs/claude/no-agent-summary.js;
  };
  codex = wrap {
    package = llm.codex;
    bin = "codex";
    source = ../pkgs/codex-wrapper.c;
    buildInputs = [ prev.jansson ];
  };
  pi = llm.pi;
}
