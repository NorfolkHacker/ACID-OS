# Installing and running Acid OS

Acid OS runs in a window on **Linux** and on **Windows 10 and 11** (64-bit;
Windows 10 version 1607 or later). You can [download it ready-built](#download-a-release),
or build it from source with Rust. Building takes a few minutes the first
time and needs no administrator rights apart from installing the tools.

- [Download a release](#download-a-release)
- [1. Install the tools](#1-install-the-tools)
  - [Linux](#linux)
  - [Windows](#windows)
- [2. Get the code](#2-get-the-code)
- [3. Build and run](#3-build-and-run)
- [4. Options](#4-options)
- [5. Where your files are kept](#5-where-your-files-are-kept)
- [6. Installing carts](#6-installing-carts)
- [7. Upgrading](#7-upgrading)
- [8. Quitting and restarting](#8-quitting-and-restarting)
- [9. Running the tests](#9-running-the-tests)
- [10. Building WebAssembly carts](#10-building-webassembly-carts)
- [11. Uninstalling](#11-uninstalling)
- [12. Troubleshooting](#12-troubleshooting)

## Download a release

Each release on the
[Releases page](https://github.com/NorfolkHacker/ACID-OS/releases) has a
download for each system. Unpack it anywhere and run the program inside:

- **Linux:** `acid-os-VERSION-linux-x86_64.tar.gz`. Unpack it with
  `tar -xzf`, then run `./acid-os` in the folder it makes. It needs ALSA
  (`libasound2`, already there on most desktops) and a distribution from 2024
  or later.
- **Windows:** `acid-os-VERSION-windows-x86_64.zip`. Unpack it, open the
  folder and double-click `acid-os.exe`. The program isn't signed, so Windows
  may warn you first: choose **More info**, then **Run anyway**.

`SHA256SUMS.txt` lists each download's checksum. The options in
[section 4](#4-options) work the same, and your files are kept in the same
place ([section 5](#5-where-your-files-are-kept)). To upgrade, unpack the new
release and delete the old folder: your files aren't in it.

The rest of this guide is for building it yourself.

## 1. Install the tools

Whichever system you use, you need:

- **Rust 1.88 or newer**;
- **a C compiler**, because the bundled Lua is compiled from source;
- **Git**, to get the code.

### Linux

You also need `pkg-config` and the ALSA sound library headers, and a desktop
session (X11 or Wayland) to show the window in.

**Debian, Ubuntu, Mint, Pop!_OS, Parrot:**

```sh
sudo apt install build-essential pkg-config libasound2-dev git curl
```

If apt refuses `libasound2-dev` because its version doesn't match the
installed ALSA library, your ALSA came from a backports suite. Install the
headers from the same suite: `apt-cache policy libasound2-dev` lists the
suite names, then for example (Parrot's suite is `echo-backports`):

```sh
sudo apt install -t echo-backports libasound2-dev
```

**Fedora:**

```sh
sudo dnf install gcc pkgconf-pkg-config alsa-lib-devel git curl
```

**Arch, Manjaro, EndeavourOS:**

```sh
sudo pacman -S --needed base-devel alsa-lib git curl
```

**SteamOS (Steam Deck):** the packages are already there, but the OS image
leaves out the C library headers, so the Lua build stops at
`fatal error: limits.h: No such file or directory`. After step 2, run this
once from the top folder of the repository:

```sh
./scripts/refresh-sysroot.sh
```

It puts the headers in your home folder, where a SteamOS update can't remove
them, and needs no root.

**Then install Rust** with [rustup](https://rustup.rs), unless
`cargo --version` already says 1.88 or newer:

```sh
curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh
source "$HOME/.cargo/env"
```

If your distribution's own Rust package is 1.88 or newer, that works too.

### Windows

1. **Install Git:** download [Git for Windows](https://git-scm.com/download/win)
   and run the installer. The default options are fine.
2. **Install Rust:** download `rustup-init.exe` from
   [rustup.rs](https://rustup.rs) and run it.
   - If it says the Visual Studio C++ build tools are missing, choose the
     option to install them. Rust needs them to link programs, and Acid OS
     needs their C compiler for Lua. The download is large.
   - Then accept the default Rust installation.
3. **Open a new PowerShell window** (Start menu, type `PowerShell`), so it
   picks up the new tools, and check:

   ```powershell
   cargo --version
   git --version
   ```

   `cargo` should say 1.88 or newer.

No sound library needs installing: Acid OS uses Windows' own audio.

Every command in the rest of this guide works the same in PowerShell as in a
Linux terminal. Where a step differs, it says so.

## 2. Get the code

Choose where the code goes (your home folder is fine), then:

```sh
git clone https://github.com/NorfolkHacker/ACID-OS.git
cd ACID-OS
```

You don't need a GitHub account to clone it.

## 3. Build and run

From the top folder of the repository (the `ACID-OS` folder, not `v3/`
inside it):

```sh
cargo run --release --manifest-path v3/Cargo.toml -p acid-os
```

The first build downloads and compiles everything, which takes a few
minutes. Later runs start in seconds. Leave out `--release` for a faster
build that runs more slowly; it's handy while you're changing the code.

Acid OS opens on a **screen-size picker**: 640×480 (the default), 640×360,
800×600 or 1024×600. Pick one with the arrow keys and Enter or a click, or
wait three seconds for the default. Then the desktop appears.

- Open apps from the **Menu** at the top left.
- Games, demos, Sprite Paint and Acid Tracker open from the **File Manager**'s
  **Apps** and **Games** folders.

Always start Acid OS from the top folder of the repository. It finds its
apps by paths relative to that folder, so from anywhere else no app opens.

## 4. Options

Add options after `--` at the end of the command:

```sh
cargo run --release --manifest-path v3/Cargo.toml -p acid-os -- --screen 800x600 --app acid_blocks
```

With a downloaded release, put them straight after the program's name, run
from inside its folder (on Windows, in PowerShell):

```sh
./acid-os --screen 800x600 --app acid_blocks        # Linux
.\acid-os.exe --screen 800x600 --app acid_blocks    # Windows
```

| Option | What it does |
|---|---|
| `--screen 640x480` | Skips the picker and uses that size. The others are `640x360`, `800x600` and `1024x600`. |
| `--app <name>` | Opens an app straight away, as well as the desktop. |
| `--data <folder>` | Keeps your files in that folder instead of the usual user folder ([section 5](#5-where-your-files-are-kept)). |

These are the names you can use with `--app`:

| Kind | Names |
|---|---|
| Games | `acid_blocks`, `breakout`, `acid_blaster`, `acidstorm`, `acid_snake`, `acid_invaders`, `acid_rocks` |
| Toys | `piano`, `acid_spin`, `sprite` (Sprite Paint), `tracker` (Acid Tracker), `hello_acid` |
| Tools | `terminal`, `editor`, `file_manager`, `sysmon`, `network`, `config`, `about`, `cart` (Load Cart) |

## 5. Where your files are kept

Everything you save inside Acid OS (songs, sprites, notes, installed carts)
goes in your **user folder**, not in the repository:

| System | User folder |
|---|---|
| Linux | `~/.local/share/acid-os/` (or `$XDG_DATA_HOME/acid-os/` if you've set it) |
| Windows | `%APPDATA%\acid-os\`, usually `C:\Users\<you>\AppData\Roaming\acid-os\` |

The terminal you start Acid OS from prints the folder's path. To keep it
somewhere else, use `--data <folder>`, or set the `ACID_OS_DATA` environment
variable:

```sh
# Linux
ACID_OS_DATA=~/my-acid-files cargo run --release --manifest-path v3/Cargo.toml -p acid-os
```

```powershell
# Windows (PowerShell)
$env:ACID_OS_DATA = "D:\my-acid-files"
cargo run --release --manifest-path v3/Cargo.toml -p acid-os
```

Inside it, `Home` is what Acid OS shows as **Home**, `Tmp` is **Tmp**,
`apps` holds installed carts, and `settings.txt` keeps Config's volume,
wallpaper and font size for next time (delete it to go back to the defaults). To back up your work, copy the user folder.

## 6. Installing carts

A cart is an app you install yourself with the **Load Cart** app. It looks
for `.cart` and `.wasm` files in these folders:

| System | Folders Load Cart browses |
|---|---|
| Both | `v3/carts` in the repository |
| Linux | `~/carts`, and removable drives under `/media`, `/mnt` and `/run/media` |
| Windows | `%USERPROFILE%\carts` (usually `C:\Users\<you>\carts`), and the top of every removable drive (USB sticks, SD cards) |

Make the `carts` folder in your home folder if you want to use it. Installed
carts go in your user folder's `apps`, so upgrading never removes them.

**Cart windows have an amber border**, system windows a green one. A cart
can't change its border, so an amber window asking for a password is a cart,
not Acid OS.

## 7. Upgrading

From the top folder of the repository:

```sh
git pull
cargo run --release --manifest-path v3/Cargo.toml -p acid-os
```

Your files are left as they were. New sample files are added to your Home,
but a file you've changed or deleted is never replaced or brought back.

## 8. Quitting and restarting

- **To quit:** close the Acid OS window, or press Ctrl+C in the terminal you
  started it from.
- **To go back to the screen-size picker:** open **Config** and press
  **RESTART** twice. Every open app closes without saving.

## 9. Running the tests

The tests build an example WebAssembly cart, so they need Rust's WebAssembly
target as well. Add it once:

```sh
rustup target add wasm32-unknown-unknown
```

If your Rust came from your Linux distribution rather than rustup, install
its WebAssembly package instead: `sudo pacman -S rust-wasm` on Arch, or
`sudo apt install libstd-rust-dev-wasm32` on Debian, Ubuntu and Parrot. Its
version must match `rustc --version`, so if `rustc` came from backports,
install it from the same suite (for example `-t echo-backports`).

Then:

```sh
cargo test --manifest-path v3/Cargo.toml --workspace
```

On Windows, a few tests about symbolic links, pipes and file permissions are
skipped, because they need Linux.

## 10. Building WebAssembly carts

Carts can be written in Rust and compiled to WebAssembly. With the target from
section 9 installed, build the example cart and copy it where Load Cart finds
it:

```sh
cargo build --manifest-path v3/carts-src/Cargo.toml --release --target wasm32-unknown-unknown -p hello-wasm
cp v3/carts-src/target/wasm32-unknown-unknown/release/hello_wasm.wasm v3/carts/
```

`cp` works in PowerShell too. The [manual's WebAssembly chapter](manual-v3/10-wasm-carts.md)
explains how to write your own.

## 11. Uninstalling

Acid OS installs nothing outside the two folders it uses.

1. Delete the repository folder (`ACID-OS`).
2. Delete your user folder, if you don't want your files any more
   ([section 5](#5-where-your-files-are-kept)).
3. If you only installed Rust for Acid OS, `rustup self uninstall` removes it.
   On Windows you can remove the Visual Studio Build Tools and Git from
   **Settings > Apps**.

## 12. Troubleshooting

**The desktop doesn't appear, or apps won't open.**
Start Acid OS from the top folder of the repository, not from inside `v3/`.

**`cargo` is not found.**
Open a new terminal or PowerShell window after installing Rust. On Linux you
can also run `source "$HOME/.cargo/env"`.

**The build says a package "requires rustc 1.88 or newer".**
Your Rust is too old. Run `rustup update`, or install a newer Rust.

**Linux: the build fails mentioning `alsa`, `pkg-config` or `cc`.**
One of the packages in [section 1](#linux) is missing.

**Linux: the build fails with `limits.h: No such file or directory`.**
You're on SteamOS, which ships without the C library headers. Run
`./scripts/refresh-sysroot.sh` from the top folder of the repository, then
build again.

**Windows: the build fails with `link.exe not found`, or can't find `cl.exe`.**
The Visual Studio C++ build tools are missing. Run `rustup-init.exe` again
and let it install them, or install the
[Visual Studio Build Tools](https://visualstudio.microsoft.com/visual-cpp-build-tools/)
yourself and tick **Desktop development with C++**.

**There's no sound.**
If no audio device is available, Acid OS prints `running silently` and
carries on without sound. Check that your system's sound works, then start
Acid OS again. To test sound on its own, this plays a short arpeggio:

```sh
cargo run --manifest-path v3/Cargo.toml -p acid-hosted --example beep
```

**The tests fail with `no wasm32-unknown-unknown std`.**
Add the WebAssembly target ([section 9](#9-running-the-tests)).
