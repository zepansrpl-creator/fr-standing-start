-- Symulacja wyścigu z atrapą API CSP: sprawdza, że skrypt przechodzi przez wszystkie fazy
-- bez błędów i podejmuje właściwe decyzje. Uruchom: luajit tests/test_sim.lua

local pass, fail = 0, 0
local function check(name, cond)
  if cond then pass = pass + 1 else fail = fail + 1; print('FAIL: ' .. name) end
end

---------------------------------------------------------------- atrapy typów
local vec3mt = {}
vec3mt.__index = vec3mt
function vec3(x, y, z) return setmetatable({ x = x or 0, y = y or 0, z = z or 0 }, vec3mt) end
vec3mt.__add = function(a, b) return vec3(a.x + b.x, a.y + b.y, a.z + b.z) end
vec3mt.__sub = function(a, b) return vec3(a.x - b.x, a.y - b.y, a.z - b.z) end
vec3mt.__mul = function(a, b)
  if type(a) == 'number' then a, b = b, a end
  return vec3(a.x * b, a.y * b, a.z * b)
end
vec3mt.__unm = function(a) return vec3(-a.x, -a.y, -a.z) end
function vec3mt:clone() return vec3(self.x, self.y, self.z) end
function vec3mt:normalize()
  local l = math.sqrt(self.x ^ 2 + self.y ^ 2 + self.z ^ 2)
  if l > 0 then self.x, self.y, self.z = self.x / l, self.y / l, self.z / l end
  return self
end
local vec2mt = {}
vec2mt.__index = vec2mt
function vec2(x, y) return setmetatable({ x = x or 0, y = y or 0 }, vec2mt) end
vec2mt.__add = function(a, b) return vec2(a.x + b.x, a.y + b.y) end
vec2mt.__sub = function(a, b) return vec2(a.x - b.x, a.y - b.y) end
rgbm = setmetatable({ colors = { white = 'W', red = 'R', yellow = 'Y', green = 'G' } },
  { __call = function(_, r, g, b, m) return { r = r, g = g, b = b, mult = m } end })
bit = require('bit')

---------------------------------------------------------------- tor i auta
local TRACK = 1000
local R = TRACK / (2 * math.pi)
local function posOnTrack(s, latOff)
  local a = 2 * math.pi * s
  local p = vec3(R * math.cos(a), 0, R * math.sin(a))
  local look = vec3(-math.sin(a), 0, math.cos(a))
  local side = vec3(math.cos(a), 0, math.sin(a))
  return p + side * (latOff or 0), look, side
end

local function makeCar(index, s, lat)
  local c = { index = index, splinePosition = s, speedKmh = 0, isConnected = true, isInPitlane = false,
    racePosition = index + 1, sessionID = index + 10, lapCount = 0, aabbSize = vec3(2, 1.2, 4.6), lat = lat or 0 }
  c.position, c.look, c.side = posOnTrack(s, c.lat)
  return c
end
local function moveCar(c, s, speed)
  c.splinePosition = s % 1
  c.speedKmh = speed
  c.position, c.look, c.side = posOnTrack(c.splinePosition, c.lat)
end

---------------------------------------------------------------- środowisko CSP
local env
local STORAGE = {}
FRSS_TEST = true
local L = dofile('fr_standing_start.lua')
FRSS_TEST = nil
local function uiHas(s)
  for _, t in ipairs(env.uitext) do if t:find(s, 1, true) then return true end end
  return false
end
local function setup(serverCfg, keepStorage)
  if not keepStorage then STORAGE = {} end
  env = {
    cars = { [0] = makeCar(0, 0.980, -1.5), [1] = makeCar(1, 0.975, 1.5) },
    sim = { raceSessionType = 3, currentSessionTime = -10000, timeToSessionStart = 10000, carsCount = 2,
      trackLengthM = TRACK, currentSessionIndex = 2, gameTime = 0, time = 0, isAdmin = true, windowWidth = 1920, windowHeight = 1080 },
    penalties = {}, chats = {}, throttle = 0, brakes = 0, extras = {}, events = {}, buttons = {},
    welcome = nil,
  }
  ac = {
    -- pamięć CSP na komputerze kierowcy: przetrwa ponowne wejście na serwer (nie zeruje jej setup)
    storage = function(def, prefix)
      STORAGE[prefix] = STORAGE[prefix] or {}
      for k, v in pairs(def) do if STORAGE[prefix][k] == nil then STORAGE[prefix][k] = v end end
      return STORAGE[prefix]
    end,
    getSim = function() return env.sim end,
    getCar = function(i) return env.cars[i] end,
    getDriverName = function(i) return 'Kierowca' .. i end,
    getUI = function() return { uiScale = 1 } end,
    log = function() end,
    debug = function() end,
    sendChatMessage = function(m) env.chats[#env.chats + 1] = m; return true end,
    onOnlineWelcome = function(cb) env.welcome = cb end,
    onSessionStart = function(cb) env.sessionStart = cb end,
    onChatMessage = function(cb) env.chatCb = cb end,
    checkAdminPrivileges = function() return true end,
    setClipboardText = function(t) env.clipboard = t end,
    getTrackName = function() return 'Silverstone' end,
    SessionType = { Race = 3 },
    PenaltyType = { MandatoryPits = 1, TeleportToPits = 2 },
    SharedNamespace = { ServerScript = 'server_script' },
    StructItem = setmetatable({}, { __index = function() return function() return 0 end end }),
    OnlineEvent = function(layout, cb)
      local ev = { cb = cb }
      env.events[#env.events + 1] = ev
      return function(data)
        -- limit CSP: odrzucona wiadomość (test ustawia, które)
        if env.reject and env.reject(data) then return false end
        -- pętla zwrotna: wiadomość wraca do nadawcy (jak w CSP)
        cb(env.cars[0], data)
        return true
      end
    end,
  }
  physics = {
    setCarPenalty = function(t, p) env.penalties[#env.penalties + 1] = { t, p } end,
    forceUserThrottleFor = function() env.throttle = env.throttle + 1 end,
    forceUserBrakesFor = function() env.brakes = env.brakes + 1 end,
    raycastTrack = function() return 2.0 end,
  }
  render = setmetatable({ BlendMode = {}, DepthMode = {}, CullMode = {},
    quad = function(_, _, _, _, col)
      env.quads = (env.quads or 0) + 1
      if col then env.maxCol = math.max(env.maxCol or 0, col.r, col.g, col.b) end
    end,
    debugText = function() env.debugText = true end },
    { __index = function() return function() end end })
  ui = setmetatable({
    Icons = {}, OnlineExtraFlags = { None = 0, Admin = 1, Tool = 2 }, WindowFlags = { None = 0 },
    measureDWriteText = function(t, s) return vec2(#t * s * 0.5, s) end,
    registerOnlineExtra = function(icon, title, avail, uiCb, closeCb, flags)
      env.extras[#env.extras + 1] = { title = title, ui = uiCb, close = closeCb, flags = flags }
    end,
    button = function(label) return env.buttons[label] == true end,
    drawCircleFilled = function(_, _, col)
      env.circles = (env.circles or 0) + 1
      if col and col.r == 1 then env.red = (env.red or 0) + 1 end
    end,
    slider = function(_, v) return v end,
    mousePos = function() return vec2(0, 0) end,
    mouseDelta = function() return vec2(0, 0) end,
    mouseDown = function() return false end,
    dwriteDrawText = function(t, _, pos) env.texts[#env.texts + 1] = { t = t, x = pos.x, y = pos.y } end,
    text = function(t) env.uitext[#env.uitext + 1] = tostring(t) end,
    checkbox = function(label) return env.buttons[label] == true end,
    textWrapped = function(t) env.uitext[#env.uitext + 1] = tostring(t) end,
  }, { __index = function() return function() end end })
  script = {}
  env.texts, env.uitext = {}, {}
  dofile('fr_standing_start.lua')
  serverCfg = serverCfg or {}
  if serverCfg.HOLD_MIN_MS == nil then serverCfg.HOLD_MIN_MS = 1000; serverCfg.HOLD_MAX_MS = 1000 end
  if serverCfg.LIGHTS_LEAD_MS == nil then serverCfg.LIGHTS_LEAD_MS = 3000 end
  if serverCfg.LANGUAGE == nil then serverCfg.LANGUAGE = 'PL' end -- etykiety przycisków w testach po polsku
  do
    env.welcome('', { get = function(_, section, key, def)
      if section == 'FR_STANDING_START' and serverCfg[key] ~= nil then return serverCfg[key] end
      return def
    end })
  end
end

local function frame(dtMs)
  env.sim.currentSessionTime = env.sim.currentSessionTime + dtMs
  if env.sim.timeToSessionStart > 0 then
    env.sim.timeToSessionStart = math.max(0, env.sim.timeToSessionStart - dtMs)
  end
  env.sim.gameTime = env.sim.gameTime + dtMs / 1000
  env.sim.time = env.sim.time + dtMs
  script.update(dtMs / 1000)
  script.drawUI()
  script.draw3D()
end

local function adminPanel()
  for _, e in ipairs(env.extras) do if e.flags == 2 then return e end end
end
local function press(label)
  env.buttons = { [label] = true }
  adminPanel().ui()
  env.buttons = {}
end

-- przejazd okrążenia formującego: auto jedzie od pola dookoła i staje z przesunięciem `stopOffset` m
local function driveFormation(stopOffset, speed)
  local me = env.cars[0]
  local slotS = 0.980
  local target = slotS + 1 + stopOffset / TRACK
  local s = slotS
  local v = speed or 70
  while s < target do
    local remaining = (target - s) * TRACK
    local vv = remaining < 30 and math.max(5, remaining * 2) or v
    s = math.min(target, s + vv / 3.6 * 0.05 / TRACK)
    moveCar(me, s, vv)
    frame(50)
  end
  moveCar(me, target, 0)
  for _ = 1, 10 do frame(50) end
end

local function runLights(moveAtMsBeforeOut)
  press('Zapal światła')
  local me = env.cars[0]
  local moved = false
  for _ = 1, 400 do
    frame(50)
    if moveAtMsBeforeOut and not moved and env.t0outAt == nil then end
    -- ruch auta przed zgaszeniem (falstart)
    if moveAtMsBeforeOut and not moved then
      local remaining = (env.sim._outAt or math.huge) - env.sim.currentSessionTime
      if remaining <= moveAtMsBeforeOut then
        moved = true
        moveCar(me, me.splinePosition + 1.0 / TRACK, 8)
      end
    end
  end
end

---------------------------------------------------------------- scenariusz 1: czysty start
setup({ AUTO_LIGHTS = 0 })
for _ = 1, 20 do frame(50) end -- przed startem
check('S1: panel admina zarejestrowany', adminPanel() ~= nil)
-- start z gry
env.sim.timeToSessionStart = 0; env.sim.currentSessionTime = 0
frame(50)
-- jazda za szybko na formującym
moveCar(env.cars[0], 0.99, 120)
frame(50)
check('S1: limit prędkości na formującym', env.throttle > 0 and env.brakes > 0)
driveFormation(0.2)
-- czas zgaszenia świateł znamy dopiero po komendzie, więc tu bez falstartu
press('Zapal światła')
for _ = 1, 165 do frame(50) end
check('S1: brak kary przy czystym starcie', #env.penalties == 0)
-- reakcja: auto rusza po zgaszeniu
local me = env.cars[0]
moveCar(me, me.splinePosition + 2 / TRACK, 15)
frame(50)
local reaction = false
for _, m in ipairs(env.chats) do if m:find('reakcja') then reaction = true end end
check('S1: czas reakcji na czacie', reaction)

---------------------------------------------------------------- scenariusz 2: przestrzelone pole
setup(nil)
for _ = 1, 5 do frame(50) end
env.sim.timeToSessionStart = 0; env.sim.currentSessionTime = 0
frame(50)
driveFormation(11.0)
press('Zapal światła')
for _ = 1, 300 do frame(50) end
check('S2: kara drive-through za przestrzelenie', #env.penalties == 1 and env.penalties[1][1] == 1 and env.penalties[1][2] == 3)
local over = false
for _, m in ipairs(env.chats) do if m:find('przestrzelone') then over = true end end
check('S2: wpis na czacie o przestrzeleniu', over)

---------------------------------------------------------------- scenariusz 3: ostrzeżenie 1.5 m bez kary
setup(nil)
for _ = 1, 5 do frame(50) end
env.sim.timeToSessionStart = 0; env.sim.currentSessionTime = 0
frame(50)
driveFormation(8.0)
-- cofa na pole przed światłami
moveCar(env.cars[0], env.cars[0].splinePosition - 7.8 / TRACK, 3); frame(50)
moveCar(env.cars[0], env.cars[0].splinePosition, 0); for _ = 1, 5 do frame(50) end
press('Zapal światła')
for _ = 1, 300 do frame(50) end
check('S3: 8 m = tylko ostrzeżenie', #env.penalties == 0)

---------------------------------------------------------------- scenariusz 4: falstart
setup({ JUMP_START_PENALTY = 'TELEPORT', TELEPORT_SECONDS = 7, LANGUAGE = 'EN' })
for _ = 1, 5 do frame(50) end
env.sim.timeToSessionStart = 0; env.sim.currentSessionTime = 0
frame(50)
driveFormation(0.0)
press('Start lights')
-- po 2 s (świeci już kilka świateł) auto rusza o 1 m
for _ = 1, 100 do frame(50) end
moveCar(env.cars[0], env.cars[0].splinePosition + 1.0 / TRACK, 6)
for _ = 1, 300 do frame(50) end
check('S4: kara teleport za falstart', #env.penalties == 1 and env.penalties[1][1] == 2 and env.penalties[1][2] == 7)
local jump = false
for _, m in ipairs(env.chats) do if m:find('jump start') then jump = true end end
check('S4: wpis na czacie po angielsku', jump)

---------------------------------------------------------------- scenariusz 5: przerwany start i anulowanie kary
setup(nil)
for _ = 1, 5 do frame(50) end
env.sim.timeToSessionStart = 0; env.sim.currentSessionTime = 0
frame(50)
driveFormation(11.0)
-- admin anuluje karę (target = sessionID auta 0 = 10)
env.buttons = { ['Anuluj karę##p0'] = true }
adminPanel().ui()
env.buttons = {}
press('Zapal światła')
for _ = 1, 300 do frame(50) end
check('S5: anulowana kara nie została nałożona', #env.penalties == 0)

---------------------------------------------------------------- scenariusz 6: przerwanie startu
setup(nil)
for _ = 1, 5 do frame(50) end
env.sim.timeToSessionStart = 0; env.sim.currentSessionTime = 0
frame(50)
driveFormation(0.0)
press('Zapal światła')
for _ = 1, 40 do frame(50) end
press('Przerwij start (dodatkowe formujące)')
for _ = 1, 300 do frame(50) end
check('S6: po przerwaniu nie ma startu ani kary', #env.penalties == 0 and #env.chats == 0)
-- drugie formujące i start
driveFormation(0.1)
press('Zapal światła')
for _ = 1, 165 do frame(50) end
moveCar(env.cars[0], env.cars[0].splinePosition + 2 / TRACK, 15)
frame(50)
check('S6: start po dodatkowym okrążeniu', #env.chats >= 1 and #env.penalties == 0)

---------------------------------------------------------------- scenariusz 7: start z alei, wyjazd za wcześnie
setup(nil)
env.cars[0].isInPitlane = true
for _ = 1, 5 do frame(50) end
env.sim.timeToSessionStart = 0; env.sim.currentSessionTime = 0
frame(50)
press('Pomiń formujące (test)')
press('Zapal światła')
for _ = 1, 80 do frame(50) end
env.cars[0].isInPitlane = false
for _ = 1, 300 do frame(50) end
check('S7: wyjazd z alei przed zgaszeniem = kara', #env.penalties == 1)

---------------------------------------------------------------- scenariusz 8: automat świateł
setup({ AUTO_LIGHTS = 1, AUTO_DELAY_S = 2 })
for _ = 1, 5 do frame(50) end
env.sim.timeToSessionStart = 0; env.sim.currentSessionTime = 0
frame(50)
-- drugie auto melduje się jako stojące na polu
env.events[1].cb(env.cars[1], { state = 4, offsetCm = 0, pending = 0 })
driveFormation(0.0)
local waited, seen = 0, false
while waited < 800 do
  env.circles = 0
  frame(50); waited = waited + 1
  if env.circles > 0 then seen = true end
  if seen and env.circles == 0 then break end -- światła zgasły
end
moveCar(env.cars[0], env.cars[0].splinePosition + 2 / TRACK, 15)
frame(50)
local reacted = false
for _, m in ipairs(env.chats) do if m:find('reakcja') then reacted = true end end
check('S8: automat zapalił światła sam', reacted)

---------------------------------------------------------------- scenariusz 9: skrypt wczytany po starcie
setup(nil)
env.sim.timeToSessionStart = 0; env.sim.currentSessionTime = 0
env.sim.currentSessionTime = 60000
for _ = 1, 20 do frame(50) end
check('S9: późne wczytanie bez błędów i kar', #env.penalties == 0)

---------------------------------------------------------------- scenariusz 10: admin po /admin i komenda na czacie
setup(nil)
env.sim.isAdmin = false
for _ = 1, 5 do frame(50) end
env.sim.timeToSessionStart = 0; env.sim.currentSessionTime = 0
frame(50)
driveFormation(0.0)
local hidden = env.chatCb('!frss swiatla', 0, 10)
check('S10: komenda ukryta na czacie', hidden == true)
for _ = 1, 200 do frame(50) end
check('S10: bez admina komenda nic nie robi', #env.chats == 0)
env.chatCb('You are now Admin for this server', -1, -1)
env.chatCb('!frss swiatla', 0, 10)
for _ = 1, 165 do frame(50) end
moveCar(env.cars[0], env.cars[0].splinePosition + 2 / TRACK, 15)
frame(50)
local r10 = false
for _, m in ipairs(env.chats) do if m:find('reakcja') then r10 = true end end
check('S10: po /admin komenda !frss swiatla zapala światła', r10)

---------------------------------------------------------------- scenariusz 11: stoi obok pola → kara
setup(nil)
for _ = 1, 5 do frame(50) end
env.sim.timeToSessionStart = 0; env.sim.currentSessionTime = 0
frame(50)
env.cars[0].lat = -1.5 + 2.6 -- stanie 2.6 m obok swojego pola
env.cars[0].wheels = nil
driveFormation(0.0)
press('Zapal światła')
for _ = 1, 300 do frame(50) end
local lane = false
for _, m in ipairs(env.chats) do if m:find('nie stał na swoim polu') then lane = true end end
check('S11: kara za stanie obok pola', #env.penalties == 1 and lane)

---------------------------------------------------------------- scenariusz 12: drive-through odbyty w alei
-- (kontynuacja S11: kierowca ma DT)
env.cars[0].lat = -1.5
-- najpierw pitstop (postój w boksie) – nie zalicza kary
local nPen = #env.penalties
env.cars[0].isInPitlane = true; env.cars[0].speedKmh = 40; frame(50)
env.cars[0].isInPit = true; env.cars[0].speedKmh = 0; for _ = 1, 40 do frame(50) end
env.cars[0].isInPit = false; env.cars[0].speedKmh = 40; frame(50)
env.cars[0].isInPitlane = false; frame(50)
local invalid = false
for _, m in ipairs(env.chats) do if m:find('nie zaliczył') then invalid = true end end
check('S12: pitstop nie zalicza drive-through', invalid and #env.penalties == nPen + 1)
-- napis z karą przesunięty w ustawieniach na 20% szerokości, reszta napisów zostaje na środku
local settings12
for _, e in ipairs(env.extras) do if e.title:find('ustawienia') then settings12 = e end end
local slider0 = ui.slider
ui.slider = function(label, v) if label == '##px' then return 20 end if label == '##py' then return 70 end return v end
settings12.ui()
ui.slider = slider0
for _ = 1, 10 do frame(50) end
env.texts = {}; script.drawUI()
local dtText
for _, e in ipairs(env.texts) do if e.t:find('DRIVE%-THROUGH') then dtText = e end end
local tw = ui.measureDWriteText(dtText and dtText.t or '', 20).x
check('S12: napis z karą w swoim miejscu', dtText and math.abs(dtText.x - (0.2 * 1920 - tw / 2)) < 1
  and math.abs(dtText.y - 0.7 * 1080) < 1)
settings12.ui(); env.texts = {}; script.drawUI()
local pv, pp
for _, e in ipairs(env.texts) do
  if e.t:find('podgląd') and e.t:find('DRIVE') then pp = e elseif e.t:find('podgląd') then pv = e end
end
check('S12: dwa osobne podglądy w ustawieniach', pv and pp and math.abs(pv.x + ui.measureDWriteText(pv.t, 34).x / 2 - 960) < 1
  and pp.x < 500)
-- potem przejazd bez zatrzymania
env.cars[0].isInPitlane = true; env.cars[0].speedKmh = 60; frame(50); frame(50)
env.cars[0].isInPitlane = false; frame(50)
local served = false
for _, m in ipairs(env.chats) do if m:find('drive%-through odbyty') then served = true end end
check('S12: odbycie drive-through rozpoznane', served)

---------------------------------------------------------------- scenariusz 13: czas reakcji innych ukryty
check('S13: cudzy czas reakcji ukryty', env.chatCb('FRSS>R P2 Kierowca1: reakcja 300 ms', 1, 11) == true)
check('S13: własny czas reakcji widoczny', env.chatCb('FRSS>R P1 Kierowca0: reakcja 250 ms', 0, 10) == false)
check('S13: kary innych widoczne', env.chatCb('FRSS> P2 Kierowca1: falstart 100 ms → drive-through', 1, 11) == false)

---------------------------------------------------------------- scenariusz 14: okno ustawień i podgląd
local settings
for _, e in ipairs(env.extras) do if e.title:find('ustawienia') then settings = e end end
check('S14: okno ustawień zarejestrowane', settings ~= nil)
settings.ui()
frame(50)
check('S14: podgląd bez błędów', true)

---------------------------------------------------------------- scenariusz 15: inny zegar sesji u kierowcy nie zmienia świateł
setup(nil)
for _ = 1, 5 do frame(50) end
env.sim.timeToSessionStart = 0; env.sim.currentSessionTime = 0
frame(50)
driveFormation(0.0)
-- komenda od innego auta (admin = auto 1), a zegar sesji tego klienta „uciekł” o 5 s
env.sim.currentSessionTime = env.sim.currentSessionTime + 5000
env.cars[0].ping = 80
env.events[4].cb(env.cars[1], { cmd = 1, t0 = 0, hold = 1000, target = -1 })
env.red = 0; frame(50)
check('S15: zaraz po komendzie żadne światło nie świeci', env.red == 0)
local litAt
for k = 1, 200 do
  env.red = 0; frame(50)
  if not litAt and env.red > 0 then litAt = k end
end
-- pierwsze światło po LIGHTS_LEAD_MS (3000 ms) minus pół pingu ≈ 59–60 klatek po 50 ms
check('S15: pierwsze światło po ok. 3 s', litAt and litAt >= 57 and litAt <= 61)

---------------------------------------------------------------- scenariusz 16: strzałka w lewo/prawo
local function wheelsFor(c)
  -- koło 0 = przednie lewe, koło 1 = przednie prawe; „prawo” = -side w tej atrapie
  local p, look, side = c.position, c.look, c.side
  c.wheels = { [0] = { position = p + side * 0.8 + look * 1.3 }, [1] = { position = p - side * 0.8 + look * 1.3 } }
end
local dirs = {}
for _, offset in ipairs({ 1.0, -1.0 }) do
  setup(nil)
  for _ = 1, 5 do frame(50) end
  env.sim.timeToSessionStart = 0; env.sim.currentSessionTime = 0
  frame(50)
  env.cars[0].lat = -1.5 + offset
  driveFormation(0.0)
  wheelsFor(env.cars[0])
  local texts = {}
  ui.dwriteDrawText = function(t) texts[#texts + 1] = t end
  frame(50)
  local d = '?'
  for _, t in ipairs(texts) do
    if t:find('W LEWO') then d = 'L' elseif t:find('W PRAWO') then d = 'R' end
  end
  dirs[#dirs + 1] = d
end
-- auto przesunięte w stronę +side (w lewo) → ma jechać w prawo, i odwrotnie
check('S16: strzałki w przeciwne strony', dirs[1] == 'R' and dirs[2] == 'L')

---------------------------------------------------------------- scenariusz 17: lista czasów reakcji dla admina
setup(nil)
for _ = 1, 5 do frame(50) end
env.sim.timeToSessionStart = 0; env.sim.currentSessionTime = 0
frame(50)
driveFormation(0.0)
press('Zapal światła')
for _ = 1, 165 do frame(50) end
moveCar(env.cars[0], env.cars[0].splinePosition + 0.1 / TRACK, 3)
frame(50)
-- czas reakcji drugiego kierowcy i falstart trzeciego przychodzą zdarzeniem
env.events[2].cb(env.cars[1], { ms = 180, slot = 2, flags = 0 })
env.cars[2] = makeCar(2, 0.97, -1.5); env.sim.carsCount = 3
env.events[2].cb(env.cars[2], { ms = 120, slot = 3, flags = 1 })
env.chatCb('!frss reakcje', 0, 10)
local clip = env.clipboard or ''
check('S17: lista skopiowana', clip:find('Czasy reakcji') ~= nil)
check('S17: posortowane od najszybszego', clip:find('1%. Kierowca0 %(P1%) – 0%.0') ~= nil
  and clip:find('2%. Kierowca1 %(P2%) – 0%.180 s') ~= nil)
check('S17: falstart na końcu', clip:find('Kierowca2 %(P3%) – FALSTART') ~= nil)
adminPanel().ui()
check('S17: panel z listą bez błędów', true)

-- S41: start zapisany na komputerze kierowcy; po ponownym wejściu na serwer da się go skopiować
local saved41 = L.histDecode(STORAGE.frss_hist_ and STORAGE.frss_hist_.h)
check('S41: start zapisany (3 kierowców)', #saved41 == 1 and #saved41[1].list == 3)
setup(nil, true)
env.clipboard = nil
local settings41
for _, e in ipairs(env.extras) do if e.title:find('ustawienia') then settings41 = e end end
settings41.ui()
check('S41: lista startów w ustawieniach', uiHas('Czasy reakcji – ostatnie starty') and uiHas('kierowców: 3'))
env.buttons = { ['Kopiuj##h1'] = true }; settings41.ui(); env.buttons = {}
check('S41: kopiowanie zapisanego startu', (env.clipboard or ''):find('2%. Kierowca1 %(P2%) – 0%.180 s') ~= nil
  and (env.clipboard or ''):find(os.date('%d.%m.%Y', saved41[1].t), 1, true) ~= nil)

---------------------------------------------------------------- scenariusz 18: przerwanie startu nie zostawia starych statusów w automacie
setup({ AUTO_LIGHTS = 1, AUTO_DELAY_S = 2, AUTO_TIMEOUT_S = 30 })
for _ = 1, 5 do frame(50) end
env.sim.timeToSessionStart = 0; env.sim.currentSessionTime = 0
frame(50)
-- drugie auto (lider) melduje się na polu, ja jeszcze jadę
env.events[1].cb(env.cars[1], { state = 4, offsetCm = 0, pending = 0 })
moveCar(env.cars[0], 0.3, 60); frame(50)
press('Przerwij start (dodatkowe formujące)')
env.red = 0
-- przez 40 s po przerwaniu lider nie przysłał nowego statusu (stary „na polu” nie może uruchomić świateł)
for _ = 1, 800 do frame(50) end
check('S18: brak świateł od starego statusu po przerwaniu', (env.red or 0) == 0)

---------------------------------------------------------------- scenariusz 19: auto przeniesione do boksu i auto, które nie ruszyło, nie blokują świateł
setup({ AUTO_LIGHTS = 1, AUTO_DELAY_S = 2, AUTO_TIMEOUT_S = 600 })
env.cars[2] = makeCar(2, 0.97, -1.5); env.sim.carsCount = 3
for _ = 1, 5 do frame(50) end
env.sim.timeToSessionStart = 0; env.sim.currentSessionTime = 0
frame(50)
-- auto 1: przeniesione do boksu → melduje start z alei; auto 2: nie ruszyło → melduje „nie ruszył”
env.cars[1].isInPitlane = true
env.events[1].cb(env.cars[1], { state = 8, offsetCm = 0, pending = 0 })
env.events[1].cb(env.cars[2], { state = 13, offsetCm = 0, pending = 0 })
driveFormation(0.0)
local seen19 = false
for _ = 1, 200 do env.red = 0; frame(50); if env.red > 0 then seen19 = true end end
check('S19: światła ruszyły bez czekania na limit czasu', seen19)

---------------------------------------------------------------- scenariusz 20: własne auto w boksie podczas formującego = start z alei; nie ruszyło = gotowy
setup(nil)
for _ = 1, 5 do frame(50) end
env.sim.timeToSessionStart = 0; env.sim.currentSessionTime = 0
frame(50)
env.events[1].cb(env.cars[1], { state = 4, offsetCm = 0, pending = 0 }) -- inne auto już stoi na polu po formującym
for _ = 1, 500 do frame(50) end -- stoi na polu 25 s
local texts = {}
local old = ui.dwriteDrawText
ui.dwriteDrawText = function(t) texts[#texts + 1] = t end
frame(50)
local dns = false
for _, t in ipairs(texts) do if t:find('Nie ruszyłeś') then dns = true end end
check('S20: auto, które nie ruszyło, ma stan „nie ruszył”', dns)
env.cars[0].isInPit = true; frame(50)
texts = {}; frame(50)
local pit = false
for _, t in ipairs(texts) do if t:find('z pitlane') or t:find('START Z BOKSU') then pit = true end end
check('S20: auto w boksie = start z alei', pit)
ui.dwriteDrawText = old

---------------------------------------------------------------- scenariusz 22: jedzie w trakcie świateł (nie zdążył na pole) = DT
setup(nil)
for _ = 1, 5 do frame(50) end
env.sim.timeToSessionStart = 0; env.sim.currentSessionTime = 0
frame(50)
moveCar(env.cars[0], 0.5, 70); frame(50)
press('Zapal światła')
for _ = 1, 300 do moveCar(env.cars[0], env.cars[0].splinePosition + 0.0005, 70); frame(50) end
local late = false
for _, m in ipairs(env.chats) do if m:find('nie stał na swoim polu') and m:find('stop & go') then late = true end end
check('S22: spóźniony daleko od pola dostaje stop & go', late and #env.penalties == 1 and env.penalties[1][1] == 1)
-- odbycie: postój w boksie 10 s
env.cars[0].isInPitlane = true; env.cars[0].isInPit = true; env.cars[0].speedKmh = 0
for _ = 1, 210 do frame(50) end
env.cars[0].isInPit = false; env.cars[0].speedKmh = 40; frame(50)
env.cars[0].isInPitlane = false; frame(50)
local sgOk = false
for _, m in ipairs(env.chats) do if m:find('stop & go odbyty') then sgOk = true end end
check('S22: stop & go odbyty po 10 s w boksie', sgOk)

---------------------------------------------------------------- scenariusz 23: spóźniony blisko pola = DT
setup(nil)
for _ = 1, 5 do frame(50) end
env.sim.timeToSessionStart = 0; env.sim.currentSessionTime = 0
frame(50)
press('Pomiń formujące (test)')
-- 10 m przed polem, jeszcze jedzie
moveCar(env.cars[0], 0.980 - 10 / TRACK, 20); frame(50)
press('Zapal światła')
for _ = 1, 300 do frame(50) end
local dt23 = false
for _, m in ipairs(env.chats) do if m:find('nie stał na swoim polu') and m:find('drive%-through') then dt23 = true end end
check('S23: spóźniony blisko pola dostaje DT', dt23)

---------------------------------------------------------------- scenariusz 24: start z boksu – formujące, powrót do alei, zielone po T1
setup(nil)
env.cars[0].isInPitlane = true; env.cars[0].isInPit = true
moveCar(env.cars[0], 0.05, 0)
for _ = 1, 5 do frame(50) end
env.sim.timeToSessionStart = 0; env.sim.currentSessionTime = 0
frame(50)
local tx = {}
local old24 = ui.dwriteDrawText
ui.dwriteDrawText = function(t) tx[#tx + 1] = t end
env.cars[0].isInPitlane = false; env.cars[0].isInPit = false
moveCar(env.cars[0], 0.2, 60); frame(50)
local pitOut = false
for _, t in ipairs(tx) do if t:find('po okrążeniu formującym zjedź') then pitOut = true end end
check('S24: komunikat o powrocie do alei po formującym', pitOut)
-- wraca do alei przed światłami
env.cars[0].isInPitlane = true; env.cars[0].speedKmh = 0; frame(50)
press('Zapal światła')
for _ = 1, 170 do frame(50) end
tx = {}; frame(50)
local wait = false
for _, t in ipairs(tx) do if t:find('WYJAZD Z ALEI: CZEKAJ') then wait = true end end
check('S24: po starcie czerwone światło wyjazdu', wait and #env.penalties == 0)
-- auto 1 (P2) mija punkt 500 m za polem P1
-- jedzie 510 m w krokach (odległość liczona z przejechanej drogi)
for k = 1, 51 do moveCar(env.cars[1], (0.975 + k * 0.01) % 1, 150); frame(50) end
tx = {}; frame(50); frame(50)
local go = false
for _, t in ipairs(tx) do if t:find('WYJAZD Z ALEI: JEDŹ') then go = true end end
check('S24: zielone po minięciu T1 przez stawkę', go)
env.cars[0].isInPitlane = false; frame(50)
check('S24: wyjazd na zielonym bez kary', #env.penalties == 0)
ui.dwriteDrawText = old24

---------------------------------------------------------------- scenariusz 25: wyjazd z boksu przed zielonym = kara
setup(nil)
env.cars[0].isInPitlane = true; env.cars[0].isInPit = true
for _ = 1, 5 do frame(50) end
env.sim.timeToSessionStart = 0; env.sim.currentSessionTime = 0
frame(50)
press('Zapal światła')
for _ = 1, 170 do frame(50) end
env.cars[0].isInPit = false; env.cars[0].isInPitlane = false; frame(50)
local early = false
for _, m in ipairs(env.chats) do if m:find('przed zielonym') then early = true end end
check('S25: wyjazd przed zielonym = kara', early and #env.penalties == 1)

---------------------------------------------------------------- scenariusz 26: numer pola z położenia, nie z wyników
setup(nil)
env.cars[0].racePosition = 2; env.cars[1].racePosition = 3
env.cars[2] = makeCar(2, 0.30, 0); env.cars[2].isInPitlane = true; env.cars[2].racePosition = 1; env.sim.carsCount = 3
for _ = 1, 5 do frame(50) end
env.sim.timeToSessionStart = 0; env.sim.currentSessionTime = 0
frame(50)
local tx26 = {}
local old26 = ui.dwriteDrawText
ui.dwriteDrawText = function(t) tx26[#tx26 + 1] = t end
moveCar(env.cars[0], 0.1, 60); frame(50)
local p1 = false
for _, t in ipairs(tx26) do if t:find('Twoje pole: P1') then p1 = true end end
check('S26: lider ma P1 mimo auta w boksie z P1 w wynikach', p1)
ui.dwriteDrawText = old26

---------------------------------------------------------------- scenariusz 27: dołączenie w trakcie formującego
setup(nil)
env.sim.timeToSessionStart = 0; env.sim.currentSessionTime = 30000
env.cars[0].isInPitlane = true; env.cars[0].isInPit = true
for _ = 1, 5 do frame(50) end
-- admin (auto 1) ogłasza fazę: formujące
env.events[3].cb(env.cars[1], { phase = 2, released = 0 })
local tx27 = {}
local old27 = ui.dwriteDrawText
ui.dwriteDrawText = function(t) tx27[#tx27 + 1] = t end
frame(50)
local info = false
for _, t in ipairs(tx27) do if t:find('z pitlane') or t:find('BOKSU') then info = true end end
check('S27: dołączający w trakcie formującego widzi start z boksu', info)
ui.dwriteDrawText = old27

---------------------------------------------------------------- scenariusz 28: dołączenie w trakcie formującego bez admina (z meldunków innych aut)
setup(nil)
env.sim.isAdmin = false
env.sim.timeToSessionStart = 0; env.sim.currentSessionTime = 30000
for _ = 1, 3 do frame(50) end
env.events[1].cb(env.cars[1], { state = 3, offsetCm = 0, pending = 0 }) -- inne auto dojeżdża do pola
local tx28 = {}
local old28 = ui.dwriteDrawText
ui.dwriteDrawText = function(t) tx28[#tx28 + 1] = t end
frame(50); frame(50)
local info28 = false
for _, t in ipairs(tx28) do if t:find('BOKSU') then info28 = true end end
check('S28: dołączający widzi start z boksu bez admina', info28)
ui.dwriteDrawText = old28

---------------------------------------------------------------- scenariusz 29: automat nie zapala świateł, gdy ktoś jedzie po torze
setup({ AUTO_LIGHTS = 1, AUTO_DELAY_S = 2, AUTO_TIMEOUT_S = 600 })
env.cars[2] = makeCar(2, 0.5, 0); env.sim.carsCount = 3
for _ = 1, 5 do frame(50) end
env.sim.timeToSessionStart = 0; env.sim.currentSessionTime = 0
frame(50)
env.events[1].cb(env.cars[1], { state = 4, offsetCm = 0, pending = 0 })
-- auto 2 dołączyło w trakcie i melduje „brak pola”, ale jedzie po torze
env.cars[2].speedKmh = 150
env.events[1].cb(env.cars[2], { state = 9, offsetCm = 0, pending = 0 })
driveFormation(0.0)
env.red = 0
for _ = 1, 400 do frame(50) end -- 20 s
check('S29: brak świateł, gdy auto bez pola jedzie po torze', (env.red or 0) == 0)
-- auto z meldunkiem „na polu”, które jednak jedzie
env.cars[2].speedKmh = 0; env.cars[2].isInPitlane = true
env.cars[1].speedKmh = 60
env.red = 0
for _ = 1, 200 do frame(50) end
check('S29: brak świateł, gdy auto z meldunkiem „na polu” jedzie', (env.red or 0) == 0)
env.cars[1].speedKmh = 0
local seen29 = false
for _ = 1, 300 do env.red = 0; frame(50); if env.red > 0 then seen29 = true end end
check('S29: światła, gdy wszyscy naprawdę stoją', seen29)

---------------------------------------------------------------- scenariusz 30: startujący z boksu nie widzi świateł startowych, tylko swoje
setup(nil)
env.cars[0].isInPitlane = true; env.cars[0].isInPit = true
for _ = 1, 5 do frame(50) end
env.sim.timeToSessionStart = 0; env.sim.currentSessionTime = 0
frame(50)
press('Zapal światła')
local maxCircles = 0
for _ = 1, 120 do env.circles = 0; frame(50); maxCircles = math.max(maxCircles, env.circles) end
check('S30: w trakcie świateł widać tylko 1 światło (wyjazd z alei)', maxCircles == 1)
-- wyjazd z alei przy zapalonych światłach startowych = DT
env.cars[0].isInPit = false; env.cars[0].isInPitlane = false; frame(50)
for _ = 1, 100 do frame(50) end
check('S30: wyjazd za wcześnie = drive-through', #env.penalties == 1 and env.penalties[1][1] == 1 and env.penalties[1][2] == 3)

---------------------------------------------------------------- scenariusz 31: odliczanie „5 s do świateł” i komunikat dla startujących z boksu
setup({ LIGHTS_LEAD_MS = 5000 })
env.cars[0].isInPitlane = true; env.cars[0].isInPit = true
for _ = 1, 5 do frame(50) end
env.sim.timeToSessionStart = 0; env.sim.currentSessionTime = 0
local tx31 = {}
local old31 = ui.dwriteDrawText
ui.dwriteDrawText = function(t) tx31[#tx31 + 1] = t end
frame(50)
local pitMsg = false
for _, t in ipairs(tx31) do if t:find('Możesz ruszyć do okrążenia formującego, ale startujesz do wyścigu z pitlane') then pitMsg = true end end
check('S31: komunikat dla startującego z boksu przed ruszeniem', pitMsg)
press('Zapal światła')
tx31 = {}; frame(50)
local five = false
for _, t in ipairs(tx31) do if t:find('5s do świateł') then five = true end end
check('S31: komunikat „5s do świateł”', five)
ui.dwriteDrawText = old31

---------------------------------------------------------------- scenariusz 32: dołączający po zgaszeniu świateł dostaje zielone razem ze stawką
setup(nil)
env.sim.timeToSessionStart = 0; env.sim.currentSessionTime = 30000
env.cars[0].isInPitlane = true; env.cars[0].isInPit = true
for _ = 1, 3 do frame(50) end
env.events[3].cb(env.cars[1], { phase = 4, released = 0 })
frame(50)
-- auto 1 przejeżdża 510 m
for k = 1, 51 do moveCar(env.cars[1], (0.975 + k * 0.01) % 1, 150); frame(50) end
local tx32 = {}
local old32 = ui.dwriteDrawText
ui.dwriteDrawText = function(t) tx32[#tx32 + 1] = t end
frame(50)
local go32 = false
for _, t in ipairs(tx32) do if t:find('JEDŹ') then go32 = true end end
check('S32: dołączający dostaje zielone po przejechaniu stawki 500 m (przed limitem 30 s)', go32)
ui.dwriteDrawText = old32

---------------------------------------------------------------- scenariusz 33: limit czasu automatu działa, gdy ktoś jeździ z boksu
setup({ AUTO_LIGHTS = 1, AUTO_DELAY_S = 5, AUTO_TIMEOUT_S = 20 })
env.cars[2] = makeCar(2, 0.6, 0); env.sim.carsCount = 3
for _ = 1, 5 do frame(50) end
env.sim.timeToSessionStart = 0; env.sim.currentSessionTime = 0
frame(50)
press('Pomiń formujące (test)')
frame(50)
env.events[1].cb(env.cars[1], { state = 4, offsetCm = 0, pending = 0 })
env.cars[2].speedKmh = 120
env.events[1].cb(env.cars[2], { state = 14, offsetCm = 0, pending = 0 })
local litAt33
for k = 1, 600 do env.red = 0; frame(50); if not litAt33 and env.red > 0 then litAt33 = k end end
check('S33: światła dokładnie po limicie czasu (20 s), mimo auta z boksu na torze', litAt33 and litAt33 >= 380 and litAt33 <= 420)

---------------------------------------------------------------- scenariusz 34: wszyscy stoją na starcie formującego – automat nie zapala świateł
setup({ AUTO_LIGHTS = 1, AUTO_DELAY_S = 2, AUTO_TIMEOUT_S = 30 })
for _ = 1, 5 do frame(50) end
env.sim.timeToSessionStart = 0; env.sim.currentSessionTime = 0
frame(50)
env.events[1].cb(env.cars[1], { state = 2, offsetCm = 0, pending = 0 })
env.red = 0
for _ = 1, 1400 do frame(50) end -- 70 s stania na polach
check('S34: brak świateł, gdy nikt nie przejechał formującego', (env.red or 0) == 0)

---------------------------------------------------------------- scenariusz 35: auto stoi źle (obok pola) – automat czeka limit czasu, nie 5 s
setup({ AUTO_LIGHTS = 1, AUTO_DELAY_S = 5, AUTO_TIMEOUT_S = 30 })
for _ = 1, 5 do frame(50) end
env.sim.timeToSessionStart = 0; env.sim.currentSessionTime = 0
frame(50)
env.events[1].cb(env.cars[1], { state = 12, offsetCm = 0, pending = 0 }) -- auto 1 stoi obok pola
driveFormation(0.0)
local litAt35
for k = 1, 800 do env.red = 0; frame(50); if not litAt35 and env.red > 0 then litAt35 = k end end
check('S35: brak świateł po 5 s, gdy ktoś stoi źle', not litAt35 or litAt35 > 200)
check('S35: światła po limicie czasu', litAt35 ~= nil)

---------------------------------------------------------------- scenariusz 36: stoi przed polem przy zapaleniu świateł = DT
setup(nil)
for _ = 1, 5 do frame(50) end
env.sim.timeToSessionStart = 0; env.sim.currentSessionTime = 0
frame(50)
driveFormation(-4.6)
press('Zapal światła')
for _ = 1, 300 do frame(50) end
local short36 = false
for _, m in ipairs(env.chats) do if m:find('nie stał na swoim polu', 1, true) and m:find('(4.6 m)', 1, true) and m:find('drive%-through') then short36 = true end end
check('S36: 4.6 m przed polem przy światłach = drive-through', short36 and #env.penalties == 1)

---------------------------------------------------------------- scenariusz 37: brak „Czekaj na światła”, „5s do świateł” przed światłami
setup(nil)
for _ = 1, 5 do frame(50) end
env.sim.timeToSessionStart = 0; env.sim.currentSessionTime = 0
frame(50)
driveFormation(0.0)
press('Zapal światła')
local tx37, seen5, seenWait = {}, false, false
local old37 = ui.dwriteDrawText
ui.dwriteDrawText = function(t) tx37[#tx37 + 1] = t end
for _ = 1, 120 do frame(50) end
for _, t in ipairs(tx37) do
  if t:find('5s do świateł') or t:find('3s do świateł') then seen5 = true end
  if t:find('Czekaj na światła') then seenWait = true end
end
check('S37: komunikat przed światłami', seen5)
check('S37: brak napisu „Czekaj na światła”', not seenWait)
ui.dwriteDrawText = old37

---------------------------------------------------------------- scenariusz 38: numer pola rysowany w świecie gry; zwykłe kolory na potrójnych ekranach
setup(nil)
for _ = 1, 5 do frame(50) end
env.sim.timeToSessionStart = 0; env.sim.currentSessionTime = 0
frame(50)
driveFormation(0.0)
env.quads, env.maxCol, env.debugText = 0, 0, false
frame(50)
check('S38: numer pola bez nakładanego tekstu', not env.debugText)
check('S38: pole, brama i numer narysowane', env.quads >= 19)
check('S38: świecące kolory na zwykłym ekranie', env.maxCol > 1)
setup(nil)
env.sim.isTripleMode = true
STORAGE = {} -- pierwsze uruchomienie na tym komputerze
dofile('fr_standing_start.lua') -- ponowne wczytanie z wykrytymi potrójnymi ekranami
for _ = 1, 5 do frame(50) end
env.sim.timeToSessionStart = 0; env.sim.currentSessionTime = 0
frame(50)
driveFormation(0.0)
env.quads, env.maxCol = 0, 0
frame(50)
check('S38: na potrójnych ekranach zwykłe kolory (bez świecenia)', env.quads > 0 and env.maxCol <= 1)

---------------------------------------------------------------- S39: „pomiń formujące” w trakcie odliczania gry
setup({ AUTO_LIGHTS = 0 })
for _ = 1, 10 do frame(50) end -- odliczanie gry, faza GRID
press('Pomiń formujące (test)')
for _ = 1, 10 do frame(50) end
env.sim.timeToSessionStart = 0; env.sim.currentSessionTime = 0
for _ = 1, 20 do frame(50) end -- auto stoi na swoim polu
runLights()
check('S39: pominięte przed startem – brak kary dla stojącego na polu', #env.penalties == 0)

---------------------------------------------------------------- S40: światła bez formującego, auto stoi na polu
setup({ AUTO_LIGHTS = 0 })
for _ = 1, 10 do frame(50) end
env.sim.timeToSessionStart = 0; env.sim.currentSessionTime = 0
for _ = 1, 20 do frame(50) end
runLights()
check('S40: stoi dokładnie na polu przy świetle – brak kary', #env.penalties == 0)

---------------------------------------------------------------- S41: pominięte, ale auto 15 m przed polem
setup({ AUTO_LIGHTS = 0 })
for _ = 1, 10 do frame(50) end
press('Pomiń formujące (test)')
env.sim.timeToSessionStart = 0; env.sim.currentSessionTime = 0
for _ = 1, 5 do frame(50) end
moveCar(env.cars[0], 0.980 - 15 / TRACK, 0)
for _ = 1, 20 do frame(50) end
runLights()
check('S41: pominięte, ale nie na polu – kara DT', #env.penalties == 1 and env.penalties[1][1] == 1)

---------------------------------------------------------------- scenariusz 40: automat świateł bez admina
local function lightsLit()
  for _ = 1, 800 do
    env.circles = 0
    frame(50)
    if env.circles > 0 then return true end
  end
  return false
end
-- a) nikt nie jest adminem, ja mam najniższy numer sesji – zapalam sam
setup({ AUTO_LIGHTS = 1, AUTO_DELAY_S = 2 })
env.sim.isAdmin = false
for _ = 1, 5 do frame(50) end
env.sim.timeToSessionStart = 0; env.sim.currentSessionTime = 0
frame(50)
env.events[1].cb(env.cars[1], { state = 4, offsetCm = 0, pending = 0, admin = 0 })
driveFormation(0.0)
check('S40: bez admina światła zapalają się same', lightsLit())
-- pomocnik: inny kierowca melduje się co 0,2 s; zwraca, po ilu sekundach zapaliły się światła (nil = wcale)
local function litWithPeer(seconds, st)
  for k = 1, seconds * 5 do
    env.events[1].cb(env.cars[1], st)
    env.circles = 0
    for _ = 1, 4 do frame(50) end
    if env.circles > 0 then return k / 5 end
  end
  return nil
end
local function formationNoAdmin(peerId)
  setup({ AUTO_LIGHTS = 1, AUTO_DELAY_S = 2 })
  env.sim.isAdmin = false
  env.cars[1].sessionID = peerId
  for _ = 1, 5 do frame(50) end
  env.sim.timeToSessionStart = 0; env.sim.currentSessionTime = 0
  frame(50)
  driveFormation(0.0)
end
-- b) inny kierowca w procedurze ma niższy numer – on zapala; ja czekam, a gdy nie zapali, zapalam z zapasu
formationNoAdmin(5)
local t40b = litWithPeer(60, { state = 4, offsetCm = 0, pending = 0, admin = 0, proc = 1 })
check('S40: starterem jest kierowca z niższym numerem (ja nie od razu)', t40b and t40b > 15)
check('S40: gdy starter nie zapali – zapas po ok. 25 s', t40b and t40b < 35)
-- c) kierowca z niższym numerem dołączył po starcie (nie bierze udziału) – zapalam od razu
formationNoAdmin(5)
local t40c = litWithPeer(20, { state = 9, offsetCm = 0, pending = 0, admin = 0, proc = 0 })
check('S40: dołączający po starcie nie blokuje świateł', t40c and t40c < 10)
-- d) inny kierowca jest adminem – zapala admin, nie ja (mimo niższego numeru)
formationNoAdmin(20)
local t40d = litWithPeer(60, { state = 4, offsetCm = 0, pending = 0, admin = 1, proc = 1 })
check('S40: gdy jest admin, zapala admin (ja dopiero z zapasu)', t40d and t40d > 15)

-- e) kierowca startujący z alei wyjechał na formujące i nie wrócił do alei (jeździ po torze) – światła i tak po ok. 60 s
formationNoAdmin(20)
env.cars[1].speedKmh = 80
env.cars[1].isInPitlane, env.cars[1].isInPit = false, false
local t40e = litWithPeer(90, { state = 14, offsetCm = 0, pending = 0, admin = 0, proc = 1 })
check('S40: jeżdżący po torze z alei nie blokuje świateł na stałe', t40e and t40e < 70)
env.cars[1].speedKmh = 0
---------------------------------------------------------------- S42: tryb komentatora – w boksie światła startowe
local function maxCirclesDuringLights(commentator)
  setup(nil)
  env.cars[0].isInPitlane, env.cars[0].isInPit = true, true
  if commentator then
    for _, e in ipairs(env.extras) do
      if e.title:find('ustawienia') then
        env.buttons = { ['Tryb komentatora: w boksie światła startowe zamiast świateł wyjazdu z alei'] = true }
        e.ui()
        env.buttons = {}
      end
    end
  end
  for _ = 1, 5 do frame(50) end
  env.sim.timeToSessionStart = 0; env.sim.currentSessionTime = 0
  frame(50)
  press('Pomiń formujące (test)')
  press('Zapal światła')
  local most = 0
  for _ = 1, 120 do
    env.circles = 0
    frame(50)
    most = math.max(most, env.circles or 0)
  end
  return most
end
check('S42: zwykły start z boksu – tylko światło wyjazdu', maxCirclesDuringLights(false) == 1)
check('S42: komentator w boksie widzi 5 świateł startowych', maxCirclesDuringLights(true) == 5)
check('S42: komentator bez kary', #env.penalties == 0)

---------------------------------------------------------------- S43: przestrzelone pole, potem zjazd do alei = start z alei bez kary
local function overshootThen(pit)
  setup(nil)
  for _ = 1, 5 do frame(50) end
  env.sim.timeToSessionStart = 0; env.sim.currentSessionTime = 0
  frame(50)
  driveFormation(15)
  if pit then
    env.cars[0].isInPitlane = true
    for _ = 1, 5 do frame(50) end
  end
  press('Zapal światła')
  for _ = 1, 300 do frame(50) end
  return #env.penalties
end
check('S43: przestrzelone pole bez zjazdu = kara', overshootThen(false) == 1)
check('S43: przestrzelone pole i zjazd do alei = bez kary', overshootThen(true) == 0)
-- wyjazd z alei przed zielonym nadal karany
setup(nil)
for _ = 1, 5 do frame(50) end
env.sim.timeToSessionStart = 0; env.sim.currentSessionTime = 0
frame(50)
driveFormation(15)
env.cars[0].isInPitlane = true
for _ = 1, 5 do frame(50) end
press('Zapal światła')
for _ = 1, 80 do frame(50) end
env.cars[0].isInPitlane = false
for _ = 1, 300 do frame(50) end
check('S43: za wczesny wyjazd z alei nadal = kara', #env.penalties == 1)

---------------------------------------------------------------- S44: nikt nie znika z listy czasów reakcji
local function startWithReject(moves, rejectN)
  setup(nil)
  for _ = 1, 5 do frame(50) end
  env.sim.timeToSessionStart = 0; env.sim.currentSessionTime = 0
  frame(50)
  driveFormation(0.0)
  press('Zapal światła')
  local n = 0
  env.reject = function(d)
    if d.flags == nil then return false end
    n = n + 1
    return n <= rejectN
  end
  for _ = 1, 165 do frame(50) end
  if moves then moveCar(env.cars[0], env.cars[0].splinePosition + 0.1 / TRACK, 3) end
  for _ = 1, 300 do frame(50) end
  env.chatCb('!frss reakcje', 0, 10)
  return env.clipboard or '', n
end
local c44, n44 = startWithReject(true, 3)
check('S44: odrzucony wynik wysłany ponownie', c44:find('1%. Kierowca0 %(P1%) – %d') ~= nil)
check('S44: potem jeszcze dwa powtórzenia i koniec', n44 == 6)
check('S44: kierowca bez danych jest na liście', c44:find('– Kierowca1.- – brak danych') ~= nil)
local saved44 = L.histDecode(STORAGE.frss_hist_.h)
check('S44: brak danych także w zapisanym starcie', #saved44[#saved44].list == 2)
c44 = startWithReject(false, 0)
check('S44: kto nie ruszył, jest na liście', c44:find('– Kierowca0 %(P1%) – nie ruszył w ciągu 5 s') ~= nil)

print(string.format('symulacja: pass=%d fail=%d', pass, fail))
os.exit(fail == 0 and 0 or 1)
