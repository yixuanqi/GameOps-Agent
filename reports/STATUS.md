# Godot CLI spike status — 2026-12-08
## Run 1: PASS (Linux CI subset)
- Tested commit: 11963cfda1108224f8e4520c4f1e068cc3263ed5
- GitHub Actions run: https://github.com/yixuanqi/GameOps-Agent/actions/runs/47984818286
- Job 147202580512: completed, success. Artifact 16134322644: godot-cli-evidence, 31176 bytes, includes viewport.png and raw logs.
- Official Godot 4.5.2.stable.official.6ce3de25a downloaded and executed. Xvfb + Mesa llvmpipe OpenGL 4.5 Compatibility (software rendering, not target GPU).
- Actual GLB generation/import: PASS. Red: intentional assertion, 10 tests/1 failure, exit 1. Green: 9 tests/0 failures, exit 0.
- OS X11 keyboard input via xdotool: 1 key event, movement to (0.0, 0.800131, -6.13333). Godot viewport PNG save_error=0; image downloaded and visually inspected: floor, wall, capsule, beacon, shadows. Fixture only, not G1/G2 art acceptance.
- Warning: VSync mode not supported by current graphics driver.
## CLI gate status
- CLI-01 Linux engine version/help and host: PASS subset; Windows, Blender, Terrain3D, templates NOT RUN.
- CLI-02 Linux source/GLB/import: PASS.
- CLI-03 deliberate Red and Green: PASS (failure detection; not yet two feature-change TDD cycles).
- CLI-04 rendered Linux window and OS input: PASS subset. Full route and target Windows remain NOT RUN.
- CLI-05 Windows Release export/run: NOT RUN.
- CLI-06 clean CI checkout/import/test: PASS subset; full export reproduction NOT RUN.
- CLI-07 two real incremental Agent changes: NOT RUN.
- CLI-08 timeout/cleanup: bounded CI commands and earlier local host tests; full deliberate engine timeout and Windows cleanup NOT RUN.
## Next
Implement and verify Windows Release export/smoke and two actual incremental Red/Green changes with captured evidence. Then legitimate third-party assets, terrain/character/animation/mountain valley, profiling and expansion. G1–G6 NOT RUN. No product design decisions. Human art review and RTX 5060 measurements remain required.

## Run 2: Windows and Linux PASS — 2026-12-08
Commit 11fcb29b65705141d34943c50cd9ebcc1138644a; https://github.com/yixuanqi/GameOps-Agent/actions/runs/47985896249 . Both jobs success. Windows job 147206143549: matched editor/templates, import, 9 assertions, Windows x64 Release export and clean-directory EXE smoke, graphical smoke all exit 0. ANGLE D3D11 Microsoft Basic Render Driver (software). RELEASE_SMOKE grounded=true blocked=true asset=true release=true graphical=true image_ok=true. Artifact https://github.com/yixuanqi/GameOps-Agent/actions/runs/47985896249/artifacts/16133849236, 33805103 bytes, expires 2026-12-22. CLI-05 export and independent package smoke PASS on hosted Windows; target PC and OS keyboard verification on Windows remain untested. CLI-07 two feature-change cycles remain NOT RUN. G1/G2 candidate asset sources: Quaternius Stylized Nature MegaKit, Kenney Nature Kit, KayKit Medieval Builder, Universal Base Characters and Universal Animation Library. Actual acquisition, license files and import still NOT RUN. Preserve the original technical spike scope; start assets/terrain work without waiting for target GPU access.

## G1/G2 first scene candidate
Added actual CC0 acquisition, native static mesh mountain valley, river/bridge, real vegetation and modular ruins, terrain collision checks, four runtime viewpoints. See docs/VALLEY_V0.md. Await CI, not yet PASS. No Terrain3D, cave or skeletal character claim.
