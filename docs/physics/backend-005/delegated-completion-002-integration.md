# Preservation and independent donor index

**Draft / HOLD. No merge or owner hardware acceptance.** The production predecessor remains `d8ffd76e46248f51ccffbf2d2e2f374ec29ae956` on `renaissance/physical-foundation-001`. PR4 stays stacked on that exact base.

## Verified preservation

The [read-only preservation receipt](evidence/delegated-completion-002-preservation.json) compares the selected predecessor, published PR tree and frozen D021 tree. These six files are byte-identical: root `dependencies.lock.json`, Rapier physical and license locks, `project.godot`, and the original foundation/physical-foundation workflows. Staging, installation, qualification and packaging retain default engine `4.7.2-stable`. Root main scene remains `res://scenes/foundation/bootstrap.tscn`. The separate compatibility builder explicitly targets4.8 and does not change these defaults.

Both actor adapters enable reciprocal support only through the explicit `--es-reciprocal-support` argument or their exported property. No scene sets that property. The ordinary branch retains the predecessor force/torque/reaction/jump operations; its added clear operations do not publish an exchange. Authenticated ordinary exported runs report reciprocal support false. Reciprocal launchers report it true. Source staging rejects the original checkout, its ancestors/descendants and nonempty destinations; installing research native libraries requires an explicit candidate manifest.

## Exact independently selectable donors

Use the [machine-readable index](delegated-completion-002-integration-index.json) for complete40-character source identities, builder arguments, artifact links and rejection boundaries.

| Donor | Exact source | Builder selection | Accepted scope / retained limit |
|---|---|---|---|
| Stock collision + cooperative scheduling | `53cca18143443ed4c56d27b8d4ab36be4105208c` | `--mode stock-rebuild --cooperative-bvh-join` | D018 scheduling;32/207 and474/3737 collision failures retained |
| Historical capsule/BVH + cooperative scheduling | Same53cca181 source | `--mode capsule-bvh --cooperative-bvh-join` | D018 scheduling/original207;6/3737 retained |
| Isolated Godot4.8 compatibility | `e0f607c06aef6bd5f31b8c08a3217dd31730e281` | `native_compatibility_005.py --engine 4.8-stable` | D018 core1633+compatibility43/editor/export;32/207 retained; no cooperative/momentum correction |
| Capsule + state-joints-v1 reference | `d2fa5265c9804dd8f65190442d517483e330e48f` | `--mode capsule-bvh --momentum-mode state-joints-v1 --cooperative-bvh-join` | Reference with1/3737 collision and2/148 support failures |
| D021 scoped support | `783194e1d51a4d90044822ea941452f90aaadaa8` | `--mode capsule-bvh --momentum-mode state-joints-v2 --cooperative-bvh-join` |1910 and exact native120 positive/control classification pass; GLOBAL selection rejected D031,2/3737 |
| Narrowed capsule source | `940f0587c22e2feaee2da6a50d8003c2095ab6be` | `--mode capsule-bvh --empty-contact-recycle --capsule-support --cooperative-bvh-join` | Scoped geometry/index/phase/body-order evidence; legacy198/990 remains45 adverse; no qualified v2 wrapper composition |

The common native builder is `tools/physical/native_collision_build_005.py`; compatibility uses its named separate builder. All rows use4.7.2 except isolated4.8. For D021 omit every new collision flag. For narrowed capsule omit relative-rotation/adaptive-gap; its original momentum module has v1 modes. Combining it with v2 requires the reviewed source union and new actual-native/application qualification. First adaptive-gap and C3 experiments remain rejected and retained in their evidence branches.

## Isolated source recipe

Fetch the exact donor commit into a separate detached worktree. Use its pinned compiler/workflow and explicit selection arguments; source identities and new build hashes must be recorded again. A concrete scheduling-only reproduction is:

```sh
git fetch origin 53cca18143443ed4c56d27b8d4ab36be4105208c
git worktree add --detach ../entropy-cooperative 53cca18143443ed4c56d27b8d4ab36be4105208c
cd ../entropy-cooperative
python tools/physical/native_collision_build_005.py --mode stock-rebuild --cooperative-bvh-join --engine 4.7.2-stable --work ../es-native-work --cache ../es-cache --output ../es-native-package --profile release --jobs 1
```

The mode table supplies alternative selections; those are separate candidates. Rebuilding does not inherit old numerical acceptance merely because flags match.

For integration from an authenticated binary artifact, preserve the complete outer `native/` directory, including lowercase `native-candidate.json`, all four library roles and relative receipt/source paths. Prepare an empty stage outside the source checkout:

```sh
python tools/physical/run_lab.py --prepare-only --engine 4.7.2-stable --native-candidate /absolute/artifact/native/native-candidate.json --stage /absolute/empty-es-stage --cache /absolute/es-cache
```

Select4.8 only for its matching compatibility artifact. Portable uppercase metadata files are provenance copies, not the installable native package. The staged `artifacts/physical/dependency-install.json` records the exact installed `engine_path`; launch that engine with `--path /absolute/empty-es-stage`. Append `-- --es-reciprocal-support` when evaluating the scoped reciprocal support mode.

## Portable support launch and current gates

For scoped support use **`PLAY-RECIPROCAL-SUPPORT.bat`** on Windows or **`./play-reciprocal-support.sh`** on Linux. Ordinary `000PLAY.bat` / `play.sh` is the unpaired control. The [direct owner product downloads](delegated-completion-002-products.md) extract once to the ready product directory; restore the documented Linux executable permissions. Full science artifacts retain the original inner portable ZIP. Keep the executable, PCK, native libraries and notices together.

[Early independent packages](delegated-completion-002-early-evaluators.md), [matched stock/v1-v2 evidence](delegated-completion-002-ci-comparison.md) and [comparable D021 evaluators](delegated-completion-002-cumulative.md) contain direct links and full numerical boundaries. Original momentum120, legacy collision120, original application3737, advanced rotational198/990, phase216/1080 and added geometry/runtime cohorts are separate populations. The [actual D021198/990 authenticated receipt](evidence/delegated-completion-002-cumulative-ci/advanced990-receipt.json) records54 failures on each OS with identical original raw logs. Legacy45 counts belong to a different standalone source. Native derivatives in that receipt remain separate from the compiled wrapper packages; all rotation-containing derivatives are rejected for worse Wren penetration even though their failure counts decrease.

Publication uses observed-head leases and fast-forward updates on the assigned or explicit experimental branches. Base/ref protection, original tolerances and negative controls remain in force while D032 causal correction continues.
