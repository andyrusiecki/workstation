#!/usr/bin/env bash
# appimages.sh — download AppImages to /opt/appimages and create .desktop files.
#
# Apps are defined in the `apps` list below. Each entry names an associative
# array with these fields:
#   name          lowercase id, used for the file names
#   pretty_name   display name, written to Name= in the .desktop file
#   appimage_url  where to download the AppImage from
#
# Must be run as root.

set -euo pipefail

declare -A app_yogurt=(
  [name]="yogurt"
  [pretty_name]="Yogurt"
  [appimage_url]="https://github.com/FrigadeHQ/yogurt/releases/latest/download/Yogurt-linux-x86_64.AppImage"
)

apps=(
  app_yogurt
)

INSTALL_DIR="/opt/appimages"
DESKTOP_DIR="/usr/share/applications"
ICON_DIR="$INSTALL_DIR/icons"


die()  { echo "error: $*" >&2; exit 1; }
log()  { echo "==> $*"; }
warn() { echo "warning: $*" >&2; }

install_one() {
  local name="$1" pretty_name="$2" url="$3"
  local work; work="$(mktemp -d)"
  # shellcheck disable=SC2064
  trap "rm -rf '$work'" RETURN

  log "Downloading $pretty_name from $url"
  curl -fL# --retry 3 -o "$work/app.AppImage" "$url" || { warn "download failed: $url"; return 1; }
  chmod +x "$work/app.AppImage"

  # Extract only the metadata we need (type-2 AppImages accept a pattern).
  (
    cd "$work"
    ./app.AppImage --appimage-extract '*.desktop' >/dev/null 2>&1 || true
    ./app.AppImage --appimage-extract '.DirIcon'  >/dev/null 2>&1 || true
  )

  local root="$work/squashfs-root"
  local src_desktop=""
  [[ -d "$root" ]] && src_desktop="$(find "$root" -maxdepth 1 -name '*.desktop' | head -n1)"

  local target="$INSTALL_DIR/$name.AppImage"
  local desktop_out="$DESKTOP_DIR/appimage-$name.desktop"

  # Icon: whatever Icon= names, looked up in the AppImage root and then in the
  # hicolor theme (scalable first, else the largest size), else .DirIcon.
  local icon_path="" icon_name=""
  if [[ -n "$src_desktop" ]]; then
    icon_name="$(grep -m1 '^Icon=' "$src_desktop" | cut -d= -f2- | tr -d '\r' || true)"
    if [[ -n "$icon_name" ]]; then
      (
        cd "$work"
        ./app.AppImage --appimage-extract "$icon_name.*" >/dev/null 2>&1 || true
        ./app.AppImage --appimage-extract "usr/share/icons/hicolor/*/apps/$icon_name.*" >/dev/null 2>&1 || true
      )
      icon_path="$(find "$root" -maxdepth 1 -name "$icon_name.*" \( -name '*.png' -o -name '*.svg' -o -name '*.xpm' \) | head -n1)"
      if [[ -z "$icon_path" && -d "$root/usr/share/icons/hicolor" ]]; then
        icon_path="$(find "$root/usr/share/icons/hicolor" -path "*/apps/$icon_name.*" \( -name '*.png' -o -name '*.svg' \) \
          | awk -F/ '{ s = $(NF-2); print (s == "scalable" ? 99999 : s + 0) "\t" $0 }' \
          | sort -rn | head -n1 | cut -f2-)"
      fi
    fi
  fi
  if [[ -z "$icon_path" && -e "$root/.DirIcon" ]]; then
    # .DirIcon is often a symlink to a file we haven't extracted yet.
    if [[ -L "$root/.DirIcon" ]]; then
      local link; link="$(readlink "$root/.DirIcon")"
      (cd "$work" && ./app.AppImage --appimage-extract "$link" >/dev/null 2>&1 || true)
    fi
    [[ -e "$root/.DirIcon" ]] && icon_path="$root/.DirIcon"
  fi

  local icon_dest=""
  if [[ -n "$icon_path" ]]; then
    local ext="${icon_path##*.}"
    [[ "$ext" == "$icon_path" || "$ext" == */* || "$icon_path" == *.DirIcon ]] && ext="png"
    icon_dest="$ICON_DIR/$name.$ext"
  fi

  # Build the .desktop file.
  local desktop_tmp="$work/out.desktop"
  if [[ -n "$src_desktop" ]]; then
    sed -E \
      -e "s|^(Exec=)[^ ]*|\1$target|" \
      -e "0,/^Name=.*/s||Name=$pretty_name|" \
      -e '/^TryExec=/d' \
      -e '/^X-AppImage-/d' \
      "$src_desktop" > "$desktop_tmp"
    if [[ -n "$icon_dest" ]]; then
      sed -i -E "s|^Icon=.*|Icon=$icon_dest|" "$desktop_tmp"
    fi
  else
    warn "$name: no embedded .desktop file, writing a minimal one"
    cat > "$desktop_tmp" <<EOF
[Desktop Entry]
Type=Application
Name=$pretty_name
TryExec=$target
Exec=env DESKTOPINTEGRATION=1 $target --no-sandbox %U
Icon=${icon_dest:-application-x-executable}
Terminal=false
Categories=Utility;
EOF
  fi

  log "Installing $pretty_name"
  install -m 0755 "$work/app.AppImage" "$target"
  if [[ -n "$icon_dest" ]]; then
    cp -L "$icon_path" "$icon_dest" && chmod 0644 "$icon_dest" \
      || warn "$name: could not copy icon"
  fi
  install -m 0644 "$desktop_tmp" "$desktop_out"
  echo "    $target"
  echo "    $desktop_out"
}

mkdir -p "$INSTALL_DIR" "$ICON_DIR" "$DESKTOP_DIR"

failed=()
for app_ref in "${apps[@]}"
do
  declare -n app="$app_ref"
  [[ -n "${app[name]:-}" && -n "${app[appimage_url]:-}" ]] \
    || die "$app_ref: name and appimage_url are required"
  install_one "${app[name]}" "${app[pretty_name]:-${app[name]}}" "${app[appimage_url]}" \
    || failed+=("${app[name]}")
  unset -n app
done

command -v update-desktop-database >/dev/null && update-desktop-database "$DESKTOP_DIR" || true

if ((${#failed[@]})); then
  echo; warn "failed:"; printf '  %s\n' "${failed[@]}" >&2; exit 1
fi
log "Done"
