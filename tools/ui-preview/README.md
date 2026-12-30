# UI preview harness

Runs the **real client UI code** (`src/client`, `src/shared`) outside Roblox and draws it to PNG, at
desktop and phone size, so layout problems show up without opening Studio.

```
cargo install lune --locked        # once (a few minutes)
./render_all.sh                    # every scene, desktop + phone -> out/<scene>-desktop.png, -phone.png
./render_all.sh out pets swing     # just these scenes
RATIO=2 ./render_all.sh            # 2x pixels (sharper, for zooming in)
```

Needs Python 3 with Pillow, numpy and fontTools, and the Fredoka / Noto fonts in
`/usr/local/share/google-fonts/` (paths at the top of `render.py`).

| File | What |
|---|---|
| `runtime.luau` | A tiny fake Roblox for Lune: Instances that record their properties, signals, services (Players, TweenService, ...), and a module loader that mirrors the Rojo tree so `require(script.Parent.UI)` works unchanged |
| `scene.luau` | Starts the client with a made-up mid-game player (World 2, 14 pets of every rarity), sets up a scene, prints the PlayerGui as JSON |
| `render.py` | Lays the JSON out like Roblox (UDim2, anchor points, list / grid layouts, padding, UIScale, size constraints, scrolling frames) and draws it (rounded corners, strokes, gradients, scaled + wrapped rich text in Fredoka, emoji) |
| `render_all.sh` | Runs every scene at 1586 x 768 (desktop) and 844 x 390 touch (phone) |

Scenes: `hud`, `shop`, `shop_balls`, `pets`, `worlds`, `zones`, `store`, `swing` (a swing in progress),
`toasts` (notifications + record banner).

What it can't show: 3D viewports (pets / bats are a labelled circle), images, rotation, animations
(tweens jump to their end, `task.delay` never fires), and colour emoji (drawn in one colour). The grey
shapes are the Roblox top bar and, on phones, the thumbstick and jump button - UI must not sit on them.
It matches Roblox closely (checked against real screenshots) but not pixel-for-pixel: confirm in Studio.

If the client code starts using a new Roblox API, `runtime.luau` may need a stub for it (the error
message names the missing method or event).
