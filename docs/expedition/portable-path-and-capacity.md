# Portable path and workspace capacity corrections

The Windows `d7aaa1ed91ad` cumulative run completed every gameplay population,
including the full ordinary application, standalone native route, all five
vessels and the optional scar. Its freshly extracted `000PLAY.bat` then completed
the application's nine startup checks. The publisher nevertheless refused the
reported project path because it compared `Path(reported).resolve()` against an
unresolved `product / 'project'` spelling.

That comparison is replaced with `os.path.samefile` on the two existing directories.
This checks physical directory identity, including Windows long/short path aliases,
while rejecting missing, inaccessible and genuinely different project directories.
Both raw spellings and the accepted identity outcome are included in the new
fresh-extraction receipt. The historical refusal remains failed. A specific 8.3
alias is an inference until the Windows receipts expose the paths; no earlier
result is relabelled as a successful package.

Original Windows evidence is retained in run `48816069410`, artifact `16540562006`,
archive SHA-256 `63d53e28ace2bb21681eaaead40a3a29d1cc41ca7ce84ad78ef43ec39a2a4fb0`.
That artifact also contains the unremoved packing tree from the failed old
publisher. A read-only recovery job retains its original small startup log and
qualification report separately, without executing recovered content.

The local Linux attempt completed every gameplay gate but encountered shared
workspace `ENOSPC` while writing the ZIP. Its partial archive is retained under a
`REJECTED-` name with a non-deliverable receipt and original console output. The
independent Linux CI package completed successfully on the same gameplay source.

The publisher now removes only its reproducible uncompressed packing copy after
closing the ZIP and before fresh extraction. This avoids keeping two complete
uncompressed copies simultaneously. Archive-creation failures similarly retain
partial bytes under `REJECTED-`, free the generated packing copy, and preserve a
failure receipt. Exact source stages, tests and native settings are unchanged.

## Bounded launcher process cleanup

The fresh portable launcher now uses the existing process-tree guard with the
same 180-second deadline. Output is written directly to the raw log; a stalled
Godot descendant cannot keep a captured pipe open after its Windows command
interpreter is terminated. The verifier records `fresh-launch-process.json`
before acceptance or refusal and rejects timeouts, aborted scripts and reported
errors even if a success-looking startup marker is present. The nine startup
checks, forwarded argument witness, actual project-directory identity and
rejected-package quarantine remain required.

Focused local Python fixtures cover a real launcher/descendant timeout with
inherited output, stopped descendant heartbeat, timeout refusal despite a valid
marker and successful receipt preservation. These are helper/process checks;
native Windows and actual shipped launch qualification remain separate CI work.
