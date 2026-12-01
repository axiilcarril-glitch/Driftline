#!/usr/bin/env bash
# Blocks secrets and unexpected links.
#   (no args)  pre-commit mode: checks the staged changes (installed as .git/hooks/pre-commit)
#   --all      checks every tracked file and the whole git history
# Install once: ln -sf ../../scripts/check-secrets.sh .git/hooks/pre-commit
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

SECRET='discord(app)?\.com/api/webhooks/[0-9]{5,}|ghp_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|gh[ousr]_[A-Za-z0-9]{20,}|sk-[A-Za-z0-9_-]{20,}|sk-ant-[A-Za-z0-9_-]{10,}|xox[bap]-[A-Za-z0-9-]+|AKIA[0-9A-Z]{16}|AIza[0-9A-Za-z_-]{35}|BEGIN [A-Z ]*PRIVATE KEY|password[[:space:]]*[:=][[:space:]]*["'"'"'][^"'"'"']{6,}'
# Hosts a link may point to. Anything else must be added here on purpose.
ALLOWED='^(github\.com|api\.github\.com|discord\.com|discordapp\.com|ptb\.discord\.com|canary\.discord\.com|www\.apple\.com|apple\.com|example\.com|roblox\.com|www\.roblox\.com)$'

check_text() {   # stdin: text to check; $1: label
  local text; text=$(cat)
  local bad=0
  if printf '%s' "$text" | LC_ALL=C grep -q -E "$SECRET"; then
    echo "✋ $1: something that looks like a key, token, password or webhook URL:"
    printf '%s' "$text" | LC_ALL=C grep -n -o -E "$SECRET" | sed -E 's/(.{12}).*/\1…  (hidden)/' | head -5
    bad=1
  fi
  local hosts
  hosts=$(printf '%s' "$text" | LC_ALL=C grep -o -E 'https?://[A-Za-z0-9.-]+' | sed -E 's#https?://##' | sort -u || true)
  for h in $hosts; do
    if ! printf '%s' "$h" | grep -q -E "$ALLOWED"; then echo "✋ $1: link to an unexpected site: $h"; bad=1; fi
  done
  return $bad
}

if [[ "${1:-}" == "--all" ]]; then
  status=0
  git ls-files -z | xargs -0 grep -I -h "" 2>/dev/null | check_text "tracked files" || status=1
  git log -p --all --no-color | check_text "git history" || status=1
  [[ $status -eq 0 ]] && echo "✅ No secrets and no unexpected links in files or history."
  exit $status
fi

git diff --cached -U0 --no-color | grep -E '^\+' | grep -v '^+++' | check_text "staged changes" || {
  echo "   Commit blocked. Remove it, or keep it in your local settings instead of the repository."
  exit 1
}
