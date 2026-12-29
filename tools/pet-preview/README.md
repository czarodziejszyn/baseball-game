# Pet preview harness

Renders the real `src/shared/PetModels.luau` outside Roblox, to check pet shapes without opening Studio.
Uses [Lune](https://github.com/lune-org/lune) (a Luau runtime with Roblox `Instance`/`CFrame`/`Vector3` APIs)
and a tiny Python painter's-algorithm renderer (numpy + Pillow). Flat shading only: no fur texture,
shine, neon glow or particles.

```
cargo install lune --locked          # once (takes a few minutes)
./prep.sh                            # copies Pets/PetModels with Lune shims into this folder
lune run dump.luau > dump.jsonl      # builds all 27 pets, one JSON line of parts per pet
python3 render.py dump.jsonl         # 3/4 views -> pets_1.png, pets_2.png, pets_3.png
python3 views.py                     # front + side sheets per world -> ~/Pictures/pet_previews/
```

If `lune run dump.luau` errors, the same error would happen in Roblox (it runs the real code).
Generated files (Pets.luau, PetModels.luau, dump.jsonl, *.png) are ignored by git.
