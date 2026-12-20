# FableUI

A clean, modern Roblox UI library by **Fishy Studios**. A wide black window, side tabs with icons,
flat surfaces, quiet hairlines, a violet accent and gradient sliders.

FableUI keeps the FishyUI / Obsidian API, so an existing script switches over by changing its URLs.
SaveManager and ThemeManager work the same way.

## Load it

```lua
local repo = "https://raw.githubusercontent.com/centvindisc-byte/FableUI/main/"
-- GitHub can serve a copy up to five minutes old right after an update; wait a few minutes or rejoin.
local function fetch(path) return game:HttpGet(repo .. path .. "?t=" .. os.time()) end
local Library = loadstring(fetch("Library.lua"))()
local ThemeManager = loadstring(fetch("addons/ThemeManager.lua"))()
local SaveManager = loadstring(fetch("addons/SaveManager.lua"))()
```

Try the demo, which shows every element:

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/centvindisc-byte/FableUI/main/examples/demo.lua?t=" .. os.time()))()
```

## Quick start

```lua
local Options, Toggles = Library.Options, Library.Toggles

local Window = Library:CreateWindow({
    Title = "My Hub",
    Footer = "v1.0",
    ToggleKeybind = Enum.KeyCode.RightControl,
})

local Main = Window:AddTab("Main", "house", "Everyday controls")
local Box = Main:AddLeftGroupbox("Movement", "footprints")

Box:AddToggle("Speed", { Text = "Speed boost", Default = false, Callback = function(on) print(on) end })
    :AddKeyPicker("SpeedKey", { Default = "F", Mode = "Toggle", SyncToggleState = true })
Box:AddSlider("WalkSpeed", { Text = "Walk speed", Default = 16, Min = 0, Max = 120, Rounding = 0 })
Box:AddDropdown("Mode", { Text = "Mode", Values = { "Legit", "Rage" }, Default = 1 })
Box:AddButton({ Text = "Do it", Func = function() Library:Notify("Done", 3) end })

Toggles.Speed:OnChanged(function(on) print("speed", on) end)

-- Settings tab with themes and configs
local Settings = Window:AddTab("Settings", "settings")
ThemeManager:SetLibrary(Library)
SaveManager:SetLibrary(Library)
SaveManager:IgnoreThemeSettings()
ThemeManager:SetFolder("MyHub")
SaveManager:SetFolder("MyHub/configs")
SaveManager:BuildConfigSection(Settings)
ThemeManager:ApplyToTab(Settings)
SaveManager:LoadAutoloadConfig()
```

## Minimised pill

The window's minimise button folds it into a small pill. Click the pill to restore the window, drag
it anywhere (all the way into any corner), use its search button to open the window with the cursor
in the search box, or its hide button to slide it shut; the menu key brings it back.
`CreateWindow{ PillText = "KEYLESS | discord.gg/you" }` or `Window:SetPillText(...)` sets its text:
the part before `|` shows as a small badge.

## Join popup

Every window shows a "join our Discord" screen when it first opens: it covers the whole window with
the Fable logo, a short headline, the invite (click it to copy) and a password box. It closes with
its X and comes back every 2 minutes while locked; if the window is hidden or minimised by then, it
opens the window first. While it shows, the script is paused: every toggle that was on is switched
off (its callback runs) and key binds are ignored, and closing or unlocking switches back on exactly
what was on. The password from the Discord's password channel unlocks it for 24 hours, saved to
`FableUI/unlock.json`, so reloading or re-running the script doesn't bring it back early.

```lua
Library:CreateWindow({ Title = "My Hub", JoinGate = {
    Invite = "discord.gg/fablehub", Password = "Fable2027", Interval = 120, UnlockHours = 24,
} })
Library:CreateWindow({ Title = "My Hub", JoinGate = false })   -- no popup
-- Library.JoinGate:Show(), :Close(), :Unlock(text), :IsUnlocked(), :Lock(), :Destroy()
-- Library.Paused is true while it shows; Library:OnPauseChanged(function(paused) ... end)
```

Loops a script runs on its own (not behind a toggle) keep running unless they check `Library.Paused`
or listen with `Library:OnPauseChanged`. The password sits in the script like any client-side check,
so it keeps casual users honest rather than stopping someone who reads the source.

## Tab icons

`Window:AddTab(name, icon, description)` takes any [Lucide](https://lucide.dev/icons) icon name
(`"house"`, `"swords"`, `"eye"`, `"settings"`) or an `rbxassetid://` image. Leave the icon out and
FableUI picks one from the tab's name (Main, Combat, Visuals, Player, Misc, Settings and so on).
Groupboxes take an icon too: `Tab:AddLeftGroupbox("Aim", "crosshair")`.

## Themes

Built in: **Fable** (default), Ember, Graphite, Jade, Sakura, Midnight, Sand, Paper. The chosen theme is
remembered between runs.

```lua
Library:SetTheme("Jade")
Library:SetAccent(Color3.fromRGB(139, 92, 246))   -- accent only, keeps the rest of the theme
Library:AddTheme("Mine", {
    Background = Color3.fromRGB(8, 8, 10), Surface = Color3.fromRGB(14, 14, 17),
    Elevated = Color3.fromRGB(20, 20, 24), Border = Color3.fromRGB(30, 30, 36),
    Text = Color3.fromRGB(240, 240, 244), Accent = Color3.fromRGB(56, 189, 248),
    Danger = Color3.fromRGB(242, 85, 96),
})
```

`Library:SetAccentGradient(value)` is kept for FishyUI scripts. It takes one `Color3` or one
`ColorSequence` and sets the accent from it. Obsidian scheme tables work with `Library:ApplyScheme`.

## API

| Object | Calls |
|--------|-------|
| `Library` | `CreateWindow(info)`, `Notify(info or text, time)`, `Toggle(bool)`, `Unload()`, `OnUnload(fn)`, `SetTheme(name)`, `AddTheme(name, colours)`, `SetAccent(color)`, `ApplyScheme(t)`, `GetScheme()`, `SetFont(font)`, `SetDPIScale(percent)`, `SetNotifySide("Left"/"Right")`, `SetWatermark(text)`, `SetWatermarkVisibility(bool)`, `UpdateKeybindFrame()`; fields `Options`, `Toggles`, `ToggleKeybind`, `KeybindFrame` |
| `CreateWindow` | `Title`, `Footer`, `Size`, `Position`, `Center`, `AutoShow`, `ToggleKeybind`, `CornerRadius`, `NotifySide`, `Resizable`, `DPIScale`, `Font` |
| `Window` | `AddTab(name, icon, description)`, `SelectTab(name)`, `SetTitle`, `SetFooter`, `SetSize`, `SetCornerRadius`, `SetAlwaysOnTop`, `GetTabOrder`, `SetTabOrder`, `Minimize()`, `Restore(onRestored)`, `IsMinimized()`, `SetPillText(text)` |
| `Tab` | `AddLeftGroupbox(name, icon)`, `AddRightGroupbox`, `AddLeftTabbox(name)`, `AddRightTabbox`, `UpdateWarningBox({ Visible, Title, Text, IsNormal })`, `SelectSection(name)` |
| `Tabbox` | `AddTab(name)` returns a container like a groupbox |
| Container | `AddToggle`, `AddCheckbox`, `AddSlider`, `AddDropdown`, `AddInput`, `AddButton`, `AddLabel`, `AddDivider`, `AddDependencyBox` |
| `DependencyBox` | a container plus `SetupDependencies({ { Toggles.X, true } })` |

| Element | Notable options | Methods |
|---------|-----------------|---------|
| `AddToggle(idx, info)` | `Text`, `Default`, `Risky`, `Disabled`, `Tooltip`, `DisabledTooltip`, `Callback` | `SetValue`, `OnChanged`, `SetText`, `SetDisabled`, `SetVisible` |
| `AddCheckbox(idx, info)` | same as a toggle, drawn as a checkbox | same |
| `AddSlider(idx, info)` | `Min`, `Max`, `Default`, `Rounding`, `Prefix`, `Suffix`, `Compact` | `SetValue`, `SetMin`, `SetMax`, `SetPrefix`, `SetSuffix` |
| `AddDropdown(idx, info)` | `Values`, `Default`, `Multi`, `AllowNull`, `Searchable`, `SpecialType` (`"Player"`, `"Team"`) | `SetValue`, `SetValues`, `AddValues`, `GetActiveValues` |
| `AddInput(idx, info)` | `Default`, `Placeholder`, `Numeric`, `Finished`, `MaxLength`, `ClearTextOnFocus` | `SetValue`, `SetPlaceholder` |
| `AddButton(info)` | `Text`, `Func`, `DoubleClick`, `Risky`, `Disabled`, `Tooltip` | `AddButton` (adds one beside it), `SetText`, `SetDisabled` |
| `AddLabel(text, wrap)` | `wrap = true` for a paragraph | `SetText`, `AddKeyPicker`, `AddColorPicker` |
| `AddDivider()` | | |
| `:AddKeyPicker(idx, info)` | `Default`, `Mode` (`Toggle`, `Hold`, `Always`), `SyncToggleState`, `NoUI`, `Callback`, `ChangedCallback` | `GetState`, `SetValue({ key, mode })`, `OnClick` |
| `:AddColorPicker(idx, info)` | `Default`, `Title`, `Transparency`, `Callback` | `SetValueRGB(color)`, `SetValue({ h, s, v })` |

Toggles and labels take `:AddKeyPicker` and `:AddColorPicker`, and both chain. Every element is
registered in `Library.Options` (toggles in `Library.Toggles`) under its `idx`.

### Addons

- **ThemeManager**: `SetLibrary`, `SetFolder`, `ApplyToTab`, `ApplyToGroupbox`, `ApplyTheme`,
  `SetDefaultTheme`, `SaveCustomTheme`, `GetCustomTheme`, `Delete`, `LoadDefault`, `SaveDefault`.
- **SaveManager**: `SetLibrary`, `SetFolder`, `SetSubFolder`, `SetIgnoreIndexes`, `IgnoreThemeSettings`,
  `BuildConfigSection`, `Save`, `Load`, `Delete`, `RefreshConfigList`, `SetAutoloadConfig`,
  `LoadAutoloadConfig`.

Both need the executor's file functions; without them they do nothing, so the UI still runs in Studio.
Configs use the Obsidian format, so existing config files load.

## Building

`Library.lua` is generated. Edit the files in `src/`, then run:

```sh
bash tools/build.sh
```

The files in `src/` are joined in filename order into `Library.lua`, the file the loadstring URL serves.

## Licence

MIT
