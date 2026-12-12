# ES-VISUAL-002 — layer shader work review

**Disposition: keep the selected shaders unchanged.** This is a source review of game commit `e9446321a8652a2d02def322f68a7d8178741ea8`. It establishes work ordering, not measured GPU savings, instruction counts or target-hardware frame times. No shader, visual control or quality feature was changed for this review.

## Authenticated sources

The selected game shader blobs are:

| Source | Git blob |
|---|---|
| [layer_cutout.gdshader](https://github.com/techrote/ENTROPY-STATION/blob/e9446321a8652a2d02def322f68a7d8178741ea8/presentation/layered/shaders/layer_cutout.gdshader) | `d1764267a5ac92ad460601db14ce04c5b709098e` |
| [layer_opaque.gdshader](https://github.com/techrote/ENTROPY-STATION/blob/e9446321a8652a2d02def322f68a7d8178741ea8/presentation/layered/shaders/layer_opaque.gdshader) | `28d7e47358fe6b405b0e92d811fcb38a41e8ba87` |
| [layer_blend.gdshader](https://github.com/techrote/ENTROPY-STATION/blob/e9446321a8652a2d02def322f68a7d8178741ea8/presentation/layered/shaders/layer_blend.gdshader) | `b31915eae04c488778cac0ce93f88e4faeb8ff51` |
| [layer_surface.gdshaderinc](https://github.com/techrote/ENTROPY-STATION/blob/e9446321a8652a2d02def322f68a7d8178741ea8/presentation/layered/shaders/layer_surface.gdshaderinc) | `ec0d36ce4ef01b46562202e0975aaa0ab55c596b` |

The official Godot tag [4.7.2-stable](https://api.github.com/repos/godotengine/godot/git/ref/tags/4.7.2-stable) resolves to commit **`ed1daf0bf001b61586d9930840f2f1394092c079`**, matching the qualified engine's revision prefix. The reviewed Forward+ implementation is:

- [scene_forward_clustered.glsl](https://github.com/godotengine/godot/blob/ed1daf0bf001b61586d9930840f2f1394092c079/servers/rendering/renderer_rd/shaders/forward_clustered/scene_forward_clustered.glsl), blob `431f4800b9ad52a20328bdd12e4b086ca13b8720`.
- [scene_shader_forward_clustered.cpp](https://github.com/godotengine/godot/blob/ed1daf0bf001b61586d9930840f2f1394092c079/servers/rendering/renderer_rd/forward_clustered/scene_shader_forward_clustered.cpp), blob `44a97f359431e0500fe318278763bc4163a76cdb`.

## Finding for the selected architectural layers

The cutout fragment path already performs the useful coverage decision in the correct place:

1. Fetch source colour and alpha.
2. Discard zero-alpha or below-cutoff coverage.
3. Evaluate `es_surface()`, which contains the normal, roughness, optional AO and emissive samples.
4. Assign the material outputs used by Forward+ lighting.

Consequently, no auxiliary-map sampling appears before coverage rejection in this fragment path. The initial colour/alpha lookup and rasterization work still exist. Source ordering alone does not prove how much work a particular GPU removes across partially covered pixel groups.

Depth is separate: reconstruction samples depth in the **vertex stage only when enabled**. Ordinary Lit fragments do not sample depth. The depth-map diagnostic adds a fragment sample after the same cutout rejection. Moving fragment coverage cannot remove vertex reconstruction work.

The five [selected environment manifests at the reviewed commit](https://github.com/techrote/ENTROPY-STATION/tree/e9446321a8652a2d02def322f68a7d8178741ea8/content/architecture)—Ossuary Conduit, Salvage Hangar, Pressure Habitat, Biomechanical Vault and Orbital Approach—contain five opaque vistas without auxiliary maps and twenty cutout surfaces. None uses the blended environment material. Opaque coverage deliberately ignores source alpha; its absence of a discard is part of that explicit material contract.

The pinned Godot shader inserts user fragment code before its built-in alpha scissor/hash and alpha-depth-prepass checks. Merely relying on those later checks would not establish an early auxiliary-sampling rejection. The existing explicit cutout discard already supplies it. Godot also has an opaque colour-pass path that compares against prepass depth when the depth prepass is enabled; that conditional engine behavior is not a measured performance result for this project.

## Blended-material caveat and practical limit

The reusable blend shader sets alpha and evaluates `es_surface()` even when sampled alpha is exactly zero. Its `depth_prepass_alpha` mode maps to Godot's `USE_OPAQUE_PREPASS`; the engine's corresponding depth-pass rejection follows user fragment code. The opaque colour-pass equal-depth path does not apply to the transparent colour-pass branch.

This is a source-level caveat for future blended environmental packs, not a demonstrated bottleneck in the current five-pack exhibition. Compiler elimination in individual shader variants, actual texture transactions, fragment-group behavior and sustained target-GPU cost were not measured here. An additional conditional discard also changes shader control flow, so its benefit must not be asserted from source inspection or software-rendered timings.

No optimization was selected from llvmpipe results. All current layer detail, auxiliary channels, alpha-edge policy, dynamic lighting and depth support remain intact. Hardware performance remains subject to the separate Windows/TITAN RTX evaluator.
