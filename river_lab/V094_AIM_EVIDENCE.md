# V0.9.4 aim preview: imported clips must earn their place

The default scene still runs its existing V0.9.3 gait. Launch the same manual scene with `-- --aim-v094` to compare the imported-clip preview. This preview only overlays the six lower-limb rotations of the existing Knight. It is not cross-vendor retargeting, a release, or a replacement for corrective IK.

Godot 4.5.2, actual River Lab scene, unchanged physics/controller inputs in the shared automated four-direction probe (not physical mouse input):

| Variant | Aim motion | Cumulative minimum ankle movement / body travel | Existing four-direction gate |
| --- | --- | --- | --- |
| Default V0.9.3 | Procedural plant/swing | 0.072 | pass |
| Opt-in V0.9.4 | Four imported directions, blend only | 0.934 | fail |

V0.9.4 was applied for 176 moving ticks. Stop settled and the existing bow pose/arrow proxy passed, but all four directions individually missed the old slip threshold. That statistic measures the smaller horizontal ankle movement across both feet per tick, not mesh sole slip; it is useful for a matched comparison, not visual sign-off. Preserve this failed clip-only result. Next: use the clip to drive leg motion and stance phase, then correct only the contact and pelvis, and retest before enabling it by default. Validate diagonal reversals, slope, ordinary RMB input, camera and release separately before distribution.
