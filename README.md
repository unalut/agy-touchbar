<div align="center">
  <h1>AGY TouchBar</h1>
  <p>
    <strong>Native, ultra-lightweight macOS Touch Bar companion for Google Antigravity.</strong><br />
    Monitor live Gemini 5-hour &amp; weekly quotas, track active workspace status, and jump straight to Finder or Terminal — with zero menu bar clutter and zero Dock icon.<br />
    <sub>Built with <strong>Google Antigravity</strong> with full respect for the Google Antigravity Terms of Service.</sub>
  </p>

  <p>
    <img src="https://img.shields.io/badge/macOS-13.0%2B-000000?style=flat-square&logo=apple&logoColor=white" alt="macOS 13+" />
    <img src="https://img.shields.io/badge/Swift-5.9%2B-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift" />
    <img src="https://img.shields.io/badge/License-GPLv3-blue?style=flat-square" alt="GPLv3 License" />
  </p>

  <p>
    If <strong>AGY TouchBar</strong> saves you time or keeps your workflow effortless on a Touch Bar Mac, consider supporting its development and maintenance:
  </p>

  <p>
    <a href="https://github.com/sponsors/unalut" aria-label="Sponsor @unalut on GitHub Sponsors">
      <img src="https://img.shields.io/badge/Sponsor%20%40unalut-GitHub%20Sponsors-EA4AAA?style=for-the-badge&logo=githubsponsors&logoColor=white" alt="Sponsor @unalut on GitHub Sponsors" />
    </a>
  </p>

  <p>
    <sub>You can also support the project by starring the repository, reporting bugs, or opening pull requests! Thanks in advance :)</sub>
  </p>
</div>

---

## Live Screenshot

<p align="center">
  <img src="assets/touchbar.png" alt="AGY TouchBar live on macOS Touch Bar with Control Strip" width="100%" />
  <br />
  <em>Live capture from a MacBook Pro (M1, 2020) via <code>screencapture -b</code></em>
</p>

From left to right:

- **`✕`** — Temporarily dismisses the panel back to your default Touch Bar (emoji, autocorrect, etc.).
- **`5h 94% · 4h25m`** — Live **Gemini 5-hour quota** and reset countdown (tap to refresh).
- **`Wk 65% · 3d`** — Live **Gemini weekly quota** and reset countdown (tap to refresh).
- **`● touchBar`** — Active Antigravity workspace name and live status dot (**blue** while running, **green** when idle; tap to focus Antigravity).
- **`Finder`** — Opens the active workspace directory in Finder.
- **`Term`** — Opens the active workspace directory in Terminal.
- **macOS Control Strip** — Preserved untouched on the right side (`<`, media/audio controls, Siri, etc.).

---

## Features

- **Live Gemini Quotas at a Glance**: Displays remaining 5-hour and weekly percentages with color-coded pills (**green** ≥ 50%, **amber** 20–49%, **red** < 20%) and local countdown timers.
- **Auto-Show in Antigravity**: Automatically appears when **Google Antigravity** (`com.google.antigravity`) is frontmost and minimizes when you switch to other apps.
- **Persistent Control Strip Tray Icon**: Shows a compact `✦ 94%` indicator in the Control Strip so you can toggle the full panel from anywhere.
- **One-Tap Workspace Shortcuts**: Instantly open the active Antigravity project folder in **Finder** or **Terminal**, tracked automatically via Antigravity lifecycle hooks.
- **Zero Desktop Clutter**: Runs as a background accessory (`LSUIElement`) — no Dock icon and no top macOS menu bar icon.
- **Event-Driven & Zero Idle Traffic**: Refreshes quota only when Antigravity actually needs it (no continuous background polling loop).
- **Optional Launch at Login**: Includes portable `LaunchAgent` install/uninstall scripts.
- **100% Native Swift / AppKit**: Compiles directly with Swift Command Line Tools — no Xcode project bloat or external packages.

---

## Google Antigravity Terms of Service Compliance

**AGY TouchBar** is an **unofficial, 100% local** companion tool designed to stay strictly within the [Google Antigravity Additional Terms of Service](https://antigravity.google/terms/):

| Area | How AGY TouchBar Complies |
| :--- | :--- |
| **OAuth & Credentials** | Never reads, extracts, caches, or transmits OAuth tokens, keychains, or internal auth databases. |
| **Runtime & Proxying** | Does not modify, patch, inject into, or proxy `Antigravity.app`. Makes **zero** LLM inference calls. |
| **Official Interfaces Only** | Uses exclusively documented interfaces: the unmodified **`agy usage --json`** CLI command (`v1.5.22+`) and official **Lifecycle Hooks** (`~/.gemini/config/hooks.json`). |
| **Zero Idle Polling** | **No periodic background timer.** Quota is fetched **only** on real events (listed below), sending zero requests when Antigravity is closed or unused. |
| **Personal Local Use** | Runs strictly on your own Mac for your own local session; no sharing, pooling, or external telemetry. |

### Exact Quota Refresh Triggers (Event-Driven)

1. On launch — **only if** Google Antigravity is already running.
2. After an Antigravity agent turn completes (`Stop` hook, debounced by 2 seconds).
3. When switching to Google Antigravity or opening the Touch Bar panel — **only if** ≥ 5 minutes have elapsed since the last check.
4. When you manually tap the `5h` or `Wk` button on the Touch Bar.

*(The 30-second UI timer only re-formats the cached reset countdown in memory — it performs zero subprocess or network calls.)*

> **Note on macOS `DFRFoundation`:** System-wide Touch Bar placement uses Apple's private `DFRFoundation` framework dynamically loaded at runtime — the same standard approach used by tools like Pock, MTMR, and BetterTouchTool. This is unrelated to Google Antigravity's terms, works cleanly for local/source builds on macOS, and simply means the app cannot be distributed via the Mac App Store.

---

## Requirements

- **macOS 13.0 (Ventura)** or later on a MacBook Pro with a **Touch Bar**
- **Swift Command Line Tools** (`xcode-select --install`)
- **Google Antigravity CLI (`agy`)** version **`1.5.22` or newer**, signed in to your account

---

## Building and Running

```bash
# Clone the repository
git clone https://github.com/unalut/agy-touchbar.git
cd agy-touchbar

# Compile, package build/AGYTouchBar.app, and ad-hoc sign
./build.sh

# Launch
open build/AGYTouchBar.app
```

Because `AGYTouchBar` has no Dock or menu bar icon, quit it anytime from Terminal with:

```bash
pkill -x AGYTouchBar
```

---

## Antigravity Lifecycle Hook Setup

To track the active workspace path, running/idle status dot, and post-turn quota refreshes, add the following `"agy-touchbar"` entry to **`~/.gemini/config/hooks.json`**.

> **Important:** If you already have other entries in `hooks.json`, **keep them intact** and add `"agy-touchbar"` as a sibling top-level key. Replace `/path/to/agy-touchbar` with the directory where you cloned this repository.

```json
{
  "agy-touchbar": {
    "SessionStart": [
      {
        "type": "command",
        "timeout": 5,
        "command": "/usr/bin/python3 /path/to/agy-touchbar/scripts/agy-hook.py"
      }
    ],
    "PreInvocation": [
      {
        "type": "command",
        "timeout": 5,
        "command": "/usr/bin/python3 /path/to/agy-touchbar/scripts/agy-hook.py"
      }
    ],
    "Stop": [
      {
        "type": "command",
        "timeout": 5,
        "command": "/usr/bin/python3 /path/to/agy-touchbar/scripts/agy-hook.py"
      }
    ]
  }
}
```

The hook script ([`scripts/agy-hook.py`](scripts/agy-hook.py)) is fail-safe: it catches all exceptions, writes atomically to `~/.config/agy-touchbar/state.json`, always prints `{}`, and exits `0` so it never disrupts Antigravity.

---

## Launch at Login (Optional)

Use the included portable `LaunchAgent` scripts:

```bash
# Enable auto-start on login (and start immediately)
./scripts/install-launchagent.sh

# Disable and remove the LaunchAgent
./scripts/uninstall-launchagent.sh
```

Diagnostic logs are written to `/tmp/agy-touchbar.log` (and `/tmp/agy-touchbar-launchd.log` when launched via `launchd`).

---

## Architecture

```text
~/.gemini/config/hooks.json (SessionStart / PreInvocation / Stop)
        │
        ▼
scripts/agy-hook.py  ──►  ~/.config/agy-touchbar/state.json
                                      │
                                      ▼
                            WorkspaceWatcher.swift
                            (active path, status, Finder/Terminal)
                                      │
agy usage --json     ──►    QuotaService.swift (event-driven, zero idle polling)
(official CLI)                        │
                                      ▼
                          AGYTouchBarController.swift
                          (Control Strip tray + modal Touch Bar)
                                      │
                                      ▼
                           TouchBarBridge.swift
                           (runtime DFRFoundation loader)
```

---

## Support & Sponsorship

If **AGY TouchBar** saves you time or gives you clearer visibility into your Gemini quotas while working in Antigravity, consider supporting its development and maintenance:

<p>
  <a href="https://github.com/sponsors/unalut" aria-label="Sponsor @unalut on GitHub Sponsors">
    <img src="https://img.shields.io/badge/Sponsor%20%40unalut-GitHub%20Sponsors-EA4AAA?style=for-the-badge&logo=githubsponsors&logoColor=white" alt="Sponsor @unalut on GitHub Sponsors" />
  </a>
</p>

You can also support the project by starring the repository, reporting bugs, or contributing improvements! Thanks in advance :)

---

## Author & Credits

Developed with ❤️ by **Utku Ünal**  
**SUMA Berlin** — [www.sumaberlin.de](https://www.sumaberlin.de)

---

## License

GNU General Public License v3.0 (GPLv3) © 2026 [Utku Ünal / SUMA Berlin](https://www.sumaberlin.de). See [LICENSE](LICENSE) for details.

*Provided as-is without warranty of any kind. For commercial / dual licensing inquiries, contact [SUMA Berlin](https://www.sumaberlin.de).*
