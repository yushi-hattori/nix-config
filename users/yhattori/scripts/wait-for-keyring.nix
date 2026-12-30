# wait-for-keyring — block session startup until the login keyring is usable.
#
# DMS locks at startup and unlocks the login keyring through PAM when the user
# enters their password. Apps launched before that see a locked keyring and
# pop a separate gcr password dialog (which survives even after PAM unlocks the
# keyring). Wait until the login keyring is unlocked, or — for fingerprint
# unlock, where PAM never receives the password — until DMS has dismissed its
# lock screen. A timeout ensures a broken keyring/DMS can't block the session
# forever.
{ pkgs }:
pkgs.writeShellApplication {
  name = "wait-for-keyring";
  runtimeInputs = with pkgs; [
    systemd
    jq
    coreutils
  ];
  text = ''
    timeout_secs="''${1:-300}"
    deadline=$((SECONDS + timeout_secs))
    dms_locked=0

    while [ "$SECONDS" -lt "$deadline" ]; do
      locked="$(busctl --user get-property org.freedesktop.secrets \
        /org/freedesktop/secrets/collection/login \
        org.freedesktop.Secret.Collection Locked 2>/dev/null || true)"
      if [ "$locked" = "b false" ]; then
        exit 0
      fi

      # Fallback when the lock screen was unlocked without a PAM password
      # (fingerprint): wait until DMS has actually locked and then unlocked.
      if command -v dms >/dev/null 2>&1; then
        if status="$(dms ipc call lock status 2>/dev/null)"; then
          if [ "$(jq -r '.sessionLockLocked or .pendingLock' <<<"$status" 2>/dev/null || true)" = "true" ]; then
            dms_locked=1
          fi
          if [ "$dms_locked" -eq 1 ] &&
            [ "$(dms ipc call lock isLocked 2>/dev/null || true)" = "false" ] &&
            [ "$(jq -r '.pendingLock' <<<"$status" 2>/dev/null || true)" = "false" ]; then
            exit 0
          fi
        fi
      fi

      sleep 0.5
    done
    exit 0
  '';
}
