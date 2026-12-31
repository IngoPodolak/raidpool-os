-- Bedienung des RAIDPool-Players: schwebende Leiste in der Optik der Startseite. Darunter arbeitet mpv.
local mp = require "mp"
local assdraw = require "mp.assdraw"
local dir = mp.get_script_directory()
local ICON = dofile(dir .. "/icons.lua")

local osd = mp.create_osd_overlay("ass-events")
local W, H, S = 1280, 720, 1          -- Fläche in Punkten und Maßstab
local mouse = {x = -1, y = -1}
local shown, last, held, note = true, mp.get_time(), nil, nil
local zones = {}
local st = {pos = 0, dur = 0, pause = false, vol = 100, mute = false, full = false, title = "", wait = false, a = 0, s = 0, cache = 0}

local function clock(t)
    t = math.max(0, math.floor(t or 0))
    local h, m, s = math.floor(t / 3600), math.floor(t / 60) % 60, t % 60
    return h > 0 and string.format("%d:%02d:%02d", h, m, s) or string.format("%d:%02d", m, s)
end

local function esc(t) return (t:gsub("\\", "\\\239\187\191"):gsub("{", "\\{"):gsub("\n", " ")) end

local out
local function put(x, y, tags, body) out[#out + 1] = string.format("{\\an7\\pos(%.1f,%.1f)\\bord0\\shad0%s}%s", x, y, tags, body) end
-- Farbe wie im Web (rrggbb), Deckkraft 0 bis 1
local function col(c, a) return string.format("\\1c&H%s%s%s&\\1a&H%02X&", c:sub(5, 6), c:sub(3, 4), c:sub(1, 2), math.floor(255 - a * 255 + .5)) end
local function box(x, y, w, h, r, c, a, blur)
    if w <= 0 then return end
    local d = assdraw.ass_new()
    d:round_rect_cw(0, 0, w, h, math.min(r, w / 2, h / 2))
    put(x, y, col(c, a) .. (blur and "\\blur" .. blur or "") .. "\\p4", d.text)   -- assdraw zeichnet achtfach vergrößert
end
local function icon(n, cx, cy, size, c, a)
    local k = size / 24 * 10
    put(cx - size / 2, cy - size / 2, string.format("%s\\fscx%.2f\\fscy%.2f\\p1", col(c, a or 1), k, k), ICON[n])
end
local function text(x, y, t, size, c, a, an, bold)
    out[#out + 1] = string.format("{\\an%d\\pos(%.1f,%.1f)\\bord0\\shad0\\fnRoboto\\fs%.1f\\b%d\\q2%s}%s", an, x, y, size, bold and 1 or 0, col(c, a), esc(t))
end
local function over(z) return z and mouse.x >= z[1] and mouse.x <= z[3] and mouse.y >= z[2] and mouse.y <= z[4] end
local function button(id, n, cx, cy, size, big)
    local r = big and 30 * S or 21 * S
    zones[id] = {cx - r, cy - r, cx + r, cy + r}
    local hot = over(zones[id])
    if big then box(cx - r, cy - r, r * 2, r * 2, r, "ffffff", hot and 1 or .94) elseif hot then box(cx - r, cy - r, r * 2, r * 2, r, "ffffff", .16) end
    icon(n, cx, cy, size * S, big and "10131a" or "ffffff", 1)
end

local function draw()
    out, zones = {}, {}
    if shown then
        local m, w = 24 * S, math.min(W - 48 * S, 980 * S)
        local h = 104 * S
        local x, y = (W - w) / 2, H - h - m
        -- Titel und Fensterknöpfe
        local tw = math.min(w * .7, W - 300 * S)
        box(m, m, math.min(tw, (#st.title * 8.6 + 40) * S), 42 * S, 21 * S, "12151c", .72)
        out[#out + 1] = string.format("{\\an4\\pos(%.1f,%.1f)\\clip(0,0,%.1f,%.1f)\\bord0\\shad0\\fnRoboto\\fs%.1f\\b1\\q2%s}%s", m + 20 * S, m + 21 * S, m + tw - 16 * S, H, 16 * S, col("ffffff", 1), esc(st.title))
        box(W - m - 142 * S, m, 142 * S, 42 * S, 21 * S, "12151c", .72)
        button("min", "min", W - m - 118 * S, m + 21 * S, 20)
        button("full2", st.full and "small" or "full", W - m - 71 * S, m + 21 * S, 22)
        button("close", "close", W - m - 24 * S, m + 21 * S, 20)
        -- Leiste
        box(x, y + 6 * S, w, h, 34 * S, "000000", .35, 12 * S)
        box(x, y, w, h, 34 * S, "161a23", .86)
        box(x, y, w, 1.5 * S, 1, "ffffff", .05)
        -- Zeitleiste
        local bx, bw, by = x + 86 * S, w - 172 * S, y + 28 * S
        local p = st.dur > 0 and math.min(1, st.pos / st.dur) or 0
        zones.seek = {bx - 8 * S, by - 13 * S, bx + bw + 8 * S, by + 13 * S}
        local hot = over(zones.seek) or held == "seek"
        local t = (hot and 8 or 5) * S
        if held == "seek" then p = math.max(0, math.min(1, (mouse.x - bx) / bw)) end
        box(bx, by - t / 2, bw, t, t / 2, "ffffff", .2)
        if st.dur > 0 then box(bx, by - t / 2, bw * math.min(1, st.cache / st.dur), t, t / 2, "ffffff", .22) end
        box(bx, by - t / 2, math.max(t, bw * p), t, t / 2, "5aa2ff", 1)
        local k = (hot and 9 or 6) * S
        box(bx + bw * p - k, by - k, k * 2, k * 2, k, "ffffff", 1)
        text(x + 24 * S, by, clock(p * st.dur), 14 * S, "ffffff", 1, 4, true)
        text(x + w - 24 * S, by, clock(st.dur), 14 * S, "ffffff", .7, 6, true)
        if hot and st.dur > 0 then
            local q = math.max(0, math.min(1, (mouse.x - bx) / bw))
            box(bx + bw * q - 36 * S, by - 50 * S, 72 * S, 30 * S, 15 * S, "12151c", .95)
            text(bx + bw * q, by - 35 * S, clock(q * st.dur), 14 * S, "ffffff", 1, 5, true)
        end
        -- Knöpfe
        local cy = y + 70 * S
        button("back", "back", W / 2 - 64 * S, cy, 26)
        button("play", st.pause and "play" or "pause", W / 2, cy - 2 * S, 32, true)
        button("fwd", "fwd", W / 2 + 64 * S, cy, 26)
        button("mute", (st.mute or st.vol == 0) and "mute" or "vol", x + 38 * S, cy, 24)
        local vx, vw = x + 68 * S, 96 * S
        zones.vol = {vx - 6 * S, cy - 14 * S, vx + vw + 6 * S, cy + 14 * S}
        local v = st.mute and 0 or math.min(1, st.vol / 100)
        box(vx, cy - 2.5 * S, vw, 5 * S, 2.5 * S, "ffffff", .2)
        box(vx, cy - 2.5 * S, vw * v, 5 * S, 2.5 * S, "ffffff", .95)
        box(vx + vw * v - 6 * S, cy - 6 * S, 12 * S, 12 * S, 6 * S, "ffffff", 1)
        local r = x + w - 38 * S
        button("full", st.full and "small" or "full", r, cy, 26); r = r - 46 * S
        if st.s > 0 then button("sub", "sub", r, cy, 24); r = r - 46 * S end
        if st.a > 1 then button("audio", "audio", r, cy, 24) end
    end
    if st.wait then
        for i = -1, 1 do
            local a = .35 + .65 * math.max(0, math.sin(mp.get_time() * 5 - i))
            box(W / 2 + i * 26 * S - 7 * S, H / 2 - 7 * S, 14 * S, 14 * S, 7 * S, "ffffff", a)
        end
    end
    if note then
        local nw = (utf8 and utf8.len(note) or #note) * 8.6 * S + 44 * S
        box((W - nw) / 2, H * .16, nw, 40 * S, 20 * S, "12151c", .9)
        text(W / 2, H * .16 + 20 * S, note, 16 * S, "ffffff", 1, 5, true)
    end
    osd.res_x, osd.res_y, osd.data = W, H, table.concat(out, "\n")
    osd:update()
end

local tell_timer
local function tell(t)
    note = t
    if tell_timer then tell_timer:kill() end
    tell_timer = mp.add_timeout(1.6, function() note = nil; draw() end)
    draw()
end
local function wake()
    last = mp.get_time()
    if not shown then shown = true; mp.set_property("cursor-autohide", "no") end
    draw()
end
local function size()
    W, H = mp.get_osd_size()
    if not W or W < 10 then W, H = 1280, 720 end
    local scale = mp.get_property_number("display-hidpi-scale", 1) or 1
    S = math.max(.7, math.min(scale, W / 760))
    draw()
end

local function langs(kind)
    local n = 0
    for _, t in ipairs(mp.get_property_native("track-list") or {}) do if t.type == kind and not t.albumart then n = n + 1 end end
    return n
end
local LANG = {de = "Deutsch", ger = "Deutsch", deu = "Deutsch", en = "Englisch", eng = "Englisch", fr = "Französisch", fre = "Französisch", fra = "Französisch", es = "Spanisch", spa = "Spanisch", it = "Italienisch", ita = "Italienisch", ja = "Japanisch", jpn = "Japanisch", pl = "Polnisch", pol = "Polnisch", nl = "Niederländisch", dut = "Niederländisch", tr = "Türkisch", tur = "Türkisch", ru = "Russisch", rus = "Russisch"}
local function cycle(prop, kind, name)
    mp.command("no-osd cycle " .. prop)
    mp.add_timeout(.05, function()
        for _, t in ipairs(mp.get_property_native("track-list") or {}) do
            if t.type == kind and t.selected then return tell(name .. ": " .. (LANG[t.lang or ""] or t.title or t.lang or ("Spur " .. t.id))) end
        end
        tell(name .. " aus")
    end)
end
local function quit() mp.command("quit") end
local act = {
    play = function() mp.command("no-osd cycle pause") end, back = function() mp.command("no-osd seek -10") end, fwd = function() mp.command("no-osd seek 10") end,
    mute = function() mp.command("no-osd cycle mute") end, full = function() mp.command("cycle fullscreen") end, full2 = function() mp.command("cycle fullscreen") end,
    sub = function() cycle("sub", "sub", "Untertitel") end, audio = function() cycle("audio", "audio", "Ton") end, close = quit, min = function() mp.set_property_bool("window-minimized", true) end}
local function volume(x)
    local z = zones.vol
    if z then mp.set_property_bool("mute", false); mp.set_property_number("volume", math.max(0, math.min(100, math.floor((x - z[1] - 6 * S) / (z[3] - z[1] - 12 * S) * 100 + .5)))) end
end
local function press(e)
    if e.event == "down" or e.event == "press" then
        wake()
        if over(zones.seek) then held = "seek" elseif over(zones.vol) then held = "vol"; volume(mouse.x)
        else
            for id, f in pairs(act) do if over(zones[id]) then held = "x"; f(); return draw() end end
            held = "bild"
        end
    end
    if e.event == "up" or e.event == "press" then
        if held == "seek" and zones.seek then
            local z = zones.seek
            mp.commandv("seek", math.max(0, math.min(1, (mouse.x - z[1] - 8 * S) / (z[3] - z[1] - 16 * S))) * 100, "absolute-percent+exact")
        elseif held == "bild" then act.play() end
        held = nil
    end
    draw()
end
mp.observe_property("mouse-pos", "native", function(_, p)
    if not p then return end
    local moved = math.abs(p.x - mouse.x) + math.abs(p.y - mouse.y) > 1
    mouse.x, mouse.y = p.x, p.y
    if held == "vol" then volume(p.x) end
    if moved then wake() end
end)
mp.add_forced_key_binding("MBTN_LEFT", "klick", press, {complex = true})
mp.add_forced_key_binding("MBTN_LEFT_DBL", "doppelt", function() if not over(zones.seek) then act.full() end end)
local function key(k, n, f, rep) mp.add_forced_key_binding(k, n, function() f(); wake() end, {repeatable = rep}) end
key("SPACE", "leer", act.play); key("k", "k", act.play); key("LEFT", "links", act.back, true); key("RIGHT", "rechts", act.fwd, true)
local function louder(d) return function() mp.command("no-osd add volume " .. d); mp.add_timeout(.02, function() tell("Lautstärke " .. math.floor(mp.get_property_number("volume", 0)) .. " %") end) end end
key("UP", "hoch", louder(5), true); key("DOWN", "runter", louder(-5), true); key("WHEEL_UP", "radhoch", louder(3), true); key("WHEEL_DOWN", "radrunter", louder(-3), true)
key("f", "voll", act.full); key("m", "stumm", act.mute); key("a", "ton", act.audio); key("s", "unter", act.sub)
key("ESC", "esc", function() if st.full then act.full() else quit() end end); key("q", "ende", quit)

local function watch(p, kind, f) mp.observe_property(p, kind, function(_, v) f(v); if shown or st.wait then draw() end end) end
watch("time-pos", "number", function(v) st.pos = v or 0 end)
watch("duration", "number", function(v) st.dur = v or 0 end)
watch("demuxer-cache-time", "number", function(v) st.cache = v or 0 end)
watch("pause", "bool", function(v) st.pause = v end)
watch("volume", "number", function(v) st.vol = v or 0 end)
watch("mute", "bool", function(v) st.mute = v end)
watch("fullscreen", "bool", function(v) st.full = v end)
watch("media-title", "string", function(v) st.title = (v or ""):gsub("%.%w%w%w?%w?$", "") end)
watch("track-list", "native", function() st.a, st.s = langs("audio"), langs("sub") end)
watch("paused-for-cache", "bool", function(v) st.wait = v end)
mp.observe_property("osd-dimensions", "native", size)
mp.register_event("start-file", function() st.wait = true; draw() end)
mp.register_event("playback-restart", function() st.wait = false; draw() end)
mp.register_event("end-file", function(e)
    if e.reason == "error" then
        st.wait, shown = false, true
        tell("Diese Datei lässt sich nicht abspielen")
        mp.add_timeout(3, quit)
    elseif e.reason == "eof" then quit() end
end)
mp.add_periodic_timer(.1, function()
    if st.wait then draw() end
    if shown and not held and not st.pause and mp.get_time() - last > 2.6 and not over(zones.seek) then
        shown = false; mp.set_property("cursor-autohide", "always"); draw()
    end
end)
size()
