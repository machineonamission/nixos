-- Managed by home-manager (home/hyprland.nix + this file in the nixos repo).
-- ~/.config/hypr/hyprland.lua is a read-only symlink to this file: edit it in
-- the repo (`home/files/hyprland.lua`) and rebuild, or use HyprMod for live
-- tweaks (those land in hyprland-gui.lua, required at the very bottom).
-- Wiki: https://wiki.hypr.land/configuring/

---------------------
---- MY PROGRAMS ----
---------------------

-- Set programs that you use.
-- `hypr-sess` re-applies the iGPU rendering env in `saver` boot mode (the
-- compositor itself is exempted there — it must stay on the dGPU); it's a
-- no-op in every other mode, so these work at any boot.
local terminal = "hypr-sess konsole"
local fileManager = "hypr-sess dolphin"
local menu        = "hypr-sess hyprlauncher"


-------------------
---- AUTOSTART ----
-------------------

-- Autostart the session bits Plasma would normally provide.
-- Wrapped in `hypr-sess`: on saver boots Hyprland's own env is dGPU-only
-- (compositor exemption), so long-lived session daemons re-add the iGPU
-- render env through it; a no-op in every other mode.
hl.on("hyprland.start", function()
    hl.exec_cmd("hypr-sess hyprpaper")                                     -- wallpaper (~/.config/hypr/hyprpaper.conf)
    hl.exec_cmd("hypr-sess waybar")                                        -- status bar (~/.config/waybar)
    hl.exec_cmd("hypr-sess polkit-kde-agent-1")                            -- polkit auth agent (KDE)
    hl.exec_cmd("hypr-sess xdg-desktop-portal")                            -- portal (KDE backend, see flatpak.nix)
    hl.exec_cmd("hypr-sess sh -c 'wl-paste --type text --watch cliphist store'")   -- clipboard history (text)
    hl.exec_cmd("hypr-sess sh -c 'wl-paste --type image --watch cliphist store'")  -- clipboard history (images)
    hl.exec_cmd("hypr-sess hyprlauncher -d")                               -- launcher daemon (instant Super+R)
    -- KWallet: start-hyprland starts none of the Plasma session services, so
    -- without these nothing ever registers org.freedesktop.secrets on the
    -- session bus and Electron apps (Discord, VS Code…) say "No working
    -- keyring found" and Chromium-family browsers can't store passwords.
    -- kwalletd6 owns the wallet itself; ksecretd (ships in the kwallet
    -- package) is the Secret Service + secrets-portal provider. Redundant
    -- starts exit quietly if the name is already owned.
    hl.exec_cmd("hypr-sess kwalletd6")                                     -- KWallet daemon (kdewallet)
    hl.exec_cmd("hypr-sess ksecretd")                                      -- org.freedesktop.secrets + secrets portal
end)


-------------------------------
---- ENVIRONMENT VARIABLES ----
-------------------------------

-- See https://wiki.hypr.land/configuring/core/environment-variables/

-- The KDE platform theme makes every Qt app read ~/.config/kdeglobals —
-- which Plasma already keeps in sync (BreezeDark palette + Atkinson
-- Hyperlegible fonts + font sizes). Without this, Qt apps under Hyprland
-- fall back to a plain light theme and system-default 9pt fonts, which is
-- the "wrong text scaling" in this session. The plugin (plasma-integration)
-- is already in the system profile via the Plasma install.
hl.env("QT_QPA_PLATFORMTHEME", "kde")

-- Cursors: match HyprMod's picks (hyprland-gui.lua re-exports the same).
hl.env("XCURSOR_THEME", "Posy_Cursor")
hl.env("XCURSOR_SIZE", "40")
hl.env("HYPRCURSOR_SIZE", "40")


-----------------------
----- PERMISSIONS -----
-----------------------

-- See https://wiki.hypr.land/configuring/core/advanced-configuration/permissions/
-- Please note permission changes here require a Hyprland restart and are not applied on-the-fly
-- for security reasons

-- hl.config({
--   ecosystem = {
--     enforce_permissions = true,
--   },
-- })

-- hl.permission("/usr/(bin|local/bin)/grim", "screencopy", "allow")
-- hl.permission("/usr/(lib|libexec|lib64)/xdg-desktop-portal-hyprland", "screencopy", "allow")
-- hl.permission("/usr/(bin|local/bin)/hyprpm", "plugin", "allow")


-----------------------
---- LOOK AND FEEL ----
-----------------------

-- Refer to https://wiki.hypr.land/configuring/core/config-options/
hl.config({
    general = {
        gaps_in  = 5,
        gaps_out = 20,

        border_size = 2,

        col = {
            active_border   = { colors = {"rgba(33ccffee)", "rgba(00ff99ee)"}, angle = 45 },
            inactive_border = "rgba(595959aa)",
        },

        -- Set to true to enable resizing windows by clicking and dragging on borders and gaps
        resize_on_border = false,

        -- Please see https://wiki.hypr.land/configuring/extra/tearing/ before you turn this on
        allow_tearing = false,

        layout = "dwindle",
    },

    decoration = {
        rounding       = 10,
        rounding_power = 2,

        -- Change transparency of focused and unfocused windows
        active_opacity   = 1.0,
        inactive_opacity = 1.0,

        shadow = {
            enabled      = true,
            range        = 4,
            render_power = 3,
            color        = 0xee1a1a1a,
        },

        blur = {
            enabled   = true,
            size      = 3,
            passes    = 1,
            vibrancy  = 0.1696,
        },
    },

    animations = {
        enabled = true,
    },
})

-- Default curves and animations, see https://wiki.hypr.land/configuring/core/animations/
hl.curve("easeOutQuint",   { type = "bezier", points = { {0.23, 1},    {0.32, 1}    } })
hl.curve("easeInOutCubic", { type = "bezier", points = { {0.65, 0.05}, {0.36, 1}    } })
hl.curve("linear",         { type = "bezier", points = { {0, 0},       {1, 1}       } })
hl.curve("almostLinear",   { type = "bezier", points = { {0.5, 0.5},   {0.75, 1}    } })
hl.curve("quick",          { type = "bezier", points = { {0.15, 0},    {0.1, 1}     } })

-- Default springs
hl.curve("easy",           { type = "spring", mass = 1, stiffness = 238.1191, damping = 24.21279333 })

hl.animation({ leaf = "global",        enabled = true,  speed = 10,   bezier = "default" })
hl.animation({ leaf = "border",        enabled = true,  speed = 5.39, bezier = "easeOutQuint" })
hl.animation({ leaf = "windows",       enabled = true,  speed = 4.79, spring = "easy" })
hl.animation({ leaf = "windowsIn",     enabled = true,  speed = 4.1,  spring = "easy",         style = "popin 87%" })
hl.animation({ leaf = "windowsOut",    enabled = true,  speed = 1.49, bezier = "linear",       style = "popin 87%" })
hl.animation({ leaf = "fadeIn",        enabled = true,  speed = 1.73, bezier = "almostLinear" })
hl.animation({ leaf = "fadeOut",       enabled = true,  speed = 1.46, bezier = "almostLinear" })
hl.animation({ leaf = "fade",          enabled = true,  speed = 3.03, bezier = "quick" })
hl.animation({ leaf = "layers",        enabled = true,  speed = 3.81, bezier = "easeOutQuint" })
hl.animation({ leaf = "layersIn",      enabled = true,  speed = 4,    bezier = "easeOutQuint", style = "fade" })
hl.animation({ leaf = "layersOut",     enabled = true,  speed = 1.5,  bezier = "linear",       style = "fade" })
hl.animation({ leaf = "fadeLayersIn",  enabled = true,  speed = 1.79, bezier = "almostLinear" })
hl.animation({ leaf = "fadeLayersOut", enabled = true,  speed = 1.39, bezier = "almostLinear" })
hl.animation({ leaf = "workspaces",    enabled = true,  speed = 1.94, bezier = "almostLinear", style = "fade" })
hl.animation({ leaf = "workspacesIn",  enabled = true,  speed = 1.21, bezier = "almostLinear", style = "fade" })
hl.animation({ leaf = "workspacesOut", enabled = true,  speed = 1.94, bezier = "almostLinear", style = "fade" })
hl.animation({ leaf = "zoomFactor",    enabled = true,  speed = 7,    bezier = "quick" })

-- Ref https://wiki.hypr.land/configuring/core/rules/workspace-rules/
-- "Smart gaps" / "No gaps when only"
-- uncomment all if you wish to use that.
-- hl.workspace_rule({ workspace = "w[tv1]", gaps_out = 0, gaps_in = 0 })
-- hl.workspace_rule({ workspace = "f[1]",   gaps_out = 0, gaps_in = 0 })
-- hl.window_rule({
--     name  = "no-gaps-wtv1",
--     match = { float = false, workspace = "w[tv1]" },
--     border_size = 0,
--     rounding    = 0,
-- })
-- hl.window_rule({
--     name  = "no-gaps-f1",
--     match = { float = false, workspace = "f[1]" },
--     border_size = 0,
--     rounding    = 0,
-- })

-- See https://wiki.hypr.land/configuring/layouts/dwindle-layout/ for more
hl.config({
    dwindle = {
        preserve_split = true, -- You probably want this
    },
})

-- See https://wiki.hypr.land/configuring/layouts/master-layout/ for more
hl.config({
    master = {
        new_status = "master",
    },
})

-- See https://wiki.hypr.land/configuring/layouts/scrolling-layout/ for more
hl.config({
    scrolling = {
        fullscreen_on_one_column = true,
    },
})

----------------
----  MISC  ----
----------------

hl.config({
    misc = {
        force_default_wallpaper = -1,    -- Set to 0 or 1 to disable the anime mascot wallpapers
        disable_hyprland_logo   = false, -- If true disables the random hyprland logo / anime girl background. :(
    },
})


----------------
---- LAYERS ----
----------------

hl.config({
    layers = {
        allow_new_top_layers_over_existing_fullscreen = true, -- Set to false to make newly mapped top layers render below existing covering fullscreen window
    },
})


---------------
---- INPUT ----
---------------

hl.config({
    input = {
        kb_layout  = "us",
        kb_variant = "",
        kb_model   = "",
        kb_options = "",
        kb_rules   = "",

        follow_mouse = 1,

        sensitivity = 0, -- -1.0 - 1.0, 0 means no modification.

        touchpad = {
            natural_scroll = false,
        },
    },
})

hl.gesture({
    fingers = 3,
    direction = "horizontal",
    action = "workspace"
})

-- Example per-device config
-- See https://wiki.hypr.land/configuring/core/devices/ for more
hl.device({
    name        = "epic-mouse-v1",
    sensitivity = -0.5,
})


---------------------
---- KEYBINDINGS ----
---------------------

local mainMod = "SUPER" -- Sets "Windows" key as main modifier
local function desc(d) return { description = d } end

-- Launchers
hl.bind(mainMod .. " + Q", hl.dsp.exec_cmd(terminal), desc("terminal (konsole)"))
hl.bind(mainMod .. " + E", hl.dsp.exec_cmd(fileManager), desc("file manager (dolphin)"))
hl.bind(mainMod .. " + R", hl.dsp.exec_cmd(menu), desc("hyprlauncher — type to search apps"))

-- Session
hl.bind(mainMod .. " + M", hl.dsp.exec_cmd("command -v hyprshutdown >/dev/null 2>&1 && hyprshutdown || hyprctl dispatch 'hl.dsp.exit()'"), desc("log out of Hyprland (back to SDDM)"))
hl.bind(mainMod .. " + CTRL + R", hl.dsp.reload_config(), desc("reload Hyprland config (live)"))

-- Windows
hl.bind(mainMod .. " + C", hl.dsp.window.close(), desc("close window"))
hl.bind(mainMod .. " + V", hl.dsp.window.float({ action = "toggle" }), desc("toggle floating (Super+drag moves floats)"))
hl.bind(mainMod .. " + F", hl.dsp.window.fullscreen({ action = "toggle", mode = "fullscreen" }), desc("fullscreen (toggle)"))
hl.bind(mainMod .. " + P", hl.dsp.window.pseudo(), desc("pseudo-maximize (fills screen, keeps gaps)"))
hl.bind(mainMod .. " + Tab", hl.dsp.window.cycle_next({}), desc("focus next window (alt-tab)"))
hl.bind(mainMod .. " + J", hl.dsp.layout("togglesplit"), desc("flip split direction (dwindle)"))

-- Focus / move
hl.bind(mainMod .. " + left",  hl.dsp.focus({ direction = "left" }),  desc("focus left"))
hl.bind(mainMod .. " + right", hl.dsp.focus({ direction = "right" }), desc("focus right"))
hl.bind(mainMod .. " + up",    hl.dsp.focus({ direction = "up" }),    desc("focus up"))
hl.bind(mainMod .. " + down",  hl.dsp.focus({ direction = "down" }),  desc("focus down"))
hl.bind(mainMod .. " + SHIFT + left",  hl.dsp.window.move({ direction = "left" }),  desc("move window left"))
hl.bind(mainMod .. " + SHIFT + right", hl.dsp.window.move({ direction = "right" }), desc("move window right"))
hl.bind(mainMod .. " + SHIFT + up",    hl.dsp.window.move({ direction = "up" }),    desc("move window up"))
hl.bind(mainMod .. " + SHIFT + down",  hl.dsp.window.move({ direction = "down" }),  desc("move window down"))

-- Workspaces
for i = 1, 10 do
    local key = i % 10 -- 10 maps to key 0
    hl.bind(mainMod .. " + " .. key,         hl.dsp.focus({ workspace = i }),                desc("workspace " .. i))
    hl.bind(mainMod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = i }),          desc("send window -> workspace " .. i))
end
hl.bind(mainMod .. " + S",         hl.dsp.workspace.toggle_special("magic"),        desc("scratchpad workspace (toggle)"))
hl.bind(mainMod .. " + SHIFT + S", hl.dsp.window.move({ workspace = "special:magic" }), desc("send window -> scratchpad"))
hl.bind(mainMod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }), desc("next workspace (Super+scroll)"))
hl.bind(mainMod .. " + mouse_up",   hl.dsp.focus({ workspace = "e-1" }), desc("prev workspace (Super+scroll)"))

-- Mouse: hold Super + drag to move, Super + right-drag to resize, ANYWHERE (no titlebars)
hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(),   { mouse = true, description = "move window (hold+drag anywhere)" })
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true, description = "resize window (hold+drag anywhere)" })

-- Clipboard
hl.bind(mainMod .. " + SHIFT + V", hl.dsp.exec_cmd("cliphist list | wofi --dmenu --prompt Clipboard | cliphist decode | wl-copy"), desc("clipboard HISTORY picker"))

-- Overlays
hl.bind(mainMod .. " + SHIFT + slash", hl.dsp.exec_cmd("/home/melody/.local/bin/hyprkeys -r | wofi --dmenu --prompt 'keybinds (type to search)' --width 900 --height 620 --style ~/.config/hypr/keys.wofi.css"), desc("KEYBIND CHEAT SHEET popup (searchable)"))

-- Annotate: flameshot freezes screen, draw arrows/boxes/blur/text directly on it, Enter=copy
hl.bind(mainMod .. " + A", hl.dsp.exec_cmd("hypr-sess flameshot gui"), desc("screenshot + on-screen annotate (ShareX-style)"))

-- Screenshots (Spectacle via portal — multi-DPI safe)
hl.bind("Print",         hl.dsp.exec_cmd("hypr-sess spectacle -rn -c"), desc("screenshot: region -> clipboard"))
hl.bind("SHIFT + Print", hl.dsp.exec_cmd("hypr-sess spectacle -n -c"),  desc("screenshot: whole desktop -> clipboard"))

-- Laptop multimedia keys for volume and LCD brightness
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"), { locked = true, repeating = true, description = "volume up" })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),      { locked = true, repeating = true, description = "volume down" })
hl.bind("XF86AudioMute",        hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"),     { locked = true, repeating = true, description = "mute audio" })
hl.bind("XF86AudioMicMute",     hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"),   { locked = true, repeating = true, description = "mute mic" })
hl.bind("XF86MonBrightnessUp",  hl.dsp.exec_cmd("brightnessctl -e4 -n2 set 5%+"),                  { locked = true, repeating = true, description = "brightness up" })
hl.bind("XF86MonBrightnessDown",hl.dsp.exec_cmd("brightnessctl -e4 -n2 set 5%-"),                  { locked = true, repeating = true, description = "brightness down" })

-- Media keys (playerctl)
hl.bind("XF86AudioNext",  hl.dsp.exec_cmd("playerctl next"),       { locked = true, description = "media: next" })
hl.bind("XF86AudioPause", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true, description = "media: play/pause" })
hl.bind("XF86AudioPlay",  hl.dsp.exec_cmd("playerctl play-pause"), { locked = true, description = "media: play/pause" })
hl.bind("XF86AudioPrev",  hl.dsp.exec_cmd("playerctl previous"),   { locked = true, description = "media: previous" })


--------------------------------
---- WINDOWS AND WORKSPACES ----
--------------------------------

-- See https://wiki.hypr.land/configuring/core/rules/

-- Example window rules that are useful

local suppressMaximizeRule = hl.window_rule({
    -- Ignore maximize requests from all apps. You'll probably like this.
    name  = "suppress-maximize-events",
    match = { class = ".*" },

    suppress_event = "maximize",
})
-- suppressMaximizeRule:set_enabled(false)

hl.window_rule({
    -- Fix some dragging issues with XWayland
    name  = "fix-xwayland-drags",
    match = {
        class      = "^$",
        title      = "^$",
        xwayland   = true,
        float      = true,
        fullscreen = false,
        pin        = false,
    },

    no_focus = true,
})

-- Layer rules also return a handle.
-- local overlayLayerRule = hl.layer_rule({
--     name  = "no-anim-overlay",
--     match = { namespace = "^my-overlay$" },
--     no_anim = true,
-- })
-- overlayLayerRule:set_enabled(false)

-- Hyprland-run windowrule
hl.window_rule({
    name  = "move-hyprland-run",
    match = { class = "hyprland-run" },

    move  = "20 monitor_h-120",
    float = true,
})

-- HyprMod managed settings: live GUI tweaks land in ~/.config/hypr/hyprland-gui.lua
-- (a plain user-owned file — HyprMod can write it). They load LAST and win.
-- To make a tweak permanent, copy the line from hyprland-gui.lua into this file
-- (or just ask me to port it) so it survives rebuilds.
pcall(require, "hyprland-gui")
