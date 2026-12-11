# Exact native momentum source binding

Experimental / Draft / HOLD. A standalone mode name does not qualify a
different collision/native composition. The original synchronized 120-check
momentum oracle can now compile the exact Rapier and Parry Rust sources that
produced a completed four-library Godot candidate.

```text
python tools/physical/native_momentum_005.py build --native-candidate <package>/native-candidate.json --native-source-work <native-builder-work> --work <empty-oracle-work> --reports <oracle-reports> --cache <pinned-crate-cache>
python tools/physical/native_momentum_005.py probe --work <oracle-work> --reports <oracle-reports>
```

The native builder must have generated `native-source-inventory.json` before
compilation and checked the same inventory after all four runtime/editor
libraries completed. The probe authenticates that receipt, the four library
bytes, every inventoried wrapper/Rapier/Parry source, the original wrapper
commit and registry lock, and the actual 3D runtime feature request. It rejects
legacy candidates without that before/after source proof. A newly reconstructed
inventory does not retroactively qualify an older binary.

The original pinned crate archives supply unchanged non-Rust inputs and
licences. Every inventoried native source is overlaid byte-for-byte, including
reviewed deletions; local Parry is patched into the entire dependency graph so
the probe and Rapier cannot silently use different Parry packages. The actual
resolved feature union must equal the original wrapper union. The strengthened
oracle driver also runs locked, offline Cargo metadata against the authenticated
built wrapper itself and compares its resolved Rapier, Parry, glamx and serde_json
features directly. It records that proof separately from the requested feature
list and rejects any mismatch before compiling the oracle. Native `Real`
remains f32. The original Rust probe hash, both angular oracles, 20 scenarios,
120 checks, 0.001 kg·m²/s bound and intentional gyro-disabled control are
unchanged.

With source binding, the manifest supplies the momentum and collision source;
standalone `--mode` and `--ccd-mode` selectors are not applied again. Reports
identify the source as `exact-built-native-candidate` and retain the complete
inventory and build/library digests. Standalone stock/prior controls remain
available and separately labelled.

This is still a native oracle executable, distinct from actual Godot
application, export, extraction and hardware tests. A complete adverse result
must remain adverse. Acceptance requires all nominal cases and gyro-enabled
control to pass while the gyro-disabled negative retains its intended failure.
The exact source binding mechanism does not waive any failed physical gate.

## Why the distinction matters

Fresh state-joints-v2 measurements retain 118/120 under historical prior CCD,
with only the two intended gyro-disabled negatives. The matched stock-CCD
control retains six additional nominal angular failures. Its predecessor
state-joints-v1 has eight additional stock-CCD failures. These controls use the
same original oracle and preserve their source identities; a successful prior
CCD row cannot be attached to a stock-CCD evaluator. Final cumulative candidates
must bind and run the actual native source before they are selected.

## Auditing archived source on another machine

The native source archive preserves the original wrapper manifest, including
absolute native patch paths from its build runner. Those paths may not exist on
a different machine. Do not edit the authenticated archive in place. Use the
metadata-only relocation auditor with the original completed native package,
the extracted source archive and the completed exact-source oracle receipt:

```text
python tools/physical/audit_native_wrapper_features_005.py --native-candidate <package>/native-candidate.json --native-source-work <extracted-native-source-work> --oracle-build <native-oracle>/momentum-build.json --work <empty-metadata-work> --output <metadata-audit-reports>
```

It first authenticates the four library bytes, the build-time inventory and all
original sources. It copies the wrapper's inventoried files into separate work,
translates only the generated path-only native patch declarations, and compares
the parsed manifest to prove no other configuration changed. Locked, offline
Cargo metadata then resolves the actual native feature union, which must equal
the original source-bound oracle's union. The lock stays unchanged and all
original inputs are reauthenticated afterward. The report retains each exact
path translation, original and metadata-copy manifest hashes, full compressed
metadata and the final match or failure. It never rebuilds a native library.

File rows are compared in canonical relative-path order, with duplicate paths
rejected. The authenticated inventory bytes and digest remain unchanged. This
allows a Windows-produced inventory to be audited on Linux without mistaking
host-specific path sorting for a source change. The initial failed Windows
ordering audit and its exact helper source remain in the evidence alongside the
successful corrected audit. The original-oracle builder uses the same isolated
metadata relocation helper and accepts `--jobs 1` for resource-bounded native
probes.

Use the pinned compiler and an already populated authenticated Cargo cache.
Successful path relocation alone is not a completed candidate audit. The helper
rejects incomplete native builds and an oracle receipt bound to another native
candidate. The initial mechanism review covers actual Linux path relocation and
a synthetic Windows path-syntax control; it makes no Windows runtime claim.

## D047 workflow and D048 operational ordering review

The frozen D047 source is `acad51dde37f5440f823df06dad2811389b353e2`, with
workflow-only successor `66acdfbf22240e1f3ab88556cea5fd73db5d6397` and Actions
run [48858806038](https://github.com/techrote/ENTROPY-STATION/actions/runs/48858806038).
Its prepared 1,039 native file identities exactly match the independently
reviewed capsule-scoped native artifact. The CCD helper is the unchanged
qualified donor. The workflow keeps actual1910, full3737, original120 and the
advanced populations distinct, preserves adverse exit status, and continues
relevant diagnostics and artifact publication after a failed physical gate.

Focused review found one ordering-only defect in the separate operational990
driver: its post-build comparison used canonical source rows against an
authenticated inventory in the runner's original listing order. On the
completed D021 Windows artifact, 14 Parry row positions differ while every
path, byte count and SHA256 agrees. The same comparison succeeds directly on
Linux and both Rapier inventories. This is a reproduction of the metadata
defect using completed archived inputs, not a new D047 numerical result.

Decision D048 permits an exact two-line correction to the frozen operational
driver: import `canonical_rows` and compare against
`canonical_rows(binding["inventory"][name])`. Both completed OS packages and
their four native libraries are authenticated before and after the review.
The corrected comparison still rejects changed hashes and duplicate paths;
the original inventory bytes and digest remain unchanged.

The patch, original and corrected driver bytes, initial failing comparison and
corrected receipts are preserved under
`evidence/momentum-completion-002/scoped-wrapper-workflow-review/`.
`tools/physical/review_operational_inventory_order_005.py` reproduces that review
and refuses a driver other than the exact frozen input. A necessary Windows
advanced replay must reuse the completed authenticated native package and
source archive. It does not require another wrapper build, change physical
inputs or turn an earlier failed gate into a pass. The original120 builder
already uses canonical comparison and is unaffected by this callsite defect.
