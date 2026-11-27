-- The texture and sound pickers' choices: the setting's own, then LibSharedMedia's bar textures, bar atlases and sounds
-- by their registered names, read at each call so media registered later appear; Blizzard's own bar textures without
-- LibSharedMedia. Also playing a sound picker's choice.

local lib = LibStub("LibAeonSettings-1.0")
if not lib.loading then
	return
end

-- Blizzard's own bar textures under LibSharedMedia's names for them, so a saved name means the same either way.
local FALLBACK_TEXTURES = {
	{ "Blizzard", "Interface\\TargetingFrame\\UI-StatusBar" },
	{ "Blizzard Character Skills Bar", "Interface\\PaperDollInfoFrame\\UI-Character-Skills-Bar" },
	{ "Blizzard Raid Bar", "Interface\\RaidFrame\\Raid-Bar-Hp-Fill" },
}
-- LibSharedMedia registers its "None" sound as the number 1; a sound picker's setting gives its own None.
local NONE_SOUND = 1
local SOUND_CHANNEL = "Master"
-- LibSharedMedia's media types a texture picker lists, and the choice field each fills: bar textures are files, and
-- `statusbar_atlas` (the type WeakAuras and its forks register Blizzard's bar art under) holds atlas names.
local TEXTURE_KINDS = { { "statusbar", "texture" }, { "statusbar_atlas", "atlas" } }

-- A file read from LibSharedMedia's registry directly, so a global override another addon sets with `SetGlobal`
-- does not turn every entry into the same file. An empty file counts as missing.
local function MediaFile(files, name)
	local file = files and files[name]
	if file == "" then
		return nil
	end

	return file
end

-- Alphabetical by name, ignoring case.
local function ByName(a, b)
	local left, right = tostring(a.text):lower(), tostring(b.text):lower()
	if left == right then
		return tostring(a.text) < tostring(b.text)
	end

	return left < right
end

---The choices of a texture picker, sorted by name: the setting's own among LibSharedMedia's bar textures and bar
---atlases (or Blizzard's own bar textures without it), leaving out every shared name one of the setting's own uses.
---@param options table[]? the setting's own choices, each `{ value, text, texture?, atlas? }`
---@param noAtlases boolean? leave out LibSharedMedia's bar atlases
---@return { value: any, text: string, texture: string?, atlas: string? }[]
function lib:TextureChoices(options, noAtlases)
	local seen, shared = {}, {}
	for _, option in ipairs(options or {}) do
		table.insert(shared, option)
		seen[tostring(option.text)] = true
		seen[tostring(option.value)] = true
	end
	local media = LibStub("LibSharedMedia-3.0", true)
	if media then
		for _, kind in ipairs(TEXTURE_KINDS) do
			local files = not (noAtlases and kind[2] == "atlas") and media:HashTable(kind[1]) or nil
			for _, name in ipairs(files and media:List(kind[1]) or {}) do
				local file = MediaFile(files, name)
				if file and not seen[name] then
					seen[name] = true
					table.insert(shared, { value = name, text = name, [kind[2]] = file })
				end
			end
		end
	else
		for _, entry in ipairs(FALLBACK_TEXTURES) do
			if not seen[entry[1]] then
				table.insert(shared, { value = entry[1], text = entry[1], texture = entry[2] })
			end
		end
	end
	table.sort(shared, ByName)

	return shared
end

---What a texture picker's saved value draws: one of the setting's own choices, else LibSharedMedia's bar texture or
---bar atlas by that name, else Blizzard's own bar texture without LibSharedMedia. Nil both when nothing has it.
---@param value any
---@param options table[]? the setting's own choices
---@param noAtlases boolean? leave out LibSharedMedia's bar atlases
---@return string? file
---@return string? atlas
function lib:TextureSample(value, options, noAtlases)
	for _, option in ipairs(options or {}) do
		if not option.title and option.value == value then
			return option.texture, option.atlas
		end
	end
	local media = LibStub("LibSharedMedia-3.0", true)
	if media then
		local file = MediaFile(media:HashTable("statusbar"), value)
		if file or noAtlases then
			return file, nil
		end

		return nil, MediaFile(media:HashTable("statusbar_atlas"), value)
	end
	for _, entry in ipairs(FALLBACK_TEXTURES) do
		if entry[1] == value then
			return entry[2], nil
		end
	end

	return nil, nil
end

---The file a texture picker's saved name stands for, or nil when nothing has that name.
---@param name any
---@return string?
function lib:TextureFile(name)
	return (self:TextureSample(name))
end

---The choices of a sound picker: the setting's own in their order, then LibSharedMedia's sounds by name, leaving out
---its "None" and every name one of the setting's own already uses.
---@param options table[]? the setting's own choices, each `{ value, text, soundKit?, soundFile? }` or a title
---@return table[]
function lib:SoundChoices(options)
	local choices, seen = {}, {}
	for _, option in ipairs(options or {}) do
		table.insert(choices, option)
		if not option.title then
			seen[tostring(option.text)] = true
			seen[tostring(option.value)] = true
		end
	end
	local media = LibStub("LibSharedMedia-3.0", true)
	if media then
		local files = media:HashTable("sound")
		for _, name in ipairs(media:List("sound")) do
			local file = MediaFile(files, name)
			if file and file ~= NONE_SOUND and not seen[name] then
				table.insert(choices, { value = name, text = name, soundFile = file })
			end
		end
	end

	return choices
end

---Plays a sound picker's choice once on the Master channel: a sound kit, or a file. A choice with neither plays
---nothing.
function lib:PlayChoiceSound(choice)
	if choice.soundKit then
		PlaySound(choice.soundKit, SOUND_CHANNEL)
	elseif choice.soundFile and PlaySoundFile then
		PlaySoundFile(choice.soundFile, SOUND_CHANNEL)
	end
end
