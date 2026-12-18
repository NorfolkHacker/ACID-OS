-- The built-in apps size themselves from acid_screen_size(), not 640x360.
eq(DesktopApp.SCREEN_W, 1024, "the desktop spans the screen")
eq(DesktopApp.MAX_TASKBAR_SLOTS, 14, "(1024 - 60 - 90) // 60 window buttons fit")
eq(Cartfile.MAX_W, 1024, "a cart window may be as wide as the screen")
eq(Cartfile.MAX_H, 576, "and as tall as the screen less the desktop strip")
