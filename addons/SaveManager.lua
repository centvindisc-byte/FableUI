-------------------------------------------------------------------------------------------------------
-- FableUI SaveManager
--
-- Drop-in replacement for Obsidian's addon of the same name, so a script that already does
--
--     SaveManager:SetLibrary(Library)
--     SaveManager:SetFolder("MyHub")
--     SaveManager:IgnoreThemeSettings()
--     SaveManager:SetIgnoreIndexes({ "MenuKeybind" })
--     SaveManager:BuildConfigSection(Tab)
--     SaveManager:LoadAutoloadConfig()
--
-- keeps working with only the loadstring URL changed.
--
-- Configs are JSON: one entry per registered element, tagged with its type so it can be handed back to
-- the right SetValue on load. Color3 and EnumItem have no JSON form, so they travel as strings.
-------------------------------------------------------------------------------------------------------
local HttpService = game:GetService("HttpService")

local SaveManager = {
    Library = nil,
    Folder = "FableUI",
    SubFolder = "",
    Ignore = {},
    Options = {},
}

local fileSupport = typeof(writefile) == "function" and typeof(readfile) == "function" and typeof(isfile) == "function"

local function safeIsFolder(path)
    return typeof(isfolder) == "function" and isfolder(path)
end

-- Makes every level of a path such as "MyHub/game", so a nested folder works on a fresh install.
local function safeMakeFolder(path)
    if typeof(makefolder) ~= "function" then return end
    local built = ""
    for part in string.gmatch(path, "[^/\\]+") do
        built = built == "" and part or (built .. "/" .. part)
        if not safeIsFolder(built) then pcall(makefolder, built) end
    end
end

-- Some executors throw from isfile when a folder on the path is missing, instead of returning false.
local function safeIsFile(path)
    if typeof(isfile) ~= "function" then return false end
    local ok, exists = pcall(isfile, path)
    return ok and exists == true
end

local function safeListFiles(path)
    if typeof(listfiles) ~= "function" then return {} end
    local ok, list = pcall(listfiles, path)
    return ok and list or {}
end

-- Config names become file names. Characters a file name can't hold (and "/" or "\", which would
-- reach outside the config folder) are written as %XX, and "%" itself as %25, so the name shown in
-- the list is exactly the one typed and "../x" stays a plain file inside the folder.
local function encodeName(name)
    return (string.gsub(tostring(name), "[%%/\\:*?\"<>|]", function(char)
        return string.format("%%%02X", string.byte(char))
    end))
end

local function decodeName(name)
    return (string.gsub(name, "%%(%x%x)", function(hex)
        local char = string.char(tonumber(hex, 16))
        if string.find(char, "[%%/\\:*?\"<>|]") then return char end
        return nil
    end))
end

-------------------------------------------------------------------------------------------------------
-- Per-type serialisation. Each entry records its type so loading never has to guess.
-------------------------------------------------------------------------------------------------------
SaveManager.Parser = {
    Toggle = {
        Save = function(idx, object) return { type = "Toggle", idx = idx, value = object.Value == true } end,
        Load = function(idx, data, library)
            local object = library.Toggles[idx]
            if object then object:SetValue(data.value) end
        end,
    },
    Slider = {
        Save = function(idx, object) return { type = "Slider", idx = idx, value = tostring(object.Value) } end,
        Load = function(idx, data, library)
            local object = library.Options[idx]
            if object then object:SetValue(tonumber(data.value)) end
        end,
    },
    Input = {
        Save = function(idx, object) return { type = "Input", idx = idx, text = tostring(object.Value or "") } end,
        Load = function(idx, data, library)
            local object = library.Options[idx]
            if object then object:SetValue(data.text) end
        end,
    },
    Dropdown = {
        Save = function(idx, object)
            -- Multi is stored as the list of chosen values: a raw set with number keys ({ [10] = true })
            -- has no JSON form and would fail the whole config.
            local value = object.Value
            if object.Multi then value = object:GetActiveValues() end
            return { type = "Dropdown", idx = idx, value = value, multi = object.Multi == true }
        end,
        Load = function(idx, data, library)
            local object = library.Options[idx]
            if not object then return end
            local value = data.value
            -- Older configs stored the set itself; a dense number set { [1] = true, [2] = true } came out
            -- as [true, true], so a list of only `true` means the values 1..n.
            if data.multi and typeof(value) == "table" and #value > 0 then
                local onlyTrue = true
                for _, flag in ipairs(value) do
                    if flag ~= true then onlyTrue = false break end
                end
                if onlyTrue then
                    local list = {}
                    for index in ipairs(value) do list[index] = index end
                    value = list
                end
            end
            object:SetValue(value)
        end,
    },
    ColorPicker = {
        Save = function(idx, object)
            return {
                type = "ColorPicker",
                idx = idx,
                value = object.Value:ToHex(),
                transparency = object.Transparency,
            }
        end,
        Load = function(idx, data, library)
            local object = library.Options[idx]
            if not object then return end
            local ok, color = pcall(Color3.fromHex, data.value)
            if ok then object:SetValueRGB(color, data.transparency) end
        end,
    },
    KeyPicker = {
        Save = function(idx, object)
            return { type = "KeyPicker", idx = idx, key = tostring(object.Value), mode = tostring(object.Mode) }
        end,
        Load = function(idx, data, library)
            local object = library.Options[idx]
            if object then object:SetValue({ data.key, data.mode }) end
        end,
    },
}

-------------------------------------------------------------------------------------------------------
-- Setup
-------------------------------------------------------------------------------------------------------
function SaveManager:SetLibrary(library)
    self.Library = library
    return self
end

function SaveManager:SetIgnoreIndexes(list)
    for _, key in ipairs(list or {}) do
        self.Ignore[key] = true
    end
    return self
end

function SaveManager:SetFolder(folder)
    self.Folder = folder
    self:BuildFolderTree()
    return self
end

function SaveManager:SetSubFolder(folder)
    self.SubFolder = folder or ""
    self:BuildFolderTree()
    return self
end

function SaveManager:ConfigFolder()
    if self.SubFolder ~= "" then
        return string.format("%s/settings/%s", self.Folder, self.SubFolder)
    end
    return self.Folder .. "/settings"
end

function SaveManager:ConfigPath(name)
    return string.format("%s/%s.json", self:ConfigFolder(), encodeName(name))
end

-- The file to read or delete for a name: the encoded path, or the name as-is for a config saved
-- before names were encoded (only when that raw name stays inside the folder).
function SaveManager:FindConfig(name)
    local path = self:ConfigPath(name)
    if safeIsFile(path) then return path end
    name = tostring(name)
    if not string.find(name, "[/\\]") then
        local legacy = string.format("%s/%s.json", self:ConfigFolder(), name)
        if legacy ~= path and safeIsFile(legacy) then return legacy end
    end
    return nil
end

function SaveManager:BuildFolderTree()
    safeMakeFolder(self.Folder)
    safeMakeFolder(self.Folder .. "/settings")
    if self.SubFolder ~= "" then
        safeMakeFolder(self:ConfigFolder())
    end
end

function SaveManager:CheckFolderTree()
    self:BuildFolderTree()
end

-- The theme addon owns these, so a config never fights it for control of the palette.
function SaveManager:IgnoreThemeSettings()
    self:SetIgnoreIndexes({
        "ThemeManager_Theme",
        "ThemeManager_Gradient",
        "ThemeManager_Accent",
        "ThemeManager_CustomName",
        "ThemeManager_CustomList",
        "ThemePick",
        "AccentGradient",
        "FontPick",
        "LanguagePick",
        "CursorStyle",
        "DPI",
        "NotifySide",
    })
    return self
end

-------------------------------------------------------------------------------------------------------
-- Save / load / delete
-------------------------------------------------------------------------------------------------------
function SaveManager:Save(name)
    if not fileSupport then return false, "no file access" end
    if not name or name == "" then return false, "no config name" end
    local library = self.Library
    if not library then return false, "no library" end

    local data = { objects = {} }
    for idx, object in pairs(library.Toggles) do
        if not self.Ignore[idx] then
            table.insert(data.objects, self.Parser.Toggle.Save(idx, object))
        end
    end
    for idx, object in pairs(library.Options) do
        local parser = self.Parser[object.Type]
        -- A toggle mirrored into Options is already saved from Toggles.
        local duplicate = object.Type == "Toggle" and library.Toggles[idx] == object
        if parser and not duplicate and not self.Ignore[idx] then
            table.insert(data.objects, parser.Save(idx, object))
        end
    end

    self:BuildFolderTree()
    local ok, encoded = pcall(HttpService.JSONEncode, HttpService, data)
    if not ok then return false, "encode failed" end
    local written = pcall(function()
        writefile(self:ConfigPath(name), encoded)
    end)
    return written, written and nil or "write failed"
end

function SaveManager:Load(name)
    if not fileSupport then return false, "no file access" end
    if not name or name == "" then return false, "no config name" end
    local library = self.Library
    if not library then return false, "no library" end

    local path = self:FindConfig(name)
    if not path then return false, "config does not exist" end

    local ok, decoded = pcall(function() return HttpService:JSONDecode(readfile(path)) end)
    if not ok or typeof(decoded) ~= "table" or typeof(decoded.objects) ~= "table" then
        return false, "decode failed"
    end

    for _, entry in ipairs(decoded.objects) do
        local parser = self.Parser[entry.type]
        if parser and not self.Ignore[entry.idx] then
            -- One bad entry must not abandon the rest of the config.
            pcall(parser.Load, entry.idx, entry, library)
        end
    end
    return true
end

function SaveManager:Delete(name)
    if not fileSupport or typeof(delfile) ~= "function" then return false, "no file access" end
    if not name or name == "" then return false, "no config name" end
    local path = self:FindConfig(name)
    if not path then return false, "config does not exist" end
    local ok, err = pcall(delfile, path)
    -- Autoload must not keep pointing at a config that is gone.
    if ok and self:GetAutoloadConfig() == tostring(name) then self:SetAutoloadConfig("") end
    return ok, err
end

function SaveManager:RefreshConfigList()
    local list = {}
    for _, path in ipairs(safeListFiles(self:ConfigFolder())) do
        if typeof(path) == "string" and path:sub(-5) == ".json" then
            local name = path:match("([^/\\]+)%.json$")
            if name then table.insert(list, decodeName(name)) end
        end
    end
    table.sort(list)
    return list
end

-------------------------------------------------------------------------------------------------------
-- Autoload
-------------------------------------------------------------------------------------------------------
function SaveManager:SetAutoloadConfig(name)
    if not fileSupport then return false end
    self:BuildFolderTree()
    return pcall(function()
        writefile(self:ConfigFolder() .. "/autoload.txt", tostring(name))
    end)
end

-- Obsidian names for the same two actions.
function SaveManager:SaveAutoloadConfig(name)
    return self:SetAutoloadConfig(name)
end

function SaveManager:DeleteAutoLoadConfig()
    return self:SetAutoloadConfig("")
end

function SaveManager:GetAutoloadConfig()
    if not fileSupport then return nil end
    local path = self:ConfigFolder() .. "/autoload.txt"
    if not safeIsFile(path) then return nil end
    local ok, name = pcall(readfile, path)
    if ok and typeof(name) == "string" and name ~= "" then return name end
    return nil
end

function SaveManager:LoadAutoloadConfig()
    local name = self:GetAutoloadConfig()
    if not name then return false end
    local ok, err = self:Load(name)
    if self.Library then
        self.Library:Notify({
            Title = "Config",
            Description = ok and ("Auto loaded " .. name) or ("Could not auto load: " .. tostring(err)),
            Time = 4,
        })
    end
    return ok
end

-------------------------------------------------------------------------------------------------------
-- UI
-------------------------------------------------------------------------------------------------------
function SaveManager:BuildConfigSection(tab)
    local library = self.Library
    if not library or not tab then return end
    local groupbox = tab:AddRightGroupbox("Configuration")

    groupbox:AddInput("SaveManager_ConfigName", {
        Text = "Config name",
        Placeholder = "default",
    })

    local list = self:RefreshConfigList()
    groupbox:AddDropdown("SaveManager_ConfigList", {
        Text = "Saved configs",
        Values = list,
        AllowNull = true,
        Default = list[1],
    })

    local paintAutoloadLater = function() end
    self.Options.ConfigName = library.Options.SaveManager_ConfigName
    self.Options.ConfigList = library.Options.SaveManager_ConfigList

    local function notify(text)
        library:Notify({ Title = "Config", Description = text, Time = 4 })
    end

    -- Reloads the list from disk. The selection stays when its config still exists; otherwise it moves
    -- to `prefer`, or the first config left, so Load / Overwrite / Delete always act on what is shown.
    local function refresh(prefer)
        local list = self:RefreshConfigList()
        local dropdown = self.Options.ConfigList
        local keep = prefer or dropdown.Value
        dropdown:SetValues(list)
        if keep ~= nil and table.find(list, keep) then
            dropdown:SetValue(keep)
        elseif list[1] ~= nil then
            dropdown:SetValue(list[1])
        else
            dropdown:SetValue(nil)
        end
    end

    -- The name in the box: read from the box itself as well, so text typed a moment ago (still focused,
    -- or not yet committed on a slow frame) is never missed. Spaces around it are dropped.
    local function typedName()
        local field = self.Options.ConfigName
        local text = field.Value
        local box = field.Box
        if box and typeof(box.Text) == "string" and box.Text ~= "" then text = box.Text end
        text = tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", "")
        return text
    end

    local function selected(action)
        local name = self.Options.ConfigList.Value
        if name == nil or name == "" then
            notify("Pick a config in Saved configs to " .. action .. ".")
            return nil
        end
        return name
    end

    groupbox:AddButton({
        Text = "Create",
        Func = function()
            local name = typedName()
            if name == "" then
                notify("Type a name in Config name first.")
                return
            end
            local existed = self:FindConfig(name) ~= nil
            local ok, err = self:Save(name)
            refresh(ok and name or nil)
            if ok then
                notify((existed and "Saved over " or "Created ") .. name)
            else
                notify("Could not create " .. name .. ": " .. tostring(err))
            end
        end,
    }):AddButton({
        Text = "Load",
        Func = function()
            local name = selected("load")
            if not name then return end
            local ok, err = self:Load(name)
            notify(ok and ("Loaded " .. name) or ("Could not load " .. name .. ": " .. tostring(err)))
        end,
    })

    groupbox:AddButton({
        Text = "Overwrite",
        Func = function()
            local name = selected("overwrite")
            if not name then return end
            local ok, err = self:Save(name)
            notify(ok and ("Overwrote " .. name) or ("Could not overwrite " .. name .. ": " .. tostring(err)))
        end,
    }):AddButton({
        Text = "Refresh",
        Func = function() refresh() end,
    })

    groupbox:AddButton({
        Text = "Delete",
        Risky = true,
        DoubleClick = true,
        Func = function()
            local name = selected("delete")
            if not name then return end
            local ok, err = self:Delete(name)
            refresh()
            paintAutoloadLater()
            notify(ok and ("Deleted " .. name) or ("Could not delete " .. name .. ": " .. tostring(err)))
        end,
    })

    groupbox:AddDivider()

    local autoloadLabel = groupbox:AddLabel("Autoload: " .. (self:GetAutoloadConfig() or "none"))
    local function paintAutoload()
        autoloadLabel:SetText("Autoload: " .. (self:GetAutoloadConfig() or "none"))
    end
    paintAutoloadLater = paintAutoload

    groupbox:AddButton({
        Text = "Set as autoload",
        Func = function()
            local name = selected("set as autoload")
            if not name then return end
            local ok = self:SetAutoloadConfig(name)
            paintAutoload()
            notify(ok and (name .. " will load on start.") or ("Could not set " .. name .. " as autoload."))
        end,
    }):AddButton({
        Text = "Clear autoload",
        Func = function()
            self:SetAutoloadConfig("")
            paintAutoload()
            notify("Autoload cleared.")
        end,
    })

    self:SetIgnoreIndexes({ "SaveManager_ConfigName", "SaveManager_ConfigList" })
end

return SaveManager
