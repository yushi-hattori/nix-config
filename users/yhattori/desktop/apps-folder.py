#!/usr/bin/env python3
"""apps-folder — build ~/apps from the installed .desktop entries.

Scans every XDG application directory (user overrides, Nix profile, system
profile, Flatpak exports) and creates one launchable symlink in ~/apps per
visible GUI application. Simple entries (just a command, optionally followed
by a %f/%U-style placeholder) are symlinked straight to the executable; entries
that need arguments, Flatpak forwarding, a terminal or a working directory are
symlinked to a small generated wrapper script under
~/.local/share/apps-folder/. That directory is owned by this script and is
rebuilt each time it runs.

User desktop entries take precedence over lower-priority dirs with the same
desktop ID (so e.g. ~/.local/share/applications/btop.desktop wins). NoDisplay
and Hidden entries are skipped. Only symlinks previously created by this
script are removed; real files in ~/apps are left alone.
"""

import configparser
import os
import re
import shlex
import shutil
import subprocess
import sys
from pathlib import Path

HOME = os.path.expanduser("~")
APPS_DIR = os.path.join(HOME, "apps")
WRAPPER_DIR = os.path.join(HOME, ".local", "share", "apps-folder")
MANIFEST = os.path.join(WRAPPER_DIR, ".manifest")
ARGS = object()


def search_path() -> str:
    user = os.environ.get("USER") or os.path.basename(HOME)
    parts = [
        os.path.join(HOME, ".nix-profile", "bin"),
        os.path.join(HOME, ".local", "state", "nix", "profiles", "profile", "bin"),
        os.path.join(HOME, ".local", "state", "nix", "profiles", "home-manager", "bin"),
        f"/etc/profiles/per-user/{user}/bin",
        "/run/current-system/sw/bin",
        "/run/wrappers/bin",
        os.environ.get("PATH", ""),
    ]
    return ":".join(p for p in parts if p)


SEARCH_PATH = search_path()
GIO = os.environ.get("GIO") or shutil.which("gio", path=SEARCH_PATH) or "gio"


def icon_dirs() -> list[str]:
    xdg_data_home = os.environ.get("XDG_DATA_HOME") or os.path.join(
        HOME, ".local", "share"
    )
    user = os.environ.get("USER") or os.path.basename(HOME)
    dirs = [
        os.path.join(xdg_data_home, "icons"),
        os.path.join(HOME, ".icons"),
    ]
    for d in os.environ.get("XDG_DATA_DIRS", "").split(":"):
        if d:
            dirs.append(os.path.join(d, "icons"))
    dirs += [
        os.path.join(HOME, ".local", "share", "flatpak", "exports", "share", "icons"),
        os.path.join(HOME, ".nix-profile", "share", "icons"),
        os.path.join(HOME, ".local", "state", "nix", "profiles", "profile", "share", "icons"),
        os.path.join(HOME, ".local", "state", "nix", "profiles", "home-manager", "share", "icons"),
        f"/etc/profiles/per-user/{user}/share/icons",
        "/nix/var/nix/profiles/default/share/icons",
        "/run/current-system/sw/share/icons",
        "/var/lib/flatpak/exports/share/icons",
        "/usr/local/share/icons",
        "/usr/share/icons",
        "/usr/local/share/pixmaps",
        "/usr/share/pixmaps",
    ]
    result = []
    seen = set()
    for d in dirs:
        if d not in seen:
            seen.add(d)
            result.append(d)
    return result


def current_icon_theme() -> str:
    for rel in (".config/gtk-4.0/settings.ini", ".config/gtk-3.0/settings.ini"):
        cp = parse_desktop_file(os.path.join(HOME, rel))
        if cp is None or not cp.has_section("Settings"):
            continue
        name = cp["Settings"].get("gtk-icon-theme-name", "").strip()
        if name:
            return name
    return "Tela-circle-dark"


def resolve_icons(names: set[str]) -> dict[str, str]:
    """Find the best icon file for each themed icon name."""
    if not names:
        return {}
    theme = current_icon_theme()
    theme_base = re.sub(r"-(dark|light)$", "", theme)

    def theme_rank(name: str) -> int:
        if name == theme:
            return 0
        if name == theme_base:
            return 1
        if name == "hicolor":
            return 2
        if name == "Adwaita":
            return 3
        if name:
            return 4
        return 5

    size_order = {
        256: 1,
        128: 2,
        512: 3,
        192: 4,
        96: 5,
        64: 6,
        48: 7,
        72: 8,
        32: 9,
        24: 10,
        22: 11,
        16: 12,
    }

    def size_rank(name: str) -> int:
        if name.startswith("scalable"):
            return 0
        m = re.match(r"(\d+)x\1", name)
        return size_order.get(int(m.group(1)), 20) if m else 21

    ext_rank = {".svg": 0, ".png": 1, ".xpm": 2}
    best: dict[str, tuple] = {}
    for base_idx, base in enumerate(icon_dirs()):
        if not os.path.isdir(base):
            continue
        visited = set()
        for dirpath, dirnames, filenames in os.walk(base, followlinks=True):
            real = os.path.realpath(dirpath)
            if real in visited:
                dirnames[:] = []
                continue
            visited.add(real)
            dirnames.sort()
            rel = os.path.relpath(dirpath, base)
            parts = [] if rel == "." else rel.split(os.sep)
            theme_dir = parts[0] if len(parts) >= 1 else ""
            size_dir = parts[1] if len(parts) >= 2 else ""
            context = parts[2] if len(parts) >= 3 else ""
            for filename in filenames:
                stem, ext = os.path.splitext(filename)
                ext = ext.lower()
                if stem not in names or ext not in ext_rank:
                    continue
                path = os.path.join(dirpath, filename)
                score = (
                    theme_rank(theme_dir),
                    size_rank(size_dir),
                    0 if context == "apps" else 1,
                    ext_rank[ext],
                    base_idx,
                    path,
                )
                if stem not in best or score < best[stem]:
                    best[stem] = score
    return {name: score[-1] for name, score in best.items()}


def gio_set_warning(message: str):
    print(f"apps-folder: {message}", file=sys.stderr)


def set_custom_icon(path: str, icon_name: str, icon_path: str | None) -> bool:
    ok = False
    if icon_path:
        uri = Path(os.path.abspath(icon_path)).as_uri()
        proc = subprocess.run(
            [GIO, "set", "-n", "-t", "string", path, "metadata::custom-icon", uri],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.PIPE,
            text=True,
        )
        if proc.returncode == 0:
            ok = True
        elif proc.stderr:
            gio_set_warning(proc.stderr.strip().splitlines()[0])
    if icon_name and not os.path.isabs(icon_name):
        proc = subprocess.run(
            [
                GIO,
                "set",
                "-n",
                "-t",
                "string",
                path,
                "metadata::custom-icon-name",
                icon_name,
            ],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.PIPE,
            text=True,
        )
        if proc.returncode == 0:
            ok = True
        elif proc.stderr:
            gio_set_warning(proc.stderr.strip().splitlines()[0])
    return ok


def application_dirs() -> list[str]:
    xdg_data_home = os.environ.get("XDG_DATA_HOME") or os.path.join(
        HOME, ".local", "share"
    )
    user = os.environ.get("USER") or os.path.basename(HOME)
    dirs = [os.path.join(xdg_data_home, "applications")]

    # Prefer the session's XDG_DATA_DIRS order, then fill in the locations that
    # are normally present on NixOS even if activation has a minimal env.
    for d in os.environ.get("XDG_DATA_DIRS", "").split(":"):
        if d:
            dirs.append(os.path.join(d, "applications"))
    dirs += [
        os.path.join(HOME, ".local", "share", "flatpak", "exports", "share", "applications"),
        os.path.join(HOME, ".nix-profile", "share", "applications"),
        os.path.join(HOME, ".local", "state", "nix", "profiles", "profile", "share", "applications"),
        os.path.join(HOME, ".local", "state", "nix", "profiles", "home-manager", "share", "applications"),
        f"/etc/profiles/per-user/{user}/share/applications",
        "/nix/var/nix/profiles/default/share/applications",
        "/run/current-system/sw/share/applications",
        "/var/lib/flatpak/exports/share/applications",
        "/usr/local/share/applications",
        "/usr/share/applications",
    ]

    result = []
    seen = set()
    for d in dirs:
        if d not in seen:
            seen.add(d)
            result.append(d)
    return result


def which(program: str) -> str | None:
    if os.path.isabs(program):
        return program if os.path.isfile(program) and os.access(program, os.X_OK) else None
    return shutil.which(program, path=SEARCH_PATH)


def parse_desktop_file(path: str) -> configparser.RawConfigParser | None:
    cp = configparser.RawConfigParser(interpolation=None, strict=False)
    cp.optionxform = str  # desktop keys are case-sensitive
    try:
        with open(path, encoding="utf-8") as f:
            cp.read_file(f)
    except (OSError, UnicodeDecodeError, configparser.Error):
        return None
    return cp


def bool_value(entry, key: str) -> bool:
    return entry.get(key, "false").strip().lower() == "true"


def clean_name(name: str) -> str:
    name = name.replace("/", "-").replace("\x00", "").strip()
    name = name.lstrip(".")
    return name or "app"


def expand_exec(exec_line: str, name: str, icon: str, desktop_path: str):
    """Turn an Exec= line into argv tokens, with ARGS marking %f/%F/%u/%U."""
    try:
        tokens = shlex.split(exec_line)
    except ValueError:
        return None, False
    out = []
    args_placed = False
    for token in tokens:
        if token in ("%f", "%F", "%u", "%U"):
            if not args_placed:
                out.append(ARGS)
                args_placed = True
            continue
        if token == "%%":
            out.append("%")
            continue
        if token == "%c":
            out.append(name)
            continue
        if token == "%k":
            out.append(desktop_path)
            continue
        if token == "%i":
            if icon:
                out.extend(["--icon", icon])
            continue
        token = token.replace("%%", "\x00")
        token = token.replace("%c", name).replace("%k", desktop_path)
        token = re.sub(r"%[fFuUdDnNickvm]", "", token)
        token = token.replace("\x00", "%")
        if token:
            out.append(token)
    return out, args_placed


def collect_entries():
    seen_ids = set()
    entries = []
    for directory in application_dirs():
        if not os.path.isdir(directory):
            continue
        for dirpath, dirnames, filenames in os.walk(directory):
            dirnames.sort()
            for filename in sorted(filenames):
                if not filename.endswith(".desktop"):
                    continue
                path = os.path.join(dirpath, filename)
                rel = os.path.relpath(path, directory).replace(os.sep, "-")
                desktop_id = rel[: -len(".desktop")]
                if desktop_id in seen_ids:
                    continue
                seen_ids.add(desktop_id)

                cp = parse_desktop_file(path)
                if cp is None or "Desktop Entry" not in cp:
                    continue
                entry = cp["Desktop Entry"]
                if entry.get("Type", "Application").strip() != "Application":
                    continue
                if bool_value(entry, "NoDisplay") or bool_value(entry, "Hidden"):
                    continue
                exec_line = entry.get("Exec", "").strip()
                if not exec_line:
                    continue
                try_exec = entry.get("TryExec", "").strip()
                if try_exec and which(try_exec) is None:
                    continue
                entries.append((desktop_id, entry, path))
    return entries


def write_wrapper(path: str, entry, tokens, args_placed: bool, desktop_path: str):
    terminal = bool_value(entry, "Terminal")
    work_dir = entry.get("Path", "").strip()

    # Env assignments at the start of Exec aren't valid after exec directly.
    needs_env = (
        bool(tokens)
        and tokens[0] is not ARGS
        and re.match(r"^[A-Za-z_][A-Za-z0-9_]*=", tokens[0]) is not None
    )

    command = []
    for token in tokens:
        if token is ARGS:
            command.append('"$@"')
        else:
            command.append(shlex.quote(token))

    if terminal:
        command = ["ghostty", "-e"] + command
    if needs_env:
        command = ["env"] + command

    if not args_placed:
        command.append('"$@"')

    lines = [
        "#!/bin/sh",
        "# Generated by apps-folder; refreshed on home-manager activation.",
    ]
    if work_dir:
        lines.append(f"cd -- {shlex.quote(work_dir)} || exit 1")
    lines.append("exec " + " ".join(command))
    with open(path, "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")
    os.chmod(path, 0o755)


def main() -> int:
    entries = collect_entries()

    icon_names = {"appgrid", "application-x-executable"}
    for _, entry, _ in entries:
        icon = entry.get("Icon", "").strip()
        if icon and not os.path.isabs(icon):
            icon_names.add(icon)
    resolved_icons = resolve_icons(icon_names)

    # Read previous manifest and remove only symlinks this script created.
    managed = set()
    if os.path.isfile(MANIFEST):
        try:
            with open(MANIFEST, encoding="utf-8") as f:
                managed = {line.rstrip("\n") for line in f if line.strip()}
        except OSError:
            pass

    os.makedirs(APPS_DIR, exist_ok=True)
    for name in managed:
        link = os.path.join(APPS_DIR, name)
        if os.path.islink(link):
            os.unlink(link)

    if os.path.isdir(WRAPPER_DIR):
        shutil.rmtree(WRAPPER_DIR)
    os.makedirs(WRAPPER_DIR, exist_ok=True)

    entries.sort(key=lambda item: ((item[1].get("Name") or item[0]).lower(), item[0]))

    used_names = set()
    created = set()
    count = 0
    for desktop_id, entry, desktop_path in entries:
        name = clean_name(entry.get("Name") or desktop_id)
        unique = name
        if unique in used_names:
            unique = f"{name} ({desktop_id})"
        suffix = 2
        while unique in used_names:
            unique = f"{name} ({desktop_id} {suffix})"
            suffix += 1
        used_names.add(unique)

        tokens, args_placed = expand_exec(
            entry.get("Exec", "").strip(),
            entry.get("Name", desktop_id),
            entry.get("Icon", ""),
            desktop_path,
        )
        if tokens is None:
            continue
        cmd_tokens = [t for t in tokens if t is not ARGS]
        simple = (
            not bool_value(entry, "Terminal")
            and not entry.get("Path", "").strip()
            and len(cmd_tokens) == 1
            and len(tokens) <= 2
            and not re.match(r"^[A-Za-z_][A-Za-z0-9_]*=", cmd_tokens[0])
        )

        wrapper = None
        target = None
        if simple:
            executable = which(cmd_tokens[0])
            if executable:
                target = executable
        if target is None:
            wrapper = os.path.join(WRAPPER_DIR, unique)
            write_wrapper(wrapper, entry, tokens, args_placed, desktop_path)
            target = wrapper

        link = os.path.join(APPS_DIR, unique)
        if os.path.lexists(link):
            if not (os.path.islink(link) and os.readlink(link) == target):
                print(f"apps-folder: leaving existing path in place: {link}", file=sys.stderr)
                continue
        else:
            os.symlink(target, link)

        icon_name = entry.get("Icon", "").strip()
        icon_path = None
        if icon_name:
            if os.path.isabs(icon_name):
                if os.path.isfile(icon_name):
                    icon_path = icon_name
            else:
                icon_path = resolved_icons.get(icon_name)
        custom_name = icon_name if icon_path and icon_name and not os.path.isabs(icon_name) else ""
        if not icon_path:
            fallback_name = "application-x-executable"
            icon_path = resolved_icons.get(fallback_name)
            if icon_path:
                custom_name = fallback_name
            else:
                print(f"apps-folder: no icon for {unique} ({icon_name})", file=sys.stderr)
        set_custom_icon(link, custom_name, icon_path)

        created.add(unique)
        count += 1

    folder_icon = resolved_icons.get("appgrid")
    if folder_icon:
        set_custom_icon(APPS_DIR, "appgrid", folder_icon)
    else:
        fallback = resolved_icons.get("application-x-executable")
        if fallback:
            set_custom_icon(APPS_DIR, "application-x-executable", fallback)

    with open(MANIFEST, "w", encoding="utf-8") as f:
        for name in sorted(created):
            f.write(name + "\n")

    print(f"apps-folder: {count} app links in {APPS_DIR}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
