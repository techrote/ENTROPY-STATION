# ENTROPY STATION — The Mooring Loom

Experimental ES007 evaluator. Draft/HOLD for owner evaluation.

Extract the complete ZIP into an ordinary folder. Windows: double-click **000PLAY.bat**. Linux: run **000PLAY.sh** (mark it executable if your extractor drops the executable bit). The engine and required native backend are included. No Godot installation or donor checkout is needed.

## First expedition

Your spacecraft begins outside the derelict. The lit mooring berth lies to the right and below; a direction and distance cue points toward it.

1. Use **W** for main thrust, **A/D** to rotate, **Q/E** for lateral jets, **R** for upright assistance and **Shift** for strong braking. Default assisted flight counters gravity and unwanted drift within bounded thruster capacity. **F2** offers direct **Vector** WASD assistance, Damped and Drift modes.
2. Land gently on the berth. Reduce speed, remain upright and press **X** to engage the physical clamp. The command refuses an airborne or fast capture.
3. Press **G** to release the Mote drone from its cradle. It uses the same flight controls at a much smaller scale. **1–4** and **Tab** select existing machines without moving them.
4. Fly up to the narrow service passage above the main gate. Press **F** near its illuminated control to open the shutter, then fly through the duct. The Tumbler and spacecraft cannot fit this passage.
5. Follow the upper gallery to the lift shaft on the right. Descend the shaft and fly left along the ground gallery to the service generator. **F** spends your service fuse to restore power.
6. Select **4** for the Rook buggy, which is parked ahead of the Tumbler on the berth. **A/D** drives; the Rook also accepts **W/S**. Its sprung wheels, **Q/E** air lean and **Shift** brake help it traverse the district. Drive it through first to clear the lane, then select **3** for the Tumbler. Hold **W** to charge the Tumbler flywheel; **Space** hops and **R** self-rights.
7. Approach the main gate's control and press **F**. Its motor now has power. Drive through the actual opening and explore the gallery. **F** operates the lift controls and gravity machinery.
8. Reach the archive cradle on the upper mezzanine, using the drone or powered lift. **F** recovers a memory spindle, a coupler and alloy; the selected machine carries their real cargo mass. Open gates vent the gallery's gas. The powered air reserve restores pressure when its openings are closed.
9. Return the drone to the spacecraft's outer cradle, slow down and press **G** to attach. Select **1**, press **X** to release the berth and fly away to the left. Other machines and the restored district remain in the saved world.
10. **F5** saves; **F9** loads. The next ordinary launch automatically resumes a valid saved expedition with a notice. Save data includes all actors, wheels, constraints, cargo, machinery positions, gas/power state and discoveries. Incompatible historical 3D saves are explicitly rejected.

## Controls and settings

**F1** opens field notes. **F2/Escape** opens settings and pauses the game. Camera profile, zoom, response, lookahead, flight assistance, survival complexity, quality and frame cap are accessible. The mouse wheel changes zoom. FPS, frame interval, physics tick rate and the real backend remain visible.

The four initial machines are robotic. They draw electrical energy and experience environmental and impact effects without human oxygen consumption. The charging point responds after service power is restored.

## Evidence and limits

`DELIVERY.json` identifies the selected product commit/tree, source files, engines and native dependencies. `PACKAGE-RECEIPT.json` is supplied alongside the download in qualification evidence. The application refuses startup if actual Rapier2D authority is absent; it does not substitute a different physics backend.

Automated route evidence uses the accessible Vector assistance through the same admitted controls and interaction gates as ordinary play. Separate native tests measure default body-axis handling. Software rendering and CI do not establish TITAN RTX performance or owner control-feel acceptance. Final qualification and retained adverse results are in the accompanying evidence; no mainline merge is authorised.

## Restart, focus and derived graphics

Use Tab, arrow keys and Enter in F2. Camera handoff offers Smooth, Calm and Instant; camera preferences are retained per actor. When application focus changes, the same world pauses and its old control lease expires. Release movement keys before resuming with F2; body momentum is preserved.

F2's **New expedition — archive current world and previous save** deliberately starts over after preserving the current completed state and prior save bytes in a dated archive. Incompatible saves are reported and preserved, without silent 3D conversion or hidden-file deletion.

Relaxed survival offsets 75% of idle energy draw and reduces radiation exposure; Standard applies half the exposure factor and Survival applies the full factor. All modes retain physical actuation, finite atmosphere, machinery and contacts.

The additional normal/emissive channels are deterministic image-space estimates registered to the native source pixels. They are not measured depth or calibrated photometry. They and their generator/input hashes are recorded separately in the derived material manifest. Actual flow, electrical restoration, gravity power and actor actuation/exposure drive the bounded graphical effects.
