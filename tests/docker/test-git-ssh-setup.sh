#!/usr/bin/env bash
# Integration tests for git-ssh-setup.sh
# Runs inside the Docker container; stubs gum with a sequential response file.

set -e

REPO_ROOT="/repo"
SCRIPT="$REPO_ROOT/post-install/git-ssh-setup.sh"
GUM_STUB="$HOME/bin/gum"
PASS=0
FAIL=0

# --- Stub & fixture helpers ----------------------------------------------

# Write a sequential gum stub: each call returns the next line from ~/.gum_responses
setup_gum_stub() {
  mkdir -p "$HOME/bin"
  cat > "$GUM_STUB" << 'EOF'
#!/usr/bin/env bash
COUNTER="$HOME/.gum_counter"
RESPONSES="$HOME/.gum_responses"
n=$(cat "$COUNTER" 2>/dev/null || echo 0)
sed -n "$((n+1))p" "$RESPONSES"
echo $((n + 1)) > "$COUNTER"
EOF
  chmod +x "$GUM_STUB"
  rm -f "$HOME/.gum_counter"
}

write_responses() { printf '%s\n' "$@" > "$HOME/.gum_responses"; }

cleanup() {
  rm -f "$HOME/.ssh/config" "$HOME/.gitconfig.local"
  rm -f "$HOME/.gitconfig.personal" "$HOME/.gitconfig.work"
  rm -f "$HOME/.ssh/id_ed25519_personal" "$HOME/.ssh/id_ed25519_personal.pub"
  rm -f "$HOME/.ssh/id_ed25519_work"     "$HOME/.ssh/id_ed25519_work.pub"
  rm -f "$HOME/.gum_responses" "$HOME/.gum_counter"
}

# --- Assertions ----------------------------------------------------------

assert_exists() {
  local file="$1" desc="$2"
  if [[ -f "$file" ]]; then
    printf '  \033[32mPASS\033[0m  %s\n' "$desc"; PASS=$((PASS+1))
  else
    printf '  \033[31mFAIL\033[0m  %s\n  file missing: %s\n' "$desc" "$file"; FAIL=$((FAIL+1))
  fi
}

assert_contains() {
  local file="$1" pattern="$2" desc="$3"
  if grep -qF "$pattern" "$file" 2>/dev/null; then
    printf '  \033[32mPASS\033[0m  %s\n' "$desc"; PASS=$((PASS+1))
  else
    printf '  \033[31mFAIL\033[0m  %s\n  pattern not found: [%s]\n' "$desc" "$pattern"; FAIL=$((FAIL+1))
  fi
}

assert_not_contains() {
  local file="$1" pattern="$2" desc="$3"
  if ! grep -qF "$pattern" "$file" 2>/dev/null; then
    printf '  \033[32mPASS\033[0m  %s\n' "$desc"; PASS=$((PASS+1))
  else
    printf '  \033[31mFAIL\033[0m  %s\n  unexpected pattern found: [%s]\n' "$desc" "$pattern"; FAIL=$((FAIL+1))
  fi
}

# Regex variant — use when fixed-string matching is insufficient (e.g. anchored line checks)
assert_not_matches() {
  local file="$1" pattern="$2" desc="$3"
  if ! grep -qE "$pattern" "$file" 2>/dev/null; then
    printf '  \033[32mPASS\033[0m  %s\n' "$desc"; PASS=$((PASS+1))
  else
    printf '  \033[31mFAIL\033[0m  %s\n  unexpected match: [%s]\n' "$desc" "$pattern"; FAIL=$((FAIL+1))
  fi
}

# =========================================================================
# Scenario 1 — single identity
# gum call order:
#   1. choose → identity count
#   2. input  → label
#   3. input  → email
# =========================================================================

echo "Scenario: single identity"
echo

cleanup
setup_gum_stub
write_responses \
  "1" \
  "personal" \
  "test@example.com"

PATH="$HOME/bin:$PATH" bash "$SCRIPT" >/dev/null

assert_exists   "$HOME/.ssh/config"              "~/.ssh/config created"
assert_contains "$HOME/.ssh/config" "Host github.com"                    "plain Host github.com (no alias)"
assert_contains "$HOME/.ssh/config" "IdentityFile"                       "IdentityFile present"
assert_contains "$HOME/.ssh/config" "id_ed25519_personal"                "key named after label"
assert_contains "$HOME/.ssh/config" "IdentitiesOnly yes"                 "IdentitiesOnly set"
assert_not_contains "$HOME/.ssh/config" "Host github.com-"               "no SSH alias created"
assert_exists   "$HOME/.ssh/id_ed25519_personal"                         "private key generated"
assert_exists   "$HOME/.ssh/id_ed25519_personal.pub"                     "public key generated"
assert_exists   "$HOME/.gitconfig.local"                                  "~/.gitconfig.local created"
assert_contains "$HOME/.gitconfig.local" "email = test@example.com"      "email written to .gitconfig.local"
assert_not_contains "$HOME/.gitconfig.local" "includeIf"                  "no includeIf in single-identity config"

echo

# =========================================================================
# Scenario 2 — two identities
# gum call order:
#   1. choose → identity count
#   2. input  → label  (i=0)
#   3. input  → email  (i=0)
#   4. input  → dir    (i=0)
#   5. input  → label  (i=1)
#   6. input  → email  (i=1)
#   7. input  → dir    (i=1)
# =========================================================================

echo "Scenario: two identities"
echo

cleanup
setup_gum_stub
write_responses \
  "2" \
  "personal" \
  "personal@example.com" \
  "~/Dev/personal" \
  "work" \
  "work@example.com" \
  "~/Dev/work"

PATH="$HOME/bin:$PATH" bash "$SCRIPT" >/dev/null

assert_exists   "$HOME/.ssh/config"                                       "~/.ssh/config created"
assert_contains "$HOME/.ssh/config" "Host github.com-personal"           "personal alias in SSH config"
assert_contains "$HOME/.ssh/config" "Host github.com-work"               "work alias in SSH config"
assert_contains "$HOME/.ssh/config" "id_ed25519_personal"                "personal key referenced"
assert_contains "$HOME/.ssh/config" "id_ed25519_work"                    "work key referenced"
assert_contains "$HOME/.ssh/config" "IdentitiesOnly yes"                 "IdentitiesOnly set"
assert_not_matches  "$HOME/.ssh/config" "^Host github\.com$"              "no plain Host github.com"
assert_exists   "$HOME/.ssh/id_ed25519_personal"                          "personal private key generated"
assert_exists   "$HOME/.ssh/id_ed25519_work"                              "work private key generated"
assert_exists   "$HOME/.gitconfig.local"                                   "~/.gitconfig.local created"
assert_contains "$HOME/.gitconfig.local" "includeIf"                      "includeIf blocks present"
assert_contains "$HOME/.gitconfig.local" "Dev/personal"                   "personal dir routed"
assert_contains "$HOME/.gitconfig.local" "Dev/work"                       "work dir routed"
assert_exists   "$HOME/.gitconfig.personal"                               "~/.gitconfig.personal created"
assert_contains "$HOME/.gitconfig.personal" "email = personal@example.com" "personal email set"
assert_exists   "$HOME/.gitconfig.work"                                    "~/.gitconfig.work created"
assert_contains "$HOME/.gitconfig.work" "email = work@example.com"        "work email set"

echo
echo "  $PASS passed, $FAIL failed"
[[ "$FAIL" -eq 0 ]]
