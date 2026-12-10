# ENTROPY STATION agent operating contract

ES-FOUNDATION-000, 2026-12-10. Repository: techrote/ENTROPY-STATION.

Read README, ES-DESIGN-001, shared contracts, dependency lock, donor intake and parallel-foundation before editing. Treat the owner decisions as requirements, and provisional implementation choices as revisable with written justification.

- Independent Godot game; never import CyberSand's pixel/cell engine, material-history rendering or pixel collision generation.
- Preserve pre-rendered transparent layered environmental art as the defining presentation, with live 3D FX integrated at actual depth. Do not replace it with an all-3D environment or flat pixel art.
- Separate physical domains; one authoritative owner per entity. Never silently substitute built-in physics for qualified Rapier evidence.
- Every implementation must retain appropriate gameplay configuration and accessible controls; no feature removal to make tests pass.
- Stable production baseline; isolate upstream experiments. Pin exact versions, source identities, hashes and licences. Do not invent verification.
- Work on assigned branch and write scope only; coordinate shared contracts via documented additive changes. No direct main writes or merges by mission teams. Draft/HOLD until explicit owner approval.
- Each Astra mission uses a supervising parent plus exactly three actual specialist subagents, if supported. Do not simulate their existence. Approximate five-hour working horizon, not a promise of background execution.
- Prefer sustained real gameplay improvement and hardware frame pacing to software-renderer or one-off startup micro-optimisations. Preserve adverse results.
- Record exact commit/tree, commands, test counts, toolchain, evidence paths and failures. Separate headless, software-rendered and real hardware results. Do not equate a green static check with a playable release.
- New original content only. Audit ownership before copying CyberSand or external assets. Never commit keys, personal data, cache files, giant intermediate render outputs or unreviewed binaries.
- Keep the shell launchable, provide runnable demos rather than only documents, and publish recovery checkpoints. If a tool is unavailable, report the specific limitation and pursue other substantive work.
