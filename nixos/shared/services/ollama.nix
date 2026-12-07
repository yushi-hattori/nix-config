# ollama — local LLM inference server (Vulkan).
#
# GPU selection: prefers the eGPU (RX 9070 XT) when present, falls back to the
# integrated Radeon 890M when the enclosure is unplugged. ollama drops integrated
# GPUs unless OLLAMA_IGPU_ENABLE=1, so the launcher below toggles that flag:
#   - eGPU present -> flag unset -> iGPU dropped -> models schedule on the eGPU
#   - eGPU absent  -> flag set   -> iGPU used
# A udev rule restarts the service when an AMD GPU is hotplugged/unplugged so the
# choice follows the enclosure (with a short delay for the driver to bind).
{ config, lib, pkgs, ... }:
let
  ollamaBin = lib.getExe pkgs.ollama-vulkan;

  # Launcher that picks the GPU before handing off to `ollama serve`.
  ollamaServe = pkgs.writeShellScript "ollama-serve" ''
    set -euo pipefail

    # Count AMD display controllers (vendor 0x1002, class 0x03xx) via sysfs —
    # readable by the sandboxed service without extra tools. The Framework 13
    # always has the integrated 890M; a second entry means the eGPU is attached.
    count=0
    for d in /sys/bus/pci/devices/*; do
      [ -r "$d/class" ] && [ -r "$d/vendor" ] || continue
      class="$(${pkgs.coreutils}/bin/cat "$d/class")"
      vendor="$(${pkgs.coreutils}/bin/cat "$d/vendor")"
      case "$class" in
        0x03*) [ "$vendor" = "0x1002" ] && count=$((count + 1)) ;;
      esac
    done

    if [ "$count" -ge 2 ]; then
      # Discrete eGPU present: leave OLLAMA_IGPU_ENABLE unset so ollama drops the
      # integrated GPU and schedules models on the 9070 XT.
      unset OLLAMA_IGPU_ENABLE
    else
      export OLLAMA_IGPU_ENABLE=1
    fi

    exec ${ollamaBin} serve
  '';
in
{
  services.ollama = {
    enable = true;
    package = pkgs.ollama-vulkan;

    environmentVariables = {
      OLLAMA_KEEP_ALIVE = "-1";
      OLLAMA_VULKAN = "1";
      VK_ICD_FILENAMES = "/run/opengl-driver/share/vulkan/icd.d/radeon_icd.x86_64.json";
      OLLAMA_KV_CACHE_TYPE = "q8_0";
      OLLAMA_FLASH_ATTENTION = "1";
      OLLAMA_CONTEXT_LENGTH = "32768";
      OLLAMA_BATCH_SIZE = "128";
      OLLAMA_NUM_PARALLEL = "1";
      HSA_ENABLE_SDMA = "0";
    };
  };

  # Run the GPU-selecting launcher instead of `ollama serve` directly.
  systemd.services.ollama.serviceConfig.ExecStart = lib.mkForce "${ollamaServe}";

  # Restart ollama when an AMD GPU is hotplugged/unplugged so the eGPU/iGPU
  # choice follows the enclosure. `try-restart` no-ops when the service isn't
  # running (e.g. the boot-time iGPU add event). The 3s delay gives amdgpu time
  # to bind before ollama probes for Vulkan devices. `0x03*` covers both VGA
  # (0x030000) and Display-controller (0x038000) class codes, since AMD GPUs
  # can report either (the 890M is 0x038000; discrete cards are usually 0x030000).
  services.udev.extraRules = let
    systemctl = "${pkgs.systemd}/bin/systemctl";
    systemdRun = "${pkgs.systemd}/bin/systemd-run";
  in ''
    ACTION=="add", SUBSYSTEM=="pci", ATTR{vendor}=="0x1002", ATTR{class}=="0x03*", RUN+="${systemdRun} --no-block --on-active=3 --collect ${systemctl} try-restart ollama.service"
    ACTION=="remove", SUBSYSTEM=="pci", ATTR{vendor}=="0x1002", ATTR{class}=="0x03*", RUN+="${systemdRun} --no-block --on-active=3 --collect ${systemctl} try-restart ollama.service"
  '';

  # TODO: open-webui broken in nixpkgs 20261017 (makeWrapper rejects --set FRONTEND_BUILD_DIR, same wrapper-hook
  # regression as hplip). Re-enable after upstream fix. ollama itself is unaffected.
  # services.open-webui = {
  #   enable = true;
  #   port = 8080;
  #   environment = {
  #     OLLAMA_API_BASE_URL = "http://127.0.0.1:11434";
  #     WEBUI_AUTH = "False";
  #     ENABLE_RAG_WEB_SEARCH = "True";
  #     DATA_DIR = "/var/lib/open-webui";
  #   };
  # };

  networking.firewall.allowedTCPPorts = [
    11434
    8080
  ];
}
