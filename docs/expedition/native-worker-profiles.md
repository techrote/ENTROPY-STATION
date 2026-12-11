# Explicit native worker evaluation profiles

The selected Godot 4.7.2 and stock Rapier v0.36.1 binaries are unchanged. The
default evaluation profile remains **two native workers**. An explicit
`--native-worker-threads 1` selects the supported one-worker configuration for
separate qualification; it is not an adopted native correction or owner
acceptance claim. Only the generated override's
`physics/rapier/solver/num_threads` setting changes. Cadence, physical models,
input, tolerances, test populations and process deadlines remain unchanged.

This control follows retained intermittent native-process failures, including
the two-worker Windows CI6 actual-application, spacecraft-scaling and expedition
timeouts. Their evidence remains failed in artifact `16542614944`, SHA-256
`52f021cee14636c1273d6800f41896add75368ebf3976edef509668429a09e3e`.
The one-worker profile must earn its own qualification results. A passing
observation does not retroactively repair a failed two-worker cohort or identify
the underlying native cause.

## Binding and actual runtime observation

The generated `native-worker-profile.json` binds the requested count to the exact
source commit/tree/content manifest, authenticated engine binary, Rapier source
identity and generated `override.cfg` hash. Both source/stage receipts and the
dependency receipt include the same profile. Its own byte hash is included in
the generated-configuration inventory, which is verified before and after tests.
The Git source and canonical source-file manifest are not rewritten by selecting
a profile.

`tests/expedition/native_configuration_test.gd` reads the actual Godot
`ProjectSettings` value, compares it with the requested stage profile, and checks
both real Rapier server identities, 60 Hz, metre scales and the retained CCD
configuration. The qualification report includes this observation separately
from Python's configuration request. This measures the runtime setting, not an
OS thread census or a claim about the native scheduler's implementation.

## Independent qualification and packaging

The existing two-worker CI jobs and commands remain unchanged. Additional Linux
and Windows one-worker jobs execute the complete helper aggregation, every
cumulative suite, all original donor suites, the actual extracted launcher, and
the unchanged extended qualification. Failure remains failure; these jobs do
not request the bounded early-evaluator exception.

One-worker ZIP names contain `-workers1-`, and their CI artifact names contain
`expedition-004-workers1-`. Packages include a technical README banner and
`NATIVE-WORKER-PROFILE.json`, alongside the exact configuration and actual runtime
observation. The ordinary game UI is unchanged. Default two-worker ZIP names
retain their existing format.

Neither profile is selected by this document. Use the exact CI and package
receipts for its results; physical owner acceptance remains withheld.
