-------------------------------------------------------------------------------------------------------
-- FableUI SaveManager
--
-- Drop-in replacement for Obsidian's addon of the same name, so a script that already does
--
--     SaveManager:SetLibrary(Library)
--     SaveManager:SetFolder("MyHub")
--     SaveManager:SetSubFolder("Game")          -- optional
--     SaveManager:IgnoreThemeSettings()
--     SaveManager:SetIgnoreIndexes({ "MenuKeybind" })
--     SaveManager:BuildConfigSection(Tab)
--     SaveManager:LoadAutoloadConfig()
--
-- keeps working with only the loadstring URL changed.
--
-- Configs are JSON: one entry per registered element, tagged with its type so it can be handed back to
-- the right SetValue on load. Color3 and EnumItem have no JSON form, so they travel as strings.
--
-- Executors differ a lot in their file functions, so every call goes through the small layer below:
-- each function is looked up when it is used (some executors add them late), every call is wrapped in
-- pcall, a missing isfile falls back to readfile, and listfiles results are accepted with "/" or "\"
-- separators, relative or absolute, with or without the folder in front.
-------------------------------------------------------------------------------------------------------
local HttpService = game:GetService("HttpService")

local SaveManager = {
    Library = nil,
    Folder = "FableUI",
    SubFolder = "",
    Ignore = {},
    Options = {},
    -- Names saved or seen this session, for executors without listfiles.
    Known = {},
    -- Name -> path exactly as listfiles returned it, tried when the usual path is not found.
    ListedPaths = {},
}

local NO_FILES = "Your executor can't save files"
local MAX_NAME = 80

-------------------------------------------------------------------------------------------------------
-- File layer
-------------------------------------------------------------------------------------------------------
local FS = {}

-- Globals are read through rawget-free lookups inside pcall, so a strict environment that errors on
-- unknown globals still counts as "missing".
local function fileFn(name)
    local ok, fn = pcall(function()
        if name == "writefile" then return writefile end
        if name == "readfile" then return readfile end
        if name == "isfile" then return isfile end
        if name == "isfolder" then return isfolder end
        if name == "makefolder" then return makefolder end
        if name == "listfiles" then return listfiles end
        if name == "delfile" then return delfile end
        return nil
    end)
    if ok and typeof(fn) == "function" then return fn end
    return nil
end

function FS.Supported()
    return fileFn("writefile") ~= nil and fileFn("readfile") ~= nil
end

function FS.Read(path)
    local read = fileFn("readfile")
    if not read then return nil, "no file access" end
    local ok, content = pcall(read, path)
    if ok and typeof(content) == "string" then return content end
    return nil, "read failed"
end

function FS.Write(path, content)
    local write = fileFn("writefile")
    if not write then return false, "no file access" end
    local ok = pcall(write, path, content)
    return ok, ok and nil or "write failed"
end

function FS.IsFile(path)
    local check = fileFn("isfile")
    if check then
        local ok, result = pcall(check, path)
        if ok then return result == true end
    end
    -- No (working) isfile: a file exists when it can be read.
    return FS.Read(path) ~= nil
end

function FS.IsFolder(path)
    local check = fileFn("isfolder")
    if not check then return nil end
    local ok, result = pcall(check, path)
    if ok then return result == true end
    return nil
end

-- Makes every level of a path such as "MyHub/game", so a nested folder works on a fresh install.
function FS.MakeFolder(path)
    local make = fileFn("makefolder")
    if not make then return end
    local built = ""
    for part in string.gmatch(path, "[^/\\]+") do
        built = built == "" and part or (built .. "/" .. part)
        if FS.IsFolder(built) ~= true then pcall(make, built) end
    end
end

function FS.List(path)
    local list = fileFn("listfiles")
    if not list then return nil end
    local ok, result = pcall(list, path)
    if ok and typeof(result) == "table" then return result end
    -- Usually the folder doesn't exist yet; the caller falls back to what it knows.
    return nil
end

function FS.Delete(path)
    local del = fileFn("delfile")
    if not del then return false, "can't delete" end
    local ok = pcall(del, path)
    if ok and FS.IsFile(path) then return false, "delete failed" end
    return ok, ok and nil or "delete failed"
end

SaveManager.FS = FS

local function trim(text)
    return (string.gsub(string.gsub(tostring(text or ""), "^%s+", ""), "%s+$", ""))
end

-- "a\b//c/" -> "a/b/c"
local function cleanFolder(path)
    path = string.gsub(tostring(path or ""), "\\", "/")
    path = string.gsub(path, "/+", "/")
    path = string.gsub(path, "^/", "")
    path = string.gsub(path, "/$", "")
    return path
end

-- Config names become file names. Characters a file name can't hold (and "/" or "\", which would
-- reach outside the config folder) are written as %XX, and "%" itself as %25, so the name shown in
-- the list is exactly the one typed and "../x" stays a plain file inside the folder. Trailing dots and
-- spaces are encoded too, since Windows drops them from file names.
local SPECIAL = "[%%/\\:*?\"<>|]"
local function hexOf(char) return string.format("%%%02X", string.byte(char)) end

local function encodeName(name)
    local encoded = string.gsub(tostring(name), SPECIAL, hexOf)
    local stem, tail = string.match(encoded, "^(.-)([%. ]*)$")
    return stem .. string.gsub(tail, ".", hexOf)
end

local function decodeName(name)
    return (string.gsub(name, "%%(%x%x)", function(hex)
        local char = string.char(tonumber(hex, 16))
        if string.find(char, SPECIAL) or char == "." or char == " " then return char end
        return nil
    end))
end

SaveManager.EncodeName, SaveManager.DecodeName = encodeName, decodeName

-------------------------------------------------------------------------------------------------------
-- Per-type serialisation. Each entry records its type so loading never has to guess.
-------------------------------------------------------------------------------------------------------
local function jsonSafe(value)
    local kind = typeof(value)
    if kind == "string" or kind == "boolean" then return value end
    if kind == "number" then
        if value ~= value or value == math.huge or value == -math.huge then return nil end
        return value
    end
    if kind == "EnumItem" then return value.Name end
    if value == nil then return nil end
    return tostring(value)
end

local function asBool(value)
    return value == true or value == "true" or value == 1
end

SaveManager.Parser = {
    Toggle = {
        Save = function(idx, object) return { type = "Toggle", idx = idx, value = object.Value == true } end,
        Load = function(idx, data, library)
            local object = library.Toggles[idx]
            if object then object:SetValue(asBool(data.value)) end
        end,
    },
    Slider = {
        Save = function(idx, object) return { type = "Slider", idx = idx, value = tostring(object.Value) } end,
        Load = function(idx, data, library)
            local object = library.Options[idx]
            local number = tonumber(data.value)
            if object and number and number == number then object:SetValue(number) end
        end,
    },
    Input = {
        Save = function(idx, object) return { type = "Input", idx = idx, text = tostring(object.Value or "") } end,
        Load = function(idx, data, library)
            local object = library.Options[idx]
            local text = data.text
            if text == nil then text = data.value end
            if object and text ~= nil then object:SetValue(tostring(text)) end
        end,
    },
    Dropdown = {
        Save = function(idx, object)
            -- Multi is stored as the list of chosen values: a raw set with number keys ({ [10] = true })
            -- has no JSON form and would fail the whole config.
            local value
            if object.Multi then
                value = {}
                for _, item in ipairs(object:GetActiveValues()) do
                    local safe = jsonSafe(item)
                    if safe ~= nil then table.insert(value, safe) end
                end
            else
                value = jsonSafe(object.Value)
            end
            return { type = "Dropdown", idx = idx, value = value, multi = object.Multi == true }
        end,
        Load = function(idx, data, library)
            local object = library.Options[idx]
            if not object then return end
            local value = data.value
            if object.Multi then
                if typeof(value) ~= "table" then
                    value = value ~= nil and { value } or {}
                elseif #value > 0 then
                    -- Older configs stored the set itself; a dense number set { [1] = true, [2] = true }
                    -- came out as [true, true], so a list of only `true` means the values 1..n.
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
            elseif typeof(value) == "table" then
                -- A config saved while this dropdown was multi: take its first choice.
                value = value[1]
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
            local value = data.value
            if typeof(value) == "table" then
                -- HSV list { h, s, v } from hand-written or very old configs.
                object:SetValue(value, data.transparency)
                return
            end
            local ok, color = pcall(Color3.fromHex, tostring(value or ""))
            if ok and typeof(color) == "Color3" then object:SetValueRGB(color, data.transparency) end
        end,
    },
    KeyPicker = {
        Save = function(idx, object)
            return { type = "KeyPicker", idx = idx, key = tostring(object.Value or "None"), mode = tostring(object.Mode) }
        end,
        Load = function(idx, data, library)
            local object = library.Options[idx]
            if not object then return end
            local key = data.key
            if key == nil then key = data.value end
            -- "Enum.KeyCode.K" from configs that stored the EnumItem's string form.
            key = string.gsub(tostring(key or "None"), "^Enum%.%w+%.", "")
            if key == "nil" or key == "" then key = "None" end
            object:SetValue({ key, data.mode })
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
    self.Folder = cleanFolder(folder)
    if self.Folder == "" then self.Folder = "FableUI" end
    self.ListedPaths = {}
    self:BuildFolderTree()
    return self
end

function SaveManager:SetSubFolder(folder)
    self.SubFolder = cleanFolder(folder)
    self.ListedPaths = {}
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

function SaveManager:AutoloadPath()
    return self:ConfigFolder() .. "/autoload.txt"
end

-- Every folder the addon uses, outermost first (Obsidian's GetPaths).
function SaveManager:GetPaths()
    local paths = {}
    local function add(path)
        local built = ""
        for part in string.gmatch(path, "[^/]+") do
            built = built == "" and part or (built .. "/" .. part)
            if not table.find(paths, built) then table.insert(paths, built) end
        end
    end
    add(self.Folder)
    add(self.Folder .. "/themes")
    add(self.Folder .. "/settings")
    if self.SubFolder ~= "" then add(self:ConfigFolder()) end
    return paths
end

function SaveManager:BuildFolderTree()
    if not FS.Supported() then return end
    for _, path in ipairs(self:GetPaths()) do
        FS.MakeFolder(path)
    end
end

function SaveManager:CheckFolderTree()
    self:BuildFolderTree()
end

-- Obsidian: whether the sub folder exists, making it when asked.
function SaveManager:CheckSubFolder(createFolder)
    if self.SubFolder == "" then return false end
    if createFolder then self:BuildFolderTree() end
    local exists = FS.IsFolder(self:ConfigFolder())
    if exists == nil then return createFolder == true and FS.Supported() end
    return exists
end

-- The file to read or delete for a name: the encoded path, the name as-is for a config saved before
-- names were encoded (only when that raw name stays inside the folder), or the path listfiles gave.
function SaveManager:FindConfig(name)
    name = tostring(name)
    local candidates = { self:ConfigPath(name) }
    if not string.find(name, "[/\\]") then
        table.insert(candidates, string.format("%s/%s.json", self:ConfigFolder(), name))
    end
    local listed = self.ListedPaths[name]
    if listed then
        table.insert(candidates, listed)
        local base = string.match(listed, "([^/\\]+)$")
        if base then table.insert(candidates, self:ConfigFolder() .. "/" .. base) end
    end
    local seen = {}
    for _, path in ipairs(candidates) do
        if not seen[path] then
            seen[path] = true
            if FS.IsFile(path) then return path end
        end
    end
    return nil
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
        -- Obsidian's theme addon ids.
        "BackgroundColor",
        "MainColor",
        "AccentColor",
        "OutlineColor",
        "FontColor",
        "FontFace",
        "ThemeManager_ThemeList",
        "ThemeManager_CustomThemeList",
        "ThemeManager_CustomThemeName",
    })
    return self
end

-------------------------------------------------------------------------------------------------------
-- Save / load / delete
-------------------------------------------------------------------------------------------------------
function SaveManager:Save(name)
    if not FS.Supported() then return false, "no file access" end
    name = name ~= nil and tostring(name) or ""
    if trim(name) == "" then return false, "no config name" end
    local library = self.Library
    if not library then return false, "no library" end

    -- One element that can't be read must not lose the rest of the config.
    local objects = {}
    local function add(parser, idx, object)
        local ok, entry = pcall(parser.Save, idx, object)
        if ok and typeof(entry) == "table" then table.insert(objects, entry) end
    end
    for idx, object in pairs(library.Toggles or {}) do
        if typeof(object) == "table" and not self.Ignore[idx] then
            add(self.Parser.Toggle, idx, object)
        end
    end
    for idx, object in pairs(library.Options or {}) do
        if typeof(object) == "table" then
            local parser = self.Parser[object.Type]
            -- A toggle mirrored into Options is already saved from Toggles.
            local duplicate = object.Type == "Toggle" and library.Toggles and library.Toggles[idx] == object
            if parser and not duplicate and not self.Ignore[idx] then
                add(parser, idx, object)
            end
        end
    end
    -- Stable order, so the same settings always give the same file.
    table.sort(objects, function(a, b)
        if a.type ~= b.type then return tostring(a.type) < tostring(b.type) end
        return tostring(a.idx) < tostring(b.idx)
    end)

    local data = { objects = objects }
    local ok, encoded = pcall(HttpService.JSONEncode, HttpService, data)
    if not ok then
        -- Drop only the entries that can't be encoded.
        local kept = {}
        for _, entry in ipairs(objects) do
            if pcall(HttpService.JSONEncode, HttpService, entry) then table.insert(kept, entry) end
        end
        data.objects = kept
        ok, encoded = pcall(HttpService.JSONEncode, HttpService, data)
        if not ok then return false, "encode failed" end
    end

    self:BuildFolderTree()
    local written, err = FS.Write(self:ConfigPath(name), encoded)
    if written then self.Known[name] = true end
    return written, err
end

function SaveManager:Load(name)
    if not FS.Supported() then return false, "no file access" end
    name = name ~= nil and tostring(name) or ""
    if trim(name) == "" then return false, "no config name" end
    local library = self.Library
    if not library then return false, "no library" end

    local path = self:FindConfig(name)
    if not path then return false, "config does not exist" end

    local content = FS.Read(path)
    if not content then return false, "read failed" end
    local ok, decoded = pcall(HttpService.JSONDecode, HttpService, content)
    if not ok or typeof(decoded) ~= "table" then return false, "decode failed" end
    local objects = decoded.objects
    -- A bare list of entries (hand-written or from a fork) works too.
    if objects == nil and #decoded > 0 then objects = decoded end
    if typeof(objects) ~= "table" then return false, "decode failed" end

    self.Known[name] = true
    -- Dependency boxes and the keybind list are brought up to date once, after every value is set.
    library._Batching = true
    for _, entry in ipairs(objects) do
        if typeof(entry) == "table" then
            local parser = self.Parser[entry.type]
            if parser and entry.idx ~= nil and not self.Ignore[entry.idx] then
                -- One bad entry must not abandon the rest of the config.
                pcall(parser.Load, entry.idx, entry, library)
            end
        end
    end
    library._Batching = false
    pcall(library.UpdateDependencyBoxes, library)
    pcall(library.UpdateKeybindFrame, library)
    return true
end

function SaveManager:Delete(name)
    if not FS.Supported() then return false, "no file access" end
    name = name ~= nil and tostring(name) or ""
    if trim(name) == "" then return false, "no config name" end
    local path = self:FindConfig(name)
    if not path then
        self.Known[name] = nil
        return false, "config does not exist"
    end
    local ok, err = FS.Delete(path)
    if ok then
        self.Known[name] = nil
        self.ListedPaths[name] = nil
        -- Autoload must not keep pointing at a config that is gone.
        if self:GetAutoloadConfig() == name then self:SetAutoloadConfig("") end
    end
    return ok, err
end

-- True when the folder's path and a path listfiles returned point at the same folder, whatever the
-- separators, case or absolute prefix.
local function sameFolder(folder, dir)
    if dir == "" then return true end
    folder, dir = string.lower(cleanFolder(folder)), string.lower(cleanFolder(dir))
    if folder == dir then return true end
    local function endsWith(text, tail)
        return #text > #tail and string.sub(text, -#tail - 1) == "/" .. tail
    end
    return endsWith(dir, folder) or endsWith(folder, dir)
end

function SaveManager:RefreshConfigList()
    local folder = self:ConfigFolder()
    local entries = FS.List(folder)
    local list, seen = {}, {}
    local function add(name, path)
        if seen[name] then return end
        seen[name] = true
        table.insert(list, name)
        if path then self.ListedPaths[name] = path end
    end
    if entries then
        self.ListedPaths = {}
        for _, path in ipairs(entries) do
            if typeof(path) == "string" then
                local clean = string.gsub(path, "[/\\]+$", "")
                local dir, base = string.match(clean, "^(.*)[/\\]([^/\\]+)$")
                if not base then dir, base = "", clean end
                local stem = string.match(base, "^(.+)%.[jJ][sS][oO][nN]$")
                if stem and sameFolder(folder, dir) then add(decodeName(stem), path) end
            end
        end
    else
        -- No listfiles: show what this session saved or loaded, if it is still there.
        for name in pairs(self.Known) do
            if self:FindConfig(name) then add(name) end
        end
        local autoload = self:GetAutoloadConfig()
        if autoload and self:FindConfig(autoload) then add(autoload) end
    end
    table.sort(list, function(a, b)
        local la, lb = string.lower(a), string.lower(b)
        if la ~= lb then return la < lb end
        return a < b
    end)
    return list
end

-------------------------------------------------------------------------------------------------------
-- Autoload
-------------------------------------------------------------------------------------------------------
function SaveManager:SetAutoloadConfig(name)
    if not FS.Supported() then return false, "no file access" end
    self:BuildFolderTree()
    return FS.Write(self:AutoloadPath(), name ~= nil and tostring(name) or "")
end

-- Obsidian names for the same two actions.
function SaveManager:SaveAutoloadConfig(name)
    return self:SetAutoloadConfig(name)
end

function SaveManager:DeleteAutoLoadConfig()
    return self:SetAutoloadConfig("")
end
SaveManager.DeleteAutoloadConfig = SaveManager.DeleteAutoLoadConfig

function SaveManager:GetAutoloadConfig()
    if not FS.Supported() then return nil end
    local path = self:AutoloadPath()
    if not FS.IsFile(path) then return nil end
    local name = FS.Read(path)
    -- Hand-edited files often end in a newline.
    if name then name = string.gsub(name, "[\r\n]+$", "") end
    if name and trim(name) ~= "" then return name end
    return nil
end

function SaveManager:LoadAutoloadConfig()
    local name = self:GetAutoloadConfig()
    if not name then return false end
    local ok, err = self:Load(name)
    if ok and self.Options.ConfigList then
        local list = self.Options.ConfigList
        if table.find(list.Values, name) then list:SetValue(name) end
    end
    if self.Library then
        self.Library:Notify({
            Title = "Config",
            Description = ok and ("Auto loaded " .. name) or ("Could not auto load " .. name .. ": " .. self:Explain(err)),
            Time = 4,
        })
    end
    return ok, err
end

-- Short, plain words for an error code, for toasts.
function SaveManager:Explain(err)
    local words = {
        ["no file access"] = NO_FILES,
        ["config does not exist"] = "it no longer exists",
        ["decode failed"] = "the file is damaged",
        ["read failed"] = "the file can't be read",
        ["write failed"] = "the file can't be written",
        ["encode failed"] = "a setting can't be saved",
        ["can't delete"] = "your executor can't delete files",
        ["delete failed"] = "the file can't be deleted",
        ["no library"] = "SaveManager:SetLibrary was not called",
        ["no config name"] = "no name given",
    }
    return words[err] or tostring(err or "unknown error")
end

-------------------------------------------------------------------------------------------------------
-- UI
-------------------------------------------------------------------------------------------------------
function SaveManager:BuildConfigSection(tab)
    local library = self.Library
    if not library or not tab then return end
    local groupbox = tab:AddRightGroupbox("Configuration")
    self:SetIgnoreIndexes({ "SaveManager_ConfigName", "SaveManager_ConfigList" })

    local function toast(text)
        library:Notify({ Title = "Config", Description = text, Time = 4 })
    end

    groupbox:AddInput("SaveManager_ConfigName", {
        Text = "Config name",
        Placeholder = "e.g. legit",
    })

    local list = self:RefreshConfigList()
    local autoload = self:GetAutoloadConfig()
    groupbox:AddDropdown("SaveManager_ConfigList", {
        Text = "Saved configs",
        Values = list,
        AllowNull = true,
        Default = (autoload and table.find(list, autoload)) and autoload or list[1],
    })

    local nameInput = library.Options.SaveManager_ConfigName
    local configList = library.Options.SaveManager_ConfigList
    self.Options.ConfigName = nameInput
    self.Options.ConfigList = configList

    -- The box's own text is read too: on some devices the button fires before the box reports the
    -- last edit.
    local function typedName()
        local text = nameInput.Value
        if nameInput.Box and typeof(nameInput.Box.Text) == "string" and trim(nameInput.Box.Text) ~= "" then
            text = nameInput.Box.Text
        end
        return trim(text)
    end

    local function selected()
        local value = configList.Value
        if value == nil or value == "" then return nil end
        return tostring(value)
    end

    -- The listed name that matches `name`: exact, else ignoring case (a Windows file system keeps the
    -- first spelling of a name).
    local function listedAs(names, name)
        if table.find(names, name) then return name end
        local lower = string.lower(name)
        for _, other in ipairs(names) do
            if string.lower(other) == lower then return other end
        end
        return nil
    end

    local function refresh(keep)
        local names = self:RefreshConfigList()
        configList:SetValues(names)
        if keep ~= nil then
            configList:SetValue(listedAs(names, keep))
        elseif configList.Value ~= nil and not table.find(names, configList.Value) then
            configList:SetValue(nil)
        end
        return names
    end

    local autoloadLabel
    local function paintAutoload()
        local current = self:GetAutoloadConfig()
        autoloadLabel:SetText("Autoload: " .. (current or "none"))
    end

    local function needFiles()
        if FS.Supported() then return true end
        toast(NO_FILES .. ".")
        return false
    end

    -- Saves `name`, then reports Created or Overwrote and selects it in the list.
    local function saveAs(name)
        local before = self:RefreshConfigList()
        local existing = listedAs(before, name)
        local ok, err = self:Save(name)
        if not ok then
            toast("Could not save " .. name .. ": " .. self:Explain(err) .. ".")
            return
        end
        local names = refresh(name)
        local shown = listedAs(names, name) or name
        if existing then
            toast("Overwrote " .. (existing or shown) .. ".")
        else
            toast("Created " .. shown .. ".")
        end
    end

    groupbox:AddButton({
        Text = "Create",
        Func = function()
            if not needFiles() then return end
            local name = typedName()
            if name == "" then
                toast("Type a config name first.")
                return
            end
            if #name > MAX_NAME then
                toast("That name is too long (" .. MAX_NAME .. " characters max).")
                return
            end
            saveAs(name)
        end,
    }):AddButton({
        Text = "Load",
        Func = function()
            if not needFiles() then return end
            local name = selected()
            if not name then
                toast("Pick a config to load first.")
                return
            end
            local ok, err = self:Load(name)
            if ok then
                toast("Loaded " .. name .. ".")
            else
                toast("Could not load " .. name .. ": " .. self:Explain(err) .. ".")
                if err == "config does not exist" then refresh() end
            end
        end,
    })

    groupbox:AddButton({
        Text = "Overwrite",
        Func = function()
            if not needFiles() then return end
            local name = selected() or typedName()
            if name == "" then
                toast("Pick a config or type a name first.")
                return
            end
            if #name > MAX_NAME then
                toast("That name is too long (" .. MAX_NAME .. " characters max).")
                return
            end
            saveAs(name)
        end,
    }):AddButton({
        Text = "Refresh",
        Func = function()
            if not needFiles() then return end
            local names = refresh()
            paintAutoload()
            local count = #names
            toast(count == 0 and "No saved configs yet." or ("Found " .. count .. (count == 1 and " config." or " configs.")))
        end,
    })

    groupbox:AddButton({
        Text = "Delete",
        Risky = true,
        DoubleClick = true,
        Func = function()
            if not needFiles() then return end
            local name = selected()
            if not name then
                toast("Pick a config to delete first.")
                return
            end
            local ok, err = self:Delete(name)
            refresh()
            configList:SetValue(nil)
            paintAutoload()
            if ok then
                toast("Deleted " .. name .. ".")
            else
                toast("Could not delete " .. name .. ": " .. self:Explain(err) .. ".")
            end
        end,
    })

    groupbox:AddDivider()

    autoloadLabel = groupbox:AddLabel("Autoload: " .. (autoload or "none"))
    self.AutoloadConfigLabel = autoloadLabel

    groupbox:AddButton({
        Text = "Set as autoload",
        Func = function()
            if not needFiles() then return end
            local name = selected()
            if not name then
                toast("Pick a config to autoload first.")
                return
            end
            if not self:FindConfig(name) then
                refresh()
                toast("Could not set autoload: " .. name .. " no longer exists.")
                return
            end
            local ok, err = self:SetAutoloadConfig(name)
            paintAutoload()
            if ok then
                toast(name .. " will load on start.")
            else
                toast("Could not set autoload: " .. self:Explain(err) .. ".")
            end
        end,
    }):AddButton({
        Text = "Reset autoload",
        Func = function()
            if not needFiles() then return end
            if not self:GetAutoloadConfig() then
                paintAutoload()
                toast("No autoload config is set.")
                return
            end
            local ok, err = self:SetAutoloadConfig("")
            paintAutoload()
            toast(ok and "Autoload reset: nothing loads on start." or ("Could not reset autoload: " .. self:Explain(err) .. "."))
        end,
    })
end

return SaveManager
