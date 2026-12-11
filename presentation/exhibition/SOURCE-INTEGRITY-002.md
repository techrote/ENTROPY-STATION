# Native source integrity — ES-VISUAL-002

The evaluator is bound to committed source content, the full staged index and an
unchanged commit/tree. A cached worktree status flag is retained as an observation,
but does not substitute for reading the files.

## Observed Windows failure

At cumulative source `aa09c42ee20bba11c3610dd5d83288673b03835f`, native Windows
passed the importer, image inventories, scene checks and actual texture precision
witness. Qualification still failed on the benchmark fixture and final source gate.

The initial source gate used `git status --porcelain`. Windows reported 137 modified
`.import` files. Two isolated investigations preserved the actual working bytes,
canonical Git objects, complete diffs and index identities:

- [Original native failure](https://github.com/techrote/ENTROPY-STATION/actions/runs/48689913767)
- [LF-policy comparison and original benchmark log](https://github.com/techrote/ENTROPY-STATION/actions/runs/48690618080)
- [All-file byte proof and index-refresh comparison](https://github.com/techrote/ENTROPY-STATION/actions/runs/48691109465)
- [137 canonical import comparisons](https://github.com/techrote/ENTROPY-STATION/blob/a236ab2424a0f06763b5d51e26d5b1f6c2e0ff69/art_source/evidence/windows-import-48691109465/windows-import-diagnosis/all-import-canonical-bytes.json)
- [Diagnosis receipt](https://github.com/techrote/ENTROPY-STATION/blob/a236ab2424a0f06763b5d51e26d5b1f6c2e0ff69/art_source/evidence/windows-import-48691109465/windows-import-diagnosis/diagnosis.json)

Every reported import matched its HEAD blob byte-for-byte: zero mismatches.
Binary diff, numstat and ignore-EOL diff were empty. Representative PNG, float EXR
and SVG metadata already had LF bytes and unchanged fields. An explicit LF policy
did not solve the status discrepancy. Neither normal nor forced index refresh
cleared it; the index tree and source commit remained unchanged. No gate was
waived in those diagnostic runs.

The independent benchmark failure was an absolute-path GDScript inheritance
problem on Windows. Its preserved child log identifies an unavailable external
parser for the absolute D:/... target. The fixture now inherits through `res://`
and retains child-output tails in failed receipts.

## Content verification

[source_identity.py](source_identity.py) reads every tracked working file through
`git hash-object --stdin-paths` and compares the resulting canonical blob hash with
the exact HEAD tree. This bypasses cached stat, fsmonitor and assume-unchanged
shortcuts. Repository text attributes govern canonical text representation;
binary artwork remains binary. The committed attributes file is part of the same
verified inventory.

The helper independently compares all index entries and modes with HEAD, rejects
unmerged entries and unreviewed filesystem links, and checks that commit/tree did
not move during verification. Its deterministic SHA-256 inventory covers every
path and observed canonical content hash. Raw status is recorded alongside it.

The qualification runner verifies this snapshot before and after the gates and
requires identical inventories. The native packager repeats the check before
copying and after the bundled-engine smoke. It still copies canonical Git object
bytes and independently hashes every copied source file. Native imported caches
are generated inputs bound by the package's complete SHA-256 manifest.

This is a content requirement, not an allow-dirty switch. Actual working edits,
staged changes, missing source or changing identity cause rejection.

## Focused qualification

[The source gate regression](../../tests/visual/source_identity_test.py) exercises
an identical metadata rewrite, a real edit hidden with assume-unchanged, a staged
edit whose working file was restored, text line-ending normalization versus
binary corruption, and source deletion. The same tests run on Linux and Windows.
Actual native CI receipts determine whether a particular candidate is qualified.

All prior adverse receipts remain independently accessible. A newer successful
content gate does not rewrite the earlier failed run.
