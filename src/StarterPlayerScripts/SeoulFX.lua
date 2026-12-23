-- SeoulFX: little living touches in Seoul, on the player's screen only.
--   🐟 koi carp and mandarin ducks swim slow circles in the palace ponds (tag SeoulSwim)
--   🌈 the Banpo Bridge fountain and the floor fountains: white water by day, rainbow colours at night (tag RainbowJet)
--   🗼 N Seoul Tower's light ring glows and slowly changes colour after dark (tag SeoulTowerLight)
--   📸 the photo booth flash
--   📺 Tokyo's giant street screens change adverts every few seconds (tag TkScreen)
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")

local player = Players.LocalPlayer
local V, C = Vector3.new, Color3.fromRGB

local SFX = {}
local gui = nil

local function isNight()
	local ct = Lighting.ClockTime
	return ct < 6.4 or ct > 17.9
end

function SFX.flash()
	if not gui then
		return
	end
	local fr = Instance.new("Frame")
	fr.Size = UDim2.fromScale(1, 1)
	fr.BackgroundColor3 = Color3.new(1, 1, 1)
	fr.BackgroundTransparency = 0.05
	fr.BorderSizePixel = 0
	fr.ZIndex = 50
	fr.Parent = gui
	local tw = TweenService:Create(fr, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 })
	tw.Completed:Connect(function()
		fr:Destroy()
	end)
	tw:Play()
end

function SFX.init(g)
	gui = g
	-- the swimmers: remember each one's height once, then glide round its circle
	local baseY = setmetatable({}, { __mode = "k" })
	RunService.Heartbeat:Connect(function()
		local zn = player:GetAttribute("Zone")
		if zn ~= "korea" and zn ~= "japan" and zn ~= "australia" and zn ~= "delhi" then
			return
		end
		local t = os.clock()
		for _, obj in ipairs(CollectionService:GetTagged("SeoulSwim")) do
			local center, r = obj:GetAttribute("Center"), obj:GetAttribute("R")
			if typeof(center) == "Vector3" and type(r) == "number" and obj:IsDescendantOf(workspace) then
				if baseY[obj] == nil then
					baseY[obj] = obj:GetPivot().Position.Y
				end
				local sp = obj:GetAttribute("Speed") or 0.2
				local a = (obj:GetAttribute("Phase") or 0) + t * sp
				local p = V(center.X + math.cos(a) * r, baseY[obj] + math.sin(t * 1.3 + a) * 0.05, center.Z + math.sin(a) * r)
				-- face along the circle (the direction we are swimming)
				local dir = V(-math.sin(a), 0, math.cos(a)) * (sp >= 0 and 1 or -1)
				local wig = math.sin(t * 4 + a * 3) * 0.12
				obj:PivotTo(CFrame.lookAt(p, p + dir) * CFrame.Angles(0, wig, 0))
			end
		end
	end)
	-- fountains and the tower light: checked a few times a second
	local ADS = {
		{ "🍜 SUPER NOODLE", C(230, 60, 40) }, { "🎤 TOKYO POP FEST", C(150, 60, 200) }, { "👟 SKY RUNNER", C(30, 120, 220) },
		{ "🌸 SAKURA SODA", C(250, 120, 170) }, { "🎮 GAME WORLD", C(40, 170, 90) }, { "📱 HELLO TOKYO!", C(250, 170, 30) },
		{ "🍓 STRAWBERRY MOCHI", C(240, 90, 120) }, { "🚄 RIDE THE BULLET TRAIN", C(20, 90, 160) },
	}
	local adStep, adT = 0, 0
	task.spawn(function()
		local on = nil
		while true do
			if player:GetAttribute("Zone") == "japan" and os.clock() - adT > 4 then
				adT = os.clock()
				adStep += 1
				for _, p in ipairs(CollectionService:GetTagged("TkScreen")) do
					local sg = p:FindFirstChildOfClass("SurfaceGui")
					local tl = sg and sg:FindFirstChildOfClass("TextLabel")
					if tl then
						local ad = ADS[((p:GetAttribute("Idx") or 0) + adStep) % #ADS + 1]
						tl.Text = ad[1]
						tl.BackgroundColor3 = ad[2]
					end
				end
			end
			local here = player:GetAttribute("Zone") == "korea"
			if here ~= on then
				on = here
				for _, pe in ipairs(CollectionService:GetTagged("RainbowJet")) do
					pe.Enabled = here
				end
			end
			if here then
				local night = isNight()
				local t = os.clock()
				for i, pe in ipairs(CollectionService:GetTagged("RainbowJet")) do
					if night then
						local h1 = (t * 0.06 + i * 0.035) % 1
						pe.Color = ColorSequence.new(Color3.fromHSV(h1, 0.75, 1), Color3.fromHSV((h1 + 0.15) % 1, 0.75, 1))
						pe.LightEmission = 0.7
					else
						pe.Color = ColorSequence.new(C(230, 242, 255))
						pe.LightEmission = 0.3
					end
				end
				for _, p in ipairs(CollectionService:GetTagged("SeoulTowerLight")) do
					if night then
						p.Material = Enum.Material.Neon
						p.Color = Color3.fromHSV((t * 0.02) % 1, 0.55, 1)
					else
						p.Material = Enum.Material.SmoothPlastic
						p.Color = C(225, 230, 240)
					end
				end
			end
			task.wait(0.25)
		end
	end)
end

return SFX
