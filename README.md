# Key Lento Safehouse — PengVIn port (Linux)

> **Chapter 1 spoilers.** This mod restores Jason's Key Lento house to how it was before the
> Chapter 1 fire and makes it a working safehouse again. If you have not finished Chapter 1, stop
> here.

Key Lento Safehouse restores Jason's Key Lento house as a working safehouse after the Chapter 1
fire, on Linux through [PengVIn](https://radicle.network/nodes/iris.radicle.network/rad%3Az2K8fticzSEZb5PF9YDFk2GHY3V3b)
and [VISE](https://github.com/letilav0/VISE) (the Luau scripting runtime).

In a post-Chapter-1 save the house is burnt-out and no longer a safehouse. Two pieces work
together: the script clears the burnt-out look inside and out, while the ownership tool hands the
property back to your save so the game's own safehouse system provides it — map icon, bed and
wardrobe.

Optional: with the GTA VI disc golf mod installed the script also places a basket and a disc in
the yard; without that mod they just don't appear.

## How it works

- **Ownership (save edit):** `tools/Own-JasonsHouse.py` flips the house's estate ownership flag and
  adds the property (with its parking and garage containers) to your inventory, so the game treats
  it as your safehouse — its own map icon, bed and wardrobe then work.
- **Visual restore (script):** near the house the script removes the fire and damage IPLs and
  requests the intact ones, and puts the interior's entity sets back the way they were. It only
  acts on saves where the burnt-out look is actually present, holds off while a story mission is
  running, and re-asserts while you're nearby, so it survives cell reloads, fast travel and relogs.
- **Safehouse function:** comes from the game itself — once the tool has handed the property back,
  the native safehouse system provides the map icon, bed and wardrobe. The script adds none of
  these itself.
- **Yard disc golf (optional):** if the GTA VI disc golf mod is installed, the script asks its
  spawner plugin for a basket and a disc in the yard.

## Disabling & removal

The mod has no hotkeys. To turn it off, disable it in PengVIn's mod list (or set `ENABLED = false`
at the top of `key-lento/scripts/key_lento_safehouse.luau`). To remove the script: disable
it, **save**, quit, then run `./uninstall.sh`. The save edit is independent of the script — the
game keeps the house as your property until you restore the backup the tool took (see
[Own-JasonsHouse](#own-jasonshouse) below).

## Install

Requires PengVIn with the `vise` mod installed and enabled.

```sh
./install.sh          # builds if needed, copies into ~/.local/share/PengVIn/mods/key-lento
```

PengVIn's Mod Browser installs only `key-lento/` (the script) — the ownership tool is not part
of a Browse install; run it from a clone of this repo.

Run the ownership tool once (game closed), then load a **post-Chapter-1 save** and walk to Jason's
house (Key Lento, building centre ≈ X -2350, Y -5530).

## Build from source

```sh
cargo build --profile quick   # produces target/quick/libkey_lento.so
```

The workspace vendors its two build dependencies (`sdk/pengvin-mod`, `vise-bridge`), so it builds
standalone with a Rust 1.100.x toolchain. The `.so` is only a bridge that tells VISE where
`scripts/` lives — there is no native plugin code.

## Own-JasonsHouse

`tools/Own-JasonsHouse.py` restores the house in a story save so the game's own safehouse system
recognises it. It changes exactly two things: adds the house to your inventory as an owned property
(`0x85e736e9`, with its parking `0x29a5f3a0` and garage `0xb614395b` containers), and flips the
house's estate entry (`0x4fdf20e8`) ownership flag (`0x67d26872`) from 0 to 1. It only works on
post-Chapter-1 saves (house burnt-out, no longer a safehouse); on anything else it stops with a
clear message and writes nothing.

```sh
python3 tools/Own-JasonsHouse.py            # list your saves, pick one
python3 tools/Own-JasonsHouse.py --yes      # newest save that doesn't own the house
```

**Safe and reversible:** the game must be closed; it backs up every save first
(`~/Documents/JasonsHouse-backups/`), decrypts with `jh-savepack` (using your own
`game_scarlett_master.exe`), and writes the result as a NEW version next to the old one. To undo,
restore that backup — don't delete the version folders by hand: PengVIn prunes older versions on
launch, so removing the new folder after a launch can empty the save slot. The tool is an
independent implementation; the save packer is this repo's Linux C port of the GPL-3.0 packer base
from Jason's House (`tools/LICENSE-GPL-3.0.txt`; `tools/source/` holds the `jh-savepack` C source).
If `jh-savepack` is missing, the tool builds it from `tools/source/`, which needs a C compiler
(`cc`, `gcc` or `clang`).

## Repo layout

```
Cargo.toml                  workspace root (sdk + vise-bridge + key-lento)
sdk/pengvin-mod/            vendored PengVIn mod ABI crate
vise-bridge/                vendored VISE registration bridge crate
key-lento/
  mod.toml                  PengVIn mod manifest (requires = ["vise"])
  src/lib.rs                bridge (GenericViseMod, NAME = "key-lento")
  scripts/key_lento_safehouse.luau   the mod: IPL restore + interior sets + yard disc golf
tools/
  Own-JasonsHouse.py        save-ownership tool (estate flag + inventory property)
  jh-savepack, source/      GPL-3.0 save packer (decrypt/encrypt with your game exe)
THIRD-PARTY.md              bundled-component licences
install.sh / uninstall.sh
```

## Credits

- **Jason's House — the original mod and concept: [extralifemike](https://github.com/extralifemike/jasons-house-safehouse).**
  This repo is an independent Linux/PengVIn implementation of that safehouse concept: the Luau
  script and the `Own-JasonsHouse.py` tool were written from scratch for this repo and reuse only
  community-documented save-format facts plus the GPL-3.0 packer base credited below — no code from
  the original project. The packer shipped here as `jh-savepack` + `tools/source/` is a Linux C
  port of the packer from
  [GTA6SaveEditor, Xbox (VODKA) edition](https://github.com/quzopl/astraxo-gta6-save-editor),
  based on [Astra XO](https://github.com/jazzbuzz/astraxo-gta6-save-editor) by JazzBuzz and
  [Save Garage](https://github.com/NotHGM/save-garage) by NotHGM — GPL-3.0 like the original
  (`tools/LICENSE-GPL-3.0.txt`).
- **VISE** by letilav0 ([github.com/letilav0/VISE](https://github.com/letilav0/VISE), MIT) — the
  Luau runtime this runs through; its clean-room compatibility headers are vendored under
  `vise-bridge/sdk` (notice: `LICENSE-VISE-MIT.txt`).
- **PengVIn** — the Linux mod host (official repo on Radicle).

See [THIRD-PARTY.md](THIRD-PARTY.md) for the full component list.

## License

GPL-3.0-or-later (see `LICENSE`; bundled components: [THIRD-PARTY.md](THIRD-PARTY.md)). This
project is independent and has no affiliation with Rockstar Games or Take-Two Interactive.