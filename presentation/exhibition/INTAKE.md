# ES-LAYERED-VISUAL-002 intake and coordination

Experimental / Draft / HOLD. Started 2026-12-10 23:49 UTC.

## Authenticated source

- Foundation commit: fec78b6c98a73dccdd9aba3788146ea461a96e4c.
- Foundation tree: cb54ad3a2e657c4a6f86ae836f1ad038da82a2b5.
- Assigned delivery branch: renaissance/layered-visual-002.
- Exactly three actual specialist agents: compositor, foundry, spatial_fx.
- Initial local Godot: 4.7.2.stable.official.ed1daf0bf; Blender: 4.3.2.
- Host disconnected before implementation. Source editing continued through authenticated GitHub APIs; no unexecuted checks are presented as passing.

## Reference audit

The owner reference is https://techrote.github.io/dotsandmaps/backrooms/.
Public web retrieval and browser access failed during intake; the actual implementation
was inspected through its repository at dotsandmaps commit
b9f3270137c21364241662732fbea82363d6d232.

Reviewed gallery/backrooms/backrooms.js (blob 3814d0f7aa7f2158d5c9989269c0f6a759211ab6),
README.md (79bc8056094998713e0f0a016b7e6fec0bab9389) and backrooms.css
(0d59b233d3c0449e6f26710558af2992140ec944). It provides four registered RGBA
slots, source reconstruction comparison, solo/toggle, role-specific swaps, pixel
scale/contain fitting, export and a bounded 22-entry promise cache. Its offset
inspection uses integer rounding; that behaviour is deliberately absent from
continuous game camera transforms. No reference source or artwork was copied.

## Independent artwork donor

entsta-maps had size zero at the first metadata check, then published commit
42ddb6db2e6fa59501dd5410958860249c478b83 during intake. The exact tree contains four
1536x1024 ImageGen concept composites with prompts and Git blob identities.
README, WORKFLOW and catalogue explicitly state they are not separated layers,
calibrated geometry or playable maps. None is claimed as an integrated runtime pack.
A game-side v2 authoring contract and original Blender collection proceed independently.
The original v1 schema and fixtures remain unchanged.

## Scope coordination

The visual mission owns presentation, art_source, content/architecture,
addons/entropy_authoring and dedicated visual laboratories/tests.
The additional visual workflow is isolated to the assigned branch.
No sibling branch, main, common schema, project setting or authoritative physics/habitat
implementation is changed. Presentation consumes read-only snapshots and event envelopes.
Any exhibition locomotion or machinery response is explicitly a visual mock adapter.

## Evidence classes

Functional headless checks, rendered software checks, artistic offline Blender
renders and genuine hardware timings are separate classes. The intended Windows 11,
Ryzen 5 5600X, TITAN RTX, Forward+/Vulkan 1080p platform is an owner acceptance
target. No such hardware measurement exists at this initial checkpoint.
