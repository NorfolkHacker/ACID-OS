# 1. Getting started

[← Contents](README.md) · [Next: Apps and manifests →](02-apps-and-manifests.md)

You write and test apps on the **hosted build**: the real OS, running in a
window on your Linux or Windows desktop.

## 1.1 Build and run

Install the tools as in [Installing Acid OS](../installing.md#1-install-the-tools),
then, from the top folder of the repository:

```sh
cargo run --manifest-path v3/Cargo.toml -p acid-os
```

Without `--release` it builds faster and runs slower, which suits
development. Always start it from the top folder: it finds apps by paths
relative to it.

The size picker comes first (`-- --screen 800x600` skips it), then the
desktop, with **Menu** at the top left. The File Manager shows the OS's file
system: **Apps** (user apps and built-in utilities), **Games**, **Source**
(the OS's own code, locked unless Developer Mode is on in Config), **Home**
(your files), **Help** and **Tmp**.

Your files, and carts you install, live in a user folder outside the
repository ([where it is](../installing.md#5-where-your-files-are-kept)).
Starter files from `v3/fsroot/Home` are copied into it the first time, and
new ones after an upgrade; a file you've changed is never replaced.

### Opening one app directly: `--app`

There are three command-line flags: `--screen`, `--data`
([both here](../installing.md#4-options)) and `--app`. `--app <name>` boots the desktop as usual and
then opens `v3/apps/<name>.lua` as well, raised and focused. Its size and
settings come from `v3/apps/<name>.app.toml`.

```sh
cargo run --manifest-path v3/Cargo.toml -p acid-os -- --app acid_blocks
```

A few things to know:

- Use the file's base name, not the name in the Menu: `file_manager`, not
  "File Manager".
- It works for apps whose manifest says `menu = false` too. That makes it the
  quickest way to run a game you're working on.
- If it can't open the app, it prints
  `Acid OS v3: --app <name>: no such app` to the terminal and boots normally.
  That happens when the name is unknown, when the manifest has no `w` or `h`,
  or when the window can't be opened (a size that isn't 1 to the screen's size in each direction, or
  all eight window slots already in use).
- `--app` takes exactly one name.

### Driving the window

| Input | Effect |
|---|---|
| Left mouse button | Touch: press, drag, release. Other buttons do nothing |
| Dragging a title bar | Moves a window |
| The green dot at a title bar's right | Closes that window |
| Keyboard | Delivered to the focused window as key events: a press, then a release (no auto-repeat) |
| Closing the host window | Ends the process |

Keys arrive already worked out for you. Shift gives you the character that
would be typed (`A`, `!`). The arrows, Enter, Backspace, Escape, Tab, Delete
and F1–F12 arrive as `AcidKeys` constants
([chapter 3](03-app-lifecycle.md#31-the-callbacks)). Ctrl, Alt, Home, End and
the other keys are ignored.

Windows with a small grip in their bottom-right corner can be resized by dragging it; an outline shows the new size until you let go.

### Running the tests

```sh
cargo test --manifest-path v3/Cargo.toml --workspace
```

The tests build the example WASM cart from source, so you also need the
`wasm32-unknown-unknown` target installed (`rustup target add
wasm32-unknown-unknown`, or `sudo pacman -S rust-wasm` if your Rust came from
Arch's `rust` package). Without it, that one test fails and tells you why.

This manual is tested too. `cargo test --manifest-path v3/Cargo.toml -p acid-os
--test manual` runs every complete example in these chapters and checks that
every shorter fragment parses.

## 1.2 Your first app

An app is **two files** in `v3/apps/` with the same base name: a Lua script and
a manifest. Acid OS is built for small machines (a 640×480 screen, at most 8
windows), so **an app should be small and polite**: [chapter 8](08-cookbook.md)
has the conventions.

`v3/apps/` is the OS's own folder in the repository. Acid OS also shows
the files in your user folder's `apps/` there
([where it is](../installing.md#5-where-your-files-are-kept)), so to keep an app safe from
upgrades, put its two files in the user folder's `apps/` instead. It
appears in the Menu just the same. The examples below use `v3/apps/`.

### The script

`v3/apps/counter.lua`:

```lua app
-- w: 180
-- h: 120
local CounterApp = AcidApp:extend("CounterApp")

local WINDOW_W = 180
local WINDOW_H = 120

local BG = 0x050607
local TEXT = 0xD4E6DB
local ACCENT = 0x00FF66

function CounterApp:on_create()
  self.count = 0
  self.touch_down = false
end

function CounterApp:on_touch(x, y, pressed)
  if not pressed then
    self.touch_down = false
    return
  end
  if self.touch_down then return end
  self.touch_down = true
  self.count = self.count + 1
  self:redraw()
end

function CounterApp:redraw()
  acid_clear_user_area()
  acid_draw_window_frame(self:window_title())
  acid_fill_rect(20, 40, WINDOW_W - 40, 30, ACCENT)
  acid_draw_text("TAPS: " .. self.count, 34, 52, BG, ACCENT)
  acid_draw_text("tap anywhere", 40, 88, TEXT, BG)
  acid_draw_window_border()
end

CounterApp:new():start()
```

Two notes on this script:

- `WINDOW_H` matches the manifest below, even though this app only uses the
  width for its layout. [§2.2](02-apps-and-manifests.md#keeping-the-constants-in-sync)
  explains why you keep both.
- The `-- w:` and `-- h:` comments at the top aren't part of the app. They tell
  this manual's test what size window to open. Leave them out of your own copy.

### The manifest

`v3/apps/counter.app.toml`:

```toml
name = Counter
w = 180
h = 120
desc = Counts taps
```

### Run it

```sh
cargo run --manifest-path v3/Cargo.toml -p acid-os -- --app counter
```

Or restart the OS and pick **Menu → Counter**.

The Menu looks in `v3/apps/` for `*.app.toml` files each time Acid OS starts.
So a new app needs a restart (or `--app`), but never a rebuild. Your app isn't
part of the Rust program, so Cargo has nothing to recompile.

## 1.3 What just happened

1. When Acid OS started, `desktop.lua` looked in `v3/apps/` for `*.app.toml`
   manifests and registered each one it could read as launchable.
2. When you picked **Counter**, the kernel started a **new OS thread** with its
   **own Lua VM** and its own 180×120 canvas to draw on.
3. That VM loaded the framework libraries (`acid_keys.lua`, `acid_palette.lua`,
   `acid_text.lua`, `acid_waveform.lua`, `acid_app.lua`, `acid_game.lua`), then any modules your
   manifest asked for, then `counter.lua`.
4. The last line, `CounterApp:new():start()`, started `AcidApp`'s event loop.
   It waits for events on your window and calls your callbacks.
5. Your drawing went to your own private canvas. The compositor (the part that
   builds the screen) then copies every window's canvas to the screen, back to
   front.

Because each app has its own VM on its own thread, a Lua error in your app
stops your app and nothing else. Its window disappears and the rest of the
system carries on.

The error message goes to the terminal you started Acid OS from, like this:
`Acid OS v3: v3/apps/counter.lua: <message>`. **Keep that terminal visible
while you work**: it's the only place errors show up.

Two limits are also watched for you. Going over either one ends the app, with
a line in the same terminal:

- more than 64 MB of Lua memory (`out of memory`)
- a callback that runs for more than 2 seconds without returning to the event
  loop (`stopped responding`)

Apps installed as carts get tighter limits: 16 MB and 1 second. See
[§2.6](02-apps-and-manifests.md#26-built-in-and-cart-level-apps).

## 1.4 The development loop

Your script is loaded **from disk** every time the app starts. So:

- **Changed an existing app's Lua?** Close its window and launch it again
  (from the Menu, or with `--app`). No restart, no rebuild.
- **Added a new app, or changed a `.app.toml`?** Restart the OS. The Menu's
  list of apps is only built once, when `desktop.lua` reads the manifests at
  startup. (`--app` reads the manifest fresh, so it sees changes straight
  away.)
- **Changed Rust?** `cargo run` rebuilds what changed and starts it again.

You can also work from inside Acid OS itself. The **Editor** app (Menu →
Editor) opens app source from the running system, and the **File Manager**
launches an app when you click its name in the **Apps** or **Games** folder. To edit an app inside the OS,
turn on DEV MODE in Config first.

File Manager, Editor, Terminal and Load Cart show a scroll bar at their
right edge when there's more than fits. Drag its thumb, or click above or
below the thumb to move a screenful. In Terminal it scrolls back through
older output, and typing brings you back to the bottom.

To make art and music for your apps, use **Sprite Paint**
([§4.6](04-graphics.md#sprite-files)) and **Acid Tracker**
([chapter 11](11-music.md)). Both open from the File Manager's **Apps** folder.

---

[← Contents](README.md) · [Next: Apps and manifests →](02-apps-and-manifests.md)
