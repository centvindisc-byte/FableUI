# FableUI

A modern black UI library for Roblox by Fishy Studios. Side tabs with icons, a wide horizontal window, and purple gradient sliders with a striped texture.

FableUI keeps the same API as FishyUI and Obsidian, so existing scripts, SaveManager and ThemeManager work unchanged.

## Load it

```lua
local repo = "https://raw.githubusercontent.com/centvindisc-byte/FableUI/main/"
local Library = loadstring(game:HttpGet(repo .. "Library.lua"))()
local SaveManager = loadstring(game:HttpGet(repo .. "addons/SaveManager.lua"))()
local ThemeManager = loadstring(game:HttpGet(repo .. "addons/ThemeManager.lua"))()
```

Try the demo:

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/centvindisc-byte/FableUI/main/examples/demo.lua"))()
```

## Quick start

```lua
local Window = Library:CreateWindow({ Title = "Fable", Footer = "v1.0.0" })
local Main = Window:AddTab("Main", "house")
local Box = Main:AddLeftGroupbox("Movement")

Box:AddToggle("Speed", { Text = "Speed boost", Default = false })
Box:AddSlider("WalkSpeed", { Text = "Walk speed", Default = 16, Min = 0, Max = 120, Rounding = 0 })
Box:AddDropdown("Mode", { Text = "Mode", Values = { "Legit", "Rage" }, Default = 1 })
Box:AddButton({ Text = "Do it", Func = function() Library:Notify("Done") end })
```

## Tab icons

`Window:AddTab(name, icon, description)` takes any [Lucide](https://lucide.dev/icons) icon name or an `rbxassetid://` image. Leave the icon out and FableUI picks one from the tab's name (Main, Combat, Visuals, Player, Settings and so on).

## Themes

Built in: Fable (default), Ember, Graphite, Jade, Sakura, Midnight, Sand, Paper.

```lua
Library:SetTheme("Jade")
Library:SetAccent(Color3.fromRGB(139, 92, 246))
Library:SetAccentGradient(Color3.fromRGB(109, 40, 217), Color3.fromRGB(192, 132, 252)) -- slider fill
```

## Building

`src/*.lua` is joined in filename order into `Library.lua`:

```sh
bash tools/build.sh
```

## Licence

MIT
