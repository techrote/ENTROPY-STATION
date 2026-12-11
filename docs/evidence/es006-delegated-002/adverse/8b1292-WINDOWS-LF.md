# Windows recovery evaluator: indexed SVG checkout correction

Source `8b1292d00d5611426aa8e31c2266aaba4257df7b` passed all 20 native qualification groups and fresh Linux package extraction in run https://github.com/techrote/ENTROPY-STATION/actions/runs/48834289443.

The matching Windows job `150157230497` passed 19 groups. Strict indexed asset validation rejected both `neutral_stage.svg` files because Git checkout converted their canonical LF line endings to CRLF, changing byte size and SHA256. The failure is preserved in workflow artifact `16550397488`; no Windows package was admitted. No PNG or rendered-source pixel change is involved.

The corrective source pins LF for exactly these indexed diagnostic SVG paths. The validator remains unchanged and the next exact-source Windows run must pass before packaging. This early source still has partial-travel geometric clearance on HOLD; it is not the final acceptance candidate.
