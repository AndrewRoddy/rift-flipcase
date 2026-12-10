# rift-flipcase

Neovim's `~` for rift: flip the case of the character under the cursor, or of
everything selected.

| Mode | Key | Does |
|---|---|---|
| Normal | `~` | Flips the character under the cursor and moves one right |
| Visual (`v`, `V`, `<C-v>`) | `~` | Flips the selection and returns to Normal at its start |

- Works on ASCII plus Latin-1, Latin Extended-A, Greek and Cyrillic letters
  (`é` ↔ `É`, `ω` ↔ `Ω`, `ж` ↔ `Ж`). Everything else is left alone.
- On the last character of a line the cursor stays put, like Neovim.
- `u` undoes it in one step.

rift doesn't pass counts to plugins, so `5~` flips one character. Use
`:FlipCase 5` instead. `.` doesn't repeat it either: rift 0.8 only dot-repeats
its built-in commands, not plugin mappings.

## Commands

| Command | Does |
|---|---|
| `:FlipCase [N]` | Flip N characters (default 1) from the cursor |
| `:FlipCaseSelection` | Flip the selection |

## Options

```lua
{ "AndrewRoddy/rift-flipcase", opts = {
  key = "~",  -- "" to disable the mappings
} },
```

## Install

rift-flipcase installs through riftpm. Install riftpm first from
[Monster0506/riftpm](https://github.com/Monster0506/riftpm) (see its README),
then add rift-flipcase to your `plugins.lua` spec:

```lua
{ "AndrewRoddy/rift-flipcase" },
```

Run `:PluginSync` to clone it.

Tested with rift 0.8.0.
