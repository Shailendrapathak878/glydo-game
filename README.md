# GLYDO — SLIDE. THINK. ESCAPE.

A 2D mobile color-block sliding puzzle game built with **Godot 4.7.2** (`gl_compatibility`, Android portrait `1080x1920` reference) and an independent **FastAPI + PostgreSQL** backend scaffold.

## Features Implemented
- **Core Sliding Puzzle**: 4×4 to 6×6+ rectangular grids, 1×1 / 1×2 / 2×1 / 1×3 / 2×2 / L-shaped / T-shaped blocks, 5 colorblind-friendly color+symbol pairs (`coral`, `teal`, `amber`, `indigo`, `plum`), 10px axis-lock drag threshold, real-time collision clamping, 0.08s Tween grid snap, and smooth gate exit animations.
- **Progression Mechanics**: Untimed tutorial (Levels 1–5 with Level 1 hand guide), timed levels (6–8), stone pillars (9–10), axis-locked blocks (11), cracked/layered `inner_color` blocks & dual-layer switching gates (12).
- **UI & Navigation**: Animated Splash Screen, layered ruins Home Screen (`PLAY`, `LEVELS`, `DAILY CHALLENGE`, `CHALLENGES`, and 5-tab bottom navigation), Level Select, Gameplay HUD, Pause Menu, Win/Lose Modals, Challenge Modes (5 modes), Daily Challenge, Cosmetic Board Themes Shop, Rewards & Achievements, Stats, Leaderboard preview, and Settings.
- **Offline-First Persistence**: `SaveManager` (`user://glydo_save.json`) with safe JSON recovery.
- **Deterministic Daily Challenge**: Date-seeded puzzle generator in GDScript (`DailyChallenge`) and Python (`tools/level_generator.py`). *Note: Offline client-side date manipulation cannot be completely prevented.*
- **Boosters & Ad Abstraction**: Time Up (+30s, max 2 per attempt), Hammer, Freeze Timer (15s) backed by `AdService` mock rewarded callbacks (ready for Google AdMob Android plugin integration).
- **Procedural Audio & Haptics**: `AudioManager` synthesizes WAV sound effects at runtime with Android `Input.vibrate_handheld` support.

## Project Folder Structure
```text
D:\GLYDO
├── project.godot
├── export_presets.cfg
├── README.md
├── DEVELOPMENT_LOG.md
├── scenes/          # splash_screen, main, home, board, hud, level_select
├── scripts/         # GDScript gameplay, progression, save, audio, and UI
├── assets/          # icons, textures, and layered home UI PNGs
├── levels/          # level_data.json (12 BFS-verified levels)
├── tools/           # level_generator.py (validator, BFS solver, daily generator)
├── tests/           # Godot E2E/unit tests and Python level tests
└── backend/         # Independent FastAPI + SQLAlchemy + Docker scaffold
```

## How to Run the Godot Project
1. Open **Godot 4.7.2** and import `D:\GLYDO\project.godot`, or run from PowerShell:
   ```powershell
   Godot_v4.7.2-stable_win64_console.exe --path D:\GLYDO
   ```

## How to Run Tests & Validate Levels
- **Godot E2E Gameplay Test**:
  ```powershell
  Godot_v4.7.2-stable_win64_console.exe --headless --path D:\GLYDO --script tests/test_e2e_gameplay.gd
  ```
- **Godot Core Test Suite**:
  ```powershell
  Godot_v4.7.2-stable_win64_console.exe --headless --path D:\GLYDO --script tests/run_godot_tests.gd
  ```
- **Python Level Generator Tests & BFS Validation**:
  ```powershell
  python -m unittest discover -s tests -p "test_*.py" -v
  python tools/level_generator.py --validate levels/level_data.json
  ```

## How to Export Android APK
With Godot 4.7.2 Android export templates and Android SDK configured, `export_presets.cfg` provides three non-conflicting package IDs:
- **Production (`com.glydo.puzzle`)**: `Builds/GLYDO-Production.apk` (preset `"Android"`)
- **Shailendra Dev (`com.glydo.puzzle.dev`)**: `Builds/GLYDO-Shailendra-Dev.apk` (preset `"Android-Shailendra-Dev"`)
- **Collaborator Dev (`com.glydo.puzzle.collab`)**: `Builds/GLYDO-Collaborator-Dev.apk` (preset `"Android-Collaborator-Dev"`)

```powershell
Godot_v4.7.2-stable_win64_console.exe --headless --path D:\GLYDO --export-debug "Android-Shailendra-Dev" "D:\GLYDO\Builds\GLYDO-Shailendra-Dev.apk"
```
Install on a USB-debugging-enabled Android phone:
```powershell
adb install -r D:\GLYDO\Builds\GLYDO-Shailendra-Dev.apk
```

### Android Signing Rules
- Updating an app with the same package ID requires the same signing certificate; separate dev package IDs (`com.glydo.puzzle.dev`, `com.glydo.puzzle.collab`) allow side-by-side installation with separate debug keystores.
- Never commit private keystores, `.jks` files, `.env` files, or signing passwords to GitHub.

## Collaboration Workflow
`main` is the shared stable branch. Developers work on personal branches (`shailendra-dev`, `collaborator-dev`) and merge via Pull Requests. See [docs/GITHUB_WORKFLOW.md](docs/GITHUB_WORKFLOW.md) for the full Git and conflict-resolution guide.

## How to Run the Backend Locally
1. Copy `backend/.env.example` to `backend/.env` and set a strong `SECRET_KEY`.
2. Install dependencies and start FastAPI (uses SQLite by default if `DATABASE_URL` is not overridden, or PostgreSQL via Docker Compose):
   ```powershell
   cd D:\GLYDO\backend
   pip install -r requirements.txt
   uvicorn app.main:app --reload --port 8000
   ```
3. Or with Docker Compose (PostgreSQL + API):
   ```powershell
   cd D:\GLYDO\backend
   docker compose up --build
   ```
4. Run backend tests (after installing `backend/requirements.txt`):
   ```powershell
   cd D:\GLYDO\backend
   pytest -v
   ```
