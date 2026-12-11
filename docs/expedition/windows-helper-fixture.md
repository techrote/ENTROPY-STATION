# Windows source-import fixture and helper exit-status correction

The original Windows helper output from job `150091992716` in run `48816069410`
is retained at `evidence/windows-helper-source-import-CRLF.log.txt`. The Python
population reported 86 tests with one failure and nine errors. Subsequent visual
helper commands succeeded, and PowerShell exposed their final exit status instead
of the earlier unittest failure. The later native vessel timeout independently
failed that donor job; its helper step must not be cited as a clean pass.

## Reproduction and correction

The source-import fixture read the repository's `.import` bytes directly. Windows
checkout had already converted those bytes to CRLF. Its intended LF-to-CRLF test
then replaced every LF with CRLF again, producing CRCRLF. The production strict
policy correctly refused the extra carriage returns. A different fixture mutation
containing literal LF did not match the Windows bytes and therefore tested an
unchanged value.

A controlled wrapper changed only the fixture's source-file read to return CRLF.
The original 24 source-import tests reproduced the exact one-failure/nine-error
pattern. Its LF control passed 24/24. No staged-file, engine, policy or integrity
read was modified by the wrapper.

The fixture now explicitly starts from canonical LF before constructing its own
authenticated source manifest and intended transformations. All 24 original tests
remain. An added reverse-conversion case authenticates original CRLF bytes and
generated LF bytes; an added doubled-CR case preserves refusal of the historical
malformed CRCRLF. The new population passes 26/26 under both source-read modes.
The full current Python helper discovery passes 97/97.

Production `source_texture_imports.py`, `stage_integrity.py`, actual source assets,
native backends, deadlines and tolerances are unchanged by this correction. The
fixture fix does not relax byte authentication or turn the old failed run into a
pass.

The reproduction archive retains original/fixed fixture snapshots, the controlled
wrapper, before/after logs and hashes. Its SHA-256 is
`77ad3fee82262f4fbf0215c4e33717ffe41fe9d69eb5411a52c0ce3224fac4bb`.

## CI result propagation

The helper step now uses an explicit Python command aggregator on both platforms.
It executes every original helper command, records each native return code and
returns nonzero if any command failed. Later successful helpers cannot mask an
earlier failure. Independent native populations continue unless the job is
cancelled, preserving their useful evidence while the failed helper step keeps
the overall job failed. `helper-command-results.json` is retained with the donor
artifact.
