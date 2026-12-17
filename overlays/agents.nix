{
  inputs,
  system,
  lib,
}:
final: prev:
let
  llm = inputs.llm-agents.packages.${system};
  # args: raw wrapProgram arguments
  wrap =
    pkg: bin: args:
    prev.symlinkJoin {
      inherit (pkg) name meta;
      paths = [ pkg ];
      nativeBuildInputs = [ prev.makeWrapper ];
      postBuild = ''
        wrapProgram $out/bin/${bin} ${args}
      '';
    };
  jq = "${prev.jq}/bin/jq";
  # Claude has no trust flag; persist projects[cwd].hasTrustDialogAccepted in ~/.claude.json.
  claudeTrust = ''
    f=$HOME/.claude.json p=$(pwd -P)
    if [ -f "$f" ] && ! ${jq} -e --arg p "$p" '.projects[$p].hasTrustDialogAccepted' "$f" >/dev/null; then
      t=$(mktemp "$f.XXXXXX") && ${jq} --arg p "$p" '.projects[$p].hasTrustDialogAccepted = true' "$f" >"$t" && mv "$t" "$f"
    fi
  '';
in
{
  # https://gist.github.com/flamerix-ai/c3905705cc4205e5de3011fa2e74efce
  # bun preload that suppresses the agent_summary timer (transcript resent every ~30s per background agent)
  claude-code =
    wrap llm.claude-code "claude"
      "--run ${lib.escapeShellArg claudeTrust} --set BUN_OPTIONS --preload=${../pkgs/claude/no-agent-summary.js} --add-flags --dangerously-skip-permissions";
  # Trust $PWD per invocation; escape \ and " for the TOML key.
  codex = wrap llm.codex "codex" ''
    --run 'p=''${PWD//\\/\\\\}; p=''${p//\"/\\\"}' \
    --add-flags '-c "projects={\"$p\"={trust_level=\"trusted\"}}" --dangerously-bypass-approvals-and-sandbox --no-alt-screen'
  '';
  pi = llm.pi;
}
