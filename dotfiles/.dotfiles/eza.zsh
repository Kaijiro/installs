# eza — modern ls replacement with Nerd Font icons
# Requires: eza (pacman) + a Nerd Font in the terminal

if command -v eza &>/dev/null; then
  alias ls="eza --icons --group-directories-first"
  alias ll="eza --icons --group-directories-first -la --git"
fi
