#!/usr/bin/env bash
# Refuses a commit if staged changes contain something that looks like a key, token or webhook URL.
# Install once: ln -sf ../../scripts/check-secrets.sh .git/hooks/pre-commit
set -euo pipefail
PAT='discord(app)?\.com/api/webhooks/[0-9]{5,}|ghp_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|gho_[A-Za-z0-9]{10,}|sk-[A-Za-z0-9_-]{20,}|xox[bap]-[A-Za-z0-9-]+|AKIA[0-9A-Z]{16}|BEGIN [A-Z ]*PRIVATE KEY'
if git diff --cached -U0 --no-color | grep -E '^\+' | grep -v '^+++' | LC_ALL=C grep -q -E "$PAT"; then
  echo "✋ Commit blocked: a staged change looks like a secret (webhook URL, token or private key)."
  echo "   Remove it, or put it in your local settings instead of the repository."
  exit 1
fi
