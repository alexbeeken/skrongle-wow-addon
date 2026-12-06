# Compatibility

How Skrongle behaves next to other addons and in restricted content. Entries marked "not yet checked" are filled in from the in-game checklist of the issue named.

## Nameplate words (#16)

Skrongle puts its own text under each enemy nameplate. It parents and anchors that text to the **base nameplate frame** the game creates (`C_NamePlate.GetNamePlateForUnit`), 2 pixels below its bottom edge. It never reads, moves, hides or restyles anything on the plate, including Blizzard's unit frame and name text.

| With | Result |
|---|---|
| Blizzard nameplates | Not yet checked in the client. |
| Plater | Not yet checked. Expected to work: Plater replaces Blizzard's unit frame but keeps the base plate, which is all Skrongle uses. The label may overlap Plater's cast bar or debuffs, since it sits at the bottom edge of the base plate. |
| Platynator | Not yet checked. Same expectation as Plater. |

Known limits, by design:

- **Friendly-only and forbidden nameplates** (for example friendly players inside instances) get no label. The client does not hand those plates to addons.
- **Instances:** off by default (`platesInInstances`).
- **Restricted content** (where the client hides unit data): the term is still shown. The meaning is added only when the client allows comparing the plate's unit with the target; when that answer is hidden, the label stays on the term alone. An enemy keeps the same word across plate changes only when its GUID is readable.
- **Corpses:** nothing is shown; the label goes with the nameplate.
- If the game ever reports "Skrongle has been blocked from an action" in combat, set `parentToPlate` to `false` at the top of `Skrongle/World/Plates.lua` (labels then stay children of `UIParent` and are only anchored to the plate) and record it here.
