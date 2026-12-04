# Web fullscreen and pointer-lock recovery (TPS demo)

Browsers can drop **fullscreen** and **pointer lock** at any time (Escape, focus
loss, tab switch, exiting fullscreen with the browser UI), and both can only be
re-requested from a genuine user gesture. The TPS demo therefore used to end up
windowed with a free mouse after the first Escape during gameplay, and it also
asked for fullscreen during scene loads, which the browser refuses (and logs
`Failed to execute 'requestFullscreen' … user gesture`).

The demo project now records what it wants and re-requests whatever the browser
dropped on the next left click (mouse or touch). The fix lives in the TPS demo
project, not in the engine; a self-contained patch is kept here so a fresh
checkout of the demo can be fixed again:
[`docs/web-immersive/tps-demo-web-immersive.patch`](web-immersive/tps-demo-web-immersive.patch)
(applies with `patch -p1` from the demo project root; verified against
`tps-demo-4.5-90f2e38`).

## Behaviour

- Boot on Web: no fullscreen request (it would be denied without a gesture and
  log a console warning). The configured "Exclusive Fullscreen" display mode is
  treated as the plain browser fullscreen the platform actually supports.
- First click (menu or gameplay) enters fullscreen if the display-mode setting
  asks for it.
- During gameplay the first click captures the mouse (pointer lock); Godot no
  longer requests pointer lock from the level transition, where it is refused.
- After the browser drops fullscreen, pointer lock, or both, the next click
  re-requests them: pointer lock is requested **before** fullscreen because a
  fullscreen request consumes the click's transient activation (calling
  `requestPointerLock()` afterwards fails with
  `A user gesture is required to request Pointer Lock`).
- Deliberate choices win: picking "Windowed" in Settings, applying display
  mode, or toggling fullscreen updates the intent so a click does not force
  fullscreen back on.

## Files (demo project)

- `menu/web_immersive.gd` — new autoload (`WebImmersive`): records
  `wants_fullscreen` / `wants_capture`, handles left-click / touch and restores
  the dropped state; only active on `OS.has_feature("web")`.
- `project.godot` — registers `WebImmersive`.
- `main/main.gd` — no boot-time fullscreen request on Web; sets
  `wants_capture` when a level becomes the active scene (cleared for the menu).
- `menu/settings.gd` — keeps `wants_fullscreen` in sync with the applied
  display mode and the F11 toggle; on Web, scene loads only record the intent.
- `player/player_input.gd` — skips the pointer-lock request during the level
  transition on Web (`WebImmersive` captures on the first click).

## Verification

CDP-driven headless Chrome/WebGPU session against the published site (engine
`[b1276f2498c]` at the time of that run; the site has since been re-exported at `[2d025146601]`
with no WebImmersive changes), with focus emulation so fullscreen/pointer lock are real:

| step | state after |
|---|---|
| boot (menu) | fullscreen off, pointer lock off (no boot fullscreen request, 0 console warnings) |
| click canvas | fullscreen on |
| `document.exitFullscreen()` then click | fullscreen back on |
| click PLAY, level loads | fullscreen on, pointer lock off |
| click canvas (gameplay) | fullscreen + pointer lock on |
| `exitPointerLock()` + `exitFullscreen()` then click | both back on |
| Escape (browser drops both) then click | both back on |
| console | 0 `ERROR:` lines, 0 page errors, 0 `requestFullscreen` warnings |

The game itself keeps rendering (screenshots after recovery show the level), and
the only console output is the engine banner and the demo's `[TPS]` lines.
