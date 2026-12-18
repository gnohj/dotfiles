# macOS Manual Setup Guide

This document covers macOS settings that **cannot be automated** through nix-darwin due to TCC (Transparency, Consent, and Control) security restrictions or lack of API support.

## ⚠️ Prerequisites

**This setup requires:**

- ✅ **Administrator/sudo access** - Required for installing Nix, nix-darwin, and granting TCC permissions
- ✅ **Personal macOS device** - You have full control over system settings
- ✅ **SIP enabled** - No System Integrity Protection disabling needed (all apps work with SIP on)

**NOT compatible with:**

- ❌ Corporate/company-issued Macs with MDM (Mobile Device Management)
- ❌ Restricted environments where you lack admin privileges
- ❌ Macs where IT policies block third-party app installations
- ❌ Environments where TCC permission granting is restricted

**Note:** If you don't have admin access, you cannot install Nix, Homebrew, or grant the necessary security permissions. This setup is designed for personal devices only.

## Table of Contents

- [Why These Cannot Be Automated](#why-these-cannot-be-automated)
- [Privacy & Security Permissions (TCC)](#privacy--security-permissions-tcc)
  - [Accessibility](#accessibility)
  - [Full Disk Access](#full-disk-access)
  - [Input Monitoring](#input-monitoring)
  - [Screen Recording](#screen-recording)
  - [Automation](#automation)
  - [App Management](#app-management)
- [Trackpad Gestures](#trackpad-gestures)
- [Lock Screen UI](#lock-screen-ui)
- [Touch ID](#touch-id)
- [Other Settings](#other-settings)

---

## Why These Cannot Be Automated

### TCC (Privacy & Security) Permissions

**Cannot be scripted** because:

- Apple's security design requires user consent
- TCC database is protected by SIP (System Integrity Protection)
- No supported macOS API for programmatic permission grants
- `tccutil` only supports `reset` (removing), not granting permissions

**The ONLY automation path**: MDM (Mobile Device Management) with PPPC profiles in enterprise environments

### Gesture Settings

**Cannot be scripted** because:

- Not exposed through `defaults` API
- No nix-darwin module support
- Stored in complex preference domains

---

## Privacy & Security Permissions (TCC)

**Location**: System Settings → Privacy & Security

### Accessibility

**Path**: System Settings → Privacy & Security → Accessibility

These apps need to control your computer:

- ✅ AEServer
- ✅ rift (tiling window manager; after granting, run `rift service restart`)
- ✅ BetterDisplay (display management)
- ✅ Ghostty (terminal emulator)
- ✅ Homerow (keyboard navigation)
- ✅ kanata (keyboard remapper)
- ✅ kitty (terminal emulator)
- ✅ Logi Options+ (Logitech device manager)
- ✅ LogiPluginService (Logitech plugin)
- ✅ Mouseless (mouse-free navigation)
- ✅ Tinycast Beta (launcher; snippet expansion and window actions)
- ✅ sketchybar (status bar)
- ✅ skhd (hotkey daemon)

**How to grant**:

1. Open System Settings → Privacy & Security → Accessibility
2. Click the lock icon and authenticate
3. Click the "+" button
4. Navigate to the app location (usually `/Applications` or `/usr/local/bin`)
5. Select the app and click "Open"
6. Toggle the switch to enable

---

### Full Disk Access

**Path**: System Settings → Privacy & Security → Full Disk Access

Terminal emulators need this for shell integration and file system operations:

- ✅ Ghostty
- ✅ kitty

**How to grant**:

1. Open System Settings → Privacy & Security → Full Disk Access
2. Click the lock icon and authenticate
3. Click the "+" button
4. Navigate to `/Applications`
5. Select the terminal app and click "Open"
6. Toggle the switch to enable

---

### Input Monitoring

**Path**: System Settings → Privacy & Security → Input Monitoring

These apps need to monitor keyboard/mouse input:

- ✅ kanata (the Nix store binary the daemon runs, see below) - keyboard remapper

> **Note**: kanata routes its output through the Karabiner-DriverKit-VirtualHIDDevice daemon (v6.2.0), installed automatically by `run_onchange_after_karabiner-driverkit.sh.tmpl` and run via launchd. Karabiner-Elements itself is **not** installed - it ships an incompatible driver that fights kanata for the keyboard.

**How to grant**:

1. Open System Settings → Privacy & Security → Input Monitoring
2. Click the "+" button
3. Press **Cmd+Shift+G** and type the path printed by `grep -o '/nix/store/[^ <]*/bin/kanata' /Library/LaunchDaemons/org.nixos.kanata.plist`
4. Select the binary and click "Open"
5. Toggle the switch to enable

> **Warning**: The kanata path changes when the `nixpkgs-kanata` pin in `dot_nix/flake.nix` moves, and macOS then needs Input Monitoring and Accessibility granted again. After the rebuild, remove the old kanata entry from both lists, add the new path, then run:
>
> ```bash
> sudo launchctl kickstart -k system/org.nixos.kanata
> ```
>
> Edits to `dot_nix/nix-darwin/kanata/macos.kbd` take effect at the next `darwin-rebuild`.

---

### Screen Recording

**Path**: System Settings → Privacy & Security → Screen Recording

These apps need to capture screen content:

- ✅ iStat Menus (system monitor)

**How to grant**:

1. Open System Settings → Privacy & Security → Screen Recording
2. Click the lock icon and authenticate
3. Click the "+" button
4. Navigate to the app location
5. Select the app and click "Open"
6. Toggle the switch to enable

---

### Automation

**Path**: System Settings → Privacy & Security → Automation

Apps that need to control other applications:

#### Ghostty

- ✅ Brave Browser
- ✅ Google Chrome
- ✅ Spotify
- ✅ System Events

#### kitty

- ✅ System Events

#### osascript

- ✅ Finder (for AppleScript automation)

#### sketchybar

- ✅ Spotify (status bar music integration)

#### skhd

- ✅ System Events (hotkey system control)

#### VLC

- ✅ Spotify (media player integration)

### App Management

**Path**: System Settings → Privacy & Security → App Management

Apps that can update or delete other applications:

- ✅ System Events

**How to grant**:

1. Open System Settings → Privacy & Security → App Management
2. Toggle the switch for each app

---

## Trackpad Gestures

**Path**: System Settings → Trackpad → More Gestures

The following gestures from your screenshots **cannot be automated**:

### Your Current Configuration

- ❌ **Swipe between pages**: Off
- ❌ **Swipe between full-screen applications**: Swipe Left or Right with Three Fingers
- ❌ **Notification Center**: Swipe left from the right edge with two fingers - **Enabled**
- ❌ **Mission Control**: Swipe Up with Three Fingers - **Enabled**
- ❌ **App Exposé**: Off
- ❌ **Launchpad**: Pinch with thumb and three fingers - **Enabled**
- ❌ **Show Desktop**: Spread with thumb and three fingers - **Enabled**

**How to configure**:

1. Open System Settings → Trackpad
2. Click "More Gestures" tab
3. Configure each gesture according to your preferences above

**Note**: The "Point & Click" and "Scroll & Zoom" tabs are mostly automated via nix-darwin (see `system-settings.nix`).

---

## Lock Screen UI

**Path**: System Settings → Lock Screen

The following UI settings **cannot be automated**:

- ❌ **Show large clock**: On Lock Screen (your setting)
- ❌ **Show 24-hour time**: Off (your setting)
- ❌ **Show user name and photo**: Enabled (your setting)
- ❌ **Show Sleep, Restart, and Shut Down buttons**: Enabled (your setting)

**Automated settings** (via nix-darwin):

- ✅ **Require password after screensaver begins**: After 1 hour (automated)

**How to configure**:

1. Open System Settings → Lock Screen
2. Configure "Show large clock" to "On Lock Screen"
3. Keep "Show 24-hour time" disabled
4. Scroll to "When Switching User" section
5. Ensure "Show user name and photo" is enabled
6. Ensure "Show the Sleep, Restart, and Shut Down buttons" is enabled

---

## Touch ID

**Path**: System Settings → Touch ID & Password

**Cannot be automated**:

- ❌ Adding fingerprints
- ❌ Configuring Touch ID settings
- ❌ Touch ID unlock preferences

**How to configure**:

1. Open System Settings → Touch ID & Password
2. Click "Add Fingerprint..."
3. Follow the on-screen instructions to scan your fingerprint
4. Name your fingerprint
5. Repeat for additional fingerprints
6. Configure Touch ID unlock settings

---

## Other Settings

### Recent Items

**Path**: Apple menu → Recent Items

**Setting**: None (0 items)

**Manual command** (nix-darwin doesn't support this):

```bash
defaults write NSGlobalDomain NSRecentDocumentsLimit 0
```

To verify:

```bash
defaults read NSGlobalDomain NSRecentDocumentsLimit
# Should return: 0
```

---

### Obsidian Vault (`~/Obsidian/second-brain`)

**Do NOT `git clone` the vault.** It is iCloud-managed, not git-cloned. The GitHub remote (`git@github.com:gnohj/notes.git`) is a backup, not the cross-machine sync mechanism.

**On a new machine:**

1. Sign into iCloud and enable iCloud Drive.
2. Install Obsidian and enable iCloud sync inside the app.
3. Wait for the vault to download:
   ```bash
   ls -la "$HOME/Library/Mobile Documents/iCloud~md~obsidian/Documents/Obsidian/second-brain"
   ```
   This may take minutes to hours depending on vault size and network speed.
4. Run `user-setup.sh`. **Phase 6.5** automatically creates the symlink:
   ```
   ~/Obsidian → ~/Library/Mobile Documents/iCloud~md~obsidian/Documents/Obsidian
   ```
5. The vault's `.git/`, remote config, and **all `Projects/` subfolders** (including their own nested `.git/` dirs) come along via iCloud — no extra clone needed.

**Why iCloud instead of git clone:**

- The vault includes `Projects/<name>/` subfolders that are gitignored from the vault repo (each project has its own nested `.git/` for per-project Claude Code scope). A `git clone` of the vault would NOT bring project content.
- iCloud syncs the entire folder byte-for-byte, including all nested `.git/` dirs and ignored content.
- If you `git clone` into `~/Obsidian/second-brain` while iCloud is also syncing to that path (via the symlink), you get duplicate copies that drift.

**If the iCloud path doesn't exist yet** when `user-setup.sh` runs, Phase 6.5 prints a warning and skips. Wait for iCloud, then re-run `user-setup.sh`.

**If `~/Obsidian` already exists as a regular directory** (not a symlink) on the new machine — likely from a previous broken bootstrap — Phase 6.5 will refuse to proceed. Inspect, back up, and remove it manually:

```bash
# CAREFUL: confirm contents are not unique before deleting
ls -la ~/Obsidian
rm -rf ~/Obsidian
```

Then re-run `user-setup.sh`.

---

### Clone Personal Repositories

**Cannot be automated**: Requires SSH authentication and personal workflow decisions

Clone your frequently-used repositories to your preferred locations. Example:

```bash
# Create projects directory
mkdir -p ~/projects

# Clone your dotfiles (if not already cloned via chezmoi)
git clone git@github.com:gnohj/dotfiles.git ~/projects/dotfiles

# Clone other personal repos as needed
# git clone git@github.com:gnohj/repo-name.git ~/projects/repo-name
```

**Note**: This assumes your SSH key is already configured via `user-setup.sh` and Bitwarden.

---

### Wallpapers

Automated, macOS only: wallpapers and their generated colorschemes live in the private `gnohj/wallpapers` repo, which `update` clones to `~/Developer/wallpapers`.
`wallpapers-link` then points `~/Pictures/wallpapers` at the clone and links each `schemes/*-colors.sh` into `~/.config/colorscheme/list`.
A Mac that already had its own `~/Pictures/wallpapers` folder has its 4K-or-larger images merged into the repo by content: identical images are skipped, a same-named different image gets a hash suffix, and anything under 4K stays in a dated `.pre-sync-` backup.
Its own generated schemes move into the repo too, unless a different scheme of the same name is already there.
Autopush commits new wallpapers and schemes, so the other Mac gets them on its next `up`.

---

### Create Global Git Ignore File

**Cannot be automated**: Personal preference for global ignore patterns

Create a global gitignore file to exclude common files across all repositories:

```bash
# Create global gitignore file
cat > ~/.gitignore_global << 'EOF'
# macOS
.DS_Store
.AppleDouble
.LSOverride
._*

# IDE
.vscode/
.idea/
*.swp
*.swo
*~

# Environment
.env
.env.local
*.local

# Node
node_modules/
npm-debug.log*

# Python
__pycache__/
*.py[cod]
.venv/
venv/

# Logs
*.log
logs/

# Temporary files
*.tmp
*.temp
.cache/
EOF

# Configure git to use the global gitignore
git config --global core.excludesfile ~/.gitignore_global

echo "✓ Global gitignore created at ~/.gitignore_global"
```

**Why manual?**:

- Personal ignore patterns vary by developer workflow
- Not all patterns may be desired for your use case
- Easier to customize directly than templating

**Verify**:

```bash
git config --global core.excludesfile
# Should return: /Users/yourusername/.gitignore_global
```

---

### Import Tinycast Configuration

**Cannot be automated**: Tinycast keeps its data in a single `.tinycast` backup file.

**On current machine (export once)**:

1. Open Tinycast Settings → Backup → Export
2. Tick Settings & Shortcuts, Clipboard History, Snippets, Notes and Launcher Learning
3. Save the file outside this repo (it holds clipboard history), e.g. iCloud Drive
4. Open Tinycast Settings → Quicklinks → Export Quicklinks and save that file too: the Backup export has no Quicklinks category

**On new machine (import)**:

1. Install Tinycast (automated via Homebrew, `tinycast@beta`)
2. Open Tinycast Settings → Backup → Import and pick the `.tinycast` file
3. Open Tinycast Settings → Quicklinks → Import Quicklinks and pick the quicklinks export
4. Enable Settings → Extensions, then install each extension below from Search extensions.
   The backup holds no extensions, and none of them carries settings, aliases or hotkeys worth restoring.
   Apple Reminders, Coffee, Color Picker, Default Web Browser Manager, Downloads Manager, GIF Search, Gitmoji Search, Google Chrome, Kill Process (sort by memory), Mailsy, Pomodoro (menu bar on), Quit Applications, Script Commands Store, Speedtest, Svgl
5. Enable Settings → Custom Commands and add "Toggle Do Not Disturb" running `~/.config/sketchybar/items/widgets/dnd-click.sh`; the `DND Raycast` shortcut does nothing without the Raycast extension's `on`/`off` input
6. Enable Snippets again: a backup never grants keystroke listening

**Key settings**:

- Global hotkey: `⌘ + Space` (launcher), `⌘ + .` (clipboard history), `⌘ + ,` (AI chat)
- Set Settings → General → pop to root to the shortest option so `⌘ + Space` always opens the search prompt
- Bind `⌘ + .` in Tinycast itself, not skhd: a skhd keystroke replay lands on AI chat from a fresh palette

**Open a PR or Jira ticket by number** (custom commands live in Tinycast's own store, not in a file chezmoi can manage):

- Custom command **PR #** (alias `pr`): command `~/.local/bin/open-pr "$1"`, one argument named `PR #`.
  It opens the iheartradio PR from web or inferno-monorepo: the repo that has that number, else the open one, else the most recently updated.
  Prefix `web` or `inferno` (`web1698`) to force a repo.
- Custom command **JIRA #** (alias `jira`): command `~/.local/bin/open-jira "$1"`, one argument named `JIRA #`.
  A bare number becomes `IHRWEB-<n>`; a full key opens as typed.
- An exact alias match ranks first, and both commands focus the Helium Work window the link lands in (`focus-work-browser`).

**AFK mode** (needs the `afk-sudoers.nix` rebuild first, since Tinycast has no terminal for a sudo prompt):

- Custom command **AFK on** (alias `afk`): command `~/.local/bin/afk on`.
- Custom command **AFK off** (alias `back`): command `~/.local/bin/afk off`.

---

### Configure Homerow

**Partly automated**: shortcuts and launch at login come from nix-darwin; the license and the remaining settings are manual

Homerow is a keyboard navigation app that requires license activation and configuration.

**Automated** (`CustomUserPreferences."com.superultra.Homerow"` in `dot_nix/nix-darwin/modules/system-settings.nix`):

- **Shortcuts**:
  - Non-search: `⌃⌥⇧⌘G`
  - Scroll: `⌃⌥⇧⌘J`
- **Launch at login**: Enabled

**On new machine:**

1. Install Homerow (automated via Homebrew)
2. Launch Homerow
3. Enter license key when prompted
   - Store license in Bitwarden for easy retrieval: `HOMEROW_LICENSE`
4. Configure the remaining settings:
   - **Disabled apps**: Ghostty, kitty (terminals handle their own navigation)
   - **Auto-switch keyboard layout**: US
   - **Label font size**: 11
   - **Map arrow keys to scroll**: Enabled

**Where settings are stored**:

- `~/Library/Preferences/com.superultra.Homerow.plist`

**Why partly manual?**:

- License activation is done in the app
- Requires TCC (Accessibility) permissions which can't be automated
- The remaining settings have no key in the plist until changed in the app, so their key names are not yet known

---

### Configure AlDente (Battery Management)

**Cannot be automated**: Settings stored in application database, not config files

AlDente allows you to set a charge limit to prolong battery lifespan.

**On new machine:**

1. Install AlDente (automated via Homebrew)
2. Launch AlDente from Applications
3. Click the menu bar icon
4. Set charge limit:
   - **80%**: Recommended for desk use (plugged in most of the time)
   - **90%**: Good balance for mobile use (moderate unplugged usage)
5. Enable "Launch at Login" in preferences

**Where settings are stored**:

- AlDente's internal database (not accessible as config files)
- Settings persist per machine but cannot be exported/imported

**Why manual?**:

- Settings are stored in app's proprietary database format
- No config file or export/import functionality
- Must be configured on each machine individually

**Recommended setting**: 80% for MacBooks primarily used at a desk

---

## Verification Checklist

After running through this guide, verify:

- [ ] All Accessibility permissions granted (14 apps)
- [ ] Full Disk Access granted to terminal apps (2 apps)
- [ ] Input Monitoring granted to the Nix kanata (again after the `nixpkgs-kanata` pin moves)
- [ ] Screen Recording permissions granted (2 apps)
- [ ] Automation permissions configured (8 apps with various targets)
- [ ] App Management permissions granted (2 apps)
- [ ] Trackpad gestures configured (7 settings)
- [ ] Lock Screen UI options configured (4 settings)
- [ ] Touch ID fingerprints added
- [ ] Recent Items set to None
- [ ] iCloud Obsidian vault present at `~/Obsidian/second-brain` (via symlink)
- [ ] Personal repositories cloned
- [ ] Wallpapers migrated from iCloud to `~/Pictures/wallpapers`
- [ ] Global gitignore file created at `~/.gitignore_global`
- [ ] Tinycast settings imported from a `.tinycast` backup
- [ ] Homerow license activated and settings configured

---

## Troubleshooting

### App doesn't appear in Privacy & Security list

**Solution**:

1. Launch the app at least once
2. Trigger the action that requires permission
3. The system will prompt for permission
4. The app should then appear in Settings

### Permission toggle is grayed out

**Solution**:

1. Click the lock icon at the bottom left
2. Enter your password to unlock
3. The toggles should become clickable

### Changes don't take effect

**Solution**:

1. Restart the affected application
2. If still not working, log out and log back in
3. For some settings, a full reboot may be required

### Reset all permissions for an app

**Command**:

```bash
# Reset all TCC permissions for specific app
tccutil reset All com.bundle.identifier

# Reset specific TCC service for an app
tccutil reset Accessibility com.bundle.identifier
```

**Note**: This removes all permissions. You'll need to re-grant them manually.

---

## Additional Resources

- [nix-darwin manual](https://daiderd.com/nix-darwin/manual/index.html)
- [macOS TCC documentation](https://book.hacktricks.xyz/macos-hardening/macos-security-and-privilege-escalation/macos-security-protections/macos-tcc)
- [macOS defaults commands](https://macos-defaults.com/)

---

**Last Updated**: 2026-07-15 **macOS Version**: Sequoia and later **nix-darwin Version**: See flake.lock
