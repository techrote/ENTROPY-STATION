# ES-007 independent Windows evaluator admission review

**The Windows a84 evaluator is suitable for early Experimental / Draft / HOLD
owner evaluation. This is not owner hardware, final graphics or production
admission.** The reviewer used the already acquired artifact and launched no
additional native process.

## Exact identity and byte custody

The selected product is commit `a84cc445f2415954938030e1c5113027fb87684f`,
tree `06315e0a13c2bc9f5ba2f07f4bde02f3defea1f7`, independently authenticated
through GitHub. Dedicated run **48899478691** and Windows job **150386499432**
completed successfully. Artifact **16582860899** names that exact commit.

The inner owner product, `ENTROPY-STATION-ES007-windows-a84cc445f241.zip`,
contains **215,813,036 bytes** and independently hashes to
`198a5070640066cd84c9e8b1e177ad1e26203081c3c97573e2d3d2313952887d`.
The acquired GitHub artifact wrapper hashes separately to
`903be73a53aab794fc1f1f226806169f05cd6c18f9c0af138a949faf2621150e`,
matching GitHub's artifact metadata. The wrapper and the owner ZIP are different
files and their hashes must not be interchanged.

The reviewer read the actual inner ZIP, compared its embedded manifest to the
extracted receipt, and independently checked:

| Content class | Verified items | Result |
|---|---:|---|
| Canonical source files | 173 | SHA-256 matches; Git blob hashes match the published tree |
| Derived numerical assets and descriptors | 41 | Exact derived manifest hashes match |
| Native imported runtime resources | 70 | Exact hashes match |
| Native dependency files | 8 | Exact hashes and pinned dependency receipt match |
| Godot executables | 2 | Exact engine hashes match |

There were **zero mismatches**. Source checks use canonical Git object bytes,
not the Windows checkout's newline representation. The corrected build records
an empty `import_line_ending_normalization` list: this run preserved canonical
bytes directly, without invoking the narrow repair fallback. The original
preview's import-descriptor custody failure remains retained separately.

## Native dependency and control evidence

The packaged backend is the pinned `godot-rapier-2d-single` **0.36.1**, source
`7bd25b62de20078419f059e6a157df5ded350902`, archive SHA-256
`2fbe3bf3a4a528c9b9b845a9511a1e51415030f06e335f93d1ae93ce5ae5d870`.
The actual Windows runtime DLL matches
`8f5888da4b02af0f2266f5340d7de231a2ef5c5b3f8a04192e8490018fe43188`.
The product explicitly selects Rapier2D, the authenticated
`physics/rapier/solver/num_threads=1` setting and 64 pixels/metre.

The packaged-source receipts report **42/42** native physical cases,
**10/10** Assisted body-axis approach cases, **23/23** district contact cases,
**42** complete route gates and **50/50** derived material identity/registration
conditions. All source hashes in the physical, approach and contact receipts
match the package manifest. The native receipt now also embeds the actual a84
commit rather than the preview's omitted commit argument.

The complete expedition uses the selectable Vector aid for flight; the focused
ordinary approach separately proves default Assisted turn/thrust/lateral/brake
and physical landing. Neither automated pilot is a manual owner control-feel
assessment.

## Actual extracted launcher scope

The Windows runner executed the shipped **000PLAY.bat** from a separately
extracted directory with spaces in its path. The command explicitly included
`--headless`. It returned zero with no reported script/startup error and
completed **300 physics ticks** with four actors and actual
`RapierPhysicsServer2D` authority.

The runtime receipt reports `display_server=headless`,
`renderer=gl_compatibility` and an empty renderer-device field. The renderer
setting names the ordinary configuration; **it is not a graphical adapter
qualification**. This confirms native Windows packaging and launcher behavior,
not interactive Windows rendering, NVIDIA TITAN RTX performance, or sustained
owner-frame-rate targets.

Linux job **150386498949** also completed all evaluator steps, including its
headless extracted launcher, in the same source run. Its independently reported
inner ZIP identity is retained in the platform CI metadata; the detailed
byte-by-byte review in this document is specifically the acquired Windows ZIP.

## Recommendation and remaining scope

Offer this a84 single ZIP as the early owner evaluator while preserving
Experimental / Draft / HOLD. Final post-a84 presentation/reset refinements need
their own exact-candidate receipts. Actual final rendered images and any native
Windows graphical probe must be reported separately, with the actual rendering
device identified. No merge or production admission is authorized.

The full machine-readable review is
`a84-windows-independent-review-007.json`. It was completed in the replacement
executor using existing acquired bytes; no duplicate download, upload or native
campaign was performed by the physical specialist.
