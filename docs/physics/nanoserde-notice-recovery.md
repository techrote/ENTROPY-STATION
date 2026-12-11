# Original notice recovery: nanoserde-derive 0.2.1

The export audit retained one unresolved dependency in run 48692694600
(Linux job 149671888324; Windows job 149671888659): the checksum-authenticated
crate omitted an original permissive copyright/licence notice. The package
manifest declares MIT but has no repository field, so the generic exact-VCS
repository recovery path could not run.

The Cargo.lock archive SHA256 is
`a846cbc04412cf509efcd8f3694b114fc700a035fb5a37f21517f9fb019f1ebc`.
The upstream repository is
[not-fl3/nanoserde](https://github.com/not-fl3/nanoserde).
At source version witness
[85623c43b0876c23797c6046c8dea18dafa4e7ae](https://github.com/not-fl3/nanoserde/tree/85623c43b0876c23797c6046c8dea18dafa4e7ae),
`derive/Cargo.toml` declares package nanoserde-derive 0.2.1 and MIT. The
repository-root Cargo.toml points its exact 0.2.1 dependency to that derive
directory. The original root LICENSE-MIT contains the Makepad and Fedor
Logachev copyright notices and the full original permission terms.

The new lock mapping pins the source manifest Git blob
`b53cc4d1ce73fd635d1c303df1729e8540dc3e54` (344 bytes) and
LICENSE-MIT Git blob `7a9ca30ff27a00e1c70edfae7afbede45828b5d1`
(1146 bytes). This is not a blanket fallback to the current repository licence.

At audit time, the checksum-authenticated crate's own
`.cargo_vcs_info.json` supplies the source commit. The auditor requires its
VCS subdirectory to be `derive`, retrieves both pinned blobs at that exact
commit, compares manifest name/version/licence with the authenticated archive,
then retains the original notice, source manifest, resolved URL, actual commit
and byte hashes. The release witness above is evidence for the mapping; it
does not replace the archive's VCS identity.

The existing original-notice requirement and supported-licence policy remain
unchanged. Missing source, mismatched byte hashes, unexpected package identity,
licence or VCS path still fail the audit. The complete original crate archive
is retained with the generated evaluator notices.

This correction was source-reviewed while the local executor was unavailable.
Fresh hosted acquisition and audit verification are required before reporting
121/121 coverage or exporting a redistributable evaluator.
