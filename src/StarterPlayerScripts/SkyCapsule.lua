-- SKY CAPSULE (Burj Sky Tower, Dubai): the round glass lift on the OUTSIDE of the tower.
-- * floor picker when you press the landing button
-- * the ride: the capsule (and you inside it) glides up the tower while a panel shows the
--   floor, the height, the speed and what you're passing. Turn the camera to enjoy the view!
-- * when nobody is riding, the capsule travels up and down by itself so the tower looks alive.
-- Everything here moves only on your own screen (the server just checks the ride is allowed).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")
local GuiService = game:GetService("GuiService")
local UIS = game:GetService("UserInputService")
local CollectionService = game:GetService("CollectionService")

local player = Players.LocalPlayer
local V, C = Vector3.new, Color3.fromRGB
local FONT = Enum.Font.GothamBold
local GOLD = C(212, 175, 55)
local PING = "rbxasset://sounds/electronicpingshort.wav"

local SC = {}
local gui, Action = nil, nil
local riding = false
local token = 0 -- bumped to cancel a capsule move in progress
local pending = nil -- a trip another player is taking (so we show the capsule moving)
local menuFrame = nil

local FACTS = {
	"🏙️ The real tower is 828 m tall and has 163 floors",
	"🔭 On a clear day you can see about 80 km from the top",
	"🌅 It's so tall you can watch the sunset from the ground, ride up… and watch it AGAIN from the top!",
	"🌬️ The very top sways a little in strong winds — that's normal for supertall towers",
	"🏜️ Look out for the desert on one side and the sea on the other",
	"🌡️ It is a few degrees cooler at the top than down on the street",
}

local function inDubai()
	return player:GetAttribute("Zone") == "dubai"
end

local function getCap()
	local t = CollectionService:GetTagged("SkyCapsule")
	return t[1]
end

-- smooth trip: speed up, cruise, slow down. calls onStep(prevCF, newCF, speed) every frame
local function travel(cap, toY, vmax, acc, onStep)
	local my = token
	local y0attr = cap:GetAttribute("Y0") or 0
	local start = cap:GetPivot()
	local target = y0attr + toY
	local d = math.abs(target - start.Y)
	if d < 0.05 then
		return true
	end
	local sgn = target > start.Y and 1 or -1
	local tA, tc = vmax / acc, 0
	if d < vmax * vmax / acc then
		tA = math.sqrt(d / acc)
	else
		tc = (d - vmax * vmax / acc) / vmax
	end
	local vp = acc * tA
	local T = 2 * tA + tc
	local t0 = os.clock()
	while true do
		local t = math.min(os.clock() - t0, T)
		local s, v
		if t < tA then
			s, v = 0.5 * acc * t * t, acc * t
		elseif t < tA + tc then
			s, v = 0.5 * acc * tA * tA + vp * (t - tA), vp
		else
			local r = T - t
			s, v = d - 0.5 * acc * r * r, acc * r
		end
		local prev = cap:GetPivot()
		local cf = start + V(0, sgn * s, 0)
		cap:PivotTo(cf)
		if onStep then
			onStep(prev, cf, sgn * v)
		end
		if t >= T then
			return true
		end
		RunService.RenderStepped:Wait()
		if token ~= my then
			return false
		end
	end
end

local function sfx(id, vol, speed)
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = vol
	s.PlaybackSpeed = speed or 1
	s.Parent = SoundService
	s:Play()
	task.delay(4, function()
		s:Destroy()
	end)
end

local function corner(p, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r or 12)
	c.Parent = p
end

local function newLabel(parent, size, pos, text, ts, col)
	local l = Instance.new("TextLabel")
	l.Size = size
	l.Position = pos
	l.BackgroundTransparency = 1
	l.Font = FONT
	l.TextSize = ts
	l.TextColor3 = col or Color3.new(1, 1, 1)
	l.TextWrapped = true
	l.Text = text
	l.Parent = parent
	return l
end

------------------------------------------------------------------
-- Floor picker
------------------------------------------------------------------
local function closeMenu()
	if menuFrame then
		menuFrame:Destroy()
		menuFrame = nil
	end
	if GuiService.SelectedObject then
		GuiService.SelectedObject = nil
	end
end

function SC.menu(info)
	if not gui or riding or type(info) ~= "table" or type(info.stops) ~= "table" then
		return
	end
	closeMenu()
	local n = #info.stops
	local f = Instance.new("Frame")
	f.Name = "SkyCapsuleMenu"
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromScale(0.5, 0.5)
	f.Size = UDim2.fromOffset(380, 96 + n * 46)
	f.BackgroundColor3 = C(18, 18, 22)
	f.BackgroundTransparency = 0.08
	f.ZIndex = 20
	f.Parent = gui
	corner(f, 16)
	local stroke = Instance.new("UIStroke")
	stroke.Color = GOLD
	stroke.Thickness = 2
	stroke.Parent = f
	local title = newLabel(f, UDim2.new(1, -20, 0, 34), UDim2.fromOffset(10, 8), "🚡 SKY CAPSULE — pick a floor", 22, GOLD)
	title.ZIndex = 21
	local sub = newLabel(f, UDim2.new(1, -20, 0, 20), UDim2.fromOffset(10, 40), "Glass lift up the outside of the tower", 14, C(200, 200, 210))
	sub.ZIndex = 21
	local first
	-- top floor first, like a real lift panel
	for k = n, 1, -1 do
		local st = info.stops[k]
		local row = n - k
		local b = Instance.new("TextButton")
		b.Size = UDim2.new(1, -24, 0, 40)
		b.Position = UDim2.fromOffset(12, 66 + row * 46)
		b.Font = FONT
		b.TextSize = 16
		b.TextXAlignment = Enum.TextXAlignment.Left
		b.ZIndex = 21
		b.AutoButtonColor = true
		local here = k == info.from
		b.BackgroundColor3 = here and C(60, 60, 66) or C(40, 34, 20)
		b.TextColor3 = here and C(150, 150, 160) or Color3.new(1, 1, 1)
		local tag = st.short == "G" and "  G  " or (" " .. st.short .. " ")
		b.Text = "  [" .. tag .. "]  " .. st.name .. (st.m > 0 and ("  ·  " .. st.m .. " m") or "") .. (here and "   (you are here)" or "")
		b.Parent = f
		corner(b, 10)
		if not here then
			first = first or b
			b.Activated:Connect(function()
				closeMenu()
				Action:FireServer("skyCapsuleRide", info.from, k)
			end)
		end
	end
	local close = Instance.new("TextButton")
	close.Size = UDim2.fromOffset(34, 34)
	close.Position = UDim2.new(1, -42, 0, 8)
	close.BackgroundColor3 = C(150, 40, 40)
	close.Text = "✕"
	close.Font = FONT
	close.TextSize = 18
	close.TextColor3 = Color3.new(1, 1, 1)
	close.ZIndex = 22
	close.Parent = f
	corner(close, 17)
	close.Activated:Connect(closeMenu)
	menuFrame = f
	if UIS.GamepadEnabled and first then
		GuiService.SelectedObject = first
	end
	-- close it if you walk away
	task.spawn(function()
		local char = player.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		local p0 = hrp and hrp.Position
		while menuFrame == f do
			task.wait(0.3)
			hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if not hrp or not p0 or (hrp.Position - p0).Magnitude > 25 then
				if menuFrame == f then
					closeMenu()
				end
			end
		end
	end)
end

------------------------------------------------------------------
-- The ride
------------------------------------------------------------------
local function interp(stops, y, key)
	if y <= stops[1].y then
		return stops[1][key]
	end
	for i = 1, #stops - 1 do
		local a, b = stops[i], stops[i + 1]
		if y <= b.y then
			local k = (y - a.y) / math.max(0.01, b.y - a.y)
			return a[key] + (b[key] - a[key]) * k
		end
	end
	return stops[#stops][key]
end

local function passing(fl)
	if fl < 1 then
		return "🚶 Ground level"
	elseif fl <= 8 then
		return "🏨 Hotel · floors 1–8"
	elseif fl <= 16 then
		return "🛋️ Residences · floors 9–16"
	elseif fl <= 18 then
		return "🔧 Machine floors"
	elseif fl >= 38 and fl <= 39 then
		return "🏨 Hotel suites · floors 38–39"
	elseif fl >= 75 and fl <= 77 then
		return "🏊 Sky Pool · floor 76"
	elseif fl <= 108 then
		return "🏢 Apartments · floors 19–108"
	elseif fl <= 111 then
		return "🔧 Machine floors"
	elseif fl >= 121 and fl <= 122 then
		return "🍽️ Cloud 122 Restaurant"
	elseif fl >= 123 and fl <= 125 then
		return "🔭 Sky Deck · floors 124–125"
	elseif fl >= 147 and fl <= 148 then
		return "🔭 Sky Deck · level 148"
	elseif fl <= 151 then
		return "💼 Offices · floors 112–151"
	else
		return "🍹 Sky Lounge · floors 152–154"
	end
end

local function buildHud(destName)
	local f = Instance.new("Frame")
	f.Name = "SkyCapsuleHud"
	f.AnchorPoint = Vector2.new(0.5, 0)
	f.Position = UDim2.new(0.5, 0, 0, 70)
	f.Size = UDim2.fromOffset(340, 150)
	f.BackgroundColor3 = C(12, 12, 16)
	f.BackgroundTransparency = 0.25
	f.ZIndex = 15
	f.Parent = gui
	corner(f, 16)
	local st = Instance.new("UIStroke")
	st.Color = GOLD
	st.Thickness = 1.5
	st.Parent = f
	local h = {}
	h.frame = f
	h.dest = newLabel(f, UDim2.new(1, -16, 0, 20), UDim2.fromOffset(8, 6), "→ " .. destName, 15, GOLD)
	h.floor = newLabel(f, UDim2.new(0.5, 0, 0, 56), UDim2.fromOffset(0, 26), "G", 52, C(255, 110, 70))
	h.height = newLabel(f, UDim2.new(0.5, -8, 0, 26), UDim2.new(0.5, 0, 0, 30), "0 m", 24, Color3.new(1, 1, 1))
	h.speed = newLabel(f, UDim2.new(0.5, -8, 0, 22), UDim2.new(0.5, 0, 0, 56), "0 km/h", 17, C(160, 220, 255))
	h.pass = newLabel(f, UDim2.new(1, -16, 0, 22), UDim2.fromOffset(8, 86), "", 16, Color3.new(1, 1, 1))
	h.fact = newLabel(f, UDim2.new(1, -16, 0, 36), UDim2.fromOffset(8, 110), "👀 Turn the camera to enjoy the view!", 13, C(200, 200, 210))
	for _, l in ipairs({ h.dest, h.floor, h.height, h.speed, h.pass, h.fact }) do
		l.ZIndex = 16
	end
	return h
end

function SC.ride(info)
	if riding or type(info) ~= "table" or typeof(info.model) ~= "Instance" or type(info.stops) ~= "table" then
		return
	end
	local cap = info.model
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not (hrp and hum and cap.PrimaryPart) then
		return
	end
	riding = true
	token += 1
	closeMenu()
	local stops = info.stops
	local destName = (stops[info.to] and stops[info.to].name) or "Next stop"
	local hud = buildHud(destName)
	local stand = (hum.RigType == Enum.HumanoidRigType.R15) and (hum.HipHeight + hrp.Size.Y / 2 + 0.05) or 3

	-- 1) call the capsule to your landing (fast, while you wait at the door)
	hud.pass.Text = "🚡 Capsule on its way…"
	local y0attr = cap:GetAttribute("Y0") or 0
	if math.abs(cap:GetPivot().Y - (y0attr + info.fromY)) > 0.1 then
		travel(cap, info.fromY, 140, 90)
	end

	-- 2) step in, doors close
	local function standCF(capCF)
		return capCF * CFrame.new(0, stand, 1.6) * CFrame.Angles(0, math.pi, 0) -- facing out of the glass
	end
	if hrp.Parent then
		hrp.AssemblyLinearVelocity = Vector3.zero
		char:PivotTo(standCF(cap:GetPivot()))
	end
	hud.pass.Text = "🚪 Doors closing…"
	sfx(PING, 0.5, 1.2)
	task.wait(1.1)

	-- 3) the ride: carry you with the capsule (you can turn around inside it)
	local factIdx = math.random(#FACTS)
	local nextFact = os.clock() + 3
	local dir = info.toY > info.fromY and "▲" or "▼"
	local ok = travel(cap, info.toY, 40, 18, function(prev, cf, v)
		if not hrp.Parent then
			return
		end
		local rel = prev:ToObjectSpace(hrp.CFrame)
		local x, z = rel.Position.X, rel.Position.Z
		local r = math.sqrt(x * x + z * z)
		if r > 3.4 then
			x, z = x / r * 3.4, z / r * 3.4
		end
		local _, yaw = rel:ToEulerAnglesYXZ()
		hrp.CFrame = cf * CFrame.new(x, stand, z) * CFrame.Angles(0, yaw, 0)
		hrp.AssemblyLinearVelocity = Vector3.zero
		local y = cf.Y - y0attr
		local fl = math.floor(interp(stops, y, "floor") + 0.5)
		hud.floor.Text = fl < 1 and "G" or tostring(fl)
		hud.height.Text = "≈ " .. math.floor(interp(stops, y, "m") + 0.5) .. " m"
		hud.speed.Text = dir .. " " .. math.floor(math.abs(v) * 3.6 + 0.5) .. " km/h"
		hud.pass.Text = passing(fl)
		if os.clock() > nextFact then
			nextFact = os.clock() + 4.5
			factIdx = factIdx % #FACTS + 1
			hud.fact.Text = FACTS[factIdx]
		end
	end)

	-- 4) ding! doors open, step out onto the floor
	if ok then
		hud.speed.Text = "■ 0 km/h"
		hud.pass.Text = "🔔 " .. destName
		sfx(PING, 0.7, 1)
		task.wait(0.9)
		if hrp.Parent and typeof(info.arrive) == "CFrame" then
			hrp.AssemblyLinearVelocity = Vector3.zero
			char:PivotTo(info.arrive)
		end
	end
	Action:FireServer("skyCapsuleDone")
	TweenService:Create(hud.frame, TweenInfo.new(0.4), { BackgroundTransparency = 1 }):Play()
	task.wait(0.4)
	hud.frame:Destroy()
	riding = false
end

-- someone else is riding: show the capsule doing the same trip on our screen
function SC.show(info)
	if type(info) == "table" and type(info.fromY) == "number" and type(info.toY) == "number" then
		pending = info
		if not riding then
			token += 1 -- stop any idle trip so this one starts now
		end
	end
end

function SC.init(g, act)
	gui, Action = g, act
	-- idle: when nobody is riding, the capsule goes up and down the tower now and then
	task.spawn(function()
		local lastIdle = os.clock()
		while true do
			task.wait(0.5)
			if not riding and inDubai() then
				local cap = getCap()
				if cap and cap.PrimaryPart then
					if pending then
						local p = pending
						pending = nil
						if travel(cap, p.fromY, 140, 90) then
							task.wait(1.1)
							if not riding then
								travel(cap, p.toY, 40, 18)
							end
						end
						lastIdle = os.clock()
					elseif os.clock() - lastIdle > 18 then
						local ys = {}
						for y in string.gmatch(cap:GetAttribute("StopYs") or "", "[^,]+") do
							table.insert(ys, tonumber(y))
						end
						if #ys > 1 then
							local cur = cap:GetPivot().Y - (cap:GetAttribute("Y0") or 0)
							local pickY
							repeat
								pickY = ys[math.random(#ys)]
							until math.abs(pickY - cur) > 1
							travel(cap, pickY, 40, 18)
						end
						lastIdle = os.clock()
					end
				end
			end
		end
	end)
end

return SC
