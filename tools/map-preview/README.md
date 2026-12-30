# Map preview

Runs the **real map builder** (`src/server/MapBuilder`) in Lune and renders every world to PNG, so the
look of the arenas can be checked without Studio.

```
./prep.sh                                       # copies the map code with Lune shims into ./build
(cd build && lune run dump.luau > ../map.jsonl) # builds all worlds, one JSON line of parts per world
python3 render.py map.jsonl out                 # 4 views per world -> out/<world>-<view>.png (~1.5 min)
python3 render.py map.jsonl out --world Stadium --size 1920x1080
```

Barrier check: `(cd build && lune run barriers.luau)` walks every edge of each world's play area
(`Worlds.GetPlayArea`) and reports gaps where nothing solid stands at knee, waist and above-jump height.

Views: `batter` (behind the plate, like the game), `far` (halfway down the field, looking at the end),
`overview` (high up at an angle), `side`.

`render.py` is a small z-buffer rasterizer (numpy + Pillow): flat colours with sun shading, Neon glows,
distance haze in the Atmosphere colour. No textures, text, shadows or skybox - it's for shapes,
colours and layout. The map's `Random` is a stand-in (`rt.luau`), so randomly scattered props (trees,
hills, patches) sit in other spots than in the game. Terrain (Ground.luau) is drawn as plain blocks and
balls in the material's colour - real Roblox terrain (grass blades, rock detail, water) looks much richer.
