# Godot 4.8 compatibility candidate D

Disposition: **Experimental / Draft / HOLD**. Candidate ID: `es-api-custom-4-8-005`.

The selected Godot 4.7.2 / stock Rapier implementation remains the application reference. This candidate changes the generated Godot bindings and a small mandatory wrapper interface. It preserves the locked Rapier/Parry solver sources, the existing application controls, and the original numerical requirements. Admission of collision, momentum and support changes remains separate.

## Established cause and correction

The unmodified Godot Rapier v0.36.1 editor libraries initialize against API 4.7. Godot 4.8 removes the nonvirtual `GDScriptTextDocument` methods `codeLens`, `colorPresentation` and `foldingRange`, each previously bound using method hash `3877611628`. The eager editor table generated for 4.7 therefore requests a missing 4.8 binding. The original panic remains in the retained Windows and Linux import logs; no panic suppression or editor-feature removal is used.

The exact engine API comparison is retained in [godot-48-api-delta.json](godot-48-api-delta.json). Its source engines are official Godot 4.7.2 commit `ed1daf0bf001b61586d9930840f2f1394092c079` and official Godot 4.8 commit `6b1d9928daae3867beddb1110a99468b4b09cf34`. The wrapper remains upstream commit `7bd25b62de20078419f059e6a157df5ded350902` with original transitive Cargo dependencies.

Generating bindings from the actual 4.8 engine reveals a second, independent source-level requirement: `IPhysicsServer3DExtension` now requires the quaternion 6DOF angular-target setter and getter. An API-only rebuild compiled both 2D libraries but failed the 3D trait implementation on both operating systems. The failed attempt is preserved under [compatibility-api-only-48803288114](evidence/compatibility-api-only-48803288114/receipt.json), including original raw logs and artifact digests.

Godot's exact [4.8 PhysicsServer3D documentation](https://github.com/godotengine/godot/blob/6b1d9928daae3867beddb1110a99468b4b09cf34/doc/classes/PhysicsServer3D.xml) scopes this new quaternion drive to Jolt. Other backends may ignore the setter and return identity from the getter. The correction implements that documented non-Jolt contract explicitly: the setter emits an unsupported-capability warning; the getter returns identity; existing Rapier per-axis spring equilibrium, stiffness, damping and motor parameters remain unchanged. No quaternion-drive support is claimed.

The original wrapper file must match SHA-256 `1783ae75113ad64fbaad550cc5b27e39124cf5586403fde48ea4611041d2c6f5` before the adaptation is applied. Original and candidate source files, the complete diff and the authenticated engine contract accompany each package. See [godot-48-required-6dof-contract.json](godot-48-required-6dof-contract.json).

The additional 43-check fixture creates real Rapier bodies and a native 6DOF joint, exercises the new interface, verifies all legacy axis parameters and flags before/after the call, and advances the actual joint. It requires the explicit warning and the documented getter result. The two new drive-force/torque-limit enum parameters are also documented as Jolt-only; this candidate does not introduce those new drive capabilities.

## Qualification and capability boundaries

The local four-library build passes clean Godot 4.8 editor import, ordinary editor startup/shutdown, and all original application suites. The first corrected hosted build independently passes those checks on both Linux and Windows, and executes the actual extracted portable export on both operating systems. Exact source, native manifest, build, archive and result identities are retained in the [hosted evidence receipt](evidence/compatibility-ci-48807095757/receipt.json).

| Observation | Local Linux | Hosted Linux | Hosted Windows |
|---|---:|---:|---:|
| Unmodified stock 4.8 editor control | Import failed, retained | Import failed, retained | Import failed, retained |
| Corrected normal editor import | Pass | Pass | Pass |
| Editor registered-extension identity | 5 checks, 0 failures | 5 checks, 0 failures | 5 checks, 0 failures |
| Active game-mode Rapier2D/3D identity | 5 checks, 0 failures | 5 checks, 0 failures | 5 checks, 0 failures |
| Original application program | 1,633 checks, 0 failures | 1,633 checks, 0 failures | 1,633 checks, 0 failures |
| New 6DOF compatibility boundary | 43 checks, 0 failures | 43 checks, 0 failures | 43 checks, 0 failures |
| Original adverse collision cohort | 32 failures / 207 checks | 32 failures / 207 checks | 32 failures / 207 checks |
| Actual extracted native export | Not claimed for local build | 6 checks, 0 failures | 6 checks, 0 failures |

Both hosted columns refer to workflow `48807095757`, application source `c48a96d7c0fff5b4e81d298d2aa439a4a286e0e3`, tree `9d6f4544a78fc3346cabc8e68b318a77d85f35c9`. Every original suite completed without timeout. The machine-readable [compatibility qualification index](compatibility-qualification-index.json) separates editor, game, export and unresolved physical capabilities.

An independent repeat, workflow `48808326194`, passes the same 1,633 original checks, 43 compatibility checks, both five-check identity probes and the six-check actual extracted export on each OS. It uses source `e0f607c06aef6bd5f31b8c08a3217dd31730e281`, tree `2714702845fc1836ee4e7fb6c8aa732f8acea0b7`, and includes distinct candidate-specific portable filenames. Its [receipt](evidence/compatibility-ci-48808326194/receipt.json) preserves original reports and logs as lossless gzip payloads, with both compressed and uncompressed hashes. The 32/207 adverse failures remain on both platforms.

The retained 32 adverse collision failures establish that compatibility success does not admit this stock-physics candidate as a corrected collision backend. Native momentum and dynamic-support closure are also outside this compatibility change. No historical penetration or angular-momentum bound was relaxed.

The editor deliberately ignores the gameplay `override.cfg`. Its ordinary `PhysicsServer2D`/`PhysicsServer3D` instances therefore retain the editor's `DEFAULT` configuration. The editor probe observes actual registered Rapier classes and their static version identities through a temporary `EditorPlugin`; it restores the original project bytes and observes normal plugin shutdown. The game-mode probe requires active Rapier servers and the exact candidate version. Because a headless game run made with the editor executable can select its editor-feature native libraries, the separate actual export is required to exercise the runtime/export library selection.

The original Windows native-stall investigation is a separate scheduling problem; this compatibility candidate changes no scheduling source and does not claim to fix it. The stock symbol inventory is preserved in [windows-stock-symbol-inventory.json](windows-stock-symbol-inventory.json). A green compatibility workflow must be read alongside its explicit collision-suitability result.

## Matched allocator/control performance

The unchanged original scaling fixture was replayed A/B/A/B on one Linux host, with child processes pinned to CPUs 0 and 1. A uses stock Godot 4.7.2/Rapier; B uses the local corrected Godot 4.8 package. The runner authenticates both stages and compares the exact bytes of 39 relevant application, scene and fixture files. All four runs pass the original 130 checks, including cached/uncached allocation and force/torque equivalence. The [raw logs and comparison receipt](evidence/compatibility-callback-abab/receipt.json) retain every population size and both repetitions.

| 32-vessel aggregate callback mean | A: selected 4.7.2, two runs | B: corrected 4.8, two runs |
|---|---:|---:|
| 2D, cached | 8.69 / 10.09 ms | 7.67 / 10.11 ms |
| 2D, uncached control | 19.19 / 15.41 ms | 14.42 / 18.58 ms |
| 3D, cached | 11.49 / 10.15 ms | 8.49 / 11.34 ms |
| 3D, uncached control | 19.40 / 20.40 ms | 16.80 / 22.44 ms |

The cached implementation remains equivalent and its means remain lower than each same-run uncached control. Overlapping ranges and large tail variation prevent a reliable engine-speedup or frame-budget claim from two observations per variant. These are aggregate script/control callback costs from 120 sampled frames per cohort on a shared headless host. They exclude isolated native solver and renderer work and establish no owner-hardware or total application frame-time acceptance. No incomplete or timed-out run contributes a timing result.

## Exact generated inputs and reproducibility

Runtime/export and documentation-enabled editor libraries are separate builds in both dimensions. Runtime features are `serde-serialize,parallel,single-dim2,api-custom` or the corresponding `single-dim3`; editor builds add `register-docs`. Rust is pinned to `1.94.0`. The upstream release profile remains optimization level 3, fat LTO, one codegen unit and stripped debug information. The wrapper package version gains the explicit candidate suffix so the loaded native code reports its research identity.

The root package identity is the only lock change in this compatibility candidate. Every transitive registry entry must equal the original lock, and all 121 crate archives are checked against their original Cargo checksums. Native binary hashes, complete feature trees, command results, exact engine/archive identities, original/resolved locks, wrapper patches and original notices are retained. Compiler-distribution standard-library notices are preserved separately from the crate inventory.

The two hosted rebuilds also allow an exact repeatability comparison. All four complete Linux native files are byte-identical between the runs. The Windows files differ by 23–24 bytes each; a read-only PE comparison proves that every changed byte lies inside a COFF timestamp, debug-directory timestamp or CodeView GUID field. The executable `.text`, data, unwind and relocation sections match exactly. These original Windows DLLs retain their distinct complete hashes; no binary normalization or replacement is performed. The reproducible comparison is implemented by `compare_native_builds_005.py`, which authenticates both entire artifacts and every manifest-declared native file before classifying differences. See the [Linux](evidence/compatibility-ci-48808326194/linux/repeat-build-comparison.json) and [Windows](evidence/compatibility-ci-48808326194/windows/repeat-build-comparison.json) records. This establishes the observed repeatability boundary of these builds, not universal reproducibility across toolchain or host changes.

Pinned godot-rust 0.5.5 uses JSON generation; it does not use bindgen or Clang. It consumes `extension_api.json` **with documentation**, which differs from the smaller initial API comparison dump. For the FFI interface it selects the checksum-authenticated `gdextension-api` 0.5.1 prebuilt JSON through Godot minor 7 and dumps the actual engine interface for newer minors. This selection rule is recovered from the authenticated `godot-bindings` source.

`native_api_provenance.py` retains those exact inputs, compares them with real Cargo `OUT_DIR` files, and saves the generated Rust FFI/table files. For the local 4.8 build, the class API hash is `a99469724c000c957c2f240e10ca4545c31885f9a8270364a52a06d1093850b9` and the interface JSON hash is `24bf12720a6fdef3f9d270c792c5abe9ef5f645d67335615383d7e42d77143f3`. Four actual Cargo JSON witnesses match. The original 4.7.2 collision package independently matches its own documentation-bearing API and authenticated prebuilt interface.

Completed native packages remain immutable. Where a package predates that capture helper, its actual retained generator inputs are supplied as a separate derivation supplement bound to the original build, manifest and all four binary hashes. The initial no-documentation JSON and C header are retained as comparison evidence, without labeling them as the Rust generator's complete inputs. A historical hosted runner whose `OUT_DIR` was not preserved cannot be retroactively described as having supplied a witnessed Cargo-output capture.

One local build attempt exhausted the shared scratch filesystem during the final static archive write. Its failure log and build receipt were retained before retrying. The successful retry used the same compiler, source, dependencies, features and engine; the first three native output hashes were unchanged. This was a storage failure, not another API or numerical failure.

## Building, selecting and integrating the candidate

Use a disposable work/output/cache directory, outside the application checkout. The source-selected engine pin remains unchanged.

```sh
rustup toolchain install 1.94.0 --profile minimal
python tools/physical/native_compatibility_005.py \
  --engine 4.8-stable --work /absolute/native-work \
  --output /absolute/native-package --cache /absolute/toolchain --jobs 2
python tools/physical/qualify.py \
  --engine 4.8-stable --native-candidate /absolute/native-package/native-candidate.json \
  --stage /absolute/qualification-stage --cache /absolute/toolchain \
  --output /absolute/qualification-evidence
python tools/physical/package_evaluator.py \
  --engine 4.8-stable --native-candidate /absolute/native-package/native-candidate.json \
  --stage /absolute/export-stage --cache /absolute/toolchain \
  --output /absolute/portable-evidence
```

The commands are also available in the separate Windows/Linux compatibility workflow. On Windows use native absolute paths and the MSVC Rust target. The host compiler/linker and engine binary identities remain part of each platform's evidence; binaries from one platform or build are never relabeled as another build.

The generic native-candidate installer preserves the original stock dependency receipt and adds a separate checked replacement ledger. It verifies both dimensions, both library roles, build/source hashes and engine/platform compatibility. Export packaging retains dimension-specific native filenames and verifies the actual extracted program's engine version, both Rapier versions, scene initialization, docking and single actor authority. Candidate ZIP names include their candidate ID and manifest digest; stock package names remain unchanged.

Mission 004 and its successor can select this native manifest in an isolated staging/export lane without changing actor/domain/control interfaces. Combining it with collision, scheduling or momentum patches requires its own source/patch identity and fresh qualification. The existing production reference, predecessor and active sibling dependencies remain unchanged.

## Recoverable evidence

- [Local Linux qualification and exact native records](evidence/compatibility-linux-local/receipt.json).
- [Intermediate Windows/Linux stock-import and API-only failures](evidence/compatibility-api-only-48803288114/receipt.json).
- [Passing hosted Windows/Linux receipts and raw results](evidence/compatibility-ci-48807095757/receipt.json).
- [Independent repeated Windows/Linux qualification and native byte comparison](evidence/compatibility-ci-48808326194/receipt.json).
- [Matched A/B/A/B allocator/control comparison](evidence/compatibility-callback-abab/receipt.json).
- [Corrected hosted workflow 48807095757](https://github.com/techrote/ENTROPY-STATION/actions/runs/48807095757), exact source `c48a96d7c0fff5b4e81d298d2aa439a4a286e0e3`.
- Hosted Linux artifact `16535752626`, SHA-256 `037b7f63fde6d58244bb19ed7827537d244b8690f4388ccd242f3e23f6514a3a`.
- Its actual extracted portable ZIP is `ENTROPY-STATION-Physical-linux-4.8-stable.zip`, 69,058,492 bytes, SHA-256 `6e92ae6adf7c245026bdaa7a047fc7d3561d12071e4e8a2680855bbd72d58ba1`; 408 payload files were verified. This early filename predates the later candidate-specific naming change.
- Hosted Windows artifact `16536618834`, SHA-256 `47a8f3ef23d7e401b222730ce3967338d36a6f255e4a829209737d92249330d2`.
- Its actual extracted portable ZIP is `ENTROPY-STATION-Physical-windows-4.8-stable.zip`, 75,995,969 bytes, SHA-256 `b0716bd66dd91b574c981c84b637493dde250cdfa7b2645aaf72dba71eb07d8e`; 410 payload files were verified. Both exports were executed from extracted paths containing spaces.
- The repeated hosted Linux evaluator is `ENTROPY-STATION-Physical-linux-4.8-stable-es-api-custom-4-8-005-f82eaf2cfcfa.zip`, SHA-256 `ada2099e3106282e0857b51c3e016f6634ec5794d5f6e55755ef90ddfed4153b`.
- The repeated hosted Windows evaluator is `ENTROPY-STATION-Physical-windows-4.8-stable-es-api-custom-4-8-005-6d607ccc7bcd.zip`, SHA-256 `4f1ef689f74a9942e1b5db37e0378b202e8c2028d42bf5714ab9b0752cd9847d`. The two repeated artifacts are `16536357476` and `16537967387`; their complete authenticated archive digests are in the receipt.
- [Current upstream history recheck](native-upstream-recheck.json). No later upstream CCD or capsule-manifold correction appeared in the retrieved source histories; the pinned wrapper release remained v0.36.1.

Retain packages and supplements together with the draft delivery. None of these results supplies Windows 11 / Ryzen 5 5600X / TITAN RTX rendered owner acceptance.
