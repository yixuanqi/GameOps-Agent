# Lowpoly River Lab — art and motion contract v0.1
Independent experimental scene. Preserve existing mountain valley lab. Not a production RPG, no story or game name decisions. User requested consistent lowpoly and an actor attacking, jumping into a river and swimming.
- All environment geometry is original faceted terrain/water/grass or pinned Kenney Nature Kit lowpoly meshes. Hero is pinned CC0 KayKit Knight, single original stylized atlas, with original same-rig swim keys. Do not load any Poly Haven/photogrammetry, photoreal PBR, dense scanned vegetation or realistic background in this lab. Original CC0 license files, SHA256, triangle counts and derivative animation map are emitted.
- Matte warm green vegetation / brown bark / muted slate stone / turquoise water; consistent face shading; no photo textures, specular glare or global desaturation to conceal style mismatch. Environment material overrides are reproducible, source files unchanged. Preserve clear silhouettes, atmospheric background and uncluttered combat-to-river route.
- Actual mesh contact based on identical triangulated ground sample. Spatial footprint separation, river and action corridor exclusions, simple tree/rock collision proxies. No claim of exact mesh self-intersection checks.
- Imported idle/attack A and B/run/jump clips; no fake swim fallback. Swimming is an original, explicitly authored clip on the same rig with actual changing arm and leg rotations, not motion capture and not third-party swim data. Free source packs lack that clip. Physics moves the body; real water Area3D, buoyancy, entry and exit; no teleport for replay. Manual and auto use same controller. Camera ray collision and visible water wake/splash.
- Verify two stationary attacks, jump, actual water entry, >=3m swimming, bone motion, dry exit and accepted prop constraints. Intentionally fail once, then pass. Real screenshots at all 8 phases; if visual render fails preserve evidence. Fixed fps movie is a rendered demonstration, not performance evidence. Human visual review required.
- Default auto replay; M toggles manual, WASD movement, J/LMB attacks, Space jumps, R replays. Commands (from repository root): python river_lab/tools/acquire_assets.py; godot --headless --path river_lab --editor --import; godot --headless --path river_lab -- --verify; godot --path river_lab. Windows export independent, separate evidence. Do not overwrite original CLI or valley demo.


## V0.3 mandatory quality contract (supersedes the prior faceted water convention)
Read `QUALITY_CONTRACT.md` before touching maps, animation or water. Lowpoly environment + hand-painted continuous water only. Keep terrain/collider/water depth in one provider, use explicit wade transition and actual support. No visual approval based on functional PASS. Inspect exact equipped geometry, full 60Hz clip scan and live trace; severe proxy alerts prevent motion admission. Capture all 15 action phases, compare original evidence, and require human review. See contract for additional route cases and extension boundaries.


## V0.5 battle and living river extension
The user approved V0.4 visually at 36e6578; preserve `scenes/river.tscn` as original regression scene. New candidate `scenes/river_battle.tscn` reuses the verified actor and water profile through one factory seam. Read `BATTLE_CONTRACT.md` before modifying combat or aquatic life. Actual HP can change only through active animation range/facing/LOS and actual blade-to-body proxy contact; no pre-timed damage/death. Both enemies must land real hits, defeat order must bracket actual river crossing. Fish and foam must move and remain in the physical water domain; original lowpoly geometry and painted water continue the established visual language. Visual approval of V0.4 is not automatic approval of V0.5. Keep both independent CI workflows and Windows builds.


## V0.6 creature battle and smoothness
Use `CREATURE_CONTRACT.md` and independent `scenes/river_battle_v06.tscn` for this candidate. Original V0.4/V0.5 scenes remain regression targets. Enemies must be distinct nonhumanoid geometry with actual pose motion, tell, collision-grounded locomotion and visible strike geometry; no player recolor as creature replacement. Preserve sword/creature proxy contact, real damage ledger, both directions and existing swim/shore gates. Both admitted hero clips must land. Native 60fps rendered footage and nonmovie wall-clock profiling are distinct evidence; hosted software timings never certify target GPU FPS. Fish avoidance and regroup are triggered by real player position and must stay in water. Record visual and timing limitations in reports/STATUS.md.


## V0.7 playable-first correction
Read `PLAYABLE_CONTRACT.md`. User explicitly rejected procedural creatures and auto-only experience. Do not substitute primitive geometry for authored characters. Prefer mature licensed assets with real clips, validate neutral viewpoints and provenance before admission, and report missing assets as BLOCKED. Main scene is now `scenes/river_playable.tscn`; no-flag launch MUST be manual, F1 opt-in replay, R restart. Actual external keyboard/mouse smoke mandatory; headless scripted replay does not prove controls. Whitewater must continuously follow the real shoreline on both banks, including visible foam crests and spray. Preserve old scenes, explicit regression commands, original water/swim gates and separate Windows builds.


## V0.8 fairy-tale playable abilities
Read V0.8 section of `PLAYABLE_CONTRACT.md`. No frog in active scene; mature Quaternius fox with actual source clips, no procedural enemy models. New capability layer `playable_hero_v08.gd`, `river_archery.gd` uses explicit sprint/idle tread/bow aim+release states and actual imported props. Preserve existing river movement core and old test scenes. Both isolated and live same-rig arm/head pose checks, stationary swim pause+resume and existing shore envelope must pass. OS Shift down/up and RMB down/up must produce actual state/velocity and exactly one projectile after release; real projectile test must hit enemy and be blocked by ground separately. No simultaneous sword/bow, no bow while swimming. Report rendered and target hardware limitations; do not declare art approved without user review.


## V0.9 interaction and camera candidate
Read V0.9 section in PLAYABLE_CONTRACT.md. Preserve all earlier scene paths and real damage/shore guards. Manual camera uses independent sphere-sweep solver, foliage uses per-instance Compatibility dither material. LMB tap versus drag is resolved on release, RMB aim uses center reticle. V0.9 changes use source rig proportions and palette, not procedural creatures. Actual projectile contact, real mouse drag without sword, camera fixture sphere and per-instance fade, swim sprint measured speed, screenshots of drawn bow and release, full battle/Windows CI required. User art/feel approval and target GPU remain separate. Do not publish as verified if any mandatory gate fails.


## V0.9.1 correction
Follow V0.9.1 in PLAYABLE_CONTRACT.md. Test actual held-RMB orbit through azimuth wrap (no forward-facing-toward-camera/behind-target regression), real arrow contact and old swim/shore/OS gates, HP-zero smoke and complete collider/visual cleanup on both banks. Keep all failure evidence, smoke capture and cleared-site capture, actual Windows export. No mock test or new art approval claim.


## V0.9.2 camera correction
Read V0.9.2 in PLAYABLE_CONTRACT.md. Do not conflate player physics with camera visibility. Preserve exact old OS aim facing/arrow and combat/swim/death gates. Run real imported-map stress, not only box fixtures; no claim of final aesthetic approval from projection proxy.


## V0.9.3 aim locomotion correction
Read V0.9.3 PLAYABLE_CONTRACT.md. Lower body is layered independently while aiming; planted/swing ankle targets use physical displacement and actual rig. Run legacy-red/new-green four-direction foot measurements and genuine OS RMB movement; preserve all camera, bow, death and water gates. Verify actual captures and distinguish ankle proxy from exact sole contact.


## V0.9.4 foot mesh and aim camera fix
Read V0.9.4 PLAYABLE_CONTRACT.md. Require actual skinned boot-to-terrain gap on real slopes, legacy-red/candidate-green and real OS capture-loss recovery while held RMB. Do not replace geometry/contact evidence with ankle-height-only metrics or claim exact full mesh intersection.
