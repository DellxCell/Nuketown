-- Nuketown uses the matching Nuked record in Survival and Cursed Survival.
-- Kronos selects Mr. Peeks Mayhem from Cursed Survival's relic menu.
-- Lines go to poi_reg.log as "lua: nuketown: ...".
do
local G=_G
local old=rawget(G,"NUKED_DROPS_NUKETOWN")
if type(old)=="table" and type(old.install_save_hooks)=="function" then
    -- The save hooks can be installed before the playlist catalogue is ready.
    for _,name in ipairs({"install_display_names","hook_map_names","watch_game","hook_loadout_toggles","install_save_hooks","try_install"}) do
        if type(old[name])=="function" then pcall(old[name]) end
    end
    return
end
local C=rawget(G,"CLUA")
local hash=type(C)=="table" and C.PushXHash or rawget(G,"xhash")
if type(hash)~="function" then return end

local A={installed=false,logged={},publishing=false,card_sources={},card_titles={}}
rawset(G,"NUKED_DROPS_NUKETOWN",A)

local function log(message)
    local K=rawget(G,"KRONOS")
    if type(K)=="table" and type(K.log)=="function" and pcall(K.log,"nuketown: "..message) then return end
    local debug_print=rawget(G,"DebugPrint")
    if type(debug_print)=="function" then pcall(debug_print,"k1 nuketown: "..message) end
end
local function once(key,message)
    if A.logged[key]~=message then A.logged[key]=message;log(message) end
end
A.log=log

-- Solo and squad rows for both Survival lists. The native Cursed Survival
-- record also carries the map, POI and party identity for the Mayhem handoff.
local ROWS={
    {id=1000000390,menu=1000000012,source=1000000012},
    {id=1000000391,menu=1000000013,source=1000000013,squad=true},
    {id=1000000392,menu=1000000072,source=1000000072},
    {id=1000000393,menu=1000000073,source=1000000073,squad=true},
}
local ROW_BY_ID={}
for _,spec in ipairs(ROWS) do ROW_BY_ID[spec.id]=spec end
A.rows=ROWS
local OWNER="nuked_drops_nuketown"
local TITLE="Nuketown"
local DESC="Nuked, the Black Ops 2 way: perks, the Arsenal and Pack-a-Punch drop from the sky."
local CARD_PREFIX="nuked_drops_card_"
local MAP="zm_sat_mantis"
local BASE="frontEnd.playlists.category"
-- The launcher's playlist row fields (its data.fields).
local FIELDS={"name","desc","mapName","subCategoryName","image","index","minPlayerSize","maxPlayerSize",
    "minPartySize","maxPartySize","timeLimit","scoreLimit","numRounds","isNew","isFeatured","gamemodekey",
    "xpScale","weaponXpScale","battlePassXpScale","isLimitedTime","ID","playMenuRef","tags","missionName",
    "startTime","endTime","isTimerHidden","isOneParty","isRestrictF2P","isCasualQuickplay",
    "isZMSurvivalPlaylist","ZMCursedTierMin","ZMCursedTierMax","isOpen","isPersistentLobby","isExternal",
    "attestationPolicy"}

local unpack=rawget(G,"unpack") or table.unpack
local function slot(t,s)
    if type(t)~="table" then return end
    local v=rawget(t,s);if v~=nil then return v,s end
    local k=hash(s);v=rawget(t,k);if v~=nil then return v,k end
end
local function member(t,s)
    local v=slot(t,s);if v~=nil then return v end
    if type(t)~="table" and type(t)~="userdata" then return end
    local ok;ok,v=pcall(function() return t[s] end)
    if ok and v~=nil then return v end
    ok,v=pcall(function() return t[hash(s)] end);if ok then return v end
end
local function path(t,...)
    for i=1,select("#",...) do t=member(t,select(i,...));if t==nil then return end end
    return t
end
local function pack(...) return {n=select("#",...),...} end
local function copy(t)
    local out={};for k,v in pairs(t) do out[k]=v end;return out
end
local function put(t,name,value)
    local _,key=slot(t,name)
    rawset(t,key or hash(name),value)
end
local function pair(c,p) return tostring(c)..":"..tostring(p) end
local function hook(owner,name,make)
    local original,key=slot(owner,name)
    if type(original)~="function" then error("missing original hook: "..name) end
    local replacement=make(original)
    rawset(owner,key,replacement)
    if rawget(owner,key)~=replacement then error("original table rejected hook: "..name) end
end
local function mine(entry) return type(entry)=="table" and entry.category_ref==OWNER end

-- The launcher writes settings with console "set <console_key>". Script
-- dvars must be named by their hash ("#x3" plus the dvar hash, as for its
-- own external settings); a plain name never reaches the script.
local function hashed_entry(name,value,default)
    local push=type(C)=="table" and C.PushXHashDvar
    if type(push)~="function" then return nil end
    local ok,h=pcall(push,name)
    if not ok or h==nil then return nil end
    local text=tostring(h)
    local hex=text:match("#x%d(%x+)") or text:match("0x(%x+)")
    if not hex then return nil end
    hex=hex:lower()
    if #hex>16 then hex=hex:sub(-16) end
    hex=string.rep("0",16-#hex)..hex
    return {key="0x"..hex,console_key="#x3"..hex,kind="string",value=value,
        consumer_default=default,required=false,script_name=name}
end
A.hashed_entry=hashed_entry

-- Copy the launcher record for a Nuketown start: add nd_nuketown=1 and give
-- the Drop HUD switch its hashed console name.
local function nuketown_record(record)
    if type(record)~="table" or record.map~=MAP or type(record.configuration)~="table" then
        error("unexpected Nuked record")
    end
    local flag=hashed_entry("nd_nuketown","1","0")
    if not flag then error("nd_nuketown hash unavailable") end
    local result=copy(record);local configuration={}
    local popup
    for _,entry in ipairs(record.configuration) do
        if type(entry)=="table" and (entry.key=="nd_nuketown" or entry.key==flag.key) then
            -- replaced below
        elseif type(entry)=="table" and entry.key=="nd_drop_popup" then
            popup=hashed_entry("nd_drop_popup",entry.value,entry.consumer_default or "1") or entry
        else
            configuration[#configuration+1]=entry
        end
    end
    configuration[#configuration+1]=flag
    if popup then configuration[#configuration+1]=popup end
    result.configuration=configuration
    return result
end
A.nuketown_record=nuketown_record

-- The launcher's console "set" does not reach these script dvars; the
-- game's own setter does (the same one the HUD script uses).
local dvar_text
local function set_dvar(name,value)
    local dvars=rawget(G,"Dvar")
    -- Kronos writes dvars through this hashed setter; try it first.
    local push=type(C)=="table" and C.PushXHashDvar
    if type(push)~="function" then return false end
    local tried,written=false,false
    for _,key in ipairs({"0x1e3cb005036e0c0f","SetDvarString"}) do
        local set=slot(dvars,key)
        if type(set)=="function" and set~=tried then
            tried=set
            if pcall(function() set(push(name),value) end) then
                written=true
                if dvar_text(name)==value then return true end
            end
        end
    end
    return written
end
A.set_dvar=set_dvar
-- Nuketown on or off for the next match, with its Drop HUD switch.
local function mark(request)
    local nuketown=type(request)=="table" and request.nuketown==true
    local popup="1"
    local configuration=nuketown and type(request.record)=="table" and request.record.configuration
    if type(configuration)=="table" then
        for _,entry in ipairs(configuration) do
            if type(entry)=="table" and (entry.key=="nd_drop_popup" or entry.script_name=="nd_drop_popup")
                and entry.value=="0" then popup="0" end
        end
    end
    local ok=set_dvar("nd_nuketown",nuketown and "1" or "0")
    if nuketown then ok=set_dvar("nd_drop_popup",popup) and ok end
    return ok
end
A.mark=mark

local function in_frontend()
    local engine=rawget(G,"Engine")
    local f=slot(engine,"InFrontend") or slot(engine,"0x112586a3f4fb490e")
    if type(f)~="function" then return nil end
    local ok,value=pcall(f)
    if ok and type(value)=="boolean" then return value end
end
function dvar_text(name)
    local dvars=rawget(G,"Dvar")
    local get=slot(dvars,"0x254084d7ca2317bb") or slot(dvars,"GetDvarString")
    local push=type(C)=="table" and C.PushXHashDvar
    if type(get)~="function" or type(push)~="function" then return nil end
    local ok,value=pcall(function() return get(push(name)) end)
    if ok and type(value)=="string" then return value end
    return nil
end

local function add_squad_test_bots(request)
    local row=type(request)=="table" and ROW_BY_ID[request.nuketown_row]
    if not row or not row.squad or request.nuketown~=true or request.resume or request.test_bots_attempted then return end
    local bots=tonumber(dvar_text("0x09b8247922d2800f")) or 0
    local members=request.rs2_expected_members or tonumber(dvar_text("0x5012c838382353c1")) or 1
    bots=math.min(math.floor(bots),4-math.max(1,members))
    if bots<=0 then return end

    -- This is the same native lobby call the older Kronos launcher used.
    -- The current playlist route reaches prepareSaveContext instead.
    local add=slot(rawget(G,"Lobby"),"0xf45add213e99c39e")
    if type(add)~="function" then
        log("Squad test bots unavailable in this lobby")
        return
    end
    request.test_bots_attempted=true
    local ok,result=pcall(add,request.controller or 0,bots,1)
    if not ok or result==false then
        log("Squad test bots rejected: "..tostring(result))
    else
        log("requested "..bots.." Squad test bots")
    end
end

-- The Lua state can be rebuilt during loading. The process dvar survives
-- that transition, even when the new launcher has no request yet.
local function nuketown_active()
    local launcher=rawget(G,"LUMEN_ZM_LOCAL_START")
    local request=type(launcher)=="table" and rawget(launcher,"request")
    if type(request)=="table" then return request.nuketown==true end
    local compatibility=rawget(G,"KRONOS_RETAIL_K1")
    local resume=type(compatibility)=="table" and compatibility.nativeResume
    if type(resume)=="table" and resume.nuketown then return true end
    if dvar_text("nd_nuketown")~="1" then return false end
    if in_frontend()==false then return true end
    local instance=path(rawget(G,"LUI"),"LoadingScreenManager","0x862bc1029dcfe464")
    if type(instance)~="function" then return false end
    local ok,manager=pcall(instance)
    return ok and member(manager,"_loadingScreen")~=nil
end
A.active=nuketown_active

-- "NUKED" -> "NUKETOWN", keeping the case style; other words untouched.
local function rename(text)
    if type(text)~="string" or not text:find("[Nn][Uu][Kk][Ee][Dd]") then return text end
    local out=text:gsub("%f[%a]([Nn][Uu][Kk][Ee][Dd])%f[%A]",function(word)
        if word=="NUKED" then return "NUKETOWN" end
        if word=="nuked" then return "nuketown" end
        return "Nuketown"
    end)
    return out
end
A.rename=rename

-- The lobby countdown card ("ROUND BASED | NUKED", "NUKED SURVIVAL") and
-- the loading screen show the localized Nuked mode name.
local function install_display_names()
    local engine=rawget(G,"Engine")
    local localize,key=slot(engine,"Localize")
    if type(localize)~="function" or localize==A.display_localize then return end
    local function localized(...)
        local text=localize(...)
        if type(text)~="string" or not text:find("[Nn][Uu][Kk][Ee][Dd]") or not nuketown_active() then return text end
        local renamed=rename(text)
        if renamed~=text then once("localized","localized "..text.." as "..renamed) end
        return renamed
    end
    A.display_localize=localized
    rawset(engine,key,localized)
end
A.install_display_names=install_display_names
pcall(install_display_names)

-- Text from a name lookup, renamed; localized references are read first.
local function renamed_value(value)
    if value==nil then return value end
    local text=value
    local localize=slot(rawget(G,"Engine"),"Localize")
    if type(localize)=="function" then
        local ok,result=pcall(localize,value)
        if ok and type(result)=="string" and result~="" then text=result end
    end
    if type(text)~="string" then return value end
    local renamed=rename(text)
    if renamed~=text then return renamed end
    return value
end

-- In game the pause and scoreboard header ("NUKED | SURVIVAL | ROUND 1")
-- shows the map name the game reads from MapInfo into its HUD model.
A.map_hooks=A.map_hooks or {}
local function hook_map_names()
    local mapinfo=rawget(G,"MapInfo")
    for _,name in ipairs({"0x615ea1db2da9249a","0x5c034961620dbc3c"}) do
        local original,key=slot(mapinfo,name)
        if type(original)=="function" and not A.map_hooks[original] then
            local replacement=function(...)
                local result=pack(original(...))
                if result.n>0 and nuketown_active() then
                    local value=renamed_value(result[1])
                    if value~=result[1] then
                        once("map_"..name,"map name "..tostring(value).." from "..name)
                        result[1]=value
                    end
                end
                return unpack(result,1,result.n)
            end
            rawset(mapinfo,key,replacement)
            if rawget(mapinfo,key)==replacement then A.map_hooks[replacement]=true end
        end
    end
end
A.hook_map_names=hook_map_names
pcall(hook_map_names)

-- The HUD model may already hold the stock name when this file loads.
local MAP_NAME_MODEL={"0x95ee2f82995715a1","0x248ed9756a4bce17","0xb219b52e7aac6991"}
local function fix_map_model()
    local model=path(rawget(G,"_DataSources"),unpack(MAP_NAME_MODEL))
    local get,set=member(model,"GetValue"),member(model,"SetValue")
    if type(get)~="function" or type(set)~="function" then return false end
    local ok,value=pcall(get,model,0)
    if not ok then return false end
    local renamed=nuketown_active() and renamed_value(value) or value
    if renamed~=value then
        set(model,0,renamed)
        once("map_model","HUD map name set to "..tostring(renamed))
    end
    return true
end
A.fix_map_model=fix_map_model

-- In game: check the model twice a second for the first minute.
-- Loading screen objective cards: the three stock cards (art, title and
-- text) become Nuketown's while a Nuketown match loads. Applied from the
-- in-game watcher rather than a GetHintGridData hook, which Pre-Nuked also
-- wraps.
local OBJECTIVES={
    {asset="nt_objective_left",header="WATCH THE JUNK",
        desc="The piles around the neighborhood are landing spots. Follow the fire trail to the right one."},
    {asset="nt_objective_middle",header="PARTS INCLUDED",
        desc="Bring the Blundergat. The bench comes with three souls. Your Sundergat leaves with them."},
    {asset="nt_objective_right",header="FALLOUT",
        desc="The blast didn't destroy everything. Perks, the Arsenal and Pack-a-Punch rain down from the mushroom cloud."},
}
A.objectives=OBJECTIVES
-- Stock titles (and ours) in left-to-right order, when the widget shows them.
local OBJECTIVE_POSITIONS={["KILL ZOMBIES"]=1,UPGRADE=2,EXFIL=3}
for index,objective in ipairs(OBJECTIVES) do OBJECTIVE_POSITIONS[objective.header]=index end
A.objective_materials=A.objective_materials or {}
local function objective_material(name)
    if A.objective_materials[name]~=nil then return A.objective_materials[name] end
    local asset=type(C)=="table" and C.PushXHashAsset
    local register=rawget(G,"RegisterMaterial")
    if type(asset)~="function" or type(register)~="function" then return nil end
    local ok,material=pcall(function()
        local value=asset(name)
        if value~=nil then return register(value) end
    end)
    if ok and material~=nil then A.objective_materials[name]=material;return material end
end
local function objective_card(element)
    local title=member(element,"0x3a506cb501761960")
    local description=member(element,"0x0cc44970c8397929")
    local image=member(element,"0x2ab612888528489a")
    local set_title=member(title,"setText")
    local set_description=member(description,"setText")
    local set_image=member(image,"setImage")
    if type(set_title)~="function" or type(set_description)~="function" or type(set_image)~="function" then return nil end
    local get_title=member(title,"getText")
    local ok,text=false,nil
    if type(get_title)=="function" then ok,text=pcall(get_title,title) end
    return {title=title,description=description,image=image,text=ok and text or nil,
        set_title=set_title,set_description=set_description,set_image=set_image}
end
local function find_objective_cards(root)
    local cards,queue,visited={},{root},{}
    local first=1
    while first<=#queue and first<=2048 do
        local element=queue[first]
        first=first+1
        if element~=nil and not visited[element] then
            visited[element]=true
            local card=objective_card(element)
            if card then cards[#cards+1]=card end
            local first_child=member(element,"getFirstChild")
            local ok,child=false,nil
            if type(first_child)=="function" then ok,child=pcall(first_child,element) end
            while ok and child and #queue<2048 do
                queue[#queue+1]=child
                local next_sibling=member(child,"getNextSibling")
                local fine,next_child=false,nil
                if type(next_sibling)=="function" then fine,next_child=pcall(next_sibling,child) end
                if not fine or next_child==child then break end
                child=next_child
            end
        end
    end
    return cards
end
A.find_objective_cards=find_objective_cards
local function loading_screen()
    local instance=path(rawget(G,"LUI"),"LoadingScreenManager","0x862bc1029dcfe464")
    if type(instance)~="function" then return nil end
    local ok,manager=pcall(instance)
    if not ok or manager==nil then return nil end
    return member(manager,"_loadingScreen")
end
A.loading_screen=loading_screen
-- Returns true once the three cards show Nuketown's objectives.
local function apply_objectives(screen)
    if screen==nil or not nuketown_active() then return false end
    local cards=find_objective_cards(screen)
    if #cards~=#OBJECTIVES then return false end
    local ordered={}
    for _,card in ipairs(cards) do
        local position=type(card.text)=="string" and OBJECTIVE_POSITIONS[card.text:upper()]
        if position then ordered[position]=card end
    end
    if ordered[1] and ordered[2] and ordered[3] then cards=ordered end
    local materials={}
    for index,objective in ipairs(OBJECTIVES) do
        materials[index]=objective_material(objective.asset)
        if materials[index]==nil then
            once("objectives","objective art "..objective.asset.." unavailable");return false
        end
    end
    for index,card in ipairs(cards) do
        local objective=OBJECTIVES[index]
        if card.text~=objective.header then
            card.set_image(card.image,materials[index],0)
            card.set_title(card.title,objective.header)
            card.set_description(card.description,objective.desc)
        end
    end
    once("objectives","loading objective cards shown")
    return true
end
A.apply_objectives=apply_objectives

-- The loading screen's movie is covered by one still image, placed as
-- Pre-Nuked places its intro art: right after the movie widget (or the
-- background, the first child), beneath the cards and native overlays.
-- It is a child of the loading widget, so it closes with it.
local LOADING_IMAGE="nt_loading_screen"
local function apply_loading_image(screen)
    if screen==nil or not nuketown_active() then return false end
    if A.loading_image_screen==screen then return true end
    local material=objective_material(LOADING_IMAGE)
    if material==nil then once("loading_image","loading image "..LOADING_IMAGE.." unavailable");return false end
    local new=member(member(rawget(G,"LUI"),"UIImage"),"new")
    if type(new)~="function" then return false end
    local background=member(screen,"0x4bb93bee689a4d0e")
    if background==nil then
        local first_child=member(screen,"getFirstChild")
        if type(first_child)=="function" then background=first_child(screen) end
    end
    if background==nil then return false end
    local image=new()
    local function call(name,...)
        local f=member(image,name)
        if type(f)~="function" then error("missing "..name,0) end
        return f(image,...)
    end
    call("SetAnchorsAndPosition",0,0,0,0,0,0,0,0)
    pcall(call,"SetHandleMouse",false)
    pcall(call,"setFocusable",false)
    call("setImage",material,0)
    call("SetAlpha",1,0)
    call("addElementAfter",background)
    A.loading_image_screen=screen
    once("loading_image","loading image shown")
    return true
end
A.apply_loading_image=apply_loading_image

local function watch_game()
    if in_frontend()==false then
        once("game_flag","in game: nd_nuketown="..tostring(dvar_text("nd_nuketown"))
            .." nd_drop_popup="..tostring(dvar_text("nd_drop_popup")))
    end
    if in_frontend()~=false or dvar_text("nd_nuketown")~="1" or A.game_watch_done then return end
    local lui=rawget(G,"LUI")
    local root=type(member(lui,"GetRoot"))=="function" and member(lui,"GetRoot")()
    local new=member(member(lui,"UIElement"),"new")
    if not root or type(new)~="function" then return end
    if A.game_watcher then pcall(function() member(A.game_watcher,"close")(A.game_watcher) end) end
    local host=new()
    pcall(function() member(host,"SetHandleMouse")(host,false) end)
    member(root,"addElement")(root,host)
    A.game_watcher=host
    A.loading_seen=nil
    local checks=0
    local function tick()
        if A.game_watcher~=host or in_frontend()~=false then
            pcall(function() member(host,"close")(host) end)
            return
        end
        pcall(hook_map_names)
        pcall(fix_map_model)
        -- Quick checks while the loading screen is up, so the stock cards
        -- are replaced before players read them.
        local screen=loading_screen()
        if screen~=nil then
            local shown,failure=pcall(apply_loading_image,screen)
            if not shown then once("loading_image_error","loading image: "..tostring(failure)) end
            local fine,why=pcall(apply_objectives,screen)
            if not fine then once("objectives_error","objective cards: "..tostring(why)) end
        end
        -- 100 ms until the loading screen has been seen, so the movie is
        -- covered almost at once; 500 ms after it closes. About 60 s in all.
        if screen~=nil then A.loading_seen=true end
        local delay=(screen~=nil or not A.loading_seen) and 100 or 500
        if screen==nil then checks=checks+delay end
        if checks>=60000 then
            A.game_watcher=nil
            A.game_watch_done=true
            pcall(function() member(host,"close")(host) end)
            return
        end
        local timer=member(host,"Wait")(host,delay)
        timer.onComplete=function()
            local fine,why=pcall(tick)
            if not fine then log("game name: "..tostring(why)) end
        end
    end
    local ok,why=pcall(tick)
    if not ok then log("game name: "..tostring(why)) end
end
A.watch_game=watch_game
pcall(watch_game)

-- Confirm Loadout toggles. The stock screen pushes its In-Game Pack-a-Punch
-- Camos switch as a toggle prompt (ZM 0xc9d382808d93cdf0) whenever the
-- screen refreshes; on Nuketown ours follow it in the same prompt bar.
-- Each switch lives in its own dvar for this session. To outlast a
-- restart it is also kept as "key=0/1" in kronos_bo6_var: Kronos's menu
-- script mp_bo6_store saves that dvar to kronos/bo6/picks.json and loads
-- it at startup (Lua has no file access, and only that script runs in the
-- menus). Kronos reads that dvar by exact key, so ours is ignored there.
-- Kronos trims the list from the front when it grows past its cap, so both
-- switches share one short entry ("nd_opts=11", Drop HUD then GobbleGums)
-- that is moved to the end whenever it is saved or the screen opens.
local SAVED_DVAR,SAVED_KEY="kronos_bo6_var","nd_opts"
local TOGGLES={
    {id="drop_popup",dvar="nd_opt_drop_popup",slot=1,ref="0xe167f479dceef948",order=1,
        label="DROP HUD",tip="Show the stopwatch while a drop falls."},
    {id="gobblegums",dvar="nd_opt_gobblegums",slot=2,ref="0xe167f779dceefe61",order=2,
        label="GOBBLEGUMS",tip="Allow GobbleGums in Nuketown."},
}
local TOGGLE_BY_ID={}
for _,toggle in ipairs(TOGGLES) do TOGGLE_BY_ID[toggle.id]=toggle end
-- Fallback when the dvar setter is missing (kept for this Lua state only).
A.toggles=A.toggles or {}

local function saved_value(key)
    local text=dvar_text(SAVED_DVAR)
    if type(text)~="string" then return nil end
    for entry in text:gmatch("[^;]+") do
        local k,v=entry:match("^(.-)=(.*)$")
        if k==key then return v end
    end
end
A.saved_value=saved_value
-- Put "key=value;" at the end of kronos_bo6_var (dropping any earlier copy),
-- leaving every other entry as it is.
local function save_value(key,value)
    local text=dvar_text(SAVED_DVAR)
    if type(text)~="string" then return false end
    local out={}
    for entry in text:gmatch("[^;]+") do
        if entry:match("^(.-)=")~=key then out[#out+1]=entry end
    end
    if value~=nil then out[#out+1]=key.."="..value end
    local new=#out>0 and table.concat(out,";")..";" or ""
    if new==text then return true end
    return set_dvar(SAVED_DVAR,new) and dvar_text(SAVED_DVAR)==new
end
A.save_value=save_value

local DROP_SAVE="nd_drop_save"
local function drop_checkpoint(value)
    if type(value)~="string" or #value>104 then return nil end
    local round,placements=value:match("^v1_(%d+)([_%d]*)$")
    if not round or #round>4 then return nil end
    local items,spots={},{}
    while placements~="" do
        local item,spot,rest=placements:match("^_(%d%d?)_(%d%d?)([_%d]*)$")
        item,spot=tonumber(item),tonumber(spot)
        if not item or not spot or item>15 or spot>15 or items[item] or spots[spot] then return nil end
        items[item],spots[spot]=true,true
        placements=rest
    end
    return value
end

local function stage_drop_checkpoint(tag)
    local previous=saved_value(DROP_SAVE)
    local checkpoint=tag~="stock" and drop_checkpoint(dvar_text("nd_drop_state"))
    local options=tag~="stock" and dvar_text("nd_match_options")
    if options and options:match("^[01][01]$") then
        checkpoint=(checkpoint or "v1_0")..":"..options
    end
    local value=checkpoint and (tag..":"..checkpoint) or nil
    if value==previous then return end
    if not save_value(DROP_SAVE,value) then
        log("could not store the machine drop checkpoint")
        return
    end
    return function()
        if saved_value(DROP_SAVE)==value then save_value(DROP_SAVE,previous) end
    end
end
-- The saved switch, true/false, or nil when nothing is saved.
local function saved_switch(toggle)
    local value=saved_value(SAVED_KEY)
    local bit=type(value)=="string" and value:sub(toggle.slot,toggle.slot)
    if bit=="0" then return false end
    if bit=="1" then return true end
end
local function toggle_on(id)
    local toggle=TOGGLE_BY_ID[id]
    if not toggle then return true end
    local value=dvar_text(toggle.dvar)
    if value=="0" then return false end
    if value=="1" then return true end
    if A.toggles[id]~=nil then return A.toggles[id] end
    local saved=saved_switch(toggle)
    if saved~=nil then return saved end
    return true
end
A.toggle_on=toggle_on
local function set_toggle(id,on)
    local toggle=TOGGLE_BY_ID[id]
    if not toggle then return end
    A.toggles[id]=on
    if not set_dvar(toggle.dvar,on and "1" or "0") then
        once("toggle_store","could not store "..toggle.dvar.."; kept for this menu only")
    end
    if not A.save_toggles() then
        once("toggle_save","could not save "..SAVED_KEY.." in "..SAVED_DVAR.."; not kept after a restart")
    end
end
A.set_toggle=set_toggle
-- Both switches as one entry, moved to the end of the list.
function A.save_toggles()
    local bits={}
    for _,toggle in ipairs(TOGGLES) do bits[toggle.slot]=toggle_on(toggle.id) and "1" or "0" end
    return save_value(SAVED_KEY,table.concat(bits))
end
local function toggle_states()
    local states={}
    for _,toggle in ipairs(TOGGLES) do states[toggle.id]=toggle_on(toggle.id) end
    return states
end
A.toggle_states=toggle_states

-- The playlist the Confirm Loadout screen was opened for.
local function nuketown_selected(controller)
    local ds=path(rawget(G,"_DataSources"),"0xf71428806887f67d","0x1ccae3b6ef72f533","0xe14ec899fcdc838f")
    local get=member(ds,"GetValue")
    if type(get)~="function" then return false end
    local ok,id=pcall(get,ds,controller or 0)
    if not ok then return false end
    once("selected","confirm loadout for playlist "..tostring(id))
    return ROW_BY_ID[tonumber(id)]~=nil
end
A.nuketown_selected=nuketown_selected

local toggle_callbacks={}
local function prompt_bar(menu)
    local utils=rawget(G,"MenuUtils")
    local find=slot(utils,"0xfe08d5dba58c73bd")
    local root=type(find)=="function" and find(menu) or menu
    return member(root,"0xb21bff04aeb34132")
end
local function has_prompt(bar,ref,callback)
    local prompts=member(bar,"0xd8a04d7e3c172ffc")
    local list=type(prompts)=="table" and (prompts[hash(ref)] or rawget(prompts,ref))
    if type(list)~="table" then return false end
    for _,prompt in pairs(list) do
        if type(prompt)=="table" and prompt.callback==callback then return true end
    end
    return false
end
-- Prompt order: the bar lists left prompts by their button's menu action
-- number ("[{MENU_ACTIONn}]", also the start of each label's text), not by
-- priority or push order. Only three numbers are known: button_alt1=1 (R),
-- button_alt2=2 (5), button_left_stick=5 (3, where the game puts camo).
-- GetTextForButton gives nothing, so instead of hunting for other buttons,
-- camo is moved to button_alt1 after the game builds the bar, and ours take
-- button_alt2 and the left stick.
local CAMO_REF="0x1b2d75745042a8f8"
local ALT1_REF="0xe167f479dceef948"
local ALT2_REF="0xe167f779dceefe61"
local LAYOUT_MOVED={camo=ALT1_REF,drop_popup=ALT2_REF,gobblegums=CAMO_REF}
local LAYOUT_STOCK={camo=CAMO_REF,drop_popup=ALT1_REF,gobblegums=ALT2_REF}
A.layouts={moved=LAYOUT_MOVED,stock=LAYOUT_STOCK}
local function same_ref(value,ref)
    if value==nil then return false end
    local h=hash(ref)
    return value==h or value==ref or tostring(value)==tostring(h)
end
A.same_ref=same_ref
-- The bar's prompts by button (the key form it already uses for camo).
local function prompt_lists(bar)
    local prompts=member(bar,"0xd8a04d7e3c172ffc")
    if type(prompts)~="table" then return nil end
    return prompts
end
local function key_for(prompts,ref)
    local h=hash(ref)
    if rawget(prompts,h)~=nil or rawget(prompts,ref)==nil then return h end
    return ref
end
-- Camo's state, flipped by its own callback: the game's code still flips
-- the prompt on 3 (now GOBBLEGUMS), so both are set right afterwards.
A.camo_callbacks=A.camo_callbacks or setmetatable({},{__mode="k"})
local function wrap_camo_callback(bar,prompt)
    local callback=prompt.callback
    if type(callback)~="function" or A.camo_callbacks[callback] then return end
    local state={on=prompt.isToggledOn~=false}
    local wrapped=function(...)
        local result=pack(pcall(callback,...))
        state.on=not state.on
        local flip=member(bar,"TogglePromptByButtonRef")
        if type(flip)=="function" then
            pcall(flip,bar,hash(ALT1_REF),state.on)
            pcall(flip,bar,hash(CAMO_REF),A.toggle_on("gobblegums"))
        end
        if not result[1] then error(result[2],0) end
        return unpack(result,2,result.n)
    end
    A.camo_callbacks[wrapped]=true
    prompt.callback=wrapped
end
-- After the game has built the bar: move camo's prompts from 3 to R.
-- Returns the layout for ours, and whether anything moved.
local function is_camo(prompt)
    return type(prompt)=="table" and not A.own_callbacks[prompt.callback]
        and not A.camo_callbacks[prompt.callback]
end
-- A clean copy of camo's prompt for R: the bar fills buttonText and keys
-- its shown elements by primaryRef, so both must not still say 3.
local function camo_for_r(bar,prompt)
    local again=copy(prompt)
    again.button_ref=hash(ALT1_REF)
    again.primaryRef=hash(ALT1_REF)
    again.buttonText=nil
    if type(again.helper_text)=="string" then
        again.helper_text=again.helper_text:gsub("^%[{[^}]*}%]%s*","")
    end
    wrap_camo_callback(bar,again)
    return again
end
local function log_fields(name,t)
    local fields={}
    for k,v in pairs(t) do
        fields[#fields+1]=tostring(k).."="..(type(v)=="string" and v or type(v))
    end
    table.sort(fields)
    once(name,name:gsub("_"," ")..": "..table.concat(fields,", "))
end
-- The bar's prompt methods, to see how it removes one.
local function log_bar(bar)
    local names={}
    local mt=getmetatable(bar)
    for _,t in ipairs({type(bar)=="table" and bar or nil,type(mt)=="table" and mt or nil,
        type(mt)=="table" and type(mt.__index)=="table" and mt.__index or nil}) do
        for k,v in pairs(t) do
            local n=tostring(k)
            if type(v)=="function" and (n:find("Prompt") or n:find("Remove") or n:find("Button")) then names[#names+1]=n end
        end
    end
    table.sort(names)
    once("bar_methods","bar is a "..type(bar).."; prompt methods: "..table.concat(names,", "))
end
-- Later pushes of camo on 3 (from any game code) go to R while Nuketown is
-- selected. Installed on the bar itself once it exists.
A.camo_push_bars=A.camo_push_bars or setmetatable({},{__mode="k"})
local function redirect_camo_pushes(bar)
    if type(bar)~="table" or A.camo_push_bars[bar] then return end
    local push=member(bar,"PushButtonPrompt")
    if type(push)~="function" then return end
    local wrapper=function(self,prompt,...)
        if is_camo(prompt) and same_ref(prompt.button_ref,CAMO_REF) and in_frontend()==true
            and nuketown_selected() then
            once("camo_redirect","camo push on 3 sent to R")
            prompt=camo_for_r(self,prompt)
        end
        return push(self,prompt,...)
    end
    if pcall(rawset,bar,"PushButtonPrompt",wrapper) then
        A.camo_push_bars[bar]=true
        once("camo_redirect_on","camo pushes redirected on this bar")
    end
end
A.redirect_camo_pushes=redirect_camo_pushes
-- The bar is userdata: dropping a prompt from its list leaves the drawn
-- element, so camo is removed with the bar's own calls (the game's code
-- uses PopButtonPrompt, TryRemoveButtonPrompt and RemoveButtonPrompt; their
-- arguments aren't readable, so each likely form is tried until camo has
-- left the list).
local function holds(bar,prompt)
    local prompts=prompt_lists(bar)
    local list=prompts and rawget(prompts,key_for(prompts,CAMO_REF))
    if type(list)~="table" then return false end
    for _,p in pairs(list) do if p==prompt then return true end end
    return false
end
local function remove_from_bar(bar,prompt)
    local ref=prompt.button_ref
    local tries={
        {"TryRemoveButtonPrompt(prompt)","TryRemoveButtonPrompt",prompt},
        {"RemoveButtonPrompt(prompt)","RemoveButtonPrompt",prompt},
        {"PopButtonPrompt(prompt)","PopButtonPrompt",prompt},
        {"PopButtonPrompt({button_ref})","PopButtonPrompt",{button_ref=ref,side=prompt.side}},
        {"TryRemoveButtonPrompt(ref)","TryRemoveButtonPrompt",ref},
        {"RemoveButtonPrompt(ref)","RemoveButtonPrompt",ref},
    }
    local errors={}
    for _,try in ipairs(tries) do
        local f=member(bar,try[2])
        if type(f)=="function" then
            local ok,why=pcall(f,bar,try[3])
            if not holds(bar,prompt) then
                once("camo_removed","camo on 3 removed with "..try[1])
                return true
            end
            errors[#errors+1]=try[1]..(ok and " kept it" or " failed: "..tostring(why))
        else
            errors[#errors+1]=try[1].." missing"
        end
    end
    once("camo_not_removed","camo on 3 not removed: "..table.concat(errors,"; "))
    return false
end
A.remove_from_bar=remove_from_bar
-- After the game has built the bar: remove camo's prompts from 3 and push
-- them again on R.
-- Returns the layout for ours, and whether anything moved.
local function move_camo(bar)
    pcall(log_bar,bar)
    local prompts=prompt_lists(bar)
    if prompts==nil then
        once("layout","layout: no prompt list on the bar; toggles on R and 5")
        return LAYOUT_STOCK,false
    end
    local list=rawget(prompts,key_for(prompts,CAMO_REF))
    local moved=false
    if type(list)=="table" then
        local camo={}
        for i=#list,1,-1 do
            if is_camo(list[i]) then camo[#camo+1]=list[i] end
        end
        for k,prompt in pairs(list) do
            if type(k)~="number" and is_camo(prompt) then camo[#camo+1]=prompt end
        end
        for _,prompt in ipairs(camo) do
            if not remove_from_bar(bar,prompt) then
                -- Last resort: out of the list at least.
                local now=rawget(prompts,key_for(prompts,CAMO_REF))
                if type(now)=="table" then
                    for i=#now,1,-1 do if now[i]==prompt then table.remove(now,i) end end
                end
            end
        end
        if #camo>0 then
            local push=member(bar,"PushButtonPrompt")
            for _,prompt in ipairs(camo) do
                pcall(log_fields,"camo_prompt_fields",prompt)
                local again=camo_for_r(bar,prompt)
                if type(push)=="function" then
                    pcall(push,bar,again,{replaceTop=true})
                else
                    rawset(prompts,key_for(prompts,ALT1_REF),{again})
                end
            end
            moved=true
            once("camo_moved","camo prompt pushed again on button_alt1 (R)")
        end
    end
    pcall(redirect_camo_pushes,bar)
    once("layout","layout: camo R, DROP HUD 5, GOBBLEGUMS 3")
    return LAYOUT_MOVED,moved
end
A.move_camo=move_camo
local function camo_priority(bar,ref)
    ref=ref or CAMO_REF
    local prompts=member(bar,"0xd8a04d7e3c172ffc")
    local list=type(prompts)=="table" and (prompts[hash(ref)] or rawget(prompts,ref))
    if type(list)~="table" then return nil end
    for _,prompt in pairs(list) do
        if type(prompt)=="table" and tonumber(prompt.priority) then return tonumber(prompt.priority) end
    end
end
A.camo_priority=camo_priority

local function method(el,name,...)
    local f=member(el,name)
    if type(f)~="function" then return nil end
    local ok,a,b=pcall(f,el,...)
    if ok then return a,b end
end
local function list_children(list)
    local out={}
    local child=method(list,"getFirstChild")
    while child~=nil and #out<16 do
        out[#out+1]=child
        child=method(child,"getNextSibling")
    end
    return out
end
-- The first text under an element (three levels down at most).
local function text_of(el,depth)
    if el==nil then return nil end
    local text=method(el,"getText")
    if type(text)=="string" and text~="" then return text end
    if (depth or 0)<3 then
        local child=method(el,"getFirstChild")
        local n=0
        while child~=nil and n<8 do
            local v=text_of(child,(depth or 0)+1)
            if v then return v end
            child=method(child,"getNextSibling");n=n+1
        end
    end
end
A.text_of=text_of
local function shown_order(bar)
    local list=path(bar,"_buttonHelperLists","left")
    if list==nil then return "no left list" end
    local names={}
    for i,child in ipairs(list_children(list)) do names[i]=tostring((text_of(child))) end
    return table.concat(names,", ")
end
A.shown_order=shown_order

local function click_sound()
    local engine=rawget(G,"Engine")
    local play=slot(engine,"0x1c4146ba76d0f982")
    if type(play)=="function" then pcall(play,hash("0xe411d2011118f7b5")) end
end
for _,toggle in ipairs(TOGGLES) do
    toggle_callbacks[toggle.id]=function(options)
        local bar=type(options)=="table" and options.nd_bar
        local on=not toggle_on(toggle.id)
        set_toggle(toggle.id,on)
        log(toggle.label.." "..(on and "on" or "off"))
        local ref=type(options)=="table" and options.nd_ref or toggle.ref
        local flip=member(bar,"TogglePromptByButtonRef")
        if type(flip)=="function" then pcall(flip,bar,hash(ref),on) end
        click_sound()
    end
end
A.own_callbacks={}
for _,callback in pairs(toggle_callbacks) do A.own_callbacks[callback]=true end

local function add_toggles(menu,controller)
    if in_frontend()~=true or not nuketown_selected(controller) then return 0 end
    local bar=prompt_bar(menu)
    local push=member(bar,"PushButtonPrompt")
    if type(push)~="function" then return 0 end
    -- Keep our saved entry at the end, clear of Kronos's trimming.
    if saved_value(SAVED_KEY)~=nil then pcall(A.save_toggles) end
    local layout,moved=move_camo(bar)
    local added=0
    local base=camo_priority(bar,layout.camo) or 100
    for _,toggle in ipairs(TOGGLES) do
        local callback=toggle_callbacks[toggle.id]
        local ref=layout[toggle.id] or toggle.ref
        -- After a move the bar redraws on our pushes, so push again.
        if moved or not has_prompt(bar,ref,callback) then
            push(bar,{
                priority=base+toggle.order,
                side="left",
                isToggleButton=true,
                button_ref=hash(ref),
                helper_text=toggle.label,
                isToggledOn=toggle_on(toggle.id),
                helper_definition=toggle.tip,
                callback=callback,
                callbackOptions={nd_bar=bar,nd_ref=ref},
            },{replaceTop=true})
            added=added+1
        end
    end
    if added>0 then once("toggles","Confirm Loadout toggles shown") end
    if added>0 then
        local ok,order=pcall(shown_order,bar)
        once("order","left prompts: "..tostring(order))
    end
    return added
end
A.add_toggles=add_toggles

A.toggle_hooks=A.toggle_hooks or {}
local function hook_loadout_toggles()
    local zm=rawget(G,"ZM")
    local original,key=slot(zm,"0xc9d382808d93cdf0")
    if type(original)~="function" or A.toggle_hooks[original] then return end
    local replacement=function(menu,controller,...)
        local result=pack(original(menu,controller,...))
        local ok,why=pcall(add_toggles,menu,controller)
        if not ok then once("toggles_error","toggles: "..tostring(why)) end
        return unpack(result,1,result.n)
    end
    rawset(zm,key,replacement)
    if rawget(zm,key)==replacement then
        A.toggle_hooks[replacement]=true
        once("toggle_hook","Confirm Loadout toggle hook on")
    end
end
A.hook_loadout_toggles=hook_loadout_toggles
pcall(hook_loadout_toggles)

-- Labels already built before the start was scheduled: rename them in the
-- lobby while the Nuketown start is pending (four times a second).
local function relabel(root)
    local queue,visited,first,changed={root},{},1,0
    while first<=#queue and first<=2048 do
        local element=queue[first]
        first=first+1
        if not visited[element] then
            visited[element]=true
            local get=member(element,"getText")
            if type(get)=="function" then
                local ok,text=pcall(get,element)
                if ok and type(text)=="string" then
                    local renamed=rename(text)
                    if renamed~=text then
                        local set=member(element,"setText")
                        if type(set)=="function" and pcall(set,element,renamed) then changed=changed+1 end
                    end
                end
            end
            local first_child=member(element,"getFirstChild")
            local child=type(first_child)=="function" and first_child(element)
            while child and #queue<2048 do
                queue[#queue+1]=child
                local next_sibling=member(child,"getNextSibling")
                local next_child=type(next_sibling)=="function" and next_sibling(child)
                if next_child==child then break end
                child=next_child
            end
        end
    end
    return changed
end
A.relabel=relabel

local function watch_lobby(request)
    local lui=rawget(G,"LUI")
    local root=type(member(lui,"GetRoot"))=="function" and member(lui,"GetRoot")()
    local new=member(member(lui,"UIElement"),"new")
    if not root or type(new)~="function" then return end
    if A.watcher then pcall(function() member(A.watcher,"close")(A.watcher) end) end
    local host=new()
    pcall(function() member(host,"SetHandleMouse")(host,false) end)
    member(root,"addElement")(root,host)
    A.watcher=host
    local function stop()
        if A.watcher==host then A.watcher=nil end
        pcall(function() member(host,"close")(host) end)
    end
    local function tick()
        local launcher=rawget(G,"LUMEN_ZM_LOCAL_START")
        if A.watcher~=host or type(launcher)~="table" or rawget(launcher,"request")~=request
            or in_frontend()~=true then
            stop()
            return
        end
        local ok,changed=pcall(relabel,root)
        if ok and changed>0 then once("relabel","lobby labels renamed to "..TITLE) end
        local timer=member(host,"Wait")(host,250)
        timer.onComplete=function()
            local fine,why=pcall(tick)
            if not fine then log("lobby labels: "..tostring(why));stop() end
        end
    end
    local ok,why=pcall(tick)
    if not ok then log("lobby labels: "..tostring(why));stop() end
end

local function install()
    if A.installed then return true end
    if rawget(G,"NUKED_DROPS_NUKETOWN")~=A then return false end
    local state=rawget(G,"LUMEN_ZM_LOCAL_START")
    local catalogue=type(state)=="table" and rawget(state,"catalogue")
    if type(catalogue)~="table" or type(catalogue.by_id)~="table" or type(catalogue.by_pair)~="table" then
        return false
    end
    local engine,lobby,playlist=rawget(G,"Engine"),rawget(G,"Lobby"),rawget(G,"Playlist")
    local play_menu=rawget(G,"PLAY_MENU")
    local constructor=member(member(rawget(G,"LUI"),"DataSourceInGlobalModel"),"new")
    local frontend=slot(engine,"InFrontend")
    local party_id=member(member(lobby,"PartyUIData"),"PLAYLIST_ID")
    local required={{lobby,"0x10ee58fa8f81e28a"},{playlist,"DoPlaylistId"},{playlist,"0x2d93afc74cfe7ce0"},
        {lobby,"0xbe6e03a0292da533"},{play_menu,"0x15b97d8cf426b333"},
        {play_menu,"0x9ae1e225e2dd2df4"},{play_menu,"0x2792b7f52ad7cc62"}}
    for _,item in ipairs(required) do
        if type((slot(item[1],item[2])))~="function" then
            once("install","not installed: "..item[2].." is unavailable");return false
        end
    end
    if type(constructor)~="function" or type(frontend)~="function" or party_id==nil then
        once("install","not installed: model, frontend or party ID is unavailable");return false
    end

    local function read(p)
        local ds=constructor(p);local get=member(ds,"GetValue")
        if type(get)~="function" then error("global model reader unavailable") end
        return get(ds,0)
    end
    local function write(p,value)
        if value==nil then return end
        local ds=constructor(p);local set=member(ds,"SetValue")
        if type(set)~="function" then error("global model writer unavailable") end
        set(ds,0,value)
    end

    local function publish(base)
        if base~=BASE or A.publishing or frontend()~=true then return end
        A.publishing=true
        local ok,why=pcall(function()
            local by_id,by_pair=catalogue.by_id,catalogue.by_pair
            for _,spec in ipairs(ROWS) do
                local source=by_id[spec.menu]
                local current=by_id[spec.id]
                if type(source)~="table" or mine(source) or type(source.row)~="table"
                    or type(source.metadata)~="table" then
                    if mine(current) then
                        by_id[spec.id]=nil
                        local key=pair(current.category,current.playlist_index)
                        if by_pair[key]==current then by_pair[key]=nil end
                    end
                    once("row"..spec.id,"row "..spec.id.." waiting for the launcher's "..spec.menu)
                elseif current~=nil and not mine(current) then
                    once("row"..spec.id,"row "..spec.id.." is taken by another entry; not added")
                else
                    local prefix=source.prefix
                    local n=read(prefix..".count")
                    if type(n)~="number" or n<0 or n>512 or n%1~=0 then error("invalid row count at "..tostring(prefix)) end
                    local at
                    for p=0,n-1 do
                        if read(prefix..".ID."..p)==spec.id then
                            if at~=nil then error("duplicate row "..spec.id) end
                            at=p
                        end
                    end
                    local card_ref=CARD_PREFIX..spec.id
                    local source_ref=source.row.playMenuRef
                    if source_ref==nil or source_ref==card_ref then error("source card unavailable") end
                    A.card_sources[card_ref]=source_ref
                    A.card_sources[hash(card_ref)]=source_ref
                    A.card_titles[card_ref]=TITLE
                    local fresh=at~=nil and current~=nil and current.prefix==prefix and current.playlist_index==at
                        and current.template_id==source.template_id and current.category==source.category
                        and read(prefix..".name."..at)==TITLE and read(prefix..".playMenuRef."..at)==card_ref
                    if not fresh then
                        local position=at or n
                        local row={}
                        for _,field in ipairs(FIELDS) do row[field]=source.row[field] end
                        row.ID=spec.id;row.index=position;row.name=TITLE;row.desc=DESC;row.playMenuRef=card_ref
                        local metadata=copy(source.metadata)
                        put(metadata,"ID",spec.id);put(metadata,"name",TITLE);put(metadata,"desc",DESC)
                        put(metadata,"playMenuRef",card_ref)
                        for _,field in ipairs(FIELDS) do
                            if field~="ID" then write(prefix.."."..field.."."..position,row[field]) end
                        end
                        write(prefix..".lumenLocalOwner."..position,OWNER)
                        write(prefix..".ID."..position,spec.id)
                        if position>=n then write(prefix..".count",position+1) end
                        if mine(current) then
                            local key=pair(current.category,current.playlist_index)
                            if by_pair[key]==current then by_pair[key]=nil end
                        end
                        local entry={id=spec.id,source_id=spec.source,menu_id=spec.menu,template_id=source.template_id,
                            category=source.category,playlist_index=position,template_index=source.template_index,
                            source_category=source.source_category,prefix=prefix,row=row,metadata=metadata,
                            maps=source.maps,category_ref=OWNER}
                        by_id[spec.id]=entry
                        by_pair[pair(source.category,position)]=entry
                        if type(catalogue.unavailable_pairs)=="table" then
                            catalogue.unavailable_pairs[pair(source.category,position)]=nil
                        end
                        once("row"..spec.id,"row "..spec.id.." written at "..tostring(prefix).." #"..position
                            .." beside "..spec.menu.." (template "..tostring(source.template_id)..")")
                    end
                end
            end
        end)
        A.publishing=false
        if not ok then once("publish","publish failed: "..tostring(why)) else A.logged.publish=nil end
    end
    A.publish=publish

    -- The launcher's map queries read data.records[row.id], which holds only
    -- its own IDs. During those calls our entry is shown with the source ID.
    local function named_map_row(row,entry)
        local display=copy(row)
        put(display,"name",TITLE)
        for _,field in ipairs({"displayName","mapDisplayName"}) do
            if slot(row,field)~=nil then put(display,field,TITLE) end
        end
        if slot(row,"playMenuRef")~=nil then put(display,"playMenuRef",entry.row.playMenuRef) end
        return display
    end
    local function named_map_rows(rows,entry)
        if type(rows)~="table" then return rows end
        local named=copy(rows)
        for index,row in ipairs(rows) do
            if type(row)=="table" then named[index]=named_map_row(row,entry) end
        end
        return named
    end
    local function shielded_pair(original)
        return function(category,index,...)
            local by_pair=catalogue.by_pair;local key=pair(category,index);local entry=by_pair[key]
            if not mine(entry) then return original(category,index,...) end
            local proxy=copy(entry);proxy.id=entry.source_id;by_pair[key]=proxy
            local result=pack(pcall(original,category,index,...))
            if catalogue.by_pair[key]==proxy then catalogue.by_pair[key]=entry end
            if not result[1] then error(result[2],0) end
            result[2]=named_map_rows(result[2],entry)
            return unpack(result,2,result.n)
        end
    end
    local function shielded_id(original)
        return function(id,...)
            local by_id=catalogue.by_id;local entry=by_id[id]
            if not mine(entry) then return original(id,...) end
            local proxy=copy(entry);proxy.id=entry.source_id;by_id[id]=proxy
            local result=pack(pcall(original,id,...))
            if catalogue.by_id[id]==proxy then catalogue.by_id[id]=entry end
            if not result[1] then error(result[2],0) end
            result[2]=named_map_rows(result[2],entry)
            return unpack(result,2,result.n)
        end
    end

    local function select_playlist(controller,id)
        local ds=path(rawget(G,"_DataSources"),"0xf71428806887f67d","0x1ccae3b6ef72f533","0xe14ec899fcdc838f")
        local set=member(ds,"SetValue")
        if type(set)~="function" then error("playlist selection source unavailable") end
        local party_set=slot(lobby,"0xbe6e03a0292da533")
        party_set(party_id,id)
        set(ds,controller,id)
    end

    -- Use the Nuked card structure for the Nuketown card.
    hook(play_menu,"0x15b97d8cf426b333",function(original)
        return function(ref,...)
            local source_ref=A.card_sources[ref]
            if source_ref==nil then return original(ref,...) end
            local card=original(source_ref,...)
            if type(card)~="table" and type(card)~="userdata" then return card end
            return setmetatable({nuketown_card=true,nuketown_title=A.card_titles[ref]},
                {__index=function(_,key) return card[key] end})
        end
    end)
    hook(play_menu,"0x9ae1e225e2dd2df4",function(original)
        return function(card,...)
            if type(card)=="table" and rawget(card,"nuketown_card")==true then return rawget(card,"nuketown_title") or TITLE end
            return original(card,...)
        end
    end)
    hook(play_menu,"0x2792b7f52ad7cc62",function(original)
        return function(card,...)
            if type(card)=="table" and rawget(card,"nuketown_card")==true then return DESC end
            return original(card,...)
        end
    end)
    if type((slot(play_menu,"0x38eb2c388629179b")))=="function" then
        hook(play_menu,"0x38eb2c388629179b",function(original)
            return function(controller,...)
                local request=state.request
                if request and request.nuketown_row then
                    local lookup=slot(play_menu,"0x15b97d8cf426b333")
                    local card=lookup(CARD_PREFIX..request.nuketown_row)
                    if card then return card end
                end
                return original(controller,...)
            end
        end)
    end

    hook(playlist,"DoPlaylistId",function(original)
        return function(id,...)
            local spec=ROW_BY_ID[id]
            if not spec or not mine(catalogue.by_id[id]) then
                -- Any other start runs stock.
                local before=state.request
                local result=pack(original(id,...))
                if state.request and state.request~=before then pcall(mark,nil) end
                return unpack(result,1,result.n)
            end
            if state.request then return end
            local source=spec.source
            local controller=state.scope or state.controller or 0
            select_playlist(controller,source)
            local result=pack(pcall(original,source,...))
            local request=state.request
            if result[1] and request and request.id==source and not request.resume then
                -- The Confirm Loadout switches apply to Nuketown only.
                local options=rawget(G,"NUKED_DROPS_OPTIONS")
                if type(options)=="table" and type(options.prepare)=="function" then
                    local prepared,why=pcall(options.prepare,request,toggle_states())
                    if not prepared then log("options: "..tostring(why)) end
                end
                local changed,record=pcall(nuketown_record,request.record)
                if changed then
                    request.record=record
                    request.nuketown=true
                    request.nuketown_row=id
                    for _,entry in ipairs(record.configuration) do
                        if entry.script_name then once("key_"..entry.script_name,entry.script_name.." sent as "..entry.console_key) end
                    end
                    if mark(request) then
                        log("scheduled "..TITLE.." on row "..source.." ("..tostring(request.asset or record.command)..")")
                    else
                        log("scheduled "..TITLE.." on row "..source.." but the dvar setter failed")
                    end
                    pcall(install_display_names)
                    local watched,why=pcall(watch_lobby,request)
                    if not watched then log("lobby labels: "..tostring(why)) end
                else
                    log("start "..id.." left as stock Nuked: "..tostring(record))
                end
            else
                select_playlist(controller,id)
            end
            if not result[1] then error(result[2],0) end
            return unpack(result,2,result.n)
        end
    end)
    local category_rows="0x01f8c84e462ab74a"
    if type((slot(playlist,category_rows)))=="function" then
        hook(playlist,category_rows,function(original)
            return function(category,...)
                local result=pack(original(category,...))
                if type(result[1])=="table" then
                    local rows=copy(result[1])
                    for index,row in pairs(result[1]) do
                        if type(row)=="table" then
                            local entry=catalogue.by_id[member(row,"playlistID")]
                            if mine(entry) then rows[index]=named_map_row(row,entry) end
                        end
                    end
                    result[1]=rows
                end
                return unpack(result,1,result.n)
            end
        end)
    end
    hook(playlist,"0x2d93afc74cfe7ce0",shielded_pair)
    -- The queue looks up the active source playlist. Give its presentation
    -- metadata the Nuketown title without changing the party's selected ID.
    local metadata_key="0xcf9235692c85c724"
    if type((slot(playlist,metadata_key)))=="function" then
        hook(playlist,metadata_key,function(original)
            return function(id,...)
                local result=pack(original(id,...))
                local request=state.request
                if request and request.nuketown and id==request.id and type(result[1])=="table" then
                    local entry=catalogue.by_id[request.nuketown_row]
                    if mine(entry) then result[1]=named_map_row(result[1],entry) end
                end
                return unpack(result,1,result.n)
            end
        end)
    end
    for _,key in ipairs({"0x3ea93feae1aa4d9e","0xda449b9851cf679e"}) do
        if type((slot(playlist,key)))=="function" then hook(playlist,key,shielded_id) end
    end
    hook(lobby,"0x10ee58fa8f81e28a",function(original)
        return function(base,...)
            local result=pack(original(base,...))
            publish(base)
            return unpack(result,1,result.n)
        end
    end)
    local utils=rawget(G,"PlaylistUtils")
    if type((slot(utils,"0xeda10385e76d30fe")))=="function" then
        hook(utils,"0xeda10385e76d30fe",function(original)
            return function(...)
                local result=pack(original(...))
                publish(BASE)
                return unpack(result,1,result.n)
            end
        end)
    end
    -- Squad lists: the launcher can re-make its rows from another template
    -- just before the map list is built; follow it the way Pre-Nuked does.
    local function menu_templates()
        local key=""
        for _,spec in ipairs(ROWS) do
            local source=catalogue.by_id[spec.menu]
            key=key..tostring(type(source)=="table" and source.template_id or "none")..";"
        end
        return key
    end
    if type((slot(lobby,"0x0abec982187838da")))=="function" then
        hook(lobby,"0x0abec982187838da",function(original)
            return function(...)
                local args=pack(...)
                publish(BASE)
                local before=menu_templates()
                local result=pack(original(unpack(args,1,args.n)))
                if menu_templates()~=before then
                    publish(BASE)
                    result=pack(original(unpack(args,1,args.n)))
                end
                return unpack(result,1,result.n)
            end
        end)
    end
    A.installed=true
    log("installed on launcher "..tostring(rawget(state,"version")))
    publish(BASE)
    return true
end
A.install=install

local function try_install()
    local ok,result=pcall(install)
    if not ok then once("install","install failed: "..tostring(result));return false end
    return result
end
A.try_install=try_install

local CURSED_SURVIVAL="zm_rb_r_mod_survival"
local SURVIVAL="zm_rb_survival"
local SAVE_IDENTITIES={
    nuketown_survival={mode="zm_rb_survival",label="Survival"},
    nuketown_cursed={mode=CURSED_SURVIVAL,label="Cursed Survival"},
    nuketown_mayhem={mode=CURSED_SURVIVAL,label="Mr. Peeks Mayhem"},
}
local SAVE_CONTEXT_MODE="0xda1eb79d992f0e28"
-- The game mode of the save in Paradox Junction's file, empty without one.
local SAVE_SLOT_MODE="0x6181b008e01c0962"
-- 1.3: Nuketown's own save file, kronos/saves/nuketown_survival.json, next to
-- Paradox Junction's zm_sat_mantis.json. Kronos writes and reads the file its
-- save slot setting names; zm_nuked_drops_save.gsc names ours when the game
-- saves and puts "nuketown_survival=<tag>:<drops>:<options>" in kronos_bo6_var,
-- because after a restart Kronos looks for the saves of its own maps only. Its
-- menus only know the stock slots, so the dvar getter answers Paradox
-- Junction's slot for ours. A save from 1.2 or older is still in the shared
-- file: it is listed and resumed as before, and saving it again moves it here.
local SAVE_SLOT_KEY="0xa29c4a22748b998f"
local SAVE_SLOT="nuketown_survival"
local SAVE_READY="nd_save_ready"
local ENGINE_MODE="0xe65e9a96eb2ff62b"
local ENGINE_MAP="0xef237da69bb64ef6"
local POI_DVAR="0x2adc89ffac1de1a6"
local function match_save_tag(mode)
    if in_frontend()~=false or dvar_text("nd_nuketown")~="1"
        or dvar_text(POI_DVAR)~="future" then return end
    if mode=="zm_rb_survival" then return "nuketown_survival" end
    if mode~=CURSED_SURVIVAL then return end
    local csm=rawget(G,"CSM_MAYHEM_P1")
    local active=type(csm)=="table" and member(csm.presentation,"active")
    if type(active)=="function" and active(true) then return "nuketown_mayhem" end
    return "nuketown_cursed"
end

-- The identity, drops and options of our own save; nil without one.
local function own_save()
    local text=saved_value(SAVE_SLOT)
    local tag,checkpoint,options=(text or ""):match("^([%w_]+):([^:]*):?(.*)$")
    if not SAVE_IDENTITIES[tag] then return nil end
    return tag,checkpoint,options,text
end
A.own_save=own_save
local save_getters=setmetatable({},{__mode="k"})

local function install_save_hooks()
    local k=rawget(G,"KRONOS_RETAIL_K1")
    if type(k)~="table" or not k.enabled or type(k.dispatchSave)~="function"
        or type(k.savedEntries)~="function" or type(k.resumeEntry)~="function"
        or type(k.cancelNativeResume)~="function" then return end
    if A.save_owner==k then
        A.install_checkpoint_hooks()
        return
    end

    local dvars=rawget(G,"Dvar")
    local get,get_key=slot(dvars,"0x254084d7ca2317bb")
    if type(get)~="function" then get,get_key=slot(dvars,"GetDvarString") end
    local set=slot(dvars,"0x1e3cb005036e0c0f") or slot(dvars,"SetDvarString")
    local push=type(C)=="table" and C.PushXHashDvar
    if type(get)~="function" or type(set)~="function" or type(push)~="function" then return end
    local context_key,slot_key,file_key=push(SAVE_CONTEXT_MODE),push(SAVE_SLOT_MODE),push(SAVE_SLOT_KEY)
    if not context_key or not slot_key or not file_key then return end

    local function identity(value)
        if type(value)=="string" then return SAVE_IDENTITIES[value] end
    end
    local native_get=save_getters[get] or get
    local function read(key)
        local ok,value=pcall(native_get,key)
        if ok and type(value)=="string" then return value end
    end
    local function write_file_slot(value)
        pcall(set,file_key,value)
        return read(file_key)==value
    end
    -- While our own save is resumed, Kronos checks that Paradox Junction's file
    -- holds its mode. It gets that answer whether there is such a save or not;
    -- its own list (listing) is still made from what is really there.
    local resuming,listing=nil,false
    local function expected_mode()
        if listing then return nil end
        if resuming then return resuming end
        local request=k.nativeResume
        if type(request)=="table" and request.nuketown_own then return request.gt end
    end
    local function normalize(key,original)
        if save_getters[original] then return end
        local function normalized(dvar,...)
            if dvar==slot_key then
                local mode=expected_mode()
                if mode then return mode end
            end
            local value=original(dvar,...)
            if dvar==context_key or dvar==slot_key then
                local saved=identity(value)
                if saved then return saved.mode end
            end
            if dvar==file_key and value==SAVE_SLOT then return MAP end
            return value
        end
        save_getters[normalized]=original
        rawset(dvars,key,normalized)
    end
    -- The checkpoint records the raw tag. Kronos still validates and launches
    -- the original gametype through these two Lua metadata reads.
    normalize(get_key,get)
    local alias=rawget(dvars,"GetDvarString")
    if get_key~="GetDvarString" and type(alias)=="function" then normalize("GetDvarString",alias) end

    -- Up to 1.2 a Nuketown save was in Paradox Junction's file. Its identity is
    -- in kronos_bo6_var, which mp_bo6_store writes to picks.json every half
    -- second. "stock" marks a stock save on this map: it is written when the
    -- request starts, and put back if the save does not go through.
    local SAVE_ENTRY="nd_save"
    local pending
    local function restore_identity(previous)
        local value=previous or "stock"
        if saved_value(SAVE_ENTRY)~=value then save_value(SAVE_ENTRY,value) end
    end
    local function checkpoint_dispatch(original,value,...)
        -- CSM's dispatchSave wrapper calls our requestCheckpointSave hook.
        if pending then return original(...) end
        local previous=saved_value(SAVE_ENTRY)
        if previous~=value and not save_value(SAVE_ENTRY,value) then
            return k.saveError("The Nuketown save identity could not be prepared.")
        end
        pending={value=value,previous=previous,restore_drops=stage_drop_checkpoint(value)}
        local tracked=pending
        local result=pack(pcall(original,...))
        local checkpoint=rawget(G,"CSM_MAYHEM_P1")
        if pending==tracked then
            if type(checkpoint)=="table" and checkpoint.savePending then
                tracked.owner,tracked.request=checkpoint,checkpoint.savePending
            else
                pending=nil
                -- A native save without the checkpoint helper is kept when
                -- Kronos accepted it, as the Survival tag is.
                if not (k.savePending or (result[1] and result[2]==true)) then
                    restore_identity(previous)
                    if tracked.restore_drops then tracked.restore_drops() end
                end
            end
        end
        if not result[1] then error(result[2],0) end
        return unpack(result,2,result.n)
    end
    -- A Nuketown match: zm_nuked_drops_save.gsc does the saving part. Kronos'
    -- Cursed Survival save wants Paradox Junction's slot when it is asked, and a
    -- resumed match has ours; the script names ours again when the game saves,
    -- or soon after if Kronos refuses.
    local own_request=false
    local function own_dispatch(original,mode,...)
        if own_request then return original(...) end
        local ready=dvar_text(SAVE_READY)
        if ready~="1" then
            return k.saveError(ready=="0" and "Nuketown saves at the end of each round. Finish this round first."
                or "The Nuketown save could not be prepared. The match has not been ended.")
        end
        local moved=mode==CURSED_SURVIVAL and read(file_key)==SAVE_SLOT
        if moved then write_file_slot(MAP) end
        own_request=true
        local result=pack(pcall(original,...))
        own_request=false
        local accepted=result[1] and result[2]==true
        if moved and not accepted then write_file_slot(SAVE_SLOT) end
        if not result[1] then error(result[2],0) end
        if accepted then log("requested the Nuketown save, slot "..SAVE_SLOT) end
        return unpack(result,2,result.n)
    end
    local function tagged_dispatch(original)
        return function(...)
            if pending or own_request then return original(...) end
            if k.savePending or k.saveDispatch or dvar_text(ENGINE_MAP)~=MAP then return original(...) end
            local mode=dvar_text(ENGINE_MODE)
            if match_save_tag(mode) then return own_dispatch(original,mode,...) end
            -- Every start sets Paradox Junction's own slot. If ours is set here,
            -- it is not certain whose match this is: neither save may be
            -- written over.
            if read(file_key)==SAVE_SLOT then
                return k.saveError("The Paradox Junction save could not be prepared. The match has not been ended.")
            end
            if mode==CURSED_SURVIVAL or mode==SURVIVAL then return checkpoint_dispatch(original,"stock",...) end
            return original(...)
        end
    end
    hook(k,"dispatchSave",tagged_dispatch)
    if type((slot(k,"prepareSaveContext")))=="function" then
        hook(k,"prepareSaveContext",function(original)
            return function(map,asset,resume,...)
                local result=pack(original(map,asset,resume,...))
                if result[1]==true and map==MAP and not resume then
                    local launcher=rawget(G,"LUMEN_ZM_LOCAL_START")
                    local request=type(launcher)=="table" and rawget(launcher,"request")
                    add_squad_test_bots(request)
                end
                return unpack(result,1,result.n)
            end
        end)
    end
    local checkpoint_owner
    local function install_checkpoint_hooks()
        local csm=rawget(G,"CSM_MAYHEM_P1")
        if type(csm)~="table" or csm==checkpoint_owner or type(csm.requestCheckpointSave)~="function"
            or type(csm.pollSave)~="function" then return end
        -- CSM periodically wraps dispatchSave and can handle it before our
        -- wrapper. Its checkpoint request is the stable entry point.
        hook(csm,"requestCheckpointSave",tagged_dispatch)
        hook(csm,"pollSave",function(original)
            return function(...)
                local tracked=pending
                local result=pack(pcall(original,...))
                if tracked and tracked.owner==csm and csm.savePending~=tracked.request then
                    pending=nil
                    if not (result[1] and result[2]==true) then
                        restore_identity(tracked.previous)
                        if tracked.restore_drops then tracked.restore_drops() end
                    end
                end
                if not result[1] then error(result[2],0) end
                return unpack(result,2,result.n)
            end
        end)
        checkpoint_owner=csm
    end
    A.install_checkpoint_hooks=install_checkpoint_hooks
    install_checkpoint_hooks()

    -- The slot's tag, or for a stock-gametype save the recorded identity.
    -- Survival saves from before nd_save fall back to the drop checkpoint's
    -- owner (written with every Nuketown save).
    local function slot_tag()
        local tag=read(slot_key)
        if tag==CURSED_SURVIVAL or tag==SURVIVAL then
            local recorded=saved_value(SAVE_ENTRY)
            if recorded==nil and tag==SURVIVAL then
                recorded=(saved_value(DROP_SAVE) or ""):match("^([%w_]+):")
            end
            local saved=identity(recorded)
            if saved and saved.mode==tag then return recorded end
        end
        return tag
    end

    -- Our own row. Kronos checks a row's mode against Paradox Junction's file
    -- before it selects or starts it; ours always says what that check reads.
    local own_row
    local function own_save_row(tag)
        if own_row and own_row.own_tag==tag then return own_row end
        local launcher=rawget(G,"LUMEN_ZM_LOCAL_START")
        local resolve=type(launcher)=="table" and launcher.resolveSavedGame
        if type(resolve)~="function" then return nil end
        local saved=SAVE_IDENTITIES[tag]
        local ok,record=pcall(resolve,MAP,saved.mode)
        if not ok or type(record)~="table" then return nil end
        record=copy(record);record.label=saved.label
        own_row=setmetatable({map=MAP,record=record,label=TITLE.." - "..saved.label,own_save=SAVE_SLOT,own_tag=tag},{
            __index=function(_,key)
                if key~="gt" then return nil end
                local ok,value=pcall(rawget(dvars,get_key),slot_key)
                return ok and tostring(value) or saved.mode
            end})
        return own_row
    end
    local listed=setmetatable({},{__mode="k"})
    hook(k,"savedEntries",function(original)
        return function(...)
            listing=true
            local result=pack(pcall(original,...))
            listing=false
            if not result[1] then error(result[2],0) end
            local rows=result[2]
            local tag=slot_tag()
            local saved=identity(tag)
            local own_tag,_,_,own_text=own_save()
            local own=own_tag and type(rows)=="table" and in_frontend()==true and own_save_row(own_tag)
            local at=1
            for index,entry in ipairs(rows) do
                if entry.map==MAP then at=index+1 end
                -- A row with a save file of its own is not the shared save.
                if entry.map==MAP and entry.own_save==nil then
                    if saved and saved.mode==entry.gt then
                        local named=copy(entry)
                        named.label=TITLE.." - "..saved.label..(own and " (old save)" or "")
                        named.record=copy(entry.record)
                        named.record.label=saved.label
                        -- Artwork stays Kronos's stock Nuked art for this map.
                        entry=named
                        rows[index]=entry
                    end
                    listed[entry]=saved and tag or false
                end
            end
            if own then
                table.insert(rows,at,own)
                if not A.save_listed then
                    A.save_listed=true
                    -- Last in Kronos' list, which is cut from the front when full.
                    save_value(SAVE_SLOT,own_text)
                    log("the Nuketown save is listed as "..own.label)
                end
            end
            return rows
        end
    end)
    -- Pre-Nuked up to 1.1 renames every row of this map while it knows a save
    -- of its own. The menu gets ours back as it is.
    if type((slot(k,"prepareRetailSaves")))=="function" then
        hook(k,"prepareRetailSaves",function(original)
            return function(...)
                local list=k.savedEntries
                k.savedEntries=function(...)
                    local rows=list(...)
                    for index,entry in ipairs(rows) do
                        if entry.own_save==SAVE_SLOT and own_row then rows[index]=own_row end
                    end
                    return rows
                end
                local result=pack(pcall(original,...))
                k.savedEntries=list
                if not result[1] then error(result[2],0) end
                return unpack(result,2,result.n)
            end
        end)
    end
    -- When Kronos fills the list again it looks for the row that was selected
    -- by map and mode, which the saves of this map share.
    if type((slot(k,"selectRetailSave")))=="function" then
        local selected={}
        hook(k,"selectRetailSave",function(original)
            return function(controller,index,...)
                local screen=k.retailSaveHooks
                local rows=type(screen)=="table" and type(screen.rows)=="table" and screen.rows[controller]
                local row=type(rows)=="table" and rows[index]
                if row and row.map==MAP and screen.preparing and selected[controller]~=nil then
                    for other,entry in ipairs(rows) do
                        if entry.map==MAP and (entry.own_save or false)==selected[controller] then index=other;row=entry end
                    end
                end
                local result=pack(original(controller,index,...))
                if result[1]==true and row then
                    if row.map==MAP then selected[controller]=row.own_save or false else selected[controller]=nil end
                end
                return unpack(result,1,result.n)
            end
        end)
    end
    -- The same older Pre-Nuked adds its own location to the launch command of
    -- any saved match of this map. The command that starts is the one made here.
    if type((slot(k,"tickNativeResume")))=="function" then
        hook(k,"tickNativeResume",function(original)
            return function(request,...)
                if type(request)=="table" and request.nuketown_own and request.command~=request.nuketown_own then
                    log("launch command of the saved Nuketown match set again")
                    request.command,request.pre_nuked=request.nuketown_own,nil
                end
                return original(request,...)
            end
        end)
    end
    hook(k,"resumeEntry",function(original)
        return function(entry,...)
            if type(entry)~="table" or entry.map~=MAP then return original(entry,...) end
            local tag,saved
            local own=entry.own_save==SAVE_SLOT and entry.own_tag
            if own then
                if own_save()~=own then
                    return k.saveError("This saved-game entry changed. Open Continue Saved Game again.")
                end
                tag,saved=own,SAVE_IDENTITIES[own]
            elseif entry.own_save==nil then
                tag=slot_tag();saved=identity(tag)
                if (saved and (saved.mode~=entry.gt or listed[entry]~=tag))
                    or (not saved and listed[entry]) then
                    return k.saveError("The shared Paradox Junction save changed. Reopen Continue Saved Game.")
                end
            end
            if tag=="nuketown_mayhem" then
                local csm=rawget(G,"CSM_MAYHEM_P1")
                if type(csm)~="table" or type(csm.prepareNativeResume)~="function" then
                    return k.saveError("The Mr. Peeks Mayhem checkpoint helper is unavailable.")
                end
            end
            if own then
                entry={map=MAP,gt=saved.mode,record=entry.record,label=entry.label}
                resuming=saved.mode
            end
            local result=pack(pcall(original,entry,...))
            resuming=nil
            if not result[1] then error(result[2],0) end
            result=pack(unpack(result,2,result.n))
            local request=k.nativeResume
            if result[1]~=true or not request or request.map~=MAP or request.gt~=entry.gt then
                return unpack(result,1,result.n)
            end
            -- The launch command sets the flag as the map loads, for stock
            -- saves too, so a flag left from an earlier match cannot leak in.
            local prefix=type(request.command)=="string" and request.command:match("^(.-)xpartygo$")
            local flag=hashed_entry("nd_nuketown","1","0")
            if not prefix or not flag then
                k.cancelNativeResume(request,"The Nuketown saved launch command is unavailable.",true)
                return false
            end
            local enabled=saved and "1" or "0"
            if saved then
                local encoded=saved_value(own and SAVE_SLOT or DROP_SAVE)
                local owner,checkpoint,options=(encoded or ""):match("^([%w_]+):([^:]+):?(.*)$")
                if owner~=tag then checkpoint,options=nil,nil end
                checkpoint=drop_checkpoint(checkpoint) or "v1_0"
                if not options or not options:match("^[01][01]$") then
                    -- Saves from before the toggles were recorded use the
                    -- current Confirm Loadout preferences on their first load.
                    options=(toggle_on("drop_popup") and "1" or "0")..(toggle_on("gobblegums") and "1" or "0")
                end
                local popup=options:sub(1,1)
                local gums_disabled=options:sub(2,2)=="0" and "1" or "0"
                local popup_entry=hashed_entry("nd_drop_popup",popup,"1")
                if not popup_entry then
                    k.cancelNativeResume(request,"The Nuketown saved launch command is unavailable.",true)
                    return false
                end
                request.command=prefix.."set #x32adc89ffac1de1a6 future;set "..flag.console_key.." 1;set "
                    ..popup_entry.console_key.." "..popup..";set #x3294f374ff45e6632 "..gums_disabled..";xpartygo"
                local resume=hashed_entry("nd_drop_resume",checkpoint,"")
                if resume then
                    request.command=request.command:gsub("xpartygo$","set "..resume.console_key.." "..checkpoint..";xpartygo")
                end
                if own then
                    request.nuketown_own=request.command
                    -- The match reads the slot when it loads, so ours goes in now.
                    if not write_file_slot(SAVE_SLOT) then
                        k.cancelNativeResume(request,"The Nuketown saved launch command is unavailable.",true)
                        return false
                    end
                end
                request.nuketown=true
                set_dvar("nd_drop_popup",popup)
                log("resuming "..TITLE.." in "..saved.label..", slot "..(own and SAVE_SLOT or MAP))
            else
                request.command=prefix.."set "..flag.console_key.." 0;xpartygo"
            end
            -- The frontend copy only names the lobby card before the load.
            request.nuketown_flag={previous=dvar_text("nd_nuketown")=="1" and "1" or "0",value=enabled}
            local written=set_dvar("nd_nuketown",enabled)
            local readback=dvar_text("nd_nuketown")
            if not written or readback~=enabled then
                log("nd_nuketown frontend write did not read back ("..(readback or "unavailable")
                    .."); the launch command sets it")
            end
            return unpack(result,1,result.n)
        end
    end)
    hook(k,"cancelNativeResume",function(original)
        return function(request,...)
            local result=pack(original(request,...))
            local flag=type(request)=="table" and request.nuketown_flag
            if flag and k.nativeResume~=request and not request.loaded and dvar_text("nd_nuketown")==flag.value then
                set_dvar("nd_nuketown",flag.previous)
            end
            return unpack(result,1,result.n)
        end
    end)
    A.save_owner=k
end
A.install_save_hooks=install_save_hooks

-- The playlist start hook owns nd_nuketown. Loading Lua can run with no
-- request and InFrontend still true, so initialization only reads the flag.
if dvar_text("nd_nuketown")=="1" then log("Nuketown flag retained on Lua initialization") end

local K=rawget(G,"KRONOS")
if type(K)=="table" and type(K.onRequire)=="function" then
    K.onRequire(function()
        pcall(install_display_names)
        pcall(hook_map_names)
        pcall(hook_loadout_toggles)
        pcall(install_save_hooks)
        if not A.game_watcher then pcall(watch_game) end
        if not A.installed then try_install() end
    end)
end
local saved_ok,saved_error=pcall(install_save_hooks)
if not saved_ok then log("save hooks: "..tostring(saved_error)) end
if not try_install() then once("wait","waiting for the Kronos launcher") end
end
