# GLYDO Development Log

## Completed Tasks
- **Phase 1 — Foundation**: Configured `project.godot` (1080×1920 portrait, `gl_compatibility`, autoloads), `assets/icons/icon.svg`, and folder structure.
- **Phase 2 — Core Gameplay & Level Tools**: Built `tools/level_generator.py` with schema validation and BFS solvability verification; generated 12 verified levels in `levels/level_data.json`. Implemented `BlockView` and `BoardController` with 10px axis-lock drag, collision clamping, 0.08s Tween snap, matching gate exits, pillars, axis-locked blocks, cracked `inner_color` blocks, and dual-layer gates.
- **Phase 3 — UI**: Built `Home` screen, `LevelSelect`, `HUD`, Pause/Win/Lose modals, and functional modals for Settings, Challenges, Leaderboard (offline preview), Rewards, Progress, and Cosmetic Shop.
- **Phase 4 — Progression**: Implemented `SaveManager`, `LevelManager`, `DailyChallenge`, `ChallengeManager`, `AudioManager` (procedural WAV + haptics), and `AdService` (mock rewarded callbacks).
- **Phase 5 — Backend**: Created FastAPI + SQLAlchemy + Pydantic scaffold in `backend/` with guest auth, profile, cloud sync, leaderboard, daily challenge endpoints, rate limiting, Dockerfile, and `docker-compose.yml`.
- **Phase 6 — Testing & Export**: Added `export_presets.cfg`, `tests/run_godot_tests.gd`, `tests/test_level_generator.py`, and `backend/tests/test_api.py`. Verified Godot headless startup, Godot headless test suite (0 failures), and Python level generator unit tests (3/3 passed).

## Pending Tasks / Known Limitations
- **Level Volume**: 12 curated, BFS-verified levels are included; levels 13–100+ can be generated/added using `tools/level_generator.py`.
- **Backend Tests Execution**: `backend/tests/test_api.py` is written and ready, but `httpx`/`pytest`/`fastapi` are not installed in the current global Python environment, so backend tests were not executed here.
- **Client-Backend HTTP Wiring**: Core gameplay is offline-first; HTTP client calls from Godot to `backend/` endpoints are left for live server integration once deployed.
- **AdMob Plugin**: `AdService` currently uses mock rewarded callbacks; swap in the Google AdMob Godot Android plugin and production ad unit IDs before release.
- **Android APK Export**: `export_presets.cfg` is configured, but Android SDK/keystore export was not run.
