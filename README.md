# Acid OS v3

Acid OS is a tiny operating system with a desktop, a handful of apps and
some games, written in Rust. Right now it runs in a window on Linux and
Windows, so you can try it without flashing anything. The long-term plan is
to run it on microcontrollers and small single-board computers too.

Apps are written in Lua. Each one gets its own window and runs separately
from the others, so a buggy app can't take the rest of the system down with
it. Apps you install yourself are called **carts**, written in Lua or in
anything that compiles to WebAssembly. Carts are sandboxed, and their windows
get an amber border so they can't pose as part of the OS.

Out of the box you get:

- a terminal, a file manager, a text editor, a system monitor, network and
  settings apps;
- Sprite Paint, for pixel art and animated sprites;
- Acid Tracker, an eight-track tracker for `.trk` songs, with its own audio
  scripting language (`.snd`);
- games: Acid Blocks, Breakout, Acid Blaster, AcidStorm, Acid Snake, Acid
  Invaders and Acid Rocks;
- a little piano, and a spinning 3D demo.

## Getting started

Acid OS runs on **Linux** and **Windows 10/11**. The quickest way to try it
is a ready-built download from the
[Releases page](https://github.com/NorfolkHacker/ACID-OS/releases); unpack it
and run `acid-os`. To build it yourself, the
[installation guide](docs/installing.md) covers both systems in full: every Linux
distribution's packages, Windows setup, where your files are kept, carts,
upgrading, uninstalling and troubleshooting. The short version:

**1. Install the tools.**

- **Linux** (Debian/Ubuntu shown; the guide has Fedora, Arch and SteamOS):

  ```sh
  sudo apt install build-essential pkg-config libasound2-dev git curl
  curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh
  ```

- **Windows:** install [Git for Windows](https://git-scm.com/download/win),
  then run `rustup-init.exe` from [rustup.rs](https://rustup.rs) and let it
  install the Visual Studio C++ build tools. Use a new PowerShell window for
  the steps below.

You need Rust 1.88 or newer (`cargo --version`).

**2. Get the code and run it**, from the top folder of the repository:

```sh
git clone https://github.com/NorfolkHacker/ACID-OS.git
cd ACID-OS
cargo run --release --manifest-path v3/Cargo.toml -p acid-os
```

The first build takes a few minutes. Acid OS opens on a screen-size picker;
press Enter for the default. Open apps from the **Menu** at the top left;
games, Sprite Paint and Acid Tracker open from the **File Manager**'s
**Games** and **Apps** folders.

Your own files are kept outside the repository, in `~/.local/share/acid-os/`
on Linux and `%APPDATA%\acid-os\` on Windows, so `git pull` never touches
them.

### Playing the games

| Game | Controls |
|---|---|
| Acid Blocks | Left and Right move, Up rotates, Down drops a row |
| Breakout | Hold the pointer to move the paddle |
| Acid Blaster | Click the enemies before they reach the bottom |
| AcidStorm | Hold W A S D to move and the arrows to fire (two at once for diagonals), or hold the pointer to fire at it. P pauses. |
| Acid Snake | Arrows or W A S D turn, or tap where to go. P pauses. Rainbow pellets are worth five. |
| Acid Invaders | Left/A and Right/D move; Space, Up or W fires (hold to keep firing). Shoot the saucer for a triple shot. |
| Acid Rocks | Left/A and Right/D turn, Up/W thrusts, Space fires, Down/S jumps through hyperspace |
| Acid Spin | Left and Right change the shape, Up and Down the speed, Space the drawing style |

After a game over, Acid Blocks restarts on any key, and Breakout and Acid
Blaster on a click; the others say what to press.

## Writing your own apps

The [manual](docs/manual-v3/README.md) walks you through it, from a
"hello world" window up to graphics, sound, games and WebAssembly carts.
Every example in it is checked by the test suite, so the code should work
as written.

## Under the hood

If you want to know how it's put together, how carts are built, or what the
tests check, read
[`v3/README.md`](v3/README.md).

## License

Acid OS is MIT licensed (see [`LICENSE`](LICENSE)). The bitmap font is under
a BSD license, and the bundled Lua under MIT; see
[`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md).
