#!/usr/bin/env bash
# Builds an encrypted workstation archive: dotfiles, credentials, env secrets and the Vivaldi export.
# Best-effort: a missing source is reported as a warning and left out, the rest is still archived.
# The archive contains secrets. Keep it out of git (see .gitignore) and never publish it.
# restore.sh is generated into the archive below; it is not a file of this repository.
set -euo pipefail
shopt -s nullglob

REPO_DIR="$(cd "$(dirname "$0")" && pwd)"
OUT="$REPO_DIR/transfert_archive.tar.gz.enc"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
umask 077

warn() { echo "WARN: $*" >&2; }

# copy_if SRC DEST_DIR: copy SRC into DEST_DIR (symlinks dereferenced, modes kept), or warn and skip
copy_if() {
  if [ -e "$1" ]; then
    mkdir -p "$2"
    cp -RpL "$1" "$2/"
  else
    warn "$1 not found, skipped"
  fi
}

mkdir -p "$STAGE/home"

# Credentials and dotfiles, stored relative to $HOME.
# Not archived on purpose: ~/.ssh and ~/.gitconfig. The new machine generates its own SSH keys and
# identities (git-ssh-setup), and dotfiles/.gitconfig owns ~/.gitconfig there.
for p in .aws .npmrc .yarnrc.yml; do
  copy_if "$HOME/$p" "$STAGE/home"
done
# API keys and env secrets loaded by the kaiji-conf dotfile
copy_if "$HOME/kaiji-conf" "$STAGE/home"

# Vivaldi speed dials and extensions, imported on the new machine by post-install/vivaldi-import.sh
if ! bash "$REPO_DIR/vivaldi-export.sh" "$STAGE/vivaldi-export.json" >&2; then
  warn "Vivaldi export skipped, no profile found (not installed or never launched)"
fi

cat > "$STAGE/restore.sh" <<'RESTORE'
#!/usr/bin/env bash
# Puts the archive contents in place on this machine. Best-effort: anything missing from the archive
# is skipped with a warning. Real failures still fail the run.
# Existing files are moved to a timestamped backup folder first, never overwritten.
set -euo pipefail
# dotglob: the home/ loop must include the non-dot kaiji-conf directory. nullglob: empty globs expand to nothing.
shopt -s dotglob nullglob

SRC="$(cd "$(dirname "$0")" && pwd)"
BACKUP="$HOME/.transfer-backup-$(date +%Y%m%d-%H%M%S)"

die()  { echo "ERROR: $*" >&2; exit 1; }
warn() { echo "WARN:  $*" >&2; }
log()  { echo "==> $*"; }

# Refused before anything is moved: the archive itself is wrong, not a missing piece
for forbidden in .ssh .gitconfig; do
  [ -e "$SRC/home/$forbidden" ] && die "the archive contains $forbidden, which must not be restored: rebuild it with create_archive.sh"
done

# place SRC DEST: copy SRC to DEST, keeping modes; move any existing DEST to the backup first
place() {
  local src="$1" dest="$2" rel
  if [ -e "$dest" ] || [ -L "$dest" ]; then
    rel="${dest#"$HOME"/}"
    mkdir -p "$BACKUP/$(dirname "$rel")"
    mv "$dest" "$BACKUP/$rel"
  fi
  mkdir -p "$(dirname "$dest")"
  cp -Rp "$src" "$dest"
}

# place_if SRC DEST: place only when the archive contains SRC
place_if() {
  if [ -e "$1" ]; then
    place "$1" "$2"
  else
    warn "not in the archive, skipped: ${1#"$SRC"/}"
  fi
}

log "Restoring dotfiles and credentials"
for item in "$SRC"/home/*; do
  place "$item" "$HOME/$(basename "$item")"
done

if [ -f "$SRC/vivaldi-export.json" ]; then
  log "Placing the Vivaldi export"
  place "$SRC/vivaldi-export.json" "$HOME/vivaldi-export.json"
  echo "     Import it from the repo: post-install/vivaldi-import.sh ~/vivaldi-export.json" >&2
fi

log "Done. Previous files, if any, are in $BACKUP"
RESTORE
chmod 700 "$STAGE/restore.sh"

tar -C "$STAGE" -czf - . \
  | openssl enc -aes-256-cbc -pbkdf2 -iter 600000 -salt -out "$OUT"

echo "Archive written to $OUT"
echo "Restore on the new machine:"
echo '  d="$(mktemp -d)" && openssl enc -d -aes-256-cbc -pbkdf2 -iter 600000 -in transfert_archive.tar.gz.enc | tar -xz -C "$d" && "$d/restore.sh"'
