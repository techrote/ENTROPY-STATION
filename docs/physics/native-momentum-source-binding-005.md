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
