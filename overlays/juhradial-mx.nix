# juhradial-mx — patched daemon so it only owns the radial menu control.
#
# Upstream juhradiald unconditionally diverts BOTH the dedicated gesture
# button (CID 0x00C3) and the Haptic Sense Panel (CID 0x01A0), and writes
# ThumbWheel reporting on every connect. We want OpenLogi to keep ownership of
# everything (gesture button, DPI/SmartShift, haptics, thumbwheel) and only
# JuhRadial to own the radial menu on the Haptic Sense Panel. Patch:
#   * divert only the Haptic Sense Panel, not the gesture button;
#   * leave ThumbWheel reporting alone when JuhRadial is not diverting/inverting.
# The rest of the package (assets, overlay, udev, desktop entries) is reused.
{ inputs, ... }:
final: prev:
let
  system = final.stdenv.hostPlatform.system;
  base = inputs.juhradial-mx.packages.${system}.default;

  juhradiald-patched = final.rustPlatform.buildRustPackage {
    pname = "juhradiald";
    version = "0.4.5-beta.9";
    src = inputs.juhradial-mx;
    cargoRoot = "daemon";
    buildAndTestSubdir = "daemon";
    cargoLock.lockFile = "${inputs.juhradial-mx}/daemon/Cargo.lock";
    nativeBuildInputs = [ final.pkg-config final.perl ];
    buildInputs = [ final.dbus final.systemd ];

    postPatch = ''
      substituteInPlace daemon/src/hidpp/device.rs \
        --replace-fail \
        'if (cid == GESTURE_BUTTON_CID || cid == HAPTIC_BUTTON_CID) && divertable {' \
        'if cid == HAPTIC_BUTTON_CID && divertable {'

      perl -0pi -e 's/(pub fn set_thumbwheel_reporting\(&mut self, divert: bool, invert: bool\) -> Result<\(\), HapticError> \{)/$1\n        if !divert && !invert {\n            return Ok(());\n        }/' \
        daemon/src/hidpp/manager.rs
    '';
  };
in
{
  inherit juhradiald-patched;

  juhradial-mx-patched = final.runCommand "juhradial-mx-0.4.5-beta.9" {
    nativeBuildInputs = [ final.makeWrapper ];
  } ''
    cp -a ${base} $out
    chmod u+w $out $out/bin $out/lib/systemd/user $out/share/juhradial
    rm $out/bin/juhradiald
    # The daemon shells out to ydotool (Wayland) / xdotool (X11 fallback) for
    # macro playback, shortcuts and custom actions. Its systemd unit PATH only
    # carries coreutils/systemd, so add both tools to the wrapper's PATH.
    makeWrapper ${juhradiald-patched}/bin/juhradiald $out/bin/juhradiald \
      --prefix PATH : ${final.lib.makeBinPath [ final.ydotool final.xdotool ]}
    chmod u+w $out/lib/systemd/user/juhradialmx-daemon.service
    substituteInPlace $out/lib/systemd/user/juhradialmx-daemon.service \
      --replace-fail "${base}/bin/juhradiald" "$out/bin/juhradiald"

    # Hide the layer-shell menu BEFORE launching the selected action: the ring
    # holds exclusive keyboard focus on niri, so an app spawned while it is up
    # opens behind the previous window instead of receiving focus. Give the
    # GTK layer-shell host a moment to destroy the surface before spawning.
    chmod u+w $out/share/juhradial/juhradial-overlay.py
    ${final.perl}/bin/perl -0pi -e 's/        self\._execute_action\(action\)\n        self\._finish_hide\(\)/        self._finish_hide()\n        QTimer.singleShot(80, lambda: self._execute_action(action))/' \
      $out/share/juhradial/juhradial-overlay.py

    # The launcher writes a Python argv list via shlex.split and Popen (no
    # shell), so the pipe-based screenshot command must be wrapped in sh -c.
  '';
}
