# GLYDO — GitHub Collaboration & Android Build Workflow

## 1. Repository & Branch Policy
- **Repository URL**: `https://github.com/Shailendrapathak878/glydo-game.git`
- **Primary Branch (`main`)**: Shared stable branch. Never force-push (`git push --force`) or run destructive resets (`git reset --hard`, `git clean -fd`) on shared history.
- **Developer Branches**:
  - `shailendra-dev` — Shailendra's active development branch.
  - `collaborator-dev` — Collaborator's active development branch.

```text
main (shared stable)
 ├── shailendra-dev
 └── collaborator-dev
```

## 2. Daily Fetch, Update & Push Workflow
Before starting work:
```powershell
git fetch origin
git switch main
git pull --ff-only origin main
git switch shailendra-dev   # or collaborator-dev
git rebase origin/main
```

After making changes:
```powershell
git status
git add <files>
git commit -m "feat(home): concise description of change"
git push origin shailendra-dev
```

## 3. Commit Conventions
Use clear prefixes:
- `feat:` New gameplay, UI, or level content
- `fix:` Bug fix or layout/collision fix
- `docs:` README, workflow, or dev log updates
- `test:` Godot or Python test additions

## 4. Pull Request & Merge Conflict Resolution
1. Push your developer branch (`shailendra-dev` or `collaborator-dev`).
2. Open a Pull Request into `main` on GitHub.
3. Review changes and run Godot/Python tests before merging.
4. If a merge conflict occurs:
   - Inspect both versions carefully (`git diff`, `.tscn`, `.gd`, `levels/level_data.json`, `project.godot`).
   - Preserve valid work from both developers — never blindly pick `ours` or `theirs`.
   - Re-run `tests/test_e2e_gameplay.gd`, `tests/run_godot_tests.gd`, and `python tools/level_generator.py --validate levels/level_data.json` after resolving.

## 5. Android Package IDs & Signing Rules
To prevent APK installation conflicts when both developers install builds on the same Android phone, `export_presets.cfg` defines three independent presets:

| Preset Name | Package ID | App Name | Output APK |
|---|---|---|---|
| `Android` (Production) | `com.glydo.puzzle` | `GLYDO` | `Builds/GLYDO-Production.apk` |
| `Android-Shailendra-Dev` | `com.glydo.puzzle.dev` | `GLYDO (Dev)` | `Builds/GLYDO-Shailendra-Dev.apk` |
| `Android-Collaborator-Dev` | `com.glydo.puzzle.collab` | `GLYDO (Collab)` | `Builds/GLYDO-Collaborator-Dev.apk` |

### Signing Rules
- Updating an existing APK with the **same** package ID requires the **same** signing certificate.
- Separate development package IDs (`com.glydo.puzzle.dev` and `com.glydo.puzzle.collab`) can use each developer's own `debug.keystore` without conflicting on the same phone.
- **Never commit** `.keystore`, `.jks`, `.env`, or signing passwords to GitHub.

## 6. Exporting APKs (Godot 4.7.2)
```powershell
# Shailendra Dev APK
Godot_v4.7.2-stable_win64_console.exe --headless --path D:\GLYDO --export-debug "Android-Shailendra-Dev" "D:\GLYDO\Builds\GLYDO-Shailendra-Dev.apk"

# Collaborator Dev APK
Godot_v4.7.2-stable_win64_console.exe --headless --path D:\GLYDO --export-debug "Android-Collaborator-Dev" "D:\GLYDO\Builds\GLYDO-Collaborator-Dev.apk"

# Production APK
Godot_v4.7.2-stable_win64_console.exe --headless --path D:\GLYDO --export-release "Android" "D:\GLYDO\Builds\GLYDO-Production.apk"
```
