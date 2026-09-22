#!/usr/bin/env bash
# Post-install setup for Hyprland.
# The dotfiles-setup.sh script symlinks the config files; this script
# handles the one thing symlinking can't do: setting the executable bit
# on the monitor setup wizard (git may not preserve it on all systems).

set -e

echo "🔧 Setting up Hyprland..."

SCRIPT="$HOME/.config/hypr/scripts/monitor-setup.sh"

if [[ ! -f "$SCRIPT" ]]; then
  echo "⚠️  Hyprland config not found at $SCRIPT"
  echo "   Make sure dotfiles-setup ran first (it symlinks ~/.config/hypr/)"
  exit 1
fi

chmod +x "$SCRIPT"
echo "  ✅ monitor-setup.sh marked executable"

echo "✅ Hyprland setup complete"
echo "   On first login, a monitor picker will appear automatically."
echo "   To re-run it later: ~/.config/hypr/scripts/monitor-setup.sh --reconfigure"
