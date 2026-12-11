# Integration and independently selectable corrections

**D055 selects D047 as the comparable Windows/Linux scoped evaluator pair. Global Draft/HOLD remains: no merge, GUI/rendering acceptance, or owner-hardware acceptance.** PR4 stays stacked on `renaissance/physical-foundation-001` at `d8ffd76e46248f51ccffbf2d2e2f374ec29ae956`.

For the ready application, use the [one-ZIP D047 owner products](delegated-completion-002-products.md). Launch **`PLAY-RECIPROCAL-SUPPORT.bat`** on Windows or **`play-reciprocal-support.sh`** on Linux. Ordinary `000PLAY.bat` / `play.sh` remains the unpaired control.

## Selection boundary and exact source identity

The selected physical freeze is `acad51dde37f5440f823df06dad2811389b353e2`. The **actual checkout compiled and recorded in the build, application and artifact receipts** is `66acdfbf22240e1f3ab88556cea5fd73db5d6397`. Its only changes from the physical freeze are the workflow and CI marker. The [source-equality receipt](evidence/scoped-wrapper-003/checkout-physical-source-equality.json) and all 1039 generated native file identities establish that distinction. The selected source union is integrated in PR4 at `8ffec3f032b5386f5229565cc020b6dac3714f0c`; later evidence, tooling and documentation do not alter its physical source.

Both OS pass actual 1910 required application checks, the separate historical 207 collision probe, and all 114 positive original native momentum checks. The deliberate gyro-disabled control retains4 passing and2 failing checks. The ordinary unpaired support control retains3 failures among6 on **each** OS. Full3737 retains the same two cutter angular failures and all 362 physical records match D021. Original operational990 retains44 failures; additional common-frame960 retains57. Original phase1080, added support720, native geometry191, index42 and added capsule geometry298 pass. See the [pair director receipt](evidence/scoped-wrapper-003/director-pair-review.json).

These are distinct populations. Historical207 overlaps the223-check baseline inside3737 and must not be added to3737 again. Native191 is a separate instrument. The scoped capsule correction improves native990 from54 to44 failures and common-frame960 from84 to57 without new failures or worse retained adverse depths. Its retained peak phase depth is2.994537 micrometres, an increase of2.9206276 micrometres, below the unchanged5mm bound.

## Source selectors versus separately packaged evaluators

The [machine-readable index](delegated-completion-002-integration-index.json) records full donor identities, argument arrays, artifacts and rejection boundaries. A source selector does not establish qualification for every combination in which the builder permits it.

| Correction | Exact source and selector | Separately packaged evidence / limit |
|---|---|---|
| Cooperative BVH scheduling | `53cca18143443ed4c56d27b8d4ab36be4105208c`; native builder `--cooperative-bvh-join`, with `--mode stock-rebuild` or `--mode capsule-bvh` | Separate historical stock/capsule evaluators exist; D047 also composes it. Original completion/publication barriers remain. Historical stock retains32/207 and474/3737; historical capsule retains6/3737. |
| Isolated Godot 4.8 compatibility | `e0f607c06aef6bd5f31b8c08a3217dd31730e281`; `native_compatibility_005.py --engine 4.8-stable` | Separate Windows/Linux4.8 evaluators pass1633core+43compatibility/editor/export checks, retaining32/207 collision failures. They contain no cooperative or momentum correction. D047/4.8 is not qualified. |
| Native momentum/support state | `ef99e48adfb7f1d4c89473465620fe3ad585b609` momentum module; native builder `--momentum-mode state-joints-v2` | Packaged within scoped D021 and D047 compositions. Actual1910 support scope is qualified; global stock-v2 and D021 rejections remain. This flag alone does not enable the application’s reciprocal motor. |
| Capsule geometry and capsule-only empty-manifold policy | `2b251ecf34d1bd82ad293e1ae860efee67709a25`; `--mode capsule-bvh --empty-contact-recycle --capsule-support --capsule-empty-scope` | Independent native geometry-control and spin-composed artifacts exist from run48855591582. Actual exported application qualification is the D047 composition. Native comparisons used state-joints-v2+cooperative baseline. The original2D and noncapsule caching policy is preserved relative to D021; it is restored from the rejected broad-empty variants. |
| Internal CCD spin transport | `d52c057d542b1ec92da293e3707c9649973f94bb`; native builder `--ccd-spin-transport` | Separately selectable source correction, packaged within D047. Requires an authenticated state-v1/state-joints-v1/state-v2/state-joints-v2 angular-state mode and reviewed CCD source hashes. No standalone transport-only exported application is claimed. Original D02120-scenario raw output is unchanged; matched lifecycle remains41/42 with the same adverse check. |
| Full selected D047 configuration | Physical `acad51dd...`, actual checkout `66acdfbf...`; complete recipe below | Comparable Windows/Linux owner products and full science artifacts. D055 scoped selection;2/3737,44/990,57/960 adverse remain. |

The capsule support patch and internal spin transport touch different native sites. The builder applies the selected union in a guarded order: capsule/BVH and state-v2 source, broad empty handling, narrowed capsule feature support, capsule-only scope restoration, then guarded internal CCD spin transport. The generated source differs from D021 in exactly the three approved native paths: Parry capsule manifold, Rapier3D pair update, and Rapier3D CCD solver. All2D native source identities match D021.

Do not enable `--relative-rotation`, `--gap-continuation`, normal-cache refresh, or any safe/plane/harder continuation derivative for the selected D047 evaluator. Those are separate rejected or pending research paths. The former narrowed donor without `--capsule-empty-scope` carries a later-observed Wren frame regression and is a historical reference, not the selected route.

## Build the exact selected configuration

Use an isolated checkout of actual source `66acdfbf22240e1f3ab88556cea5fd73db5d6397`. Keep work, output and stage directories outside the checkout; use new empty work/output directories. The native builder records all four library roles and before/after native source inventories.

```sh
python tools/physical/native_collision_build_005.py \
  --mode capsule-bvh \
  --momentum-mode state-joints-v2 \
  --cooperative-bvh-join \
  --empty-contact-recycle \
  --capsule-support \
  --capsule-empty-scope \
  --ccd-spin-transport \
  --engine 4.7.2-stable \
  --work ../d047-native-work \
  --cache ../physical-cache \
  --output ../d047-native-package \
  --profile release --jobs 2
```

A new local build produces new library identities and does not inherit byte identity from the published artifacts. The existing qualified artifacts are the appropriate choice for reproducing the delivered evaluator without compiling.

For source-stage installation, download and extract the **full science artifact**, preserve the entire outer `native/` directory and its original relative paths, and pass the lowercase `native-candidate.json`:

```sh
python tools/physical/run_lab.py --prepare-only \
  --engine 4.7.2-stable \
  --native-candidate /absolute/artifact/native/native-candidate.json \
  --stage /absolute/new-empty-es-stage \
  --cache /absolute/es-cache
```

Portable uppercase `NATIVE-CANDIDATE.json` and related files are provenance copies, not the complete installer input. Keep the engine selector matched to the artifact. Reciprocal behavior is enabled through `--es-reciprocal-support` or the actor’s explicitly selected exported property; the ordinary default remains false.

## Campaigns, retention and evidence limits

[Main D047 wrapper/science run48858806038](https://github.com/techrote/ENTROPY-STATION/actions/runs/48858806038) binds the actual checkout and four libraries on both OS. Its failure conclusion preserves the two application collision failures. Windows also retained an initial advanced-native metadata guard failure after a successful standalone compile: host inventory row ordering differed, while all path/size/SHA mappings matched.

[D048 downstream run48866772943](https://github.com/techrote/ENTROPY-STATION/actions/runs/48866772943), source `aaa60e693c9ba8240266d3fe72b3e1142b064b88`, fixes only canonical row comparison and rebuilds only standalone native oracles against the archived source. No wrapper or product payload is rebuilt. Duplicate rejection and all byte/source checks remain. Its44/990 and57/960 adversities retain a failed job conclusion; all 750 operational/phase/support/frame raw records equal Linux, and geometry191/42 differ only in timing values.

Original120 execution is attested by immutable probe source, build and pre-execution executable hashes, source/feature binding and full raw output. Its standalone executable bytes are not archived in the primary science artifact, so independent rehash of those bytes is not claimed. The four actual wrapper libraries and the four distinct downstream geometry/operational executables are independently byte-verified.

Both OS completed 12 repeated application launches,3618 checks, zero failures/timeouts with1- and2-worker configurations. Product launch receipts cover actual headless launcher completion; they do not establish visual or owner-hardware acceptance.

The [durable collision archive](https://github.com/techrote/ENTROPY-STATION/blob/e3c38c1c164b568df4b785d38e37a4eafa0591c8/docs/physics/evidence/collision-completion-002/ci-completion004007-raw-archive.json) preserves the original selected native campaign raw evidence beyond Actions retention. Compact current scientific, source and negative-control receipts remain in the repository. Download product/science artifacts before their stated10January2027 expiration.

## Mission004 and default behavior preservation

The [current preservation receipt](evidence/scoped-wrapper-003/preservation.json) verifies six files directly against `d8ffd76e...`: root dependency lock, Rapier physical/license locks, project file, and original foundation/physical-foundation workflows. All remain byte-identical. Normal staging, installation, qualification, packaging and native-builder engine defaults remain 4.7.2-stable; only the explicitly isolated compatibility builder defaults to4.8. The main scene remains `res://scenes/foundation/bootstrap.tscn`.

Both actor opt-in guards are unchanged from the prior reviewed source, and no scene enables reciprocal support. Actual ordinary exported smokes report reciprocal support false; the selected reciprocal launchers report true. Publication uses observed-head leases and fast-forward updates on the assigned or explicit experimental branches. No dependency retarget, forced overwrite, merge or owner acceptance is authorized.

## Final diagnostic boundaries and retained research

The selected product payloads and native sources are unchanged by D063. The Linux standalone72-case/504-check backfill reports486 passes/18 adverse checks (9 depth,9 near-miss reactions); all144 added motion checks pass, with zero detected stalls. Its maximum collision-enabled depth is236.613mm in `progress0_wren_yaw15_60hz`. The2m overall geometric-overlap value belongs to nine deliberately collision-masked controls, whose response/depth gate is exempt. Scope-specific raw values and all case labels are retained in the pair receipt and linked scientific receipt.

The exact later54-case/216-check query-contract program cannot compile against D047 because rejected-continuation debug APIs are absent. It executed zero scientific checks; no native adapter/API was introduced. This blocked instrument is distinct from the passed216-scenario/1080-check phase population, original native120 and both-OS application evidence. The separate spin-donor lifecycle comparison remains41/42 before/after, retaining its point-impulse effective-H adverse check.

D057 A, D058 B/A+B and D061/D062 B+C/A+B+C are rejected and remain outside the selected recipe. The completed same-worker original198/990 cost ratios for the last two routes are34.00715486 and44.54997245 versus each worker's D047 control; they are not application/frame-time measures or a matched cross-variant ranking. The corrected collision receipt is `ee58a5c1323e5b2919a6663090be1521dfcf683d`; independent peer `d381896b679f76340e2aad5a16e1ef27ec0cdb56` confirms the source/instrument/count boundaries. No further physical variant, wrapper build or integration is authorized. All additional evidence is indexed in the [compact recovery record](delegated-completion-002-recovery.json) and [selector/evidence index](delegated-completion-002-integration-index.json).
