# Native numeric admission boundaries

Canonical entity records are JSON-compatible SI data. Their numbers still need
to be representable by the selected Godot/Rapier single-precision runtime.
A finite JSON value such as 1e100 must not become an infinite native body pose,
velocity, mass or inertia.

The physical-domain units validator now checks the actual Godot vector
conversion. Planar positions and velocities must also remain finite after the
64 pixels/metre conversion; planar inertia must remain valid after the squared
scale. Positive mass and positive inertia components require finite positive
native values and reciprocals. This prevents both overflow and zero/infinite
effective inverse properties at publication. Zero carried X/Y inertia remains
permitted for a planar record whose volumetric factory supplies those axes.

Persisted schema/generation integers may arrive as integral doubles from
Godot JSON.parse_string and are normalized once on record admission. The
accepted exact range is 0 through 9007199254740991 for both decoded floats
and native integer representations. The schema version is still exactly 1.
Generation exhaustion rejects a transfer or retirement before mutation.

Runtime control tokens remain stricter than persisted records.
advance_fixed_tick and retire_entity now receive a Variant at the public
boundary and explicitly require an integer. This prevents GDScript's automatic
float-to-int argument conversion from accepting 6.5 as tick 6 or 7.9 as
generation 7. Invalid tick calls leave the clock unchanged; invalid retirement
tokens leave the live owner unchanged.

The shared JSON schemas and baseline dependency lock are unchanged. A record
may satisfy a broad JSON numeric schema and still be rejected as unsupported
by the physical solver. Integration callers should preserve rejected input
and report the returned reason; they must not clamp it into a different
physical state. Persisted save records use normalized_record. Runtime command
and transaction producers should supply actual integer tokens.

Focused tests include finite-but-overflowing vector components, the planar
scale and squared-scale boundaries, mass overflow/underflow, inertia overflow,
an actual maximum-safe-generation stringify/parse round trip, unsafe larger
integer rejection and live retirement-token rejection. The source was prepared
while the local executor was unavailable; hosted qualification must establish
the resulting exact source before a new pass claim.
