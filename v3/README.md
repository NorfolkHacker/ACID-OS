# Acid OS v3: under the hood

This is the developer's guide to the code. If you just want to run Acid OS or
write apps for it, start with the [main README](../README.md) and the
[manual](../docs/manual-v3/README.md).

Run every command here from the **top folder of the repository**, not from
inside `v3/`. The OS finds its apps through paths like `v3/apps/...`.

## What's here

The OS is a Cargo workspace. Most of it is `no_std`, so the core can move to
small hardware later; only the Lua host and the desktop backend need the
standard library.

| Folder | What it is |
| --- | --- |
| `crates/acid-platform` | The traits every backend implements |
| `crates/acid-gfx` | Drawing: RGB565 canvases, circles, the font, the wallpaper |
| `crates/acid-kernel` | Windows, input routing, the compositor, starting apps |
| `crates/acid-synth` | The synthesiser |
| `crates/acid-api` | The `acid_*` calls apps make, independent of Lua or WASM |
| `crates/acid-lua` | Runs each app in its own Lua 5.4 VM |
| `crates/acid-wasm` | Runs WASM carts under wasmi, with memory and CPU limits |
| `crates/acid-hosted` | The desktop backend for Linux and Windows: threads, a window, sound |
| `crates/acid-os` | Boots the system; this is the program you run |
| `crates/acid-testkit` | A fake platform so tests can run without a screen |
| `apps/` | The built-in Lua apps; `apps/lib/` holds code they share |
| `carts/` | Carts you can install with Load Cart |
| `carts-src/` | Rust source for WASM carts (a separate workspace) |
| `fsroot/` | The filesystem the OS sees |
| `tools/` | Lua test scripts and data generators |

## Running

```sh
cargo run --release --manifest-path v3/Cargo.toml -p acid-os
```

Acid OS opens on a screen-size picker; add `-- --screen 640x480` (or `640x360`, `800x600`, `1024x600`) to skip it.

Add `-- --app acid_blocks` to open an app straight away. Any app in `v3/apps/` with
an `.app.toml` manifest works, using the file's name (`acid_blocks`, `piano`,
`file_manager` and so on). Setting `menu = false` in a manifest hides that app
from the Menu.

To check your sound works, this plays a short arpeggio:

```sh
cargo run --manifest-path v3/Cargo.toml -p acid-hosted --example beep
```

## Carts

A cart is an app you install yourself with the Load Cart app, rather than one
that ships with the OS. Load Cart looks in `v3/carts`, the `carts` folder in
your home folder (`~/carts`, or `%USERPROFILE%\carts` on Windows) and on
removable media. Installed carts are less trusted than built-in apps: they can
only write files under `Home`, and they can't close or rearrange other
windows.

There are two kinds:

- **`.cart` files** are Lua programs.
- **`.wasm` files** are WebAssembly modules. They always run in the stricter
  cart sandbox, with their memory and CPU capped.

### Building a WASM cart

WASM carts are written in Rust with the `acid-cart` crate in
`carts-src/acid-cart`, a separate workspace so the OS never needs the
WebAssembly target. The [manual's WASM chapter](../docs/manual-v3/10-wasm-carts.md)
shows how to write and build one.

## Testing

```sh
cargo test --manifest-path v3/Cargo.toml --workspace
```

It needs the tools from [Installing Acid OS](../docs/installing.md), plus the
WebAssembly target, because one test builds the example cart from source
(without the target, that test fails and says why).

A few things the tests check that are worth knowing about:

- **The screen, pixel for pixel.** `acid-os` compares what it draws against
  reference frames committed to the repository.
- **The synth, byte for byte.** `acid-synth` plays a script and compares the
  output against a committed recording.
- **The manual.** Every complete example in `docs/manual-v3/` runs as a test,
  and every snippet is checked to parse. Run just those with
  `cargo test --manifest-path v3/Cargo.toml -p acid-os --test manual`.

The reference frames and the synth recording are the source of truth. If one
of those tests fails, fix the code. Don't regenerate the reference to make the
test pass.
