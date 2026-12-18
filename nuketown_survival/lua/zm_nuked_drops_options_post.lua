-- Nuketown's Confirm Loadout switches (Drop HUD, GobbleGums) become
-- launcher settings when a Nuketown start is scheduled; the launcher
-- restores its own native settings afterwards.
do
    local poi_key="0x2adc89ffac1de1a6"
    local gums_key="0x294f374ff45e6632"

    -- toggles: {drop_popup=bool, gobblegums=bool}; a missing switch is on.
    local function prepare(request,toggles)
        local record=request and request.record
        if not record or request.resume or request.pre_nuked or record.pre_nuked
            or record.map~="zm_sat_mantis"
            or type(record.configuration)~="table" then return end
        if record.command~="zm_rb_survival" and record.asset~="zm_rb_r_mod_survival" then return end
        local poi=record.poi
        for _,entry in ipairs(record.configuration) do
            if entry.key==poi_key then poi=entry.value end
        end
        if poi~="future" then return end

        if type(toggles)~="table" then toggles={} end
        local popup_off=toggles.drop_popup==false
        local gums_off=toggles.gobblegums==false
        if not (popup_off or gums_off) then return end

        local overrides={}
        if popup_off then
            overrides.nd_drop_popup={key="nd_drop_popup",console_key="nd_drop_popup",
                kind="string",value="0",consumer_default="1",required=false}
        end
        if gums_off then
            -- Native machine and activation scripts both read this switch
            -- before they register any GobbleGum gameplay handlers.
            overrides[gums_key]={key=gums_key,console_key="#x3"..gums_key:sub(3),
                kind="int",value=1,consumer_default=0,required=false}
        end
        local configuration={}
        for _,entry in ipairs(record.configuration) do
            if not overrides[entry.key] then configuration[#configuration+1]=entry end
        end
        for _,key in ipairs({"nd_drop_popup",gums_key}) do
            if overrides[key] then configuration[#configuration+1]=overrides[key] end
        end
        local selected={}
        for key,value in pairs(record) do selected[key]=value end
        selected.configuration=configuration
        request.record=selected
    end

    -- The Nuketown row calls this for its own starts only; Nuked stays stock.
    rawset(_G,"NUKED_DROPS_OPTIONS",{prepare=prepare})
end
