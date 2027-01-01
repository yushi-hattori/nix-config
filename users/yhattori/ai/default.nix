{ constants, lib, ... }:
{
  # Local-AI-only tooling (whisper) is gated off on hosts that don't run local
  # models (mediacenter); cloud coding agents (t3/opencode/codex/etc.) stay on.
  imports = [
    ./codex.nix
    ./antigravity-cli.nix
    ./opencode.nix
    ./openchamber.nix
    ./t3code.nix
  ]
  ++ lib.optional (constants.host.features.localAi or true) ./whisper.nix;
}
