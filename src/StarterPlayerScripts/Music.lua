--!nocheck
-- Music (ModuleScript)
-- Background music per city.
-- Main way: put Roblox audio IDs in music.txt (project folder) and run build.py — it survives every update.
-- Quick way for testing in Studio:
--   1. Make a Folder called  ZoneMusic  inside SoundService (or ReplicatedStorage).
--   2. Toolbox → Audio → pick a track → it is inserted as a Sound. Drag the Sound into ZoneMusic.
--   3. Rename the Sound to the city id:  home, spain, delhi, kolkata, usa, japan, france, dubai, brazil, london, egypt, india, saudi, china, australia, space, stadium, amazon,
--      arena (inside the wrestling arena), entrance_dark (The Phantom's entrance), entrance_hero (Blaze Thunder's entrance)
--      More songs for one city: spain1, spain2, spain_party ... they play as a shuffled playlist.
--   A city without music is simply quiet. Players can mute with the 🔊 button (or the N key / L3 on a controller).

local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UIS = game:GetService("UserInputService")

local player = Players.LocalPlayer
local Music = {}

local muted = false
local current = nil -- { zone = id, sound = Sound, volume = n }
local button
local FADE = 1.5

-- songs from music.txt (turned into the MusicList module by build.py)
local listFolder = Instance.new("Folder")
listFolder.Name = "ZoneMusicList"
do
	local ok, list = pcall(function()
		return require(script.Parent:WaitForChild("MusicList", 5))
	end)
	if ok and type(list) == "table" then
		for zone, ids in pairs(list) do
			for i, id in ipairs(ids) do
				local snd = Instance.new("Sound")
				snd.Name = zone .. i
				snd.SoundId = "rbxassetid://" .. tostring(id)
				snd.Volume = zone == "amazon" and 0.7 or 0.45
				snd.Parent = listFolder
			end
		end
	end
end

local function libraries()
	local list = { listFolder }
	for _, parent in ipairs({ SoundService, ReplicatedStorage, workspace }) do
		local f = parent:FindFirstChild("ZoneMusic")
		if f then
			table.insert(list, f)
		end
	end
	return list
end

local function tracksFor(zone)
	local found = {}
	if not zone then
		return found
	end
	zone = string.lower(zone)
	for _, lib in ipairs(libraries()) do
		for _, s in ipairs(lib:GetDescendants()) do
			if s:IsA("Sound") then
				local n = string.lower(s.Name)
				local rest = string.sub(n, #zone + 1)
				if string.sub(n, 1, #zone) == zone and (rest == "" or string.match(rest, "^[%d_%s%-]")) then
					table.insert(found, s)
				end
			end
		end
	end
	return found
end

local function fadeOut(entry)
	if not entry or not entry.sound then
		return
	end
	local snd = entry.sound
	entry.sound = nil
	TweenService:Create(snd, TweenInfo.new(FADE), { Volume = 0 }):Play()
	task.delay(FADE + 0.1, function()
		snd:Destroy()
	end)
end

local playZone -- forward

local function playTrack(entry, template)
	local snd = template:Clone()
	snd.Name = "ZoneMusicPlaying"
	snd.Looped = #entry.tracks <= 1
	local target = template.Volume > 0 and template.Volume or 0.5
	snd.Volume = 0
	snd.Parent = SoundService
	entry.sound = snd
	entry.volume = target
	snd:Play()
	TweenService:Create(snd, TweenInfo.new(FADE), { Volume = muted and 0 or target }):Play()
	snd.Ended:Connect(function()
		if current == entry and entry.sound == snd then
			snd:Destroy()
			entry.sound = nil
			-- next song in the playlist (never the same one twice in a row if possible)
			local nextT = entry.tracks[math.random(#entry.tracks)]
			if #entry.tracks > 1 then
				while nextT == template do
					nextT = entry.tracks[math.random(#entry.tracks)]
				end
			end
			playTrack(entry, nextT)
		end
	end)
end

playZone = function(zone)
	if current and current.zone == zone and current.sound then
		return
	end
	if current then
		fadeOut(current)
	end
	local tracks = tracksFor(zone)
	if #tracks == 0 then
		current = { zone = zone, tracks = {} }
		return
	end
	current = { zone = zone, tracks = tracks }
	playTrack(current, tracks[math.random(#tracks)])
end

-- rainforest sounds (birds, insects, frogs) under the music while you are in the Amazon
local AMBIENCE_ID = "rbxassetid://1840482193"
local ambience = nil
local function setAmbience(on)
	if on and not ambience then
		ambience = Instance.new("Sound")
		ambience.Name = "JungleAmbience"
		ambience.SoundId = AMBIENCE_ID
		ambience.Looped = true
		ambience.Volume = 0
		ambience.Parent = SoundService
		ambience:Play()
		TweenService:Create(ambience, TweenInfo.new(2), { Volume = muted and 0 or 0.4 }):Play()
	elseif not on and ambience then
		local a = ambience
		ambience = nil
		TweenService:Create(a, TweenInfo.new(FADE), { Volume = 0 }):Play()
		task.delay(FADE + 0.1, function()
			a:Destroy()
		end)
	end
end

-- a short special song (e.g. a wrestler's entrance) that plays instead of the city music for a while
local overrideKey, overrideUntil = nil, 0
local updateNow = nil
function Music.override(key, seconds)
	overrideKey, overrideUntil = key, os.clock() + (seconds or 30)
	if updateNow then
		updateNow()
	end
end
function Music.clearOverride()
	overrideKey = nil
	if updateNow then
		updateNow()
	end
end

local function setMuted(m)
	muted = m
	if ambience then
		ambience.Volume = muted and 0 or 0.4
	end
	if button then
		button.Text = muted and "🔇" or "🔊"
	end
	if current and current.sound then
		TweenService:Create(current.sound, TweenInfo.new(0.4), { Volume = muted and 0 or (current.volume or 0.5) }):Play()
	end
end

function Music.init(gui)
	button = Instance.new("TextButton")
	button.AnchorPoint = Vector2.new(0, 0.5)
	button.Position = UDim2.new(0, 22, 0.5, 78)
	button.Size = UDim2.fromOffset(52, 52)
	button.BackgroundColor3 = Color3.fromRGB(25, 25, 35)
	button.Text = "🔊"
	button.TextSize = 26
	button.Font = Enum.Font.FredokaOne
	button.TextColor3 = Color3.new(1, 1, 1)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 16)
	c.Parent = button
	local tip = Instance.new("TextLabel")
	tip.Size = UDim2.new(1, 20, 0, 14)
	tip.Position = UDim2.new(0, -10, 1, 2)
	tip.BackgroundTransparency = 1
	tip.Text = "Music (N)"
	tip.Font = Enum.Font.FredokaOne
	tip.TextSize = 12
	tip.TextColor3 = Color3.new(1, 1, 1)
	tip.TextStrokeTransparency = 0.3
	tip.Parent = button
	button.Parent = gui
	button.Activated:Connect(function()
		setMuted(not muted)
	end)
	UIS.InputBegan:Connect(function(input, gp)
		if gp then
			return
		end
		if input.KeyCode == Enum.KeyCode.N or input.KeyCode == Enum.KeyCode.ButtonL3 then
			setMuted(not muted)
		end
	end)

	-- inside a football stadium the crowd anthem ("stadium" songs) plays instead of the city music;
	-- in the Amazon rainforest the eerie adventure music ("amazon" songs) plays
	local function musicKey()
		local zone = player:GetAttribute("Zone") or "home"
		local c = workspace:GetAttribute("Stadium_" .. zone)
		local char = player.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		if overrideKey and os.clock() < overrideUntil and #tracksFor(overrideKey) > 0 then
			return overrideKey
		end
		-- inside the Mega Slam wrestling arena in New York: arena rock ("arena" songs)
		local arena = workspace:GetAttribute("ArenaCenter")
		if zone == "usa" and typeof(arena) == "Vector3" and hrp and (hrp.Position - arena).Magnitude < 95 and #tracksFor("arena") > 0 then
			return "arena"
		end
		-- floating above Jupiter's storms: eerie music ("jupiter" songs)
		if zone == "space" and player:GetAttribute("Planet") == "jupiter" and #tracksFor("jupiter") > 0 then
			return "jupiter"
		end
		local jungle = workspace:GetAttribute("AmazonCenter")
		if zone == "brazil" and typeof(jungle) == "Vector3" and hrp and (hrp.Position - jungle).Magnitude < 800 then
			return "amazon"
		end
		if typeof(c) == "Vector3" and hrp and (hrp.Position - c).Magnitude < 150 and #tracksFor("stadium") > 0 then
			return "stadium"
		end
		return zone
	end
	local function update()
		local key = musicKey()
		setAmbience(false) -- jungle ambience loop removed: it drowned out the eerie Amazon music
		playZone(key)
	end
	updateNow = update
	player:GetAttributeChangedSignal("Zone"):Connect(update)
	task.spawn(function()
		while true do
			task.wait(1.5)
			if current and current.zone ~= musicKey() then
				update()
			end
		end
	end)
	-- songs added while playing (e.g. a ZoneMusic folder that loads late) are picked up
	task.spawn(function()
		while true do
			task.wait(5)
			if current and not current.sound and #tracksFor(current.zone) > 0 then
				current = nil
				update()
			end
		end
	end)
	update()
end

return Music
