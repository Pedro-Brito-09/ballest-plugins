# Tower Builder

A track editor kit for tower climbs in [Ballest of Them All](https://store.steampowered.com/app/3339810/), through the
[Ballest plugin manager](https://github.com/AnythingGoes-ballest/ballest-plugin-manager) (host 0.39.0 or later). It
opens as a tab in the editor's left panel.

## Towers and floors

- **Build a tower** standing on the water: a chain of cube floors (100 × 100 × 100 studs by default), each one a
  room with its walls, glass side (the editor's own flat glass), floor and ceiling built around it. Several towers can
  share one map.
- **Add floors** up, down or to any side of the current one; the floors after it move along. Change which way a floor
  joins the one before it, or delete a floor, the same way.
- **Each floor its own look:** frame style (hollow shaft, open frame, no frame), glass side, solid bottom, and its
  material, picked from swatches of the editor's own material library.
- **Joins are worked out from where floors stand:** walls open between floors that touch, ceilings close sideways runs,
  and a face two unrelated rooms share is split, half in each one's colour.

## Moving, turning and tilting

- Move a tower beside the start or to where you're looking, or turn it a quarter left or right; everything inside goes
  with it.
- **By hand works too:** drag, turn or tilt a whole tower or any floor with the editor's gizmo, and the tower follows.
  Floors built after a turned or tilted floor carry on from it.
- Each floor's frame is one of the editor's groups, named after its tower and floor (`tower1Floor3`: the editor takes
  letters and digits only): clicking a wall selects that floor, and selecting a piece makes its tower and floor the
  current ones.

## Undo

Every button is one step of the editor's own history: one **Ctrl+Z** takes the whole change back, one **Ctrl+Y**
brings it again. A new tower is built as fast as the editor allows without stalling the game: about 10 floors a
frame, so a 10-floor tower is one step, and a taller one takes a Ctrl+Z for each 10 or so floors.

## Also

- Move selected pieces into the current floor, or copy a floor's pieces to the next floor.
- Select every wall, or every floor and ceiling, of a tower to repaint them in the details panel.
- Guides drawn round the tower's floors, and a floor counter during test runs.
