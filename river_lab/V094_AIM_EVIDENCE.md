# V0.9.4 aim preview: imported clips must earn their place

The default scene still runs its existing V0.9.3 gait. Launch the same manual scene with `-- --aim-v094` to compare the imported-clip pilot. Add `--aim-v094-no-contact` after the same separator for the clip-only negative control. This preview only overlays the six lower-limb rotations of the existing Knight. It is not cross-vendor retargeting, a release, or a replacement for corrective IK.

Godot 4.5.2, actual River Lab scene, unchanged physics/controller inputs in the shared automated four-direction probe (not physical mouse input):

| Variant | Aim motion | Cumulative minimum ankle movement / body travel | Existing four-direction gate |
| --- | --- | --- | --- |
| Default V0.9.3 | Procedural plant/swing | 0.072 | pass |
| Opt-in V0.9.4 | Four imported directions, blend only | 0.934 | fail |
| Opt-in V0.9.4 | Same clips plus supporting-foot correction | 0.327 | pass |

The clip-only layer was applied for 176 moving ticks. Stop settled and the existing bow pose/arrow proxy passed, but all four directions individually missed the old slip threshold. That statistic measures the smaller horizontal ankle movement across both feet per tick, not mesh sole slip; it is useful for a matched comparison, not visual sign-off. The correction estimates support from relative clip foot height, transfers the planted foot with hysteresis, and preserves the original bend plane and swing. It improved on clip-only but still trails the default on this proxy; do not promote it just because it passes. This is not exact sole contact or a pelvis solve. Validate diagonal reversals, slope, ordinary RMB input, camera and release separately before distribution.
