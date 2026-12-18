do
    local clua,engine,lui=CLUA,Engine,LUI
    if not clua or not engine or not lui then return end

    local function member(owner,name)
        if owner==nil then return nil end
        local ok,value=pcall(function() return owner[name] end)
        if ok and value~=nil then return value end
        ok,value=pcall(function() return owner[clua.PushXHash(name)] end)
        if ok then return value end
    end
    local function call(owner,name,...)
        local f=member(owner,name)
        if type(f)~="function" then error("missing "..name,0) end
        return f(owner,...)
    end
    local function logger(prefix,limit)
        local lines=0
        return function(message)
            if lines>=limit then return end
            lines=lines+1
            local print=rawget(_G,"DebugPrint")
            if type(print)=="function" then pcall(print,"k1 nuked_drops "..prefix..": "..tostring(message)) end
        end
    end
    local function in_frontend()
        local f=member(engine,"InFrontend") or member(engine,"0x112586a3f4fb490e")
        if type(f)~="function" then return nil end
        local ok,value=pcall(f)
        if ok and type(value)=="boolean" then return value end
    end
    local function clock()
        -- Same millisecond clock used by Kronos and the native game UI.
        local f=member(engine,"0x06991337ae950f99")
        if type(f)~="function" then return nil end
        local ok,value=pcall(f)
        if ok and type(value)=="number" then return value end
    end
    local function dvar_text(name)
        local dvars=rawget(_G,"Dvar")
        local get=member(dvars,"0x254084d7ca2317bb") or member(dvars,"GetDvarString")
        if type(get)~="function" then return end
        local ok,value=pcall(function() return get(clua.PushXHashDvar(name)) end)
        if ok and type(value)=="string" then return value end
    end
    -- At boot the UI can load before the engine knows which mode is active.
    -- Only a previous, interrupted duck needs any work in the lobby.
    local frontend=in_frontend()
    if frontend==nil then return end
    local pending_restore
    if frontend then
        pending_restore=dvar_text("nd_volume_restore")
        if not pending_restore or not pending_restore:match("^%d+|%d+|[%d.]+|[%dx.,]+$") then
            return
        end
    else
        local map=dvar_text("mapname")
        if not map or map=="" then map=dvar_text("ui_mapname") end
        if map~="zm_sat_mantis" then return end
        -- Only the Nuketown row runs Nuked Drops; Nuked stays stock.
        if dvar_text("nd_nuketown")~="1" then return end
    end
    local function new_host(parent)
        local root=parent or member(lui,"GetRoot")()
        if not root then return end
        local host=member(member(lui,"UIElement"),"new")()
        pcall(call,host,"SetHandleMouse",false)
        pcall(call,host,"setFocusable",false)
        call(root,"addElement",host)
        return host
    end
    -- Runs step every period ms on host until step returns false.
    local function every(host,period,step,log)
        local function again()
            local timer=call(host,"Wait",period)
            timer.onComplete=function()
                local ok,more=pcall(step)
                if not ok then
                    log(tostring(more))
                    pcall(call,host,"close")
                elseif more then
                    again()
                else
                    pcall(call,host,"close")
                end
            end
        end
        again()
    end

    local channels={"SoundMusicVolume","SoundEffectsVolume","SoundVoiceVolume","SoundCinematicVolume"}
    local function engine_api(name,hex)
        local f=member(engine,name) or member(engine,"0x"..hex)
        if type(f)=="function" then return f end
        local hash=member(rawget(_G,"KRONOS"),"H")
        if type(hash)=="function" then return member(engine,hash(hex)) end
    end
    local get_profile,set_profile
    local function resolve_profile()
        get_profile=engine_api("GetProfileData","47b17d94988fd5d0")
        set_profile=engine_api("SetProfileData","19694388d6dac134")
        return get_profile and set_profile
    end
    local function read_volume(key,controller)
        local ok,value=pcall(get_profile,key,controller)
        value=ok and tonumber(value) or nil
        if value and value>=0 and value<=100 then return value end
    end
    local function set_dvar_text(name,value)
        local set=member(Dvar,"SetDvarString") or member(Dvar,"0x1e3cb005036e0c0f")
        return pcall(function() set(clua.PushXHashDvar(name),value) end)
    end
    local function profile_controller()
        local get=engine_api("GetFirstActiveController","145b054c920178e9")
        if type(get)~="function" then return 0 end
        local ok,c=pcall(get)
        if ok and type(c)=="number" and c>=0 then return c end
    end
    local function snapshot(token)
        local c=profile_controller()
        if not c or not resolve_profile() then return nil,"profile API unavailable" end
        local values={}
        local largest=read_volume("SoundMainVolume",c) or 0
        for i,key in ipairs(channels) do
            -- Keep the Effects slot for recovery of older four-slider snapshots.
            local v=key~="SoundEffectsVolume" and read_volume(key,c)
            values[i]=v and tostring(v) or "x"
            largest=math.max(largest,v or 0)
        end
        if largest==0 or table.concat(values,",")=="x,x,x,x" then return nil,"no readable active volume sliders" end
        local target=largest>1 and 5 or 0.05
        return table.concat({token,c,target,table.concat(values,",")},"|")
    end
    local function change_volume(packet,restore,log)
        local token,c,target,list=packet:match("^(%d+)|(%d+)|([%d.]+)|([%dx.,]+)$")
        c,target=tonumber(c),tonumber(target)
        if not token or c~=profile_controller() or (target~=0.05 and target~=5) then return false end
        local values={}
        for field in list:gmatch("[^,]+") do values[#values+1]=field end
        if #values~=#channels then return false end
        local complete=true
        local changed={}
        for i,key in ipairs(channels) do
            local original=tonumber(values[i])
            if original and original>target then
                local before=read_volume(key,c)
                local expected=restore and target or original
                local desired=restore and original or target
                if before==nil then
                    complete=false
                elseif math.abs(before-expected)<0.00001 then
                    local ok=pcall(set_profile,key,desired,c)
                    local after=read_volume(key,c)
                    changed[#changed+1]=key.."="..tostring(after)
                    if not ok or not after or math.abs(after-desired)>0.00001 then complete=false end
                end
            end
        end
        log((restore and "restore " or "duck ")..table.concat(changed,", "))
        return complete
    end
    local volume_log=logger("volume",36)
    local function recover(packet)
        if packet and packet~="" and resolve_profile() and change_volume(packet,true,volume_log) then
            set_dvar_text("nd_volume_restore","")
        end
    end
    if frontend then
        recover(pending_restore)
        return
    end

    local function loading_visible()
        local instance=member(member(lui,"LoadingScreenManager"),"0x862bc1029dcfe464")
        if type(instance)~="function" then return nil end
        local ok,manager=pcall(instance)
        if ok and manager then return member(manager,"_loadingScreen")~=nil end
    end

    -- Loading, missing values or an active world/HUD fade disqualify recovery.
    local function opening_state()
        if loading_visible()~=false then return "loading" end
        local manager=member(member(rawget(_G,"DataSources"),"alwaysLoaded"),"fadeManager")
        local function value(key)
            local source=member(manager,key)
            local get=member(source,"GetValue")
            if type(get)~="function" then return nil end
            local ok,v=pcall(get,source,0)
            if ok and type(v)=="number" then return v end
        end
        local total=value("totalFade")
        if not total then return "unavailable" end
        if total<=0.05 then return "visible",total end
        if total>=0.90 and (value("inGameFade") or 0)>=0.90 and
                (value("uiInGameFade") or 0)>=0.90 and value("worldFade")==0 and
                value("screenWorldFade")==0 and value("screenHudFade")==0 then
            return "dark",total,manager
        end
        local clearWorld=value("worldFade")==0 and value("screenWorldFade")==0 and value("screenHudFade")==0
        return "transition",total,manager,clearWorld,value("inGameFade"),value("uiInGameFade")
    end

    -- Never replace the HUD's aggregate functions. Only write once per attempt.
    local function clear_intro(manager,log,stale)
        local names=stale and {"totalFade"} or {"inGameFade","uiInGameFade"}
        local updates={}
        for _,name in ipairs(names) do
            local source=member(manager,name)
            local set=member(source,"SetValue")
            if type(set)~="function" then
                log("intro setter unavailable "..name)
                return
            end
            updates[#updates+1]={source=source,set=set,name=name}
        end
        for _,update in ipairs(updates) do
            local ok,result=pcall(update.set,update.source,0,0)
            if not ok or result==false then
                log("intro setter failed "..update.name)
                return
            end
        end
        log(stale and "stale total fade reset, waiting for visibility" or "intro clear requested, waiting for visibility")
        return true
    end

    -- A bare drop number means the server already owns playback.
    local function siren_signal()
        return dvar_text("nd_siren") or ""
    end
    local wake_siren
    local function siren_watcher()
        -- A reloaded UI script replaces the previous watcher.
        local previous=rawget(_G,"NUKED_DROPS_SIREN")
        if type(previous)=="table" then
            previous.dead=true
            if previous.detach then previous.detach() end
            if previous.halt then previous.halt() end
        end
        local state={}
        rawset(_G,"NUKED_DROPS_SIREN",state)
        local log=logger("siren",60)
        local TIMEOUT_MS=18000 -- 14 s of flight plus time for a delayed clear
        -- The merged ingame_br bank maps this alias to the 42 s air-raid
        -- loop. Own its handle until impact, even if the HUD gets rebuilt.
        local function stop_audio()
            if state.sound_id then pcall(state.stop_sound,state.sound_id) end
            state.sound_id,state.stop_sound,state.check_at=nil,nil,nil
        end
        local function request_audio(alias)
            local play=engine_api("PlaySound","1c4146ba76d0f982")
            local stop=engine_api("StopSound","5c738a7a46edbb34")
            if type(play)~="function" or type(stop)~="function" then
                log("missing sound controls")
                return
            end
            local ok,id=pcall(function() return play(KRONOS.H(alias)) end)
            if not ok or not id or id==0 or id==-1 then
                log(alias.." rejected "..tostring(id))
                return false
            end
            state.sound_id,state.stop_sound,state.alias=id,stop,alias
            state.check_at=state.ticks+5
            log(alias.." requested "..tostring(id))
            return true
        end
        local BR="affcabff57608db8"
        local STOCK="bd888bd5bb25d537"
        local function check_audio()
            if not state.check_at or state.ticks<state.check_at then return end
            state.check_at=nil
            local ok,playing=pcall(member(engine,"IsSoundPlaying"),state.sound_id)
            if not ok or type(playing)~="boolean" then
                log(state.alias.." playback unverified")
                return
            end
            log(state.alias.." playing "..tostring(playing))
            if not playing then
                local alias=state.alias
                stop_audio()
                if alias==BR then
                    request_audio(STOCK)
                elseif alias==STOCK then
                    -- On the first drop a request made before the siren is
                    -- available is dropped for good (0.2.219 waited 8 s on
                    -- one). Ask afresh each second until one starts.
                    state.waits=(state.waits or 0)+1
                    log(STOCK.." again "..state.waits.." at tick "..
                        tostring(state.ticks-(state.start_tick or 0)))
                    if request_audio(STOCK) then
                        state.check_at=state.ticks+10
                    end
                end
            end
        end
        local function halt()
            stop_audio()
            state.pending_mix=nil
            if state.volume_packet then
                recover(state.volume_packet)
                state.volume_packet=nil
            end
        end
        local function confirm_mix()
            local packet=state.pending_mix
            state.pending_mix=nil
            if dvar_text("nd_volume_restore")~=packet then
                volume_log("skipped mix, restore record unavailable")
                return
            end
            state.volume_packet=packet
            change_volume(packet,false,volume_log)
        end
        local function duck(token)
            if state.volume_packet then return end
            local pending=dvar_text("nd_volume_restore")
            if pending and pending~="" then recover(pending) end
            if (dvar_text("nd_volume_restore") or "")~="" then return end
            local packet,reason=snapshot(token)
            if packet then
                local c=profile_controller()
                volume_log("master "..tostring(read_volume("SoundMainVolume",c))..
                    " effects "..tostring(read_volume("SoundEffectsVolume",c)))
                if not set_dvar_text("nd_volume_restore",packet) then
                    volume_log("skipped mix, restore write failed")
                    return
                end
                -- Some clients publish the write on the next UI frame.
                state.pending_mix=packet
                if dvar_text("nd_volume_restore")==packet then confirm_mix() end
            else
                volume_log("skipped: "..tostring(reason))
            end
        end
        local function tick()
            if state.dead then return false end
            local current_frontend=in_frontend()
            if current_frontend==nil then
                if state.sound_id or state.volume_packet or state.pending_mix then halt() end
                return true
            end
            if current_frontend then
                halt()
                return false
            end
            local value=siren_signal()
            local token=value:match("^(%d+)")
            if not token then
                if state.token then halt() end
                state.token=nil
                return true
            end
            -- Count polls too. A missing or stopped clock must not leave
            -- the profile ducked for the rest of the match.
            local stamp=clock()
            state.ticks=(state.ticks or 0)+1
            local now=stamp or state.ticks*100
            if token~=state.token then
                halt()
                state.token,state.seen_at=token,now
                state.waits=0
                state.start_tick=state.ticks
                log("drop signal "..value)
                if value==token..":br" and request_audio(BR)==false then
                    request_audio(STOCK)
                end
                if stamp then
                    local ok,err=pcall(duck,token)
                    if not ok then volume_log("mix skipped "..tostring(err)) end
                end
                return true
            end
            if now-state.seen_at>=TIMEOUT_MS or (state.ticks-state.start_tick)*100>=TIMEOUT_MS then
                halt()
                return true
            end
            check_audio()
            if state.pending_mix then confirm_mix() end
            return true
        end
        -- Keep the original volume snapshot across HUD timer replacements.
        state.halt=halt
        local function detach()
            local host=state.host
            state.host=nil
            if host then pcall(call,host,"close") end
        end
        state.detach=detach
        local function poll()
            local ok,more=pcall(tick)
            if not ok then
                log("siren timer stopped "..tostring(more))
                halt()
                return false
            end
            return more
        end
        local function arm()
            local get=member(member(lui,"UIRoot"),"GetRootForControllerIndex")
            local host
            if type(get)=="function" then
                local ok,result=pcall(function() return new_host(get(0)) end)
                if ok then host=result end
            end
            host=host or new_host()
            if not host then return end
            local first=true
            local function schedule()
                local timer=call(host,"Wait",100)
                timer.onComplete=function()
                    if state.host~=host or state.dead then return end
                    if first then log("audio timer active") first=false end
                    if not poll() then detach() return end
                    local ok,why=pcall(schedule)
                    if not ok then
                        log("audio timer lost "..tostring(why))
                        detach()
                        halt()
                    end
                end
            end
            local ok,why=pcall(schedule)
            if not ok then
                pcall(call,host,"close")
                log("audio timer unavailable "..tostring(why))
                return
            end
            detach()
            state.host=host
        end
        wake_siren=function()
            if state.dead or in_frontend()~=false then return end
            -- Never start a sound from a widget alone. The server's token
            -- and phase decide whether this is a new cue or a duplicate.
            log("warning signal "..(dvar_text("nd_siren") or ""))
            arm()
            if state.host then poll() end
        end
        arm()
        log("watching")
    end

    -- Leave the existing HUD alone during Survival's fade. Only a confirmed
    -- start or an active drop needs the faster siren timer.
    local log=logger("startup",20)
    local pending_warning,gameplay_confirmed
    local function await_spawn()
        local host=new_host()
        if not host then return end
        rawset(_G,"NUKED_DROPS_PENDING",host)
        local request,sample,count,sent,first_at,dark_at,checking
        local cleared_at,stalled_at,stale_sample_at,reset_done
        local dark_sample,local_clear
        -- A failed setter or readback must not cause writes every second.
        local attempts={}
        local function report(phase)
            if (attempts[phase] or 0)>=3 then return false end
            attempts[phase]=(attempts[phase] or 0)+1
            local reply=phase..":"..request
            if set_dvar_text("nd_opening_clear",reply) and dvar_text("nd_opening_clear")==reply then
                return true
            end
            if attempts[phase]==3 then log("opening write failed "..phase) end
            return false
        end
        local ticks=0
        log("0.2.291 waiting for gameplay")
        local function tick()
            ticks=ticks+1
            if ticks==1 or ticks==5 or ticks==15 or ticks==30 then log("HUD timer tick "..ticks) end
            local front=in_frontend()
            if front==nil then
                sample,count,dark_at,cleared_at,stalled_at=nil,0,nil,nil,nil
                return true
            end
            if front then
                log("opening watcher stopped in frontend")
                rawset(_G,"NUKED_DROPS_PENDING",nil)
                return false
            end
            local signal=dvar_text("nd_opening_ready") or ""
            if signal:match("^%d+$") then
                if request~=signal then
                    request,sample,count,sent,dark_at=signal,nil,0,nil,nil
                    dark_sample,local_clear=nil,nil
                    checking=false
                    cleared_at,stalled_at,stale_sample_at,reset_done=nil,nil,nil,false
                    attempts={}
                    log("opening check received")
                end
                local kind,total,manager,clearWorld,game,ui=opening_state()
                local last=dvar_text("nd_opening_clear")
                local now=clock()
                if kind=="loading" and last=="" then
                    report("loading")
                end
                if not checking and not sent and kind~="unavailable" and kind~="loading" then
                    if last=="" or last=="loading:"..signal then
                        checking=report("checking")
                    else
                        checking=true
                        -- Resume an in-progress request without replacing the
                        -- server's acknowledgement on a HUD reload.
                        if last=="localclear:"..signal then
                            sent="dark"
                        elseif last=="fade:"..signal and kind=="dark" then
                            sent,dark_at="dark",now
                        elseif last=="fade:"..signal and kind=="transition" then
                            cleared_at=now
                        elseif (last=="reset:"..signal or last=="stalled:"..signal) and kind=="transition" then
                            stalled_at,stale_sample_at=now,now
                        end
                    end
                end
                local map=dvar_text("mapname")
                if not map or map=="" then map=dvar_text("ui_mapname") end
                local stale=kind=="transition" and clearWorld and total>=0.90 and
                    game==0 and ui==0 and map=="zm_sat_mantis" and now
                -- Current servers only observe dark replies. After a continuous
                -- black intro, clear its two local layers once. Never retry the
                -- server fade or release controls. Recheck the aggregate later.
                if local_clear then
                    local age=now and now-local_clear
                    if not stale or last~="localclear:"..signal or age<0 or age>3000 or now-stale_sample_at>1500 then
                        local_clear=nil
                    elseif age>=1750 then
                        local_clear=nil
                        clear_intro(manager,log,true)
                    else
                        stale_sample_at=now
                    end
                end
                if kind=="dark" and map=="zm_sat_mantis" and now and last=="dark:"..signal then
                    if not dark_sample or now-dark_sample>2000 or now<dark_sample then
                        dark_at=now
                    end
                    dark_sample=now
                    if dark_at and now-dark_at>=10000 and report("localclear") then
                        dark_at=nil
                        if clear_intro(manager,log) then local_clear,stale_sample_at=now,now end
                    end
                else
                    dark_sample=nil
                end
                -- Allow a delayed acknowledgement while samples stay fresh.
                -- A long timer gap is different from a slow server reply.
                if stalled_at and not reset_done then
                    local age=now and now-stalled_at
                    local gap=now and now-stale_sample_at
                    if not stale or gap<0 or gap>2000 or age>6000 or
                            (last~="stalled:"..signal and last~="reset:"..signal) then
                        log("reset cancelled "..kind.." age "..tostring(age).." gap "..tostring(gap))
                        stalled_at=nil
                    elseif age>=750 and last=="reset:"..signal then
                        reset_done=true
                        stalled_at=nil
                        clear_intro(manager,log,true)
                    else
                        stale_sample_at=now
                    end
                end
                if cleared_at then
                    local age=now and now-cleared_at
                    if not stale or age<0 or age>3000 or last~="fade:"..signal then
                        cleared_at=nil
                    elseif age>=750 then
                        if report("stalled") then
                            log("intro still stalled after local clear, game "..tostring(game).." ui "..tostring(ui))
                            stalled_at,stale_sample_at,cleared_at=now,now,nil
                        end
                    end
                end
                if kind~="dark" or not now then dark_at=nil end
                if sample~=kind then
                    sample,count,first_at=kind,0,now
                    log("screen "..kind.." fade "..tostring(total))
                end
                count=count+1
                local clear=kind=="visible" and count>=2
                local dark=kind=="dark" and count>=4 and first_at and now and now-first_at>=2500
                if (clear or dark) and sent~=kind and sent~="visible" then
                    if report(kind) then
                        sent=kind
                        if dark then dark_at=now end
                        log("host "..kind)
                    end
                end
                -- Allow three seconds for the native fade. Any intervening
                -- transition cancels this attempt for the rest of the intro.
                if dark_at and last=="fade:"..signal and now-dark_at>=3000 then
                    local age=now-dark_at
                    dark_at=nil
                    if age<=6000 and map=="zm_sat_mantis" and
                            dvar_text("nd_opening_clear")=="fade:"..signal then
                        if clear_intro(manager,log) then cleared_at=now end
                    end
                end
                return true
            end
            request=nil
            if signal~="play" and not siren_signal():match("^%d+") then return true end
            if loading_visible() then return true end
            rawset(_G,"NUKED_DROPS_PENDING",nil)
            log("gameplay confirmed")
            gameplay_confirmed=true
            -- The HUD can be built before the Survival mode is known.
            if pending_warning then
                local ok,why=pcall(pending_warning)
                pending_warning=nil
                if not ok then log("countdown text: "..tostring(why)) end
            end
            local ok,err=pcall(siren_watcher)
            if not ok then log("siren watcher: "..tostring(err)) end
            return false
        end

        -- A Wait animation can disappear during HUD creation. Use a second
        -- element for a bounded liveness check. Only the owner samples fades.
        local backup
        local function poll(owner)
            if rawget(_G,"NUKED_DROPS_PENDING")~=owner then return false end
            local more=tick()
            if not more and backup then
                pcall(call,backup,"close")
                backup=nil
            end
            return more
        end
        local scheduled,reason=pcall(every,host,1000,function() return poll(host) end,log)
        if not scheduled then log("initial HUD timer unavailable "..tostring(reason)) end
        if scheduled and (dvar_text("nd_opening_ready") or "")=="play" then return end
        local ok,err=pcall(function()
            local get=member(member(lui,"HudManager"),"GetInstance")
            local hud
            if type(get)=="function" then
                local found,instance=pcall(get)
                if found then hud=member(instance,"activeHud") end
            end
            if hud and type(member(hud,"addElement"))=="function" then
                backup=new_host(hud)
            else
                backup=new_host()
            end
            if not backup then return end
            local spare=backup
            local previous,checks=0,0
            local schedule
            local function check()
                if backup~=spare then return end
                checks=checks+1
                if rawget(_G,"NUKED_DROPS_PENDING")~=host or in_frontend()==true then
                    backup=nil
                    pcall(call,spare,"close")
                    return
                end
                if previous==ticks then
                    backup=nil
                    rawset(_G,"NUKED_DROPS_PENDING",spare)
                    pcall(call,host,"close")
                    -- Re-read the server phase like a HUD reload. Never reuse
                    -- samples from a dead timer or rearm a cancelled reset.
                    if (dark_at or cleared_at or stalled_at) and not reset_done then
                        checking,sent=false,nil
                    end
                    sample,count,dark_at,cleared_at,stalled_at=nil,0,nil,nil,nil
                    log("replacing stopped HUD timer at tick "..ticks)
                    every(spare,1000,function() return poll(spare) end,log)
                    return
                end
                if checks>=20 then
                    backup=nil
                    pcall(call,spare,"close")
                    return
                end
                previous=ticks
                schedule()
            end
            schedule=function()
                -- Detect a missing tick within four seconds so a replacement
                -- can still confirm visibility inside the server's release window.
                call(spare,"Wait",2000).onComplete=function()
                    local active,why=pcall(check)
                    if not active then
                        backup=nil
                        pcall(call,spare,"close")
                        log("HUD timer backup stopped "..tostring(why))
                    end
                end
            end
            schedule()
        end)
        if not ok then
            if backup then pcall(call,backup,"close") end
            backup=nil
            log("HUD timer backup unavailable "..tostring(err))
        end
    end
    -- Kronos builds a second gum-pack display inside the scoreboard. Both
    -- matching Lua crashes occurred during a rebuild of this menu. Keep
    -- the ordinary pack picker and equipped gums independent of both guards.
    local hud_ready=false
    local function guard_widgets()
        local builder=rawget(_G,"MenuBuilder")
        local kronos=rawget(_G,"KRONOS")
        if type(builder)~="table" or not kronos or type(kronos.H)~="function" then return end
        local key="BuildRegisteredType"
        if type(rawget(builder,key))~="function" then key=clua.PushXHash(key) end
        local build=rawget(builder,key)
        local blank=member(member(lui,"UIElement"),"new")
        if type(build)~="function" or type(blank)~="function" then return end
        if rawget(_G,"NUKED_DROPS_SCOREBOARD")==build then return end
        local tabs=tostring(kronos.H("b77b78aaf5b5d1d1"))
        local board=tostring(kronos.H("849e44d7e67e2975"))
        local pack=tostring(kronos.H("009a50d1c6985c32"))
        local warning=tostring(kronos.H("541e2b1af940882c")) -- NukeWarning
        local report=logger("scoreboard",8)
        local function active()
            if in_frontend()~=false then return false end
            local map=dvar_text("mapname")
            if not map or map=="" then map=dvar_text("ui_mapname") end
            if map~="zm_sat_mantis" or kronos.dvar("2adc89ffac1de1a6")~="future" then return false end
            if dvar_text("nd_nuketown")~="1" then return false end
            local mode=dvar_text("g_gametype")
            if not mode or mode=="" then mode=dvar_text("ui_gametype") end
            if mode and mode~="" then
                return mode=="zm_rb_survival" or mode=="zm_rb_r_mod_survival" or mode=="zm_rb_rh_mod"
            end
            -- Only the active Survival script issues an opening request.
            return (dvar_text("nd_opening_ready") or "")~=""
        end
        local dressed=setmetatable({},{__mode="k"})
        local stock_warning_art={
            "54de11f4c42572e5", "2ab612888528489a", "bbaa2bfa43737faa", "bbaa26fa4373772b",
            "0de7d15ea0168992", "ffeefef6e3b61c4d", "ea83833ab5e33c4e", "dddef50a7690a2c3",
            "965be025260dbf18", "0b389710d81366fc", "248f7f9f28f7b00a", "6d34835bd7a05166",
            "28931456764ce4bb", "9bcdae6976ca0e72", "84ce137dcec0f527", "84ce147dcec0f6da",
            "f489e08bab055fd3", "e2bbf4bd4245b05e"
        }
        local watch
        local function make_stopwatch()
            local register=rawget(_G,"RegisterMaterial")
            local new=member(member(lui,"UIImage"),"new")
            if type(new)~="function" or type(register)~="function"
                or type(clua.PushXHashAsset)~="function" then return end

            local materials={}
            for _,name in ipairs({"nd_stopwatch_face","nd_stopwatch_needle","nd_stopwatch_glass"}) do
                local material=register(clua.PushXHashAsset(name))
                if not material then return end
                materials[#materials+1]=material
            end

            local previous=rawget(_G,"NUKED_DROPS_STOPWATCH")
            if previous and previous.close then previous.close() end
            local holder=new_host()
            if not holder then return end

            -- Kronos BO3 HUD themes (Shadows of Evil, The Giant) never build
            -- the minimap and move the location name to the top left
            -- (24-624, 29-55 on the 1920x1080 HUD). Read the applied theme
            -- the way Kronos does and compare it with the registered ones.
            local function bo3_theme()
                local k=rawget(_G,"KRONOS")
                local themes=type(k)=="table" and type(k.hud)=="table" and k.hud.themes
                if type(themes)~="table" or #themes==0 or type(k.H)~="function" then return nil end
                local ok,id=pcall(function()
                    local editor=rawget(_G,"HUDEDITOR")
                    local use_options=type(editor)=="table" and editor[k.H("1765ff8e158f7308")]
                    if type(use_options)=="function" and not use_options() then
                        return engine[k.H("47b17d94988fd5d0")]("appliedhudthemeid_mp",0)
                    end
                    return rawget(_G,"OPTIONS")[k.H("08b03778e36f133d")](0,"appliedhudthemeid",false,true)
                end)
                if not ok then return nil end
                for _,theme in ipairs(themes) do
                    if theme.id==id then return theme end
                end
            end
            -- HUD layouts (Standard, Inverted, Classic, Portrait, Drone,
            -- Scout, Target Tracker, Central Command, Frontline) are a 1-based
            -- index in menu order. The HUD editor keeps the shown one, which
            -- follows the highlighted row while the Layouts tab is open, and
            -- saves the applied one as appliedhudlayoutindex.
            local function hud_layout()
                local k=rawget(_G,"KRONOS")
                if type(k)~="table" or type(k.H)~="function" then return nil end
                local editor=rawget(_G,"HUDEDITOR")
                local ctrl=type(editor)=="table" and tonumber(editor.controllerIndex) or 0
                local ok,index=pcall(function()
                    local models=type(editor)=="table" and editor[k.H("9de543933e6e703a")]
                    local shown=type(models)=="table" and models[k.H("da456d3d0c912500")]
                    if not shown then
                        local sources=rawget(_G,"_DataSources")
                        local hud=type(sources)=="table" and sources[k.H("3cffc2429205c95e")]
                        shown=hud and hud[k.H("206aff59bd40e772")]
                    end
                    return shown and shown:GetValue(ctrl)
                end)
                index=ok and tonumber(index) or nil
                if not index then
                    ok,index=pcall(function()
                        local use_options=type(editor)=="table" and editor[k.H("1765ff8e158f7308")]
                        if type(use_options)=="function" and not use_options() then
                            return engine[k.H("47b17d94988fd5d0")]("appliedhudlayoutindex_mp",ctrl)
                        end
                        return rawget(_G,"OPTIONS")[k.H("08b03778e36f133d")](ctrl,"appliedhudlayoutindex",false,true)
                    end)
                    index=ok and tonumber(index) or nil
                end
                if index and index>=1 then return math.floor(index) end
            end
            local placed
            local function place()
                -- LUI measures right and bottom anchors from the opposite edges.
                -- Pin both edges at each coordinate before applying the square offsets.
                local theme=bo3_theme()
                local layout=hud_layout()
                local left,top,size=0.024,0.282,158 -- under the stock minimap, 75% of 0.2.238
                local spot
                if theme then
                    left,top=24/1920,64/1080 -- top left, under the location
                    spot="top left ("..tostring(theme.name)..")"
                elseif layout==2 then
                    -- Inverted: the minimap moves top right. Mirror the
                    -- Standard spot under it.
                    left=1-0.024-size/1920
                    spot="under the minimap on the right (layout 2)"
                elseif layout and layout>2 then
                    -- The other layouts leave the top left corner to the
                    -- location name (down to y 54): sit just under it.
                    left,top=16/1920,58/1080
                    spot="top left corner (layout "..layout..")"
                else
                    spot="under the minimap"..(layout and " (layout "..layout..")" or "")
                end
                call(holder,"SetAnchorsAndPosition",left,1-left,top,1-top,0,size,0,size)
                if spot~=placed then
                    placed=spot
                    log("stopwatch "..spot)
                end
            end

            local ok,why=pcall(function()
                place()
                call(holder,"SetVisible",false)
                local hand
                for i,material in ipairs(materials) do
                    local layer=new()
                    call(holder,"addElement",layer)
                    call(layer,"setImage",material,0)
                    call(layer,"SetAnchorsAndPosition",0,0,0,0,0,0,0,0)
                    if i==2 then hand=layer end
                end
                call(hand,"SetZRotation",0,0)

                local flight_ms=14000
                local start_ms
                local closed=false
                -- The pause menu opens on top of the HUD root, where the watch
                -- lives. Count open menus the way Kronos does: more than
                -- during play means a menu is up. Hide the watch and hold
                -- the needle until it closes; a solo pause stops the drop.
                -- The HUD layout and theme menus keep the live HUD on screen,
                -- so the watch stays up there to show where it goes.
                -- HUDCustomizationMenu, HUDEditor, HUDEditorThemes and the
                -- Layouts, Themes and Detail tabs (game Lua registerType).
                -- In game the Layouts and Themes tabs are pages of the
                -- settings panel (GlobalPanelBase 82939243d08c3159) over the
                -- pause menu (MPPauseMenu da18c0b02e086c5d), so also look
                -- inside open menus for either tab.
                local hud_menus,hud_tabs={},{}
                local pause_menu
                local menu_log=logger("stopwatch",12)
                do
                    local k=rawget(_G,"KRONOS")
                    if type(k)=="table" and type(k.H)=="function" then
                        for _,hex in ipairs({"7595c8004dbd5654","31018d7b9b080247","850271e9d5102141",
                            "340f74f22750838d","d5da2ae2dba69a34","4008a5ef5ecf1112"}) do
                            local ok,h=pcall(k.H,hex)
                            if ok and h~=nil then hud_menus[tostring(h)]=true end
                        end
                        for _,hex in ipairs({"340f74f22750838d","d5da2ae2dba69a34","7595c8004dbd5654"}) do
                            local ok,h=pcall(k.H,hex)
                            if ok and h~=nil then hud_tabs[#hud_tabs+1]=h end
                        end
                        local ok,h=pcall(k.H,"da18c0b02e086c5d")
                        if ok and h~=nil then pause_menu=tostring(h) end
                    end
                end
                local function shows_hud_tab(menu)
                    local find=type(menu)=="table" or type(menu)=="userdata"
                    find=find and menu.getFirstDescendentById
                    if type(find)~="function" then return false end
                    for _,id in ipairs(hud_tabs) do
                        local ok,found=pcall(find,menu,id)
                        if ok and found then return true end
                    end
                    return false
                end
                local fewest,paused_at,paused_for
                -- Returns the number of open menus and whether a HUD menu is one.
                local function menus()
                    local get=member(engine,"0x3ee6f69fea944b13")
                    if type(get)~="function" then return nil end
                    local ok,n,hud,names=pcall(function()
                        local count,hud,names=0,false,{}
                        for _,info in ipairs(get().flowManager.menuInfoStack) do
                            if info.menu then
                                count=count+1
                                local name=tostring(info.name)
                                names[#names+1]=name
                                if hud_menus[name] then
                                    hud=true
                                elseif not hud and name~=pause_menu and shows_hud_tab(info.menu) then
                                    hud=true
                                end
                            end
                        end
                        return count,hud,table.concat(names,",")
                    end)
                    if ok then return n,hud,names end
                end
                local function stop()
                    start_ms,paused_at,paused_for,fewest=nil,nil,0,nil
                    call(holder,"SetVisible",false)
                end
                local function update()
                    if closed or not start_ms then return false end
                    local now=clock()
                    if not now or in_frontend()~=false then
                        stop()
                        return false
                    end
                    local open,hud_menu,names=menus()
                    if open and (not fewest or open<fewest) then fewest=open end
                    if open and fewest and open>fewest then
                        -- Any menu holds the needle (a solo pause stops the
                        -- drop). Only the HUD menus keep the watch on screen,
                        -- following theme changes live.
                        if not paused_at then
                            paused_at=now
                            if not hud_menu then menu_log("hidden for menus "..tostring(names)) end
                        end
                        if hud_menu then pcall(place) end
                        call(holder,"SetVisible",hud_menu==true)
                        return true
                    elseif paused_at then
                        paused_for=paused_for+(now-paused_at)
                        paused_at=nil
                        -- The HUD theme is changed from a menu, so the spot
                        -- may have changed while it was open.
                        pcall(place)
                        call(holder,"SetVisible",true)
                    end
                    if now-start_ms-paused_for>=flight_ms then
                        stop()
                        return false
                    end
                    local elapsed=math.max(0,now-start_ms-paused_for)
                    -- LUI rotates counterclockwise in screen coordinates.
                    call(hand,"SetZRotation",-(flight_ms-elapsed)*0.006,0)
                    return true
                end
                local function follow(_,event)
                    if closed then return end
                    if not event or tonumber(event.value)~=1 then
                        stop()
                        return
                    end
                    if start_ms or dvar_text("nd_drop_popup")=="0" then return end
                    start_ms=clock()
                    if not start_ms then return end
                    paused_at,paused_for,fewest=nil,0,menus()
                    -- The HUD theme can change between drops.
                    pcall(place)
                    call(holder,"SetVisible",true)
                    local flight=start_ms
                    local function arm()
                        local timer=call(holder,"Wait",50)
                        timer.onComplete=function()
                            if start_ms~=flight or closed then return end
                            local running,again=pcall(update)
                            if running and again then
                                local scheduled=pcall(arm)
                                if not scheduled then stop() end
                            elseif not running then
                                stop()
                                log("stopwatch timer: "..tostring(again))
                            end
                        end
                    end
                    if update() and not pcall(arm) then stop() end
                end
                call(holder,"registerOmnvarHandler","ui_nuke_countdown_active",follow)
                -- Preview: with the HUD Layouts/Themes menu open and no drop
                -- running, show the watch at full time in its spot for the
                -- chosen HUD. Checked four times a second.
                local previewing,seen=false,nil
                local function idle()
                    if closed then return end
                    if not start_ms then
                        local _,hud_menu,names=menus()
                        if names and names~=seen then
                            seen=names
                            menu_log("menus "..names..(hud_menu and " (HUD menu)" or ""))
                        end
                        if hud_menu and in_frontend()==false and dvar_text("nd_drop_popup")~="0" then
                            pcall(place)
                            call(hand,"SetZRotation",-flight_ms*0.006,0)
                            call(holder,"SetVisible",true)
                            previewing=true
                        elseif previewing then
                            previewing=false
                            call(holder,"SetVisible",false)
                        end
                    else
                        previewing=false
                    end
                    local timer=call(holder,"Wait",250)
                    timer.onComplete=function()
                        local ok,why=pcall(idle)
                        if not ok then log("stopwatch preview stopped: "..tostring(why)) end
                    end
                end
                local idle_ok,idle_why=pcall(idle)
                if not idle_ok then log("stopwatch preview unavailable: "..tostring(idle_why)) end
                watch={close=function()
                    closed=true
                    pcall(call,holder,"close")
                end}
                rawset(_G,"NUKED_DROPS_STOPWATCH",watch)
            end)
            if not ok then
                pcall(call,holder,"close")
                log("stopwatch unavailable: "..tostring(why))
            end
            return watch
        end
        local function dress_warning(widget)
            if dressed[widget] then return end
            local ok,result=pcall(function() return watch or make_stopwatch() end)
            if not ok then log("stopwatch unavailable: "..tostring(result)) end
            if not ok or not result then return end
            dressed[widget]=true
            for _,id in ipairs(stock_warning_art) do
                local element=widget[kronos.H(id)]
                if element then pcall(call,element,"SetVisible",false) end
            end
            local timer=widget[kronos.H("578248bb9b3925a8")]
            if timer then
                -- The native timer keeps formatting new digits during flight.
                if pcall(call,timer,"setText","",0) then timer.setText=function() end end
                pcall(call,timer,"SetVisible",false)
            end
            -- The stopwatch belongs to the HUD root. The entire stock warning
            -- can stay hidden while its countdown continues sending updates.
            pcall(call,widget,"SetVisible",false)
            pcall(call,widget,"SetAlpha",0,0)
            log("BO3 stopwatch attached to the drop countdown")
        end

        -- The name and message share a separate pixel-grid background.
        local function label_warning(widget)
            pending_warning=nil
            if not active() then
                if not gameplay_confirmed then
                    pending_warning=function() label_warning(widget) end
                end
                return
            end
            if wake_siren then
                local ok,why=pcall(wake_siren)
                if not ok then log("siren refresh: "..tostring(why)) end
            end
            local title=widget[kronos.H("9bcdae6976ca0e72")]
            local caption=widget[kronos.H("546401b5d2a8d2a4")] -- Message
            local name=widget[kronos.H("53157d0622a29d85")] -- Gamertag
            if caption then call(caption,"setText","",0) end
            if name then
                call(name,"setText","",0)
                -- ui_nuke_player_id writes the name again on later drops.
                -- Shadow just this label's setter, never the UIText class.
                name.setText=function() end
            end
            local backer=widget[kronos.H("8f3fc81dfceb7d35")] -- Backer
            if backer then
                -- Visibility survives alpha changes during the warning animation.
                if not pcall(call,backer,"SetVisible",false) then
                    call(backer,"SetAlpha",0)
                end
                log("native warning header hidden")
            end
            if title then
                call(title,"setText","",0)
                title.setText=function() end
            end
            dress_warning(widget)
        end
        local function after_warning(widget,...)
            local ok,why=pcall(label_warning,widget)
            if not ok then log("countdown text: "..tostring(why)) end
            return widget,...
        end
        -- The tab menu can be built before the scoreboard itself. During the
        -- opening handshake, keep the stock list when Kronos appends Objective.
        local function opening_tabs(manager,...)
            local previous=rawget(manager,"SetTabs")
            if type(previous)~="function" then return build(...) end
            local building=true
            local function stock_tabs(owner,list,...)
                local last=building and type(list)=="table" and list[#list]
                if type(last)=="table" and last.name=="OBJECTIVE" and
                   last.useTextWidthBasedSizing==true and last.disabled==false and
                   type(last.focusFunction)=="function" then
                    list[#list]=nil
                    report("opening with standard tabs")
                end
                return previous(owner,list,...)
            end
            local function restore(ok,...)
                building=false
                rawset(manager,"SetTabs",previous)
                if not ok then error((...),0) end
                return ...
            end
            rawset(manager,"SetTabs",stock_tabs)
            return restore(pcall(build,...))
        end
        local depth=0
        local function finish(ok,...)
            depth=depth-1
            if not ok then error((...),0) end
            return ...
        end
        local function guarded(...)
            local kind=...
            local id=tostring(kind)
            if id==warning then return after_warning(build(...)) end
            if not hud_ready then return build(...) end
            if depth>0 and id==pack then
                -- The caller positions and parents the result unconditionally.
                report("skipping extra gum panel")
                return blank()
            end
            if id==tabs and (dvar_text("nd_opening_ready") or ""):match("^%d+$") then
                local ok,enabled=pcall(active)
                local manager=member(lui,"TabManager")
                if ok and enabled and type(manager)=="table" then
                    return opening_tabs(manager,...)
                end
            end
            if id==board then
                local ok,enabled=pcall(active)
                if ok and enabled then
                    report("building scoreboard")
                    depth=depth+1
                    return finish(pcall(build,...))
                end
            end
            return build(...)
        end
        rawset(builder,key,guarded)
        rawset(_G,"NUKED_DROPS_SCOREBOARD",guarded)
    end
    local function begin()
        hud_ready=true
        local installed,why=pcall(guard_widgets)
        if not installed then log("widget guard unavailable "..tostring(why)) end
        local ok,err=pcall(await_spawn)
        if not ok then log("spawn wait: "..tostring(err)) end
    end

    -- Avoid adding elements to the loading UI. Chain the existing HUD builder
    -- once, preserving other themes and all return values, including nils.
    local function defer_to_hud()
        local manager=member(lui,"HudManager")
        if type(manager)~="table" then return false end
        local key="CreateHud"
        if type(rawget(manager,key))~="function" then key=clua.PushXHash(key) end
        local original=rawget(manager,key)
        if type(original)~="function" then return false end
        if rawget(_G,"NUKED_DROPS_HUD_WAIT")==original then return true end
        -- Live UI reloads may have missed the constructor.
        if loading_visible()==false then
            local get=member(manager,"GetInstance")
            if type(get)=="function" and member(get(),"activeHud") then return false end
            if (dvar_text("nd_opening_ready") or "")~="" or siren_signal():match("^%d+") then return false end
        end
        local wrapper
        local function after(...)
            if rawget(_G,"NUKED_DROPS_HUD_WAIT")==wrapper then
                rawset(_G,"NUKED_DROPS_HUD_WAIT",nil)
                local map=dvar_text("mapname")
                if not map or map=="" then map=dvar_text("ui_mapname") end
                if in_frontend()==false and map=="zm_sat_mantis" then begin() end
            end
            return ...
        end
        wrapper=function(...)
            if rawget(manager,key)==wrapper then rawset(manager,key,original) end
            return after(original(...))
        end
        rawset(manager,key,wrapper)
        rawset(_G,"NUKED_DROPS_HUD_WAIT",wrapper)
        log("0.2.291 waiting for gameplay HUD")
        return true
    end
    -- NukeWarningContainer builds its child inside CreateHud.
    pcall(guard_widgets)
    local ok,deferred=pcall(defer_to_hud)
    if not ok or not deferred then begin() end
end
