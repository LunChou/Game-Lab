# Valley panorama provenance

Created 2026-12-24 with the built-in ImageGen tool, using the user's `TriAxis/ChatGPT Image Dec 24, 2026, 03_57_36 PM.png` as visual reference. No external stock images or downloaded scenery were used.

- `sovereign_valley_v1.png`: initial generated panorama, retained as the source for the refinement.
- `sovereign_valley_v2.png`: final selected refinement, referenced by `ui/board3d.gd`.
- Both outputs are **1774×887**, 2:1. The tool did not return the requested 3840×1920/4096×2048 resolution; these are not 4K assets.
- Original generated files remain in the tool's default local output directory; the game uses the copies in this project.

The shader supplies seam blending and pole smoothing; do not assume the raw image edges are perfectly tileable. This is a distant environment texture, without terrain geometry or true reflection/refraction. See [review and screenshots](../../../visual-review/background-v1/REVIEW.md) and [the actual prompt set](../../../visual-review/background-v1/PROMPTS.md).
