# Stratified environments and authoring

> **Active admission:** follow [ES-DESIGN-002](../design/ES-DESIGN-002.md), [2D-GAMEPLAY](2D-GAMEPLAY.md) and [ENVIRONMENT-ADMISSION](ENVIRONMENT-ADMISSION.md). All ordinary gameplay is side-on and planar. Hybrid 3D augmentation is graphical; perspective changes outside player control are cinematic only. Owner reference classification governs actual level bases.

Principal reference: https://techrote.github.io/dotsandmaps/backrooms/ (owner-provided visual intent; live implementation not audited). High-resolution pre-rendered alpha layers, not all-3D world geometry and not pixel art. Use Blender for consistent auxiliary maps, AI-generated/assisted art with audited provenance and corrected maps where needed.

An environment package contains a versioned manifest, RGBA layers, optional depth/normal/emissive/roughness/material/AO maps, independently authored colliders, interaction anchors and FX volumes. Adaptive layer count, continuous subpixel camera motion, parallax and proper foreground occlusion. Maintain full visual quality in side-on gameplay, allowing scenic depth and compatible shallow-oblique artwork. Alternate cinematic viewpoints may occur outside player control; do not imply a third gameplay axis.

## Rendering contract
Depth_m describes placement in canonical environment camera frame (positive away from reference camera); order breaks depth ties; id breaks order ties. Render back-to-front for translucent colour, and use explicit cutout/coverage/depth policies. Depth maps encode metric offsets in documented range; no inferred metric depth without calibration. Straight alpha source, documented premultiply policy at upload/shader boundary. Albedo sRGB, normal/depth/roughness/masks linear data, emissive explicitly tagged. Match projection/calibration and resolution across auxiliary maps. Author normals in declared tangent/view frame; importer must validate encoding. Collision and interactions are independent of art pixels.

FX: smoke, steam, sparks, thruster exhaust, volumetric atmosphere, physical debris, electrical arcs, holograms, distortion and dynamic illumination at real spatial depths. Test actors crossing foreground occluders, light leakage, transparent edge halos, temporal stepping, z-fighting and projection transitions. Do not flatten all FX to a screen overlay.

## Pipeline
Suitable concept selection -> authored 2D gameplay geometry/actor envelopes -> Blender/AI-assisted artwork refinement and registered layers/maps -> curated asset manifests -> Godot import preview -> collision/anchor verification -> runtime streaming. AI-assisted sources must retain provenance, usage rights and quality checks; no fabricated exact geometry or depth. Raw render intermediates outside Git. Curated runtime assets tracked according to reviewed size/licence policy; choose Git LFS or asset archives only after validating quotas and release hydration.

The historical ES-002 and ES-006 compositor/authoring work is a donor. The corrected first milestone proves one polished compatible playable environment before expansion; do not admit a cinematic plate based on its previous exhibition results.
