#!/usr/bin/env bash
# Puts the work PC's Sway look on the home PC (CachyOS).
# Run as your normal user, NOT with sudo:  bash setup-home.sh
set -euo pipefail

repo="https://github.com/jackie-cloudist/sway-settings.git"
src="$HOME/sway-settings"
conf="$HOME/.config/sway/config"
bar="$HOME/.config/waybar/bar.jsonc"
apps=(sway waybar mako swaylock foot)

if [ "$(id -u)" -eq 0 ]; then echo "Run this without sudo."; exit 1; fi

echo "== 1/5 Installing programs"
sudo pacman -S --needed git sway swaybg waybar mako foot fuzzel swayosd grim slurp \
  wl-clipboard nautilus gnome-keyring pavucontrol python ttf-arimo-nerd
# Your lock screen uses blur and a clock, which only swaylock-effects has
if ! swaylock --help 2>&1 | grep -q -- --screenshots; then
  if pacman -Si swaylock-effects >/dev/null 2>&1; then
    sudo pacman -S swaylock-effects || true
  fi
  command -v swaylock >/dev/null || sudo pacman -S --needed swaylock
fi

echo "== 2/5 Downloading your settings"
if [ -d "$src/.git" ]; then git -C "$src" pull --ff-only; else git clone "$repo" "$src"; fi

echo "== 3/5 Backing up current settings"
backup="$HOME/sway-backup-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$backup"
for d in "${apps[@]}"; do
  if [ -e "$HOME/.config/$d" ]; then cp -r "$HOME/.config/$d" "$backup/"; fi
done
echo "   Saved in $backup"

echo "== 4/5 Copying the new settings"
cp -r "$src/files/." "$HOME/"
chmod +x "$HOME"/.local/bin/{mic-mute,screenshot-region}

echo "== 5/5 Adapting them to this PC"
# The username differs between the PCs
for d in "${apps[@]}"; do
  find "$HOME/.config/$d" -type f -exec sed -i "s|/home/jackie/|$HOME/|g" {} +
done
# Start the bar directly, drop work monitor profiles and the work screen mode
sed -i \
  -e 's|systemctl --user start waybar|waybar|' \
  -e 's|systemctl --user start swayosd-server|swayosd-server|' \
  -e '/kanshi/d' \
  -e '/^output eDP-1 /d' "$conf"
# App menu: wayland-menu is only on the work PC
if ! command -v wayland-menu >/dev/null && [ ! -e "$HOME/.local/bin/wayland-menu" ]; then
  sed -i 's|^set \$menu wayland-menu|set $menu fuzzel|' "$conf"
fi
# Plain swaylock refuses the blur/clock options, so remove them if needed
if ! swaylock --help 2>&1 | grep -q -- --screenshots; then
  echo "   No swaylock-effects: using a plain black lock screen"
  sed -i -E \
    -e '/^ +--(screenshots|clock|indicator|effect-(scale|blur|vignette) [^ ]+) \\$/d' \
    -e 's/--effect-compose "color=000000aa"/--color 000000/' "$conf"
fi
# Bar: no work VPN here, and no temperature without its script
sed -i '/^ *"network#vpn",$/d' "$bar"
if [ ! -e "$HOME/.local/bin/waybar-temperature" ]; then
  sed -i '/^ *"custom\/temperature",$/d' "$bar"
fi
# Bar: the power menu file may be missing on Arch, so bring our own
cat > "$HOME/.config/waybar/power_menu.xml" <<'XML'
<?xml version="1.0" encoding="UTF-8"?>
<interface>
  <object class="GtkMenu" id="menu">
    <child><object class="GtkMenuItem" id="suspend"><property name="label">Suspend</property></object></child>
    <child><object class="GtkMenuItem" id="hibernate"><property name="label">Hibernate</property></object></child>
    <child><object class="GtkMenuItem" id="shutdown"><property name="label">Shutdown</property></object></child>
    <child><object class="GtkMenuItem" id="reboot"><property name="label">Reboot</property></object></child>
  </object>
</interface>
XML
sed -i "s|/usr/share/waybar/custom_modules/power_menu.xml|$HOME/.config/waybar/power_menu.xml|" "$bar"

cat >> "$conf" <<'CONF'

# --- Home PC ---
output eDP-1 scale 1
bindsym $mod+g exec sh -c 'cd ~/Games/wow && prime-run wine Wow.exe'
CONF

echo
echo "Checking the config:"
if sway --unsupported-gpu -C; then
  echo "No errors found. Log out and in again."
else
  echo "Sway found errors (see above). To undo: cp -r $backup/. ~/.config/"
fi
