# Auto Sprite Sheet Generator (extensions/)

An automated pipeline that renders 3D models into multi-direction **Isometric Sprite Sheets** at a **26.57-degree** camera angle (true isometric: `arctan(1/2)`), producing 2:1 pixel-ratio output compatible with standard isometric tilemaps.

## Quick Start

1. Open `scenes/auto_spritesheet.tscn` in Godot
2. Press **F5** to run
3. Click **Browse** to load a `.glb` / `.gltf` / `.fbx` model
4. Adjust settings (or use defaults)
5. Click **Generate Sprite Sheets**
6. Output appears in `output/{character_name}/`

## Input / Output Structure

**Input (your files):**

```
models/
  warrior.glb               <-- your 3D model (GLB/GLTF/FBX)
  animations/                <-- optional: Mixamo animation FBX files
    idle.fbx
    walk.fbx
    attack.fbx
```

The tool auto-detects the `animations/` subfolder next to your model. You can also browse to a different animation directory.

**Output (auto-generated):**

```
output/warrior/
  sheets/
    warrior_idle_S.png       <-- sprite sheet: idle animation, south direction
    warrior_idle_SW.png
    warrior_idle_W.png
    warrior_idle_NW.png
    warrior_idle_N.png
    warrior_idle_NE.png
    warrior_idle_E.png
    warrior_idle_SE.png
    warrior_walk_S.png
    ...
  warrior_frames.tres        <-- Godot SpriteFrames resource (drag into AnimatedSprite2D)
  warrior_meta.json          <-- metadata JSON (frame counts, FPS, sample times)
```

**Naming convention:** `{character}_{animation}_{direction}.png`
- Character name is derived from the model filename (e.g., `warrior.glb` -> `warrior`)
- Animation name comes from the AnimationPlayer (e.g., `idle`, `walk`, `attack_slash`)
- Direction is one of: `S`, `SW`, `W`, `NW`, `N`, `NE`, `E`, `SE` (for 8-direction mode)

## UI Controls

| Section | Control | Default | Description |
|---------|---------|---------|-------------|
| **Input** | Model File | -- | Browse for `.glb` / `.gltf` / `.fbx` file |
| **Input** | Animation Dir | auto | Auto-detected from model path, or browse manually |
| **Output** | Output Directory | `res://output` | Where sprite sheets are saved |
| **Output** | Character Name | from filename | Subfolder name and filename prefix |
| **Settings** | Frame Size | 128 px | Width and height of each sprite frame (32-512) |
| **Settings** | Directions | 8 | Number of camera angles: 4, 8, or 16 |
| **Settings** | Pitch | 26.57 deg | Camera pitch angle (26.57 = true isometric) |
| **Settings** | Target FPS | 12 | Frames per second for animation sampling |
| **Settings** | Sample Mode | Uniform | `Uniform` / `Keyframe` / `Adaptive` |
| **Animations** | Checklist | all selected | Select/deselect which animations to export |

## Sample Modes Explained

| Mode | Description | Best For |
|------|-------------|----------|
| **Uniform** | Equal time intervals between frames | Simple animations, consistent motion |
| **Keyframe** | Samples at actual animation keyframe times | Preserving animator-intended poses |
| **Adaptive** | More frames where bone movement is greatest | Complex attacks, dynamic motion |

## Extension Scripts

All automation scripts are in `extensions/` and do **not** modify the original PixelRenderer code.

| Script | Class | Description |
|--------|-------|-------------|
| `auto_pipeline.gd` | -- (extends Node3D) | Main controller: UI, model loading, batch generation loop |
| `path_manager.gd` | `PathManager` | Centralized path handling: sanitizes filenames, auto-creates directories, generates consistent output paths |
| `isometric_orbit_camera.gd` | `IsometricOrbitCamera` | 26.57-deg orthogonal camera orbit with 4/8/16 direction support |
| `smart_frame_sampler.gd` | `SmartFrameSampler` | Three sampling strategies for animation frame extraction |
| `sheet_assembler.gd` | `SheetAssembler` | Assembles frame images into a single sprite sheet PNG |
| `spriteframes_generator.gd` | `SpriteFramesGenerator` | Generates Godot `SpriteFrames` `.tres` resource from sheet PNGs |
| `metadata_exporter.gd` | `MetadataExporter` | Exports JSON metadata with timestamps, settings, and per-animation data |

## Using the Output in Your Game

```gdscript
# Load the generated SpriteFrames resource
var frames = load("res://output/warrior/warrior_frames.tres")

# Assign to an AnimatedSprite2D
$AnimatedSprite2D.sprite_frames = frames

# Play a specific animation + direction
$AnimatedSprite2D.play("warrior_idle_S")

# Switch direction based on game logic
func set_direction(dir_name: String):
    var anim = "warrior_walk_" + dir_name  # e.g. "warrior_walk_NE"
    $AnimatedSprite2D.play(anim)
```

## Metadata JSON Example

```json
{
    "generator": "g3to2Renderer AutoSpriteSheet",
    "version": "1.0",
    "timestamp": "2026-03-05T14:30:00",
    "character": "warrior",
    "settings": {
        "frame_size": [128, 128],
        "directions": 8,
        "isometric_pitch": 26.565,
        "sample_mode": "Uniform"
    },
    "output": {
        "sheets_dir": "sheets/",
        "sheet_naming": "{char}_{anim}_{dir}.png",
        "tres_file": "warrior_frames.tres",
        "meta_file": "warrior_meta.json"
    },
    "animations": {
        "idle": {
            "frame_count": 8,
            "loop": true,
            "fps": 12,
            "length": 0.667,
            "sample_times": [0.0, 0.083, 0.167, 0.25, 0.333, 0.417, 0.5, 0.583]
        },
        "attack_slash": {
            "frame_count": 12,
            "loop": false,
            "fps": 12,
            "length": 1.0,
            "sample_times": [0.0, 0.083, 0.167, ...]
        }
    }
}
```

## Changelog

### v2.0 - Auto Sprite Sheet Pipeline
- **New: `extensions/` module** -- Automated 3D to 2D isometric sprite sheet generation
  - 26.57-degree true isometric camera with 4/8/16 direction orbiting
  - Three animation sampling modes (Uniform, Keyframe, Adaptive)
  - Automatic sprite sheet assembly and SpriteFrames `.tres` generation
  - JSON metadata export with timestamps and full settings
  - Centralized path management with safe filename sanitization
  - Full UI with model/animation/output directory browsing, progress bar, and log panel
- **New: `scenes/auto_spritesheet.tscn`** -- Standalone scene for the auto pipeline

## Design Documents

Detailed design rationale and architecture are in `docs/design/`:

- `auto_3d_to_2d_spritesheet_26deg.md` -- Full project design for the auto pipeline
- `godot_isometric_3d_to_2d_project.md` -- Scene architecture and subsystem design
- `godot_3d_to_2d_microtune.md` -- PixelRenderer integration strategy
