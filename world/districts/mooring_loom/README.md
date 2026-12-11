# Mooring Loom — ES-007 planar district

One 96 × 40 metre connected district at 64 Canvas pixels per metre. The exact owner-positive source is atlas `f3444f32bd0faa855bf49df677c2a8a22b5f9a86`, blob `773cd836a5cd1ee960858a5bb5d655070385cd49`. Its classification remains a source candidate. This package separately authors collision, routes, actor envelopes and registered visual layers.

## Authority and integration

`geometry.json` is the common coordinate contract. Every `rect` is left, top, width, height in Canvas pixels; body positions are centres. The district renderer builds only the static world. The cumulative application owns actors, machinery bodies, their accepted control receipts, environmental state and persistence. `bind_machine(id, body)` attaches presentation to a real supplied body; it never moves it. `apply_environment_state(state)` accepts completed power/pressure/gravity observations only.

The main gate is 160 px high, excluding the 204.8 px spacecraft while admitting the 76.8 px buggy. The service duct is 64 px high, admitting the 40.96 px drone but physically excluding the 67.84 px gyrocrate. The service shutter is a second real pressure opening, not a decorative route past a fictitious seal. A 256 px lift crosses the 512 px mezzanine height difference. The lower vehicle route stays continuous.

## Art registration

Source image dimensions are reference provenance, not world dimensions. The exterior flight space, berth, service duct and interior are separate spatial sections. Native artwork, alpha, material and auxiliary channels are recorded in the asset manifest. A still composite is distinct from the live game. Decorative background depth has no collision; visible play-plane trims follow the authored geometry. Cinematic presentation cannot add a gameplay axis.

Eleven independently generated native plates/sprites total 25,341,993 source bytes; nine retain real RGBA transparency. The far orbital plate is 2172 × 724 at world rect (-128,256,6400,2133.33), preserving its 3:1 aspect with 0.09 continuous parallax. Gallery backing is a separate 2172 × 724 wall at (3744,1088,2336,704); it contains no baked gameplay floor or moving door. The 1024 × 1536 berth rib is architectural backing at (2152,-96,1552,2656). Native platform detail is registered to the exact floor tops; tall walls use square material patches rather than horizontally squeezed trim. Catwalk foreground braces fade locally around the selected physical actor so they occlude without hiding the route. Sources remain unmodified and receive native mipmaps at import.

The pressure leaf uses a native RGBA region (375,6,254,1552), scaled to each exact machine body size. Its parent transform follows the actual application body; the clean guide/recess backing stays fixed. Console region (54,13,932,1509) supplies a material surface; live power and pressure traces are separate draws. The lift control follows the car body at (0,-76), and fixed call controls stay outside the descending platform footprint. The buggy chassis contains no wheels: each 39.68 px wheel sprite inherits the corresponding real wheel body's pose and rotation, with suspension links reading the real wheel centres.

`layer_relight.gdshader` derives an image-space slope estimate and chroma/luminance emission proxy. These are labelled estimates, not measured normal/emission channels. Low effects quality bypasses four slope samples and reduces the live 3D spindle viewport while keeping full-resolution source textures. The spindle has geometric mesh normals but no 3D physics or gameplay authority. Selection contrast is restrained, and contact accents read only native grounded support points/normals; unsupported or stale contacts produce no shadow.

Camera profiles retain fractional tracking and parallax. Remote handoff choices are smooth, calm and explicit instant. Smooth/calm cap only the transition, with a cap above a moving target's real speed; ordinary flight tracking is uncapped. There is no camera rotation, shake or scripted actor movement.

## Current admission

Experimental / Draft / HOLD. Geometry must pass actual application traversal, machinery, save/reload, render and owner evaluation before `runtime_level_qualified` may be assigned. Software renderer observations are distinct from TITAN RTX / Ryzen 5600X hardware acceptance.
