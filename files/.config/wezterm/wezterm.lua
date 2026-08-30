local wezterm = require("wezterm")

local config = wezterm.config_builder()

local is_windows = os.getenv("OS") and os.getenv("OS"):lower():find("windows")
local is_macos = wezterm.target_triple:lower():find("darwin") ~= nil

config.color_scheme = "rose-pine-moon"
config.max_fps = 120

-- Font: prefer Hack Nerd Font (installs powerline/nerd glyphs for tmux status +
-- starship). On Windows the Nerd Font is installed host-side via winget DSC
-- (see dsc/configuration.dsc.yaml); Consolas is the built-in fallback.
config.font = wezterm.font_with_fallback({
  { family = "Hack Nerd Font", weight = "DemiBold" },
  { family = "Menlo" },
  { family = "Consolas" },
})
-- Suppress the "font variant not installed" nag when only a fallback weight
-- resolves. The frameless setup has no visible bold anyway.
config.warn_about_missing_glyphs = false

-- Frameless single-window mode (Kun-style):
-- No title bar, no tab bar, no status line. tmux (inside WSL) is the
-- load-bearing session manager on top of this, so WezTerm has zero chrome.
config.window_decorations = "RESIZE"
config.enable_tab_bar = false
config.hide_tab_bar_if_only_one_tab = true
config.use_fancy_tab_bar = false
config.status_update_interval = 1000
config.window_padding = {
  left = 4,
  right = 4,
  top = 2,
  bottom = 0,
}
config.window_frame = {
  font = wezterm.font_with_fallback({
    { family = "Hack Nerd Font", weight = "Bold" },
    { family = "Menlo", weight = "Bold" },
    { family = "Consolas", weight = "Bold" },
  }),
}
config.inactive_pane_hsb = {
  saturation = 0.0,
  brightness = 0.5,
}

-- Blank the right status area explicitly (belt + suspenders on top of
-- enable_tab_bar = false), because a plugin or future change could re-enable
-- the bar and we don't want a status line to appear.
wezterm.on("update-right-status", function(window)
  window:set_right_status("")
end)

-- Dim unfocused windows so the focused one is obvious at a glance. Adapted
-- from Kun Chen's kunchenguid/dotfiles (commit 7857db1). Only matters when
-- >1 WezTerm window is open; single-window + tmux/herdr users see no effect.
--
-- The identity-comparison of get_config_overrides() is load-bearing: that
-- API hands back a COPY, so `==` on the returned table is never equal to
-- what we last stored -- comparing fields prevents an infinite reload loop.
local UNFOCUSED_FOREGROUND_TEXT_HSB = { hue = 1.0, saturation = 0.25, brightness = 0.45 }
local UNFOCUSED_WINDOW_BACKGROUND_OPACITY = 0.62

local function same_text_hsb(actual, expected)
  if actual == nil or expected == nil then
    return actual == expected
  end
  return actual.hue == expected.hue
    and actual.saturation == expected.saturation
    and actual.brightness == expected.brightness
end

wezterm.on("window-focus-changed", function(window)
  local overrides = window:get_config_overrides() or {}
  local text_hsb, opacity
  if not window:is_focused() then
    text_hsb = UNFOCUSED_FOREGROUND_TEXT_HSB
    opacity = UNFOCUSED_WINDOW_BACKGROUND_OPACITY
  end

  -- Skip the write if nothing we own has actually changed; a redundant
  -- set_config_overrides() call triggers another config reload.
  if same_text_hsb(overrides.foreground_text_hsb, text_hsb)
    and overrides.window_background_opacity == opacity then
    return
  end

  overrides.foreground_text_hsb = text_hsb
  overrides.window_background_opacity = opacity
  window:set_config_overrides(overrides)
end)

-- Clipboard: give Windows the macOS copy/paste ergonomics.
--
-- WezTerm's default bindings are platform-specific. On macOS CMD+C / CMD+V
-- just work, but on Windows the ONLY paste binding is CTRL+SHIFT+V. Pressing
-- CTRL+V there is not "paste" at all — it sends 0x16 to the application, which
-- readline interprets as quoted-insert, so the paste silently does nothing.
-- That breaks every browser-based auth flow (`claude` login, `gh auth login`)
-- where you must paste a code back into the terminal.
--
-- CTRL+V therefore pastes outright. CTRL+C stays context-sensitive: it copies
-- only when a selection exists and otherwise sends a real CTRL+C, so it still
-- interrupts a running process. CTRL+SHIFT+C/V keep working (WezTerm merges
-- these entries with its defaults rather than replacing them).
config.keys = {
  { key = "v", mods = "CTRL", action = wezterm.action.PasteFrom("Clipboard") },
  {
    key = "c",
    mods = "CTRL",
    action = wezterm.action_callback(function(window, pane)
      local selection = window:get_selection_text_for_pane(pane)
      if selection and selection ~= "" then
        window:perform_action(wezterm.action.CopyTo("Clipboard"), pane)
        window:perform_action(wezterm.action.ClearSelection, pane)
      else
        window:perform_action(wezterm.action.SendKey({ key = "c", mods = "CTRL" }), pane)
      end
    end),
  },
}

if is_windows then
  -- WezTerm runs on the Windows host but the workspace lives in WSL2 Ubuntu.
  -- Drop every new window straight into the Ubuntu login shell, which
  -- auto-attaches tmux `main` (see files/zshrc.local.example). This is the
  -- Windows parallel to launching a native shell on macOS.
  config.wsl_domains = {
    {
      name = "WSL:Ubuntu",
      distribution = "Ubuntu",
      -- Start in the Linux $HOME rather than the Windows cwd so tmux + zsh
      -- behave exactly as they do on a native Unix machine.
      default_cwd = "~",
    },
  }
  config.default_domain = "WSL:Ubuntu"

  config.win32_system_backdrop = "Acrylic"
  config.window_background_opacity = 0.7
  config.font_size = 11.0
  config.window_frame.font_size = 10.0

  -- Keybind: Ctrl+Shift+H opens a new WezTerm window running herdr directly,
  -- in the WSL:Ubuntu domain (herdr lives on WSL's PATH, not the host's --
  -- the mac parallel uses an absolute Homebrew path instead, since mac has
  -- no host/WSL split). herdr must be the spawned program itself, not
  -- wrapped in a shell -- it's a TUI multiplexer client that needs to own
  -- the pty WezTerm allocates.
  --
  -- `wezterm show-keys` displays this as bare "CTRL H", not "CTRL|SHIFT H"
  -- -- WezTerm treats an uppercase key letter as already implying Shift, so
  -- the physical chord still requires Shift held. Verified against WezTerm's
  -- own defaults, e.g. `SUPER 1` vs `SHIFT|CTRL 1` both mapping to the same
  -- ActivateTab(0).
  table.insert(config.keys, {
    key = "H",
    mods = "CTRL|SHIFT",
    action = wezterm.action.SpawnCommandInNewWindow({
      args = { "herdr" },
      domain = { DomainName = "WSL:Ubuntu" },
    }),
  })
end

if is_macos then
  config.window_background_opacity = 0.8
  config.macos_window_background_blur = 50
  config.font_size = 15.0
  config.window_frame.font_size = 13.0
  config.native_macos_fullscreen_mode = true
end

return config
