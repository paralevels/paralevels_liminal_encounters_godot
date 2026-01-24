# paralevels_liminal_encounters_godot
## Liminal Encounters

**Liminal Encounters** is a Godot-powered interactive experience focused on single-character “encounters” in liminal spaces—short, atmospheric conversations and scenes delivered through extension packages.

- Engine: Godot 4.x
- Platforms: Android / iOS (planned) / Desktop (dev)
- Owner: Paralevels LLC
- Primary Author: Felix Zheng

---

## Project Status

This repository contains the core application (shell + runtime systems), including package discovery, download/install flow, and the encounter runtime.

Current components:
1. Splash screen
2. Encounters main menu (filtering by catalog)
3. Encounter game mode
4. Discovery page for extension packages
5. Connection to Paralevels web domain + server for extension packages
6. Unlock UI for locked installed packages (unlocking not implemented yet)

---

## Getting Started

### Requirements
- Godot 4.x (tested with 4.5.1)
- Optional: Android Studio (for Android builds)

### Run (Editor)
1. Open the project in Godot.
2. Press **Play** (F5).

### Build Notes
- Android: export templates required; build via Godot export or Android Studio workflow (depending on setup).
- iOS: planned; requires Xcode on macOS.

---

## Repository Layout (example)
- `addons/` — editor plugins (if any)
- `assets/` — art/audio/fonts (if stored here)
- `content/` — local dev content (optional)
- `src/` or project root `.gd` scripts — core game/runtime logic
- `user://content` — runtime-installed extension content (created at run time; not committed)
- `user://cache/` — downloads cache (created at run time; not committed)

> Note: `user://...` paths are per-device runtime storage and should not be committed to git.

---

## Licensing & Ownership

Copyright © 2026 **Paralevels LLC**. All rights reserved.

This repository and all original source code, game logic, narrative systems, UI flows, and original assets are the exclusive property of **Paralevels LLC**, unless otherwise noted.

**Primary author:** Felix Zheng (work made for Paralevels LLC).

### Third-Party Content
This project may include third-party components (engine, libraries, fonts, audio, art) under their own licenses. See:
- `THIRD_PARTY_NOTICES.md` (recommended)
- Asset folders for per-asset license files (recommended)

If a file has a license header or notice that differs from the above, that file’s notice controls.

---

## Trademarks
**Paralevels**, **Paralevels LLC**, and **Liminal Encounters** are trademarks or service marks of Paralevels LLC (common-law usage), unless registered.

---

## Contributing
This is a private project. No external contributions are accepted at this time.

---

## Contact
For business inquiries: contact@paralevels.com, https://paralevels.com
