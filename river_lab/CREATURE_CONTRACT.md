# River Creature Battle V0.6 — extension contract

Baseline: V0.5 tested at 90fcd585152f09d269c426708b43531eb3600427 (run 48010889750); V0.4 user-approved technical/visual sample remains unchanged. Candidate `scenes/river_battle_v06.tscn` uses a separate actor subclass, creature model, and river-life extension. Do not overwrite either previous scene.

## Creature assets and motion
- Two original lowpoly creatures, turquoise water slime and brown/cream otter. Neither may instantiate a humanoid Knight mesh or reuse its skeleton as a hidden stand-in. Explicitly retain the true source of all imported player/environment assets and original creature/fish geometry.
- Slime: wide rounded body, facial features, gel gradient and droplet crest, squash/stretch, tell, physical bounce and recoil/settle. Otter: distinct rounded animal silhouette, cream muzzle/chest, ears, four moving paws, animated tail, anticipatory pounce and tumble. Smooth pose tracks are actual node transforms, not fake screenshots or swapped textures.
- Collider movement uses physics, dry bank guard, visible strike geometry. Damage requires active-time range/facing/LOS and an actual creature-strike vertex vs hero capsule gap <=0.12 m or actual sword vertex vs creature posed ellipsoid gap <=0.22 m. Preserve one damage event per swing/target and separate exact geometric collision limitations. No timer-damage, fake enemy deaths, hidden human stand-ins, or bypass of V0.4 pose/shore gates.
- Hero uses existing audited source chop and stab clips with 1.20x speed, at least 0.10 s attack blend and a 0.16 s input buffer. Both clips must actually land in the replay. Measure contact at current animation position; adjust spacing/clip if misses rather than inflate accepted gap. Both creatures must strike hero and be defeated on opposite banks. Verify full actual forward/reverse crossing and original scene regression remains separate.
- Only actors pause on hit for ~0.05 s (3 physics ticks); water, camera and hit effects continue. No global time scale. Verify hit-stop count and total paused ticks; do not interpret purposeful pause as a performance frame stall. Preserve attack pose checks and no root drift.

## Living river
- Maintain the lowpoly environment / hand-painted water contract and physical water provider. Fish move in shallow lanes with visible tail motion. The actual player causes avoidance, then return to school; require recorded flee/regroup events, depth envelope valid and no fish entering dry land. Actual grounded stream rocks, stronger pooled spray/foam, reed clumps outside crossing. No gratuitous realistic assets.
- Check both replay directions, both species' pose motion and valid contact samples, ordered ledger, shore/swim gates, finite dynamic water data and distinct captures.

## Smoothness verification
- Real Godot 60 Hz physics; native movie capture at 60 fps (not frame interpolation or speed-up). Verify ffprobe stream frame count and fps. Record fixed movie renderer and actual frame timing separately.
- Real graphics window without movie recording, wall-clock render frame interval and CPU time of actual physics tick; capture median/p95/max/sample count and renderer. Hosted software renderer is NOT target GPU evidence. No guarantee of RTX 5060 performance until target hardware is profiled. Avoid using movie-encoding duration as fps. Human review of motion and camera remains mandatory.
- Run Linux bidirectional replay, native 60fps movie and actual realtime profiling, independent evidence review, and isolated Windows release smoke. Save reports and previous failed runs. V0.6 remains candidate until user review.
