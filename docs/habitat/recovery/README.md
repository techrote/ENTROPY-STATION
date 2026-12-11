# Exact habitat source checkpoints

The bundle preserves the original local integration and specialist commit identities referenced by scientific receipts. It contains source history, not engine binaries or credentials.

Direct shell push did not have an authenticated GitHub credential. The parent published selected trees through the authenticated GitHub connector and checked that the returned tree hash matched the local tree exactly. That publication creates a distinct commit identity. The checkpoint bundle keeps the original local identities independently recoverable instead of presenting the new commit as the old one.

**Bundle:** ES-Habitat-003-source-checkpoints.bundle  
**SHA-256:** 7f8f01fed26f87f88588d46b54378f975940a4457d6a9e8a599e13d9b348769b  
**Bytes:** 256,232  
**Required baseline:** fec78b6c98a73dccdd9aba3788146ea461a96e4c

The required foundation is already in the repository. The bundle adds ten habitat-only branch references, covering the parent and the three actual specialists. It was verified with git bundle verify before publication. Exact heads and verification output are in [source-checkpoints.json](source-checkpoints.json).

From a clone that contains the required baseline:

~~~sh
git bundle verify docs/habitat/recovery/ES-Habitat-003-source-checkpoints.bundle
git fetch docs/habitat/recovery/ES-Habitat-003-source-checkpoints.bundle \
  'refs/heads/*:refs/remotes/habitat-recovery/*'
git show dd109f35976dc955c90265104ed811108662b68e
git show e85567d93cdefe1429dbc4ec52303868e61dc7d9
~~~

Use a separate worktree to inspect or replay a historical source:

~~~sh
git worktree add ../habitat-historical-e85567d e85567d93cdefe1429dbc4ec52303868e61dc7d9
~~~

This does not update mainline, replace the current expedition branch or change the selected evaluator. The current portable's own qualification receipt remains the authority for its source identity.
