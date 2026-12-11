# Standalone astronaut laboratory review

Source parent: `52bc16de4e0f6d83d5c5eaa8674eaaa5e976ae92`.
This is a bounded follow-up to the executor-outage recovery. It changes the laboratory and its smoke test, not the selected physical actor adapters or the isolated support exchange experiment.

## Corrected field consistency

The F3-selected gravity field previously affected the astronaut alone. Cargo now samples that field at each cargo body's position. The default planar corridor uses canonical (0, -9.81, 0) m/s² before x = 18 m and zero gravity in the cargo bay; the zero-gravity override applies everywhere; the sideways override applies (-4, 0, 0) m/s². Volumetric mode 2 applies (0, -2, 0) m/s² to actors and cargo. Cargo receives mass times acceleration, with Canvas force conversion only at the 2D boundary. Built-in gravity remains disabled. Diagnostic cargo damping now explicitly replaces the project defaults with zero so an orbital drift demonstration does not inherit hidden global drag.

## Controller roll coverage

The existing actor input bridge already binds left/right D-pad to positive/negative canonical roll. The smoke suite injects those joypad button events through Godot Input, reads the common command adapter, checks both signs, and releases each event. No physical gamepad or control-feel acceptance is claimed.

## Qualification boundary

Two gravity checks compare actual body velocity changes against elapsed physics ticks after a field-publication warmup. They use unhandled cargo away from contacts, with a 0.03 m/s tolerance. Four checks are added to `tests/physical/actors_lab_smoke.gd`, bringing the intended suite count from 11 to 15. The current executor is offline: this checkpoint is a reviewable candidate awaiting a new actual-Rapier hosted run. Historical actor or laboratory passes do not qualify these reconstructed source bytes.
