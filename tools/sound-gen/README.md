# Sound generator

Makes every sound in `src/client/Sounds.luau` from scratch: numpy/scipy synthesis, no samples, no
downloads. Output: `assets/sounds/<Name>.ogg`, one file per `LIBRARY` entry (49 files, ~14 MB).
The music is original: 3 tracks per world, composed in `songs.py`.

| File | What |
|---|---|
| `dsp.py` | Building blocks: oscillators, plucked strings, bells, filters, reverb, envelopes, seamless-loop helpers |
| `sfx.py` | All effects: bat cracks, explosions, meteor, crowd cheers, UI, rewards (one function per sound) |
| `music.py` | Instruments, drums, the step sequencer (`Song`) and the ambience loops |
| `songs.py` | The 9 music tracks: melodies in a short text notation (`mel("E5:1.5 D5:.5 ...")`), chords by name (`"Cmaj7 Am7"`), arrangement per section |
| `generate.py` | Builds everything, sets levels, writes the .ogg files, prints a report |
| `upload.py` | Uploads the files to Roblox and writes the IDs into `Sounds.luau` |

## Regenerate

```
pip install numpy scipy matplotlib     # matplotlib only for --preview
python3 generate.py                    # all sounds (needs ffmpeg on PATH), ~30 s
python3 generate.py Click Error        # just these
python3 generate.py --preview DIR      # + spectrogram sheets and WAVs in DIR
```

The output is deterministic down to the byte (seeded by sound name, bit-exact Ogg), so in git a file
only shows as changed when its sound really changed - those are the ones to re-upload.
The report shows length, peak, loudness and, for loops, `seam`: the jump at the loop point vs. the audio
around it (below 1 = no audible seam). One-shots are peak-normalised to -1 dB (the `Volume` in `LIBRARY`
sets how loud they play); music tracks are matched in loudness (-17 dB RMS), ambience at -22 dB RMS.
Ambience loops are seamless (reverb tails folded onto the start); music tracks have real endings and
the game plays a world's tracks one after another.

Things that sounded bad before (keep them out): pulsed insect noise (cicadas at ~50 Hz pulses = "a bee
next to your ear"), strongly voiced synthetic crowd voices (drone), identical repeated claps (~100 Hz buzz).

To change a sound: edit its function (same name as in `LIBRARY`), regenerate just that one, listen,
then re-upload it (`upload.py --only Name` gives it a new ID).

## Put them in the game

Uploaded audio must belong to the same owner as the game (your user, or the group if the game is a
group game). Roblox moderates audio (usually a few minutes) and limits audio uploads per month.

**A) Automatic** (Open Cloud API key, standard-library Python only):

1. https://create.roblox.com/dashboard/credentials -> Create API Key -> add **Assets** API with
   **Read** and **Write**, allow your IP (or `0.0.0.0/0`), copy the key.
2. `python upload.py --api-key KEY --user-id YOUR_USER_ID` (or `--group-id GROUP_ID`)

Each finished upload is saved to `assets/sounds/ids.txt` straight away, so it can be stopped and
re-run; already uploaded sounds are skipped. At the end the IDs are written into `Sounds.luau`.
(Tested against a fake server only: the real Roblox API can't be reached from the dev machine.)

**B) By hand**: Studio -> View -> Asset Manager -> Bulk Import the .ogg files (or Creator Dashboard ->
Upload Asset). Write the IDs into `assets/sounds/ids.txt` as `CrackPerfect = 1234567890`, one per line,
then `python upload.py --set-ids`. Or paste them straight into `Sounds.luau`.
