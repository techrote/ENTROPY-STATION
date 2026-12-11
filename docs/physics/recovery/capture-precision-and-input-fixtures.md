# Capture precision and input fixture correction

## Retained evidence

Source `57654da5ec22f471542ab620c50d2aa23326df8b`, run48699476343,
retains all failures. Linux expedition job149695126151 passed the38-check route
and59-check rendered cohort, but its168-check variant cohort retained two
failures. Windows job149695126073 retained the input fixture failure alone.
Actor429, actor laboratory15, domains241 and all582 spacecraft checks passed
on each platform.

## Input-focus fixture

A docked vessel rejects pilot commands. The first focus fixture kept the vessel
docked, then incorrectly expected its model command cursor to advance. The revised
fixture releases the real dock, establishes a nonzero flight command, gives a real
HUD widget focus and verifies that the next fenced commands are neutral. It also
verifies that the controller cancel/dock action returns focus without docking.
Docked-command rejection is unchanged.

## Exact timing authority and decimal summaries

The live timer originates in integer `Time.get_ticks_usec()` readings. Schema2
preserves every raw frame interval as integer microseconds. JSON decode uses
floating values, so the readback validates finite integral values no greater than
2^53−1 and compares every sample and count exactly. Deliberate one-microsecond
and one-count changes must fail. The capture is bounded to120seconds and120000
samples; no unbounded timestamp is used as a timing sample.

Derived millisecond statistics remain convenient decimal values.
Godot4.7.2 full-precision JSON output calls the Grisu2 formatter, while its reader
uses `String::to_float` and `built_in_strtod`. The latter constructs a floating
mantissa and scales it by decimal powers; these are separately rounded operations,
so full output precision does not promise bit-identical parsing.

Primary source:

- [JSON implementation](https://github.com/godotengine/godot/blob/4.7.2-stable/core/io/json.cpp), blob `e055346c43c54f15b8810be88aaee4ec7c54f235`.
- [String number conversion](https://github.com/godotengine/godot/blob/4.7.2-stable/core/string/ustring.cpp), blob `a303375cdbb3356969c701b24858da3ebb28c7fc`.

The retained Linux case printed matching summaries at ordinary log precision
(count37, total253.51ms, mean6.85162162162162ms) but failed exact floating equality.
A source-faithful arithmetic reconstruction demonstrates that
253.51000000000002 can decode to253.50999999999999: one binary ULP,
approximately2.84217e−14ms. This is a parser mechanism example, not a claim that
the old logs retained the exact failing pair of binary values.

The revised check permits at most1e−9ms (one picosecond) of derived-summary
serialization error while retaining exact integer timing samples and counts.
It records every changed scalar's encoded bytes and maximum error. This bound
is one million times smaller than the timer's one-microsecond unit. It changes
no force, collision, momentum, ownership or performance-admission tolerance.
Scientific summaries can be recomputed from the exact integer samples.

## Capture dimensions and build identity

The logical canvas and actual window can differ under Godot content scaling.
Schema2 labels logical viewport size separately from Window size, DisplayServer
window pixels, content scale and3D resolution scale. No field is described as a
measured framebuffer or GPU workload. The source/dependency/native receipt is
labelled declared provenance, not a runtime binary rehash.
