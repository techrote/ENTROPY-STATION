# Stratified environments and authoring

Principal reference: https://techrote.github.io/dotsandmaps/backrooms/ (owner-provided visual intent; live implementation not audited). High-resolution pre-rendered alpha layers, not all-3D world geometry and not pixel art. Use Blender for consistent auxiliary maps, AI-generated/assisted art with audited provenance and corrected maps where needed.

An environment package contains a versioned manifest, RGBA layers, optional depth/normal/emissive/roughness/material/AO maps, independently authored colliders, interaction anchors and FX volumes. Adaptive layer count, continuous subpixel camera motion, parallax and proper foreground occlusion. Maintain full visual quality across location-specific side-on, oblique and 3D projections; camera and gameplay domains need not be identical.

## Rendering contract
Depth_m describes placement in canonical environment camera frame (positive away from reference camera); order breaks depth ties; id breaks order ties. Render back-to-front for translucent colour, and use explicit cutout/coverage/depth policies. Depth maps encode metric offsets in documented range; no inferred metric depth without calibration. Straight alpha source, documented premultiply policy at upload/shader boundary. Albedo sRGB, normal/depth/roughness/masks linear data, emissive explicitly tagged. Match projection/calibration and resolution across auxiliary maps. Author normals in declared tangent/view frame; importer must validate encoding. Collision and interactions are independent of art pixels.

FX: smoke, steam, sparks, thruster exhaust, volumetric atmosphere, physical debris, electrical arcs, holograms, distortion and dynamic illumination at real spatial depths. Test actors crossing foreground occluders, light leakage, transparent edge halos, temporal stepping, z-fighting and projection transitions. Do not flatten all FX to a screen overlay.

## Pipeline
Blender offline modular rendering -> layers/maps -> curated asset manifests -> Godot import preview -> collision/anchor authoring -> runtime streaming. AI-assisted sources must retain provenance, usage rights and quality checks; no fabricated exact geometry or depth. Raw render intermediates outside Git. Curated runtime assets tracked according to reviewed size/licence policy; choose Git LFS or asset archives only after validating quotas and release hydration.

The 002 mission must deliver multiple distinct original cybergrunge examples, authoring instructions and measured hardware presentation where available, not merely a shader prototype.
