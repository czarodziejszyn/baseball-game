# Icon + promo art generator

| Script | Makes |
|---|---|
| `passes.py` | Gamepass / developer product icons, 512x512 -> `assets/icons/passes/` (+ `_preview.png`, circle-cropped like Roblox shows them) |
| `promo.py` | Game icon (512x512) + 4 thumbnails (1920x1080) -> `assets/icons/game/` |

```
python3 passes.py

# promo art needs the pets (bare, no rarity rings) and the world renders:
(cd ../pet-preview && ./prep.sh && lune run dump.luau noeffects > /tmp/pets.jsonl)
(cd ../map-preview && ./prep.sh && (cd build && lune run dump.luau > /tmp/map.jsonl) &&
  python3 render.py /tmp/map.jsonl /tmp/maps --size 2880x1620 --views hero)     # ~10 min
python3 promo.py /tmp/pets.jsonl /tmp/maps

# a thumbnail from your own Studio screenshot (better lighting than the preview renders):
python3 promo.py --shot screenshot.png "HIT IT MILES!" out.png
```

Everything is drawn in code (Fredoka font, numpy/scipy/Pillow): thick dark outlines, flat fills,
sunbursts. Pets and worlds come from the real game models via the preview renderers.
