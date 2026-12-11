# D056 isolated wrapper preparation for cache correction A

**SOURCE_ONLY / NOT_SELECTED. No native compilation or application qualification.** This branch prepares an explicit `--ccd-empty-cache` wrapper selector for donor `5486680c22e7d97ffacbd3134e0476aa23f8a691`. The assigned PR, selected D055 products and defaults remain unchanged.

The new flag defaults false. It requires the complete selected D047 recipe, including `--ccd-spin-transport`, and Godot4.7.2. Normal/rotational/continuation experiments remain absent. The donor runs after D047 spin transport and before final source inventory. Candidate ID, runtime version, native build receipt, manifest and per-file patch receipts record the selector.

Prepared future recipe (do not start a wrapper build until the native preservation gates pass and the parent selects this source):

```sh
python tools/physical/native_collision_build_005.py \
  --mode capsule-bvh --momentum-mode state-joints-v2 \
  --cooperative-bvh-join --empty-contact-recycle --capsule-support \
  --capsule-empty-scope --ccd-spin-transport --ccd-empty-cache \
  --engine 4.7.2-stable --work ../cache-A-native-work \
  --cache ../physical-cache --output ../cache-A-native-package \
  --profile release --jobs 2
```

Source-only preflight uses `tools/physical/prepare_cache_clamp_wrapper_004.py` to regenerate both the disabled-D047 control and A. It requires the archived D0471039-file inventory. It checks all2D/Parry files unchanged and exactly three independently specified Rapier3D output hashes. This is source preparation, not numerical qualification. Native campaign ownership remains with collision and momentum.

The internal event list is transient and generation-aware. A invalidates only truly empty contact caches after an actual dynamic CCD pose clamp relative to the predicted next pose, including zero-fraction holds. It does not alter CCD queries/fractions/budgets, populated contact caches, impulses, body state, authored transforms, or thresholds.

Source-only preflight completed: disabled selector regenerates all1039 D047 native identities; A changes exactly three independently pinned Rapier3D files, with all285 Rapier2D and431 Parry3D files unchanged. All323 Rapier3D identities match frozen native campaign `d0421a51afb7d7bedddfdbc183b3591332073d36` / run48871406396. See [source preparation](evidence/cache-wrapper-004/source-preparation.json) and [independent campaign equality](evidence/cache-wrapper-004/native-campaign-source-equality.json). Python syntax/source preparation passed; Rust/native/application qualification remains NOT_RUN here.
