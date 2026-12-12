# ES-007 independent preview01 custody review

**Recommendation: preview01 Linux is suitable for Draft/HOLD owner evaluation
within its recorded scope. Final artwork, Windows delivery and owner hardware
admission are separate gates.** This bounded specialist review does not own
packaging and does not authorize merge or production admission.

## Published source and package identity

Authenticated GitHub Git-data identifies commit
`b2050b6f78f87a9ba1ea79fd687ddbfc22369621` and tree
`cc8d87331cb381328937c8eaba716db9326371bd`. The integration checkout matched.
Before the executor interruption, the reviewer independently compared every one
of the **157** source file hashes in `delivery.json` against that published Git
tree: no differences. The local Linux product ZIP contained **133,232,268 bytes**
and independently hashed to
`82fbcbcbed0d711ddd09a1ef12db33ce5193c32b2529499ac2f09db248fd236f`, matching
`PACKAGE-RECEIPT.json`. No duplicate artifact download or platform launch was
performed by the reviewer.

`preview01-independent-review-007.json` preserves these comparisons and exact
hashes of the reviewed receipts. The package owner's extracted-launch record
shows the actual shipped launcher ran 300 completed physics ticks with four
actors, `RapierPhysicsServer2D`, configured native workers=1, and no startup
error. Extraction source, engine, native and generated-resource hashes were
verified by the packaging process before that launch.

The local ZIP digest is not the GitHub artifact wrapper digest and is not
assumed to match a separately generated CI product ZIP.

## Evidence consistency

The staged product passes **42/42** native physical cases, **10/10** default
Assisted body-axis approach cases, **23/23** district contact/authority cases,
and **42** complete route gates with no failures. Every source digest in the
three hashed physical receipts matches the exact package source manifest.
The default approach uses ordinary body-axis turn/thrust/lateral/brake controls;
the full route explicitly uses selectable Vector assistance for flight.

The old committed district-contact receipt predates subsequent `game.gd` and
`habitat_bridge.gd` refinements. It remains a historical scoped receipt; the
staged product contact rerun supplies current-product evidence. The historical
native 42-case source and the default approach source are byte-identical to
preview01 for their recorded files.

The new preview native receipt has `source_revision=UNSPECIFIED` because the
packager omitted the test's optional commit argument. This is a metadata
omission, not an unknown source: its six file hashes all match the exact package
manifest and the enclosing package identifies the commit/tree. Integration is
passing the explicit commit argument in the next candidate. The raw preview
receipt is not rewritten.

## Authenticated native worker setting and withdrawn historical scope

At authenticated Rapier source commit
`7bd25b62de20078419f059e6a157df5ded350902`, file
`src/servers/rapier_project_settings.rs`, blob
`fe09b369f9affd0909f548c6aa9906a9a3f6791c`, the registered worker key is
`physics/rapier/solver/num_threads`. The same literal occurs in the verified
Linux native runtime whose SHA-256 is
`f07d1c47f36004d717d62fc59052f520e4fee5a17f9ae410615e364f0d402b3a`.
The product sets the valid key to 1. Rapier also supports a positive
`GODOT_RAPIER_NUM_THREADS` runtime override; that override was unset in the
reviewed local environment.

The specialist's older isolated harness instead wrote
`physics/rapier/parallel/num_threads`, an unregistered key. Its effective worker
count was therefore not established. **Earlier one-worker descriptions of that
isolated campaign are explicitly withdrawn.** Its physical observations and
adverse results remain intact. The staged product rerun uses the correct key
and is the worker-specific product evidence. Historical campaigns are not rerun
or retrospectively relabelled.

## Foundation CI adverse result

Authenticated foundation run **48895939035** failed on both operating systems.
The independently read Ubuntu job **150374336139** failed in
`tools/validate_foundation.py` with `ValueError: bootstrap main scene`: it
required `res://scenes/foundation/bootstrap.tscn` as the ordinary main scene.
The corrected product deliberately launches
`res://scenes/reclamation/mooring_loom.tscn` instead. This is an obsolete launch
assumption, not a 3D collision gate, native crash or CI environment failure.
Integration is retaining the historical failure and isolating the old foundation
smoke fixture while validating the required ES007 ordinary entry point.

## Preview product CI and Windows extraction adverse

Authenticated dedicated run **48895939219** finished with overall failure.
Its Windows job **150374337136** logged successful source import, infrastructure,
physical actors, default body-axis approach, keyboard routing, cumulative route,
district contacts, ordinary launch and engine notices. It then failed:
`Extracted source custody mismatch: art_source/reclamation/actors/buggy.png.import`.
There is no successful extracted Windows launcher receipt for this preview.

Integration identified newline-only rewriting of PNG import descriptors by the
Windows editor as the cause and is narrowing correction to proven
newline-equivalent metadata. That correction and a successful extracted
`000PLAY.bat` execution must be qualified in a later exact candidate; they are
not inferred from the preceding passing gameplay tests.

GitHub retained Windows adverse artifact **16580132667** and Linux artifact
**16579809615**, both naming the exact preview commit. Their outer artifact
digests are recorded separately in the JSON. No Windows product admission is
recommended from this failed preview.

## Admission limits and recovery

Native headless execution, automated feedback pilots and extracted-launch smoke
do not establish rendered 60 FPS on a TITAN RTX or subjective owner control feel.
The review accepts the recorded source/package/evidence relationship for this
Linux preview only. Final-source artwork changes require their own cumulative
receipts, and the requested Windows ZIP must have its own native Windows and
actual extracted `000PLAY.bat` evidence. Disposition remains Experimental /
Draft / HOLD pending owner evaluation.

This document was reconstructed through GitHub after the shared executor went
offline. The local Linux comparisons above were actually completed before that
interruption; no new local test or archive hash is claimed afterward.
