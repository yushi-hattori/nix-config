let
  user = {
    name = "yhattori";
    fullName = "Yushi Hattori";
    email = "yushi.t.hattori@gmail.com";
    gitKey = "0x6333B18ED1EDED4D";
    avatar = ./files/avatar/Apollo.jpg;
  };
in
{
  system = "x86_64-linux";
  stateVersion = "26.11";

  user = user;
  nixConfigDir = "/home/${user.name}/nix-config";

  # One entry per machine. Each hostname must match a folder under
  # nixos/machines/ and (optionally) users/<user>/hosts/<hostname>.nix.
  hosts = {
    framework13 = {
      hostname = "framework13";
      lanzaboote = true;
      # Framework-specific NixOS behavior (EC/fan control, fprintd, lid sleep,
      # Framework kernel patches) is structural: it lives in
      # nixos/machines/framework13/ and is not feature-gated.
      features = {
        egpu = true; # eGPU render pinning / hotplug / GPU status widget
        localAi = true; # ollama server + whisper local transcription
      };
    };

    mediacenter = {
      hostname = "mediacenter";
      lanzaboote = false; # plain systemd-boot, no Secure Boot
      features = {
        egpu = false;
        localAi = false; # user doesn't need local LLM / whisper on the media PC
      };
    };
  };
}
