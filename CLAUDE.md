# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

g3to2Renderer is a Godot 4.4+ project that combines two systems:

1. **PixelRenderer** (upstream) — Real-time 3D-to-pixel-art renderer with shader effects and PNG sequence export. Lives entirely in `PixelRenderer/`. Do not modify these files.
2. **Auto Sprite Sheet Pipeline** (extensions) — Automated 3D model to multi-direction isometric sprite sheet generator. Lives in `extensions/` and `scenes/auto_spritesheet.tscn`.

## Running

- Open `project.godot` in Godot 4.4+
- Main scene: `PixelRenderer/PixelRenderer.tscn` (original renderer UI)
- Auto pipeline scene: `scenes/auto_spritesheet.tscn` (run with F5 after setting as main scene, or run directly)

No build step, tests, or linter — this is a pure GDScript Godot project.

## Architecture

### PixelRenderer (upstream, read-only)

`PixelRenderer/` contains the original tool by bukkbeek. Key scripts in `PixelRenderer/data/scripts/`:
- `PixelRenderer.gd` — Main controller, SubViewport capture, PNG export
- `models_spawner.gd` — GLTFDocument model loading, AnimationPlayer management
- `models_handler.gd` — Camera controls, 360-degree export
- `pixel_material.gd` — Shader parameter binding

Shaders in `PixelRenderer/data/`: `PixelArt.gdshader` (Sobel edge + Bayer dithering), `NormalMaterial.gdshader`, `SpecularMaterial.gdshader`.

### Extensions (our code)

All `extensions/*.gd` scripts are independent — they do not import or modify PixelRenderer code.

**`auto_pipeline.gd`** — The main controller (~800 lines). Builds the entire UI and 3D scene programmatically in `_ready()` via `_build_scene()` and `_build_ui()`. Orchestrates the batch loop: for each animation × each direction → seek frame → capture SubViewport → assemble sheet → save PNG. Integrates all utility classes below.

**Utility classes** (all extend `RefCounted`, stateless, instantiated by auto_pipeline):

| Class | File | Role |
|-------|------|------|
| `IsometricOrbitCamera` | `isometric_orbit_camera.gd` | 26.57° orthogonal camera, AABB auto-fit, 4/8/16 direction orbiting |
| `SmartFrameSampler` | `smart_frame_sampler.gd` | Animation sampling: Uniform, Keyframe, or Adaptive (bone motion) |
| `SheetAssembler` | `sheet_assembler.gd` | Tiles frame images into sprite sheet PNG |
| `SpriteFramesGenerator` | `spriteframes_generator.gd` | Scans sheet PNGs → Godot SpriteFrames `.tres` with AtlasTexture |
| `PathManager` | `path_manager.gd` | Centralized path/filename management, sanitization, dir creation |
| `MetadataExporter` | `metadata_exporter.gd` | JSON metadata export (timestamps, settings, per-animation data) |

### Output Structure

```
output/{char_name}/
  sheets/{char}_{anim}_{dir}.png
  {char}_frames.tres
  {char}_meta.json
```

## Key Technical Details

- **Isometric angle**: 26.565° (`arctan(1/2)`) for true 2:1 pixel ratio isometric
- **Camera**: Orthogonal projection, auto-sized from model AABB
- **Model loading**: Uses `GLTFDocument` + `GLTFState` API (not `load()`/`preload()`)
- **SubViewport capture**: Shared viewport resized temporarily during capture, then restored for preview
- **GDScript version**: Godot 4.4 typed GDScript — use static typing, `class_name` declarations

## Commit Conventions

- English messages, format: `type: message` (e.g., `feat:`, `fix:`, `docs:`, `refactor:`)
- Do not commit `.md` files or test files together with code — use separate `docs:` commits
- Strip trailing whitespace before committing

## Design Documents

Detailed architecture docs are in `docs/design/` (not committed yet):
- `auto_3d_to_2d_spritesheet_26deg.md` — Full pipeline design
- `godot_isometric_3d_to_2d_project.md` — Scene architecture
- `godot_3d_to_2d_microtune.md` — PixelRenderer integration strategy
