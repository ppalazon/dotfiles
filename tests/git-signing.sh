#!/usr/bin/env bash
set -euo pipefail

# Exercises git-check-signed, git-sign-unpushed and the global hooks with a
# throwaway GPG key, a throwaway HOME and local bare remotes.

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
work=$(mktemp -d /tmp/gs.XXXXXX)

cleanup() {
  gpgconf --homedir "$work/gnupg" --kill gpg-agent 2>/dev/null || true
  rm -rf "$work"
}
trap cleanup EXIT

export HOME="$work/home" GNUPGHOME="$work/gnupg" PATH="$root/scripts/bin/sh:$PATH"
export GIT_CONFIG_GLOBAL="$work/gitconfig" GIT_CONFIG_NOSYSTEM=1 GIT_TERMINAL_PROMPT=0
export GIT_EDITOR=false GIT_SEQUENCE_EDITOR=false # fail fast if anything tries to open an editor
mkdir -p "$HOME" "$GNUPGHOME"
chmod 700 "$GNUPGHOME"

gpg --batch --quiet --passphrase '' --quick-generate-key 'Test <test@example.invalid>' ed25519 sign never 2>/dev/null
key=$(gpg --list-secret-keys --with-colons | awk -F: '/^fpr/ { print $10; exit }')
cat >"$GIT_CONFIG_GLOBAL" <<EOF
[user]
  name = Test
  email = test@example.invalid
  signingkey = $key
[init]
  defaultBranch = main
[hook "signed-push"]
  event = pre-push
  command = $root/editors/.config/git/hooks.d/check-signed
EOF

passed=0
pass() { passed=$((passed + 1)); echo "  ✅ $1"; }
fail() { echo "  ❌ $1" >&2; exit 1; }
expect_ok() { local msg=$1; shift; if "$@" >/dev/null 2>&1; then pass "$msg"; else fail "$msg"; fi; }
check() { local msg=$1; shift; if "$@"; then pass "$msg"; else fail "$msg"; fi; }
expect_fail() { local msg=$1; shift; if "$@" >/dev/null 2>&1; then fail "$msg"; else pass "$msg"; fi; }

new_repo() {
  git init -q --bare "$work/$1.git"
  git init -q "$work/$1"
  cd "$work/$1"
  git remote add origin "$work/$1.git"
}
commit_unsigned() { echo "$1" >>file; git add file; git commit -q --no-gpg-sign -m "$1"; }
commit_signed() { echo "$1" >>file; git add file; git commit -q -S -m "$1"; }
subjects() { git log --reverse --format=%s; }
authors() { git log --reverse --format=%an; }
remote_refs() { git ls-remote origin | wc -l; }

echo "== git check-signed / git sign-unpushed"
new_repo a
commit_signed base
git push -q origin main
base=$(git rev-parse HEAD)
commit_unsigned u1
commit_signed s2
commit_unsigned u3
commit_signed s4

expect_fail "check-signed exits 1 when unpushed commits are unsigned" git check-signed
check "--list prints exactly the 2 unsigned hashes" test "$(git check-signed --list | wc -l)" -eq 2
check "--list is oldest first" test "$(git log --format=%s "$(git check-signed --list | head -1)" -1)" = u1

tip=$(git rev-parse HEAD)
tree=$(git rev-parse 'HEAD^{tree}')
subjects_before=$(subjects)
authors_before=$(authors)
expect_ok "--dry-run succeeds" git sign-unpushed --dry-run
check "--dry-run changes nothing" test "$(git rev-parse HEAD)" = "$tip"

expect_ok "sign-unpushed signs the unsigned commits" git sign-unpushed
expect_ok "check-signed passes afterwards" git check-signed
check "subjects and order are preserved" test "$(subjects)" = "$subjects_before"
check "authors are preserved" test "$(authors)" = "$authors_before"
check "tree is identical" test "$(git rev-parse 'HEAD^{tree}')" = "$tree"
check "pushed commit keeps its hash" test "$(git rev-parse "$base")" = "$(git rev-parse origin/main)"
new_tip=$(git rev-parse HEAD)
expect_ok "second run is a no-op" git sign-unpushed
check "no-op leaves HEAD alone" test "$(git rev-parse HEAD)" = "$new_tip"

echo "== refusals"
commit_unsigned dirty-case
echo local >>file
tip=$(git rev-parse HEAD)
expect_fail "refuses a dirty tracked tree" git sign-unpushed
git checkout -q -- file
check "refusal leaves HEAD alone" test "$(git rev-parse HEAD)" = "$tip"

git config user.signingkey DEADBEEFDEADBEEF
expect_fail "signing failure is reported" git sign-unpushed
check "failed signing restores the branch" test "$(git rev-parse HEAD)" = "$tip"
check "no rebase left in progress" test ! -e .git/rebase-merge -a ! -e .git/rebase-apply
git config --unset user.signingkey

marker="$work/marker-gpg"
printf '#!/bin/sh\ntouch %s\nexit 1\n' "$marker" >"$work/evil-gpg"
chmod +x "$work/evil-gpg"
git config gpg.program "$work/evil-gpg"
expect_fail "check-signed refuses a repo-local gpg.program" git check-signed
expect_fail "sign-unpushed refuses a repo-local gpg.program" git sign-unpushed
check "the repo-local gpg.program never ran" test ! -e "$marker"
git config --unset gpg.program
git sign-unpushed >/dev/null

new_repo b
commit_signed base
git push -q origin main
git switch -q -c side
echo side >side-file
git add side-file
git commit -q -S -m side
git switch -q main
commit_unsigned main-work
git merge -q --no-ff --no-gpg-sign side -m merge-side
tip=$(git rev-parse HEAD)
expect_fail "refuses merge commits in the rewritten range" git sign-unpushed
check "merge refusal leaves HEAD alone" test "$(git rev-parse HEAD)" = "$tip"

echo "== global hooks"
new_repo c
commit_signed base
git push -q origin main
refs_before=$(remote_refs)
git switch -q -c feature
commit_unsigned unsigned-work
expect_fail "pre-push blocks an unsigned new branch" git push origin feature
check "blocked push sent nothing" test "$(remote_refs)" -eq "$refs_before"
git sign-unpushed >/dev/null
expect_ok "pre-push allows the signed new branch" git push origin feature
check "signed push reached the remote" test "$(remote_refs)" -eq "$((refs_before + 1))"
commit_unsigned more-unsigned
expect_fail "pre-push blocks an unsigned update" git push origin feature
git sign-unpushed >/dev/null
expect_ok "pre-push allows the signed update" git push origin feature
expect_ok "pre-push allows deleting a remote branch" git push origin :feature

printf '#!/bin/sh\ncat >/dev/null\ntouch %s\nexit 0\n' "$work/marker-repo-pre-push" >.git/hooks/pre-push
chmod +x .git/hooks/pre-push
commit_signed hooked
expect_ok "push passes through to a succeeding repo pre-push" git push origin HEAD:refs/heads/hooked
check "the repo's own pre-push ran" test -e "$work/marker-repo-pre-push"
printf '#!/bin/sh\ncat >/dev/null\nexit 1\n' >.git/hooks/pre-push
commit_signed hooked-again
expect_fail "a failing repo pre-push still blocks the push" git push origin HEAD:refs/heads/hooked-again
rm .git/hooks/pre-push

printf '#!/bin/sh\ntouch %s\nexit 0\n' "$work/marker-repo-pre-commit" >.git/hooks/pre-commit
chmod +x .git/hooks/pre-commit
commit_signed via-chain
check "the repo's own pre-commit runs" test -e "$work/marker-repo-pre-commit"
printf '#!/bin/sh\nexit 1\n' >.git/hooks/pre-commit
echo blocked >>file
git add file
expect_fail "a failing repo pre-commit still blocks the commit" git commit -q -S -m blocked

echo "$passed checks passed"
