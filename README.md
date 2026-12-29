# SlopeSense

An iPhone ski tracker in development. This first prototype tests installation, signing and local data retention. The SwiftUI screen saves a counter. GPS tracking, resort maps and backup are not implemented.

## 1. Publish your own fresh copy

For the original owner using the starter ZIP only. If you cloned an existing repository skip this section. Use a folder outside other Git repositories and outside iCloud, Downloads, Documents and Desktop so background jobs have a stable location. Keep only one active copy.

Extract SlopeSense into ~/Developer. Before opening Xcode or adding personal files, run these in Terminal on your Mac with Homebrew installed.

```sh
cd ~/Developer/SlopeSense
brew install gh
gh auth login --hostname github.com --git-protocol https --web --scopes workflow
gh auth setup-git --hostname github.com
bash publish.sh
```

Authenticate in GitHub's own browser window. Do not paste credentials into chat. The script uses the signed-in personal account, configures a repository-local GitHub username and no-reply email, and stages only the starter files. Review the list. To continue type the exact owner/repo shown. It creates a public SlopeSense repo, pushes main and then requests branch protection. Anyone can copy public code. Keep the account protected with two-factor authentication.

A successful configuration prints adminRules and pullRequests true, requiredChecks including Renewal tests, forcePush and deletion false. Verify under Settings → Branches. Allow Actions to run the included workflow. The checks cover simulated renewal logic only. They do not compile iOS or prove real renewal. The rules require a pull request and passing checks, with zero approving reviews for a solo maintainer. Do not add write collaborators unless you trust them to merge. Repository owners can change these rules.

If creation fails because a repository already exists, stop and inspect its contents. Never force-push. If the initial upload succeeded but protection failed, confirm the remote with git remote -v and, for your newly created repository only, retry using the following. This PUT replaces any protection rule for main.

```sh
gh api --method PUT 'repos/{owner}/{repo}/branches/main/protection' --input protection.json --silent
gh api 'repos/{owner}/{repo}/branches/main/protection'
```

## 2. Install on your own iPhone

Use a Mac with full Xcode selected and an iPhone running iOS 16 or later. Connect your unlocked iPhone by cable and trust your Mac. In Xcode settings add your Apple Account. Open SlopeSense.xcodeproj. Click the blue project, then the SlopeSense target → Signing & Capabilities. Choose your Personal Team for all configurations, keep automatic signing on, and give the bundle a unique identifier. Keep this identifier and team unchanged for later tests. Leave your local signing edits to project.pbxproj unstaged.

Select the physical iPhone and press Command-R. Enable Developer Mode if prompted, restart and confirm. If iOS asks you to trust your developer profile, verify the account under Settings → General → VPN & Device Management. Increase the count to 15, then stop debugging. Copy the hardware identifier from Xcode’s Devices and Simulators window. Keep it private.

Double-click SkiRenew.command and choose 2, or run `/usr/bin/python3 renew.py install` from this folder. Enter the hardware identifier locally. The command installs a signed Release build even if its expiration date has not changed. Reopen SlopeSense. The count should still be 15. Never delete the app to refresh it. Deletion can erase the counter.

## 3. Test expiry separately

Run `/usr/bin/python3 renew.py status`. This displays the last recorded package expiry, not a live reading from your iPhone. The manual reinstall alone cannot prove renewal. Option 3 checks now. Option 4 optionally enables a launchd job at login and roughly every six hours. Option 6 shows the log. Option 5 disables scheduling before you move or delete the folder. If you previously enabled SkiCheck’s schedule, disable it using that original folder too.

Within three days of expiry, the helper asks Xcode to build and sign. Xcode may reuse a profile. In that case the automatic path skips reinstalling. A later recorded expiry and a successful launch after the original date are the real test. Keep the Mac awake, signed in and able to reach the paired phone. Wireless deployment needs separate testing. Apple controls issuance. There is no guarantee of continuous availability. Do not run unattended installs while changing branches or testing untrusted code.

## 4. Send future updates

Use one branch per change. Include only the intended files. The example changes SlopeSense.swift.

```sh
git switch main
git pull --ff-only origin main
git switch -c improve-counter
# Edit the file, then test locally.
/usr/bin/python3 -B -m unittest -v
git add -- SlopeSense.swift
git diff --cached
git commit -m "Improve the counter screen"
git push -u origin HEAD
gh pr create --base main --fill --web
```

Review and merge on GitHub after checks pass. Then switch to main and pull again. For more edits to the same open PR, commit on that branch and run git push. There is no automatic upload on save. Use a new branch name for each new PR.

## Privacy and local checks

A fresh clone can enable the optional reviewed hook with `git config --local core.hooksPath .githooks`. It checks some common identifiers and secrets. It cannot detect everything. Review the entire staged diff, including new files. Keep real ski routes, screenshots, account details, device IDs, signing files and credentials out of public commits and issues. Use synthetic data in tests.

The helper uses Xcode for Apple authentication. The hidden .local folder contains build products, device and signing identifiers, expiry and logs. The app uses local preferences and makes no network requests. Device backups can include the counter. This prototype has no independent backup feature.
