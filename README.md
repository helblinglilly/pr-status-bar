# PR Status Bar

Your open GitHub PRs in the macOS menu bar (and the Linux tray, see [Install (Linux)](#install-linux)).

Menu bar reads `ready/total` with a seal when nothing needs you, or
`2✓ 3!` (2 ready, 3 waiting on you) otherwise. The dropdown lists each PR with:

- review decision (approved / changes requested / review required, hover for who)
- Activation Senior Engineers approval (`akeneo/activation-senior-engineers`)
- unresolved review threads
- CI rollup, merge conflicts, draft

**Ready** = not draft, a senior approved, no unresolved threads, CI green, no conflicts.
**Needs you** = changes requested, unresolved threads, conflicts or red CI.

Stacked PRs (a PR whose base branch is another PR's head branch) are grouped under a
"Stack of N" header, bottom PR first and indented one step per level, with an accent bar
down the side on macOS (separators in the Linux tray). Lone PRs come first, then the stacks. When GitHub knows the stack, clicking
its header opens the stack page (`github.com/<repo>/stack/<number>`).

Click a row to open the PR. Polls every 2 minutes.

The macOS dropdown has a **Merged** tab (the Linux tray a **Merged** submenu) listing your last
5 merged PRs, newest first.

The gear in the macOS footer opens an **Options** window, where you can filter both tabs by repo owner
(org or user): **Only these** shows just the ticked owners (say `akeneo` at work), **Hide these**
drops them (say `akeneo` on a personal machine). Owners from your current PRs are listed to tick,
and you can type in others. You can also hide the Merged tab there. Both choices are saved per machine.

## Install (macOS)

```sh
brew tap helblinglilly/pr-status-bar
brew trust helblinglilly/pr-status-bar
brew install --cask pr-status-bar
open -a PRStatusBar
```

Requires an Apple Silicon Mac on macOS 13+. It has no auth of its own: it shells out to
the `gh` CLI (installed by the cask), so `gh auth login` is all it needs.

Coming from the original `JordanChazottes/pr-status-bar` tap? Switch over with:

```sh
brew uninstall --cask jordanchazottes/pr-status-bar/pr-status-bar
brew untap jordanchazottes/pr-status-bar
```

then run the install above. The app has its own bundle ID now, so add it to Login Items again
if it started at login before.

## Install (Linux)

No Homebrew needed. A tray version lives in `linux/`: Python + GTK3 AppIndicator, same query, same ready and
needs-you rules. It works anywhere that shows AppIndicator / StatusNotifierItem icons: KDE,
XFCE, Cinnamon, Waybar's tray, and GNOME with the AppIndicator extension (preinstalled on
Ubuntu; `gnome-shell-extension-appindicator` on Fedora).

```sh
# 1. Dependencies, from your distro's package manager
sudo apt install git python3-gi gir1.2-ayatanaappindicator3-0.1 gh                 # Debian/Ubuntu
sudo dnf install git python3-gobject libayatana-appindicator-gtk3 gh                # Fedora
sudo pacman -S git python-gobject libayatana-appindicator github-cli                # Arch

# 2. Log gh in, then install from a clone
gh auth login
git clone https://github.com/helblinglilly/pr-status-bar.git
cd pr-status-bar
./linux/install.sh            # installs to ~/.local, autostarts on login, launches
```

`./linux/install.sh uninstall` removes it. To update, `git pull` and run `./linux/install.sh`
again. On Debian older than 12 or Ubuntu older than 22.04, `gh` isn't in the default repos:
add [GitHub's apt repo](https://github.com/cli/cli/blob/trunk/docs/install_linux.md) first.

Tray menus are plain text (no colors, no hover), so each row is a strip of emoji cells
before the title, and a Legend submenu explains them. The `ready/total` label sits next to
the icon on GNOME and Unity; KDE shows only the icon. Tests: `cd linux && python3 -m unittest`.
Team, org and search query live at the top of `linux/pr_status_core.py`.

## Build from source

```sh
./build.sh          # PRStatusBar.app
./build.sh test     # run the checks
./build.sh install  # copy to ~/Applications and launch
```

Plain `swiftc`, no SwiftPM or Xcode: SwiftPM can't link manifests on the macOS 27
Command Line Tools, and the CLT ships without the SwiftUI macro plugin, so avoid
`@State` (and other SwiftUI macros) in views.

Team, org and search query live in `Config` in `Sources/PRStatusCore/GitHubResponse.swift`.

## Release

```sh
./release.sh 0.3.0
```

Commit and push first. Builds and tests on this Mac, publishes `PRStatusBar-0.3.0.zip` as a GitHub release and
bumps the cask in [homebrew-pr-status-bar](https://github.com/helblinglilly/homebrew-pr-status-bar).
The source of that cask lives in `homebrew/Casks/`.

## License

MIT

Forked from [JordanChazottes/pr-status-bar](https://github.com/JordanChazottes/pr-status-bar).
