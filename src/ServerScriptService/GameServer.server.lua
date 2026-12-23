--!nocheck
-- GameServer (Script)
-- Money, saving, travel, jobs, shops, vehicles, YouTube ("TubeStar"), social media ("Chirp") and superstars.

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

------------------------------------------------------------------
-- Remotes (created first so clients can find them quickly)
------------------------------------------------------------------
local remotes = Instance.new("Folder")
remotes.Name = "Remotes"
local ActionRE = Instance.new("RemoteEvent")
ActionRE.Name = "Action"
ActionRE.Parent = remotes
local ClientRE = Instance.new("RemoteEvent")
ClientRE.Name = "ToClient"
ClientRE.Parent = remotes
remotes.Parent = ReplicatedStorage
-- players' screens show a loading screen until this is true (see ClientMain)
workspace:SetAttribute("WorldReady", false)
workspace:SetAttribute("WorldProgress", 0)

local WB = require(script.Parent:WaitForChild("WorldBuilder"))

------------------------------------------------------------------
-- CONFIG – change prices / names here!
------------------------------------------------------------------
local function fmt(n)
	local s = tostring(math.floor(n))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if out:sub(1, 1) == "," then
		out = out:sub(2)
	end
	return out
end

local CATALOG = {
	fmt = fmt,
	START_CASH = 1000,
	FLIGHT_PRICE = 100,
	MOON_PRICE = 2000,
	GS_PRICE = 500,
	HAIRCUT_PRICE = 25,
	HOUSE_PRICE = 50000,
	SHIP_PRICE = 250000,
	SALARY = 50, -- free cash every minute
	CARS = {
		{ id = "hatch", name = "City Hatch", price = 2000, speed = 55, color = Color3.fromRGB(70, 140, 230), style = "hatch" },
		{ id = "toro", name = "Toro Furioso V10", price = 25000, speed = 95, color = Color3.fromRGB(255, 200, 0), style = "super" },
		{ id = "veleno", name = "Toro Veleno Hyper", price = 75000, speed = 130, color = Color3.fromRGB(60, 200, 80), style = "super" },
	},
	JET = { id = "jet", name = "Private Jet", price = 25000, speed = 160 },
	-- Made-up football superstars (Roblox does not allow real athletes' names/faces)
	STARS = {
		{ name = "Leo Ferro", number = 19, role = "Teen wonderkid winger", skin = Color3.fromRGB(150, 100, 70),
			lines = { "Hey! Want a selfie? 📸", "I scored a banger yesterday! ⚽", "Keep practising, one day you'll play here!", "Nice haircut! 💈" } },
		{ name = "Rafi Montoya", number = 10, role = "Magic playmaker", skin = Color3.fromRGB(230, 185, 150),
			lines = { "Welcome to the stadium! 🏟", "Pass, move, pass! That's the secret.", "Sign your shirt? Of course! ✍" } },
		{ name = "Kai Silva", number = 9, role = "Goal machine striker", skin = Color3.fromRGB(190, 140, 100),
			lines = { "GOOOOL! 🙌", "Have you played Football 27 on GameStation? 🎮", "Follow me on Chirp! 🐦" } },
		-- Riyadh Falcons Arena stars (also made up)
		{ name = "Bruno Estrela", number = 7, role = "Legendary goal-scoring captain", skin = Color3.fromRGB(205, 160, 120), club = "riyadh",
			lines = { "What a GOAL! The Falcons fly high! 🦅", "Train hard every day — even at 40! 💪", "Welcome to Riyadh, my friend! ☕" } },
		{ name = "Zayd Qamar", number = 10, role = "Desert-speed playmaker", skin = Color3.fromRGB(190, 140, 100), club = "riyadh",
			lines = { "Ahlan wa sahlan! Welcome! 🌴", "Have you tried the dates at the souq? 😋", "Pass it to me, I'll find the goal! ⚽" } },
		{ name = "Nasir Falah", number = 1, role = "Flying goalkeeper", skin = Color3.fromRGB(150, 105, 75), club = "riyadh",
			lines = { "Nothing gets past the Falcon! 🧤", "Go up the Kingdom Centre — what a view! 🌉", "Selfie? Of course! 📸" } },
	},
	-- snack counters: shape = how the food looks (cone, cup, burger, hotdog, bowl, box, stick, slice, round)
	SNACKS = {
		home = {
			{ name = "Burger", emoji = "🍔", price = 15, shape = "burger", color = Color3.fromRGB(110, 60, 35) },
			{ name = "Ice Cream", emoji = "🍦", price = 8, shape = "cone", color = Color3.fromRGB(255, 190, 210) },
			{ name = "Lemon Soda", emoji = "🥤", price = 5, shape = "cup", color = Color3.fromRGB(250, 230, 80) },
		},
		spain = {
			{ name = "Churros", emoji = "🥖", price = 8, shape = "stick", color = Color3.fromRGB(200, 140, 70) },
			{ name = "Paella", emoji = "🥘", price = 18, shape = "bowl", color = Color3.fromRGB(240, 180, 40) },
			{ name = "Orange Juice", emoji = "🍊", price = 5, shape = "cup", color = Color3.fromRGB(255, 150, 30) },
		},
		delhi = {
			{ name = "Chole Kulche", emoji = "🍛", price = 9, shape = "bowl", color = Color3.fromRGB(190, 120, 50) },
			{ name = "Kulfi", emoji = "🍡", price = 5, shape = "stick", color = Color3.fromRGB(240, 222, 170) },
			{ name = "Nimbu Pani", emoji = "🍋", price = 3, shape = "cup", color = Color3.fromRGB(230, 240, 150) },
		},
		usa = {
			{ name = "Hot Dog", emoji = "🌭", price = 8, shape = "hotdog", color = Color3.fromRGB(190, 70, 50) },
			{ name = "Pizza Slice", emoji = "🍕", price = 10, shape = "slice", color = Color3.fromRGB(240, 170, 60) },
			{ name = "Pretzel", emoji = "🥨", price = 6, shape = "round", color = Color3.fromRGB(150, 90, 40) },
		},
		japan = {
			{ name = "Sushi", emoji = "🍣", price = 20, shape = "box", color = Color3.fromRGB(240, 120, 90) },
			{ name = "Ramen", emoji = "🍜", price = 15, shape = "bowl", color = Color3.fromRGB(230, 190, 120) },
			{ name = "Matcha Tea", emoji = "🍵", price = 6, shape = "cup", color = Color3.fromRGB(120, 180, 80) },
			{ name = "Takoyaki", emoji = "🐙", price = 8, shape = "round", color = Color3.fromRGB(196, 130, 70) },
			{ name = "Taiyaki", emoji = "🐟", price = 6, shape = "slice", color = Color3.fromRGB(200, 140, 60) },
		},
		france = {
			{ name = "Croissant", emoji = "🥐", price = 6, shape = "round", color = Color3.fromRGB(220, 160, 70) },
			{ name = "Crêpe", emoji = "🥞", price = 10, shape = "slice", color = Color3.fromRGB(235, 195, 120) },
			{ name = "Macarons", emoji = "🍬", price = 12, shape = "round", color = Color3.fromRGB(240, 160, 200) },
		},
		dubai = {
			{ name = "Shawarma", emoji = "🌯", price = 12, shape = "hotdog", color = Color3.fromRGB(180, 120, 70) },
			{ name = "Dates", emoji = "🌴", price = 8, shape = "round", color = Color3.fromRGB(110, 60, 30) },
			{ name = "Mint Lemonade", emoji = "🍋", price = 7, shape = "cup", color = Color3.fromRGB(170, 230, 120) },
		},
		-- 🍽️ sit-down Arabian restaurant in Dubai (Desert Rose on the beach + Cloud 122 in the Burj): order from the table
		dubaidine = {
			{ name = "Chicken Shawarma Plate", emoji = "🌯", price = 14, shape = "hotdog", color = Color3.fromRGB(190, 130, 70) },
			{ name = "Lamb Biryani", emoji = "🍛", price = 18, shape = "bowl", color = Color3.fromRGB(235, 170, 60) },
			{ name = "Chicken Machboos", emoji = "🍗", price = 18, shape = "bowl", color = Color3.fromRGB(205, 130, 55) },
			{ name = "Mixed Grill Kebabs", emoji = "🍢", price = 20, shape = "stick", color = Color3.fromRGB(150, 75, 40) },
			{ name = "Hummus & Warm Bread", emoji = "🫓", price = 9, shape = "bowl", color = Color3.fromRGB(230, 205, 150) },
			{ name = "Falafel Wrap", emoji = "🧆", price = 8, shape = "hotdog", color = Color3.fromRGB(120, 140, 60) },
			{ name = "Luqaimat (sweet dumplings)", emoji = "🍯", price = 7, shape = "round", color = Color3.fromRGB(215, 150, 50) },
			{ name = "Kunafa", emoji = "🧀", price = 9, shape = "slice", color = Color3.fromRGB(235, 140, 40) },
			{ name = "Karak Chai", emoji = "☕", price = 4, shape = "cup", color = Color3.fromRGB(200, 150, 100) },
			{ name = "Mint Lemonade", emoji = "🍋", price = 6, shape = "cup", color = Color3.fromRGB(170, 230, 120) },
		},
		-- 🐪 Desert Safari BBQ dinner (Dubai)
		safari = {
			{ name = "Arabic BBQ Grill", emoji = "🍢", price = 18, shape = "stick", color = Color3.fromRGB(150, 75, 40) },
			{ name = "Lamb Ouzi with rice", emoji = "🍖", price = 20, shape = "bowl", color = Color3.fromRGB(215, 160, 80) },
			{ name = "Chicken Machboos", emoji = "🍗", price = 16, shape = "bowl", color = Color3.fromRGB(205, 130, 55) },
			{ name = "Hummus & Bread", emoji = "🫓", price = 7, shape = "bowl", color = Color3.fromRGB(230, 205, 150) },
			{ name = "Luqaimat", emoji = "🍯", price = 6, shape = "round", color = Color3.fromRGB(215, 150, 50) },
			{ name = "Gahwa (Arabic coffee) & dates", emoji = "☕", price = 4, shape = "cup", color = Color3.fromRGB(190, 150, 80) },
			{ name = "Camel Milk", emoji = "🥛", price = 5, shape = "cup", color = Color3.fromRGB(250, 248, 240) },
		},
		-- 🌍 World Village food stalls (Dubai)
		worldvillage = {
			{ name = "Turkish Ice Cream", emoji = "🍦", price = 7, shape = "cone", color = Color3.fromRGB(250, 245, 235) },
			{ name = "Chimney Cake", emoji = "🥐", price = 8, shape = "stick", color = Color3.fromRGB(200, 140, 70) },
			{ name = "Pani Puri", emoji = "🥟", price = 6, shape = "round", color = Color3.fromRGB(220, 170, 90) },
			{ name = "Loukoumades", emoji = "🍩", price = 7, shape = "round", color = Color3.fromRGB(215, 150, 50) },
			{ name = "Bubble Tea", emoji = "🧋", price = 6, shape = "cup", color = Color3.fromRGB(200, 160, 120) },
		},
		-- ☕ the Mirror Café next to Khan el-Khalili in Cairo
		najdi = {
			{ name = "Chicken Kabsa", emoji = "🍛", price = 9, shape = "bowl", color = Color3.fromRGB(220, 150, 60) },
			{ name = "Lamb Mandi", emoji = "🍖", price = 12, shape = "bowl", color = Color3.fromRGB(200, 140, 80) },
			{ name = "Jareesh (cracked wheat)", emoji = "🥣", price = 6, shape = "bowl", color = Color3.fromRGB(230, 215, 170) },
			{ name = "Margoog stew", emoji = "🍲", price = 7, shape = "bowl", color = Color3.fromRGB(190, 110, 60) },
			{ name = "Mutabbaq", emoji = "🥟", price = 5, shape = "slice", color = Color3.fromRGB(220, 170, 90) },
			{ name = "Saleeg (creamy rice)", emoji = "🍚", price = 7, shape = "bowl", color = Color3.fromRGB(245, 240, 225) },
			{ name = "Masabeeb pancakes", emoji = "🥞", price = 5, shape = "round", color = Color3.fromRGB(210, 150, 70) },
			{ name = "Saudi Coffee & Dates", emoji = "☕", price = 3, shape = "cup", color = Color3.fromRGB(200, 170, 90) },
			{ name = "Kleija cookies", emoji = "🍪", price = 3, shape = "round", color = Color3.fromRGB(180, 120, 60) },
			{ name = "Sobia (sweet drink)", emoji = "🥤", price = 3, shape = "cup", color = Color3.fromRGB(240, 200, 170) },
		},
		tapas = {
			{ name = "Patatas Bravas", emoji = "🥔", price = 5, shape = "bowl", color = Color3.fromRGB(230, 150, 60) },
			{ name = "Pa amb Tomàquet (tomato bread)", emoji = "🍅", price = 4, shape = "slice", color = Color3.fromRGB(220, 90, 60) },
			{ name = "Seafood Paella", emoji = "🥘", price = 14, shape = "round", color = Color3.fromRGB(240, 190, 60) },
			{ name = "Tortilla Española", emoji = "🍳", price = 6, shape = "slice", color = Color3.fromRGB(245, 210, 110) },
			{ name = "Ham Croquetas", emoji = "🧆", price = 5, shape = "round", color = Color3.fromRGB(200, 140, 70) },
			{ name = "Gazpacho", emoji = "🥣", price = 5, shape = "bowl", color = Color3.fromRGB(210, 70, 50) },
			{ name = "Churros con Chocolate", emoji = "🍫", price = 6, shape = "cup", color = Color3.fromRGB(110, 60, 35) },
			{ name = "Crema Catalana", emoji = "🍮", price = 6, shape = "round", color = Color3.fromRGB(240, 200, 110) },
			{ name = "Fresh Orange Juice", emoji = "🍊", price = 3, shape = "cup", color = Color3.fromRGB(250, 160, 40) },
			{ name = "Horchata", emoji = "🥛", price = 3, shape = "cup", color = Color3.fromRGB(245, 240, 225) },
		},
		cairocafe = {
			{ name = "Mint Tea", emoji = "🍵", price = 3, shape = "cup", color = Color3.fromRGB(140, 180, 90) },
			{ name = "Koshari", emoji = "🍲", price = 9, shape = "bowl", color = Color3.fromRGB(190, 90, 50) },
			{ name = "Ful Medames", emoji = "🫘", price = 6, shape = "bowl", color = Color3.fromRGB(140, 95, 55) },
			{ name = "Ta'ameya (falafel)", emoji = "🧆", price = 6, shape = "round", color = Color3.fromRGB(110, 140, 60) },
			{ name = "Feteer (flaky pie)", emoji = "🥧", price = 10, shape = "slice", color = Color3.fromRGB(230, 190, 110) },
			{ name = "Basbousa", emoji = "🍰", price = 5, shape = "slice", color = Color3.fromRGB(220, 160, 70) },
			{ name = "Sugarcane Juice", emoji = "🥤", price = 3, shape = "cup", color = Color3.fromRGB(190, 210, 120) },
			{ name = "Karkadeh (hibiscus)", emoji = "🌺", price = 3, shape = "cup", color = Color3.fromRGB(170, 20, 60) },
		},
		brazil = {
			{ name = "Açaí Bowl", emoji = "🫐", price = 14, shape = "bowl", color = Color3.fromRGB(90, 30, 90) },
			{ name = "Coconut Water", emoji = "🥥", price = 6, shape = "cup", color = Color3.fromRGB(240, 240, 225) },
			{ name = "Cheese Bread", emoji = "🧀", price = 8, shape = "round", color = Color3.fromRGB(240, 210, 130) },
		},
		london = {
			{ name = "Fish & Chips", emoji = "🐟", price = 15, shape = "box", color = Color3.fromRGB(245, 245, 240) },
			{ name = "Tea & Scones", emoji = "🫖", price = 9, shape = "cup", color = Color3.fromRGB(150, 100, 60) },
			{ name = "Meat Pie", emoji = "🥧", price = 11, shape = "slice", color = Color3.fromRGB(190, 130, 60) },
		},
		egypt = {
			{ name = "Falafel", emoji = "🧆", price = 7, shape = "box", color = Color3.fromRGB(110, 140, 60) },
			{ name = "Koshari", emoji = "🍲", price = 10, shape = "bowl", color = Color3.fromRGB(190, 90, 50) },
			{ name = "Hibiscus Drink", emoji = "🌺", price = 5, shape = "cup", color = Color3.fromRGB(170, 20, 60) },
		},
		india = {
			{ name = "Samosa", emoji = "🥟", price = 5, shape = "round", color = Color3.fromRGB(210, 150, 70) },
			{ name = "Masala Chai", emoji = "☕", price = 3, shape = "cup", color = Color3.fromRGB(190, 140, 90) },
			{ name = "Mango Lassi", emoji = "🥭", price = 6, shape = "cup", color = Color3.fromRGB(255, 190, 50) },
		},
		space = {
			{ name = "Astronaut Ice Cream", emoji = "🍨", price = 25, shape = "box", color = Color3.fromRGB(240, 200, 220) },
			{ name = "Space Juice", emoji = "🧃", price = 15, shape = "cup", color = Color3.fromRGB(120, 200, 255) },
			{ name = "Moon Pie", emoji = "🌕", price = 20, shape = "round", color = Color3.fromRGB(200, 200, 190) },
		},
		china = {
			{ name = "Dumplings", emoji = "🥟", price = 8, shape = "round", color = Color3.fromRGB(245, 235, 215) },
			{ name = "Noodles", emoji = "🍜", price = 10, shape = "bowl", color = Color3.fromRGB(235, 200, 120) },
			{ name = "Jasmine Tea", emoji = "🍵", price = 4, shape = "cup", color = Color3.fromRGB(200, 210, 130) },
		},
		singapore = {
			{ name = "Chicken Rice", emoji = "🍗", price = 9, shape = "bowl", color = Color3.fromRGB(245, 230, 190) },
			{ name = "Laksa", emoji = "🍜", price = 10, shape = "bowl", color = Color3.fromRGB(230, 140, 60) },
			{ name = "Kaya Toast", emoji = "🍞", price = 5, shape = "slice", color = Color3.fromRGB(220, 170, 90) },
		},
		korea = {
			{ name = "Tteokbokki", emoji = "🌶️", price = 6, shape = "bowl", color = Color3.fromRGB(210, 50, 35) },
			{ name = "Hotteok", emoji = "🥞", price = 3, shape = "round", color = Color3.fromRGB(200, 140, 60) },
			{ name = "Kimbap", emoji = "🍙", price = 5, shape = "box", color = Color3.fromRGB(40, 56, 40) },
			{ name = "Korean Fried Chicken", emoji = "🍗", price = 10, shape = "box", color = Color3.fromRGB(190, 110, 40) },
		},
		italy = {
			{ name = "Pizza", emoji = "🍕", price = 7, shape = "slice", color = Color3.fromRGB(235, 170, 80) },
			{ name = "Gelato", emoji = "🍨", price = 4, shape = "cone", color = Color3.fromRGB(240, 200, 210) },
			{ name = "Spaghetti Carbonara", emoji = "🍝", price = 10, shape = "bowl", color = Color3.fromRGB(240, 210, 140) },
		},
		mexico = {
			{ name = "Tacos al Pastor", emoji = "🌮", price = 8, shape = "slice", color = Color3.fromRGB(220, 160, 80) },
			{ name = "Elote", emoji = "🌽", price = 4, shape = "stick", color = Color3.fromRGB(245, 210, 80) },
			{ name = "Churros con Chocolate", emoji = "🍫", price = 5, shape = "stick", color = Color3.fromRGB(200, 140, 70) },
		},
		kenya = {
			{ name = "Nyama Choma", emoji = "🍖", price = 12, shape = "bowl", color = Color3.fromRGB(150, 80, 40) },
			{ name = "Mandazi", emoji = "🍩", price = 4, shape = "round", color = Color3.fromRGB(220, 170, 90) },
			{ name = "Kenyan Chai", emoji = "☕", price = 3, shape = "cup", color = Color3.fromRGB(200, 150, 100) },
		},
		thailand = {
			{ name = "Pad Thai", emoji = "🍜", price = 9, shape = "bowl", color = Color3.fromRGB(230, 170, 90) },
			{ name = "Mango Sticky Rice", emoji = "🥭", price = 7, shape = "bowl", color = Color3.fromRGB(250, 200, 60) },
			{ name = "Thai Iced Tea", emoji = "🧋", price = 4, shape = "cup", color = Color3.fromRGB(230, 130, 60) },
		},
		australia = {
			{ name = "Meat Pie", emoji = "🥧", price = 9, shape = "slice", color = Color3.fromRGB(200, 140, 60) },
			{ name = "Lamington", emoji = "🍰", price = 6, shape = "box", color = Color3.fromRGB(120, 70, 40) },
			{ name = "Pavlova", emoji = "🍓", price = 8, shape = "round", color = Color3.fromRGB(250, 245, 240) },
		},
		saudi = {
			{ name = "Kabsa", emoji = "🍛", price = 16, shape = "bowl", color = Color3.fromRGB(215, 150, 60) },
			{ name = "Arabic Coffee", emoji = "☕", price = 5, shape = "cup", color = Color3.fromRGB(190, 150, 80) },
			{ name = "Medjool Dates", emoji = "🌴", price = 8, shape = "round", color = Color3.fromRGB(100, 55, 25) },
		},
		amazon = {
			{ name = "Açaí Bowl", emoji = "🫐", price = 12, shape = "bowl", color = Color3.fromRGB(80, 25, 80) },
			{ name = "Guaraná Soda", emoji = "🥤", price = 5, shape = "cup", color = Color3.fromRGB(60, 160, 60) },
			{ name = "Tapioca Crêpe", emoji = "🌮", price = 9, shape = "slice", color = Color3.fromRGB(245, 240, 225) },
		},
		zoo = {
			{ name = "Popcorn", emoji = "🍿", price = 6, shape = "box", color = Color3.fromRGB(220, 40, 40) },
			{ name = "Fruit Cup", emoji = "🍓", price = 7, shape = "bowl", color = Color3.fromRGB(230, 70, 90) },
			{ name = "Slushie", emoji = "🧊", price = 5, shape = "cup", color = Color3.fromRGB(60, 160, 255) },
		},
	},
	HAIR_COLORS = {
		Black = Color3.fromRGB(25, 20, 20), Brown = Color3.fromRGB(95, 60, 35), Blonde = Color3.fromRGB(240, 210, 110),
		Ginger = Color3.fromRGB(200, 90, 40), Blue = Color3.fromRGB(50, 120, 255), Pink = Color3.fromRGB(255, 110, 190),
		Green = Color3.fromRGB(60, 210, 90), White = Color3.fromRGB(240, 240, 240),
	},
	VIDEO_TOPICS = { "Gaming 🎮", "Vlog 📹", "Football ⚽", "Travel ✈", "Haircut Tutorial ✂", "Car Review 🏎", "Space 🚀", "Pet Vlog 🐶" },
	PETS = {
		{ id = "dog", name = "Puppy", price = 1000, color = Color3.fromRGB(190, 130, 70) },
		{ id = "cat", name = "Kitty", price = 1000, color = Color3.fromRGB(240, 150, 60) },
		{ id = "bunny", name = "Bunny", price = 2500, color = Color3.fromRGB(245, 245, 250) },
		{ id = "dragon", name = "Baby Dragon", price = 20000, color = Color3.fromRGB(70, 190, 90), float = true },
		{ id = "unicorn", name = "Rainbow Unicorn", price = 50000, color = Color3.fromRGB(255, 255, 255), float = true },
	},
	OUTFITS = {
		{ id = "default", name = "My Normal Avatar", price = 0 },
		{ id = "kit", name = "Football Kit", price = 300, shirt = Color3.fromRGB(0, 77, 152), pants = Color3.fromRGB(165, 0, 68) },
		{ id = "summer", name = "Summer Vibes", price = 500, shirt = Color3.fromRGB(255, 210, 50), pants = Color3.fromRGB(90, 170, 255) },
		{ id = "street", name = "Streetwear Drip", price = 800, shirt = Color3.fromRGB(220, 40, 50), pants = Color3.fromRGB(25, 25, 30) },
		{ id = "pilot", name = "Pilot Uniform", price = 1500, shirt = Color3.fromRGB(245, 245, 250), pants = Color3.fromRGB(20, 30, 70) },
		{ id = "astro", name = "Astronaut Suit", price = 5000, shirt = Color3.fromRGB(250, 250, 250), pants = Color3.fromRGB(230, 230, 235) },
		{ id = "suit", name = "Billionaire Suit", price = 10000, shirt = Color3.fromRGB(20, 20, 25), pants = Color3.fromRGB(15, 15, 18) },
		-- 🛂 passport rewards (not for sale: complete that many cities' passport pages)
		{ id = "explorer", name = "World Explorer 🧭", price = 0, passport = 3, shirt = Color3.fromRGB(196, 165, 112), pants = Color3.fromRGB(88, 84, 58) },
		{ id = "globetrotter", name = "Globetrotter Jacket 🌍", price = 0, passport = 6, shirt = Color3.fromRGB(28, 112, 196), pants = Color3.fromRGB(236, 226, 200) },
	},
	ACCESSORIES = {
		{ id = "cap", name = "Cool Cap 🧢", price = 300 },
		{ id = "shades", name = "Sunglasses 😎", price = 500 },
		{ id = "chain", name = "Gold Chain 📿", price = 2000 },
		{ id = "crown", name = "Royal Crown 👑", price = 25000 },
	},
	PENALTY_WIN = 1500,
}
CATALOG.HAIRSTYLES = WB.HAIRSTYLES
-- the food menus are shared with the players' screens (the restaurant menu shows them)
pcall(function()
	local HS = game:GetService("HttpService")
	for id, list in pairs(CATALOG.SNACKS) do
		local t = {}
		for i, sn in ipairs(list) do
			t[i] = { sn.name, sn.emoji, sn.price }
		end
		workspace:SetAttribute("Menu_" .. id, HS:JSONEncode(t))
	end
end)
local petById, outfitById, accById = {}, {}, {}
for _, p in ipairs(CATALOG.PETS) do
	petById[p.id] = p
end
for _, o in ipairs(CATALOG.OUTFITS) do
	outfitById[o.id] = o
end
for _, a in ipairs(CATALOG.ACCESSORIES) do
	accById[a.id] = a
end

local petsFolder = Instance.new("Folder")
petsFolder.Name = "Pets"
petsFolder.Parent = workspace
local carById = {}
for _, c in ipairs(CATALOG.CARS) do
	carById[c.id] = c
end
local starByName = {}
for _, s in ipairs(CATALOG.STARS) do
	starByName[s.name] = s
end

------------------------------------------------------------------
-- Prompt hookup (must be ready before the world is built)
------------------------------------------------------------------
local promptHandlers = {}
local hooked = {}
local Data, Session = {}, {}

local function hookPrompt(pp)
	if hooked[pp] then
		return
	end
	hooked[pp] = true
	pp.Triggered:Connect(function(plr)
		local h = promptHandlers[pp:GetAttribute("Action")]
		if h and Data[plr] then
			h(plr, pp:GetAttribute("Arg"), pp)
		end
	end)
	pp.Destroying:Connect(function()
		hooked[pp] = nil
	end)
end
CollectionService:GetInstanceAddedSignal("ActionPrompt"):Connect(hookPrompt)

-- ⚡ build the world in the background: as soon as the first city stands, players can come in and play,
-- and the other cities are finished around them (a few seconds instead of a long wait)
task.spawn(function()
	local ok, err = pcall(WB.build, CATALOG)
	if not ok then
		warn("[GameServer] world build: " .. tostring(err))
		WB.built = true
	end
end)
do
	local t0 = os.clock()
	while not WB.homeReady and not WB.built and os.clock() - t0 < 300 do
		task.wait()
	end
end
for _, pp in ipairs(CollectionService:GetTagged("ActionPrompt")) do
	hookPrompt(pp)
end

------------------------------------------------------------------
-- Data saving
------------------------------------------------------------------
local store
pcall(function()
	store = DataStoreService:GetDataStore("WorldHopperLife_v1")
end)

local function defaults()
	return {
		cash = CATALOG.START_CASH, cars = {}, jet = false, ship = false, house = false, gs = false,
		hair = "Default", hairColor = "Brown",
		channel = "", subs = 0, totalViews = 0, videos = 0,
		followers = 0, autographs = {}, collectorBonus = false, footballWins = 0, haircutsDone = 0,
		pets = {}, pet = "", outfits = { "default" }, outfit = "default", accs = {}, accOn = {},
		pilotFlights = 0, trainings = 0, penaltyWins = 0,
		xp = 0, streak = 0, lastDaily = 0, bestRace = 0, races = 0, snacks = {}, moonRocks = 0, amazonTours = 0, boatRide = false, schools = {}, academy = false, bestDrill = 0, parasails = 0, jetski = false, bkDelivery = false, passport = {}, giraffeFed = false, xochiBest = 0, xochiRace = false, romeCoins = {}, treviWish = false, clawWins = 0, seoulPhoto = false, hoopsBest = 0, omikuji = 0, emaWish = false, syPhoto = false, syEcho = false, syFeed = false, dlPhoto = false, dlFood = {}, klFood = {}, klTalk = {}, camelRide = false, quizStars = {}, lastGrade = 1, gold = 0, goldCost = 0, bestCatch = 0,
		homeCity = "home", -- the city you start in when you join (pick it in 📱 Travel)
		stamps = {}, badges = {}, daily = {}, -- 🛂 World Passport stamps / city badges, today's challenges
	}
end

local function loadData(plr)
	local d = defaults()
	if store then
		local ok, saved = pcall(function()
			return store:GetAsync("p_" .. plr.UserId)
		end)
		if ok and type(saved) == "table" then
			for k, v in pairs(saved) do
				d[k] = v
			end
		elseif not ok then
			warn("Data load failed (enable Studio API access to save): ", saved)
		end
	end
	return d
end

local function saveData(plr)
	local d = Data[plr]
	if not (store and d) then
		return
	end
	pcall(function()
		store:SetAsync("p_" .. plr.UserId, d)
	end)
end

------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------
------------------------------------------------------------------
-- Levels, XP and titles
------------------------------------------------------------------
local TITLES = {
	{ 1, "🌱 Newbie" }, { 3, "⭐ Rookie" }, { 5, "🎬 Creator" }, { 8, "📸 Influencer" }, { 12, "💎 Celebrity" },
	{ 16, "💰 Millionaire" }, { 20, "🛩 Jet Setter" }, { 25, "👑 Billionaire" }, { 30, "🌍 World Legend" },
}
local DAILY_REWARDS = { 500, 1000, 1500, 2500, 4000, 6000, 10000 }

-- returns level, xp into this level, xp needed for next level
local function levelInfo(xp)
	xp = xp or 0
	local lvl, need = 1, 100
	while xp >= need and lvl < 100 do
		xp -= need
		lvl += 1
		need = 100 + (lvl - 1) * 60
	end
	return lvl, xp, need
end

local function titleFor(level)
	local t = TITLES[1][2]
	for _, e in ipairs(TITLES) do
		if level >= e[1] then
			t = e[2]
		end
	end
	return t
end

local function today()
	return math.floor(os.time() / 86400)
end

local function dailyDay(d)
	local nextStreak = (d.lastDaily == today() - 1) and (d.streak + 1) or 1
	return ((nextStreak - 1) % 7) + 1
end

-- name + level + title floating above every player's head (everyone can see it)
local function updateNameTag(plr)
	local d = Data[plr]
	local char = plr.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not (d and hrp) then
		return
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end
	local lvl = levelInfo(d.xp)
	local bb = hrp:FindFirstChild("NameTag")
	if not bb then
		bb = Instance.new("BillboardGui")
		bb.Name = "NameTag"
		bb.Size = UDim2.fromOffset(220, 58)
		bb.StudsOffset = Vector3.new(0, 4.2, 0)
		bb.MaxDistance = 120
		bb.LightInfluence = 0
		local title = Instance.new("TextLabel")
		title.Name = "Title"
		title.Size = UDim2.new(1, 0, 0.45, 0)
		title.BackgroundTransparency = 1
		title.Font = Enum.Font.FredokaOne
		title.TextScaled = true
		title.TextStrokeTransparency = 0.2
		title.Parent = bb
		local name = Instance.new("TextLabel")
		name.Name = "PlayerName"
		name.Position = UDim2.new(0, 0, 0.45, 0)
		name.Size = UDim2.new(1, 0, 0.55, 0)
		name.BackgroundTransparency = 1
		name.Font = Enum.Font.FredokaOne
		name.TextScaled = true
		name.TextColor3 = Color3.new(1, 1, 1)
		name.TextStrokeTransparency = 0.2
		name.Parent = bb
		bb.Parent = hrp
	end
	local colors = { Color3.fromRGB(180, 230, 180), Color3.fromRGB(255, 230, 120), Color3.fromRGB(255, 170, 80), Color3.fromRGB(255, 110, 200), Color3.fromRGB(120, 220, 255) }
	bb.Title.Text = titleFor(lvl)
	bb.Title.TextColor3 = colors[math.clamp(math.floor(lvl / 6) + 1, 1, #colors)]
	bb.PlayerName.Text = plr.DisplayName .. "  ·  Lv " .. lvl
end

local function notify(plr, text, kind)
	ClientRE:FireClient(plr, "notify", text, kind)
end

local function sendState(plr)
	local d, s = Data[plr], Session[plr]
	if not d then
		return
	end
	local ls = plr:FindFirstChild("leaderstats")
	if ls then
		ls.Cash.Value = d.cash
		ls.Followers.Value = d.followers
		ls.Level.Value = (levelInfo(d.xp))
	end
	local lvl, into, need = levelInfo(d.xp)
	ClientRE:FireClient(plr, "state", {
		cash = d.cash, cars = d.cars, jet = d.jet, ship = d.ship, house = d.house, gs = d.gs,
		hair = d.hair, hairColor = d.hairColor, channel = d.channel, subs = d.subs,
		totalViews = d.totalViews, videos = d.videos, followers = d.followers,
		autographs = d.autographs, footballWins = d.footballWins, haircutsDone = d.haircutsDone,
		pets = d.pets, pet = d.pet, outfits = d.outfits, outfit = d.outfit, accs = d.accs, accOn = d.accOn,
		pilotFlights = d.pilotFlights, trainings = d.trainings, penaltyWins = d.penaltyWins,
		zone = s and s.zone or "home", astro = s and s.astro or false,
		level = lvl, xpInto = into, xpNeed = need, title = titleFor(lvl),
		streak = d.streak, dailyReady = s and s.dailyReady or false, dailyDay = dailyDay(d),
		bestRace = d.bestRace, races = d.races, racing = s and s.race ~= nil or false,
		homeCity = d.homeCity or "home",
		stamps = d.stamps, badges = d.badges, daily = d.daily,
	})
end

local function addCash(plr, n)
	local d = Data[plr]
	d.cash = math.max(0, math.floor(d.cash + n))
	sendState(plr)
end

local function trySpend(plr, cost)
	local d = Data[plr]
	if d.cash < cost then
		notify(plr, "💸 Not enough cash! You need $" .. fmt(cost) .. " (you have $" .. fmt(d.cash) .. ")", "bad")
		return false
	end
	d.cash -= cost
	sendState(plr)
	return true
end

local function addXP(plr, n, why)
	local d = Data[plr]
	if not d or not n or n <= 0 then
		return
	end
	n = math.floor(n)
	local before = levelInfo(d.xp)
	d.xp += n
	local after = levelInfo(d.xp)
	ClientRE:FireClient(plr, "xp", n, why)
	if after > before then
		local bonus = 0
		for l = before + 1, after do
			bonus += l * 100
		end
		d.cash += bonus
		local oldTitle, newTitle = titleFor(before), titleFor(after)
		ClientRE:FireClient(plr, "levelUp", after, newTitle, bonus)
		if newTitle ~= oldTitle then
			for _, other in ipairs(Players:GetPlayers()) do
				if other ~= plr then
					notify(other, "🎉 " .. plr.DisplayName .. " is now a " .. newTitle .. "!")
				end
			end
		end
		updateNameTag(plr)
	end
	sendState(plr)
end

local function getRoot(plr)
	local c = plr.Character
	return c and c:FindFirstChild("HumanoidRootPart"), c and c:FindFirstChildOfClass("Humanoid")
end

local finishArrival
-- 👨‍🚀 astronaut mode: everyone in space wears a helmet with a gold visor and a life-support backpack
local function spaceGear(plr, on, full)
	local char = plr.Character
	if not char then
		return
	end
	local old = char:FindFirstChild("SpaceGear")
	if old then
		old:Destroy()
	end
	local head = char:FindFirstChild("Head")
	local torso = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")
	if not (on and head and torso) then
		return
	end
	local gear = Instance.new("Folder")
	gear.Name = "SpaceGear"
	local function part(parentPart, size, offset, color, mat, shape, trans)
		local p = Instance.new("Part")
		p.Size = size
		p.Color = color
		p.Material = mat
		p.Shape = shape or Enum.PartType.Block
		p.Transparency = trans or 0
		p.CanCollide, p.CanQuery, p.CanTouch, p.Massless = false, false, false, true
		p.CFrame = parentPart.CFrame * offset
		local w = Instance.new("WeldConstraint")
		w.Part0, w.Part1 = parentPart, p
		w.Parent = p
		p.Parent = gear
		return p
	end
	part(head, Vector3.new(2.7, 2.7, 2.7), CFrame.new(0, 0.15, 0), Color3.fromRGB(245, 245, 248), Enum.Material.SmoothPlastic, Enum.PartType.Ball, 0.55)
	part(head, Vector3.new(1.9, 1.3, 0.3), CFrame.new(0, 0.15, -1.2), Color3.fromRGB(230, 175, 60), Enum.Material.Glass, Enum.PartType.Block, 0.25)
	part(head, Vector3.new(2.9, 0.4, 2.9), CFrame.new(0, -1.1, 0), Color3.fromRGB(200, 200, 205), Enum.Material.Metal, Enum.PartType.Cylinder, 0).CFrame = head.CFrame * CFrame.new(0, -1.1, 0) * CFrame.Angles(0, 0, math.rad(90))
	part(torso, Vector3.new(2.2, 2.6, 1.2), CFrame.new(0, 0.1, 1.2), Color3.fromRGB(240, 240, 242), Enum.Material.SmoothPlastic)
	part(torso, Vector3.new(0.5, 0.5, 0.3), CFrame.new(-0.6, 0.8, 1.85), Color3.fromRGB(220, 40, 40), Enum.Material.Neon)
	part(torso, Vector3.new(0.5, 0.5, 0.3), CFrame.new(0.6, 0.8, 1.85), Color3.fromRGB(40, 200, 90), Enum.Material.Neon)
	if full then
		-- the full suit: chest control box, mission patch, chunky gloves and moon boots, orange stripes
		local suitWhite, grey, orange = Color3.fromRGB(242, 242, 245), Color3.fromRGB(150, 150, 158), Color3.fromRGB(240, 120, 30)
		part(torso, Vector3.new(1.3, 0.8, 0.4), CFrame.new(0, -0.2, -0.75), grey, Enum.Material.Metal)
		part(torso, Vector3.new(0.25, 0.25, 0.1), CFrame.new(-0.35, -0.2, -0.98), Color3.fromRGB(60, 160, 255), Enum.Material.Neon)
		part(torso, Vector3.new(0.25, 0.25, 0.1), CFrame.new(0.35, -0.2, -0.98), Color3.fromRGB(255, 70, 70), Enum.Material.Neon)
		-- made-up "WH SPACE" mission patch on the chest
		local patch = part(torso, Vector3.new(0.7, 0.7, 0.1), CFrame.new(-0.55, 0.55, -0.6), Color3.fromRGB(20, 40, 120), Enum.Material.SmoothPlastic)
		local sg = Instance.new("SurfaceGui")
		sg.Face = Enum.NormalId.Front
		sg.CanvasSize = Vector2.new(100, 100)
		local t = Instance.new("TextLabel")
		t.Size = UDim2.fromScale(1, 1)
		t.BackgroundTransparency = 1
		t.Text = "🚀\nWH"
		t.TextScaled = true
		t.TextColor3 = Color3.new(1, 1, 1)
		t.Font = Enum.Font.GothamBlack
		t.Parent = sg
		sg.Parent = patch
		local function cover(name, alt, grow, color, mat)
			local limb = char:FindFirstChild(name) or (alt and char:FindFirstChild(alt))
			if limb and limb:IsA("BasePart") then
				part(limb, limb.Size + grow, CFrame.new(), color, mat or Enum.Material.Fabric)
			end
		end
		for _, side in ipairs({ "Left", "Right" }) do
			cover(side .. "Hand", nil, Vector3.new(0.35, 0.3, 0.35), grey, Enum.Material.Fabric)
			cover(side .. "Foot", nil, Vector3.new(0.4, 0.5, 0.5), grey, Enum.Material.Fabric)
			cover(side .. "LowerArm", nil, Vector3.new(0.12, -0.3, 0.12), suitWhite)
			local up = char:FindFirstChild(side .. "UpperArm") or char:FindFirstChild(side .. " Arm")
			if up then
				part(up, Vector3.new(up.Size.X + 0.14, 0.3, up.Size.Z + 0.14), CFrame.new(0, up.Size.Y * 0.2, 0), orange, Enum.Material.Fabric)
			end
			local leg = char:FindFirstChild(side .. "LowerLeg") or char:FindFirstChild(side .. " Leg")
			if leg then
				part(leg, Vector3.new(leg.Size.X + 0.16, leg.Size.Y * 0.45, leg.Size.Z + 0.16), CFrame.new(0, -leg.Size.Y * 0.28, 0), grey, Enum.Material.Fabric)
			end
		end
	end
	gear.Parent = char
end
-- astronaut mode on: white suit colours (used by applyLook instead of the outfit)
local ASTRO_SUIT = { shirt = Color3.fromRGB(240, 240, 243), pants = Color3.fromRGB(232, 232, 236) }

local function setZone(plr, id)
	Session[plr].zone = id
	plr:SetAttribute("Zone", id)
	plr:SetAttribute("Planet", id == "space" and "moon" or nil)
	local astro = Session[plr].astro == true
	pcall(spaceGear, plr, id == "space" or astro, astro)
	sendState(plr)
end

local function filterText(plr, text)
	local ok, result = pcall(function()
		local r = TextService:FilterStringAsync(text, plr.UserId, Enum.TextFilterContext.PublicChat)
		return r:GetNonChatStringForBroadcastAsync()
	end)
	if ok then
		return result
	end
	return nil
end

local function teleport(plr, cf)
	local root, hum = getRoot(plr)
	if not root then
		return
	end
	if hum and hum.SeatPart then
		hum.Sit = false
		task.wait(0.15)
	end
	pcall(function()
		plr:RequestStreamAroundAsync(cf.Position)
	end)
	if plr.Character then
		plr.Character:PivotTo(cf)
	end
end

------------------------------------------------------------------
-- Chirp (social media)
------------------------------------------------------------------
local posts = {}
local nextPostId = 0

local function publicPost(p)
	return { id = p.id, author = p.author, text = p.text, likes = p.likes, place = p.place }
end

local function updateBoard()
	if not WB.chirpBoard then
		return
	end
	local lines = { "🐦 CHIRP — Latest posts" }
	for i = 1, math.min(5, #posts) do
		local p = posts[i]
		table.insert(lines, "@" .. p.author .. ": " .. p.text .. "  ❤" .. p.likes)
	end
	WB.chirpBoard.Text = table.concat(lines, "\n")
end

local function createPost(plr, text)
	local d, s = Data[plr], Session[plr]
	nextPostId += 1
	local zone = WB.zones[s.zone]
	local p = { id = nextPostId, author = plr.DisplayName, authorId = plr.UserId, text = text, likes = 0, likedBy = {}, place = zone and zone.name or "" }
	table.insert(posts, 1, p)
	while #posts > 30 do
		table.remove(posts)
	end
	ClientRE:FireAllClients("newPost", publicPost(p))
	updateBoard()
	-- fans react after a moment
	task.delay(2, function()
		if not Data[plr] then
			return
		end
		local likes = math.random(1, 6) + math.floor(d.followers * (math.random(5, 20) / 100))
		if d.pet ~= "" then
			likes = math.floor(likes * 1.5) -- everyone loves pets
		end
		local newFollowers = math.random(0, 3) + math.floor(likes * 0.1)
		p.likes += likes
		d.followers += newFollowers
		ClientRE:FireAllClients("postUpdate", p.id, p.likes)
		updateBoard()
		notify(plr, "❤ Your post got " .. fmt(likes) .. " likes and +" .. newFollowers .. " followers!", "good")
		sendState(plr)
	end)
end

------------------------------------------------------------------
-- Vehicles
------------------------------------------------------------------
local function setupVehicle(model, maxSpeed, flying, owner)
	local root = model.PrimaryPart
	local seat = model:FindFirstChild("DriverSeat")
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") and p ~= root then
			local w = Instance.new("WeldConstraint")
			w.Part0 = root
			w.Part1 = p
			w.Parent = p
			p.Massless = true
			if p ~= seat then
				p.CanCollide = false
			end
		end
	end
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") then
			p.Anchored = false
		end
	end
	seat.Disabled = false
	seat.CanCollide = false
	seat:SetAttribute("MaxSpeed", maxSpeed)
	seat:SetAttribute("Flying", flying)

	local att = Instance.new("Attachment")
	att.Parent = root
	local lv = Instance.new("LinearVelocity")
	lv.Name = "Drive"
	lv.Attachment0 = att
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.MaxForce = 1e7
	if flying then
		lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
		lv.VectorVelocity = Vector3.zero
	else
		lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
		lv.PrimaryTangentAxis = Vector3.xAxis
		lv.SecondaryTangentAxis = Vector3.zAxis
		lv.PlaneVelocity = Vector2.zero
	end
	lv.Parent = root
	local av = Instance.new("AngularVelocity")
	av.Name = "Turn"
	av.Attachment0 = att
	av.RelativeTo = Enum.ActuatorRelativeTo.World
	av.MaxTorque = 1e8
	av.AngularVelocity = Vector3.zero
	av.Parent = root

	local pp = Instance.new("ProximityPrompt")
	pp.ActionText = flying and "Fly ✈" or "Drive 🏎"
	pp.ObjectText = owner.DisplayName .. "'s " .. model.Name
	pp.MaxActivationDistance = 14
	pp.RequiresLineOfSight = false
	pp.Parent = seat
	pp.Triggered:Connect(function(plr)
		local _, hum = getRoot(plr)
		if hum and not seat.Occupant then
			seat:Sit(hum)
		end
	end)
	seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		local hum = seat.Occupant
		local plr = hum and Players:GetPlayerFromCharacter(hum.Parent)
		pp.Enabled = hum == nil
		if plr then
			pcall(function()
				root:SetNetworkOwner(plr)
			end)
		else
			lv.PlaneVelocity = Vector2.zero
			lv.VectorVelocity = Vector3.zero
			av.AngularVelocity = Vector3.zero
			pcall(function()
				root:SetNetworkOwner(nil)
			end)
		end
	end)
	model.Parent = workspace
	pcall(function()
		root:SetNetworkOwner(nil)
	end)
end

local function spawnVehicle(plr, id)
	local d, s = Data[plr], Session[plr]
	local root = getRoot(plr)
	if not root then
		return
	end
	local isJet = id == "jet"
	if isJet and not d.jet then
		return
	end
	if not isJet and not (carById[id] and table.find(d.cars, id)) then
		return
	end
	if s.vehicle then
		s.vehicle:Destroy()
		s.vehicle = nil
	end
	local look = root.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	flat = flat.Magnitude > 0.01 and flat.Unit or Vector3.new(0, 0, -1)
	local pos = root.Position + flat * (isJet and 30 or 14)
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { plr.Character }
	params.FilterType = Enum.RaycastFilterType.Exclude
	local hit = workspace:Raycast(pos + Vector3.new(0, 30, 0), Vector3.new(0, -100, 0), params)
	local groundY = hit and hit.Position.Y or (root.Position.Y - 3)
	local base = CFrame.lookAt(Vector3.new(pos.X, groundY + 0.3, pos.Z), Vector3.new(pos.X, groundY + 0.3, pos.Z) + flat)
	local model
	if isJet then
		model = WB.buildJet(base, false)
		setupVehicle(model, CATALOG.JET.speed, true, plr)
	else
		local def = carById[id]
		model = WB.buildCar(def, base, false)
		setupVehicle(model, def.speed, false, plr)
	end
	model.Name = plr.Name .. "_Vehicle"
	s.vehicle = model
	notify(plr, isJet and "🛩 Your private jet is ready! Hop in. W = speed up down the runway: it lifts off by itself at 140 km/h! Then E/Q up/down, A/D turn (controller: R2 go, R1 up, L1 down). Slow down low over the ground to land." or "🏎 Your car is here! Hop in and drive with W A S D.", "good")
end

------------------------------------------------------------------
-- Houses
------------------------------------------------------------------
local function assignPlot(plr)
	if Session[plr].plot then
		return true
	end
	for i, plot in ipairs(WB.plots) do
		if not plot.owner then
			plot.owner = plr
			plot.model, plot.homeCf = WB.buildHouse(plot, plr.DisplayName)
			plot.prompt.Enabled = false
			plot.label.Text = "🏠 Owned by " .. plr.DisplayName
			Session[plr].plot = plot
			return true
		end
	end
	return false
end

local function freePlot(plr)
	local plot = Session[plr] and Session[plr].plot
	if plot then
		if plot.model then
			plot.model:Destroy()
		end
		plot.owner, plot.model, plot.homeCf = nil, nil, nil
		plot.prompt.Enabled = true
		plot.label.Text = "🏠 FOR SALE — $" .. fmt(CATALOG.HOUSE_PRICE)
	end
end

------------------------------------------------------------------
-- Proximity prompt actions
------------------------------------------------------------------
------------------------------------------------------------------
-- Travel (shared by flights and the pilot job)
------------------------------------------------------------------
-- end of the arrival walk: you're standing outside the terminal, by the taxis
finishArrival = function(plr, walked)
	local s = Session[plr]
	if not (s and s.arriving) then
		return
	end
	s.arriving = nil
	local zone = WB.zones[s.zone]
	if zone then
		-- if you walked all the way out yourself, you're already there: no jump
		local root = getRoot(plr)
		if not (walked and root and (root.Position - zone.spawn.Position).Magnitude < 25) then
			teleport(plr, zone.spawn)
		end
		notify(plr, zone.welcome or (zone.emoji .. " Welcome to " .. zone.name .. "!"), "good")
	end
	s.traveling = false
	addXP(plr, 20, "Travel")
end

local function doTravel(plr, zoneId, mode, show)
	local s = Session[plr]
	local zone = WB.zones[zoneId]
	s.traveling = true
	ClientRE:FireClient(plr, "travel", { zone = zoneId, name = show and show.name or zone.name, emoji = show and show.emoji or zone.emoji, mode = mode })
	task.spawn(function()
		pcall(function()
			plr:RequestStreamAroundAsync(zone.spawn.Position)
		end)
		task.wait(3)
		if not Data[plr] then
			return
		end
		local arr = zone.arrival
		if arr and (mode == "plane" or mode == "jet") then
			-- land at gate A1: walk down the plane's stairs, through the arrivals hall and out of the terminal
			setZone(plr, zoneId) -- first, so the player's screen shows this city (and the plane's stairs) before they land on them
			task.wait(0.3)
			teleport(plr, arr.start)
			local token = {}
			s.arriving = token
			ClientRE:FireClient(plr, "arrival", { path = arr.path, name = zone.name, emoji = zone.emoji })
			task.delay(30, function()
				if Data[plr] and Session[plr] == s and s.arriving == token then
					finishArrival(plr)
				end
			end)
			return
		end
		teleport(plr, zone.spawn)
		setZone(plr, zoneId)
		s.traveling = false
		notify(plr, zone.welcome or (zone.emoji .. " Welcome to " .. zone.name .. "!"), "good")
		addXP(plr, 20, "Travel")
	end)
end

------------------------------------------------------------------
-- Looks: outfit + hair + accessories
------------------------------------------------------------------
local function applyLook(plr)
	local d, s = Data[plr], Session[plr]
	local char = plr.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not (d and s and hum) then
		return
	end
	if not s.baseDesc then
		local ok, desc = pcall(function()
			return hum:GetAppliedDescription()
		end)
		if ok and desc then
			s.baseDesc = desc
		end
	end
	local outfit = (s.astro and ASTRO_SUIT) or outfitById[d.outfit] or outfitById.default
	if s.baseDesc and (outfit.shirt or s.outfitApplied) then
		local desc = s.baseDesc:Clone()
		if outfit.shirt then
			desc.Shirt, desc.Pants, desc.GraphicTShirt = 0, 0, 0
			desc.TorsoColor = outfit.shirt
			desc.LeftArmColor = outfit.shirt
			desc.RightArmColor = outfit.shirt
			desc.LeftLegColor = outfit.pants
			desc.RightLegColor = outfit.pants
		end
		local ok, err = pcall(function()
			hum:ApplyDescription(desc)
		end)
		if not ok then
			warn("ApplyDescription failed: ", err)
		end
		s.outfitApplied = outfit.shirt ~= nil
	end
	if char.Parent then
		WB.applyHair(char, d.hair, CATALOG.HAIR_COLORS[d.hairColor] or CATALOG.HAIR_COLORS.Brown)
		WB.applyAccessories(char, d.accOn)
	end
end

------------------------------------------------------------------
-- Pets
------------------------------------------------------------------
local function spawnPet(plr)
	local d, s = Data[plr], Session[plr]
	if s.petModel then
		s.petModel:Destroy()
		s.petModel = nil
	end
	local def = petById[d.pet]
	if not def then
		return
	end
	local m = WB.buildPet(def)
	m.Name = plr.Name .. "_Pet"
	m:SetAttribute("Owner", plr.UserId)
	m:SetAttribute("Float", def.float == true)
	local root = getRoot(plr)
	if root then
		m:PivotTo(root.CFrame * CFrame.new(3, -3, 3))
	end
	m.Parent = petsFolder
	s.petModel = m
end

------------------------------------------------------------------
-- Penalty shootout vs the superstars (one shootout at a time)
------------------------------------------------------------------
local penaltyBusy = nil

local function endPenalty(plr, aborted)
	local s = Session[plr]
	local pen = s and s.penalty
	if not pen then
		return
	end
	s.penalty = nil
	pen.npc:PivotTo(pen.home)
	WB.penalty.ball.Transparency = 1
	-- step back off the pitch (the pitch is fenced off while the match is on)
	if WB.penalty.exitCf and plr.Parent and s.zone == "spain" then
		task.delay(1.5, function()
			if Data[plr] and Session[plr] == s and s.zone == "spain" and not s.penalty then
				teleport(plr, WB.penalty.exitCf)
			end
		end)
	end
	if penaltyBusy == plr then
		penaltyBusy = nil
	end
	local d = Data[plr]
	if aborted or not d then
		if plr.Parent then
			ClientRE:FireClient(plr, "penaltyEnd", { goals = pen.goals, won = false, aborted = true })
		end
		return
	end
	local won = pen.goals >= 3
	if won then
		d.penaltyWins += 1
		d.cash += CATALOG.PENALTY_WIN
		d.followers += 50
		notify(plr, "🏆 You beat " .. pen.star .. " " .. pen.goals .. "/5! +$" .. fmt(CATALOG.PENALTY_WIN) .. " and +50 followers", "good")
		createPost(plr, "Scored " .. pen.goals .. "/5 penalties against " .. pen.star .. " ⚽🔥 #legend")
		addXP(plr, 80, "Penalty win")
	else
		d.cash += 100
		notify(plr, "🧤 " .. pen.star .. " won this time (" .. pen.goals .. "/5). +$100 for playing")
		addXP(plr, 15, "Penalties")
	end
	WB.say(pen.npc, won and "Wow, you're a natural! 👏" or "Good try! Practise more 😉")
	ClientRE:FireClient(plr, "penaltyEnd", { goals = pen.goals, won = won })
	sendState(plr)
end

------------------------------------------------------------------
-- Proximity prompt actions
------------------------------------------------------------------
promptHandlers.penalty = function(plr, starName)
	local s = Session[plr]
	local npc = WB.stars[starName]
	local P = WB.penalty
	if not (npc and P) or s.penalty or s.traveling then
		return
	end
	if penaltyBusy and Data[penaltyBusy] then
		notify(plr, "⚽ " .. penaltyBusy.DisplayName .. " is taking penalties right now — wait a moment!", "bad")
		return
	end
	penaltyBusy = plr
	local home = npc:GetPivot()
	local yOff = home.Position.Y - P.groundY
	local base = P.keeperGround + Vector3.new(0, yOff, 0)
	local pen = {
		star = starName, npc = npc, home = home, shots = 0, goals = 0, busy = false,
		keeperCf = CFrame.lookAt(base, base + Vector3.new(0, 0, 1)),
	}
	s.penalty = pen
	npc:PivotTo(pen.keeperCf)
	P.ball.CFrame = CFrame.new(P.spot + Vector3.new(0, 1, 0))
	P.ball.Transparency = 0
	teleport(plr, P.shooterCf)
	WB.say(npc, "Let's see what you've got! 🧤")
	ClientRE:FireClient(plr, "penaltyStart", { star = starName })
	task.delay(120, function()
		if s.penalty == pen then
			endPenalty(plr, true)
		end
	end)
end

promptHandlers.buyPet = function(plr, petId)
	local d = Data[plr]
	local pet = petById[petId]
	if not pet then
		return
	end
	if table.find(d.pets, petId) then
		d.pet = petId
		spawnPet(plr)
		notify(plr, "🐾 " .. pet.name .. " is following you!")
		sendState(plr)
		return
	end
	if trySpend(plr, pet.price) then
		table.insert(d.pets, petId)
		d.pet = petId
		spawnPet(plr)
		notify(plr, "🐾 You adopted a " .. pet.name .. "! Manage pets in 📱 Phone → Pets.", "good")
		createPost(plr, "Meet my new " .. pet.name .. "! 🐾😍")
		addXP(plr, 50, "New pet")
		sendState(plr)
	end
end

promptHandlers.openCloset = function(plr)
	Session[plr].closetAt = os.clock()
	ClientRE:FireClient(plr, "openApp", "closet")
end

promptHandlers.pilotJob = function(plr)
	local s = Session[plr]
	if s.traveling or (s.pilot and os.clock() - s.pilot.t < 40) then
		return
	end
	local options = {}
	for _, z in ipairs(WB.ZONE_LIST) do
		if z.id ~= "space" and z.id ~= s.zone then
			table.insert(options, z)
		end
	end
	local dest = options[math.random(#options)]
	s.pilot = { dest = dest.id, t = os.clock() }
	ClientRE:FireClient(plr, "pilotJob", { dest = dest.id, name = dest.name, emoji = dest.emoji })
end

promptHandlers.trainJob = function(plr)
	local s = Session[plr]
	if s.train and os.clock() - s.train.t < 40 then
		return
	end
	s.train = { t = os.clock() }
	ClientRE:FireClient(plr, "trainJob")
end

promptHandlers.openTravel = function(plr, where)
	ClientRE:FireClient(plr, "openApp", "travel")
end

-- ✈ FUN FLIGHT: a free plane on the runway (or already up in the air at small airports) that you fly yourself
promptHandlers.funFlight = function(plr)
	local s = Session[plr]
	local root, hum = getRoot(plr)
	local zone = WB.zones[s.zone]
	if not (root and hum and zone) or s.traveling or zone.id == "space" or hum.Sit then
		return
	end
	if s.vehicle then
		s.vehicle:Destroy()
		s.vehicle = nil
	end
	local o = zone.origin
	local cf = zone.runwayCf or CFrame.lookAt(o + Vector3.new(-200, 140, 330), o + Vector3.new(200, 140, 330))
	local model = WB.buildJet(cf, false)
	setupVehicle(model, CATALOG.JET.speed, true, plr)
	model.Name = plr.Name .. "_Vehicle"
	s.vehicle = model
	local seat = model:FindFirstChild("DriverSeat")
	if seat then
		task.wait(0.2)
		if hum.Parent and s.vehicle == model then
			root.CFrame = seat.CFrame + Vector3.new(0, 3, 0)
			seat:Sit(hum)
		end
		-- the plane goes back to the hangar a while after you climb out
		seat:GetPropertyChangedSignal("Occupant"):Connect(function()
			if seat.Occupant == nil then
				task.delay(45, function()
					if s.vehicle == model and seat.Parent and seat.Occupant == nil then
						model:Destroy()
						s.vehicle = nil
					end
				end)
			end
		end)
	end
	notify(plr, "✈ FUN FLIGHT! W = speed up down the runway: it lifts off by itself at 140 km/h! Then E/Q up/down, A/D turn (controller: R2 go, R1 up, L1 down). Slow down low over the ground to land. Jump to get out.", "good")
end

-- 🤼 MEGA SLAM LIVE: sit ringside and watch the show (it plays on your own screen)
promptHandlers.wrestleShow = function(plr)
	local s = Session[plr]
	if not WB.arena or s.zone ~= "usa" or s.traveling or (s.wrestling and os.clock() - s.wrestling < 20) then
		return
	end
	s.wrestling = os.clock()
	local _, hum = getRoot(plr)
	if hum and hum.Sit then
		hum.Sit = false
	end
	teleport(plr, WB.arena.seat)
	ClientRE:FireClient(plr, "wrestleShow", {
		folder = WB.arena.folder,
		cf = WB.arena.cf,
		winner = math.random() < 0.5 and "phantom" or "blaze",
	})
	if not s.showXP or os.clock() - s.showXP > 300 then
		s.showXP = os.clock()
		addXP(plr, 20, "Wrestling show")
	end
end

promptHandlers.buyCar = function(plr, carId)
	local d = Data[plr]
	local car = carById[carId]
	if not car then
		return
	end
	if table.find(d.cars, carId) then
		notify(plr, "You already own the " .. car.name .. "! Spawn it from 📱 Phone → Garage.")
		return
	end
	if trySpend(plr, car.price) then
		table.insert(d.cars, carId)
		notify(plr, "🎉 You bought the " .. car.name .. "! Open 📱 Phone → Garage to drive it.", "good")
		createPost(plr, "Just bought a brand new " .. car.name .. "! 🏎💨")
		addXP(plr, 100, "New car")
		sendState(plr)
	end
end

promptHandlers.buyJet = function(plr)
	local d = Data[plr]
	if d.jet then
		notify(plr, "You already own a private jet! ✈")
		return
	end
	if trySpend(plr, CATALOG.JET.price) then
		d.jet = true
		notify(plr, "🛩 You own a PRIVATE JET! Fly anywhere for free from 📱 Travel, or spawn it in the Garage.", "good")
		createPost(plr, "Private jet life ✈🛩 #rich")
		addXP(plr, 300, "Private jet")
		sendState(plr)
	end
end

promptHandlers.buyShip = function(plr)
	local d = Data[plr]
	if d.ship then
		notify(plr, "You already own a spaceship! 🛸")
		return
	end
	if trySpend(plr, CATALOG.SHIP_PRICE) then
		d.ship = true
		notify(plr, "🛸 You own a SPACESHIP! Free trips to the Moon from 📱 Travel, anywhere!", "good")
		createPost(plr, "Bought my own spaceship. See you on the Moon 🌙🚀")
		addXP(plr, 400, "Spaceship")
		sendState(plr)
	end
end

promptHandlers.buyHouse = function(plr, plotIndex)
	local d = Data[plr]
	local plot = WB.plots[plotIndex]
	if d.house then
		notify(plr, "You already own a house! Use 📱 Phone → Home to go there.")
		return
	end
	if not plot or plot.owner then
		notify(plr, "This house is already taken.", "bad")
		return
	end
	if trySpend(plr, CATALOG.HOUSE_PRICE) then
		d.house = true
		plot.owner = nil
		-- claim this specific plot
		plot.owner = plr
		plot.model, plot.homeCf = WB.buildHouse(plot, plr.DisplayName)
		plot.prompt.Enabled = false
		plot.label.Text = "🏠 Owned by " .. plr.DisplayName
		Session[plr].plot = plot
		notify(plr, "🏠 Welcome to your new house! It has a pool and a GameStation spot.", "good")
		createPost(plr, "Moved into my dream house in Sunny City 🏠🌴")
		addXP(plr, 250, "New house")
		sendState(plr)
	end
end

promptHandlers.buyGS = function(plr)
	local d = Data[plr]
	if d.gs then
		notify(plr, "You already own a GameStation 5! Play it from 📱 Phone → GameStation.")
		return
	end
	if trySpend(plr, CATALOG.GS_PRICE) then
		d.gs = true
		notify(plr, "🎮 You got a GameStation 5! Play Football 27 from 📱 Phone → GameStation.", "good")
		addXP(plr, 40, "GameStation 5")
		sendState(plr)
	end
end

promptHandlers.playGS = function(plr)
	if Data[plr].gs then
		ClientRE:FireClient(plr, "openFootball")
	else
		notify(plr, "🎮 You need a GameStation 5 first! Buy one at TECH WORLD in Sunny City.", "bad")
	end
end

promptHandlers.getHaircut = function(plr)
	ClientRE:FireClient(plr, "openApp", "hair")
end

promptHandlers.haircutJob = function(plr, customerId)
	local s = Session[plr]
	if s.job and os.clock() - s.job.t < 20 then
		return
	end
	local styles = {}
	for _, st in ipairs(WB.HAIRSTYLES) do
		if st ~= "Bald" or math.random() < 0.3 then
			table.insert(styles, st)
		end
	end
	local wanted = styles[math.random(#styles)]
	s.job = { customer = customerId, wanted = wanted, t = os.clock() }
	local npc = WB.customers[customerId]
	if npc then
		WB.say(npc, "Can I get a " .. wanted .. " please? ✂")
	end
	ClientRE:FireClient(plr, "haircutJob", { wanted = wanted, customer = npc and npc.Name or "Customer" })
end

promptHandlers.meetStar = function(plr, starName)
	local d, s = Data[plr], Session[plr]
	local star = starByName[starName]
	local npc = WB.stars[starName]
	if not (star and npc) then
		return
	end
	s.starCd = s.starCd or {}
	if s.starCd[starName] and os.clock() - s.starCd[starName] < 8 then
		return
	end
	s.starCd[starName] = os.clock()
	WB.say(npc, star.lines[math.random(#star.lines)])
	ClientRE:FireClient(plr, "selfie", starName)
	if not table.find(d.autographs, starName) then
		table.insert(d.autographs, starName)
		d.followers += 25
		notify(plr, "✍ You got " .. starName .. "'s autograph and a selfie! +25 followers", "good")
		createPost(plr, "📸 Selfie with " .. starName .. " #" .. star.number .. " at " .. (star.club == "riyadh" and "Riyadh Falcons Arena" or "Barcelona Grand Stadium") .. "!! 🤩⚽")
		addXP(plr, 40, "Autograph")
		if #d.autographs >= #CATALOG.STARS and not d.collectorBonus then
			d.collectorBonus = true
			d.cash += 5000
			notify(plr, "🏆 You met ALL the superstars! Bonus: $5,000!", "good")
		end
	else
		d.followers += 3
		notify(plr, "📸 Another selfie with " .. starName .. "! +3 followers", "good")
	end
	sendState(plr)
end

------------------------------------------------------------------
-- Snack counters 🍔
------------------------------------------------------------------
-- 😋 eating: the arm lifts the food to the mouth, a few bites (it gets smaller each time), then it's gone
local function eatFood(plr, char, food, drink)
	local s = Session[plr]
	local token = {}
	s.eatToken = token
	local shoulder = (char:FindFirstChild("RightUpperArm") and char.RightUpperArm:FindFirstChild("RightShoulder"))
		or (char:FindFirstChild("Torso") and char.Torso:FindFirstChild("Right Shoulder"))
	local elbow = char:FindFirstChild("RightLowerArm") and char.RightLowerArm:FindFirstChild("RightElbow")
	local head = char:FindFirstChild("Head")
	if not (shoulder and head) then
		return
	end
	local r15 = shoulder.Name == "RightShoulder"
	local s0, e0 = shoulder.C0, elbow and elbow.C0
	local up = r15 and s0 * CFrame.Angles(math.rad(70), 0, math.rad(-20)) or s0 * CFrame.Angles(0, 0, math.rad(110))
	local eUp = e0 and e0 * CFrame.Angles(math.rad(95), 0, 0)
	local ti = TweenInfo.new(0.35, Enum.EasingStyle.Quad)
	local bubble = Instance.new("BillboardGui")
	bubble.Size = UDim2.fromOffset(110, 40)
	bubble.StudsOffset = Vector3.new(0, 2.6, 0)
	bubble.Adornee = head
	local txt = Instance.new("TextLabel")
	txt.Size = UDim2.fromScale(1, 1)
	txt.BackgroundTransparency = 1
	txt.Font = Enum.Font.FredokaOne
	txt.TextScaled = true
	txt.TextColor3 = Color3.new(1, 1, 1)
	txt.TextStrokeTransparency = 0.2
	txt.Text = ""
	txt.Parent = bubble
	bubble.Parent = head
	local function alive()
		return s.eatToken == token and food.Parent ~= nil and shoulder.Parent ~= nil
	end
	task.wait(0.4)
	for bite = 1, 3 do
		if not alive() then
			break
		end
		TweenService:Create(shoulder, ti, { C0 = up }):Play()
		if elbow then
			TweenService:Create(elbow, ti, { C0 = eUp }):Play()
		end
		task.wait(0.45)
		if not alive() then
			break
		end
		txt.Text = drink and "🥤 slurp!" or ({ "😋 nom!", "😋 nom nom!", "😋 yum!" })[bite]
		pcall(function()
			food:ScaleTo(food:GetScale() * 0.75)
		end)
		local crumbs = food.PrimaryPart and Instance.new("ParticleEmitter")
		if crumbs and not drink then
			crumbs.Texture = "rbxasset://textures/particles/sparkles_main.dds"
			crumbs.Color = ColorSequence.new(Color3.fromRGB(230, 190, 120))
			crumbs.Size = NumberSequence.new(0.25)
			crumbs.Lifetime = NumberRange.new(0.4, 0.7)
			crumbs.Speed = NumberRange.new(2, 4)
			crumbs.SpreadAngle = Vector2.new(60, 60)
			crumbs.Acceleration = Vector3.new(0, -20, 0)
			crumbs.Rate = 0
			crumbs.Parent = food.PrimaryPart
			crumbs:Emit(8)
		end
		task.wait(0.5)
		TweenService:Create(shoulder, ti, { C0 = s0 }):Play()
		if elbow then
			TweenService:Create(elbow, ti, { C0 = e0 }):Play()
		end
		txt.Text = ""
		task.wait(0.8)
	end
	-- always put the arm back
	if shoulder.Parent then
		shoulder.C0 = s0
	end
	if elbow and elbow.Parent then
		elbow.C0 = e0
	end
	if s.eatToken == token then
		if food.Parent then
			food:Destroy()
		end
		txt.Text = drink and "😊 ahh!" or "😊 all gone!"
		task.wait(1.2)
	end
	bubble:Destroy()
end

promptHandlers.buySnack = function(plr, arg)
	local d, s = Data[plr], Session[plr]
	if type(arg) ~= "string" then
		return
	end
	local menuId, idx = arg:match("^(%w+):(%d+)$")
	local list = menuId and CATALOG.SNACKS[menuId]
	local snack = list and list[tonumber(idx)]
	if not snack then
		return
	end
	if s.snackT and os.clock() - s.snackT < 2 then
		return
	end
	if not trySpend(plr, snack.price) then
		return
	end
	s.snackT = os.clock()
	local char = plr.Character
	local hand = char and (char:FindFirstChild("RightHand") or char:FindFirstChild("Right Arm"))
	if hand then
		local old = char:FindFirstChild("Snack")
		if old then
			old:Destroy()
		end
		local food = WB.food(snack.shape, snack.color, false)
		food:PivotTo(hand.CFrame * CFrame.new(0, -hand.Size.Y / 2 - 0.2, -0.3))
		local w = Instance.new("WeldConstraint")
		w.Part0, w.Part1 = hand, food.PrimaryPart
		w.Parent = food.PrimaryPart
		food.Parent = char
		task.spawn(eatFood, plr, char, food, snack.shape == "cup")
		task.delay(15, function()
			if food.Parent then
				food:Destroy()
			end
		end)
	end
	d.snacks = d.snacks or {}
	local key = menuId .. ":" .. snack.name
	if not table.find(d.snacks, key) then
		table.insert(d.snacks, key)
		notify(plr, "😋 Yum! First time trying " .. snack.name .. " " .. snack.emoji .. "  (" .. #d.snacks .. " foods tried)", "good")
		addXP(plr, 10, "New food")
		if #d.snacks == 10 or #d.snacks == 25 then
			d.cash += #d.snacks * 100
			d.followers += 20
			notify(plr, "🍽️ FOODIE! You tried " .. #d.snacks .. " different foods around the world. +$" .. fmt(#d.snacks * 100), "good")
			createPost(plr, "Food tour level: " .. #d.snacks .. " dishes tried around the world 😋🌍")
		end
	else
		notify(plr, "😋 " .. snack.name .. " " .. snack.emoji .. " — delicious!")
	end
	sendState(plr)
end

------------------------------------------------------------------
-- Moon fun: buggy, flags, moon rocks
------------------------------------------------------------------
-- 🚀 rocket trips between the Moon, Mars and the Jupiter Orbit Station
promptHandlers.planetTrip = function(plr, id, mode)
	local s = Session[plr]
	local dest = WB.planets and WB.planets[id]
	if not dest or s.zone ~= "space" or s.traveling or plr:GetAttribute("Planet") == id then
		return
	end
	s.traveling = true
	ClientRE:FireClient(plr, "travel", { zone = "space", name = dest.name, emoji = dest.emoji, mode = mode == "ship" and "ship" or "rocket" })
	task.delay(3, function()
		if Data[plr] and Session[plr] == s then
			teleport(plr, dest.spawn)
			plr:SetAttribute("Planet", id)
			s.traveling = false
			notify(plr, dest.emoji .. " Welcome to " .. dest.name .. "!", "good")
			addXP(plr, 25, "Space travel")
		end
	end)
end

-- 🌀 Storm Dive: a capsule ride down into Jupiter's clouds (played on the rider's own screen)
promptHandlers.stormDive = function(plr)
	local s = Session[plr]
	if s.zone ~= "space" or plr:GetAttribute("Planet") ~= "jupiter" or s.traveling then
		return
	end
	if s.diving and os.clock() - s.diving < 50 then
		return
	end
	s.diving = os.clock()
	ClientRE:FireClient(plr, "stormDive", {})
	addXP(plr, 15, "Storm Dive")
end

-- 🚁 MARS COPTER: a little helicopter that takes off straight up (Mars only)
promptHandlers.marsCopter = function(plr)
	local s = Session[plr]
	local root, hum = getRoot(plr)
	if not (WB.copterSpot and root and hum) or s.zone ~= "space" or plr:GetAttribute("Planet") ~= "mars" or s.traveling or hum.Sit then
		return
	end
	if s.vehicle then
		s.vehicle:Destroy()
		s.vehicle = nil
	end
	local model = WB.buildCopter(WB.copterSpot)
	setupVehicle(model, 40, true, plr)
	model.Name = plr.Name .. "_Vehicle"
	s.vehicle = model
	local seat = model:FindFirstChild("DriverSeat")
	if seat then
		seat:SetAttribute("Heli", true)
		task.wait(0.2)
		if hum.Parent and s.vehicle == model and not hum.SeatPart then
			seat:Sit(hum)
		end
		seat:GetPropertyChangedSignal("Occupant"):Connect(function()
			if seat.Occupant == nil then
				task.delay(30, function()
					if s.vehicle == model and seat.Parent and seat.Occupant == nil then
						model:Destroy()
						s.vehicle = nil
					end
				end)
			end
		end)
	end
	notify(plr, "🚁 MARS COPTER! E / R1 = up, Q / L1 = down, W / S = forward / back, A / D = turn. Fly over the volcano! Jump to get out.", "good")
end

promptHandlers.moonBuggy = function(plr)
	local s = Session[plr]
	local _, hum = getRoot(plr)
	if not (WB.buggySpot and hum) or s.zone ~= "space" then
		return
	end
	if s.vehicle then
		s.vehicle:Destroy()
		s.vehicle = nil
	end
	local model = WB.buildBuggy(WB.buggySpot)
	setupVehicle(model, 45, false, plr)
	model.Name = plr.Name .. "_Vehicle"
	s.vehicle = model
	local seat = model:FindFirstChild("DriverSeat")
	task.wait(0.2)
	if seat and hum.Parent and not hum.SeatPart then
		seat:Sit(hum)
	end
	notify(plr, "🛻 Moon Buggy ready! Drive with W A S D (controller: left stick / triggers). Watch out for craters!", "good")
end

------------------------------------------------------------------
-- Speedboats 🚤 (free rental at the boat docks by the sea)
------------------------------------------------------------------
local BOAT_SPEED = 62
local JETSKI_SPEED = 78
-- put the player at the controls of a new boat / jet ski (the client drives it on the water)
local function launchCraft(plr, model, maxSpeed, verb)
	local s = Session[plr]
	local _, hum = getRoot(plr)
	if s.vehicle then
		s.vehicle:Destroy()
		s.vehicle = nil
	end
	if hum.SeatPart then
		hum.Sit = false
		task.wait(0.15)
	end
	setupVehicle(model, maxSpeed, false, plr)
	local seat = model:FindFirstChild("DriverSeat")
	seat:SetAttribute("Boat", true)
	local pp = seat:FindFirstChildOfClass("ProximityPrompt")
	if pp then
		pp.ActionText = verb
	end
	-- a boat holds itself on the water, so it needs full 3D velocity control (the client steers it)
	local lv = model.PrimaryPart:FindFirstChild("Drive")
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	lv.VectorVelocity = Vector3.zero
	model.Name = plr.Name .. "_Vehicle"
	s.vehicle = model
	task.wait(0.2)
	if seat and hum.Parent and not hum.SeatPart then
		seat:Sit(hum)
	end
end

-- 🛩 PRIVATE JET HIRE at the big airports: free for everyone. Each of the 4 parked jets can be taken;
-- when you're done with it (you take another vehicle, travel, leave, or leave it empty for 2 minutes)
-- a fresh jet is parked in its spot again.
promptHandlers.hireJet = function(plr, zoneId)
	local s = Session[plr]
	local hire = WB.jetHire and WB.jetHire[zoneId]
	local root, hum = getRoot(plr)
	if not (hire and root and hum) or s.zone ~= zoneId or s.tour or s.race or s.parasail or s.camel then
		return
	end
	if (root.Position - hire.kiosk).Magnitude > 60 then
		return
	end
	local slot = nil
	for _, sl in ipairs(hire.slots) do
		if sl.display and sl.display.Parent then
			slot = sl
			break
		end
	end
	if not slot then
		notify(plr, "🛩 All the jets are out flying right now — a new one is being parked, try again in a few seconds!", "bad")
		return
	end
	slot.display:Destroy()
	slot.display = nil
	if s.vehicle then
		s.vehicle:Destroy()
		s.vehicle = nil
	end
	if hum.SeatPart then
		hum.Sit = false
		task.wait(0.15)
	end
	local model = WB.buildJet(slot.cf, false)
	setupVehicle(model, CATALOG.JET.speed, true, plr)
	model.Name = plr.Name .. "_Vehicle"
	model.Parent = model.Parent or workspace
	s.vehicle = model
	local seat = model:FindFirstChild("DriverSeat")
	task.wait(0.2)
	if seat and hum.Parent and not hum.SeatPart then
		seat:Sit(hum)
	end
	notify(plr, "🛩 Your hired jet! W = speed up down the runway: it lifts off by itself at 140 km/h! Then E/Q up/down, A/D turn (controller: R2 go, R1 up, L1 down). Slow down low over the ground to land. Jump to get out.", "good")
	-- watch it: put a new jet in the spot once this one is gone
	task.spawn(function()
		local empty = 0
		while model.Parent do
			task.wait(5)
			if seat and seat.Parent and seat.Occupant == nil then
				empty += 5
				if empty >= 120 then
					if s.vehicle == model then
						s.vehicle = nil
					end
					model:Destroy()
				end
			else
				empty = 0
			end
		end
		task.wait(10)
		hire.park(slot)
	end)
end

promptHandlers.speedboat = function(plr, zoneId)
	local s = Session[plr]
	local root, hum = getRoot(plr)
	local dock = WB.boatDocks and WB.boatDocks[zoneId]
	if not (dock and root and hum) or s.zone ~= zoneId or s.tour or s.race or s.parasail then
		return
	end
	if (root.Position - dock.spawn.Position).Magnitude > 80 then
		return
	end
	launchCraft(plr, WB.buildSpeedboat(dock.spawn), BOAT_SPEED, "Drive 🚤")
	notify(plr, "🚤 Your speedboat is ready! W/S speed, A/D steer (controller: triggers + left stick). Jump to get off.", "good")
	local d = Data[plr]
	if not d.boatRide then
		d.boatRide = true
		addXP(plr, 50, "First speedboat ride")
		createPost(plr, "Driving my own SPEEDBOAT out to the big ships 🚤🌊🚢")
		sendState(plr)
	end
end

------------------------------------------------------------------
-- International schools 🏫: pick your grade (1-6) and a subject, then answer 5 questions (cash + XP)
------------------------------------------------------------------
-- { question, RIGHT answer, wrong, wrong, wrong } (the answers get shuffled)
local QUIZ_BANK = {
	english = {
		{ -- Grade 1
			{ "Which word rhymes with 'cat'?", "Hat", "Dog", "Cup", "Sun" },
			{ "Which letter comes after B?", "C", "D", "A", "E" },
			{ "Which of these letters is a vowel?", "A", "B", "T", "M" },
			{ "What is the opposite of 'big'?", "Small", "Tall", "Fast", "Happy" },
			{ "How many letters are in the word 'dog'?", "3", "2", "4", "5" },
			{ "Which word starts with the letter S?", "Sun", "Moon", "Tree", "Ball" },
			{ "Which word is an animal?", "Cow", "Chair", "Apple", "Car" },
		},
		{ -- Grade 2
			{ "What is the plural of 'box'?", "Boxes", "Boxs", "Boxies", "Boxen" },
			{ "Which word is a noun (a naming word)?", "Table", "Run", "Quickly", "Blue" },
			{ "Which word is a verb (a doing word)?", "Jump", "House", "Green", "Happy" },
			{ "What is the opposite of 'hot'?", "Cold", "Warm", "Wet", "Loud" },
			{ "Which word rhymes with 'night'?", "Light", "Late", "Lift", "Like" },
			{ "What is the plural of 'child'?", "Children", "Childs", "Childes", "Childrens" },
			{ "Which sentence is written correctly?", "The dog barks.", "the dog barks.", "the Dog barks", "The dog barks" },
		},
		{ -- Grade 3
			{ "Which word is an adjective (a describing word)?", "Beautiful", "Swim", "Garden", "Slowly" },
			{ "What is the past tense of 'go'?", "Went", "Goed", "Goes", "Going" },
			{ "Which word means the same as 'happy'?", "Glad", "Sad", "Angry", "Tired" },
			{ "Which punctuation mark ends a question?", "?", "!", ".", "," },
			{ "What is the plural of 'mouse'?", "Mice", "Mouses", "Meese", "Mousies" },
			{ "Which word is spelled correctly?", "Because", "Becuase", "Becos", "Beacause" },
			{ "'Un' + 'happy' makes…", "Unhappy", "Happyun", "Nothappy", "Inhappy" },
		},
		{ -- Grade 4
			{ "Which word is an adverb?", "Quietly", "Quiet", "Quietness", "Hush" },
			{ "What is the past tense of 'eat'?", "Ate", "Eated", "Eats", "Eating" },
			{ "Which word is a synonym (same meaning) of 'big'?", "Huge", "Tiny", "Thin", "Short" },
			{ "Which word is an antonym (opposite) of 'brave'?", "Cowardly", "Bold", "Strong", "Heroic" },
			{ "Which word is a pronoun?", "She", "Girl", "Run", "Pretty" },
			{ "Choose the right word: 'They ___ playing football.'", "are", "is", "am", "be" },
			{ "What does a dictionary tell you?", "What words mean", "The weather", "The time", "Football scores" },
		},
		{ -- Grade 5
			{ "Which sentence uses the apostrophe correctly?", "It's raining today.", "Its' raining today.", "It,s raining today.", "Its raining' today." },
			{ "'As fast as a cheetah' is a…", "Simile", "Metaphor", "Question", "Verb" },
			{ "Which word is a conjunction (a joining word)?", "Because", "Banana", "Under", "Loudly" },
			{ "What is the prefix in 'rewrite'?", "re", "write", "rite", "wri" },
			{ "Which word sounds the same as 'there' (a homophone)?", "Their", "Three", "Where", "Here" },
			{ "What is the comparative of 'good'?", "Better", "Gooder", "Best", "More good" },
			{ "Which word is a preposition?", "Under", "Jump", "Happy", "Teacher" },
		},
		{ -- Grade 6
			{ "'The classroom was a zoo' is a…", "Metaphor", "Simile", "Rhyme", "Question" },
			{ "Which sentence is in the passive voice?", "The cake was eaten by Sam.", "Sam ate the cake.", "Sam eats cake.", "Sam will eat cake." },
			{ "What is the superlative of 'bad'?", "Worst", "Worse", "Baddest", "Most bad" },
			{ "Which word means 'to make something smaller'?", "Reduce", "Expand", "Increase", "Enlarge" },
			{ "'Silly snakes slide slowly' is an example of…", "Alliteration", "Rhyme", "A simile", "A plural" },
			{ "Which of these is a complete sentence?", "The bird sang sweetly.", "Sang sweetly.", "The bird.", "Sweetly the." },
			{ "Which suffix turns 'kind' into a noun?", "-ness", "-ly", "-er", "-est" },
		},
	},
	science = {
		{ -- Grade 1
			{ "How many legs does a spider have?", "8", "6", "10", "4" },
			{ "Which animal can fly?", "Bird", "Dog", "Fish", "Cow" },
			{ "What do we use to see?", "Eyes", "Ears", "Nose", "Hands" },
			{ "What do plants need to grow?", "Water and sunlight", "Only sand", "Music", "Darkness" },
			{ "What is a baby frog called?", "Tadpole", "Puppy", "Kitten", "Chick" },
			{ "Which season is the coldest?", "Winter", "Summer", "Spring", "Autumn" },
			{ "Ice is water that is…", "Frozen", "Boiling", "Coloured", "Windy" },
		},
		{ -- Grade 2
			{ "Which of these is a mammal?", "Dolphin", "Shark", "Crocodile", "Parrot" },
			{ "Which part of a plant grows under the ground?", "Roots", "Flowers", "Leaves", "Fruit" },
			{ "What does a caterpillar turn into?", "Butterfly", "Bee", "Spider", "Snail" },
			{ "Which gas do we need to breathe?", "Oxygen", "Helium", "Smoke", "Carbon dioxide" },
			{ "What makes a shadow?", "Something blocking light", "Wind", "Water", "Sound" },
			{ "Which material sticks to a magnet?", "Iron", "Wood", "Plastic", "Glass" },
			{ "Which animal eats only plants?", "Cow", "Lion", "Shark", "Eagle" },
		},
		{ -- Grade 3
			{ "At what temperature does water freeze?", "0 °C", "10 °C", "100 °C", "−20 °C" },
			{ "Which organ pumps blood around the body?", "Heart", "Lungs", "Brain", "Stomach" },
			{ "What do plants need to make their food?", "Sunlight", "Moonlight", "Sand", "Music" },
			{ "Which of these is a solid?", "Rock", "Milk", "Steam", "Juice" },
			{ "How many bones does an adult human have?", "206", "100", "52", "500" },
			{ "Animals that eat both plants and meat are called…", "Omnivores", "Herbivores", "Carnivores", "Insects" },
			{ "Which planet do we live on?", "Earth", "Mars", "Jupiter", "Venus" },
		},
		{ -- Grade 4
			{ "Which is the hottest planet?", "Venus", "Mercury", "Mars", "Neptune" },
			{ "What is the Sun?", "A star", "A planet", "A moon", "A comet" },
			{ "Water turning into vapour is called…", "Evaporation", "Freezing", "Melting", "Rusting" },
			{ "Which organs do we breathe with?", "Lungs", "Liver", "Heart", "Kidneys" },
			{ "Sound travels as…", "Vibrations", "Light", "Smoke", "Magnets" },
			{ "Which material lets electricity flow through it?", "Copper", "Rubber", "Wood", "Plastic" },
			{ "Animals with a backbone are called…", "Vertebrates", "Invertebrates", "Insects", "Fungi" },
		},
		{ -- Grade 5
			{ "Which force pulls things down to the ground?", "Gravity", "Friction", "Magnetism", "Wind" },
			{ "How long does the Earth take to go around the Sun?", "One year", "One day", "One month", "One week" },
			{ "Which planet is famous for its rings?", "Saturn", "Mars", "Mercury", "Earth" },
			{ "Which gas do plants take in from the air?", "Carbon dioxide", "Oxygen", "Helium", "Hydrogen" },
			{ "Which part of a cell controls it?", "Nucleus", "Cell wall", "Leaf", "Root" },
			{ "The force that slows down a sliding object is…", "Friction", "Gravity", "Speed", "Light" },
			{ "Which is the largest planet?", "Jupiter", "Saturn", "Earth", "Neptune" },
		},
		{ -- Grade 6
			{ "What is H₂O?", "Water", "Salt", "Air", "Sugar" },
			{ "What is the centre of an atom called?", "Nucleus", "Electron", "Orbit", "Shell" },
			{ "Which blood vessels carry blood AWAY from the heart?", "Arteries", "Veins", "Nerves", "Tendons" },
			{ "At what temperature does water boil (at sea level)?", "100 °C", "50 °C", "0 °C", "212 °C" },
			{ "The changing shapes of the Moon each night are called its…", "Phases", "Orbits", "Eclipses", "Tides" },
			{ "Electricity made from sunlight by panels is…", "Solar power", "Hydro power", "Wind power", "Coal power" },
			{ "Which is the heaviest snake in the world?", "Green anaconda", "King cobra", "Rattlesnake", "Garter snake" },
		},
	},
	world = {
		{ -- Grade 1
			{ "Where do penguins live in the wild?", "Antarctica", "The desert", "The jungle", "The city" },
			{ "A very big, dry, sandy place is called a…", "Desert", "Ocean", "Forest", "Island" },
			{ "Where do fish live?", "In water", "In trees", "In the sky", "Under the bed" },
			{ "What is a map?", "A drawing of a place", "A kind of food", "A song", "A toy car" },
			{ "'Bonjour' in French means…", "Hello", "Goodbye", "Thank you", "Please" },
			{ "Which one of these is a country?", "Brazil", "Banana", "Bicycle", "Blue" },
			{ "What colour is the sky on a sunny day?", "Blue", "Green", "Red", "Black" },
		},
		{ -- Grade 2
			{ "How many continents are there?", "7", "5", "6", "9" },
			{ "'Gracias' in Spanish means…", "Thank you", "Hello", "Sorry", "Friend" },
			{ "Big Ben is in which city?", "London", "New York", "Tokyo", "Cairo" },
			{ "Which way does a compass needle point?", "North", "South", "Down", "Up" },
			{ "Land with water all around it is an…", "Island", "Desert", "Mountain", "Valley" },
			{ "'Namaste' in Hindi means…", "Hello", "Goodnight", "Food", "School" },
			{ "Which animal lives in the Arctic?", "Polar bear", "Camel", "Kangaroo", "Lion" },
		},
		{ -- Grade 3
			{ "Which is the biggest ocean?", "Pacific", "Atlantic", "Indian", "Arctic" },
			{ "In which city is the Eiffel Tower?", "Paris", "London", "Rome", "Madrid" },
			{ "The great pyramids are in which country?", "Egypt", "India", "Brazil", "Japan" },
			{ "'Arigatou' in Japanese means…", "Thank you", "Good morning", "Cat", "Yes" },
			{ "Which is the biggest rainforest on Earth?", "The Amazon", "The Sahara", "The Alps", "The Arctic" },
			{ "Kangaroos live in the wild in which country?", "Australia", "Canada", "Egypt", "Spain" },
			{ "'Shukran' in Arabic means…", "Thank you", "Hello", "Water", "Camel" },
		},
		{ -- Grade 4
			{ "What is the capital city of Japan?", "Tokyo", "Kyoto", "Osaka", "Beijing" },
			{ "Which city is famous for samba and carnival?", "Rio de Janeiro", "London", "Tokyo", "Cairo" },
			{ "Which is the longest river in Africa?", "The Nile", "The Amazon", "The Thames", "The Ganges" },
			{ "Which continent is India in?", "Asia", "Africa", "Europe", "South America" },
			{ "What is the capital city of Spain?", "Madrid", "Barcelona", "Seville", "Lisbon" },
			{ "Which imaginary line splits the Earth into north and south?", "The Equator", "The Prime Meridian", "The Date Line", "The Pole" },
			{ "'Olá' in Portuguese means…", "Hello", "Beach", "Goodbye", "Ball" },
		},
		{ -- Grade 5
			{ "What is the capital city of Saudi Arabia?", "Riyadh", "Jeddah", "Dubai", "Cairo" },
			{ "Mount Everest is in which mountains?", "The Himalayas", "The Alps", "The Andes", "The Rockies" },
			{ "Which country has the most people?", "India", "Brazil", "France", "Egypt" },
			{ "What is the capital city of the USA?", "Washington, D.C.", "New York", "Los Angeles", "Chicago" },
			{ "Which is the biggest hot desert in the world?", "The Sahara", "The Gobi", "The Kalahari", "The Mojave" },
			{ "Which ocean lies between Europe and America?", "Atlantic", "Pacific", "Indian", "Arctic" },
			{ "The money used in the UAE is called the…", "Dirham", "Euro", "Dollar", "Rupee" },
		},
		{ -- Grade 6
			{ "Lines of longitude run from…", "Pole to pole", "East to west", "Ocean to ocean", "City to city" },
			{ "What is the capital city of Brazil?", "Brasília", "Rio de Janeiro", "São Paulo", "Lima" },
			{ "Which is the smallest continent?", "Australia", "Europe", "Antarctica", "South America" },
			{ "Which country is shaped like a boot?", "Italy", "France", "Chile", "Japan" },
			{ "The Amazon river flows into which ocean?", "Atlantic", "Pacific", "Indian", "Arctic" },
			{ "What is the capital city of India?", "New Delhi", "Mumbai", "Agra", "Kolkata" },
			{ "We have day and night because the Earth…", "Spins around", "Is flat", "Has oceans", "Has a moon" },
		},
	},
}
local QUIZ_SUBJECTS = { maths = "➗ Maths", english = "📖 English", science = "🔬 Science", world = "🌍 World" }
local QUIZ_LEN = 5

-- MATHS: a fresh question every time, at the right level for each grade
local function wrongNumbers(ans, spread, avoidNeg)
	local seen, out = { [ans] = true }, {}
	for _ = 1, 60 do
		if #out == 3 then
			break
		end
		local w = ans + math.random(1, spread) * (math.random() < 0.5 and -1 or 1)
		if not seen[w] and not (avoidNeg and w < 0) then
			seen[w] = true
			table.insert(out, w)
		end
	end
	local k = 1
	while #out < 3 do
		if not seen[ans + spread + k] then
			seen[ans + spread + k] = true
			table.insert(out, ans + spread + k)
		end
		k += 1
	end
	return out
end
local function numQ(q, ans, spread, avoidNeg)
	local w = wrongNumbers(ans, spread, avoidNeg ~= false)
	return { q, tostring(ans), tostring(w[1]), tostring(w[2]), tostring(w[3]) }
end
local function mathsQ(g)
	local r = math.random
	local k = r(1, 4)
	if g == 1 then
		if k <= 2 then
			local a, b = r(1, 10), r(1, 9)
			return numQ(a .. " + " .. b .. " = ?", a + b, 3)
		elseif k == 3 then
			local a = r(6, 20)
			local b = r(1, a - 1)
			return numQ(a .. " − " .. b .. " = ?", a - b, 3)
		else
			local a = r(1, 19)
			return numQ("Which number comes after " .. a .. "?", a + 1, 3)
		end
	elseif g == 2 then
		if k == 1 then
			local a, b = r(11, 60), r(10, 39)
			return numQ(a .. " + " .. b .. " = ?", a + b, 10)
		elseif k == 2 then
			local a = r(30, 99)
			local b = r(10, a - 5)
			return numQ(a .. " − " .. b .. " = ?", a - b, 10)
		elseif k == 3 then
			local m = ({ 2, 5, 10 })[r(1, 3)]
			local a = r(1, 10)
			return numQ(a .. " × " .. m .. " = ?", a * m, m)
		else
			local a = r(2, 20) * 2
			return numQ("What is half of " .. a .. "?", a / 2, 4)
		end
	elseif g == 3 then
		if k <= 2 then
			local a, b = r(2, 10), r(2, 10)
			return numQ(a .. " × " .. b .. " = ?", a * b, math.max(3, a))
		elseif k == 3 then
			local b, c = r(2, 10), r(2, 10)
			return numQ((b * c) .. " ÷ " .. b .. " = ?", c, 3)
		else
			local a, b = r(100, 499), r(100, 399)
			return numQ(a .. " + " .. b .. " = ?", a + b, 20)
		end
	elseif g == 4 then
		if k == 1 then
			local a, b = r(12, 49), r(3, 9)
			return numQ(a .. " × " .. b .. " = ?", a * b, 12)
		elseif k == 2 then
			local d = ({ 2, 3, 4, 5, 10 })[r(1, 5)]
			local n = d * r(3, 12)
			return numQ("What is 1/" .. d .. " of " .. n .. "?", n / d, 4)
		elseif k == 3 then
			local a = r(101, 989)
			return numQ("Round " .. a .. " to the nearest 10.", math.floor(a / 10 + 0.5) * 10, 3) -- wrongs fixed below
		else
			local a, b = r(400, 999), r(100, 399)
			return numQ(a .. " − " .. b .. " = ?", a - b, 20)
		end
	elseif g == 5 then
		if k == 1 then
			local a, b = r(11, 25), r(11, 19)
			return numQ(a .. " × " .. b .. " = ?", a * b, 25)
		elseif k == 2 then
			-- decimals, in tenths
			local a, b = r(11, 59), r(11, 39)
			local ans = a + b
			local w = wrongNumbers(ans, 6, true)
			local function t(x)
				return string.format("%.1f", x / 10)
			end
			return { t(a) .. " + " .. t(b) .. " = ?", t(ans), t(w[1]), t(w[2]), t(w[3]) }
		elseif k == 3 then
			local d = r(5, 9)
			local a = r(1, d - 2)
			local b = r(1, d - 1 - a)
			return { a .. "/" .. d .. " + " .. b .. "/" .. d .. " = ?", (a + b) .. "/" .. d, (a + b) .. "/" .. (d * 2), (a + b + 1) .. "/" .. d, (math.max(1, b - a)) .. "/" .. (d + 1) }
		else
			local p = ({ 10, 20, 50 })[r(1, 3)]
			local n = r(2, 20) * 10
			return numQ(p .. "% of " .. n .. " = ?", n * p / 100, 10)
		end
	else
		if k == 1 then
			local p = ({ 25, 75, 15, 40 })[r(1, 4)]
			local n = r(1, 8) * 20
			return numQ(p .. "% of " .. n .. " = ?", n * p / 100, 6)
		elseif k == 2 then
			local x, y = r(1, 4), r(2, 5)
			local total = (x + y) * r(2, 6)
			return numQ("Share " .. total .. " sweets in the ratio " .. x .. " : " .. y .. ". How many in the BIGGER share?", total / (x + y) * math.max(x, y), 4)
		elseif k == 3 then
			local a, b = -r(2, 12), r(3, 15)
			return numQ("(" .. a .. ") + " .. b .. " = ?", a + b, 5, false)
		else
			local a, b, c = r(2, 9), r(2, 9), r(2, 9)
			local q = numQ(a .. " + " .. b .. " × " .. c .. " = ?", a + b * c, 6)
			if not table.find(q, tostring((a + b) * c)) then
				q[3] = tostring((a + b) * c) -- the classic mistake: adding first
			end
			return q
		end
	end
end

-- the answers shuffled, with the index of the right one
local function shuffledQ(q)
	local order = { 1, 2, 3, 4 }
	for i = 4, 2, -1 do
		local r = math.random(1, i)
		order[i], order[r] = order[r], order[i]
	end
	local shown, right = {}, 1
	for i, o in ipairs(order) do
		shown[i] = q[o + 1]
		if o == 1 then
			right = i
		end
	end
	return { q = q[1], options = shown, right = right }
end

promptHandlers.schoolClass = function(plr, zoneId)
	local s, d = Session[plr], Data[plr]
	local sc = WB.schools and WB.schools[zoneId]
	if not sc or s.zone ~= zoneId then
		return
	end
	if s.quiz and os.clock() - s.quiz.t < 180 then
		return
	end
	if os.clock() - (s.lastClass or -999) < 20 then
		notify(plr, "📚 The class is on a short break — come back in a moment!", "bad")
		return
	end
	s.classPick = { zone = zoneId, school = sc.name, t = os.clock() }
	ClientRE:FireClient(plr, "schoolPick", { school = sc.name, stars = d.quizStars or {}, grade = d.lastGrade or 1 })
end


local moonFlags = {}
promptHandlers.moonFlag = function(plr)
	local d, s = Data[plr], Session[plr]
	local root = getRoot(plr)
	if not root or s.zone ~= "space" then
		return
	end
	if moonFlags[plr] then
		moonFlags[plr]:Destroy()
	end
	local look = root.CFrame.LookVector
	local p = root.Position + Vector3.new(look.X, 0, look.Z).Unit * 6
	local m = Instance.new("Model")
	m.Name = plr.Name .. "_Flag"
	local base = Vector3.new(p.X, WB.zones.space.origin.Y, p.Z)
	local pole = Instance.new("Part")
	pole.Anchored = true
	pole.Size = Vector3.new(0.3, 10, 0.3)
	pole.CFrame = CFrame.new(base + Vector3.new(0, 5, 0))
	pole.Color = Color3.fromRGB(220, 220, 220)
	pole.Material = Enum.Material.Metal
	pole.Parent = m
	local cloth = Instance.new("Part")
	cloth.Anchored = true
	cloth.CanCollide = false
	cloth.Size = Vector3.new(0.15, 3.4, 5.4)
	cloth.CFrame = CFrame.new(base + Vector3.new(0, 8.2, 2.8))
	cloth.Color = Color3.fromHSV((plr.UserId % 360) / 360, 0.75, 0.9)
	cloth.Material = Enum.Material.Fabric
	cloth.Parent = m
	for _, face in ipairs({ Enum.NormalId.Left, Enum.NormalId.Right }) do
		local sg = Instance.new("SurfaceGui")
		sg.Face = face
		local t = Instance.new("TextLabel")
		t.Size = UDim2.fromScale(1, 1)
		t.BackgroundTransparency = 1
		t.TextScaled = true
		t.Font = Enum.Font.GothamBlack
		t.TextColor3 = Color3.new(1, 1, 1)
		t.TextStrokeTransparency = 0.3
		t.Text = "🚩 " .. plr.DisplayName
		t.Parent = sg
		sg.Parent = cloth
	end
	m.Parent = WB.zones.space.folder
	moonFlags[plr] = m
	if not s.flagPlanted then
		s.flagPlanted = true
		addXP(plr, 20, "Moon flag")
		d.followers += 5
		createPost(plr, "I planted my flag on the MOON 🚩🌙")
	end
	notify(plr, "🚩 You planted your flag on the Moon! Everyone can see it.", "good")
	sendState(plr)
end
Players.PlayerRemoving:Connect(function(plr)
	if moonFlags[plr] then
		moonFlags[plr]:Destroy()
		moonFlags[plr] = nil
	end
end)

promptHandlers.moonRock = function(plr, idx)
	local d, s = Data[plr], Session[plr]
	local rock = WB.moonRocks and WB.moonRocks[tonumber(idx) or 0]
	local root = getRoot(plr)
	if not rock or not root or (root.Position - rock.Position).Magnitude > 20 then
		return
	end
	s.rockCd = s.rockCd or {}
	local last = s.rockCd[idx]
	if last and os.clock() - last < 60 then
		notify(plr, "🪨 You already took this rock — it sparkles again in " .. math.ceil(60 - (os.clock() - last)) .. "s. Find another one!")
		return
	end
	s.rockCd[idx] = os.clock()
	d.moonRocks = (d.moonRocks or 0) + 1
	d.cash += 150
	addXP(plr, 10, "Moon rock")
	notify(plr, "🪨 Moon rock collected! +$150  (total " .. d.moonRocks .. ")", "good")
	if d.moonRocks == 12 then
		d.cash += 2000
		notify(plr, "🌙 MOON GEOLOGIST! 12 moon rocks collected. Bonus $2,000!", "good")
		createPost(plr, "Collected 12 moon rocks 🪨🌙 #space")
	end
	sendState(plr)
end

------------------------------------------------------------------
-- Burj Sky Tower lift
------------------------------------------------------------------
local function liftRide(plr, up)
	local s = Session[plr]
	local burj = WB.burj
	if not burj or s.lift or s.traveling then
		return
	end
	s.lift = true
	ClientRE:FireClient(plr, "lift", { up = up })
	task.delay(4.4, function()
		if Data[plr] then
			teleport(plr, up and burj.deck or burj.lobby)
			if up then
				notify(plr, "🌆 Welcome to the SKY DECK! Look out over Dubai — great place for a selfie or a Travel Vlog 🎥", "good")
				if not s.skyDeckXP then
					s.skyDeckXP = true
					addXP(plr, 30, "Sky Deck")
				end
			end
		end
		task.wait(1)
		s.lift = false
	end)
end
-- Paris iron tower lifts: arg = "from:to" (0 ground, 1 = 57 m, 2 = 115 m, 3 = summit 276 m)
local TOWER_NAMES = { [0] = "the ground", [1] = "the 1st floor", [2] = "the 2nd floor", [3] = "the SUMMIT" }
promptHandlers.towerLift = function(plr, arg)
	local s = Session[plr]
	if type(arg) ~= "string" or s.lift or s.traveling then
		return
	end
	-- other towers: "name:from:to" (e.g. the Sky Arch Tower in Riyadh)
	local liftName, la, lb = arg:match("^(%a+):(%d):(%d)$")
	if liftName then
		local L = WB.lifts and WB.lifts[liftName]
		la, lb = tonumber(la), tonumber(lb)
		if not (L and s.zone == L.zone and L.spots[lb] and L.heights[la]) then
			return
		end
		s.lift = true
		ClientRE:FireClient(plr, "lift", {
			up = lb > la, from = L.heights[la], to = L.heights[lb], unit = " m",
			text = (L.icon or "🛗") .. (lb > la and " ▲ Going up to " or " ▼ Going down to ") .. L.names[lb],
		})
		task.delay(4.4, function()
			if Data[plr] and s.zone == L.zone then
				teleport(plr, L.spots[lb])
				if lb > la then
					notify(plr, (L.msg and L.msg[lb]) or ("🌆 Welcome to " .. L.names[lb] .. " — " .. L.heights[lb] .. " m above the city! Take a selfie 📸"), "good")
					s.liftXP = s.liftXP or {}
					if not s.liftXP[liftName] then
						s.liftXP[liftName] = true
						addXP(plr, 40, L.xp or "Skybridge")
						createPost(plr, L.post or "Walking across the Kingdom Centre Sky Bridge 300 m above Riyadh 🌉🦅 Don't look down!")
					end
				end
			end
			task.wait(1)
			s.lift = false
		end)
		return
	end
	local T = WB.eiffel
	if not T or s.zone ~= "france" then
		return
	end
	local a, b = arg:match("^(%d):(%d)$")
	a, b = tonumber(a), tonumber(b)
	if not (a and b and T.spots[b]) then
		return
	end
	s.lift = true
	ClientRE:FireClient(plr, "lift", {
		up = b > a, from = T.heights[a], to = T.heights[b], unit = " m",
		text = (b > a and "🛗 ▲ Going up to " or "🛗 ▼ Going down to ") .. TOWER_NAMES[b],
	})
	task.delay(4.4, function()
		if Data[plr] and s.zone == "france" then
			teleport(plr, T.spots[b])
			if b == 3 then
				notify(plr, "🗼 You're at the TOP — 276 m above Paris! Take a selfie 📸", "good")
				if not s.towerTop then
					s.towerTop = true
					addXP(plr, 40, "Tower summit")
					createPost(plr, "On top of the iron tower in Paris 🗼✨ What a view!")
				end
			elseif b > 0 then
				notify(plr, "🗼 Welcome to " .. TOWER_NAMES[b] .. " (" .. T.heights[b] .. " m)!" .. (b == 1 and " Try standing on the glass floor 😱" or ""), "good")
			end
		end
		task.wait(1)
		s.lift = false
	end)
end

-- stadium VIP seats: sit down and watch the live match
promptHandlers.watchMatch = function(plr, zoneId)
	local seats = WB.vipSeats and WB.vipSeats[zoneId]
	local _, hum = getRoot(plr)
	if not seats or not hum or Session[plr].zone ~= zoneId then
		return
	end
	local free = {}
	for _, seat in ipairs(seats) do
		if not seat.Occupant then
			table.insert(free, seat)
		end
	end
	if #free == 0 then
		notify(plr, "🎟️ All VIP seats are taken — try again in a moment!", "bad")
		return
	end
	local seat = free[math.random(#free)]
	teleport(plr, seat.CFrame * CFrame.new(0, 3, 0))
	task.wait(0.3)
	if hum.Parent and not seat.Occupant then
		seat:Sit(hum)
	end
	notify(plr, "🎟️ Enjoy the match from the VIP seats! Jump to stand up.", "good")
end

promptHandlers.burjUp = function(plr)
	liftRide(plr, true)
end
promptHandlers.burjDown = function(plr)
	liftRide(plr, false)
end

-- London: ride a glass pod of the Thames Wheel (the ride itself plays on the player's screen)
promptHandlers.thamesWheel = function(plr)
	local W = WB.thamesWheel
	local s = Session[plr]
	if not (W and s) or s.zone ~= "london" or s.lift or s.traveling then
		return
	end
	s.lift = true
	local ride = {}
	s.wheelRide = ride
	ClientRE:FireClient(plr, "wheelRide", { model = W.model, arrive = W.arrive })
	task.delay(120, function()
		if s.wheelRide == ride then
			s.wheelRide = nil
			s.lift = false
		end
	end)
end

-- Burj Sky Tower glass capsule: the landing button opens a floor picker on the player's screen
promptHandlers.skyCapsule = function(plr, idx)
	local S = WB.skyCap
	local s = Session[plr]
	idx = tonumber(idx)
	if not (S and s and idx and S.stops[idx]) or s.zone ~= "dubai" or s.lift or s.traveling then
		return
	end
	local list = {}
	for i, st in ipairs(S.stops) do
		list[i] = { name = st.name, short = st.short, floor = st.floor, m = st.m, info = st.info }
	end
	ClientRE:FireClient(plr, "capsuleMenu", { from = idx, stops = list })
end

------------------------------------------------------------------
-- Client actions
------------------------------------------------------------------
local actions = {}

------------------------------------------------------------------
-- Dubai Gold Souk 🪙: buy and sell gold. The price moves every 15 seconds (sometimes a lot!),
-- and the shop buys gold back a little cheaper than it sells it — buy low, sell high to make a profit.
------------------------------------------------------------------
local GOLD = { price = 60, base = 60, history = {} }
for i = 1, 24 do
	GOLD.history[i] = GOLD.price
end
local GOLD_BUYBACK = 0.96 -- the shop pays 96% of its selling price when it buys your gold back
local GOLD_AMOUNTS = { [1] = true, [5] = true, [10] = true, [50] = true }
local function goldSellPrice()
	return math.floor(GOLD.price * GOLD_BUYBACK * 100 + 0.5) / 100
end
local function goldInfo(plr)
	local d = Data[plr]
	return { price = GOLD.price, sell = goldSellPrice(), history = GOLD.history, grams = d.gold or 0, cost = d.goldCost or 0, cash = d.cash }
end
local function goldBoardText()
	local h = GOLD.history
	local prev = h[#h - 1] or GOLD.price
	local arrow = GOLD.price > prev and "▲" or (GOLD.price < prev and "▼" or "•")
	return string.format("GOLD TODAY  %s\n$%.2f per gram", arrow, GOLD.price)
end
task.spawn(function()
	while true do
		task.wait(15)
		local drift = (GOLD.base - GOLD.price) * 0.05 -- the price always drifts back towards normal
		local move = GOLD.price * (math.random() - 0.5) * 0.06
		if math.random() < 0.1 then
			move *= 3 -- big news: the market jumps!
		end
		GOLD.price = math.clamp(math.floor((GOLD.price + drift + move) * 100 + 0.5) / 100, 35, 95)
		table.insert(GOLD.history, GOLD.price)
		if #GOLD.history > 24 then
			table.remove(GOLD.history, 1)
		end
		for _, t in ipairs(WB.goldBoards or {}) do
			pcall(function()
				t.Text = goldBoardText()
			end)
		end
		for _, plr in ipairs(Players:GetPlayers()) do
			local s = Session[plr]
			if s and s.goldOpen and Data[plr] then
				ClientRE:FireClient(plr, "goldShop", goldInfo(plr))
			end
		end
	end
end)
task.delay(5, function()
	for _, t in ipairs(WB.goldBoards or {}) do
		pcall(function()
			t.Text = goldBoardText()
		end)
	end
end)

local function nearGold(plr)
	local root = getRoot(plr)
	local G = WB.goldSouk
	return root and G and Session[plr].zone == G.zone and (root.Position - G.center).Magnitude < 90
end

promptHandlers.goldShop = function(plr)
	if not nearGold(plr) then
		return
	end
	Session[plr].goldOpen = true
	local info = goldInfo(plr)
	info.open = true
	ClientRE:FireClient(plr, "goldShop", info)
end

actions.goldClose = function(plr)
	Session[plr].goldOpen = nil
end

actions.goldTrade = function(plr, kind, grams)
	local s, d = Session[plr], Data[plr]
	if not s.goldOpen or not nearGold(plr) then
		return
	end
	if os.clock() - (s.lastGoldTrade or 0) < 0.4 then
		return
	end
	s.lastGoldTrade = os.clock()
	d.gold, d.goldCost = d.gold or 0, d.goldCost or 0
	local msg
	if kind == "buy" and GOLD_AMOUNTS[grams] then
		local cost = math.ceil(GOLD.price * grams)
		if not trySpend(plr, cost) then
			return
		end
		d.gold += grams
		d.goldCost += cost
		msg = "🪙 You bought " .. grams .. " g of gold for $" .. fmt(cost)
		if not d.goldBought then
			d.goldBought = true
			addXP(plr, 20, "First gold")
		end
	elseif kind == "sell" then
		if grams == "all" then
			grams = d.gold
		end
		if not (GOLD_AMOUNTS[grams] or grams == d.gold) or grams < 1 or grams > d.gold then
			return
		end
		local pay = math.floor(goldSellPrice() * grams)
		local paid = d.goldCost * grams / d.gold -- what this gold cost you
		d.goldCost = math.max(0, d.goldCost - paid)
		d.gold -= grams
		if d.gold == 0 then
			d.goldCost = 0
		end
		d.cash += pay
		local profit = math.floor(pay - paid + 0.5)
		if profit > 0 then
			msg = "💰 Sold " .. grams .. " g for $" .. fmt(pay) .. " — PROFIT +$" .. fmt(profit) .. "!"
			if not d.goldProfit then
				d.goldProfit = true
				addXP(plr, 50, "First gold profit")
				createPost(plr, "Bought gold LOW and sold it HIGH at the Dubai Gold Souk 🪙📈 +$" .. fmt(profit) .. " profit!")
			end
		elseif profit < 0 then
			msg = "📉 Sold " .. grams .. " g for $" .. fmt(pay) .. " — that's $" .. fmt(-profit) .. " less than you paid. Buy low, sell high!"
		else
			msg = "🪙 Sold " .. grams .. " g for $" .. fmt(pay)
		end
	else
		return
	end
	sendState(plr)
	local info = goldInfo(plr)
	info.msg = msg
	ClientRE:FireClient(plr, "goldShop", info)
end

------------------------------------------------------------------
-- Parachute Catch 🪂🎁 (Dubai beach): 60 seconds to catch the gifts floating down
------------------------------------------------------------------
promptHandlers.catchGame = function(plr)
	local s = Session[plr]
	local G = WB.catchGame
	local root, hum = getRoot(plr)
	if not (G and root and hum) or s.zone ~= G.zone or s.catch or s.parasail or s.camel or s.tour or s.drill then
		return
	end
	if (root.Position - G.booth).Magnitude > 40 then
		return
	end
	if os.clock() - (s.lastCatch or -999) < 6 then
		notify(plr, "🪂 The next round is being loaded into the plane — one moment!", "bad")
		return
	end
	if hum.SeatPart then
		hum.Sit = false
	end
	local round = { t0 = os.clock() }
	s.catch = round
	task.delay(120, function()
		if s.catch == round then
			s.catch = nil
		end
	end)
	ClientRE:FireClient(plr, "catchGame", { center = G.center, size = G.size, duration = 60, best = Data[plr].bestCatch or 0 })
end

actions.catchDone = function(plr, score)
	local s, d = Session[plr], Data[plr]
	local g = s.catch
	if not g or type(score) ~= "number" then
		return
	end
	s.catch = nil
	s.lastCatch = os.clock()
	if os.clock() - g.t0 < 50 then
		return
	end
	local n = math.clamp(math.floor(score), 0, 150)
	local cash = n * 4
	d.cash += cash
	addXP(plr, math.min(60, 10 + math.floor(n / 2)), "Parachute Catch")
	local msg = "🪂 " .. n .. " points! +$" .. cash
	if n > (d.bestCatch or 0) then
		if (d.bestCatch or 0) > 0 then
			msg ..= "  🏆 NEW BEST!"
		end
		d.bestCatch = n
	end
	if not d.catchPlayed then
		d.catchPlayed = true
		createPost(plr, "Parachute Catch on the Dubai beach 🪂🎁 I scored " .. n .. " points!")
	end
	notify(plr, msg, "good")
	sendState(plr)
end

------------------------------------------------------------------
-- Camel rides 🐪: hop on a saddled camel and walk it anywhere (Riyadh desert, Egypt pyramids).
-- The camel is welded under your character (so everyone sees you ride it) and you walk it with
-- your normal controls; each screen animates its legs (Camels.lua).
------------------------------------------------------------------
local function findCamel(id)
	for _, c in ipairs(WB.camels or {}) do
		if c.id == id then
			return c
		end
	end
end

local function releaseCamel(plr)
	local s = Session[plr]
	local ride = s and s.camel
	if not ride then
		return
	end
	s.camel = nil
	if ride.model then
		ride.model:Destroy()
	end
	-- the camel goes back to where it was waiting
	if ride.home and ride.home.model then
		ride.home.model.Parent = ride.home.folder
		ride.home.taken = nil
	end
	if plr.Parent then
		ClientRE:FireClient(plr, "camelOff")
	end
end

promptHandlers.rideCamel = function(plr, id)
	local s = Session[plr]
	local home = findCamel(id)
	local root, hum = getRoot(plr)
	if not (home and root and hum) or home.taken or s.camel or s.zone ~= home.zone then
		return
	end
	if s.tour or s.race or s.drill or s.parasail or s.traveling or s.taxi or s.lift or s.penalty then
		return
	end
	if (root.Position - home.model.PrimaryPart.Position).Magnitude > 25 then
		return
	end
	if hum.SeatPart then
		hum.Sit = false
		task.wait(0.15)
	end
	-- the waiting camel steps out; your own riding camel appears under you
	home.taken = plr
	home.model.Parent = nil
	local look = root.CFrame.LookVector
	local yaw = math.atan2(-look.X, -look.Z)
	local h = home.model:GetAttribute("RiderHeight") or 10
	local ground = CFrame.new(root.Position - Vector3.new(0, hum.HipHeight + root.Size.Y / 2, 0)) * CFrame.Angles(0, yaw, 0)
	local m = WB.buildCamel(ground, { saddle = true, rig = true })
	m.Name = "RidingCamel"
	for _, p in ipairs(m:GetDescendants()) do
		if p:IsA("BasePart") then
			p.Anchored = false
			p.Massless = true
			p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
		end
	end
	-- lift the rider into the saddle, then fix the camel under them
	plr.Character:PivotTo(ground * CFrame.new(0, h, 0))
	local w = Instance.new("Weld")
	w.Name = "CamelWeld"
	w.Part0 = root
	w.Part1 = m.PrimaryPart
	w.C0 = CFrame.new(0, -h, 0)
	w.Parent = m.PrimaryPart
	m.Parent = plr.Character
	CollectionService:AddTag(m, "RidingCamel")
	local ride = { model = m, home = home }
	s.camel = ride
	ClientRE:FireClient(plr, "camelRide", { h = h })
	notify(plr, "🐪 Walk your camel with the normal controls! Hold Shift / R2 to trot. Jump to get off.", "good")
	local d = Data[plr]
	if not d.camelRide then
		d.camelRide = true
		addXP(plr, 40, "First camel ride")
		createPost(plr, "Riding a CAMEL through the desert 🐪🏜️ it's so tall up here!")
		sendState(plr)
	end
	-- safety net: give the camel back if you leave the city, reset, or the camel vanished
	task.spawn(function()
		while s.camel == ride do
			task.wait(1)
			local c = plr.Parent and plr.Character
			if not (c and m.Parent == c and m.PrimaryPart and c:FindFirstChild("HumanoidRootPart")) or s.zone ~= home.zone then
				releaseCamel(plr)
			end
		end
	end)
end

actions.camelOff = function(plr)
	releaseCamel(plr)
end

------------------------------------------------------------------
-- Dubai water sports 🪂🏍️: parasailing high over the sea, jet skis
------------------------------------------------------------------
promptHandlers.jetski = function(plr)
	local s, d = Session[plr], Data[plr]
	local WS = WB.waterSports
	local root, hum = getRoot(plr)
	if not (WS and root and hum) or s.zone ~= WS.zone or s.tour or s.race or s.parasail then
		return
	end
	if (root.Position - WS.jetSpawn.Position).Magnitude > 160 then
		return
	end
	launchCraft(plr, WB.buildJetSki(WS.jetSpawn), JETSKI_SPEED, "Ride 🏍️")
	notify(plr, "🏍️ Your jet ski is ready! W/S speed, A/D steer (controller: triggers + left stick). Jump to get off.", "good")
	if not d.jetski then
		d.jetski = true
		addXP(plr, 40, "First jet ski ride")
		createPost(plr, "Jet ski in DUBAI 🏍️🌊💨 full speed past the Palm island!")
		sendState(plr)
	end
end

local function removeParasail(plr)
	local c = plr.Character
	local p = c and c:FindFirstChild("Parasail")
	if p then
		p:Destroy()
	end
end

promptHandlers.parasail = function(plr)
	local s = Session[plr]
	local WS = WB.waterSports
	local root, hum = getRoot(plr)
	if not (WS and root and hum) or s.zone ~= WS.zone or s.parasail or s.tour or s.race or s.drill or s.penalty or s.traveling or s.taxi or s.lift then
		return
	end
	if (root.Position - WS.launch).Magnitude > 160 then
		return
	end
	if os.clock() - (s.lastParasail or -999) < 6 then
		notify(plr, "🪂 The crew is packing the parachute — try again in a few seconds!", "bad")
		return
	end
	if hum.SeatPart then
		hum.Sit = false
		task.wait(0.15)
	end
	removeParasail(plr)
	local ride = { t0 = os.clock() }
	s.parasail = ride
	-- the canopy is welded to your character, so everybody on the beach sees you fly
	local chute = WB.buildParasailChute(root.CFrame * CFrame.new(0, 4.4, 0), WB.PARA_PALETTES[math.random(#WB.PARA_PALETTES)])
	for _, p in ipairs(chute:GetDescendants()) do
		if p:IsA("BasePart") then
			p.Anchored = false
			p.Massless = true
			p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
			local w = Instance.new("WeldConstraint")
			w.Part0 = root
			w.Part1 = p
			w.Parent = p
		end
	end
	chute.Parent = plr.Character
	-- safety net: never stay "parasailing" forever (the client crashed, reset...)
	task.delay(330, function()
		if s.parasail == ride then
			s.parasail = nil
			removeParasail(plr)
		end
	end)
	ClientRE:FireClient(plr, "parasail", { land = WS.land })
	notify(plr, "🪂 Hold on tight — the boat is pulling you up into the sky!", "good")
end

actions.parasailDone = function(plr, finished, rings)
	local s, d = Session[plr], Data[plr]
	local ride = s.parasail
	if not ride then
		return
	end
	s.parasail = nil
	s.lastParasail = os.clock()
	removeParasail(plr)
	local WS = WB.waterSports
	if WS and s.zone == WS.zone then
		teleport(plr, WS.land)
	end
	if finished ~= true or os.clock() - ride.t0 < 45 then
		return
	end
	local n = math.clamp(math.floor(tonumber(rings) or 0), 0, 8)
	local cash = 100 + n * 20 + (n == 8 and 100 or 0)
	d.cash += cash
	d.parasails = (d.parasails or 0) + 1
	addXP(plr, 30 + n * 5, "Parasailing")
	if d.parasails == 1 then
		addXP(plr, 80, "First parasail flight")
		d.followers += 25
		createPost(plr, "PARASAILING over Dubai 🪂🌊 I could see the whole city, the Palm island and the giant tower!!")
	end
	notify(plr, "🪂 What a flight! " .. n .. "/8 golden rings  +$" .. cash .. (n == 8 and "  ALL RINGS! 🌟" or ""), "good")
	sendState(plr)
end

------------------------------------------------------------------
-- La Granja Football Academy ⚽: dribbling slalom + shooting practice
------------------------------------------------------------------
promptHandlers.academyDrill = function(plr, kind)
	local s = Session[plr]
	local A = WB.academy
	local root, hum = getRoot(plr)
	if not (A and root and hum) or s.zone ~= A.zone or s.drill or s.tour or s.race or s.penalty or s.traveling then
		return
	end
	if os.clock() - (s.lastDrill or -999) < 12 then
		notify(plr, "⚽ Catch your breath — the next drill starts in a few seconds!", "bad")
		return
	end
	if hum.SeatPart then
		hum.Sit = false
		task.wait(0.1)
	end
	local drill
	if kind == "dribble" then
		drill = { kind = "dribble", t0 = os.clock() }
		local st = A.drillStart.Position + Vector3.new(0, 3, 0)
		teleport(plr, CFrame.lookAt(st, Vector3.new(A.gates[1].X, st.Y, A.gates[1].Z)))
		ClientRE:FireClient(plr, "academyDrill", { kind = "dribble", gates = A.gates, limit = 90 })
	elseif kind == "shoot" then
		drill = { kind = "shoot", t0 = os.clock() }
		teleport(plr, A.shootCf)
		ClientRE:FireClient(plr, "academyDrill", { kind = "shoot", ball = A.ball, goal = A.goal, right = A.goalRight, shots = 5 })
	else
		return
	end
	s.drill = drill
	task.delay(150, function()
		if s.drill == drill then
			s.drill = nil
		end
	end)
end

actions.academyDrillDone = function(plr, result)
	local s, d = Session[plr], Data[plr]
	local dr = s.drill
	if not dr or type(result) ~= "number" then
		return
	end
	s.drill = nil
	s.lastDrill = os.clock()
	local el = os.clock() - dr.t0
	local cash, xp, msg
	if dr.kind == "dribble" then
		if el < #WB.academy.gates * 0.9 or el > 160 then
			return
		end
		local t = math.floor(math.max(result, 1) * 10 + 0.5) / 10
		cash = 60 + (t < 35 and 60 or (t < 50 and 30 or 0))
		xp = 30
		msg = "⚽ Slalom done in " .. t .. " s! +$" .. cash
		if (d.bestDrill or 0) == 0 or t < d.bestDrill then
			d.bestDrill = t
			msg = msg .. "  🏅 New personal best!"
		end
	else
		if el < 8 then
			return
		end
		local goals = math.clamp(math.floor(result), 0, 5)
		cash = goals * 25 + (goals == 5 and 75 or 0)
		xp = 15 + goals * 8
		msg = "🥅 " .. goals .. " / 5 goals! +$" .. cash .. (goals == 5 and "  PERFECT! 🔥" or "")
	end
	d.cash += cash
	addXP(plr, xp, "Football training")
	notify(plr, msg, "good")
	if not d.academy then
		d.academy = true
		createPost(plr, "Training at La Granja Football Academy ⚽🔥 future superstar!")
	end
	sendState(plr)
end

actions.academyDrillQuit = function(plr)
	Session[plr].drill = nil
end

-- school class: the grade + subject you picked starts the quiz
actions.schoolStart = function(plr, grade, subject)
	local s, d = Session[plr], Data[plr]
	local pick = s.classPick
	grade = tonumber(grade)
	if not pick or os.clock() - pick.t > 300 or s.zone ~= pick.zone or not QUIZ_SUBJECTS[subject] or not grade then
		return
	end
	grade = math.clamp(math.floor(grade), 1, 6)
	s.classPick = nil
	d.lastGrade = grade
	local qs = {}
	if subject == "maths" then
		local seen = {}
		while #qs < QUIZ_LEN do
			local q = mathsQ(grade)
			if not seen[q[1]] then
				seen[q[1]] = true
				-- rounding questions: make the wrong answers plausible (off by ten, not rounded)
				if string.find(q[1], "^Round") then
					local ans = tonumber(q[2])
					q[3], q[4], q[5] = tostring(ans + 10), tostring(ans - 10), tostring(tonumber(string.match(q[1], "%d+")))
					if q[5] == q[2] then
						q[5] = tostring(ans + 20)
					end
				end
				table.insert(qs, shuffledQ(q))
			end
		end
	else
		local bank = QUIZ_BANK[subject][grade]
		local idx = {}
		for i = 1, #bank do
			idx[i] = i
		end
		for k = 1, math.min(QUIZ_LEN, #bank) do
			local j = math.random(k, #bank)
			idx[k], idx[j] = idx[j], idx[k]
			table.insert(qs, shuffledQ(bank[idx[k]]))
		end
	end
	s.quiz = { qs = qs, i = 1, score = 0, school = pick.school, zone = pick.zone, t = os.clock(), grade = grade, subject = subject, total = #qs }
	ClientRE:FireClient(plr, "schoolQuiz", {
		school = pick.school, title = "Grade " .. grade .. " • " .. QUIZ_SUBJECTS[subject],
		n = 1, total = #qs, q = qs[1].q, options = qs[1].options,
	})
end

-- school class quiz answers (the class itself starts from promptHandlers.schoolClass)
actions.schoolAnswer = function(plr, choice)
	local s, d = Session[plr], Data[plr]
	local qz = s.quiz
	if not qz or type(choice) ~= "number" then
		return
	end
	local cur = qz.qs[qz.i]
	local ok = choice == cur.right
	if ok then
		qz.score += 1
	end
	qz.i += 1
	local nextQ = qz.qs[qz.i]
	local payload = { ok = ok, right = cur.right }
	if nextQ then
		payload.nextQ = { n = qz.i, total = qz.total, q = nextQ.q, options = nextQ.options }
	else
		s.quiz = nil
		s.lastClass = os.clock()
		if qz.bn then
			-- 🇧🇩 the Bengali lesson at College Street's পাঠশালা
			local star = qz.score == qz.total
			local cash = qz.score * 8 + (star and 30 or 0)
			d.cash += cash
			addXP(plr, 6 + qz.score * 3, "বাংলা শেখা ✏️")
			d.quizStars = d.quizStars or {}
			local newStar = star and not d.quizStars.bn
			if star then
				d.quizStars.bn = true
				if newStar then
					createPost(plr, "বাংলা পাঠশালায় সব উত্তর ঠিক! ⭐ আমি বাংলা শিখছি ✏️ #কলকাতা")
				end
			end
			payload.done = { score = qz.score, total = qz.total, cash = cash, star = star, newStar = newStar }
			sendState(plr)
			ClientRE:FireClient(plr, "schoolResult", payload)
			return
		end
		-- harder grades pay more; all right = a gold star for that grade and subject
		local g = qz.grade or 1
		local star = qz.score == qz.total
		local cash = qz.score * (15 + g * 5) + (star and (40 + g * 10) or 0)
		d.cash += cash
		addXP(plr, 8 + qz.score * (3 + g), "School class")
		local key = g .. "_" .. (qz.subject or "")
		d.quizStars = d.quizStars or {}
		local newStar = star and not d.quizStars[key]
		if star then
			d.quizStars[key] = true
		end
		payload.done = { score = qz.score, total = qz.total, cash = cash, star = star, newStar = newStar }
		d.schools = d.schools or {}
		if not table.find(d.schools, qz.zone) then
			table.insert(d.schools, qz.zone)
			addXP(plr, 60, "New school visited")
			createPost(plr, "First day at " .. qz.school .. " 🏫📚 " .. (star and (qz.score .. "/" .. qz.total .. " — STAR STUDENT ⭐") or "Class was fun!"))
		end
		sendState(plr)
	end
	ClientRE:FireClient(plr, "schoolResult", payload)
end

actions.schoolQuit = function(plr)
	Session[plr].quiz = nil
end


------------------------------------------------------------------
-- Taxi 🚕 (to the airport and to the sights of each city)
------------------------------------------------------------------
local TAXI_FARE = 20
local taxiRay = RaycastParams.new()
taxiRay.FilterType = Enum.RaycastFilterType.Exclude
local function groundAt(pos)
	local list = { workspace:FindFirstChild("Traffic"), workspace:FindFirstChild("People"), workspace:FindFirstChild("Pets") }
	for _, p in ipairs(Players:GetPlayers()) do
		table.insert(list, p.Character)
	end
	taxiRay.FilterDescendantsInstances = list
	-- look down from above, but skip roofs, canopies and bridges high over the spot, so you land on the ground
	local first
	for _ = 1, 8 do
		local hit = workspace:Raycast(pos + Vector3.new(0, 120, 0), Vector3.new(0, -260, 0), taxiRay)
		if not hit then
			break
		end
		first = first or hit
		if hit.Instance == workspace.Terrain or hit.Position.Y <= pos.Y + 12 then
			return hit.Position
		end
		table.insert(list, hit.Instance)
		taxiRay.FilterDescendantsInstances = list
	end
	return first and first.Position or pos
end

actions.taxi = function(plr, idx)
	local s = Session[plr]
	local zone = WB.zones[s.zone]
	local dest = zone and zone.taxi and zone.taxi[tonumber(idx) or 0]
	if not dest or s.traveling or s.taxi or s.penalty or s.lift or s.parasail then
		return
	end
	releaseCamel(plr)
	if s.tour then
		notify(plr, "🛶 Finish the boat tour first (or press Leave tour)!", "bad")
		return
	end
	if s.race then
		notify(plr, "🏁 Finish or quit the race first!", "bad")
		return
	end
	local fare = s.zone == "space" and 0 or TAXI_FARE
	if fare > 0 and not trySpend(plr, fare) then
		return
	end
	s.taxi = true
	ClientRE:FireClient(plr, "taxiRide", { name = dest.name, moon = s.zone == "space", plane = dest.plane })
	task.delay(3.2, function()
		if Data[plr] and Session[plr] == s and s.zone == zone.id and not s.traveling then
			if dest.cf then
				teleport(plr, dest.cf)
			else
				local p = groundAt(dest.pos)
				teleport(plr, CFrame.new(p + Vector3.new(0, 4, 0)))
			end
			notify(plr, "📍 Here you are: " .. dest.name .. "!" .. (fare > 0 and (" That's $" .. fare .. ", thanks!") or ""), "good")
			sendState(plr)
		end
		s.taxi = false
	end)
end

------------------------------------------------------------------
-- Amazon jungle boat tour 🛶 (part of the Brazil zone)
------------------------------------------------------------------
local function taxiIndex(zoneId, name)
	local zone = WB.zones[zoneId]
	for i, t in ipairs(zone and zone.taxi or {}) do
		if string.find(t.name, name, 1, true) then
			return i
		end
	end
end
promptHandlers.amazonTrip = function(plr)
	if Session[plr].zone ~= "brazil" then
		return
	end
	local i = taxiIndex("brazil", "Amazon")
	if i then
		actions.taxi(plr, i)
	end
end
promptHandlers.amazonBack = function(plr)
	if Session[plr].zone == "brazil" and not Session[plr].tour then
		actions.taxi(plr, 1)
	end
end
promptHandlers.amazonTour = function(plr)
	local s = Session[plr]
	local AM = WB.amazon
	if not AM or s.zone ~= "brazil" or s.tour or s.traveling or s.taxi or s.lift then
		return
	end
	local started = os.clock()
	s.tour = started
	-- safety net: never stay "on tour" forever (e.g. the client crashed or reset)
	task.delay(600, function()
		if s.tour == started then
			s.tour = nil
		end
	end)
	ClientRE:FireClient(plr, "amazonTour", { path = AM.path, pois = AM.pois })
	notify(plr, "🛶 All aboard! Look out for animals on both sides of the river…", "good")
end
-- a swimmer got away from a caiman / anaconda in the Amazon (small XP, at most once a minute)
actions.amazonEscape = function(plr, what)
	local s = Session[plr]
	local root = getRoot(plr)
	local c = workspace:GetAttribute("AmazonCenter")
	if not (s and root) or s.zone ~= "brazil" or typeof(c) ~= "Vector3" or (root.Position - c).Magnitude > 900 then
		return
	end
	if os.clock() - (s.lastEscape or -999) < 60 then
		return
	end
	s.lastEscape = os.clock()
	addXP(plr, 15, "Escaped a " .. (what == "anaconda" and "anaconda" or "caiman"))
	if not s.escapePosted then
		s.escapePosted = true
		createPost(plr, what == "anaconda" and "I just out-swam an ANACONDA in the Amazon 🐍😱🏊" or "A CAIMAN chased me in the Amazon river and I ESCAPED 🐊😱🏊")
	end
	sendState(plr)
end

-- "Back to the lodge" button while you are out in the Amazon (swimming, walking on the banks)
actions.amazonLodge = function(plr)
	local s = Session[plr]
	local root = getRoot(plr)
	local c = workspace:GetAttribute("AmazonCenter")
	if not (s and root and WB.amazon) or s.tour or s.zone ~= "brazil" or typeof(c) ~= "Vector3" or (root.Position - c).Magnitude > 900 then
		return
	end
	if os.clock() - (s.lastLodge or -999) < 3 then
		return
	end
	s.lastLodge = os.clock()
	root.AssemblyLinearVelocity = Vector3.zero
	plr.Character:PivotTo(WB.amazon.lodgeCf)
	notify(plr, "🛖 Back at the jungle lodge. Phew!", "good")
end

actions.amazonDone = function(plr, finished)
	local d, s = Data[plr], Session[plr]
	if not s.tour then
		return
	end
	local took = os.clock() - s.tour
	s.tour = nil
	if WB.amazon and s.zone == "brazil" then
		teleport(plr, WB.amazon.lodgeCf)
	end
	if finished == true and took > 30 then
		d.amazonTours = (d.amazonTours or 0) + 1
		if d.amazonTours == 1 then
			d.cash += 1000
			d.followers += 40
			addXP(plr, 120, "Amazon explorer")
			notify(plr, "🌿 AMAZON EXPLORER! You saw jaguars, anacondas and pink dolphins. +$1,000 +40 followers", "good")
			createPost(plr, "Just did a boat tour on the AMAZON river 🛶🐍🐆🐬 I saw an ANACONDA!!")
		else
			d.cash += 150
			addXP(plr, 25, "Amazon tour")
			notify(plr, "🛶 Great tour! +$150 (" .. d.amazonTours .. " tours)", "good")
		end
		sendState(plr)
	end
end

------------------------------------------------------------------
-- Daily reward
------------------------------------------------------------------
actions.claimDaily = function(plr)
	local d, s = Data[plr], Session[plr]
	if not s.dailyReady or d.lastDaily >= today() then
		return
	end
	s.dailyReady = false
	if d.lastDaily == today() - 1 then
		d.streak += 1
	else
		d.streak = 1
	end
	d.lastDaily = today()
	local day = ((d.streak - 1) % 7) + 1
	local reward = DAILY_REWARDS[day]
	local extra = ""
	if day == 7 then
		if not table.find(d.accs, "crown") then
			table.insert(d.accs, "crown")
			extra = " + a FREE 👑 Royal Crown (wear it in 📱 Closet)"
		else
			reward += 5000
			extra = " + $5,000 week bonus"
		end
	end
	d.cash += reward
	notify(plr, "🎁 Day " .. day .. " reward: $" .. fmt(reward) .. extra .. "  🔥 Streak: " .. d.streak .. " days", "good")
	addXP(plr, 25 + day * 15, "Daily reward")
	saveData(plr)
end

------------------------------------------------------------------
-- Street race (Sunny City)
------------------------------------------------------------------
local RENTAL = { id = "rental", name = "Race Rental", price = 0, speed = 70, color = Color3.fromRGB(230, 60, 40), style = "super" }

local function endRace(plr, info)
	local s = Session[plr]
	if not s or not s.race then
		return
	end
	s.race = nil
	if plr.Parent then
		ClientRE:FireClient(plr, "raceEnd", info or { quit = true })
		sendState(plr)
	end
end

promptHandlers.startRace = function(plr)
	local d, s = Data[plr], Session[plr]
	local race = WB.race
	local root, hum = getRoot(plr)
	if not (race and root and hum) or s.race or s.traveling or s.zone ~= "home" then
		return
	end
	if s.penalty then
		endPenalty(plr, true)
	end
	-- race in your fastest car, or a free rental supercar
	local def = RENTAL
	for _, id in ipairs(d.cars) do
		local c = carById[id]
		if c and c.speed > def.speed then
			def = c
		end
	end
	if s.vehicle then
		s.vehicle:Destroy()
		s.vehicle = nil
	end
	if hum.SeatPart then
		hum.Sit = false
		task.wait(0.15)
	end
	local model = WB.buildCar(def, race.start, false)
	setupVehicle(model, def.speed, false, plr)
	model.Name = plr.Name .. "_Vehicle"
	s.vehicle = model
	local seat = model:FindFirstChild("DriverSeat")
	local carRoot = model.PrimaryPart
	carRoot.Anchored = true
	task.wait(0.1)
	if seat and hum.Parent then
		seat:Sit(hum)
	end
	local token = {}
	s.race = { token = token, startT = os.clock() + 3, nextCp = 1 }
	local cps = {}
	for _, v in ipairs(race.checkpoints) do
		table.insert(cps, v)
	end
	ClientRE:FireClient(plr, "raceStart", { checkpoints = cps, countdown = 3, best = d.bestRace, car = def.name })
	notify(plr, "🏁 Street race in your " .. def.name .. "! Drive through all the checkpoints, as fast as you can!", "good")
	sendState(plr)
	task.delay(3, function()
		if carRoot.Parent then
			carRoot.Anchored = false
			pcall(function()
				carRoot:SetNetworkOwner(plr)
			end)
		end
	end)
	task.delay(240, function()
		if s.race and s.race.token == token then
			notify(plr, "⏱ Race timed out.", "bad")
			endRace(plr)
		end
	end)
end

actions.raceCP = function(plr, idx)
	local d, s = Data[plr], Session[plr]
	local r = s.race
	local race = WB.race
	local root = getRoot(plr)
	if not (r and race and root) or idx ~= r.nextCp then
		return
	end
	local cp = race.checkpoints[idx]
	if not cp or (root.Position - cp).Magnitude > 50 or os.clock() < r.startT then
		return
	end
	r.nextCp += 1
	if idx < #race.checkpoints then
		return
	end
	local t = os.clock() - r.startT
	if t < race.minTime then
		endRace(plr, { quit = true })
		return
	end
	t = math.floor(t * 100 + 0.5) / 100
	d.races += 1
	local cash = 250 + math.max(0, math.floor((60 - t) * 15))
	local newBest = d.bestRace == 0 or t < d.bestRace
	if newBest then
		d.bestRace = t
		cash += 500
	end
	d.cash += cash
	endRace(plr, { time = t, best = d.bestRace, newBest = newBest, cash = cash })
	addXP(plr, 60, "Street race")
	for _, other in ipairs(Players:GetPlayers()) do
		if other ~= plr then
			notify(other, "🏁 " .. plr.DisplayName .. " finished the Sunny City street race in " .. string.format("%.2f", t) .. "s!")
		end
	end
end

actions.raceQuit = function(plr)
	endRace(plr)
end

local function taxiLists()
	local out = {}
	for _, z in ipairs(WB.ZONE_LIST) do
		if z.taxi then
			out[z.id] = {}
			for i, t in ipairs(z.taxi) do
				out[z.id][i] = { name = t.name, desc = t.desc or "", pos = t.pos or (t.cf and t.cf.Position) }
			end
		end
	end
	return out
end

actions.ready = function(plr)
	local zones = {}
	for _, z in ipairs(WB.ZONE_LIST) do
		table.insert(zones, { id = z.id, name = z.name, emoji = z.emoji })
	end
	ClientRE:FireClient(plr, "init", {
		zones = zones, cars = CATALOG.CARS, jet = CATALOG.JET, hairstyles = WB.HAIRSTYLES,
		hairColors = CATALOG.HAIR_COLORS, topics = CATALOG.VIDEO_TOPICS,
		pets = CATALOG.PETS, outfits = CATALOG.OUTFITS, accessories = CATALOG.ACCESSORIES,
		isStudio = RunService:IsStudio(), taxi = taxiLists(), taxiFare = TAXI_FARE,
		prices = {
			flight = CATALOG.FLIGHT_PRICE, moon = CATALOG.MOON_PRICE, gs = CATALOG.GS_PRICE, haircut = CATALOG.HAIRCUT_PRICE,
			house = CATALOG.HOUSE_PRICE, ship = CATALOG.SHIP_PRICE,
		},
	})
	local feed = {}
	for i = 1, math.min(20, #posts) do
		table.insert(feed, publicPost(posts[i]))
	end
	ClientRE:FireClient(plr, "feed", feed)
	sendState(plr)
end

actions.setMapHidden = function(plr, on)
	local d = Data[plr]
	if d and type(on) == "boolean" then
		d.mapHidden = on
		plr:SetAttribute("MapHidden", on)
	end
end

actions.arrivalDone = function(plr, walked)
	finishArrival(plr, walked == true)
end

actions.travel = function(plr, zoneId)
	local d, s = Data[plr], Session[plr]
	local zone = WB.zones[zoneId]
	local root = getRoot(plr)
	if type(zoneId) ~= "string" or not zone or not root or s.traveling or s.parasail then
		return
	end
	if not WB.built then
		notify(plr, "🏗️ " .. zone.name .. " is still being built — ready in a moment! (" .. math.floor((workspace:GetAttribute("WorldProgress") or 0) * 100) .. "%)", "bad")
		return
	end
	releaseCamel(plr)
	if s.zone == zoneId then
		notify(plr, "You're already in " .. zone.name .. "!")
		return
	end
	local cost, mode = 0, "plane"
	if s.zone == "space" then
		mode = "rocket"
	elseif zoneId == "space" then
		if d.ship then
			mode = "ship"
		else
			if not WB.rocketPad or (root.Position - WB.rocketPad).Magnitude > 45 then
				notify(plr, "🚀 Go to the SPACE CENTER in Sunny City to launch to the Moon (or buy a Spaceship)!", "bad")
				return
			end
			cost, mode = CATALOG.MOON_PRICE, "rocket"
		end
	elseif d.jet then
		mode = "jet"
	else
		local here = WB.zones[s.zone]
		if not here or not here.airport or (root.Position - here.airport).Magnitude > 50 then
			notify(plr, "✈ Go to an AIRPORT to book a flight — or buy a Private Jet to fly from anywhere!", "bad")
			return
		end
		cost = CATALOG.FLIGHT_PRICE
	end
	if cost > 0 and not trySpend(plr, cost) then
		return
	end
	endRace(plr)
	if s.penalty then
		endPenalty(plr, true)
	end
	doTravel(plr, zoneId, mode)
end

-- 👨‍🚀 ASTRONAUT MODE: put the space suit on (or take it off) anywhere
actions.astronaut = function(plr, on)
	local s = Session[plr]
	if type(on) ~= "boolean" or not s or s.traveling then
		return
	end
	if not on and s.zone == "space" then
		notify(plr, "🧑‍🚀 You can't take your suit off in space — there's no air! Fly back to Earth first.", "bad")
		return
	end
	s.astro = on
	plr:SetAttribute("Astronaut", on)
	applyLook(plr)
	task.delay(0.6, function()
		if Session[plr] == s and s.astro == on then
			pcall(spaceGear, plr, on or s.zone == "space", on)
		end
	end)
	if on then
		notify(plr, "👨‍🚀 Astronaut Mode ON! Board a 🛸 spaceship from 📱 Phone → Space to visit the planets.", "good")
	else
		notify(plr, "👕 Astronaut Mode off — back to your normal clothes.")
	end
	sendState(plr)
end

-- 🛸 SPACESHIP: fly to the Moon, Mars, Jupiter or back to Earth (astronauts only)
-- 🏠 make the city you're in your home city: you'll start here every time you join
-- ride the Sky Capsule from one landing to another (the ride itself plays on the player's screen)
actions.skyCapsuleRide = function(plr, from, to)
	local S = WB.skyCap
	local s = Session[plr]
	from, to = tonumber(from), tonumber(to)
	if not (S and s and from and to and S.stops[from] and S.stops[to]) or from == to then
		return
	end
	if s.zone ~= "dubai" or s.lift or s.traveling then
		return
	end
	local root = getRoot(plr)
	if not root or (root.Position - S.stops[from].arrive.Position).Magnitude > 110 then
		return
	end
	s.lift = true
	local ride = { to = to }
	s.capsuleRide = ride
	local list = {}
	for i, st in ipairs(S.stops) do
		list[i] = { y = st.y, floor = st.floor, m = st.m, name = st.name }
	end
	ClientRE:FireClient(plr, "capsuleRide", {
		model = S.model, fromY = S.stops[from].y, toY = S.stops[to].y, arrive = S.stops[to].arrive, stops = list, to = to,
	})
	-- everyone else in Dubai sees the capsule go up / down the tower too
	for _, other in ipairs(Players:GetPlayers()) do
		if other ~= plr and Session[other] and Session[other].zone == "dubai" then
			ClientRE:FireClient(other, "capsuleShow", { fromY = S.stops[from].y, toY = S.stops[to].y })
		end
	end
	task.delay(60, function()
		if s.capsuleRide == ride then
			s.capsuleRide = nil
			s.lift = false
		end
	end)
end

local CAPSULE_HELLO = {
	"🚡 Back on the ground! Look up — that's how high you were 😮",
	"🏨 Welcome to the SKY TOWER HOTEL (floors 1–8 & 38–39)",
	"🛋️ Welcome to the SKY TOWER RESIDENCES — fancy homes on floors 9–16",
	"🏊 The SKY POOL on floor 76 — swimming 280 m above the city!",
	"🍽️ Welcome to CLOUD 122 — dinner 442 m above Dubai!",
	"🔭 SKY DECK · Level 125 — 452 m up. Can you spot the sea and the desert?",
	"🌆 SKY DECK · Level 148 — the open-air deck, 555 m up! Great place for a selfie 📸",
	"🍹 SKY LOUNGE 154 — about 585 m up, the highest lounge in the tower!",
}
-- 🚙 Desert Safari dune bashing: a bumpy 4x4 ride over the dunes (driven on the player's own screen)
promptHandlers.duneRide = function(plr)
	local s = Session[plr]
	local R = WB.duneRide
	if not (s and R) or s.zone ~= "dubai" or s.lift or s.traveling then
		return
	end
	s.lift = true
	s.duneRide = true
	ClientRE:FireClient(plr, "duneRide", { path = R.path, arrive = R.arrive })
	task.delay(120, function()
		if s.duneRide then
			s.duneRide, s.lift = false, false
		end
	end)
end
actions.duneDone = function(plr)
	local s = Session[plr]
	if not (s and s.duneRide) then
		return
	end
	s.duneRide, s.lift = false, false
	notify(plr, "🚙 What a ride! Dune bashing in the Arabian desert 🏜️", "good")
	s.duneXP = s.duneXP or false
	if not s.duneXP then
		s.duneXP = true
		addXP(plr, 40, "Dune bashing")
		createPost(plr, "Dune bashing in a 4x4 on the Dubai desert safari! 🚙🏜️🐪")
	end
end

-- 🍽️ order food at a restaurant table (you have to be sitting on one of its seats)
actions.orderDish = function(plr, idx)
	local char = plr.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local seat = hum and hum.SeatPart
	local menu = seat and seat:GetAttribute("Dine")
	idx = tonumber(idx)
	local list = type(menu) == "string" and CATALOG.SNACKS[menu]
	local dish = list and idx and list[idx]
	if not dish then
		return
	end
	local d = Data[plr]
	local before = d.cash
	promptHandlers.buySnack(plr, menu .. ":" .. idx)
	if d.cash < before and seat.Parent then
		-- the waiter brings a plate to the table too
		local m = Instance.new("Model")
		m.Name = "ServedDish"
		local plate = Instance.new("Part")
		plate.Shape = Enum.PartType.Cylinder
		plate.Size = Vector3.new(0.15, 2.2, 2.2)
		plate.Color = Color3.fromRGB(248, 248, 245)
		plate.Material = Enum.Material.SmoothPlastic
		plate.Anchored, plate.CanCollide, plate.CanQuery, plate.CanTouch = true, false, false, false
		local top = seat:GetAttribute("TableTop") or 2.45
		plate.CFrame = seat.CFrame * CFrame.new(0, top, -(seat:GetAttribute("TableDist") or 2.1)) * CFrame.Angles(0, 0, math.rad(90))
		plate.Parent = m
		local food = WB.food(dish.shape, dish.color, true)
		food:PivotTo(CFrame.new(plate.Position + Vector3.new(0, 0.45, 0)))
		food.Parent = m
		m.Parent = seat.Parent
		task.delay(25, function()
			m:Destroy()
		end)
	end
end

actions.wheelDone = function(plr)
	local s = Session[plr]
	if not (s and s.wheelRide) then
		return
	end
	s.wheelRide = nil
	task.delay(0.5, function()
		s.lift = false
	end)
	notify(plr, "🎡 What a view! You went all the way round the Thames Wheel.", "good")
	if not s.wheelXP then
		s.wheelXP = true
		addXP(plr, 40, "Thames Wheel")
		createPost(plr, "Riding the Thames Wheel — Big Ben, the river and all of London below me 🎡🇬🇧")
	end
end

-- Barcelona cable cars 🚡: the ride itself plays on the player's screen (BarcelonaFX)
promptHandlers.cableCar = function(plr, arg)
	local s = Session[plr]
	if type(arg) ~= "string" or not s or s.lift or s.traveling or s.cableRide then
		return
	end
	local id, dir = arg:match("^(%a+):(%d)$")
	local R = id and WB.cableRides and WB.cableRides[id]
	dir = tonumber(dir)
	if not (R and s.zone == R.zone and (dir == 1 or dir == 2)) then
		return
	end
	s.lift = true
	local ride = { id = id, dir = dir }
	s.cableRide = ride
	ClientRE:FireClient(plr, "cableRide", { line = id, dir = dir, arrive = R.arrive[dir] })
	task.delay(420, function()
		if s.cableRide == ride then
			s.cableRide = nil
			s.lift = false
			if Data[plr] then
				teleport(plr, R.arrive[dir])
			end
		end
	end)
end

-- Amazon jungle: the log raft through the flooded forest (the ride plays on the player's screen: JungleTrek)
promptHandlers.jungleRaft = function(plr)
	local s = Session[plr]
	local T = WB.trek
	if not (s and T) or s.zone ~= "brazil" or s.lift or s.traveling or s.tour or s.raftRide then
		return
	end
	local ride = {}
	s.raftRide = ride
	s.lift = true
	ClientRE:FireClient(plr, "raftRide", { arrive = T.raftArrive })
	task.delay(240, function()
		if s.raftRide == ride then
			s.raftRide = nil
			s.lift = false
			if Data[plr] then
				teleport(plr, T.raftArrive)
			end
		end
	end)
end

actions.raftDone = function(plr)
	local s = Session[plr]
	if not (s and s.raftRide) then
		return
	end
	s.raftRide = nil
	task.delay(0.5, function()
		s.lift = false
	end)
	notify(plr, "🛶 Back at the dock — what a ride through the flooded forest!", "good")
	if not s.raftXP then
		s.raftXP = true
		addXP(plr, 40, "Log Raft")
		createPost(plr, "Paddled a log raft through the flooded Amazon forest 🛶🐊🌿")
	end
end

-- Amazon jungle: walked the whole trek loop (the player's screen checks the checkpoints)
actions.trekDone = function(plr)
	local s = Session[plr]
	if not s or s.zone ~= "brazil" or s.trekXP then
		return
	end
	s.trekXP = true
	notify(plr, "🌿 You finished the Jungle Trek — a true explorer!", "good")
	addXP(plr, 60, "Jungle Trek")
	createPost(plr, "Survived the Amazon Jungle Trek 🐆🐍🐒 — jaguar, snake AND monkeys!")
end

-- Beijing rides: the Great Wall toboggan and the dragon boats on Kunming Lake (they play on the player's screen: BeijingFX)
promptHandlers.bjRide = function(plr, arg)
	local s = Session[plr]
	local R = type(arg) == "string" and WB.bjRides and WB.bjRides[arg]
	if not (s and R) or s.zone ~= R.zone or s.lift or s.traveling or s.tour or s.bjRide then
		return
	end
	local ride = { id = arg }
	s.bjRide = ride
	s.lift = true
	ClientRE:FireClient(plr, "bjRide", { id = arg, kind = R.kind, pts = R.pts, arrive = R.arrive, tips = R.tips, face = R.face, bn = R.bn })
	task.delay(240, function()
		if s.bjRide == ride then
			s.bjRide = nil
			s.lift = false
			if Data[plr] then
				teleport(plr, R.arrive)
			end
		end
	end)
end

actions.bjRideDone = function(plr)
	local s = Session[plr]
	local ride = s and s.bjRide
	if not ride then
		return
	end
	s.bjRide = nil
	task.delay(0.5, function()
		s.lift = false
	end)
	local R = WB.bjRides[ride.id]
	notify(plr, R.msg, "good")
	s.bjXP = s.bjXP or {}
	if not s.bjXP[ride.id] then
		s.bjXP[ride.id] = true
		addXP(plr, R.xp or 40, R.name)
		createPost(plr, R.post)
	end
end

-- 🛶 Bangkok floating market: take a sampan and paddle orders to the numbered canal houses (cash for each one)
local BK_ITEMS = { "🥭 mangoes", "🥥 coconuts", "🍜 boat noodles", "🍌 bananas", "🌸 orchids", "🍍 a pineapple", "🐟 fresh fish", "🍉 a watermelon" }
local BK_DROPS, BK_TIME, BK_PAY = 5, 300, 60
promptHandlers.bkDeliver = function(plr)
	local s, d = Session[plr], Data[plr]
	local M = WB.bkMarket
	local root, hum = getRoot(plr)
	if not (M and root and hum and d) or s.zone ~= M.zone or s.tour or s.race or s.parasail or s.bkDel or s.bjRide then
		return
	end
	if (root.Position - M.spawn.Position).Magnitude > 80 then
		return
	end
	local model = WB.buildSampan(M.spawn)
	launchCraft(plr, model, 30, "Paddle 🛶")
	local pool = table.clone(M.stops)
	local order = {}
	for _ = 1, math.min(BK_DROPS, #pool) do
		table.insert(order, table.remove(pool, math.random(#pool)))
	end
	local del = { order = order, i = 1, t0 = os.clock(), model = model, item = BK_ITEMS[math.random(#BK_ITEMS)] }
	s.bkDel = del
	local function tell(extra)
		local st = order[del.i]
		local info = { i = del.i, n = #order, timeLeft = math.max(0, BK_TIME - (os.clock() - del.t0)) }
		if st then
			info.stop, info.house, info.item = st.pos, st.num, del.item
		end
		for k, v in pairs(extra or {}) do
			info[k] = v
		end
		ClientRE:FireClient(plr, "bkDeliver", info)
	end
	notify(plr, "🛶 Your sampan is loaded! Paddle with W/S and A/D (controller: triggers + left stick). Follow the glowing marker to each house.", "good")
	tell()
	task.spawn(function()
		local away = 0
		while s.bkDel == del and Session[plr] == s do
			task.wait(0.25)
			local seat = model.Parent and model:FindFirstChild("DriverSeat")
			local _, h = getRoot(plr)
			if seat and h and seat.Occupant == h then
				away = 0
			else
				away += 0.25
			end
			if not model.Parent or s.vehicle ~= model or s.zone ~= M.zone or away > 10 or os.clock() - del.t0 > BK_TIME then
				s.bkDel = nil
				tell({ done = true, ok = false, delivered = del.i - 1 })
				if del.i > 1 then
					addCash(plr, (del.i - 1) * BK_PAY)
					notify(plr, "🛶 Deliveries over: " .. (del.i - 1) .. " delivered, $" .. (del.i - 1) * BK_PAY .. " earned!", "good")
				else
					notify(plr, "🛶 No deliveries this time — try again at the floating market!", "bad")
				end
				break
			end
			local st = order[del.i]
			local pos = model.PrimaryPart and model.PrimaryPart.Position
			if st and pos and Vector3.new(pos.X - st.pos.X, 0, pos.Z - st.pos.Z).Magnitude < 16 then
				notify(plr, "📦 Delivered " .. del.item .. " to house " .. st.num .. "! (" .. del.i .. "/" .. #order .. ")", "good")
				del.i += 1
				del.item = BK_ITEMS[math.random(#BK_ITEMS)]
				if del.i > #order then
					s.bkDel = nil
					local secs = math.floor(os.clock() - del.t0)
					local bonus = math.max(0, math.floor((BK_TIME - secs) / 3))
					addCash(plr, #order * BK_PAY + bonus)
					tell({ done = true, ok = true, delivered = #order, secs = secs, cash = #order * BK_PAY + bonus })
					notify(plr, "🏆 All " .. #order .. " deliveries done in " .. secs .. "s! $" .. (#order * BK_PAY + bonus) .. " earned (with a speed bonus)", "good")
					if not d.bkDelivery then
						d.bkDelivery = true
						addXP(plr, 80, "Floating market deliveries")
						createPost(plr, "Delivered fruit by boat round the floating market canals in Bangkok 🛶🥭 in " .. secs .. "s!")
					end
					break
				end
				tell()
			end
		end
	end)
end

-- 🇰🇷 Seoul arcade: the claw machines (the claw really moves), the basketball game and the photo booth
local CLAW_PRIZES = { "🧸 teddy bear", "🐰 bunny", "🐯 tiger", "🐧 penguin", "🦊 fox", "🐱 kitty", "🐶 puppy", "🐼 panda" }
local function clawSlide(m, a, b, t)
	local n = math.max(2, math.floor(t * 15))
	for i = 1, n do
		m:PivotTo(a:Lerp(b, i / n))
		task.wait(t / n)
	end
end
promptHandlers.koClaw = function(plr, arg)
	local s, d = Session[plr], Data[plr]
	local K = type(arg) == "string" and WB.koClaws and WB.koClaws[arg]
	local root = getRoot(plr)
	if not (K and s and d and root) or s.zone ~= K.zone or (root.Position - K.at).Magnitude > 16 then
		return
	end
	if K.busy then
		notify(plr, "🕹️ Someone is playing this machine — try the one next to it!", "bad")
		return
	end
	if not trySpend(plr, 3) then
		return
	end
	K.busy = true
	task.spawn(function()
		local ok = pcall(function()
			local m, home = K.model, K.home
			local over = home * CFrame.new(math.random() * 2.2 - 1, 0, math.random() * 2.2 - 1)
			clawSlide(m, home, over, 1.2)
			local low = over * CFrame.new(0, -2.3, 0)
			clawSlide(m, over, low, 0.9)
			task.wait(0.3)
			local win = math.random() < 0.35
			local plush
			if win then
				plush = Instance.new("Part")
				plush.Shape = Enum.PartType.Ball
				plush.Size = Vector3.new(1.1, 1.1, 1.1)
				plush.Color = Color3.fromHSV(math.random(), 0.35, 1)
				plush.Material = Enum.Material.Fabric
				plush.Anchored, plush.CanCollide, plush.CanQuery = true, false, false
				plush.CFrame = low * CFrame.new(0, -2.6, 0)
				plush.Parent = m
			end
			clawSlide(m, low, over, 0.9)
			local chute = home * CFrame.new(2.1, 0, -1.9)
			clawSlide(m, over, chute, 1.1)
			task.wait(0.2)
			if plush then
				plush:Destroy()
			end
			clawSlide(m, chute, home, 0.9)
			if not Data[plr] then
				return
			end
			if win then
				local prize = CLAW_PRIZES[math.random(#CLAW_PRIZES)]
				d.clawWins = (tonumber(d.clawWins) or 0) + 1
				addXP(plr, 10, "Claw machine")
				notify(plr, "🎉 You won a " .. prize .. " plush from the claw machine!", "good")
				if d.clawWins == 1 then
					createPost(plr, "Won a " .. prize .. " from a claw machine in " .. (s.zone == "japan" and "an Akihabara game centre" or "a Seoul arcade") .. " 🕹️🧸")
				end
			else
				notify(plr, "😅 So close! The claw dropped it — try again?", "bad")
			end
		end)
		if not ok then
			pcall(function()
				K.model:PivotTo(K.home)
			end)
		end
		K.busy = false
	end)
end
promptHandlers.koHoops = function(plr, arg)
	local s, d = Session[plr], Data[plr]
	if not (s and d) or (s.zone ~= "korea" and s.zone ~= "japan") then
		return
	end
	local taiko = arg == "taiko"
	if s.hoopsT and os.clock() - s.hoopsT < 6 then
		return
	end
	if not trySpend(plr, 2) then
		return
	end
	s.hoopsT = os.clock()
	local score = math.random(6, 24) * 2
	local best = tonumber(d.hoopsBest) or 0
	if score > best then
		d.hoopsBest = score
		addXP(plr, 10, taiko and "Drum game high score" or "Hoops high score")
		notify(plr, (taiko and "🥁 Don! Ka! Full combo! " or "🏀 Swish! ") .. score .. " points — a new best score!", "good")
		if best == 0 then
			createPost(plr, taiko and ("Scored " .. score .. " on the taiko drum game in Akihabara 🥁🎮") or ("Scored " .. score .. " points on the basketball game at a Seoul arcade 🏀🕹️"))
		end
	else
		notify(plr, (taiko and "🥁 " or "🏀 ") .. score .. " points! Your best is " .. best, "good")
	end
end
promptHandlers.koPhoto = function(plr)
	local s, d = Session[plr], Data[plr]
	if not (s and d) or (s.zone ~= "korea" and s.zone ~= "japan") then
		return
	end
	local jp = s.zone == "japan"
	if s.photoT and os.clock() - s.photoT < 8 then
		return
	end
	s.photoT = os.clock()
	ClientRE:FireClient(plr, "koFlash")
	notify(plr, jp and "📸 Kawaii! Your purikura stickers are printed — with sparkles and cat ears ✨" or "📸 Click! Click! Click! Click! Your 4-cut photo strip is printed ✌️", "good")
	if not d.seoulPhoto then
		d.seoulPhoto = true
		addXP(plr, 15, "Photo booth")
		createPost(plr, jp and "Made sparkly purikura sticker photos in Akihabara 📸✨" or "Silly faces in a 4-cut photo booth in Seoul 📸✌️")
	end
end

-- ⛩️ Tokyo: an omikuji fortune at Sensō-ji and a wish plaque (ema) at Meiji Jingu
local FORTUNES = {
	"大吉 GREAT BLESSING! Today is your lucky day 🌟",
	"中吉 Middle blessing — something good is coming 😊",
	"小吉 Small blessing — a nice little surprise waits for you 🎁",
	"吉 Blessing — keep being kind and luck will follow 🍀",
	"末吉 Future blessing — your luck is on its way ⏳",
	"凶 Bad luck... tie it to the rack and leave it behind! 🎋",
}
promptHandlers.tkFortune = function(plr)
	local s, d = Session[plr], Data[plr]
	if not (s and d) or s.zone ~= "japan" then
		return
	end
	if s.fortuneT and os.clock() - s.fortuneT < 5 then
		return
	end
	if not trySpend(plr, 1) then
		return
	end
	s.fortuneT = os.clock()
	local f = FORTUNES[math.random(#FORTUNES)]
	d.omikuji = (tonumber(d.omikuji) or 0) + 1
	notify(plr, "🎋 You shake the box and a stick falls out... " .. f, "good")
	if d.omikuji == 1 then
		addXP(plr, 10, "Omikuji fortune")
		createPost(plr, "Drew my fortune at Sensō-ji in Tokyo: " .. f)
	end
end
promptHandlers.tkEma = function(plr)
	local s, d = Session[plr], Data[plr]
	if not (s and d) or s.zone ~= "japan" then
		return
	end
	if s.emaT and os.clock() - s.emaT < 10 then
		return
	end
	if not trySpend(plr, 2) then
		return
	end
	s.emaT = os.clock()
	notify(plr, "✍️ You wrote your wish on a wooden ema and hung it on the rack. Clap twice and bow 🙏", "good")
	if not d.emaWish then
		d.emaWish = true
		addXP(plr, 15, "Ema wish")
		createPost(plr, "Hung a wish plaque at Meiji Jingu in Tokyo ⛩️✍️")
	end
end

-- 🇦🇺 Sydney: the postcard photo at Mrs Macquarie's Chair, shouting COO-EE at Echo Point, feeding the little penguins
local function syOnce(plr, key, cool, cost, msg, xp, why, post, flash)
	local s, d = Session[plr], Data[plr]
	if not (s and d) or s.zone ~= "australia" then
		return
	end
	local tk = key .. "T"
	if s[tk] and os.clock() - s[tk] < cool then
		return
	end
	if cost > 0 and not trySpend(plr, cost) then
		return
	end
	s[tk] = os.clock()
	if flash then
		ClientRE:FireClient(plr, "koFlash")
	end
	notify(plr, msg, "good")
	if not d[key] then
		d[key] = true
		addXP(plr, xp, why)
		createPost(plr, post)
	end
end
promptHandlers.syPhoto = function(plr)
	syOnce(plr, "syPhoto", 8, 0, "📸 Click! The Opera House and the Harbour Bridge in one perfect postcard shot!", 20, "Sydney postcard photo",
		"The postcard view from Mrs Macquarie's Chair: the Opera House AND the Harbour Bridge 📸🇦🇺", true)
end
promptHandlers.syEcho = function(plr)
	syOnce(plr, "syEcho", 6, 0, "📣 COO-EE!! ... coo-ee ... coo-ee ... the valley shouts back!", 15, "Echo Point",
		"Shouted COO-EE over the Three Sisters in the Blue Mountains ⛰️📣")
end
promptHandlers.syFeed = function(plr)
	syOnce(plr, "syFeed", 10, 2, "🐟 The little penguins waddle over and gobble up the fish! 🐧🐧🐧", 15, "Fed the penguins",
		"Fed the little penguins at the aquarium in Sydney 🐧🐟")
end

-- 🇮🇳 Delhi: the India Gate photo challenge (only one camera spot has the perfect view) and the Chandni Chowk street-food challenge
local DL_SHOTS = {
	A = "📸 Hmm... too close! All you can see is a wall of stone. ⭐ Try another photo spot!",
	B = "📸 From the side the gate looks thin and squashed. ⭐⭐ Try another photo spot!",
	D = "📸 The canopy is in the way! ⭐⭐ Try another photo spot!",
	C = "📸 PERFECT! ⭐⭐⭐ India Gate standing tall at the end of the avenue!",
}
promptHandlers.dlPhoto = function(plr, arg)
	local s, d = Session[plr], Data[plr]
	local msg = type(arg) == "string" and DL_SHOTS[arg]
	if not (s and d and msg) or s.zone ~= "delhi" then
		return
	end
	if s.dlPhotoT and os.clock() - s.dlPhotoT < 4 then
		return
	end
	s.dlPhotoT = os.clock()
	ClientRE:FireClient(plr, "koFlash")
	notify(plr, msg, arg == "C" and "good" or nil)
	if arg == "C" and not d.dlPhoto then
		d.dlPhoto = true
		addXP(plr, 30, "India Gate photo")
		addCash(plr, 20)
		createPost(plr, "The perfect shot of India Gate, straight down Kartavya Path 📸🇮🇳 #Delhi")
	end
end
local DL_FOOD = {
	jalebi = { "Jalebi", 4, "🍥 Crispy, sticky and dripping with syrup — straight out of the hot pan!" },
	chole = { "Chole Bhature", 8, "🍛 A giant puffy bhatura and spicy chickpeas — what a breakfast!" },
	paratha = { "Paratha", 6, "🥞 A hot stuffed paratha with butter melting on top. Yum!" },
	chaat = { "Chaat", 5, "🥗 Sweet, sour, crunchy AND spicy — all at once! That's chaat!" },
	kulfi = { "Kulfi", 4, "🍡 Creamy frozen kulfi from the clay pot — the perfect cool-down!" },
	lassi = { "Lassi", 4, "🥛 A thick, cold lassi in a clay cup. You've got a lassi moustache!" },
}
promptHandlers.dlFood = function(plr, arg)
	local s, d = Session[plr], Data[plr]
	local it = type(arg) == "string" and DL_FOOD[arg]
	if not (s and d and it) or s.zone ~= "delhi" then
		return
	end
	if s.dlFoodT and os.clock() - s.dlFoodT < 3 then
		return
	end
	if not trySpend(plr, it[2]) then
		return
	end
	s.dlFoodT = os.clock()
	if type(d.dlFood) ~= "table" then
		d.dlFood = {}
	end
	local new = not d.dlFood[arg]
	d.dlFood[arg] = true
	local n = 0
	for k in pairs(DL_FOOD) do
		if d.dlFood[k] then
			n += 1
		end
	end
	notify(plr, it[3] .. (new and ("  (" .. n .. "/6 tasted)") or ""), "good")
	if new then
		addXP(plr, 5, "Tasted " .. it[1])
		if n == 6 then
			addXP(plr, 50, "Street food challenge")
			addCash(plr, 40)
			notify(plr, "🏆 FOOD DISCOVERY COMPLETE! You tasted all 6 street foods of Chandni Chowk! +$40", "good")
			createPost(plr, "Tasted ALL SIX street foods of Chandni Chowk 😋 jalebi, chole bhature, paratha, chaat, kulfi and lassi! #OldDelhi")
		end
	end
end

-- 🚋 Kolkata: everything here speaks Bengali (বাংলা) — street food, people to chat with, and the Bengali lesson
local function bnNum(n)
	local D = { "০", "১", "২", "৩", "৪", "৫", "৬", "৭", "৮", "৯" }
	return (string.gsub(tostring(n), "%d", function(dg)
		return D[tonumber(dg) + 1]
	end))
end
local KL_FOOD = {
	fuchka = { "ফুচকা", 4, "🥟 টক-ঝাল জল ভরা ফুচকা — মুখে দিলেই ফটাস! দারুণ!" },
	jhalmuri = { "ঝালমুড়ি", 3, "🥜 মুড়ি, চানাচুর, পেঁয়াজ আর সরষের তেল — ঝালমুড়ি জমে গেল!" },
	roll = { "কাঠি রোল", 6, "🌯 গরম পরোটায় মোড়া কাঠি রোল — এটা কলকাতারই আবিষ্কার!" },
	rosogolla = { "রসগোল্লা", 4, "⚪ নরম, রসে টইটম্বুর রসগোল্লা — একটায় কি মন ভরে?" },
	doi = { "মিষ্টি দই", 4, "🏺 মাটির ভাঁড়ে ঠান্ডা মিষ্টি দই — আহা!" },
	sandesh = { "সন্দেশ", 4, "🟡 ছানার সন্দেশ — মুখে দিলেই গলে যায়!" },
	coffee = { "কফি", 3, "☕ এক কাপ গরম কফি — এবার জমিয়ে আড্ডা!" },
	cake = { "কেক", 5, "🍰 বড়দিনের প্লাম কেক — কিশমিশ আর বাদামে ভরা! শুভ বড়দিন 🎄" },
}
local KL_FOOD_N = 8
promptHandlers.klFood = function(plr, arg)
	local s, d = Session[plr], Data[plr]
	local it = type(arg) == "string" and KL_FOOD[arg]
	if not (s and d and it) or s.zone ~= "kolkata" then
		return
	end
	if s.klFoodT and os.clock() - s.klFoodT < 3 then
		return
	end
	if not trySpend(plr, it[2]) then
		return
	end
	s.klFoodT = os.clock()
	if type(d.klFood) ~= "table" then
		d.klFood = {}
	end
	local new = not d.klFood[arg]
	d.klFood[arg] = true
	local n = 0
	for k in pairs(KL_FOOD) do
		if d.klFood[k] then
			n += 1
		end
	end
	notify(plr, it[3] .. (new and ("  (" .. bnNum(n) .. "/" .. bnNum(KL_FOOD_N) .. " চাখা হলো)") or ""), "good")
	if new then
		addXP(plr, 5, it[1] .. " চাখলে")
		if n == KL_FOOD_N then
			addXP(plr, 50, "কলকাতার খাবার")
			addCash(plr, 40)
			notify(plr, "🏆 সব খাবার চাখা শেষ! তুমি কলকাতার আসল খাদ্যরসিক! +$৪০", "good")
			createPost(plr, "কলকাতার সব খাবার চাখলাম 😋 ফুচকা, ঝালমুড়ি, রোল, রসগোল্লা, মিষ্টি দই, সন্দেশ, কফি আর কেক! #কলকাতা")
		end
	end
end

-- 💬 the people of Kolkata: each says something different every time
local KL_TALK = {
	chai = { "চা-ওয়ালা", "☕ গরম গরম চা! মাটির ভাঁড়ে খাও — ভাঁড়টা আবার মাটিতেই মিশে যায় 🏺", "☕ এক ভাঁড় চা? চিনি কম না বেশি? 😄", "🌧️ বৃষ্টির দিনে চা আর তেলেভাজা — দারুণ জমে!" },
	books = { "বইওয়ালা দাদা", "📚 সব বই পাবে এখানে! গল্প, ছড়া, অভিধান…", "📖 ছোটদের ছড়ার বই আছে — 'আয় রে আয় টিয়ে…' পড়বে?", "🤓 এই রাস্তাটা পৃথিবীর সবচেয়ে বড় পুরনো বইয়ের বাজারগুলোর একটা!" },
	majhi = { "মাঝি ভাই", "🚣 গঙ্গা খুব লম্বা নদী — হিমালয় থেকে সাগর পর্যন্ত!", "⛴️ ফেরিতে চড়ো — হাওড়া ব্রিজের নিচ দিয়ে দক্ষিণেশ্বর যাওয়া যায়!", "🐟 এই নদীতে ইলিশ মাছ পাওয়া যায় — বাঙালির প্রিয় মাছ!" },
	flowers = { "ফুলওয়ালি মাসি", "🌼 গাঁদা ফুলের মালা! কমলা আর হলুদ — কী সুন্দর না?", "🌺 জবা ফুল লাল টুকটুকে!", "🌅 ভোরবেলা এই বাজারে ফুলের পাহাড় জমে যায়!" },
	tubai = { "টুবাই", "🏏 আমি টুবাই! আমাদের সঙ্গে ক্রিকেট খেলবে? ছক্কা মারো!", "⚽ কলকাতার লোকেরা ফুটবলও খুব ভালোবাসে!", "🪁 শীতকালে আমরা ছাদে ঘুড়ি ওড়াই!" },
	conductor = { "কন্ডাক্টর কাকু", "🎫 টিকিট! টিকিট! ট্রাম ছাড়ছে!", "🚋 টুং টুং! কলকাতার ট্রাম এশিয়ার সবচেয়ে পুরনো চালু ইলেকট্রিক ট্রাম!", "🔔 সাবধানে ওঠো, হাতল ধরে দাঁড়াও!" },
	guard = { "রক্ষী কাকু", "💂 নমস্কার! ভিক্টোরিয়া মেমোরিয়াল সাদা মার্বেলে তৈরি, খোলে ১৯২১ সালে।", "👼 গম্বুজের মাথায় কালো পরীটা দেখেছ? হাওয়ায় ঘোরে!", "🌳 বাগানে ঘুরে দেখো — পুকুরের জলে ছায়া পড়ে কী সুন্দর!" },
	porter = { "কুলি দাদা", "🧳 মাল বইব? হাওড়া ভারতের সবচেয়ে ব্যস্ত স্টেশনগুলোর একটা!", "🚂 এখান থেকে সারা দেশে ট্রেন যায়!", "🌉 ওই দেখো হাওড়া ব্রিজ — প্রতিদিন লাখ লাখ মানুষ পার হয়!" },
	waiter = { "বেয়ারা দাদা", "☕ কফি আড্ডায় স্বাগতম! এখানে বসে সবাই গল্প করে — একে বলে 'আড্ডা'!", "🍪 কফির সাথে বিস্কুট চলবে?", "🪑 এই টেবিলগুলোয় কত কবি আর লেখক বসে গল্প করেছেন!" },
	teacher = { "দিদিমণি", "✏️ এসো, বাংলা শিখি! টেবিলে 'শেখো' টিপে পরীক্ষা দাও!", "🔤 'অ' দিয়ে অজগর, 'আ' দিয়ে আম!", "🔢 এক, দুই, তিন — ১, ২, ৩! বাংলায় সংখ্যাগুলো অন্যরকম দেখতে!" },
	museum = { "গাইড দাদা", "🏛️ এটা ভারতের সবচেয়ে পুরনো জাদুঘর — শুরু হয় ১৮১৪ সালে!", "🦴 প্রাচীন হাতির কঙ্কালটা দেখেছ? কত বড়!", "⚱️ মিশরের মমিও আছে এখানে — হাজার হাজার বছরের পুরনো!" },
	shop = { "দোকানদার কাকু", "🛍️ নিউ মার্কেটে সব পাওয়া যায় — জামা, জুতো, খেলনা, মশলা!", "💸 দরদাম করতে জানো? এখানে সবাই দরদাম করে! 😄", "🕰️ ঘড়িঘরটা দেখেছ? এই বাজার একশো বছরেরও বেশি পুরনো!" },
	carol = { "গানের দল", "🎄 শুভ বড়দিন! পার্ক স্ট্রিটে বড়দিনে আলোর মেলা বসে!", "🎶 জিঙ্গল বেল, জিঙ্গল বেল… আমাদের সঙ্গে গাইবে?", "⭐ রাতের বেলা সব আলো জ্বলে ওঠে — দারুণ দেখায়!" },
	poet = { "গাইড দিদি", "✍️ এই বাড়িতেই কবিগুরুর জন্ম — তিনি অনেক গান আর কবিতা লিখেছেন!", "🎶 ভারত আর বাংলাদেশ — দুই দেশের জাতীয় সংগীতই তাঁর লেখা!", "🏅 ১৯১৩ সালে তিনি নোবেল পুরস্কার পান — এশিয়ায় প্রথম!" },
	temple = { "মন্দিরের দারোয়ান", "🙏 নমস্কার! মন্দিরে ঢোকার আগে জুতো খুলে রাখতে হয়।", "🛕 এই মন্দির তৈরি হয় ১৮৫৫ সালে — চূড়া গুনে দেখো, নয়টা!", "🌊 নদীর ধারে বারোটা ছোট মন্দির সারি দিয়ে দাঁড়িয়ে!" },
	science = { "বিজ্ঞানী দিদি", "🪐 সবচেয়ে বড় গ্রহ বৃহস্পতি — তার ভেতরে ১৩০০টা পৃথিবী এঁটে যাবে!", "☀️ সূর্য একটা তারা! রাতের তারাগুলোও আসলে দূরের সূর্য।", "🦖 ডাইনোসররা পৃথিবীতে ছিল প্রায় ১৬ কোটি বছর ধরে!" },
	society = { "দারোয়ান কাকু", "🏡 সবুজ ছায়া আবাসনে স্বাগতম! ব্লক-৫ ওই দিকে, পুলের পাশে।", "🏊 বিকেলে সবাই সুইমিং পুলে সাঁতার কাটে — তুমিও নামো!", "🎆 পুজোর সময় সব বাড়িতে আলো জ্বলে — কী সুন্দর লাগে!" },
	gardener = { "মালি কাকু", "🌳 ইকো পার্কে নৌকা চড়ো, সাইকেল চালাও!", "🌍 ওদিকে পৃথিবীর সাত আশ্চর্য — ছোট্ট করে বানানো!", "🌸 গাছে জল দিতে ভুলো না — গাছ আমাদের বন্ধু!" },
}
promptHandlers.klTalk = function(plr, arg)
	local s, d = Session[plr], Data[plr]
	local t = type(arg) == "string" and KL_TALK[arg]
	if not (s and d and t) or s.zone ~= "kolkata" then
		return
	end
	if s.klTalkT and os.clock() - s.klTalkT < 1.5 then
		return
	end
	s.klTalkT = os.clock()
	s.klTalkI = s.klTalkI or {}
	local i = (s.klTalkI[arg] or math.random(0, #t - 2)) % (#t - 1) + 1
	s.klTalkI[arg] = i
	notify(plr, "💬 " .. t[1] .. ": " .. t[i + 1], "good")
	if type(d.klTalk) ~= "table" then
		d.klTalk = {}
	end
	if not d.klTalk[arg] then
		d.klTalk[arg] = true
		addXP(plr, 5, "নতুন বন্ধু: " .. t[1])
	end
end

-- ✏️ the Bengali lesson (বাংলা পাঠশালা): 5 picture questions, all in Bengali
local KL_QUIZ = {
	{ "কোনটা আম?", "🥭", "🍌", "🍎", "🍇" }, { "কোনটা কলা?", "🍌", "🥭", "🍉", "🍓" },
	{ "কোনটা বাঘ?", "🐯", "🦁", "🐱", "🐶" }, { "কোনটা হাতি?", "🐘", "🐄", "🐎", "🐒" },
	{ "কোনটা মাছ?", "🐟", "🐦", "🐍", "🐸" }, { "কোনটা পাখি?", "🐦", "🐟", "🐢", "🐛" },
	{ "লাল রং কোনটা?", "🟥", "🟦", "🟩", "🟨" }, { "নীল রং কোনটা?", "🟦", "🟥", "🟨", "🟩" },
	{ "সবুজ রং কোনটা?", "🟩", "🟦", "🟥", "🟨" }, { "হলুদ রং কোনটা?", "🟨", "🟩", "🟦", "🟥" },
	{ "সূর্য কোনটা?", "☀️", "🌙", "⭐", "☁️" }, { "চাঁদ কোনটা?", "🌙", "☀️", "🌧️", "⭐" },
	{ "পাঁচ কোনটা?", "5", "2", "7", "9" }, { "তিন কোনটা?", "3", "8", "6", "1" },
	{ "'৪' মানে কত?", "4", "8", "3", "9" }, { "'৭' মানে কত?", "7", "1", "9", "4" }, { "'২' মানে কত?", "2", "5", "6", "3" },
	{ "২ + ৩ = কত?", "৫", "৪", "৬", "৩" }, { "১০ − ৪ = কত?", "৬", "৫", "৭", "৪" },
	{ "কোনটা দুধ?", "🥛", "☕", "🧃", "💧" }, { "কোনটা ভাত?", "🍚", "🍞", "🍕", "🍰" },
	{ "কোনটা বই?", "📚", "✏️", "🎒", "🖍️" }, { "কোনটা ট্রাম?", "🚋", "🚌", "🚗", "🚲" },
	{ "কোনটা নৌকা?", "⛵", "✈️", "🚂", "🚕" }, { "কোনটা হাত?", "✋", "🦶", "👂", "👃" },
	{ "কোনটা চোখ?", "👁️", "👂", "👃", "👄" }, { "কোনটা বাড়ি?", "🏠", "🌳", "⛰️", "🏫" },
	{ "কোনটা ফুল?", "🌸", "🍃", "🌵", "🍄" },
	{ "'অ' দিয়ে কোনটা শুরু?", "অজগর 🐍", "আম 🥭", "ইঁদুর 🐭", "উট 🐪" },
	{ "'আ' দিয়ে কোনটা শুরু?", "আম 🥭", "অজগর 🐍", "ইলিশ 🐟", "ঘড়ি ⏰" },
	{ "'ক' দিয়ে কোনটা শুরু?", "কলা 🍌", "গরু 🐄", "মাছ 🐟", "পাখি 🐦" },
	{ "'ম' দিয়ে কোনটা শুরু?", "মাছ 🐟", "কলা 🍌", "বই 📚", "হাতি 🐘" },
}
promptHandlers.klLearn = function(plr)
	local s = Session[plr]
	if not s or s.zone ~= "kolkata" or s.quiz then
		return
	end
	if s.lastClass and os.clock() - s.lastClass < 4 then
		return
	end
	local idx = {}
	for i = 1, #KL_QUIZ do
		idx[i] = i
	end
	local qs = {}
	for k = 1, 5 do
		local j = math.random(k, #idx)
		idx[k], idx[j] = idx[j], idx[k]
		table.insert(qs, shuffledQ(KL_QUIZ[idx[k]]))
	end
	s.quiz = { qs = qs, i = 1, score = 0, school = "বাংলা পাঠশালা", zone = s.zone, t = os.clock(), grade = 1, subject = "bangla", total = #qs, bn = true }
	ClientRE:FireClient(plr, "schoolQuiz", { school = "বাংলা পাঠশালা", title = "বাংলা শিখি ✏️", n = 1, total = #qs, q = qs[1].q, options = qs[1].options, bn = true })
end

-- 🏛️ Rome: the treasure hunt (7 gold coins hidden at the landmarks) and the Trevi Fountain coin toss
local function sendHunt(plr, new)
	local d = Data[plr]
	if d then
		ClientRE:FireClient(plr, "romeHunt", { found = type(d.romeCoins) == "table" and d.romeCoins or {}, new = new })
	end
end
actions.romeHuntGet = function(plr)
	sendHunt(plr)
end
promptHandlers.romeCoin = function(plr, arg)
	local s, d = Session[plr], Data[plr]
	local pos = type(arg) == "string" and WB.romeCoins and WB.romeCoins[arg]
	local root = getRoot(plr)
	if not (pos and d and root) or s.zone ~= "italy" or (root.Position - pos).Magnitude > 30 then
		return
	end
	d.romeCoins = type(d.romeCoins) == "table" and d.romeCoins or {}
	if d.romeCoins[arg] then
		return
	end
	d.romeCoins[arg] = true
	local got, total = 0, 0
	for id in pairs(WB.romeCoins) do
		total += 1
		if d.romeCoins[id] then
			got += 1
		end
	end
	addCash(plr, 50)
	addXP(plr, 20, "Roman coin")
	if got >= total then
		addCash(plr, 500)
		addXP(plr, 150, "Roman treasure hunt")
		notify(plr, "🏆 TREASURE HUNT COMPLETE! All " .. total .. " golden Roman coins — +$500!", "good")
		createPost(plr, "Found all " .. total .. " golden coins in the Rome treasure hunt 🪙🏛️ from the Colosseum to the Pantheon!")
	else
		notify(plr, "🪙 A golden Roman coin! (" .. got .. "/" .. total .. ") +$50 — press 📜 for the next riddle", "good")
	end
	sendHunt(plr, arg)
end
promptHandlers.trevi = function(plr)
	local s, d = Session[plr], Data[plr]
	local T = WB.trevi
	local root = getRoot(plr)
	if not (T and d and root) or s.zone ~= T.zone or (root.Position - T.rim).Magnitude > 40 then
		return
	end
	if s.treviT and os.clock() - s.treviT < 3 then
		return
	end
	s.treviT = os.clock()
	ClientRE:FireClient(plr, "treviCoin", { to = T.water })
	if not d.treviWish then
		d.treviWish = true
		addXP(plr, 25, "Trevi Fountain wish")
		createPost(plr, "Threw a coin into the Trevi Fountain ⛲🪙 — that means I'll come back to Rome!")
	end
end

-- 🇲🇽 Mexico City: the trajinera race round the Xochimilco canals, and the swan boats on the Chapultepec lake
local MX_TIME = 180
promptHandlers.mxRace = function(plr)
	local s, d = Session[plr], Data[plr]
	local X = WB.mxRace
	local root, hum = getRoot(plr)
	if not (X and root and hum and d) or s.zone ~= X.zone or s.tour or s.race or s.parasail or s.bkDel or s.bjRide then
		return
	end
	if (root.Position - X.kiosk).Magnitude > 80 then
		return
	end
	local model = WB.buildTrajinera(X.spawn)
	launchCraft(plr, model, 34, "Punt 🚣")
	local cps = X.cps
	local del = { i = 1, t0 = os.clock() }
	s.bkDel = del
	local function tell(extra)
		local cp = cps[del.i]
		local info = { i = del.i, n = #cps, timeLeft = math.max(0, MX_TIME - (os.clock() - del.t0)) }
		if cp then
			local last = del.i == #cps
			info.stop = cp
			info.title = (last and "🏁 Race to the FINISH! " or "🚩 Checkpoint ") .. del.i .. "/" .. #cps
				.. (del.i > 1 and string.format(" · %.1f s", os.clock() - del.t0) or "")
			info.tag = last and "🏁 FINISH" or ("🚩 " .. del.i)
		end
		for k, v in pairs(extra or {}) do
			info[k] = v
		end
		ClientRE:FireClient(plr, "bkDeliver", info)
	end
	notify(plr, "🚣 Trajinera race! Steer with W A S D (controller: triggers + left stick) through all 10 checkpoints. Gold under 70 s!", "good")
	tell()
	task.spawn(function()
		local away = 0
		while s.bkDel == del and Session[plr] == s do
			task.wait(0.2)
			local seat = model.Parent and model:FindFirstChild("DriverSeat")
			local _, h = getRoot(plr)
			if seat and h and seat.Occupant == h then
				away = 0
			else
				away += 0.2
			end
			if not model.Parent or s.vehicle ~= model or s.zone ~= X.zone or away > 10 or os.clock() - del.t0 > MX_TIME then
				s.bkDel = nil
				tell({ done = true, ok = false, doneTitle = "🚣 Race over — " .. (del.i - 1) .. "/" .. #cps .. " checkpoints", doneSub = "Go back to the Xochimilco dock to race again" })
				notify(plr, "🚣 Race over! Try again at the Xochimilco dock.", "bad")
				break
			end
			local cp = cps[del.i]
			local pos = model.PrimaryPart and model.PrimaryPart.Position
			if cp and pos and Vector3.new(pos.X - cp.X, 0, pos.Z - cp.Z).Magnitude < 20 then
				del.i += 1
				if del.i > #cps then
					s.bkDel = nil
					local secs = math.floor((os.clock() - del.t0) * 10) / 10
					local medal, cash = "🥉 Bronze", 80
					if secs <= 70 then
						medal, cash = "🥇 GOLD", 250
					elseif secs <= 90 then
						medal, cash = "🥈 Silver", 150
					end
					addCash(plr, cash)
					local best = tonumber(d.xochiBest) or 0
					local isBest = best <= 0 or secs < best
					if isBest then
						d.xochiBest = secs
					end
					tell({
						done = true, ok = true, doneTitle = medal .. "! " .. string.format("%.1f", secs) .. " s · +$" .. cash,
						doneSub = isBest and "⭐ New personal best!" or string.format("Your best: %.1f s", best),
					})
					notify(plr, "🏁 " .. medal .. " in the trajinera race: " .. string.format("%.1f", secs) .. " s! +$" .. cash, "good")
					if not d.xochiRace then
						d.xochiRace = true
						addXP(plr, 80, "Trajinera race")
						createPost(plr, "Raced a trajinera round the canals of Xochimilco 🚣🌺 " .. string.format("%.1f", secs) .. " s — " .. medal .. "!")
					end
					break
				end
				tell()
			end
		end
	end)
end

promptHandlers.mxSwan = function(plr)
	local s = Session[plr]
	local W = WB.mxSwanSpot
	local root, hum = getRoot(plr)
	if not (W and root and hum) or s.zone ~= W.zone or s.tour or s.race or s.parasail or s.bkDel or s.bjRide then
		return
	end
	if (root.Position - W.kiosk).Magnitude > 60 then
		return
	end
	launchCraft(plr, WB.buildSwan(W.cf), 16, "Pedal 🦢")
	notify(plr, "🦢 Pedal round the lake! W A S D (controller: triggers + left stick). Jump to get off.", "good")
end

-- 🦒 Nairobi: the self-drive safari jeep, feeding the giraffes, and the safari photo passport
promptHandlers.keJeep = function(plr)
	local s = Session[plr]
	local J = WB.keSafari
	local root, hum = getRoot(plr)
	if not (J and root and hum) or s.zone ~= J.zone or s.tour or s.race or s.parasail or s.bjRide or s.bkDel then
		return
	end
	if (root.Position - J.office).Magnitude > 60 then
		return
	end
	if s.vehicle then
		s.vehicle:Destroy()
		s.vehicle = nil
	end
	if hum.SeatPart then
		hum.Sit = false
		task.wait(0.15)
	end
	local model = WB.buildSafariJeep(J.jeep)
	setupVehicle(model, 50, false, plr)
	model.Name = plr.Name .. "_Vehicle"
	s.vehicle = model
	local seat = model:FindFirstChild("DriverSeat")
	task.wait(0.2)
	if seat and hum.Parent and not hum.SeatPart then
		seat:Sit(hum)
	end
	notify(plr, "🚙 Your safari jeep! W A S D to drive (controller: triggers + left stick). Find all 11 animals and press Z (L3) or 📷 to photograph them!", "good")
end

promptHandlers.feedGiraffe = function(plr, arg)
	local s, d = Session[plr], Data[plr]
	local g = WB.keGiraffes and WB.keGiraffes[tonumber(arg) or 0]
	local root = getRoot(plr)
	if not (g and root and d) or s.zone ~= "kenya" or (root.Position - g.bucket).Magnitude > 30 then
		return
	end
	if s.feedT and os.clock() - s.feedT < 2.5 then
		return
	end
	s.feedT = os.clock()
	ClientRE:FireClient(plr, "giraffeFeed", { head = g.head, from = g.bucket })
	if not d.giraffeFed then
		d.giraffeFed = true
		addXP(plr, 30, "Fed a giraffe")
		createPost(plr, "Fed a giraffe face to face in Nairobi 🦒🥬 its tongue is PURPLE!")
	end
end

local KE_SPECIES = { "lion", "elephant", "giraffe", "zebra", "rhino", "buffalo", "hippo", "ostrich", "gazelle", "wildebeest", "crocodile" }
local function sendPassport(plr, new)
	local d = Data[plr]
	if d then
		ClientRE:FireClient(plr, "passport", { seen = d.passport or {}, new = new or {}, all = KE_SPECIES })
	end
end
actions.passportGet = function(plr)
	sendPassport(plr)
end
actions.safariPhoto = function(plr, list)
	local s, d = Session[plr], Data[plr]
	local root = getRoot(plr)
	if not (s and d and root and WB.kePens) or s.zone ~= "kenya" or type(list) ~= "table" then
		return
	end
	if s.photoT and os.clock() - s.photoT < 1.2 then
		return
	end
	s.photoT = os.clock()
	d.passport = type(d.passport) == "table" and d.passport or {}
	local new = {}
	for i, sp in ipairs(list) do
		if i > 12 then
			break
		end
		if type(sp) == "string" and table.find(KE_SPECIES, sp) and not d.passport[sp] then
			for _, pen in ipairs(WB.kePens) do
				if pen.species[sp] then
					local dx = math.max(0, math.abs(root.Position.X - pen.center.X) - pen.hx)
					local dz = math.max(0, math.abs(root.Position.Z - pen.center.Z) - pen.hz)
					if dx * dx + dz * dz < 200 * 200 then
						d.passport[sp] = true
						table.insert(new, sp)
						break
					end
				end
			end
		end
	end
	if #new > 0 then
		addCash(plr, 40 * #new)
		addXP(plr, 15 * #new, "Safari photos")
		local got = 0
		for _, sp in ipairs(KE_SPECIES) do
			if d.passport[sp] then
				got += 1
			end
		end
		if got == #KE_SPECIES then
			addCash(plr, 500)
			addXP(plr, 150, "Safari Passport complete")
			notify(plr, "🏆 SAFARI PASSPORT COMPLETE! All " .. got .. " animals photographed — +$500!", "good")
			createPost(plr, "Completed my Safari Photo Passport in Nairobi National Park 📷🦁🦒🦓🦏🦛 all " .. got .. " animals!")
		else
			notify(plr, "📔 New in your Safari Passport! (" .. got .. "/" .. #KE_SPECIES .. ") +$" .. 40 * #new, "good")
		end
	end
	sendPassport(plr, new)
end

actions.cableDone = function(plr)
	local s = Session[plr]
	local ride = s and s.cableRide
	if not ride then
		return
	end
	s.cableRide = nil
	task.delay(0.5, function()
		s.lift = false
	end)
	local R = WB.cableRides[ride.id]
	notify(plr, R.msg[ride.dir], "good")
	s.cableXP = s.cableXP or {}
	if not s.cableXP[ride.id] then
		s.cableXP[ride.id] = true
		addXP(plr, 40, R.name)
		createPost(plr, R.post)
	end
end

actions.skyCapsuleDone = function(plr)
	local s = Session[plr]
	local ride = s and s.capsuleRide
	if not ride then
		return
	end
	s.capsuleRide = nil
	task.delay(0.5, function()
		s.lift = false
	end)
	notify(plr, CAPSULE_HELLO[ride.to] or "🚡 Doors opening!", "good")
	s.capsuleXP = s.capsuleXP or {}
	if ride.to > 1 and not s.capsuleXP[ride.to] then
		s.capsuleXP[ride.to] = true
		addXP(plr, ride.to >= 7 and 40 or 15, "Sky Capsule")
		if ride.to == 8 then
			createPost(plr, "Rode the glass SKY CAPSULE up the outside of the tower to the Sky Lounge — 585 m up! 🚡🌆")
		end
	end
end

actions.setHome = function(plr, zoneId)
	local d, s = Data[plr], Session[plr]
	local zone = type(zoneId) == "string" and WB.zones[zoneId]
	if not (d and s and zone) or zoneId == "space" or s.zone ~= zoneId then
		return
	end
	d.homeCity = zoneId
	notify(plr, "🏠 " .. zone.name .. " is now your home city! You'll start here when you join.", "good")
	sendState(plr)
	saveData(plr)
end

actions.spaceFlight = function(plr, id)
	local d, s = Data[plr], Session[plr]
	local root = getRoot(plr)
	if type(id) ~= "string" or not (d and s and root) or s.traveling or s.parasail then
		return
	end
	if not WB.built then
		notify(plr, "🏗️ The planets are still being built — ready in a moment!", "bad")
		return
	end
	if not s.astro then
		notify(plr, "👨‍🚀 Turn on ASTRONAUT MODE first (📱 Phone → Space)!", "bad")
		return
	end
	if s.zone == "space" then
		if id == "earth" then
			local hc = d.homeCity
			doTravel(plr, (type(hc) == "string" and hc ~= "space" and WB.zones[hc]) and hc or "home", "ship", { name = "Earth", emoji = "🌍" })
		elseif WB.planets and WB.planets[id] then
			promptHandlers.planetTrip(plr, id, "ship")
		end
		return
	end
	if id == "earth" or not (WB.planets and WB.planets[id]) then
		return
	end
	releaseCamel(plr)
	if not d.ship then
		if not WB.rocketPad or (root.Position - WB.rocketPad).Magnitude > 45 then
			notify(plr, "🛸 Go to the SPACE CENTER in Sunny City to board the spaceship (or buy your own Spaceship)!", "bad")
			return
		end
		if not trySpend(plr, CATALOG.MOON_PRICE) then
			return
		end
	end
	endRace(plr)
	if s.penalty then
		endPenalty(plr, true)
	end
	doTravel(plr, "space", "ship", WB.planets[id])
	if id ~= "moon" then
		-- straight on from the Moon to the planet once the ship lands
		task.spawn(function()
			local t0 = os.clock()
			repeat
				task.wait(0.25)
			until not Data[plr] or Session[plr] ~= s or (s.zone == "space" and not s.traveling) or os.clock() - t0 > 15
			if Data[plr] and Session[plr] == s and s.zone == "space" and not s.traveling then
				local dest = WB.planets[id]
				teleport(plr, dest.spawn)
				plr:SetAttribute("Planet", id)
				notify(plr, dest.emoji .. " Welcome to " .. dest.name .. "!", "good")
			end
		end)
	end
end

promptHandlers.boardShip = function(plr)
	ClientRE:FireClient(plr, "openApp", "space")
end

actions.equipPet = function(plr, petId)
	local d = Data[plr]
	if petId == "" then
		d.pet = ""
	elseif type(petId) == "string" and table.find(d.pets, petId) then
		d.pet = petId
	else
		return
	end
	spawnPet(plr)
	sendState(plr)
end

local function atCloset(plr)
	local t = Session[plr].closetAt
	if t and os.clock() - t < 600 then
		return true
	end
	notify(plr, "👕 Go to DRIP FASHION in Sunny City to buy clothes!", "bad")
	return false
end

actions.buyOutfit = function(plr, id)
	local d = Data[plr]
	local o = outfitById[id]
	if not o or o.passport or table.find(d.outfits, id) or not atCloset(plr) then
		return
	end
	if trySpend(plr, o.price) then
		table.insert(d.outfits, id)
		d.outfit = id
		notify(plr, "👕 You bought " .. o.name .. "! Looking fresh!", "good")
		sendState(plr)
		applyLook(plr)
	end
end

actions.wearOutfit = function(plr, id)
	local d = Data[plr]
	if type(id) ~= "string" or not table.find(d.outfits, id) then
		return
	end
	d.outfit = id
	if Session[plr].astro then
		Session[plr].astro = false
		plr:SetAttribute("Astronaut", false)
		pcall(spaceGear, plr, Session[plr].zone == "space", false)
	end
	sendState(plr)
	applyLook(plr)
end

actions.buyAcc = function(plr, id)
	local d = Data[plr]
	local a = accById[id]
	if not a or table.find(d.accs, id) or not atCloset(plr) then
		return
	end
	if trySpend(plr, a.price) then
		table.insert(d.accs, id)
		table.insert(d.accOn, id)
		notify(plr, "✨ You bought " .. a.name .. "!", "good")
		if id == "crown" then
			createPost(plr, "Just bought a ROYAL CROWN 👑 bow down!")
		end
		sendState(plr)
		if plr.Character then
			WB.applyAccessories(plr.Character, d.accOn)
		end
	end
end

actions.toggleAcc = function(plr, id)
	local d = Data[plr]
	if type(id) ~= "string" or not table.find(d.accs, id) then
		return
	end
	local i = table.find(d.accOn, id)
	if i then
		table.remove(d.accOn, i)
	else
		table.insert(d.accOn, id)
	end
	sendState(plr)
	if plr.Character then
		WB.applyAccessories(plr.Character, d.accOn)
	end
end

local COL_X = { -8, 0, 8 }
local KEEPER_X = { -7, 0, 7 }
actions.penaltyShot = function(plr, zone)
	local s = Session[plr]
	local pen = s.penalty
	if not pen or pen.busy or type(zone) ~= "number" then
		return
	end
	zone = math.floor(zone)
	if zone < 1 or zone > 6 then
		return
	end
	pen.busy = true
	pen.shots += 1
	local col = (zone - 1) % 3 + 1
	local high = zone <= 3
	local corner = high and col ~= 2
	local keeperCol = math.random(1, 3)
	local result
	if math.random() < (corner and 0.18 or (high and 0.08 or 0.04)) then
		result = "miss"
	elseif keeperCol == col and not (corner and math.random() < 0.5) then
		result = "saved"
	else
		result = "goal"
	end
	if result == "goal" then
		pen.goals += 1
	end
	local P = WB.penalty
	local target
	if result == "miss" then
		target = P.goalLine + Vector3.new(col == 2 and 0 or (col == 1 and -15 or 15), col == 2 and 11 or 4, -2)
	elseif result == "saved" then
		target = P.goalLine + Vector3.new(KEEPER_X[keeperCol], high and 4 or 2, 2.5)
	else
		target = P.goalLine + Vector3.new(COL_X[col], high and 6 or 1.5, -2)
	end
	-- keeper dive (facing +Z, so a dive to world -X tilts the opposite way)
	local tilt = keeperCol == 1 and math.rad(-70) or (keeperCol == 3 and math.rad(70) or 0)
	local keeperTarget = (pen.keeperCf + Vector3.new(KEEPER_X[keeperCol], keeperCol == 2 and 1 or -0.6, 0)) * CFrame.Angles(0, 0, tilt)
	task.spawn(function()
		for i = 1, 8 do
			if s.penalty ~= pen then
				return
			end
			pen.npc:PivotTo(pen.keeperCf:Lerp(keeperTarget, i / 8))
			task.wait(0.03)
		end
	end)
	local ball = P.ball
	ball.CFrame = CFrame.new(P.spot + Vector3.new(0, 1, 0))
	ball.Transparency = 0
	TweenService:Create(ball, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { CFrame = CFrame.new(target) }):Play()
	if result == "saved" then
		task.delay(0.5, function()
			TweenService:Create(ball, TweenInfo.new(0.5), { CFrame = CFrame.new(P.spot + Vector3.new(math.random(-6, 6), 1, 4)) }):Play()
		end)
	end
	WB.say(pen.npc, result == "goal" and "Nice shot! 😮" or (result == "saved" and "SAVED! 🧤" or "Ha! Over the bar! 😂"))
	ClientRE:FireClient(plr, "penaltyShotResult", { result = result, shots = pen.shots, goals = pen.goals })
	task.delay(1.8, function()
		if s.penalty ~= pen then
			return
		end
		pen.npc:PivotTo(pen.keeperCf)
		ball.CFrame = CFrame.new(P.spot + Vector3.new(0, 1, 0))
		pen.busy = false
		if pen.shots >= 5 then
			endPenalty(plr, false)
		else
			ClientRE:FireClient(plr, "penaltyReady")
		end
	end)
end

actions.penaltyQuit = function(plr)
	endPenalty(plr, true)
end

actions.pilotResult = function(plr, score)
	local d, s = Data[plr], Session[plr]
	local job = s.pilot
	if not job or type(score) ~= "number" then
		return
	end
	s.pilot = nil
	if os.clock() - job.t < 18 or s.traveling then
		return
	end
	score = math.clamp(score, 0, 1)
	local pay = math.floor(100 + 300 * score)
	d.pilotFlights += 1
	d.cash += pay
	notify(plr, "👨‍✈️ Smooth flight: " .. math.floor(score * 100) .. "%! Captain's pay: $" .. pay, "good")
	addXP(plr, 50, "Pilot job")
	sendState(plr)
	if s.penalty then
		endPenalty(plr, true)
	end
	doTravel(plr, job.dest, "plane")
end

actions.pilotCancel = function(plr)
	Session[plr].pilot = nil
end

actions.trainResult = function(plr, hits)
	local d, s = Data[plr], Session[plr]
	local job = s.train
	if not job or type(hits) ~= "number" then
		return
	end
	s.train = nil
	if os.clock() - job.t < 3 then
		return
	end
	hits = math.clamp(math.floor(hits), 0, 10)
	local pay = hits * 40 + (hits == 10 and 300 or 0)
	d.trainings += 1
	d.followers += hits
	d.cash += pay
	notify(plr, "⚽ Training done: " .. hits .. "/10 perfect touches! +$" .. pay .. " and +" .. hits .. " followers" .. (hits == 10 and " (PERFECT BONUS!)" or ""), "good")
	addXP(plr, 10 + hits * 3, "Training")
	sendState(plr)
end

actions.trainCancel = function(plr)
	Session[plr].train = nil
end

actions.devMoney = function(plr)
	if RunService:IsStudio() then
		addCash(plr, 1000000)
		notify(plr, "🧪 Studio test mode: +$1,000,000", "good")
	end
end

actions.spawnVehicle = function(plr, id)
	if type(id) == "string" then
		spawnVehicle(plr, id)
	end
end

actions.despawnVehicle = function(plr)
	local s = Session[plr]
	if s.vehicle then
		s.vehicle:Destroy()
		s.vehicle = nil
	end
end

actions.goHome = function(plr)
	local d, s = Data[plr], Session[plr]
	if not d.house then
		notify(plr, "🏠 You don't own a house yet. Houses are for sale in Sunny City ($" .. fmt(CATALOG.HOUSE_PRICE) .. ")", "bad")
		return
	end
	if s.traveling then
		return
	end
	if not s.plot and not assignPlot(plr) then
		notify(plr, "No free house plot on this server, sorry!", "bad")
		return
	end
	teleport(plr, s.plot.homeCf)
	setZone(plr, "home")
end

actions.buyHaircut = function(plr, style, colorName)
	local d = Data[plr]
	if type(style) ~= "string" or type(colorName) ~= "string" then
		return
	end
	local color = CATALOG.HAIR_COLORS[colorName]
	if not (color and (style == "Default" or table.find(WB.HAIRSTYLES, style))) then
		return
	end
	if style ~= "Default" and not trySpend(plr, CATALOG.HAIRCUT_PRICE) then
		return
	end
	d.hair, d.hairColor = style, colorName
	if plr.Character then
		WB.applyHair(plr.Character, style, color)
	end
	notify(plr, "💈 Looking fresh! New style: " .. style, "good")
	sendState(plr)
end

actions.finishHaircutJob = function(plr, style)
	local d, s = Data[plr], Session[plr]
	local job = s.job
	if not job then
		return
	end
	s.job = nil
	if os.clock() - job.t < 2.5 then
		return
	end
	local npc = WB.customers[job.customer]
	if style == job.wanted then
		local pay = 60 + math.random(0, 40)
		d.haircutsDone += 1
		addCash(plr, pay)
		notify(plr, "✂ Perfect " .. job.wanted .. "! The customer paid $" .. pay .. " (with tip)", "good")
		addXP(plr, 25, "Haircut")
		if npc then
			WB.applyHair(npc, job.wanted, Color3.fromRGB(70, 45, 30))
			WB.say(npc, "WOW I love it!! 😍")
		end
	else
		addCash(plr, 10)
		notify(plr, "😬 Oops! They wanted a " .. job.wanted .. ". They only paid $10.", "bad")
		if npc then
			if type(style) == "string" and table.find(WB.HAIRSTYLES, style) then
				WB.applyHair(npc, style, Color3.fromRGB(70, 45, 30))
			end
			WB.say(npc, "Hey! That's not what I asked for! 😡")
		end
	end
end

actions.cancelHaircutJob = function(plr)
	Session[plr].job = nil
end

actions.createChannel = function(plr, name)
	local d = Data[plr]
	if type(name) ~= "string" then
		return
	end
	name = name:gsub("^%s+", ""):gsub("%s+$", "")
	if #name < 3 or #name > 24 then
		notify(plr, "Channel name must be 3–24 characters.", "bad")
		return
	end
	local filtered = filterText(plr, name)
	if not filtered then
		notify(plr, "Couldn't check that name right now, try again.", "bad")
		return
	end
	d.channel = filtered
	notify(plr, "▶ Your TubeStar channel \"" .. filtered .. "\" is LIVE! Record your first video!", "good")
	sendState(plr)
end

local milestones = { { 100, "🥉 Bronze Creator" }, { 1000, "🥈 Silver Play Button" }, { 10000, "🥇 Gold Play Button" }, { 100000, "💎 Diamond Play Button" }, { 1000000, "🔴 Ruby Play Button" } }

actions.recordVideo = function(plr, topic)
	local d, s = Data[plr], Session[plr]
	if d.channel == "" or type(topic) ~= "string" or not table.find(CATALOG.VIDEO_TOPICS, topic) then
		return
	end
	if s.lastVideo and os.clock() - s.lastVideo < 4 then
		return
	end
	s.lastVideo = os.clock()
	local bonus, reason = 1, nil
	local zone = s.zone
	if topic:find("Travel") and zone ~= "home" then
		bonus, reason = 2.5, "filmed abroad!"
	elseif topic:find("Space") then
		if zone == "space" then
			bonus, reason = 5, "filmed ON THE MOON!"
		else
			bonus, reason = 0.5, "better if you film it in space..."
		end
	elseif topic:find("Football") and zone == "spain" then
		bonus, reason = 3, "filmed at the stadium!"
	elseif topic:find("Gaming") and d.gs then
		bonus, reason = 2, "played on GameStation 5!"
	elseif topic:find("Car") then
		if table.find(d.cars, "veleno") then
			bonus, reason = 3.5, "hypercar review!"
		elseif #d.cars > 0 then
			bonus, reason = 2, "reviewed your own car!"
		else
			bonus, reason = 0.6, "you don't own a car..."
		end
	elseif topic:find("Haircut") and d.haircutsDone >= 3 then
		bonus, reason = 2, "pro barber skills!"
	elseif topic:find("Pet") then
		if d.pet == "dragon" or d.pet == "unicorn" then
			bonus, reason = 4, "a magical pet went viral!"
		elseif d.pet ~= "" then
			bonus, reason = 2.5, "cute pet content!"
		else
			bonus, reason = 0.4, "you don't have a pet out..."
		end
	end
	local reach = 1 + math.sqrt(d.subs) / 6
	local views = math.floor(math.random(40, 120) * reach * bonus * (math.random(80, 160) / 100))
	local newSubs = math.max(1, math.floor(views * math.random(4, 12) / 100))
	local cash = math.floor(views * 0.3)
	local before = d.subs
	d.subs += newSubs
	d.totalViews += views
	d.videos += 1
	d.cash += cash
	for _, m in ipairs(milestones) do
		if before < m[1] and d.subs >= m[1] then
			notify(plr, "🏆 " .. fmt(m[1]) .. " subscribers! You earned the " .. m[2] .. "!", "good")
			createPost(plr, "Just hit " .. fmt(m[1]) .. " subs on TubeStar!! " .. m[2] .. " 🎉")
		end
	end
	ClientRE:FireClient(plr, "videoResult", { topic = topic, views = views, subs = newSubs, cash = cash, reason = reason })
	addXP(plr, 20, "Video")
	sendState(plr)
end

actions.post = function(plr, text)
	local s = Session[plr]
	if type(text) ~= "string" then
		return
	end
	text = text:sub(1, 140)
	if #text:gsub("%s", "") == 0 then
		return
	end
	if s.lastPost and os.clock() - s.lastPost < 8 then
		notify(plr, "Slow down! Wait a few seconds before posting again.", "bad")
		return
	end
	s.lastPost = os.clock()
	local filtered = filterText(plr, text)
	if not filtered then
		notify(plr, "Couldn't post right now, try again.", "bad")
		return
	end
	createPost(plr, filtered)
	addXP(plr, 10, "Post")
end

actions.likePost = function(plr, id)
	for _, p in ipairs(posts) do
		if p.id == id then
			if p.authorId == plr.UserId or p.likedBy[plr.UserId] then
				return
			end
			p.likedBy[plr.UserId] = true
			p.likes += 1
			ClientRE:FireAllClients("postUpdate", p.id, p.likes)
			updateBoard()
			local author = Players:GetPlayerByUserId(p.authorId)
			if author and Data[author] then
				Data[author].followers += 1
				notify(author, "❤ " .. plr.DisplayName .. " liked your post! +1 follower", "good")
				sendState(author)
			end
			return
		end
	end
end

actions.footballStart = function(plr)
	Session[plr].footballStart = os.clock()
end

actions.footballResult = function(plr, my, ai)
	local d, s = Data[plr], Session[plr]
	if not s.footballStart or type(my) ~= "number" or type(ai) ~= "number" then
		return
	end
	local elapsed = os.clock() - s.footballStart
	s.footballStart = nil
	if elapsed < 50 then
		return
	end
	my, ai = math.clamp(math.floor(my), 0, 30), math.clamp(math.floor(ai), 0, 30)
	if my > ai then
		d.footballWins += 1
		addCash(plr, 250 + 25 * math.min(my, 10))
		notify(plr, "🏆 You WON " .. my .. "-" .. ai .. "! +$" .. (250 + 25 * math.min(my, 10)), "good")
		addXP(plr, 60, "Football win")
	elseif my == ai then
		addCash(plr, 75)
		notify(plr, "🤝 Draw " .. my .. "-" .. ai .. ". +$75")
		addXP(plr, 30, "Football")
	else
		addCash(plr, 20)
		notify(plr, "😢 Lost " .. my .. "-" .. ai .. ". +$20 for trying")
		addXP(plr, 15, "Football")
	end
end

ActionRE.OnServerEvent:Connect(function(plr, action, a, b)
	if type(action) ~= "string" then
		return
	end
	local h = actions[action]
	if h and Data[plr] then
		h(plr, a, b)
	elseif action == "ready" then
		-- the player's save is still loading: answer as soon as it is ready
		task.spawn(function()
			local t0 = os.clock()
			while not Data[plr] and plr.Parent and os.clock() - t0 < 60 do
				task.wait(0.25)
			end
			if Data[plr] then
				actions.ready(plr)
			end
		end)
	end
end)

------------------------------------------------------------------
-- Players joining / leaving
------------------------------------------------------------------
local function onCharacter(plr, char)
	local d = Data[plr]
	if not d then
		return
	end
	-- players walk straight past the people in the world (no bumping into them)
	local function playerGroup(p)
		if p:IsA("BasePart") then
			pcall(function()
				p.CollisionGroup = "Players"
			end)
		end
	end
	for _, p in ipairs(char:GetDescendants()) do
		playerGroup(p)
	end
	char.DescendantAdded:Connect(playerGroup)
	setZone(plr, "home")
	-- 🏠 start in the player's own home city (chosen in 📱 Travel)
	local hc = d.homeCity
	local hz = type(hc) == "string" and hc ~= "home" and hc ~= "space" and WB.zones and WB.zones[hc]
	if hz and hz.spawn then
		task.spawn(function()
			local hrp = char:WaitForChild("HumanoidRootPart", 10)
			task.wait(0.3)
			if not WB.built then
				notify(plr, "🏗️ Your home city " .. hz.name .. " is being built — we'll take you there in a moment!")
				local t0 = os.clock()
				while not WB.built and os.clock() - t0 < 300 do
					task.wait(1)
				end
			end
			local ss = Session[plr]
			if hrp and plr.Character == char and Data[plr] and ss and not ss.traveling then
				teleport(plr, hz.spawn)
				setZone(plr, hc)
			end
		end)
	end
	local s = Session[plr]
	s.outfitApplied = false
	if s.penalty then
		endPenalty(plr, true)
	end
	endRace(plr)
	task.delay(1, function()
		if plr.Character == char then
			updateNameTag(plr)
		end
	end)
	local function applyHair()
		if char.Parent and plr.Character == char then
			applyLook(plr)
			updateNameTag(plr)
			local ss = Session[plr]
			if ss and ss.astro then
				pcall(spaceGear, plr, true, true)
			end
		end
	end
	if plr:HasAppearanceLoaded() then
		task.delay(0.5, applyHair)
	else
		local conn
		conn = plr.CharacterAppearanceLoaded:Connect(function(c)
			conn:Disconnect()
			if c == char then
				applyHair()
			end
		end)
		task.delay(6, function()
			if conn.Connected then
				conn:Disconnect()
				applyHair()
			end
		end)
	end
end

local function onPlayerAdded(plr)
	local d = loadData(plr)
	Data[plr] = d
	Session[plr] = { zone = "home", dailyReady = (d.lastDaily or 0) < today() }
	local ls = Instance.new("Folder")
	ls.Name = "leaderstats"
	local lv = Instance.new("IntValue")
	lv.Name = "Level"
	lv.Parent = ls
	local cash = Instance.new("IntValue")
	cash.Name = "Cash"
	cash.Parent = ls
	local fol = Instance.new("IntValue")
	fol.Name = "Followers"
	fol.Parent = ls
	ls.Parent = plr
	plr:SetAttribute("MapHidden", d.mapHidden == true) -- the player switched the minimap off
	if d.house then
		assignPlot(plr)
	end
	if d.pet ~= "" then
		task.delay(3, function()
			if Data[plr] then
				spawnPet(plr)
			end
		end)
	end
	plr.CharacterAdded:Connect(function(char)
		onCharacter(plr, char)
	end)
	if plr.Character then
		onCharacter(plr, plr.Character)
	end
	-- send the phone's menus straight away (the player's screen may have asked while the world was being built)
	local ok, err = pcall(actions.ready, plr)
	if not ok then
		warn("[GameServer] ready: " .. tostring(err))
		sendState(plr)
	end
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, p in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, p)
end
workspace:SetAttribute("WorldReady", true)
task.spawn(function()
	while not WB.built do
		task.wait(1)
	end
	workspace:SetAttribute("WorldProgress", 1)
	workspace:SetAttribute("AllCitiesReady", true) -- (also if the build stopped early, so nobody waits on the loading screen for ever)
	for _, plr in ipairs(Players:GetPlayers()) do
		if Data[plr] then
			pcall(actions.ready, plr)
		end
	end
end)

Players.PlayerRemoving:Connect(function(plr)
	saveData(plr)
	endPenalty(plr, true)
	local s = Session[plr]
	if s and s.vehicle then
		s.vehicle:Destroy()
	end
	if s and s.petModel then
		s.petModel:Destroy()
	end
	freePlot(plr)
	Data[plr] = nil
	Session[plr] = nil
end)

game:BindToClose(function()
	for _, plr in ipairs(Players:GetPlayers()) do
		saveData(plr)
	end
	task.wait(1)
end)

-- salary + YouTube ad money every minute, autosave
task.spawn(function()
	while true do
		task.wait(60)
		for plr, d in pairs(Data) do
			local ad = math.floor(d.subs * 0.05)
			d.cash += CATALOG.SALARY + ad
			notify(plr, "💵 Payday! +$" .. CATALOG.SALARY .. (ad > 0 and (" and +$" .. fmt(ad) .. " TubeStar ad money") or ""), "good")
			sendState(plr)
			saveData(plr)
		end
	end
end)

------------------------------------------------------------------
-- Leaderboards (global top 10, shown on the boards at Sunny City airport)
------------------------------------------------------------------
local boards = {}
pcall(function()
	boards.cash = DataStoreService:GetOrderedDataStore("WHL_TopCash_v1")
	boards.followers = DataStoreService:GetOrderedDataStore("WHL_TopFollowers_v1")
	boards.race = DataStoreService:GetOrderedDataStore("WHL_TopRace_v1")
end)
local nameCache = {}
local function nameOf(userId)
	userId = tonumber(userId)
	if not userId then
		return "?"
	end
	local plr = Players:GetPlayerByUserId(userId)
	if plr then
		return plr.DisplayName
	end
	if nameCache[userId] == nil then
		local ok, n = pcall(function()
			return Players:GetNameFromUserIdAsync(userId)
		end)
		nameCache[userId] = ok and n or "Player"
	end
	return nameCache[userId]
end

local function topList(ods, ascending)
	if not ods then
		return nil
	end
	local ok, page = pcall(function()
		return ods:GetSortedAsync(ascending, 10):GetCurrentPage()
	end)
	if not ok then
		return nil
	end
	return page
end

local function localList(field, ascending)
	local list = {}
	for plr, d in pairs(Data) do
		local v = d[field]
		if v and v > 0 then
			table.insert(list, { key = tostring(plr.UserId), value = field == "bestRace" and math.floor(v * 100) or v })
		end
	end
	table.sort(list, function(a, b)
		if ascending then
			return a.value < b.value
		end
		return a.value > b.value
	end)
	return list
end

local function showBoard(label, title, list, formatter)
	if not label then
		return
	end
	local lines = { title }
	if not list or #list == 0 then
		table.insert(lines, "\nNo one yet — be the first!")
	else
		local medals = { "🥇", "🥈", "🥉" }
		for i = 1, math.min(10, #list) do
			table.insert(lines, (medals[i] or (i .. ".")) .. " " .. nameOf(list[i].key) .. "  —  " .. formatter(list[i].value))
		end
	end
	label.Text = table.concat(lines, "\n")
end

task.spawn(function()
	task.wait(10)
	local studio = RunService:IsStudio()
	while true do
		-- save everyone's numbers (not in Studio, so test money never reaches the real boards)
		if not studio then
			for plr, d in pairs(Data) do
				local key = tostring(plr.UserId)
				pcall(function()
					if boards.cash then boards.cash:SetAsync(key, math.floor(d.cash)) end
					if boards.followers then boards.followers:SetAsync(key, math.floor(d.followers)) end
					if boards.race and d.bestRace > 0 then boards.race:SetAsync(key, math.floor(d.bestRace * 100)) end
				end)
			end
		end
		local lb = WB.leaderBoards or {}
		local cashTop = (not studio and topList(boards.cash, false)) or localList("cash", false)
		local folTop = (not studio and topList(boards.followers, false)) or localList("followers", false)
		local raceTop = (not studio and topList(boards.race, true)) or localList("bestRace", true)
		showBoard(lb.cash, "💰 RICHEST PLAYERS", cashTop, function(v) return "$" .. fmt(v) end)
		showBoard(lb.followers, "👥 MOST FOLLOWERS", folTop, function(v) return fmt(v) end)
		showBoard(lb.race, "🏁 FASTEST STREET RACE", raceTop, function(v) return string.format("%.2fs", v / 100) end)
		task.wait(studio and 20 or 120)
	end
end)

------------------------------------------------------------------
-- 🛂 World Passport + 📅 daily challenges
-- Walk up to a famous place (the ones in 📱 Places) to get its stamp.
-- Every stamp in a city = a city badge 🏅; badges unlock passport outfits.
-- Three new challenges every day, on top of the 7-day login reward.
------------------------------------------------------------------
local PASSPORT = {
	stampCash = 100, stampXP = 25, cityCash = 2000, cityXP = 300,
	taskCash = 500, taskXP = 75, bonusCash = 1500, bonusXP = 150,
	near = 34,
	pool = {
		{ id = "visit", text = "📍 Visit 3 famous places (📱 Places)", need = 3 },
		{ id = "job", text = "💼 Do a job: pilot flight, football training or barber shift", need = 1 },
		{ id = "food", text = "🍔 Buy 2 snacks or meals", need = 2 },
		{ id = "taxi", text = "🚕 Take 2 taxi rides", need = 2 },
		{ id = "fly", text = "✈️ Fly to another city", need = 1 },
		{ id = "lift", text = "🛗 Ride a tower lift", need = 1 },
		{ id = "video", text = "🎬 Record a TubeStar video", need = 1 },
		{ id = "race", text = "🏁 Finish a street race", need = 1 },
		{ id = "post", text = "🐦 Post on Chirp", need = 1 },
		{ id = "fun", text = "🎢 Finish a fun ride (cable car, parasail, dune buggy, big wheel, sky capsule, jungle boat or gift catch)", need = 1 },
	},
}

-- a new set of 3 challenges each day (the first is always "visit places")
function PASSPORT.ensureDaily(plr)
	local d = Data[plr]
	local t = today()
	if type(d.daily) == "table" and d.daily.day == t and type(d.daily.list) == "table" then
		return false
	end
	local rng = Random.new(t * 131 + math.abs(plr.UserId) % 100000)
	local idx = {}
	for i = 2, #PASSPORT.pool do
		table.insert(idx, i)
	end
	local list = {}
	for n = 1, 3 do
		local p = PASSPORT.pool[n == 1 and 1 or table.remove(idx, rng:NextInteger(1, #idx))]
		table.insert(list, { id = p.id, text = p.text, need = p.need, got = 0, done = false })
	end
	d.daily = { day = t, list = list, seen = {}, bonus = false }
	return true
end

function PASSPORT.progress(plr, id, n)
	local d = Data[plr]
	if not d then
		return
	end
	PASSPORT.ensureDaily(plr)
	local changed = false
	for _, c in ipairs(d.daily.list) do
		if c.id == id and not c.done then
			changed = true
			c.got = math.min(c.need, (c.got or 0) + (n or 1))
			if c.got >= c.need then
				c.done = true
				d.cash += PASSPORT.taskCash
				notify(plr, "✅ Daily challenge done: " .. c.text .. "  +$" .. fmt(PASSPORT.taskCash), "good")
				addXP(plr, PASSPORT.taskXP, "Daily challenge")
			end
		end
	end
	if changed and not d.daily.bonus then
		local all = true
		for _, c in ipairs(d.daily.list) do
			all = all and c.done
		end
		if all then
			d.daily.bonus = true
			d.cash += PASSPORT.bonusCash
			notify(plr, "🌟 ALL 3 daily challenges done! Bonus +$" .. fmt(PASSPORT.bonusCash) .. ". New ones tomorrow!", "good")
			addXP(plr, PASSPORT.bonusXP, "Daily bonus")
		end
	end
	if changed then
		sendState(plr)
	end
end

function PASSPORT.visit(plr, d, zone, list, name)
	PASSPORT.ensureDaily(plr)
	d.daily.seen = d.daily.seen or {}
	if not d.daily.seen[name] then
		d.daily.seen[name] = true
		PASSPORT.progress(plr, "visit", 1)
	end
	d.stamps = type(d.stamps) == "table" and d.stamps or {}
	d.badges = type(d.badges) == "table" and d.badges or {}
	local book = d.stamps[zone.id] or {}
	d.stamps[zone.id] = book
	if book[name] then
		return
	end
	book[name] = true
	local got, total = 0, #list - 1
	for i = 2, #list do
		if book[list[i].name] then
			got += 1
		end
	end
	d.cash += PASSPORT.stampCash
	ClientRE:FireClient(plr, "stamp", name, zone.emoji .. " " .. zone.name, got, total)
	addXP(plr, PASSPORT.stampXP, "Passport stamp")
	if got >= total and total > 0 and not d.badges[zone.id] then
		d.badges[zone.id] = true
		d.cash += PASSPORT.cityCash
		local nb = 0
		for _ in pairs(d.badges) do
			nb += 1
		end
		notify(plr, "🏅 CITY COMPLETE! Every stamp in " .. zone.name .. "! +$" .. fmt(PASSPORT.cityCash) .. " (" .. nb .. " cities done)", "good")
		addXP(plr, PASSPORT.cityXP, "City badge")
		for _, other in ipairs(Players:GetPlayers()) do
			if other ~= plr then
				notify(other, "🏅 " .. plr.DisplayName .. " completed the " .. zone.name .. " passport page!")
			end
		end
		for _, o in ipairs(CATALOG.OUTFITS) do
			if o.passport and nb >= o.passport and not table.find(d.outfits, o.id) then
				table.insert(d.outfits, o.id)
				notify(plr, "🎁 Passport reward: " .. o.name .. "! Wear it from 📱 Closet.", "good")
			end
		end
	end
	sendState(plr)
end

function PASSPORT.check(plr, d, s)
	if PASSPORT.ensureDaily(plr) then
		sendState(plr)
	end
	local zone = WB.zones[s.zone]
	local list = zone and zone.taxi
	local root = getRoot(plr)
	if not (list and root) then
		return
	end
	local p = root.Position
	for i = 2, #list do
		local t = list[i]
		local tp = t.pos or (t.cf and t.cf.Position)
		if tp then
			local dx, dz = p.X - tp.X, p.Z - tp.Z
			if dx * dx + dz * dz < PASSPORT.near * PASSPORT.near and math.abs(p.Y - tp.Y) < (t.pos and 80 or 30) then
				PASSPORT.visit(plr, d, zone, list, t.name)
			end
		end
	end
end

task.spawn(function()
	while true do
		task.wait(2)
		for plr, d in pairs(Data) do
			local s = Session[plr]
			if s and plr.Parent and not s.traveling and not s.taxi then
				local ok, err = pcall(PASSPORT.check, plr, d, s)
				if not ok then
					warn("[Passport] " .. tostring(err))
				end
			end
		end
	end
end)

-- count challenge progress by watching what the normal game handlers did
do
	local function hookDaily(tbl, name, id, snap, ok)
		local f = tbl[name]
		if not f then
			return
		end
		tbl[name] = function(plr, ...)
			local before = Data[plr] and Session[plr] and snap(plr)
			f(plr, ...)
			if before ~= nil and Data[plr] and Session[plr] and ok(before, snap(plr)) then
				pcall(PASSPORT.progress, plr, id, 1)
			end
		end
	end
	local function less(a, b)
		return b < a
	end
	local function more(a, b)
		return b > a
	end
	local function turnedOn(a, b)
		return (not a) and b
	end
	local function wasOn(a)
		return a
	end
	local function sflag(field)
		return function(p)
			local v = Session[p][field]
			return v ~= nil and v ~= false
		end
	end
	local function dnum(field)
		return function(p)
			return tonumber(Data[p][field]) or 0
		end
	end
	local function cash(p)
		return Data[p].cash
	end
	hookDaily(promptHandlers, "buySnack", "food", cash, less)
	hookDaily(actions, "orderDish", "food", cash, less)
	hookDaily(actions, "taxi", "taxi", sflag("taxi"), turnedOn)
	hookDaily(actions, "travel", "fly", sflag("traveling"), turnedOn)
	hookDaily(promptHandlers, "towerLift", "lift", sflag("lift"), turnedOn)
	hookDaily(promptHandlers, "burjUp", "lift", sflag("lift"), turnedOn)
	local function jobs(p)
		local d = Data[p]
		return (d.pilotFlights or 0) + (d.trainings or 0) + (d.haircutsDone or 0)
	end
	hookDaily(actions, "pilotResult", "job", jobs, more)
	hookDaily(actions, "trainResult", "job", jobs, more)
	hookDaily(actions, "finishHaircutJob", "job", jobs, more)
	hookDaily(actions, "recordVideo", "video", dnum("videos"), more)
	hookDaily(actions, "raceCP", "race", dnum("races"), more)
	hookDaily(actions, "post", "post", function()
		return posts[1] or false
	end, function(a, b)
		return b ~= a and b ~= false
	end)
	hookDaily(actions, "parasailDone", "fun", sflag("parasail"), wasOn)
	hookDaily(actions, "duneDone", "fun", sflag("duneRide"), wasOn)
	hookDaily(actions, "wheelDone", "fun", sflag("wheelRide"), wasOn)
	hookDaily(actions, "skyCapsuleDone", "fun", sflag("capsuleRide"), wasOn)
	hookDaily(actions, "amazonDone", "fun", sflag("tour"), wasOn)
	hookDaily(actions, "catchDone", "fun", sflag("catch"), wasOn)
	hookDaily(actions, "cableDone", "fun", sflag("cableRide"), wasOn)
end
