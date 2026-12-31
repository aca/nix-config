{ pkgs, ... }:
{
  programs.codex = {
    enable = true;
    # llm-agents codex, wrapped in overlay.nix (per-$PWD trust, bypass approvals)
    package = pkgs.codex;

    settings = {
      model = "gpt-6.3-astra";
      model_reasoning_effort = "high";
      approval_policy = "never";
      sandbox_mode = "workspace-write";
      tui = {
        screen_reader_detection_done = true;
        alternate_screen = "never";
        model_availability_nux = {
          "gpt-5.5" = 4;
          gpt-6-astra = 4;
          "gpt-6.1-sol" = 4;
        };
      };
      features.daemon_auto_start = false;

      # no usage analytics, /feedback uploads or otel export
      analytics.enabled = false;
      feedback.enabled = false;
      otel = {
        exporter = "none";
        trace_exporter = "none";
        metrics_exporter = "none";
        log_user_prompt = false;
      };
    };
  };
}
