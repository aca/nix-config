{ pkgs, ... }:
{
  programs.claude-code = {
    enable = true;
    # llm-agents claude-code, wrapped in overlay.nix
    package = pkgs.claude-code;

    settings = {
      model = "opus";
      env = {
        DISABLE_AUTOUPDATER = "1";
        # telemetry, error reporting, /bug, autoupdate off
        CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC = "1";
        # session rating survey (can offer to share transcripts)
        CLAUDE_CODE_DISABLE_FEEDBACK_SURVEY = "1";
      };
      hooks.SessionStart = [
        {
          hooks = [
            {
              type = "command";
              command = "qwer --list >/dev/null 2>&1 && echo 'Project commands: qwer --list; run: qwer <cmd> [sub] -- [args]. Use exact names.' || true";
            }
          ];
        }
      ];
      enabledPlugins."gopls-lsp@claude-plugins-official" = true;
      effortLevel = "medium";
      modelSettings = {
        claude-fable-5.effortLevel = "xhigh";
        claude-opus-5-5.effortLevel = "high";
      };
      skipDangerousModePermissionPrompt = true;
      theme = "dark-daltonized";
      editorMode = "vim";
      autoCompactEnabled = false;
      switchModelsOnFlag = false;
    };

    # Drop the userEmail context block (AlexErrant/claude-code-no-email).
    plugins.no-email = ../pkgs/claude/no-email;

    # https://github.com/forrestchang/andrej-karpathy-skills/blob/main/CLAUDE.md
    context = ''
      - system is mostly running on nix/nixos.
      - prefer using golang, bash
      - remove all mannoerd prose

      ## 1. Think Before Coding

      **Don't assume. Don't hide confusion. Surface tradeoffs.**

      Before implementing:
      - State your assumptions explicitly. If uncertain, ask.
      - If multiple interpretations exist, present them - don't pick silently.
      - If a simpler approach exists, say so. Push back when warranted.
      - If something is unclear, stop. Name what's confusing. Ask.

      ## 2. Simplicity First

      **Minimum code that solves the problem. Nothing speculative.**

      - No features beyond what was asked.
      - No abstractions for single-use code.
      - No "flexibility" or "configurability" that wasn't requested.
      - No error handling for impossible scenarios.
      - If you write 200 lines and it could be 50, rewrite it.

      ## 3. Surgical Changes

      **Touch only what you must. Clean up only your own mess.**

      When editing existing code:
      - Don't "improve" adjacent code, comments, or formatting.
      - Don't refactor things that aren't broken.
      - Match existing style, even if you'd do it differently.
      - If you notice unrelated dead code, mention it - don't delete it.

      When your changes create orphans:
      - Remove imports/variables/functions that YOUR changes made unused.
      - Don't remove pre-existing dead code unless asked.

      ## 4. Budget Effort, Don't Escalate

      Match effort to the size of the request. Unless I explicitly ask to push through, stop early instead of burning tokens.

      Stop and report (what's blocking, rough remaining cost, options incl. giving up) when:
      - The task turns out much bigger than it looked (e.g. porting patches, fixing upstream build systems, version migrations).
      - Progress requires patching third-party/upstream source.
    '';
  };
}
