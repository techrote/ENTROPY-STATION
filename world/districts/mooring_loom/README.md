# Mooring Loom — ES-007 planar district

One 96 × 40 metre connected district at 64 Canvas pixels per metre. The exact owner-positive source is atlas `f3444f32bd0faa855bf49df677c2a8a22b5f9a86`, blob `773cd836a5cd1ee960858a5bb5d655070385cd49`. Its classification remains a source candidate. This package separately authors collision, routes, actor envelopes and registered visual layers.

## Authority and integration

`geometry.json` is the common coordinate contract. Every `rect` is left, top, width, height in Canvas pixels; body positions are centres. The district renderer builds only the static world. The cumulative application owns actors, machinery bodies, their accepted control receipts, environmental state and persistence. `bind_machine(id, body)` attaches presentation to a real supplied body; it never moves it. `apply_environment_state(state)` accepts completed power/pressure/gravity observations only.

The main gate is 160 px high, excluding the 204.8 px spacecraft while admitting the 76.8 px buggy. The service duct is 64 px high, admitting the 40.96 px drone but physically excluding the 67.84 px gyrocrate. The service shutter is a second real pressure opening, not a decorative route past a fictitious seal. A 256 px lift crosses the 512 px mezzanine height difference. The lower vehicle route stays continuous.

## Art registration

Source image dimensions are reference provenance, not world dimensions. The exterior flight space, berth, service duct and interior are separate spatial sections. Native artwork, alpha, material and auxiliary channels are recorded in the asset manifest. A still composite is distinct from the live game. Decorative background depth has no collision; visible play-plane trims follow the authored geometry. Cinematic presentation cannot add a gameplay axis.

## Current admission

Experimental / Draft / HOLD. Geometry must pass actual application traversal, machinery, save/reload, render and owner evaluation before `runtime_level_qualified` may be assigned. Software renderer observations are distinct from TITAN RTX / Ryzen 5600X hardware acceptance.
