# SCENE_QUALITY_CONTRACT v0.1 (experiment; provisional until visually reviewed)

Mandatory for subsequent scene agents; preserve the V0.2 baseline. A run passing is not artistic acceptance. No final product art style chosen.

## 1 Asset admission
- Record title, author, original URL, license evidence, exact revision/pack hash, file/dependency hashes, units, triangles, texture size, material count, rig, clip inventory and derived processing. No unlicensed or paid content. Poly Haven CC0; credit "Powered by Poly Haven" for its API. KayKit CC0. Fail closed for missing data.
- Normalize meter units and up-axis, keep original source, do not apply arbitrary scale to skin joints. Character height ~1.7 m, eyes ~1.55 m; door clearance >=2.1 m, tree/rock dimensions appropriate to natural context. Verify silhouettes at near/mid/far cameras.
- Scan models: candidate 1K PBR maps, near hero geometry <=150k triangles per rock, <=20k per fern clump, sapling <=450k only in small isolated sample; mature high-detail trees require reduction/LOD before mass scattering. Do not use millions of triangles per repeated tree. Track instance count and material slots.
- Materials: albedo sRGB, normals and roughness linear, use metallic=0 for soil, bark, foliage and rock. Never multiply a linearized vertex color by an untracked additional gamma conversion. Keep original texture colors and record intentional tint. Do not mix arbitrary stylized and photoreal assets at the same level without a review.

## 2 Geometry and placement (machine gates)
- Sample the actual triangulated terrain rather than analytic continuous height. Use the same grid diagonal as collision.
- Measure transformed bounds, anchor contact point and footprint separately; do not use foliage canopy as trunk collision. For trees trunk footprint radius ~0.07*height clamped 0.2..0.55; shrub and rock footprint based on AABB.
- Protect routes with radius + 1.3m clearance, river with radius + 6.8m, bridge approaches and cave corridor by explicit exclusion; reject excessive slope spread. Check accepted footprints for overlap with 0.12m gap. Record rejected reasons, actual accepted placements, contact residual. Distinguish intentionally overlapping architectural joins and canopy contact from accidental solid intersection. These are proxy checks, not full triangle-level guarantees.
- Ground contact tolerance target +/-0.12m (trees/shrubs); rock burial permitted up to 0.20m; inspect steep slopes; structural floors require terraces/foundation. Tree trunks and substantial boulders require explicit simple colliders, never dense dynamic mesh collision. Test collision via player and ray queries. Avoid scenery colliders on traversable routes.
- Cave is real open-ended shell with roof and sides, physical collision and terrain floor; no black plane. Verify roof hit, side hit, actual traversal without teleport inside and camera visibility. First shell is a technical prototype, not a natural mountain cave art pass.

## 3 Lighting and visual gate
- Freeze resolution, camera pose, renderer, time/seed and input state for before/after. Fixed exterior and cave viewpoints. For each PNG record luminance P05/P50/P95, fraction RGB all >=250, dark pixels, saturation distribution in a fixed non-sky ROI. Provisional exterior high-clip alert >2%, low saturation median alert <0.10. Interior darkness evaluated separately; do not fake screenshot brightness or adjust images after rendering.
- Lighting/texture/material changes require actual screenshot comparison. No single histogram replaces art review. Check shadows direction, sky/terrain balance, texture tiling, albedo contrast, silhouette, sky horizon, contact shadows and camera intersections. Record artifact and human-review status. Never fix one bad exposure by indiscriminate color desaturation.
- Distant silhouette uses actual mesh, fog separates layers; outside playable region no collision. Do not use a screenshot backdrop.

## 4 Rig and animation
- Import real Skeleton3D + AnimationPlayer clips from a matched rig. Log bone count, idle/walk/run names and transition. Physics moves body; use in-place motion, inspect root translation/foot sliding. Character visual anchored at capsule foot, not capsule center. Camera collision ray excludes player. Verify actual movement with animation, inspect feet, clipping, orientation. Pending human review for motion quality.

## 5 Iteration gate
- Run baseline G0 and V0.2 tests, candidate placement rule test and real scene tests, window capture, export where configured. Save logs even on failure. Each feature has scope and regression; preserve fixed screenshots. Actual model quality and target GPU performance remain separate. Document failures, candidate budgets, and exceptions in STATUS.
