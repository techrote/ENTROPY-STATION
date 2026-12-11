# Independent selected delivery audit

The compositor specialist independently reconciled selected source `5bfd274c4b246b636493f83805b0adccfd10a3c1`, tree `b5435d71d769793507e77a0de493beb6ae2f362e`, against both native packages from run [48704471111](https://github.com/techrote/ENTROPY-STATION/actions/runs/48704471111). This audit made no product edits and launched no additional campaign.

## Source and payload reconciliation

The independently reconstructed canonical inventory contains **716 tracked files** with SHA256 `fc0a4f455d9b007bc9595a83d7b9e2fa336a3f06981cacd6f2358cb6d3fb7ea5`. It matches both qualification/build identities. The Windows and Linux package rules select **696 project-source files**. Every selected source path is present at the exact Git blob size, with identical source SHA256 values between the two platform manifests.

| Check | Windows x64 | Linux x64 |
| --- | ---: | ---: |
| Unique safe manifest payload paths | 1,024 | 1,023 |
| Reconciled payload byte sum | 608,224,760 | 573,559,797 |
| Missing/duplicate/unsafe paths | 0 | 0 |
| Selected project source files | 696 | 696 |
| Native qualification groups | 21 PASS | 21 PASS |
| Actual packaged-scene assertions | 6 PASS | 6 PASS |
| Engine errors | 0 | 0 |

Root and project BUILD_IDENTITY files agree. The qualification, original launcher receipts and actual launcher hashes reconcile with the manifests. Fresh source/tree identities match the selected candidate. Both shipped launchers preserve all diagnostic arguments and work from an unrelated cwd after extraction to a spaced path. These tests are headless; ordinary graphical startup and target hardware throughput remain unmeasured.

## Immutable receipts

- Windows evidence commit: `7b07a7de78f61afc6f7ea670cea4d6a80136d9ca`.
- Linux evidence commit: `3c6db243b1cf7c3d03a07699a96c475479902860`.
- Windows inner ZIP SHA256: `0236595ef2faf17703cdd819399dd500211e672e2058f4828ab3eb8faac13244`.
- Linux inner ZIP SHA256: `c8efd897124d21322548916ad6ce375a44facd671baa194923dd8fdf10f8d6f3`.

Both evidence commits retain BUILD_IDENTITY.json, MANIFEST.json, PORTABLE_SMOKE.json, PORTABLE_SMOKE.log and receipt-retention.json. All four raw metadata copies were compared byte-for-byte against the freshly verified extraction by the delivery workflow.

## Windows text-normalization scope

The four Windows receipts are CRLF in the package/artifact and LF in Git. The auditor fetched actual base64 Git blobs, reconstructed CRLF by changing only line endings, and reproduced every recorded byte count and SHA256.

| Receipt | Canonical LF line count | Reconstructed raw bytes |
| --- | ---: | ---: |
| BUILD_IDENTITY.json | 23 | 1,203 |
| MANIFEST.json | 5,128 | 217,017 |
| PORTABLE_SMOKE.json | 61 | 2,827 |
| PORTABLE_SMOKE.log | 3 | 609 |

Linux Git copies match raw hashes directly. The retention hashes refer to package/`delivery-receipts` bytes; Git preserves canonical text. No receipt content was lost, and no further product rebuild was warranted.

## Baseline and component scope

The baseline is the exact merge base. Among the original baseline files only README.md and .gitignore changed. Shared project settings, contracts, schemas, core/simulation implementation, foundation tests and its workflow are unchanged. The final product successor changes only the delivery-workflow receipt retention relative to the fully integrated `aa15904a5bdd289fe3759abf346317d155c0d12f` candidate; runtime, artwork, shaders, tests and packager remain identical. Selected compositor, inspection, motion, tug and authoring component blobs were independently reconciled before final cumulative qualification.

The source remains Draft/HOLD. This audit establishes exact delivery content and scoped correctness, not target-machine performance.
