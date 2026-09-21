#!/usr/bin/env bash
# Interactive Git SSH identity setup.
# Single identity  → classic Host github.com entry + ~/.gitconfig.local
# Multiple identities → per-account SSH aliases + gitconfig includeIf per dir

set -e

echo "🔑 Setting up Git SSH identities..."
echo ""

SSH_DIR="$HOME/.ssh"
mkdir -p "$SSH_DIR"
chmod 700 "$SSH_DIR"

# Detect OS for SSH agent persistence (macOS Keychain vs generic)
case "$(uname -s)" in
  Darwin) IS_MACOS=true ;;
  *)      IS_MACOS=false ;;
esac

# --- Helpers -------------------------------------------------------------

prompt_text() {
  local label="$1" placeholder="$2"
  gum input --prompt "$label: " --placeholder "$placeholder"
}

prompt_confirm() {
  gum confirm "$1"
}

generate_key() {
  local key_path="$1" email="$2" label="$3"
  if [[ -f "$key_path" ]]; then
    echo "  ✓ Key already exists at $key_path — reusing"
    return
  fi
  echo "  🔐 Generating SSH key for $label..."
  ssh-keygen -t ed25519 -C "$email" -f "$key_path" -N ""
  echo "  ✅ Key generated: ${key_path}.pub"
}

append_ssh_block() {
  local ssh_config="$1"
  shift
  printf '\n%s\n' "$@" >> "$ssh_config"
}

# --- Collect identities --------------------------------------------------

echo "How many Git identities do you want to configure?"
echo "(e.g. 1 = personal only, 2 = personal + work)"
echo ""

IDENTITY_COUNT=$(gum choose "1" "2" "3")

identities_label=()
identities_email=()
identities_dir=()    # working directory root per identity (multi only)
identities_host=()   # SSH Host alias (multi only; for single = github.com)

for (( i=1; i<=IDENTITY_COUNT; i++ )); do
  echo ""
  echo "─── Identity $i of $IDENTITY_COUNT ─────────────────────────"

  label=$(prompt_text "  Label (e.g. personal, work)" "personal")
  echo "  💡 Tip: use your GitHub noreply address to keep your real email private"
  echo "     Find it at: github.com → Settings → Emails → 'Keep my email address private'"
  echo "     Format: ID+handle@users.noreply.github.com"
  email=$(prompt_text "  Git email for $label" "ID+handle@users.noreply.github.com")

  if [[ $IDENTITY_COUNT -gt 1 ]]; then
    dir=$(prompt_text "  Working directory root for $label repos" "~/Dev/$label")
    # Expand ~ manually — shell won't do it for a variable assignment
    dir="${dir/#\~/$HOME}"
    identities_dir+=("$dir")
    identities_host+=("github.com-$label")
  fi

  identities_label+=("$label")
  identities_email+=("$email")
done

# --- Generate SSH keys ---------------------------------------------------

echo ""
echo "🔐 Generating SSH keys..."

for (( i=0; i<IDENTITY_COUNT; i++ )); do
  label="${identities_label[$i]}"
  email="${identities_email[$i]}"
  key_path="$SSH_DIR/id_ed25519_${label}"
  generate_key "$key_path" "$email" "$label"
done

# --- Write ~/.ssh/config -------------------------------------------------

SSH_CONFIG="$SSH_DIR/config"

# Back up existing config if not already ours
if [[ -f "$SSH_CONFIG" ]] && ! grep -q "# Managed by git-ssh-setup" "$SSH_CONFIG" 2>/dev/null; then
  cp "$SSH_CONFIG" "${SSH_CONFIG}.bak.$(date +%Y%m%d_%H%M%S)"
  echo "  📦 Existing ~/.ssh/config backed up"
fi

# Write fresh config
cat > "$SSH_CONFIG" <<'HEADER'
# Managed by git-ssh-setup
# DO NOT edit the header line above — it prevents re-runs from double-backing up.

HEADER

chmod 600 "$SSH_CONFIG"

macos_extras=""
if $IS_MACOS; then
  macos_extras="    UseKeychain yes
    AddKeysToAgent yes"
fi

if [[ $IDENTITY_COUNT -eq 1 ]]; then
  label="${identities_label[0]}"
  key_path="$SSH_DIR/id_ed25519_${label}"
  {
    echo "Host github.com"
    echo "    HostName github.com"
    echo "    User git"
    echo "    IdentityFile $key_path"
    echo "    IdentitiesOnly yes"
    [[ -n "$macos_extras" ]] && echo "$macos_extras"
  } >> "$SSH_CONFIG"
else
  for (( i=0; i<IDENTITY_COUNT; i++ )); do
    label="${identities_label[$i]}"
    host="${identities_host[$i]}"
    key_path="$SSH_DIR/id_ed25519_${label}"
    {
      echo "# $label"
      echo "Host $host"
      echo "    HostName github.com"
      echo "    User git"
      echo "    IdentityFile $key_path"
      echo "    IdentitiesOnly yes"
      [[ -n "$macos_extras" ]] && echo "$macos_extras"
      echo ""
    } >> "$SSH_CONFIG"
  done
fi

echo "  ✅ ~/.ssh/config written"

# --- Write gitconfig identity files --------------------------------------

echo ""
echo "📝 Writing Git identity configuration..."

if [[ $IDENTITY_COUNT -eq 1 ]]; then
  # Single identity: ~/.gitconfig.local just sets the email.
  # ~/.gitconfig already has [include] path = ~/.gitconfig.local
  label="${identities_label[0]}"
  email="${identities_email[0]}"
  cat > "$HOME/.gitconfig.local" <<EOF
[user]
    email = $email
EOF
  echo "  ✅ ~/.gitconfig.local written (email: $email)"
else
  # Multiple identities: ~/.gitconfig.local holds the includeIf routing.
  # Per-identity files hold the email for that context.
  local_config="$HOME/.gitconfig.local"
  : > "$local_config"  # truncate

  for (( i=0; i<IDENTITY_COUNT; i++ )); do
    label="${identities_label[$i]}"
    email="${identities_email[$i]}"
    dir="${identities_dir[$i]}"
    config_file="$HOME/.gitconfig.${label}"

    mkdir -p "$dir"
    cat > "$config_file" <<EOF
[user]
    email = $email
EOF

    # Append includeIf block to .gitconfig.local — trailing slash is required
    # by git to match the directory and all repos underneath it.
    cat >> "$local_config" <<EOF
[includeIf "gitdir:${dir}/"]
    path = $config_file

EOF
    echo "  ✅ ~/.gitconfig.${label} written, routing gitdir:${dir}/"
  done
  echo "  ✅ ~/.gitconfig.local written with includeIf blocks"
fi

# --- Print public keys for GitHub upload ---------------------------------

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "📋 Add these public keys to your GitHub account(s):"
echo "   github.com → Settings → SSH and GPG keys → New SSH key"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""

for (( i=0; i<IDENTITY_COUNT; i++ )); do
  label="${identities_label[$i]}"
  pub_key="$SSH_DIR/id_ed25519_${label}.pub"
  echo "  ── $label ──"
  cat "$pub_key"
  echo ""
done

if [[ $IDENTITY_COUNT -gt 1 ]]; then
  echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  echo "🔗 Clone repos using the SSH alias, not github.com:"
  for (( i=0; i<IDENTITY_COUNT; i++ )); do
    label="${identities_label[$i]}"
    host="${identities_host[$i]}"
    dir="${identities_dir[$i]}"
    echo "   $label → git clone git@${host}:<user>/<repo>.git  (put repos under $dir/)"
  done
fi

echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""
echo "✅ Git SSH setup complete"
