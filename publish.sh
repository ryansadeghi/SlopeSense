#!/bin/bash
# Run from the original extracted folder before configuring signing.
set -euo pipefail
cd "$(dirname "$0")"
command -v gh >/dev/null || { echo "Install GitHub CLI with brew install gh"; exit 1; }
gh auth status --hostname github.com >/dev/null
owner=$(gh api --hostname github.com user --jq .login)
number=$(gh api --hostname github.com user --jq .id)
repo="$owner/SlopeSense"
if [[ ! -d .git ]]; then
  if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then echo "Move outside the other repository first."; exit 1; fi
  git init -b main
fi
if git rev-parse --verify HEAD >/dev/null 2>&1 || [[ -n $(git remote) ]] || [[ -n $(git ls-files) ]]; then
  echo "Use only for a fresh copy. See README for resuming an upload."; exit 1
fi
git config --local user.name "$owner"
git config --local user.email "$number+$owner@users.noreply.github.com"
git config --local core.hooksPath .githooks
git add -- .github/workflows/tests.yml .githooks/pre-commit .gitignore README.md SlopeSense.swift SlopeSense.xcodeproj/project.pbxproj SkiRenew.command renew.py test_renew.py publish.sh protection.json
/usr/bin/python3 -B -m unittest -q
git --no-pager diff --cached --stat
echo "Review the staged files with git diff --cached in another terminal if needed."
echo "This will publish the listed files PUBLICLY at https://github.com/$repo"
read -r -p "Type the full owner/repo shown above to publish: " confirm
if [[ "$confirm" != "$repo" ]]; then git rm -q --cached -r -- .; echo "Cancelled."; exit 1; fi
git commit -m "Start SlopeSense with a native installation and data retention test"
gh repo create "$repo" --public --source=. --remote=origin --description "iPhone ski tracker in development. Currently testing installation and local data retention."
git push -u origin main
echo "Code is public. Applying branch protection now."
gh api --hostname github.com --method PUT "repos/$repo/branches/main/protection" --input protection.json --silent
gh api --hostname github.com "repos/$repo/branches/main/protection" --jq '{adminRules:.enforce_admins.enabled, pullRequests:(.required_pull_request_reviews!=null), requiredChecks:.required_status_checks.contexts, forcePush:.allow_force_pushes.enabled, deletion:.allow_deletions.enabled}'
