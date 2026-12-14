{ lib, ... }:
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
    adapter = lib.mkOption {
      type = lib.types.enum [ "claude" ];
      default = "claude";
      description = "Isolated Claude Code headless adapter on the operator's subscription login; Codex is removed.";
    };
    model = lib.mkOption {
      type = lib.types.strMatching "[A-Za-z0-9][A-Za-z0-9._-]{0,99}";
      default = "claude-sonnet-5-5";
      description = "Model requested from Claude Code; availability needs a retained-auth trial.";
    };
    effort = lib.mkOption {
      type = lib.types.enum [ "low" "medium" "high" "xhigh" "max" ];
      default = "medium";
      description = "Requested effort; the review is a quick sanity check.";
    };
    # Hard per-invocation caps. The controller makes at most two invocations,
    # so a malfunction cannot exceed twice these limits.
    maxTurns = lib.mkOption {
      type = lib.types.ints.between 1 4;
      default = 2;
      description = "Claude Code --max-turns per invocation (one structured-output retry).";
    };
    maxBudgetUsd = lib.mkOption {
      type = lib.types.strMatching "[0-9]{1,2}(\\.[0-9]{1,2})?";
      default = "1";
      description = "Claude Code --max-budget-usd per invocation (client-side estimate).";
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
        default = true;
        description = "Run one capped advisory web lookup for flagged items in a denial.";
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
}
