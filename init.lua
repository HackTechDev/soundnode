-- soundnode/init.lua
-- Un node qui joue un son .ogg avec des commandes
-- Testé avec Luanti/Minetest 5.13+

local MODNAME = minetest.get_current_modname()

-- === Etat interne ===
local handles_by_pos = {}          -- [pos_string] = sound_handle
local last_node_pos_by_player = {} -- [playername] = pos

-- --- Atténuation dynamique ---
local UPDATE_INTERVAL = 0.2      -- secondes entre 2 mises à jour
local PROX_RADIUS     = 48       -- rayon utile (nodes) pour l'atténuation
local CURVE_POWER     = 1.6      -- >1 = pente plus marquée près du node
local MIN_GAIN        = 0.02     -- ne pas atteindre 0 (sinon le handle est détruit)

local function key_to_pos(key) return minetest.string_to_pos(key) end

local function pos_to_key(pos) return minetest.pos_to_string(pos) end

-- Normalise un nom de son :
-- - si l'utilisateur passe "bell" -> "soundnode_bell"
-- - s'il passe "default_chest_open" ou "mymod_truc" -> inchangé
local function normalize_soundname(raw)
    raw = (raw or ""):gsub("^%s*(.-)%s*$", "%1")
    if raw == "" then return MODNAME .. "_demo" end
    if raw:find("_") then return raw end
    return MODNAME .. "_" .. raw
end

-- Raycast pratique : retourne le premier pointed node jusqu'à "range" mètres
local function get_pointed_nodes(player, range)
    range = range or 10
    local ppos = player:get_pos()
    local eye = {x = ppos.x, y = ppos.y + 1.5, z = ppos.z}
    local dir = player:get_look_dir()
    local to  = vector.add(eye, vector.multiply(dir, range))
    local ray = minetest.raycast(eye, to, true, false)
    for pointed in ray do
        if pointed and pointed.type == "node" then
            return pointed.under, pointed.above
        end
    end
    return nil, nil
end

-- Trouve un soundnode ciblé : priorité au node pointé, sinon le dernier placé par le joueur,
-- sinon cherche à proximité (rayon 4).
local function find_target_soundnode(player)
    local pname = player:get_player_name()
    local under = get_pointed_nodes(player, 10)
    if under then
        local n = minetest.get_node(under)
        if n and n.name == MODNAME .. ":speaker" then
            return under
        end
    end

    local last = last_node_pos_by_player[pname]
    if last then
        local n = minetest.get_node(last)
        if n and n.name == MODNAME .. ":speaker" then
            return last
        end
    end

    local ppos = vector.round(player:get_pos())
    for dx = -4, 4 do
        for dy = -2, 2 do
            for dz = -4, 4 do
                local pos = {x = ppos.x + dx, y = ppos.y + dy, z = ppos.z + dz}
                local n = minetest.get_node(pos)
                if n and n.name == MODNAME .. ":speaker" then
                    return pos
                end
            end
        end
    end
    return nil
end

local function play_at(pos, soundname, gain, loop)
    local key = pos_to_key(pos)
    if handles_by_pos[key] then
        minetest.sound_stop(handles_by_pos[key])
        handles_by_pos[key] = nil
    end

    local spec = { name = soundname, gain = gain or 1.0, fade = 1.0 } -- petit fade-in
    local params = {
        pos = pos,
        max_hear_distance = math.max(PROX_RADIUS * 2, 64),
        loop = (loop ~= false)
    }

    local handle = minetest.sound_play(spec, params)
    
    if not handle then
        minetest.log("warning", "[soundnode] Echec lecture du son '"..tostring(soundname)..
            "'. Vérifie le fichier .ogg (Vorbis) et son nom (ex: soundnode_bell.ogg).")
        return false
    end
    handles_by_pos[key] = handle
    return true
end

local function stop_at(pos)
    local key = pos_to_key(pos)
    if handles_by_pos[key] then
        minetest.sound_stop(handles_by_pos[key])
        handles_by_pos[key] = nil
        return true
    end
    return false
end

-- === Privilège dédié (facultatif) ===
minetest.register_privilege("soundnode", {
    description = "Placer et contrôler des soundnodes",
    give_to_singleplayer = true
})

-- === Node : le haut-parleur ===
minetest.register_node(MODNAME .. ":speaker", {
    description = "Haut-parleur (soundnode)",
    tiles = {
        "soundnode_top.png",     -- top
        "soundnode_top.png",     -- bottom
        "soundnode_side.png",    -- sides
        "soundnode_side.png",
        "soundnode_side.png",
        "soundnode_side.png",
    },
    paramtype2 = "facedir",
    groups = {cracky = 3, oddly_breakable_by_hand = 3},

    on_rightclick = function(pos, node, clicker, itemstack, pointed_thing)
        local meta = minetest.get_meta(pos)
        local snd = meta:get_string("soundname")
        if snd == "" then snd = MODNAME .. "_demo" end
        local key = pos_to_key(pos)
        if handles_by_pos[key] then
            stop_at(pos)
            minetest.chat_send_player(clicker:get_player_name(), "▶️ Stop.")
        else
            local ok = play_at(pos, snd, meta:get_float("gain") ~= 0 and meta:get_float("gain") or 1.0, true)
            minetest.chat_send_player(clicker:get_player_name(), ok and ("🎵 Play: " .. snd) or "⚠️ Impossible de jouer le son.")
        end
    end,

    on_construct = function(pos)
    local meta = minetest.get_meta(pos)
    meta:set_string("soundname", MODNAME .. "_demo")
    meta:set_float("gain", 1.0)
    meta:set_int("radius", PROX_RADIUS) -- <--- nouveau
    meta:set_string("infotext", "SoundNode (clic droit: Play/Stop)")
    end,

    on_destruct = function(pos)
        stop_at(pos)
    end,
})

-- === Commandes ===

-- /soundnode_add <nom_son>      -> place un node là où vous visez (ou juste devant vous)
minetest.register_chatcommand("soundnode_add", {
    params = "<nom_son (sans .ogg)>",
    description = "Ajouter un haut-parleur avec le son indiqué",
    privs = {soundnode = true},
    func = function(name, param)
        local player = minetest.get_player_by_name(name)
        if not player then return false, "Joueur introuvable." end
        local snd = normalize_soundname(param)
        local under, above = get_pointed_nodes(player, 10)
        local pos
        if above and minetest.get_node(above).name == "air" then
            pos = above
        else
            -- fallback : une case devant le joueur
            local front = vector.add(vector.round(player:get_pos()),
                                     vector.round(vector.multiply(player:get_look_dir(), 1)))
            front.y = math.floor(front.y + 0.5)
            if minetest.get_node(front).name ~= "air" then
                front.y = front.y + 1
            end
            pos = front
        end

        if not pos then
            return false, "Position invalide."
        end

        -- Place le node
        minetest.set_node(pos, {name = MODNAME .. ":speaker"})
        local meta = minetest.get_meta(pos)
        meta:set_string("soundname", snd)
        meta:set_string("infotext", "SoundNode: " .. snd)
        last_node_pos_by_player[name] = pos

        return true, ("✅ Haut-parleur placé en %s\nSon: %s\nAstuce: Place ton .ogg dans 'soundnode/sounds/' et passe le nom sans extension (ex: bell -> soundnode_bell.ogg).")
            :format(minetest.pos_to_string(pos), snd)
    end
})

-- /soundnode_play [gain]
minetest.register_chatcommand("soundnode_play", {
    params = "[gain (0.0 - 3.0)]",
    description = "Jouer (en boucle) le son du haut-parleur ciblé",
    privs = {soundnode = true},
    func = function(name, param)
        local player = minetest.get_player_by_name(name)
        if not player then return false, "Joueur introuvable." end
        local pos = find_target_soundnode(player)
        if not pos then return false, "Aucun soundnode trouvé (visez-le ou placez-en un)." end

        local meta = minetest.get_meta(pos)
        local snd  = meta:get_string("soundname")
        local g = tonumber(param)
        if g then
            g = math.max(0.0, math.min(3.0, g))
            meta:set_float("gain", g)
        else
            g = meta:get_float("gain")
            if g == 0 then g = 1.0 end
        end

        local ok = play_at(pos, snd, g, true)
        return ok, ("🎵 Play '%s' (gain=%.2f)"):format(snd, g)
    end
})

-- /soundnode_stop
minetest.register_chatcommand("soundnode_stop", {
    description = "Arrêter le son du haut-parleur ciblé",
    privs = {soundnode = true},
    func = function(name, param)
        local player = minetest.get_player_by_name(name)
        if not player then return false, "Joueur introuvable." end
        local pos = find_target_soundnode(player)
        if not pos then return false, "Aucun soundnode trouvé (visez-le ou placez-en un)." end
        local stopped = stop_at(pos)
        return stopped, stopped and "⏹️ Stop." or "Rien n'était en train de jouer."
    end
})

do
    local t = 0
    minetest.register_globalstep(function(dt)
        t = t + dt
        if t < UPDATE_INTERVAL then return end
        t = 0

        for key, handle in pairs(handles_by_pos) do
            local pos = key_to_pos(key)
            if pos and handle then
                -- Cherche le joueur le plus proche
                local nearest = 1e9
                for _, player in ipairs(minetest.get_connected_players()) do
                    local d = vector.distance(pos, player:get_pos())
                    if d < nearest then nearest = d end
                end

                -- Paramètres stockés sur le node
                local meta = minetest.get_meta(pos)
                local base_gain = meta:get_float("gain")
                if base_gain == 0 then base_gain = 1.0 end
                local R = meta:get_int("radius")
                if R <= 0 then R = PROX_RADIUS end

                -- Courbe proximité -> gain
                local factor
                if nearest == 1e9 then
                    factor = MIN_GAIN
                else
                    local tnorm = math.min(nearest / R, 1.0)   -- 0 près, 1 à R ou plus
                    factor = (1.0 - tnorm) ^ CURVE_POWER
                    if factor < MIN_GAIN then factor = MIN_GAIN end
                end

                -- Fondu en douceur vers le gain cible
                minetest.sound_fade(handle, 2.5, base_gain * factor)
            end
        end
    end)
end

