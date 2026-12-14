{ config, lib, ... }:
let
  cfg = config.services.phoenixDeployment.securityReview;
  codex = cfg.adapter == "codex";
in
{
  # Authentication, source freezing and rollback remain in deployment.nix.
  # This single switch controls the optional AI security review; keep it off
  # until the real workflow has passed isolated acceptance.
  imports = [
    (lib.mkRenamedOptionModule
      [ "services" "phoenixDeployment" "modelReview" "enable" ]
      [ "services" "phoenixDeployment" "securityReview" "enable" ]
    )
  ];
  options.services.phoenixDeployment.securityReview = {
    enable = lib.mkEnableOption "experimental diff-based deployment security review";
    # The single reviewer switch: exactly one backend is active. Both share the
    # reviewer contract in deploy-review.py; each keeps its own retained login,
    # so switching back needs no new login while that login stays valid.
    adapter = lib.mkOption {
      type = lib.types.enum [ "claude" "codex" ];
      default = "claude";
      description = ''
        Active reviewer backend: "claude" (Claude Code headless on the
        operator's subscription login, hard turn/budget caps) or "codex"
        (dormant Codex exec on its ChatGPT login, timeout-bounded only).
        Changing it is a security-policy handover.
      '';
    };
    model = lib.mkOption {
      type = lib.types.strMatching "[A-Za-z0-9][A-Za-z0-9._-]{0,99}";
      default = if codex then "gpt-6-luna" else "claude-sonnet-5-5";
      defaultText = lib.literalExpression ''if adapter == "codex" then "gpt-6-luna" else "claude-sonnet-5-5"'';
      description = "Model requested from the active reviewer; availability needs a retained-auth trial.";
    };
    effort = lib.mkOption {
      type = lib.types.enum [ "low" "medium" "high" "xhigh" "max" ];
      default = if codex then "high" else "medium";
      defaultText = lib.literalExpression ''if adapter == "codex" then "high" else "medium"'';
      description = "Requested effort; the review is a quick sanity check. Codex accepts up to xhigh.";
    };
    # Hard per-invocation caps. The controller makes at most two invocations,
    # so a malfunction cannot exceed twice these limits.
    maxTurns = lib.mkOption {
      type = lib.types.ints.between 1 4;
      default = 2;
      description = "Claude Code --max-turns per invocation (one structured-output retry); Codex has no equivalent.";
    };
    maxBudgetUsd = lib.mkOption {
      type = lib.types.strMatching "[0-9]{1,2}(\\.[0-9]{1,2})?";
      default = "1";
      description = "Claude Code --max-budget-usd per invocation (client-side estimate); Codex has no equivalent.";
    };
    timeout = lib.mkOption {
      type = lib.types.ints.between 30 900;
      default = 300;
      description = "Wall-clock seconds per invocation before the process group is killed.";
    };
    # Advisory web lookup for items a denial flags for operator approval. It
    # gets only the item names, read-only WebSearch and WebFetch limited to
    # search.nixos.org/github.com, and appends a note; it can never approve.
    lookup = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = !codex;
        defaultText = lib.literalExpression ''adapter == "claude"'';
        description = "Run one capped advisory web lookup for flagged items in a denial (Claude only).";
      };
      maxTurns = lib.mkOption {
        type = lib.types.ints.between 1 6;
        default = 4;
        description = "Claude Code --max-turns for the lookup run.";
      };
      maxBudgetUsd = lib.mkOption {
        type = lib.types.strMatching "[0-9]{1,2}(\\.[0-9]{1,2})?";
        default = "0.5";
        description = "Claude Code --max-budget-usd for the lookup run (client-side estimate).";
      };
      timeout = lib.mkOption {
        type = lib.types.ints.between 30 600;
        default = 180;
        description = "Wall-clock seconds for the lookup run.";
      };
    };
  };
  config.assertions = lib.optionals cfg.enable [
    {
      assertion = !(codex && cfg.effort == "max");
      message = "securityReview: the Codex reviewer accepts effort up to xhigh.";
    }
    {
      assertion = !(codex && cfg.lookup.enable);
      message = "securityReview: the advisory lookup runs only with the Claude reviewer.";
    }
  ];
}
