# Cabbit icon candidates

The two candidate app icons of the `redesign-app-icon-as-cabbit` change, kept side by side until the owner chooses one. Its decisions are in [`openspec/changes/redesign-app-icon-as-cabbit/design.md`](../../../openspec/changes/redesign-app-icon-as-cabbit/design.md). This folder is deleted when the chosen candidate becomes the app icon.

The artwork here is covered by [`resources/icon/LICENSE`](../LICENSE), like the rest of `resources/icon/`.

| | A | B |
|---|---|---|
| Ears | End inside the tile | Longer, cut off by the tile's top edge |
| At 512 px | ![Candidate A at 512 px](a.png) | ![Candidate B at 512 px](b.png) |
| At Dock size, 128 px | ![Candidate A at 128 px](a-dock.png) | ![Candidate B at 128 px](b-dock.png) |

The four images are what macOS 27 shows for a test app carrying each candidate, so the corner shape, edge light and shadow are the system's, not the drawing's.

## Files

| File | What it is |
|---|---|
| `make_cabbit.py` | Draws both candidates, each in the five drawings macOS picks between by size |
| `a.png`, `b.png` | Each candidate as macOS 27 shows it at 512 px |
| `a-dock.png`, `b-dock.png` | The same at 128 px |

## Drawing them

From the repository root, with `rsvg-convert` installed (`brew install librsvg`):

```sh
python3 resources/icon/concepts/make_cabbit.py /tmp/cabbit
rsvg-convert -w 512 /tmp/cabbit/a-large.svg -o /tmp/cabbit/a-large.png
open /tmp/cabbit/a-large.png
```

The script writes `<candidate>-<size>.svg` for `a` and `b` in five sizes: `large` (512 and 1024 px), `dock` (128 and 256 px), `mid` (64 px), `small` (32 px) and `tiny` (16 px). A drawing rendered this way has the tile's own corners and no edge light, so it looks a little different from the images above.

To change the tile's colours, edit `BASE` and `BLOBS` at the top of the script. The character's shapes are in `cabbit()`, and the two ears in `ear_a()` and `ear_b()`.
