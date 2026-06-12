# QLab 5 to 4 Migrator

An AppleScript utility for migrating QLab 5 workspaces to QLab 4 format.


## Overview

This tool automates the process of converting a QLab 5 workspace to QLab 4 by:
- Creating matching cue lists in the destination workspace
- Migrating all supported cue types with their properties
- Mapping cue targets and references
- Preserving common cue properties (names, numbers, colors, notes, timing, armed state, etc.)
- Generating a detailed migration report with warnings and notes

## Requirements

- **macOS** (AppleScript required)
- **QLab 5** (source application)
- **QLab 4** (destination application)
- Both applications must be running with workspaces open before running the script

## Usage

1. Open QLab 5 and load the workspace you want to migrate
2. Open QLab 4 and create an empty destination workspace
3. Run the script (execute or open with Script Editor)

```
osascript migrate-qlab5-to-qlab4.applescript
```

4. Confirm the source and destination workspaces in the dialog
5. Review the migration report for any warnings or manual steps needed

## Supported Cue Types

The script migrates the following cue types:

### Container Cues
- **Group** – with mode conversion (timeline, fire_first_and_enter, fire_random)
  - ⚠️ Playlist mode is converted to "start first and go to next cue" (QLab 5-only feature)

### Media Cues
- **Audio** – with playback properties (rate, loop, start/end times, pitch shift)
  - ⚠️ Output routing is cleared; must be re-assigned in QLab 4
- **Video** – with playback properties and layer/fullscreen settings
  - ⚠️ Spatial audio routing is dropped
- **Mic** – microphone input
  - ⚠️ Audio input patch must be re-assigned in QLab 4
- **MIDI File** – with playback rate

### Control Cues
- **Fade** – with duration and stop-when-done behavior
  - ⚠️ Spatial audio path data is dropped
- **Network** – with OSC message content
  - ⚠️ Network patches are mapped to patch 1; verify in QLab 4
- **Script** – with source code
  - ✓ Bundle ID automatically rewritten from QLab 5 to QLab 4
  - ⚠️ Script logic should be verified after migration
- **MIDI** – standalone MIDI events
  - ⚠️ MIDI patch reset to 1; must be re-assigned in QLab 4
- **Camera** – camera input
  - ⚠️ Camera patch must be re-assigned in QLab 4

### Action Cues
- **GoTo**, **Start**, **Stop**, **Pause** – with target references
- **Arm**, **Disarm**, **Load**, **Reset** – with target references
- **Devamp**, **Target** – with target references
- **Wait** – with duration
- **Memo**, **Text**, **Timecode**, **Light** – basic properties

## Known Limitations

1. **QLab 5-Only Features Dropped:**
   - Playlists (converted to standard groups)
   - Spatial audio configuration
   - Override system
   - Any QLab 5-specific cue types not listed above

2. **Patches and Routing:**
   - Audio output routing is cleared
   - MIDI patches are reset to patch 1
   - Network patches are mapped to patch 1
   - Camera patches are cleared
   - All must be manually re-assigned in QLab 4

3. **Text Cues:**
   - Text content requires manual re-entry in QLab 4

4. **Unknown Cue Types:**
   - Unknown cue types are replaced with Memo cues

## Migration Report

After migration completes, a detailed report is displayed showing:
- Source and destination workspace names
- Number of cues migrated
- Number of cues skipped
- List of items requiring manual attention (warnings and notes)

A log is generated for:
- Failed cue creation
- Unresolved target references
- Dropped QLab 5-only features
- Patches that need reassignment
- Any errors encountered during migration

## Technical Details

### Property Migration

The script preserves the following cue properties during migration:
- **q name** – cue name
- **q number** – cue number
- **q color** – cue color
- **notes** – cue notes
- **pre wait** / **post wait** – timing delays
- **continue mode** – auto-continue or auto-follow behavior
- **armed** – armed/disarmed state
- **flagged** – flagged state
- **cue target** – target references (resolved after all cues are created)

### Cue List Mapping

- Source cue lists are mapped by index to destination cue lists
- If fewer cue lists exist in destination, new ones are created
- If creation fails, cues are appended to the first available list

### Target Resolution

Cue targets are resolved in a second pass after all cues are created, ensuring all target references are valid.

## Error Handling

- Cues with invalid or missing targets generate warnings
- Missing files or invalid properties generate warnings but do not stop migration
- Failed cue creation is logged with error details; cue is skipped and counted in report
- The script continues processing even when individual cues fail

## License

See LICENSE file in this repository.
