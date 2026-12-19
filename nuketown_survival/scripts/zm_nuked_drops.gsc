// Nuked Drops: Nuked Survival (Paradox Junction, ruined timeline) starts
// without perk machines, Wunderfizz, the Arsenal or Pack-a-Punch. The machines
// drop in random order every two rounds starting at round 2. Wunderfizz is
// disabled. Solo Quick Revive drops before the scheduled drops.
//
// Holding the machines back:
// - Perks: the perk system (namespace_34fc1661493f2405::function_9a3e81eb8357ad32)
//   asks a registered veto callback before it builds a machine. The marker is
//   added to level.var_2ad433898c7f6057 before that check, so a vetoed
//   machine can be built later by calling the same function on its marker.
// - Pack-a-Punch, Wunderfizz: their instance handlers run at the end of the
//   first frame and skip any marker whose variant list leaves out the
//   current variant. The two ruined-side markers get a list of their own
//   while the mod loads. Only Pack-a-Punch gets released in Nuked Survival.
// - Arsenal: the instance system (namespace_2bf8af33322ac10f) dispatches it
//   later, so its registered handler is swapped for one that keeps the
//   instance and calls the stock handler when the drop lands.
//
// Trinity Ave (the west street with the stock Pack-a-Punch and Wunderfizz)
// is sealed the way regular Paradox Junction seals it: the army truck stays
// at its blocking node with its collision on.
// Trinity Ave zones spawn no zombies, its Mystery Box site is
// left out, and anyone who gets past the truck is put back.
//
// Each drop takes a random free spot from all 16 landing locations.
//
// Results go to kronos/nuked_drops/runtime.json.
#using script_49e4a4c208f44b76;
#using script_4b576523c81e6ee3;
#using script_7b92812967b04687;
#using script_6fed2c217e2e21e7;
#using script_1eeb27472f818925;
#using script_4ccf8f7e270f2426;
#using script_4f24ca7a470a5fa8;
#using script_7bef99a2b184bfd5;
#using script_692b19b8e5f8f9e8;
#using script_4b675da9f6a1fd20;
#using script_292c039f763f4b94;
#using script_789c50e394f0bf40;
#using script_27623f7ac600060c;
#using scripts\common\callbacks;

autoexec register_nuked_drops()
{
    // The lobby selection can be available before the server map fields.
    // Confirm that selection with a Paradox Junction marker before hooking.
    if ( level.script != "zm_sat_mantis" && getdvar( "mapname" ) != "zm_sat_mantis" )
    {
        if ( getdvar( "ui_mapname", "" ) != "zm_sat_mantis" )
            return;

        pap = find_ruined_marker( "zm_sat_mantis_pap_instance", ( 53696.1, -33060.3, -131.418 ) );
        fizz = find_ruined_marker( "zm_sat_mantis_perk_machine_choice_instance", ( 53576.3, -31524.8, -124 ) );
        if ( !isdefined( pap ) && !isdefined( fizz ) )
        {
            note( "version", "1.2" );
            note( "status", "skipped_missing_map_markers" );
            save();
            return;
        }
    }

    // A known non-Survival start never installs the hooks.
    server_mode = getdvar( "g_gametype", "" );
    if ( server_mode != "" && !is_nuketown_survival_mode( server_mode ) )
        return;

    // Only the Nuketown row sets this; Nuked stays stock. The launcher
    // restores it to 0 before any other start.
    if ( getdvar( @"nd_nuketown", "0" ) != "1" )
    {
        note( "version", "1.2" );
        note( "status", "skipped_not_nuketown" );
        save();
        return;
    }

    setdvar( @"nd_opening_ready", "" );
    setdvar( @"nd_opening_clear", "" );
    // Register the client restore slot without erasing an interrupted mix.
    if ( getdvar( @"nd_volume_restore", "" ) == "" )
        setdvar( @"nd_volume_restore", "" );
    setdvar( @"nd_siren", "" );
    level.nd_state = "undecided";
    level.nd_items = [];
    level.nd_handlers = [];
    level.nd_dropped = 0;
    level.nd_drop_placements = "";
    level.nd_next_drop_round = 0;
    level.nd_spots = landing_spots();
    level.nd_spare_spots = spare_spots();
    level.nd_drop_popup = getdvar( @"nd_drop_popup", "1" ) != "0";
    gums_disabled = getdvarint( @"hash_294f374ff45e6632", 0 ) != 0;
    setdvar( @"nd_match_options", ( level.nd_drop_popup ? "1" : "0" ) + ( gums_disabled ? "0" : "1" ) );
    note( "version", "1.2" );
    note( "drop_interval_rounds", 2 );
    note( "drop_popup", level.nd_drop_popup );
    note( "gobblegums_disabled", gums_disabled );
    note( "status", "hooks_installing" );

    level callback::add( #"player_spawned", &on_player_spawned );
    // Pack-a-Punch and Wunderfizz spawn at the end of the first frame, so
    // their markers are held here, before any of that runs.
    hold_marker_services();
    level thread install_perk_veto();
    level thread wrap_service( "arsenal" );
    level thread restrict_tedd_locations();
    level thread relocate_nuketown_exfil();
    if ( istrue( drop_mode_selected() ) )
        level thread leave_out_sealed_box();
    level thread grab_truck_ents();
    level thread decide_mode();
}

// ---- Runtime log ----

function note( key, value )
{
    nengine_store_set( "nuked_drops", key, value );
}

function save()
{
    nengine_store_save( "nuked_drops", "runtime" );
}

// ---- Mode ----

function is_nuketown_survival_mode( mode )
{
    // Mayhem can run through Kronos's native Cursed Survival handoff.
    return mode == "zm_rb_survival" || mode == "zm_rb_r_mod_survival" || mode == "zm_rb_rh_mod";
}

function drop_mode_selected()
{
    mode = getdvar( "g_gametype", "" );
    if ( mode == "" )
        mode = getdvar( "ui_gametype", "" );
    if ( mode == "" )
        return undefined;
    // Pre-Nuked's own Survival start selects the intact timeline.
    if ( getdvar( @"hash_2adc89ffac1de1a6", "null" ) == "past" )
        return 0;
    return is_nuketown_survival_mode( mode );
}

function decide_mode()
{
    level endon( #"game_ended" );
    // The server dvars can arrive a few frames after the UI ones.
    selected = undefined;
    for ( frame = 0; frame < 120; frame++ )
    {
        selected = drop_mode_selected();
        if ( isdefined( selected ) && !selected )
            break;
        waitframe();
    }
    note( "gametype", getdvar( "g_gametype", "" ) );
    note( "poi", getdvar( @"hash_2adc89ffac1de1a6", "null" ) );
    if ( !istrue( selected ) )
    {
        level.nd_state = "off";
        note( "status", "off" );
        save();
        restore_box_sites();
        release_all_now();
        return;
    }

    // Keep the variant exclusion in place. Other modes already returned
    // through release_all_now() with their original markers intact.
    fizz = find_item( "fizz", "perk_machine_choice" );
    if ( isdefined( fizz ) )
    {
        remove_item( fizz );
        note( "hook_perk_machine_choice", "disabled" );
    }
    level.nd_state = "on";
    level thread close_sealed_zones();
    level thread restrict_lucky_egg_locations();
    if ( !isdefined( level.nd_boxes_checked ) )
        level thread leave_out_sealed_box();
    note( "status", "waiting_for_play" );
    level thread start_after_opening();
}

// Keep the native intro in charge. One request per living host, relative
// to the native fade rather than a second timer starting at 20 seconds.
function start_after_opening()
{
    level endon( #"game_ended" );
    while ( !isdefined( level.nd_first_spawn ) )
        wait 0.25;
    // Swap the Boxes while the screen is still black, so the past Boxes are
    // already standing when the player can see.
    level thread use_past_mystery_boxes();
    load_drop_checkpoint();
    level thread hold_truck_seal();
    prepare_landing_sites();
    if ( !level.nd_preview_all )
        level thread place_piles_during_intro();
    host = undefined;
    life = undefined;
    while ( !isdefined( level.nd_opening_gate ) )
    {
        elapsed = gettime() - level.nd_first_spawn;
        if ( !isdefined( level.nd_fade_ms ) && namespace_60b3bdcc70f79fc6::function_f0bb112fe637e41c( "zm_fade_from_black_start" ) )
        {
            level.nd_fade_ms = elapsed;
            note( "opening_fade_start_ms", elapsed );
        }
        player = level.players[ 0 ];
        if ( !isdefined( player ) || !isalive( player ) )
            host = undefined;
        else if ( elapsed >= 5000 && ( isdefined( level.nd_fade_ms ) ? elapsed - level.nd_fade_ms >= 3000 : elapsed >= 20000 ) )
        {
            if ( !isdefined( host ) || host != player || life != player.nd_spawn_id )
            {
                host = player;
                life = player.nd_spawn_id;
                host thread watch_opening();
            }
        }
        wait 0.25;
    }
    note( "opening_gate", level.nd_opening_gate );
    note( "play_start_ms", gettime() - level.nd_first_spawn );
    note( "status", "on" );
    save();
    level thread keep_out_of_trinity();
    level thread enable_sundergat_workbench();
    level thread raise_truck_door_cost();
    level thread run_drops();
    if ( !level.nd_preview_all )
    {
        wait 0.5;
        level thread load_drop_effects();
        wait 0.5;
    }
    // Arm local audio after the world has started, ahead of the first cue.
    setdvar( @"nd_opening_ready", "play" );
}

function prepare_landing_sites()
{
    load_landing_layout();
    level.nd_available_spots = [];
    foreach ( spot in level.nd_spots )
    {
        spot.save_id = level.nd_available_spots.size;
        level.nd_available_spots[ level.nd_available_spots.size ] = spot;
    }
    foreach ( spot in level.nd_spare_spots )
    {
        spot.save_id = level.nd_available_spots.size;
        level.nd_available_spots[ level.nd_available_spots.size ] = spot;
    }
    level thread cache_perk_clips();
    // Read once per match so a change cannot mix preview and scheduled drops.
    nengine_store_load( "nuked_drops_preview", "settings" );
    preview = nengine_store_get( "nuked_drops_preview", "spawn_all" );
    level.nd_preview_all = isdefined( preview ) && preview == "1";
    pap_first = nengine_store_get( "nuked_drops_preview", "pap_first" );
    level.nd_pap_first = isdefined( pap_first ) && pap_first == "1";
    note( "preview_all", level.nd_preview_all );
}

function place_piles_during_intro()
{
    level endon( #"game_ended" );
    // Wait until the native intro starts fading, with the opening gate as
    // a fallback on clients that never publish the fade flag.
    while ( !isdefined( level.nd_fade_ms ) && !isdefined( level.nd_opening_gate ) )
        wait 0.25;
    place_piles();
}

// Pre-Nuked routes the output back to its intake tray. Nuketown plays on
// the ruined side, so use the future bench as the intake here.
function enable_sundergat_workbench()
{
    level endon( #"game_ended" );
    note( "sundergat_workbench", "waiting_for_stock_benches" );
    if ( !isdefined( level.var_ebfb26f91bd45893 ) )
        level.var_ebfb26f91bd45893 = spawnstruct();
    quest = level.var_ebfb26f91bd45893;
    if ( !isdefined( quest.var_1e5d943acb8a2ef8 ) )
        quest.var_1e5d943acb8a2ef8 = spawnstruct();
    quest.var_1e5d943acb8a2ef8.var_b4aaed2635ae669d = 3;
    if ( !isdefined( quest.var_1e5d973acb8a3591 ) )
        namespace_779bcd4e2a6ac44b::init();
    benches = quest.var_1e5d973acb8a3591;

    namespace_60b3bdcc70f79fc6::function_36488e0e5a90d20f( "mantis_ww_quest_crafting_table_build_disabled" );
    wait 0.5;
    if ( !isdefined( benches.var_44fe5dbe9c95f756 ) && !isdefined( benches.var_26418a6c99f974fb ) )
        level thread namespace_779bcd4e2a6ac44b::function_165252cf8a713671( false, false );
    for ( attempt = 0; attempt < 100; attempt++ )
    {
        if ( set_sundergat_tray( benches ) )
            break;
        wait 0.1;
    }
    if ( attempt == 100 )
    {
        note( "sundergat_workbench", "stock_benches_unavailable" );
        save();
        return;
    }

    intake = benches.var_44fe5dbe9c95f756;
    note( "sundergat_workbench", "ready" );
    note( "sundergat_tray", intake.var_b9baf4c3d55af2ec.origin );
    save();
    level thread enable_blundergat_in_box();

    while ( true )
    {
        while ( !isdefined( benches.var_3c961b0682c21834 ) )
            wait 0.1;
        result = benches.var_3c961b0682c21834;
        wait 2;
        if ( isdefined( result ) )
        {
            intake setscriptablepartstate( "base", "open" );
            intake setscriptablepartstate( "effects", "idle" );
            result function_e203bba36cfb19d0();
            note( "sundergat_workbench", "pickup_ready" );
            save();
        }
        while ( isdefined( result ) )
            wait 0.1;
        intake setscriptablepartstate( "base", "close_slow" );
        note( "sundergat_workbench", "ready" );
        save();
    }
}

// The Sundergat truck door costs 5000 Essence on Nuketown.
function raise_truck_door_cost()
{
    level endon( #"game_ended" );
    // The truck uses the buyable debris registry, separate from zone doors.
    for ( attempt = 0; attempt < 80; attempt++ )
    {
        if ( isdefined( level.var_7cfb92ddbd4165 ) )
        {
            door = find_truck_purchase( level.var_7cfb92ddbd4165 );
            if ( isdefined( door ) )
            {
                // The same price feeds the prompt, full purchase and half payment.
                door.var_e2ea5c9302351a97 = 5000;
                note( "truck_door_origin", door.var_4cf63ec91b753a3c.var_78ed774afe1cc998 );
                note( "truck_door_cost", door.var_e2ea5c9302351a97 );
                save();
                return;
            }
        }
        wait 0.25;
    }
    note( "truck_door_cost", "no_unique_purchase" );
    if ( isdefined( level.var_7cfb92ddbd4165 ) )
        note( "truck_door_purchase_count", level.var_7cfb92ddbd4165.size );
    save();
}

function find_truck_purchase( purchases )
{
    // Three positions recorded by the player at the Sundergat truck.
    rear = ( 55970, -30828, -117 );
    intake = ( 55896, -31109, -135 );
    side = ( 55721, -30985, -130 );
    match = undefined;
    foreach ( door in purchases )
    {
        if ( !isdefined( door ) || !isdefined( door.var_e2ea5c9302351a97 )
            || door.var_e2ea5c9302351a97 != 2000 || istrue( door.var_6b6c1bfda2809bae ) )
            continue;
        purchase = door.var_4cf63ec91b753a3c;
        if ( !isdefined( purchase ) || !isdefined( purchase.var_af016fe8c1639ea8 ) || purchase.var_af016fe8c1639ea8 != door
            || istrue( purchase.var_df00f5fbf4a6d195 ) || !isdefined( purchase.var_78ed774afe1cc998 ) )
            continue;
        pos = purchase.var_78ed774afe1cc998;
        if ( distancesquared( pos, rear ) > 160 * 160 && distancesquared( pos, intake ) > 160 * 160
            && distancesquared( pos, side ) > 160 * 160 )
            continue;
        if ( isdefined( match ) && match != door )
            return undefined;
        match = door;
    }
    return match;
}

function set_sundergat_tray( benches )
{
    intake = benches.var_26418a6c99f974fb;
    outlet = benches.var_44fe5dbe9c95f756;
    if ( !isdefined( intake.var_b9baf4c3d55af2ec.origin ) || !isdefined( outlet.var_b9baf4c3d55af2ec.origin ) || intake == outlet )
        return false;
    tray = intake.var_b9baf4c3d55af2ec;
    // Check the linked tray is in the playable timeline before redirecting
    // either record. The intake and outlet still own separate weapon state.
    if ( tray.origin[ 0 ] < 52000 || tray.origin[ 0 ] > 66000 || in_trinity( tray.origin ) || in_truck_corridor( tray.origin ) )
        return false;
    benches.var_44fe5dbe9c95f756 = intake;
    benches.var_26418a6c99f974fb = outlet;
    outlet.var_b9baf4c3d55af2ec = tray;
    return true;
}

function enable_blundergat_in_box()
{
    level endon( #"game_ended" );
    item = %"hash_415cacfc80d21aab";
    for ( attempt = 0; attempt < 80; attempt++ )
    {
        entry = level.var_8d848b3dc37f33a9[ item ];
        if ( isdefined( entry ) && isdefined( level.var_8b6bf63f61fe01f9 ) )
        {
            if ( entry.var_58d2f0e3d978b425 < 3 )
                namespace_705d991e4db4f3c6::function_6c4ffb8218367c4b( item, 3 - entry.var_58d2f0e3d978b425 );
            namespace_705d991e4db4f3c6::function_2e49cd8681e36211( 0 );
            note( "blundergat_box_limit", entry.var_58d2f0e3d978b425 );
            save();
            return;
        }
        wait 0.25;
    }
    note( "blundergat_box_limit", "unavailable" );
    save();
}

// Only observe the native intro. Every saved match where the server answered
// a dark HUD report with a native fade retry and a HUD reset (0.2.112 to
// 0.2.150) ended stuck before play, frozen, overflowed or crashed. Matches
// that reported visible started within seconds. A visible reply or real
// input starts the drops; otherwise a timeout does, without touching the
// fade or the player's controls.
function watch_opening()
{
    level endon( #"game_ended" );
    self endon( #"death" );
    self endon( #"disconnect" );
    self endon( #"nd_new_life" );
    token = "" + ( randomint( 1000000000 ) + 1 );
    started = gettime();
    anchor = self.origin;
    self.nd_intro_view = self getplayerangles();
    setdvar( @"nd_opening_clear", "" );
    setdvar( @"nd_opening_ready", token );
    note( "idle_check_ms", started - level.nd_first_spawn );
    note( "idle_reply", "pending" );
    note( "intro_origin", anchor );
    note( "intro_view", self.nd_intro_view );
    save();
    dark = false;
    while ( !isdefined( level.nd_opening_gate ) && self == level.players[ 0 ] && isalive( self ) )
    {
        age = gettime() - started;
        elapsed = gettime() - level.nd_first_spawn;
        delta = self.origin - anchor;
        angles = self getplayerangles();
        moved = delta[ 0 ] * delta[ 0 ] + delta[ 1 ] * delta[ 1 ];
        turned = abs( angles[ 0 ] - self.nd_intro_view[ 0 ] ) > 5 || abs( angles[ 1 ] - self.nd_intro_view[ 1 ] ) > 5;
        if ( age >= 3000 && moved > 64 * 64 && turned )
        {
            level.nd_opening_gate = "movement_and_turn";
            return;
        }
        reply = getdvar( @"nd_opening_clear", "" );
        if ( reply == ( "visible:" + token ) )
        {
            note( "idle_reply", "visible" );
            note( "intro_visible_ms", elapsed );
            level.nd_opening_gate = "visible";
            return;
        }
        if ( !dark && reply == ( "dark:" + token ) )
        {
            // Record it and keep waiting for the native fade to finish.
            dark = true;
            note( "idle_reply", "dark" );
            note( "intro_dark_ms", elapsed );
            save();
        }
        if ( isdefined( level.nd_fade_ms ) ? elapsed - level.nd_fade_ms >= 45000 : age >= 45000 )
        {
            note( "intro_timeout_ms", elapsed );
            note( "intro_timeout_reply", reply );
            level.nd_opening_gate = "timeout";
            return;
        }
        wait 0.25;
    }
}

function load_drop_effects()
{
    level thread resolve_nuke_bundle();
    level thread load_streak_fx();
    level.nd_fx_trail = loadfxasset( "vfx_t10_core_strk_napalm_fire_ground_med_1" );
    // No PHD Flopper explosion (perk_pdh_explo) at landings: it carries the
    // PHD sound. Confirmed in game with 0.2.254.
    level.nd_fx_dust = loadfxasset( "vfx_jup_ob_gameplay_zm_rampage_inducer_despawn" );
}


function on_player_spawned()
{
    self notify( #"nd_new_life" );
    self.nd_spawn_id = ( self.nd_spawn_id ?? 0 ) + 1;
    self.nd_safe_origin = undefined;
    self.nd_before_truck = undefined;
    if ( !isdefined( level.nd_first_spawn ) )
        level.nd_first_spawn = gettime();
}

// ---- Held items ----

function new_item( kind, name, origin, angles )
{
    item = spawnstruct();
    item.kind = kind;
    item.name = name;
    item.origin = origin;
    item.angles = angles;
    level.nd_items[ level.nd_items.size ] = item;
    note( "held_count", level.nd_items.size );
    return item;
}

function find_item( kind, name )
{
    foreach ( item in level.nd_items )
    {
        if ( item.kind == kind && item.name == name )
            return item;
    }
    return undefined;
}

function remove_item( item )
{
    kept = [];
    foreach ( other in level.nd_items )
    {
        if ( other != item )
            kept[ kept.size ] = other;
    }
    level.nd_items = kept;
}

function held_perk( marker )
{
    foreach ( item in level.nd_items )
    {
        if ( item.kind == "perk" && item.marker == marker )
            return 1;
    }
    return 0;
}

function hold_perk( marker, instance )
{
    if ( held_perk( marker ) )
        return;
    name = marker.var_94650194e2160349;
    if ( !isdefined( name ) )
        name = "perk";
    item = new_item( "perk", name, marker.origin, marker.angles );
    item.marker = marker;
    item.instance = instance;
}

// ---- Perks ----

// Keep the veto registered until the first spawn, in case the callback
// table is rebuilt during load. Any earlier registration is chained.
function install_perk_veto()
{
    level endon( #"game_ended" );
    group = #"hash_c20ec67233d4d8df";
    name = #"hash_dce0d2ce4dd5c816";
    while ( !isdefined( level.nd_first_spawn ) && level.nd_state != "off" )
    {
        current = level.var_9e5c1a9e0a29d3ce[ group ][ name ];
        if ( !isdefined( current ) || current != &veto_perk_machine )
        {
            if ( isdefined( current ) )
                level.nd_previous_veto = current;
            namespace_60b3bdcc70f79fc6::function_de57f49b8df192cc( group, name, &veto_perk_machine );
            level.nd_veto_installs = ( level.nd_veto_installs ?? 0 ) + 1;
            note( "perk_veto_installs", level.nd_veto_installs );
        }
        waitframe();
    }
}

function veto_perk_machine( instance )
{
    if ( isdefined( level.nd_previous_veto ) && istrue( self [[ level.nd_previous_veto ]]( instance ) ) )
        return 1;
    if ( level.nd_state == "off" || isdefined( level.nd_releasing ) )
        return 0;
    if ( isdefined( level.nd_roster_ready ) )
        return 1;
    level.nd_perk_instance = instance;
    if ( self != level && isdefined( self.var_94650194e2160349 ) && isdefined( self.origin ) )
        hold_perk( self, instance );
    else
        level.nd_veto_without_marker = 1;
    return 1;
}

// When the veto runs without the marker as self, the vetoed markers are the
// registered perk markers that never got a machine.
function collect_vetoed_perks()
{
    if ( !isdefined( level.var_2ad433898c7f6057 ) )
        return;
    foreach ( marker in level.var_2ad433898c7f6057 )
    {
        if ( isdefined( marker.var_b69810c6c14b1634 ) || istrue( marker.var_646a6e83c12f8d37 ) )
            continue;
        hold_perk( marker, level.nd_perk_instance );
    }
}

// The map only chooses four of these machines alongside Quick Revive.
// Keep the selected markers and give every missing type its own marker.
// The stock builder registers each new marker and supplies its model,
// purchase trigger and perk settings when it lands.
function perk_roster()
{
    return [
        "specialty_quickrevive", "specialty_juggernog", "specialty_speedcola",
        "specialty_staminup", "specialty_deadshot", "specialty_phd_flopper",
        "specialty_elemental_pop", "specialty_death_perception", "specialty_vulture_aid",
        "specialty_d_mod", "specialty_m_mod", "specialty_w_mod", "specialty_y_mod", "specialty_z_mod"
    ];
}

function complete_perk_roster()
{
    held = level.nd_items;
    level.nd_items = [];
    foreach ( item in held )
    {
        if ( item.kind == "perk" && isdefined( find_item( "perk", item.name ) ) )
            continue;
        level.nd_items[ level.nd_items.size ] = item;
    }
    foreach ( name in perk_roster() )
    {
        if ( isdefined( find_item( "perk", name ) ) )
            continue;
        marker = spawnstruct();
        marker.var_94650194e2160349 = name;
        // move_item_to replaces both values before the builder runs.
        marker.origin = level.nd_spots[ 0 ].origin;
        marker.angles = level.nd_spots[ 0 ].angles;
        hold_perk( marker, level.nd_perk_instance );
    }
    level.nd_roster_ready = 1;
    note( "held_count", level.nd_items.size );
}

function release_perk( item )
{
    level.nd_releasing = item.marker;
    item.marker thread namespace_34fc1661493f2405::function_9a3e81eb8357ad32( item.instance );
    level.nd_releasing = undefined;
    level thread perk_arrival_sound( item );
}

// Keep the short stop-sound pass for entity-backed perk machines.
// The stock handler stores the machine on the marker before its first wait.
function perk_arrival_sound( item )
{
    if ( !isdefined( level.nd_perk_sounds ) )
        level.nd_perk_sounds = 0;
    level.nd_perk_sounds++;
    // The runtime log drops new keys past a limit: details for three perks.
    key = undefined;
    if ( level.nd_perk_sounds <= 3 )
        key = "perk_sound_" + level.nd_perk_sounds;
    machine = item.marker.var_b69810c6c14b1634;
    kind = "missing";
    if ( isdefined( machine ) && isent( machine ) )
    {
        kind = "entity";
        level thread silence_machine( machine );
    }
    else if ( isdefined( machine ) )
        kind = "scriptable";
    if ( isdefined( key ) )
        note( key + "_machine", kind );
}

function silence_machine( machine )
{
    for ( i = 0; i < 40; i++ )
    {
        if ( !isdefined( machine ) )
            return;
        machine stopsounds();
        wait 0.05;
    }
}

// The heavy metal door bash from the map's own bank (iw9_door_metal_heavy_2
// _bash_01-05): stock zm_sat_mantis code plays #"hash_aaa1119e29f964bc", so
// it is loaded, although soundexists says no (it also refused every other
// candidate, 0.2.253). Three at once, a little apart, for a loud landing.
function metal_impact( origin, drop_number )
{
    if ( drop_number <= 3 )
        note( "drop_" + drop_number + "_metal", "door_bash_x3" );
    offsets = [ ( 0, 0, 40 ), ( 24, 0, 40 ), ( -24, 0, 40 ) ];
    foreach ( offset in offsets )
    {
        source = spawn( "script_origin", origin + offset );
        if ( isdefined( source ) )
            source thread play_alias( #"hash_aaa1119e29f964bc" );
    }
}

// An unloaded alias is a script error; after the wait it ends only this
// thread (a thread runs inside its caller until its first wait).
function play_alias( alias )
{
    wait 0.05;
    if ( isdefined( self ) )
        self playsound( alias );
    wait 6;
    if ( isdefined( self ) )
        self delete();
}

// ---- Pack-a-Punch and Wunderfizz ----

// The ruined-side marker of an instance: map entity 2016 (Pack-a-Punch) or
// 840 (Wunderfizz). The intact side has no marker for either.
function find_ruined_marker( instance_name, near )
{
    markers = namespace_60b3bdcc70f79fc6::function_4129ebc30c6186ec( instance_name, "target" );
    foreach ( marker in markers )
    {
        if ( isdefined( marker.origin ) && distancesquared( marker.origin, near ) < 200 * 200 )
            return marker;
    }
    return undefined;
}

// The instance handlers skip a marker whose variant list leaves out the
// current variant (namespace_2bf8af33322ac10f::function_e0f0562adcd2c071).
// A list holding only a name no variant uses keeps the stock machine from
// being built until the marker is released.
function hold_marker_services()
{
    pap = find_ruined_marker( "zm_sat_mantis_pap_instance", ( 53696.1, -33060.3, -131.418 ) );
    if ( isdefined( pap ) )
    {
        pap.var_425493a02a4c27a0 = "nuked_drops_held";
        item = new_item( "pap", "pack_a_punch", pap.origin, pap.angles );
        item.marker = pap;
        item.clip_name = "pap_collision";
        item.clip_key = "script_noteworthy";
        item.clip_height = 61;
        item.clip_yaw = 45;
        note( "hook_pack_a_punch", "marker_held" );
    }
    else
        note( "hook_pack_a_punch", "marker_missing" );

    fizz = find_ruined_marker( "zm_sat_mantis_perk_machine_choice_instance", ( 53576.3, -31524.8, -124 ) );
    if ( isdefined( fizz ) )
    {
        fizz.var_425493a02a4c27a0 = "nuked_drops_held";
        item = new_item( "fizz", "perk_machine_choice", fizz.origin, fizz.angles );
        item.marker = fizz;
        item.clip_name = "perk_machine_choice_clip";
        item.clip_key = "targetname";
        item.clip_height = 56;
        item.clip_yaw = -45.89;
        note( "hook_perk_machine_choice", "marker_held" );
    }
    else
        note( "hook_perk_machine_choice", "marker_missing" );
}

function spawned_instances( type )
{
    spawned = level.var_6e01645e9a8a6a06.var_e5c33e2780f5d934[ type ];
    if ( !isdefined( spawned ) )
        return [];
    return spawned;
}

// Runs the stock handler again for each instance of the type. It builds the
// machine at the (moved) marker that it skipped at the start.
function rerun_handler( type )
{
    entry = level.var_6e01645e9a8a6a06.var_5841e60f2d6d5c6e[ type ];
    instances = spawned_instances( type );
    if ( !isdefined( entry ) || !isdefined( entry.var_4b9532a1edfb695e ) || instances.size == 0 )
        return 0;
    foreach ( instance in instances )
        level thread [[ entry.var_4b9532a1edfb695e ]]( instance );
    return 1;
}

// The machine's collision brush (map entity 3099 or 3143) goes with it.
function move_marker_clip( item, spot )
{
    clip = getent( item.clip_name, item.clip_key );
    if ( !isdefined( clip ) )
    {
        note( "clip_" + item.name, "missing" );
        return;
    }
    clip.origin = spot.origin + ( 0, 0, item.clip_height );
    clip.angles = ( 0, spot.angles[ 1 ] - item.clip_yaw, 0 );
    note( "clip_" + item.name, clip.origin );
}

function release_marker_service( item, spot )
{
    marker = item.marker;
    marker.var_425493a02a4c27a0 = undefined;
    if ( !isdefined( spot ) )
    {
        // Not Nuked Survival: put the marker back as the map has it. If the
        // stock handler has not run yet it now builds the machine itself.
        rerun_handler( item.name );
        note( "release_" + item.name, "restored" );
        return;
    }
    marker.origin = spot.origin;
    marker.angles = spot.angles;
    move_marker_clip( item, spot );
    if ( rerun_handler( item.name ) )
    {
        note( "release_" + item.name, "stock_handler" );
        return;
    }
    // No instance was recorded: build the machine directly.
    if ( item.kind == "pap" )
    {
        record = level.var_3df01ce9403c6868.var_8017a55ec0f64d22[ level.var_a76045f3136660f9 ];
        copy = structcopy( marker );
        copy.targetname = "nuked_drops_pap";
        copy.target = undefined;
        copy.var_dc6c7b2795de1a08 = undefined;
        copy.var_370acb837a3a86c3 = undefined;
        level.var_7619345e0810ba9b[ "targetname" ][ "nuked_drops_pap" ] = [ copy ];
        if ( isdefined( record ) )
        {
            record.var_db4885da79b211a8 = "nuked_drops_pap";
            namespace_5a5804f117f6c87b::function_5a62bcbbab318ca4();
            note( "release_" + item.name, "survival_record" );
        }
        else
        {
            copy thread namespace_167cc53cd3a6c3cc::function_168917014e423ee8();
            note( "release_" + item.name, "direct" );
        }
        return;
    }
    instance = spawnstruct();
    instance.var_8e311f58a49d15b4 = 1;
    instance.var_fe6d648dc993577d = #"hash_305523fec8a0505d";
    marker thread namespace_34fc1661493f2405::function_e3d3bfcc06c89350( instance );
    note( "release_" + item.name, "direct" );
}

// ---- Arsenal ----

function wrap_service( type )
{
    level endon( #"game_ended" );
    entry = undefined;
    for ( frame = 0; frame < 2400; frame++ )
    {
        if ( level.nd_state == "off" )
            return;
        if ( isdefined( level.var_6e01645e9a8a6a06.var_5841e60f2d6d5c6e[ type ] ) )
        {
            entry = level.var_6e01645e9a8a6a06.var_5841e60f2d6d5c6e[ type ];
            break;
        }
        waitframe();
    }
    if ( !isdefined( entry ) || !isdefined( entry.var_4b9532a1edfb695e ) )
    {
        note( "hook_" + type, "registry_missing" );
        return;
    }
    spawned = level.var_6e01645e9a8a6a06.var_e5c33e2780f5d934[ type ];
    if ( isdefined( spawned ) && spawned.size > 0 )
    {
        note( "hook_" + type, "already_spawned" );
        return;
    }
    level.nd_handlers[ type ] = entry.var_4b9532a1edfb695e;
    entry.var_4b9532a1edfb695e = &hold_service;
    note( "hook_" + type, "wrapped_at_frame_" + frame );
}

function service_item( type )
{
    item = find_item( "service", type );
    if ( isdefined( item ) )
        return item;
    // Ruined-timeline Arsenal marker (map entity 93).
    item = new_item( "service", type, ( 55533.7, -31640.2, -125.322 ), ( 0, 135.4, 0 ) );
    item.instances = [];
    return item;
}

function hold_service( instance )
{
    type = instance.var_f214405b79ea149f;
    if ( level.nd_state == "off" )
    {
        level thread [[ level.nd_handlers[ type ] ]]( instance );
        return;
    }
    item = service_item( type );
    item.instances[ item.instances.size ] = instance;
    note( "held_" + type, item.instances.size );
}

function release_service( item )
{
    foreach ( instance in item.instances )
        level thread [[ level.nd_handlers[ item.name ] ]]( instance );
}

// spot is undefined when the item is released where the map put it.
function release_item( item, spot )
{
    if ( isdefined( spot ) )
        level thread site_collision( spot, item.kind == "perk" );
    if ( item.kind == "pap" || item.kind == "fizz" )
    {
        release_marker_service( item, spot );
        return;
    }
    if ( isdefined( spot ) )
        move_item_to( item, spot );
    if ( item.kind == "perk" )
        release_perk( item );
    else
        release_service( item );
}

function release_all_now()
{
    items = level.nd_items;
    level.nd_items = [];
    foreach ( item in items )
        release_item( item, undefined );
}

// ---- Schedule ----

function current_round()
{
    if ( isdefined( level.var_6781718da4f78d1c.roundnumber ) )
        return level.var_6781718da4f78d1c.roundnumber;
    if ( isdefined( level.round_number ) )
        return level.round_number;
    return 0;
}

function item_names()
{
    names = "";
    foreach ( item in level.nd_items )
        names = names + ( names == "" ? "" : "," ) + item.name;
    return names;
}

// The frontend copies the live checkpoint into the saved slot's metadata on
// Save & Quit, and only passes it back on a native Continue Saved Game.
function load_drop_checkpoint()
{
    checkpoint = getdvar( @"nd_drop_resume", "" );
    load_token = getdvar( @"hash_89cdd504cc46b123", "" );
    if ( checkpoint != "" && load_token.size > 2 && getsubstr( load_token, 0, 2 ) == "1:" )
    {
        level.nd_drop_resume = checkpoint;
        if ( getdvarint( @"hash_294f374ff45e6632", 0 ) != 0 )
            level thread reset_resume_gobblegums();
    }
    setdvar( @"nd_drop_resume", "" );
    setdvar( @"nd_drop_state", level.nd_drop_resume ?? "v1_0" );
}

function reset_resume_gobblegums()
{
    // A native resume bypasses the normal launcher's setting restoration.
    level waittill( #"game_ended" );
    setdvar( @"hash_294f374ff45e6632", "0" );
}

// Checkpoint IDs follow this roster and the fixed-then-spare spot order.
// Keep both orders stable for v1 saves.
function checkpoint_items()
{
    names = perk_roster();
    names[ names.size ] = "pack_a_punch";
    names[ names.size ] = "arsenal";
    return names;
}

function record_landed_drop( item, spot )
{
    names = checkpoint_items();
    for ( index = 0; index < names.size; index++ )
    {
        if ( names[ index ] != item.name )
            continue;
        level.nd_drop_placements += "_" + index + "_" + spot.save_id;
        break;
    }
    publish_drop_checkpoint();
}

function publish_drop_checkpoint()
{
    setdvar( @"nd_drop_state", "v1_" + level.nd_next_drop_round + level.nd_drop_placements );
}

function restore_saved_drops()
{
    checkpoint = level.nd_drop_resume;
    if ( !isdefined( checkpoint ) || checkpoint == "" )
        return;
    fields = strtok( checkpoint, "_" );
    if ( fields.size < 2 || fields.size > 34 || fields.size % 2 != 0 || fields[ 0 ] != "v1" )
        return;
    names = checkpoint_items();
    spots = level.nd_available_spots;
    restored = 0;
    for ( i = 2; i < fields.size; i += 2 )
    {
        name = names[ int( fields[ i ] ) ];
        spot = spots[ int( fields[ i + 1 ] ) ];
        if ( !isdefined( name ) || !isdefined( spot ) )
            continue;
        kind = "perk";
        if ( name == "pack_a_punch" )
            kind = "pap";
        else if ( name == "arsenal" )
            kind = "service";
        item = find_item( kind, name );
        if ( !isdefined( item ) || !isdefined( take_spot( spot.name, true ) ) )
            continue;
        remove_item( item );
        remove_pile( spot.name );
        release_item( item, spot );
        record_landed_drop( item, spot );
        restored++;
    }
    level.nd_next_drop_round = int( fields[ 1 ] );
    publish_drop_checkpoint();
    note( "restored_drops", restored );
}

function run_drops()
{
    level endon( #"game_ended" );
    while ( !isdefined( level.nd_first_spawn ) )
        wait 0.25;
    // Let the services reach their handlers before counting what is held.
    wait 5;
    collect_vetoed_perks();
    complete_perk_roster();
    note( "held_at_start", item_names() );
    note( "veto_without_marker", istrue( level.nd_veto_without_marker ) );
    note( "players_at_start", level.players.size );

    restore_saved_drops();
    if ( level.nd_preview_all )
    {
        preview_machines();
        return;
    }

    if ( level.nd_pap_first )
        spawn_pap_for_mayhem_test();

    // BO2 solo rule: Quick Revive is the one perk you start with. It still
    // falls from the sky onto a random perk spot. The warning starts 45
    // seconds after spawning, clear of the opening (fade, controls, overlay
    // clear at about 15 seconds), where two client freezes happened.
    // At 30 s the siren was refused until about 38 s after spawn in every
    // match, even with no mod sound before it (0.2.218-0.2.226).
    if ( level.players.size <= 1 )
    {
        revive = find_item( "perk", "specialty_quickrevive" );
        if ( isdefined( revive ) )
        {
            remaining = 45000 - ( gettime() - level.nd_first_spawn );
            if ( remaining > 0 )
                wait ( remaining / 1000.0 );
            note( "solo_quick_revive_ms", gettime() - level.nd_first_spawn );
            remove_item( revive );
            drop_item( revive, level.nd_next_drop_round );
            note( "solo_quick_revive", level.nd_last_spot );
        }
    }
    save();

    target = level.nd_next_drop_round;
    if ( !target )
        target = current_round();
    if ( target < 2 )
        target = 2;
    while ( level.nd_items.size > 0 )
    {
        note( "next_drop_round", target );
        save();
        while ( current_round() < target )
            wait 1;
        wait 10;
        if ( level.nd_items.size == 0 )
            break;
        // Fast rounds can pass during the delay. Count from the round that
        // actually got the warning so the next drop does not catch up early.
        target = current_round() + 2;
        item = level.nd_items[ randomint( level.nd_items.size ) ];
        remove_item( item );
        drop_item( item, target );
    }
    note( "next_drop_round", "none" );
    note( "status", "all_dropped" );
    save();
}

function is_mr_peeks_mayhem()
{
    if ( getdvar( "g_gametype", "" ) == "zm_rb_rh_mod" || getdvar( "ui_gametype", "" ) == "zm_rb_rh_mod" )
        return true;

    // Kronos can keep the Cursed Survival gametype while running Mayhem.
    if ( getdvar( @"hash_7bc9dcdec9171781", "" ) == "zm_sat_mantis" )
        return getdvarint( @"hash_c275a6196ec42d5f", 0 ) == 1;

    load_token = getdvar( @"hash_89cdd504cc46b123", "" );
    return load_token != "" && getdvar( @"hash_c4b72492e1380ab4", "0" ) == "1"
        && getdvar( @"hash_62cbd2fb71a5f387", "0" ) == "1"
        && getdvar( @"hash_6277c0fb7148f4fc", "" ) == "zm_sat_mantis"
        && getdvar( @"hash_514a6ae7e5a1e22a", "" ) == load_token;
}

function spawn_pap_for_mayhem_test()
{
    if ( !is_mr_peeks_mayhem() )
        return;
    pap = find_item( "pap", "pack_a_punch" );
    if ( !isdefined( pap ) )
        return;
    // The Arsenal landing spot is outdoors, next to the Solo spawn.
    spot = take_spot( "arsenal_spot" );
    if ( !isdefined( spot ) )
        return;
    remove_item( pap );
    clear_landing( spot.origin );
    remove_pile( spot.name );
    release_item( pap, spot );
    record_landed_drop( pap, spot );
    nengine_store_set( "nuked_drops_preview", "pap_first", "0" );
    nengine_store_save( "nuked_drops_preview", "settings" );
    note( "pap_first_spot", spot.name );
    save();
}

// Use the real markers, clips and purchase triggers without scheduling
// flights, impacts or piles. Record the assignment for placement checks.
function preview_machines()
{
    items = level.nd_items;
    level.nd_items = [];
    count = 0;
    foreach ( item in items )
    {
        spot = take_spot();
        if ( !isdefined( spot ) )
        {
            note( "no_free_spot", item.name );
            break;
        }
        clear_landing( spot.origin );
        release_item( item, spot );
        note( "preview_" + spot.name, item.name );
        count++;
    }
    note( "preview_count", count );
    note( "next_drop_round", "none" );
    note( "status", count == 16 ? "preview_ready" : "preview_incomplete" );
    save();
}

// ---- The drop ----

function drop_item( item, next_round )
{
    level endon( #"game_ended" );
    spot = take_spot();
    if ( !isdefined( spot ) )
    {
        note( "no_free_spot", item.name );
        return;
    }
    level.nd_last_spot = spot.name;
    landing = spot.origin;
    drop_number = level.nd_dropped + 1;
    present_drop( cloud_start(), landing, 14.0, drop_number );

    setdvar( @"nd_siren", "" );
    note( "drop_" + drop_number + "_impact_ms", gettime() - level.nd_first_spawn );
    note( "drop_" + drop_number + "_siren_ui", "cleared" );
    clear_landing( landing );
    remove_pile( spot.name );
    impact = spawn( "script_model", landing );
    if ( isdefined( impact ) )
        impact setmodel( "tag_origin" );
    if ( isdefined( impact ) && isdefined( level.nd_fx_dust ) )
        playfxontag( level.nd_fx_dust, impact, "tag_origin" );
    earthquake( 0.6, 1.5, landing, 1500 );
    playrumbleonposition( "heavy_1s", landing );
    level thread nuke_impact_sound( drop_number );

    release_item( item, spot );
    level thread metal_impact( landing, drop_number );
    level thread landing_flames( landing, drop_number );
    level.nd_next_drop_round = next_round;
    record_landed_drop( item, spot );
    level.nd_dropped++;
    note( "dropped_count", level.nd_dropped );
    note( "drop_" + level.nd_dropped, item.name );
    note( "drop_" + level.nd_dropped + "_round", current_round() );
    note( "drop_" + level.nd_dropped + "_spot", spot.name );
    note( "drop_" + drop_number + "_stage", "released" );
    save();

    wait 6;
    if ( isdefined( impact ) )
        impact delete();
}

// Ground flames emit in world space. Start them only after the machine
// appears and stop the emitter separately from the six-second dust effect.
function landing_flames( landing, drop_number )
{
    if ( !isdefined( level.nd_fx_landing_fire ) )
        return;
    fire = spawn( "script_model", landing );
    if ( !isdefined( fire ) )
        return;
    fire setmodel( "tag_origin" );
    fire notsolid();
    fire thread cloud_effect( level.nd_fx_landing_fire, "drop_" + drop_number + "_landing_fire" );
    wait 0.65;
    if ( isdefined( fire ) )
        fire delete();
}

// Pass the clock and anchor directly. In 0.2.107 both values went missing
// in the warning loop's frame and the server cleared the cue immediately.
function present_drop( start, landing, flight, drop_number )
{
    note( "drop_" + drop_number + "_duration_ms", int( flight * 1000 ) );
    note( "drop_" + drop_number + "_streak_start", start );
    level thread nuke_siren( landing, drop_number, flight );
    if ( level.nd_drop_popup )
    {
        level thread nuke_countdown( flight, drop_number );
        level thread stopwatch_ticks( flight, drop_number );
    }
    level thread cloud_trail( start, landing, flight, drop_number );
    level thread nuke_warhead( landing, flight, drop_number );
    note( "drop_" + drop_number + "_stage", "in_flight" );
    save();
    wait flight;
}

// The Warzone nuke streak bundle, read once at match start as 0.2.79 did.
// Its projectile weapon is the falling warhead whose launch part is the siren.
function resolve_nuke_bundle()
{
    note( "nuke_bundle_lookup", "start" );
    bundle = undefined;
    if ( isdefined( level.streakglobals ) && isdefined( level.streakglobals.streakbundles ) &&
         isdefined( level.streakglobals.streakbundles[ "nuke" ] ) )
    {
        bundle = level.streakglobals.streakbundles[ "nuke" ];
        note( "nuke_bundle_lookup", "streak_registered" );
    }
    else
    {
        asset = getxhashasset( "killstreak:killstreak_nuke_sat_wz" );
        note( "nuke_bundle_lookup", isdefined( asset ) ? "asset_found" : "no_asset" );
        if ( isdefined( asset ) )
        {
            bundle = getscriptbundle( asset );
            note( "nuke_bundle_lookup", isdefined( bundle ) ? "warzone_bundle" : "no_bundle" );
        }
    }
    note( "nuke_bundle", isdefined( bundle ) ? 1 : 0 );
    if ( isdefined( bundle ) )
    {
        level.nd_nuke_bundle = bundle;
        level.nd_nuke_weapon = bundle.nukeprojectileweapon;
        note( "nuke_bundle_weapon", isdefined( bundle.nukeprojectileweapon ) ? 1 : 0 );
    }
    save();
}

// No match-start warm-up. 0.2.217-0.2.225 fired a warhead and played the
// siren once at match start; that siren runs about 42 s and only one can
// play, so the first drop's siren was refused until it ended.

// The client siren is refused until a nuke warhead has launched in the
// match: on the first drop it only played once the old mid-flight warhead
// fired, about 7 s in, at any match time (0.2.218-0.2.227). So each drop
// starts by launching one hidden warhead high over the spot and removing
// it after a second (0.2.228 fixed the siren; 0.2.229 dropped the visible
// mid-flight warhead; 0.2.230 stopped the early one igniting).
function nuke_warhead( landing, flight, drop_number )
{
    note( "drop_" + drop_number + "_warhead", "early_only" );
    level thread early_warhead( landing, drop_number );
}

// Own thread: a weapon error ends only this. New store keys are not saved
// past its limit, so reuse an old one.
function early_warhead( landing, drop_number )
{
    warm = fire_warhead( "nuke_multi_sat_mp", landing, 6000, 3.9 );
    note( "warhead_warmup_mp", "early_" + drop_number + ( isdefined( warm ) ? "_fired" : "_none" ) );
    save();
    if ( !isdefined( warm ) )
        return;
    // Players saw it climb with its smoke trail. hide() (0.2.229) kept the
    // siren from loading at all, so it stays drawn but never ignites:
    // without the launch state it is a small dark speck 6000 units up.
    wait 1;
    if ( isdefined( warm ) )
        warm delete();
}

function fire_warhead( weaponref, landing, height, fall )
{
    start = landing + ( 0, 0, height );
    gravity = ( 0, 0, -1 * getdvarfloat( @"bg_gravity", 800 ) );
    velocity = ( landing - 0.5 * gravity * ( fall * fall ) - start ) / fall;
    return magicgrenademanual( weaponref, start, velocity, fall );
}

// ---- The multiplayer nuke presentation ----

// The resident BR bank and the optional mp_gamemode_br bank use different
// aliases for the same recording. A server lookup cannot veto a local cue.
function nuke_siren( landing, drop_number, duration )
{
    key = "drop_" + drop_number + "_siren";
    note( key + "_ms", gettime() - level.nd_first_spawn );
    if ( level.players.size == 1 )
    {
        setdvar( @"nd_siren", "" + drop_number + ":br" );
        note( key, "br_local_requested" );
        // 0.2.79's still source at the spot, playing the bundle's siren.
        if ( isdefined( level.nd_nuke_bundle ) && isdefined( level.nd_nuke_bundle.nukesirensound ) )
        {
            site = spawn( "script_origin", landing + ( 0, 0, 64 ) );
            if ( isdefined( site ) )
            {
                site playsound( level.nd_nuke_bundle.nukesirensound );
                note( key + "_site", "played" );
                wait duration;
                if ( isdefined( site ) )
                    site delete();
            }
        }
        return;
    }

    // The HUD signal is local to the host. Use a shared source in co-op.
    setdvar( @"nd_siren", "" + drop_number );
    source = spawn( "script_origin", landing + ( 0, 0, 100 ) );
    if ( !isdefined( source ) )
    {
        note( key, "spawn_failed" );
        return;
    }
    if ( istrue( soundexists( "ks_nuke_siren" ) ) )
    {
        source playsound( #"ks_nuke_siren" );
        note( key, "stock_world_requested" );
    }
    else
    {
        source playsound( #"hash_affcabff57608db8" );
        note( key, "br_world_requested" );
    }
    wait duration;
    if ( isdefined( source ) )
        source delete();
}

// The stopwatch tick: the tiny dry scope click from the executions bank
// (ingame_shared_mp, loaded in Zombies), 5 variants picked at random.
// 0.2.236's countdown beep was disliked; 0.2.237's Geiger tick only
// exists in the Battle Royale bank and was silent. The second entry is
// the same alias by hash with the top bit set, in case the name form
// does not resolve.
function stopwatch_ticks( duration, drop_number )
{
    level endon( #"game_ended" );

    key = "drop_" + drop_number + "_stopwatch_audio";
    aliases = [ #"exec_gun_sn_scope_click", #"hash_a63e7adc3bc01183" ];
    labels = [ "scope_click", "scope_click_hash" ];
    alias = aliases[ 0 ];
    found = "scope_click_requested";
    for ( i = 0; i < aliases.size; i++ )
    {
        if ( istrue( soundexists( aliases[ i ] ) ) )
        {
            alias = aliases[ i ];
            found = labels[ i ];
            break;
        }
    }
    note( key, found );
    save();

    deadline = gettime() + int( duration * 1000 );
    while ( gettime() < deadline )
    {
        foreach ( listener in level.players )
        {
            if ( isdefined( listener ) && isalive( listener ) )
                listener playsoundtoplayer( alias, listener );
        }
        wait 1;
    }
}

// The Multiplayer nuke's HUD countdown, set the way Vega Menu sets it in
// Zombies. Its own thread: if Zombies doesn't register these omnvars, the
// error ends only this thread.
function nuke_countdown( traveltime, drop_number )
{
    key = "drop_" + drop_number + "_countdown";
    note( key, "start" );
    player = level.players[ 0 ];
    setomnvar( "ui_nuke_timer_type", 0 );
    setomnvar( "ui_nuke_countdown_active", 1 );
    if ( isdefined( player ) )
        setomnvar( "ui_nuke_player_id", player getentitynumber() );
    setomnvar( "ui_nuke_end_milliseconds", int( gettime() + traveltime * 1000 ) );
    note( key, "on" );
    wait traveltime;
    setomnvar( "ui_nuke_countdown_active", -1 );
    note( key, "done" );
}

function load_streak_fx()
{
    level.nd_fx_streak = loadfxasset( "vfx_sat_gameplay_zm_weapons_fld_wf_wild_fire_ball_trail" );
    note( "streak_fx", isdefined( level.nd_fx_streak ) ? "embers" : "fallback" );
    level.nd_fx_fireball = loadfxasset( "vfx_sat_core_strk_vtol_thruster_engine_boost" );
    note( "streak_core_fx", isdefined( level.nd_fx_fireball ) ? 1 : 0 );
    level.nd_fx_orange = loadfxasset( "vfx_sat_firefly_reward_amb_orange" );
    note( "streak_orange_fx", isdefined( level.nd_fx_orange ) ? 1 : 0 );
    level.nd_fx_front = loadfxasset( "vfx_t10_levels_zm_bloodstone_dragon_brazier_fireball" );
    note( "streak_front_fx", isdefined( level.nd_fx_front ) ? 1 : 0 );
    level.nd_fx_landing_fire = loadfxasset( "vfx_t10_core_strk_napalm_fire_ground_large_1" );
    note( "landing_fire_fx", isdefined( level.nd_fx_landing_fire ) ? 1 : 0 );
    // The contrail is a geo trail: one ribbon that stays attached to its tag.
    // The old roller drift smoke left swirl-shaped puffs in place near the
    // player, which read as separate rings that did not follow the fire.
    level.nd_fx_ribbon = loadfxasset( "vfx_sat_core_strk_vtol_contrail" );
    note( "streak_ribbon_fx", isdefined( level.nd_fx_ribbon ) ? 1 : 0 );
    save();
}

function cloud_start()
{
    // Upper-left opening in the cloud cap. From the bus roof at
    // (55872, -30966, 99) this is world yaw 87 and elevation 39 degrees.
    return ( 55985, -28950, 1740 );
}

// Both tags speed up on the same line, without changing heading.
function cloud_path( landing, flight, key )
{
    approach = self.origin + ( landing - self.origin ) * 0.63;
    self moveto( approach, flight * 0.885, flight * 0.84, 0 );
    self thread cloud_samples( flight, key );

    // One wait and an unconditional handoff. Diagnostic waits and clock
    // arithmetic must never gate the command that takes the tag to ground.
    wait ( flight * 0.885 );
    self moveto( landing, flight * 0.115, 0, 0 );
    note( key + "_finish_start", self.origin );
    note( key + "_finish_seconds", flight * 0.115 );
    wait ( flight * 0.0575 );
    note( key + "_finish_mid", self.origin );
}

function cloud_samples( flight, key )
{
    note( key + "_move_sent", 1 );
    wait ( flight * 0.25 );
    note( key + "_quarter", self.origin );
    wait ( flight * 0.5 );
    note( key + "_three_quarters", self.origin );
}

// Keep the original heading even as the viewer moves around the map.
function cloud_watch_view( landing, flight )
{
    for ( sample = 0; sample < 28; sample++ )
    {
        self cloud_view( landing );
        wait ( flight / 28.0 );
    }
}

function cloud_smoke( start, landing, flight, key )
{
    smoke = spawn( "script_model", start );
    if ( !isdefined( smoke ) )
    {
        note( key + "_smoke", "no_mover" );
        return;
    }
    smoke setmodel( "tag_origin" );
    smoke notsolid();
    smoke.angles = ( 0, 0, 0 );
    smoke thread cloud_path( landing, flight, key + "_smoke" );
    if ( isdefined( level.nd_fx_ribbon ) )
        smoke thread cloud_effect( level.nd_fx_ribbon, key + "_ribbon" );
    wait flight;
    if ( isdefined( smoke ) )
        smoke delete();
}

function cloud_trail( start, landing, flight, drop_number )
{
    note( "drop_" + drop_number + "_target", landing );
    key = "drop_" + drop_number + "_streak";
    visual = spawn( "script_model", start );
    if ( !isdefined( visual ) )
    {
        note( key, "no_mover" );
        save();
        return;
    }
    note( key, "created" );
    visual thread move_cloud_anchor( landing, flight, key );
    if ( isdefined( level.nd_fx_ribbon ) )
        level thread cloud_smoke( start, landing, flight, key );
    wait ( flight * 0.125 );
    if ( isdefined( visual ) )
    {
        note( key + "_early", visual.origin );
        note( key + "_early_angles", visual.angles );
    }
    wait ( flight * 0.375 );
    if ( isdefined( visual ) )
    {
        note( key + "_halfway", visual.origin );
        note( key + "_halfway_soft", isdefined( visual.nd_center ) ? 1 : 0 );
        if ( isdefined( visual.nd_center ) )
            note( key + "_center_position", visual.nd_center.origin );
        cross = visual.nd_cross;
        if ( isdefined( cross ) )
        {
            note( key + "_cross_position", cross.origin );
            note( key + "_cross_angles", cross.angles );
        }
        note( key + "_halfway_angles", visual.angles );
    }
    wait ( flight * 0.5 );
    if ( !isdefined( visual ) )
    {
        note( key, "mover_lost" );
        save();
        return;
    }
    last = visual.origin;
    note( key + "_end_angles", visual.angles );
    visual cloud_clear_flame();
    visual delete();
    note( key + "_end", last );
    if ( distancesquared( last, start ) < 100 * 100 )
        note( key, "stalled" );
    else if ( distancesquared( last, landing ) < 150 * 150 )
        note( key, "finished" );
    else
        note( key, "short_of_spot" );
    save();
}

function move_cloud_anchor( landing, flight, key )
{
    self setmodel( "tag_origin" );
    self setscale( 3.0 );
    self notsolid();
    self.angles = vectortoangles( landing - self.origin ) - ( 90, 0, 0 );
    self.nd_fire_key = key;
    self thread cloud_path( landing, flight, key );
    self thread cloud_watch_view( landing, flight );
    // Both exhaust sheets follow the mover for the entire flight.
    if ( isdefined( level.nd_fx_fireball ) )
    {
        self thread cloud_effect( level.nd_fx_fireball, key + "_core" );
        self.nd_cross = spawn( "script_model", self.origin );
        if ( isdefined( self.nd_cross ) )
            self.nd_cross thread cloud_cross( self, key );
    }
    if ( isdefined( level.nd_fx_streak ) )
        self thread cloud_effect( level.nd_fx_streak, key );
    else if ( !isdefined( level.nd_fx_fireball ) && isdefined( level.nd_fx_trail ) )
        self thread cloud_effect( level.nd_fx_trail, key );
}

function cloud_clear_flame()
{
    if ( isdefined( self.nd_cross ) )
        self.nd_cross delete();
    if ( isdefined( self.nd_center ) )
        self.nd_center delete();
}

// The shared effect uses player one's eye
// position. Separate switch thresholds keep small angle changes from flickering.
function cloud_view( destination )
{
    soft = 0;
    if ( isdefined( level.nd_fx_orange ) && level.players.size > 0 && isdefined( level.players[ 0 ] ) )
    {
        eye = level.players[ 0 ].origin + ( 0, 0, 60 );
        if ( distancesquared( eye, self.origin ) > 1 && distancesquared( destination, self.origin ) > 1 )
        {
            view = vectornormalize( eye - self.origin );
            travel = vectornormalize( destination - self.origin );
            facing = view[ 0 ] * travel[ 0 ] + view[ 1 ] * travel[ 1 ] + view[ 2 ] * travel[ 2 ];
            if ( facing >= 0.848 || ( isdefined( self.nd_soft ) && self.nd_soft && facing > 0.743 ) )
                soft = 1;
        }
    }
    self.nd_soft = soft;
    if ( !soft )
    {
        if ( isdefined( self.nd_center ) )
            self.nd_center delete();
        return;
    }
    if ( isdefined( self.nd_center ) )
        return;

    // Travel is local -Z. Recess the orange center inside the exhaust.
    center = spawn( "script_model", self.origin );
    if ( !isdefined( center ) )
        return;
    center setmodel( "tag_origin" );
    center setscale( 3.5 );
    center notsolid();
    center linkto( self, "tag_origin", ( 0, 0, 18 ), ( 0, 0, 0 ) );
    self.nd_center = center;
    key = self.nd_fire_key;
    center thread cloud_effect( level.nd_fx_orange, key + "_orange" );
    if ( isdefined( level.nd_fx_front ) )
        center thread cloud_effect( level.nd_fx_front, key + "_front" );
}

// The anchor travels along local -Z. Local yaw turns the second sheet
// around that axis without steering its exhaust away from the wake.
function cloud_cross( anchor, key )
{
    self setmodel( "tag_origin" );
    self setscale( 3.0 );
    self notsolid();
    self linkto( anchor, "tag_origin", ( 0, 0, -6 ), ( 0, 90, 0 ) );
    self thread cloud_effect( level.nd_fx_fireball, key + "_cross" );
}

function cloud_effect( fx, key )
{
    playfxontag( fx, self, "tag_origin" );
    note( key + "_ready", 1 );
}

function nuke_impact_sound( drop_number )
{
    key = "drop_" + drop_number + "_impact_sound";
    note( key, "start" );
    foreach ( player in level.players )
        player playsoundevent( %"sndevent_powerup_nuke" );
    note( key, "played" );
}

// Nobody ends up inside the machine.
function clear_landing( landing )
{
    foreach ( player in level.players )
    {
        if ( !isalive( player ) || distancesquared( player.origin, landing ) > 96 * 96 )
            continue;
        away = player.origin - landing;
        away = ( away[ 0 ], away[ 1 ], 0 );
        if ( lengthsquared( away ) < 1 )
            away = ( 1, 0, 0 );
        player setorigin( landing + vectornormalize( away ) * 128 + ( 0, 0, 8 ) );
    }
}

// ---- Landing spots (shuffled, as in BO2) ----

function make_spot( name, origin, yaw )
{
    spot = spawnstruct();
    spot.name = name;
    spot.origin = origin;
    spot.angles = ( 0, yaw, 0 );
    return spot;
}

// The stock ruined-side perk spots: Quick Revive, the four
// perk_machine_random groups, and the Arsenal.
function landing_spots()
{
    spots = [];
    spots[ spots.size ] = make_spot( "quick_revive_spot", ( 55518, -30970, -133.5 ), 59.7369 );
    spots[ spots.size ] = make_spot( "house2_upstairs", ( 56324.8, -31532, 15.0188 ), -75.3 );
    spots[ spots.size ] = make_spot( "house1_backyard", ( 54499.2, -29665, -125.254 ), -63.8 );
    spots[ spots.size ] = make_spot( "house1_upstairs", ( 55168, -30407.5, 15 ), 24 );
    spots[ spots.size ] = make_spot( "house2_backyard", ( 57082, -32530, -123.812 ), 99 );
    spots[ spots.size ] = make_spot( "arsenal_spot", ( 55533.7, -31640.2, -125.322 ), 135.4 );
    return spots;
}

// The two translated ground-floor spots and the eight playtested spots.
// Use the saved layout's names and order so fresh installs match playtests.
function spare_spots()
{
    spots = [];
    spots[ spots.size ] = make_spot( "house1_downstairs", ( 55337.6, -30315.3, -121 ), -67.404 );
    spots[ spots.size ] = make_spot( "house2_downstairs", ( 56325, -31485.5, -121 ), -119 );
    spots[ spots.size ] = make_spot( "custom_1", ( 55779, -30194, -124 ), -96 );
    spots[ spots.size ] = make_spot( "custom_2", ( 55974, -30571, -125 ), 157 );
    spots[ spots.size ] = make_spot( "custom_3", ( 56896.5, -31756.1, -124 ), 63 );
    spots[ spots.size ] = make_spot( "custom_4", ( 56061.2, -31674.4, 15 ), 151 );
    spots[ spots.size ] = make_spot( "custom_5", ( 54930, -30602, -121 ), 66 );
    spots[ spots.size ] = make_spot( "custom_6", ( 54192.5, -29576, -120 ), -12 );
    spots[ spots.size ] = make_spot( "custom_7", ( 55186.4, -29221.3, -118 ), -115 );
    spots[ spots.size ] = make_spot( "custom_8", ( 55814, -31815, -127 ), 6 );
    return spots;
}

// Slots 1-8 correspond to spare indices 2-9. Validate the complete saved
// layout before applying it to the landing spots.
function valid_landing_position( pos, index )
{
    if ( pos[ 0 ] < 52000 || pos[ 0 ] > 60000 || pos[ 1 ] < -34500 || pos[ 1 ] > -27500 || in_trinity( pos ) )
        return 0;
    foreach ( fixed in level.nd_fixed_layout )
        if ( distancesquared( pos, fixed.origin ) < 128 * 128 )
            return 0;
    for ( i = 0; i < level.nd_next_layout.size; i++ )
        if ( i != index && distancesquared( pos, level.nd_next_layout[ i ].origin ) < 128 * 128 )
            return 0;
    return 1;
}

function load_landing_layout()
{
    level.nd_fixed_layout = landing_spots();
    level.nd_next_layout = spare_spots();
    nengine_store_load( "nuked_drops_layout", "spots" );
    count = 0;
    for ( slot = 1; slot <= 8; slot++ )
    {
        index = slot + 1;
        raw = nengine_store_get( "nuked_drops_layout", "slot_" + slot );
        if ( isdefined( raw ) && isstring( raw ) && raw != "" )
        {
            parts = strtok( raw, "," );
            if ( parts.size == 4 )
            {
                pos = ( int( parts[ 0 ] ) / 10.0, int( parts[ 1 ] ) / 10.0, int( parts[ 2 ] ) / 10.0 );
                level.nd_next_layout[ index ] = make_spot( "custom_" + slot, pos, int( parts[ 3 ] ) );
                count++;
            }
        }
    }
    // Validate the completed layout so a previous slot can occupy a
    // later slot's vacated default. Never apply half a conflicting layout.
    for ( index = 2; index < level.nd_next_layout.size; index++ )
    {
        if ( !valid_landing_position( level.nd_next_layout[ index ].origin, index ) )
        {
            level.nd_next_layout = spare_spots();
            note( "invalid_layout_slot", index - 1 );
            note( "custom_spots", 0 );
            return;
        }
    }
    for ( index = 2; index < level.nd_next_layout.size; index++ )
        level.nd_spare_spots[ index ] = level.nd_next_layout[ index ];
    note( "custom_spots", count );
}

// ---- Junk piles on the empty spots (BO2 Nuketown) ----
// In BO2 every spot a perk can land on holds a stack of old trunks with a
// bucket on top until its machine falls there. These are the map's own
// props. The contact faces follow the individual trunks, including their yaw.
// All offsets are (forward, left, up) from the spot.

// All six fixed locations remain in use. Keep the map's brushes there.
// Only the two downstairs and eight layout slots need additional collision.
function cache_perk_clips()
{
    level.nd_extra_sites = [];
    level.nd_site_clips = [];
    level.nd_perk_source = spawnstruct();
    level.nd_perk_source.width = 0;
    foreach ( spot in level.nd_spare_spots )
        level.nd_extra_sites[ spot.name ] = 1;

    clips = getentarray( "interactable_clip", "targetname" );
    note( "perk_interactable_count", clips.size );
    foreach ( clip in clips )
    {
        foreach ( site in level.nd_fixed_layout )
            if ( site.name != "arsenal_spot" )
                consider_perk_clip( clip, site, true );
        foreach ( spot in level.nd_spare_spots )
            if ( isdefined( clip ) && clip.classname == "script_brushmodel" && distance2dsquared( clip.origin, spot.origin ) < 16 * 16 &&
                 abs( clip.origin[ 2 ] - spot.origin[ 2 ] - 48 ) < 32 )
            {
                level.nd_extra_sites[ spot.name ] = 0;
                note( "site_clip_" + spot.name, "existing" );
            }
    }

    foreach ( item in level.nd_items )
    {
        if ( item.kind != "perk" || !isdefined( item.marker.target2 ) || !isstring( item.marker.target2 ) || item.marker.target2 == "" )
            continue;
        foreach ( clip in getentarray( item.marker.target2, "targetname" ) )
            consider_perk_clip( clip, item, true );
    }

    // Some map brushes have lost their targetname by the time play starts.
    // For unnamed candidates require a measured machine tightly on its marker.
    if ( !isdefined( level.nd_perk_source.brush ) )
    {
        foreach ( clip in getentarray( "script_brushmodel", "classname" ) )
        {
            if ( !isdefined( clip ) || ( isdefined( clip.targetname ) && clip.targetname != "" ) )
                continue;
            foreach ( site in level.nd_fixed_layout )
                if ( site.name != "arsenal_spot" )
                    consider_perk_clip( clip, site, false );
        }
    }
    if ( isdefined( level.nd_perk_source.brush ) )
    {
        note( "perk_clip_source", level.nd_perk_source.source );
        note( "perk_clip_width", level.nd_perk_source.width );
        note( "perk_clip_origin", level.nd_perk_source.brush.origin );
    }
    else
        note( "perk_clip_source", "unavailable" );
}

function consider_perk_clip( clip, site, named )
{
    if ( !isdefined( clip ) || clip.classname != "script_brushmodel" || !isdefined( clip.angles ) ||
         !isdefined( site.origin ) || !isdefined( site.angles ) || site.origin[ 0 ] > 66000 ||
         distancesquared( clip.origin, site.origin ) > 100 * 100 )
        return;
    mid = clip getboundsmidpoint();
    half = clip getboundshalfsize();
    if ( !isdefined( mid ) || !isdefined( half ) || half[ 2 ] <= 0 )
    {
        // A named brush with its pivot directly over a stock perk can
        // still be used if the engine did not report physical bounds.
        if ( !named || distance2dsquared( clip.origin, site.origin ) > 12 * 12 ||
             abs( clip.origin[ 2 ] - site.origin[ 2 ] - 48 ) > 24 )
            return;
        width = 0;
    }
    else
    {
        if ( half[ 0 ] < 6 || half[ 1 ] < 6 || half[ 0 ] > 36 || half[ 1 ] > 36 ||
             half[ 2 ] < 24 || half[ 2 ] > 80 || abs( mid[ 2 ] - half[ 2 ] - site.origin[ 2 ] ) > 16 )
            return;
        tolerance = named ? 24 : 8;
        if ( distance2dsquared( mid, site.origin ) > tolerance * tolerance )
            return;
        width = 2 * ( half[ 0 ] > half[ 1 ] ? half[ 0 ] : half[ 1 ] );
    }
    best = level.nd_perk_source;
    if ( isdefined( best.brush ) && width <= best.width )
        return;
    best.brush = clip;
    best.source = site.name;
    best.width = width;
    best.yaw = site.angles[ 1 ];
    best.offset = clip.origin - site.origin;
}

// A copy belongs to its location, independent of the disposable trunk models.
// Retain it for a landed perk. PaP and Arsenal use their own service setup.
function site_collision( spot, use_perk )
{
    if ( !isdefined( level.nd_extra_sites ) || !istrue( level.nd_extra_sites[ spot.name ] ) )
        return;
    existing = level.nd_site_clips[ spot.name ];
    if ( isdefined( existing ) )
    {
        if ( !use_perk )
        {
            existing delete();
            level.nd_site_clips[ spot.name ] = undefined;
            note( "site_clip_" + spot.name, "service" );
        }
        return;
    }
    source = level.nd_perk_source;
    if ( !use_perk )
        return;
    if ( !isdefined( source ) || !isdefined( source.brush ) )
    {
        note( "site_clip_" + spot.name, "no_source" );
        return;
    }

    turn = spot.angles[ 1 ] - source.yaw;
    off = source.offset;
    f = anglestoforward( ( 0, turn, 0 ) );
    pivot = ( off[ 0 ] * f[ 0 ] - off[ 1 ] * f[ 1 ], off[ 0 ] * f[ 1 ] + off[ 1 ] * f[ 0 ], off[ 2 ] );
    block = spawn( "script_model", spot.origin + pivot );
    if ( !isdefined( block ) )
    {
        note( "site_clip_" + spot.name, "spawn_failed" );
        return;
    }
    block.angles = source.brush.angles + ( 0, turn, 0 );
    block clonebrushmodeltoscriptmodel( source.brush );
    block solid();
    if ( isdefined( block ) )
    {
        level.nd_site_clips[ spot.name ] = block;
        note( "site_clip_" + spot.name, block.origin );
    }
    else
        note( "site_clip_" + spot.name, "clone_failed" );
}

function place_piles()
{
    level endon( #"game_ended" );
    level.nd_piles = [];
    level.nd_pile_nav = [];
    level.nd_piles_placed = 0;
    if ( !isdefined( level.nd_pile_gone ) )
        level.nd_pile_gone = [];
    note( "piles_start_ms", gettime() - level.nd_first_spawn );
    place_group( level.nd_spots );
    place_group( level.nd_spare_spots );
    note( "piles_dispatched_ms", gettime() - level.nd_first_spawn );
    save();
}

function place_group( spots )
{
    foreach ( spot in spots )
    {
        level thread place_pile( spot );
        wait 0.1;
    }
}

function pile_occupied( origin )
{
    foreach ( player in level.players )
    {
        if ( isalive( player ) && distancesquared( player.origin, origin ) < 80 * 80 )
            return true;
    }
    return false;
}

function place_pile( spot )
{
    level endon( #"game_ended" );
    // Never build a solid stack around a player during startup. A delayed
    // pile must also yield to a drop that reached the spot first.
    while ( !istrue( level.nd_pile_gone[ spot.name ] ) && pile_occupied( spot.origin ) )
        wait 0.25;
    if ( istrue( level.nd_pile_gone[ spot.name ] ) || isdefined( level.nd_piles[ spot.name ] ) )
        return;
    forward = anglestoforward( spot.angles );
    left = anglestoleft( spot.angles );
    pieces = [];
    // Built after BO2's pile (0.2.85): trunks only, four layers getting
    // smaller toward the top, each trunk twisted a little, with a tiny bucket
    // on top. The bottom and second layers are two trunks set at an angle to
    // each other. Earlier tries: 0.2.82 (3 ft), 0.2.83 (a 6.5 ft straight
    // tower with a huge bucket), 0.2.84 (flat, with a suitcase). Turn 90 puts
    // a trunk's long side facing out from the spot. Centers are (forward,
    // left, up) in game units.
    // decor_metal_bucket_small_01 never showed up; this bucket does.
    // Layer heights: 1.2x = 16.3, 1.1x = 15, 1.05x = 14.3, 0.95x = 12.9.
    pieces[ pieces.size ] = pile_trunk( spot, forward, left, ( 4, -14, 0 ), 90, 1.2 );
    pieces[ pieces.size ] = pile_trunk( spot, forward, left, ( -4, 22, 0 ), 115, 1.2 );
    pieces[ pieces.size ] = pile_trunk( spot, forward, left, ( 2, -10, 16.3 ), 84, 1.1 );
    pieces[ pieces.size ] = pile_trunk( spot, forward, left, ( -6, 18, 16.3 ), 108, 1.1 );
    pieces[ pieces.size ] = pile_trunk( spot, forward, left, ( -1, 2, 31.3 ), 96, 1.05 );
    pieces[ pieces.size ] = pile_trunk( spot, forward, left, ( -3, 1, 45.6 ), 82, 0.95 );
    pieces[ pieces.size ] = pile_piece( spot, forward, left, "decor_misc_props_01_bucket_metal", ( -3, 1, 58.5 ), 30, 0.55 );
    if ( pieces.size != 7 )
    {
        level.nd_piles[ spot.name ] = pieces;
        note( "pile_incomplete_" + spot.name, pieces.size );
        return;
    }

    // Register the actual trunks before any optional brush or nav work.
    // A missing or rejected brush must never leave a walk-through stack.
    level.nd_piles[ spot.name ] = pieces;
    level thread guard_pile( spot, pieces );
    level thread site_collision( spot, true );
    level.nd_piles_placed++;
    note( "piles_placed", level.nd_piles_placed );
    // Reserve the base on the zombie navigation mesh until the impact.
    base = spot.origin + left * 4;
    level.nd_pile_nav[ spot.name ] = function_6575994e0b3dcc16( base + ( 0, 0, 29 ), ( 15, 36, 29 ), spot.angles );
}

// The trunk model's middle is off its origin by ( -0.25, -1.9 ) units, so the
// origin is shifted by that offset, turned and scaled, to put the trunk's
// middle on center.
function pile_trunk( spot, forward, left, center, turn, scale )
{
    cx = -0.25 * scale;
    cy = -1.9 * scale;
    f = center[ 0 ] - ( cx * cos( turn ) - cy * sin( turn ) );
    l = center[ 1 ] - ( cx * sin( turn ) + cy * cos( turn ) );
    trunk = pile_piece( spot, forward, left, "military_cp_crafting_crate_metal", ( f, l, center[ 2 ] ), turn, scale );
    if ( isdefined( trunk ) )
    {
        trunk.nd_center = spot.origin + forward * center[ 0 ] + left * center[ 1 ] + ( 0, 0, center[ 2 ] );
        trunk.nd_long = anglestoforward( trunk.angles );
        trunk.nd_short = anglestoleft( trunk.angles );
        trunk.nd_half = level.nd_trunk_half * scale;
    }
    return trunk;
}

function pile_piece( spot, forward, left, model, offset, turn, scale )
{
    piece = spawn( "script_model", spot.origin + forward * offset[ 0 ] + left * offset[ 1 ] + ( 0, 0, offset[ 2 ] ) );
    if ( !isdefined( piece ) )
        return undefined;
    if ( scale != 1 )
        piece setscale( scale );
    piece setmodel( model );
    // Read the unrotated model once. Normalise by the known height to
    // handle engines reporting either the raw or the scaled bounds.
    if ( !isdefined( level.nd_trunk_half ) && model == "military_cp_crafting_crate_metal" )
    {
        level.nd_trunk_half = ( 15, 9, 6.8 );
        half = piece getboundshalfsize();
        if ( isdefined( half ) && half[ 2 ] > 0 )
        {
            size = half * ( 6.8 / half[ 2 ] );
            if ( size[ 0 ] >= 12 && size[ 0 ] <= 21 && size[ 1 ] >= 6 && size[ 1 ] <= 12 )
                level.nd_trunk_half = size;
        }
        note( "pile_trunk_half", level.nd_trunk_half );
    }
    piece.angles = ( 0, spot.angles[ 1 ] + turn, 0 );
    return piece;
}

// Closest point on the oriented trunk to the player's horizontal capsule.
// Correct only penetration along the contact normal, preserving lateral
// motion and height. A player above a layer can clear that layer.
function trunk_contact( pos, height, radius, trunk )
{
    delta = pos - trunk.nd_center;
    h = trunk.nd_half;
    if ( delta[ 2 ] >= h[ 2 ] * 2 || delta[ 2 ] + height <= 0 )
        return pos;
    along = trunk.nd_long;
    across = trunk.nd_short;
    x = delta[ 0 ] * along[ 0 ] + delta[ 1 ] * along[ 1 ];
    y = delta[ 0 ] * across[ 0 ] + delta[ 1 ] * across[ 1 ];
    dx = abs( x ) - h[ 0 ];
    dy = abs( y ) - h[ 1 ];
    if ( dx >= radius || dy >= radius )
        return pos;
    sx = x < 0 ? -1 : 1;
    sy = y < 0 ? -1 : 1;
    if ( dy <= 0 && dx >= dy )
        return pos + trunk.nd_long * ( sx * ( radius - dx ) );
    if ( dx <= 0 )
        return pos + trunk.nd_short * ( sy * ( radius - dy ) );
    if ( dx * dx + dy * dy >= radius * radius )
        return pos;
    normal = trunk.nd_long * ( sx * dx ) + trunk.nd_short * ( sy * dy );
    corner = pos - normal;
    return corner + vectornormalize( normal ) * radius;
}

// The expanded face gives us the outward normal and the distance left
// before contact. Allow at most that much inward travel on the next tick.
// Never add outward speed, even if input has already crossed the face.
function limit_trunk_speed( start, velocity, trunk, dt )
{
    // A run parallel to a face can pass the corner's tangent plane
    // without ever touching the crate. Leave that movement alone.
    next_pos = start + ( velocity[ 0 ], velocity[ 1 ], 0 ) * dt;
    if ( distancesquared( next_pos, trunk_contact( next_pos, 70, 15, trunk ) ) < 0.0001 )
        return velocity;
    reach = 24;
    outer = trunk_contact( start, 70, 15 + reach, trunk );
    offset = outer - start;
    if ( lengthsquared( offset ) < 0.0001 )
        return velocity;
    normal = vectornormalize( offset );
    speed = velocity[ 0 ] * normal[ 0 ] + velocity[ 1 ] * normal[ 1 ];
    if ( speed >= 0 )
        return velocity;
    gap = reach - ( offset[ 0 ] * normal[ 0 ] + offset[ 1 ] * normal[ 1 ] );
    allowed = gap > 0.01 ? gap / dt : 0;
    if ( speed + allowed >= 0 )
        return velocity;
    return velocity - normal * ( speed + allowed );
}

// A forecast can reduce inward speed, but it cannot move the player
// or count as an actual block. No waits, so it finishes in this frame.
function brake_at_pile( start, pieces )
{
    now = gettime();
    dt = ( now - ( self.nd_pile_tick ?? ( now - 32 ) ) ) / 1000.0;
    self.nd_pile_tick = now;
    if ( dt < 0.016 || dt > 0.05 )
        dt = 0.032;
    incoming = self getvelocity();
    if ( !isdefined( incoming ) || lengthsquared( incoming ) < 0.01 )
        return;
    velocity = incoming;
    for ( i = 0; i < 6; i++ )
    {
        if ( isdefined( pieces[ i ] ) )
            velocity = limit_trunk_speed( start, velocity, pieces[ i ], dt );
        if ( !isdefined( velocity ) )
            return;
    }
    if ( distancesquared( incoming, velocity ) > 0.0001 )
    {
        self setvelocity( velocity );
        if ( !isdefined( level.nd_pile_braked ) )
        {
            level.nd_pile_braked = 1;
            note( "pile_first_brake", start );
        }
    }
}

// Player setorigin adds one unit of height in this mode. Cancel that lift
// and remove only the speed into the surface, without reflecting it.
function slide_at_pile( player, start, pos )
{
    normal = vectornormalize( pos - start );
    velocity = player getvelocity();
    player setorigin( pos - ( 0, 0, 1 ) );
    if ( !isdefined( velocity ) )
        return;
    speed = velocity[ 0 ] * normal[ 0 ] + velocity[ 1 ] * normal[ 1 ];
    if ( speed < 0 )
        velocity = velocity - normal * speed;
    player setvelocity( velocity );
}

// Keep direct references to this stack. Do not enumerate the name-keyed
// cleanup table or query the player's model bounds on each server frame.
function guard_pile( spot, pieces )
{
    level endon( #"game_ended" );
    name = spot.name;
    origin = spot.origin;
    level.nd_pile_guards = ( level.nd_pile_guards ?? 0 ) + 1;
    note( "pile_guards_started", level.nd_pile_guards );
    while ( !istrue( level.nd_pile_gone[ name ] ) )
    {
        foreach ( player in level.players )
        {
            if ( !isdefined( player ) || !isalive( player ) )
                continue;
            start = player.origin;
            if ( distancesquared( start, origin ) > 100 * 100 )
                continue;
            if ( !isdefined( level.nd_pile_near ) )
            {
                level.nd_pile_near = name;
                note( "pile_first_near", name );
                note( "pile_first_near_origin", start );
                note( "pile_first_near_base", origin );
                save();
            }
            pos = start;
            for ( i = 0; i < 6; i++ )
                if ( isdefined( pieces[ i ] ) )
                    pos = trunk_contact( pos, 70, 15, pieces[ i ] );
            if ( distancesquared( start, pos ) <= 0.01 )
            {
                // Isolate optional braking from the solid contact loop.
                if ( distancesquared( start, origin ) < 80 * 80 )
                    player thread brake_at_pile( start, pieces );
                continue;
            }
            slide_at_pile( player, start, pos );
            if ( !isdefined( level.nd_pile_contact ) )
            {
                level.nd_pile_contact = name;
                note( "pile_first_blocked", name );
                note( "pile_first_before", start );
                note( "pile_first_contact", pos );
                note( "pile_first_applied", player.origin );
                save();
            }
        }
        waitframe();
    }
}

function remove_pile( name )
{
    if ( !isdefined( level.nd_pile_gone ) )
        level.nd_pile_gone = [];
    level.nd_pile_gone[ name ] = 1;
    if ( !isdefined( level.nd_piles ) || !isdefined( level.nd_piles[ name ] ) )
        return;
    foreach ( piece in level.nd_piles[ name ] )
        if ( isdefined( piece ) )
            piece delete();
    level.nd_piles[ name ] = undefined;
    if ( isdefined( level.nd_pile_nav[ name ] ) )
    {
        function_57cc0fae95e2c4f4( level.nd_pile_nav[ name ] );
        level.nd_pile_nav[ name ] = undefined;
    }
    note( "pile_removed_" + name, 1 );
}

function take_spot( preferred, required )
{
    spots = level.nd_available_spots;
    if ( spots.size == 0 )
        return undefined;

    spot = undefined;
    if ( isdefined( preferred ) )
    {
        foreach ( candidate in spots )
        {
            if ( candidate.name == preferred )
            {
                spot = candidate;
                break;
            }
        }
    }
    if ( !isdefined( spot ) && istrue( required ) )
        return undefined;
    if ( !isdefined( spot ) )
        spot = spots[ randomint( spots.size ) ];
    remaining = [];
    foreach ( other in spots )
    {
        if ( other != spot )
            remaining[ remaining.size ] = other;
    }
    level.nd_available_spots = remaining;
    return spot;
}

// Only ruined-side markers move; an intact-side copy stays where it is.
function move_marker( marker, spot )
{
    if ( !isdefined( marker ) || !isdefined( marker.origin ) || marker.origin[ 0 ] > 66000 )
        return;
    marker.origin = spot.origin;
    marker.angles = spot.angles;
}

function move_item_to( item, spot )
{
    if ( item.kind == "perk" )
    {
        move_marker( item.marker, spot );
        return;
    }
    if ( isdefined( item.instances ) )
    {
        foreach ( instance in item.instances )
        {
            if ( !isdefined( instance.var_1d6cddfc47031bff ) )
                continue;
            foreach ( list in instance.var_1d6cddfc47031bff )
            {
                foreach ( marker in list )
                    move_marker( marker, spot );
            }
        }
    }
}

// ---- Trinity Ave seal ----

// The truck's centre and heading at its blocking node (map entity 2480).
function truck_line_offset( pos )
{
    // Unit vector 90 degrees left of the truck's heading (-49.456): it points
    // back into the cul-de-sac. Negative values are on the Trinity Ave side.
    delta = pos - ( 54967, -31567, -128 );
    return delta[ 0 ] * 0.7604 + delta[ 1 ] * 0.6495;
}

// Trinity Ave, behind the truck. Standing next to the truck (its body is
// about 66 units either side of the line) never counts.
function in_trinity( pos )
{
    if ( !( pos[ 0 ] > 52000 && pos[ 0 ] < 54850 && pos[ 1 ] < -31250 && pos[ 1 ] > -34500 ) )
        return 0;
    return truck_line_offset( pos ) < -140;
}

// Include the truck body and the road immediately behind it, where the
// rectangular Trinity boundary leaves a gap near the cab.
function in_truck_corridor( pos )
{
    delta = pos - ( 54967, -31567, -128 );
    along = delta[ 0 ] * 0.6499 - delta[ 1 ] * 0.7600;
    across = truck_line_offset( pos );
    return abs( along ) < 250 && across > -420 && across < 60 && delta[ 2 ] > -72 && delta[ 2 ] < 144;
}

// Block the parked truck's footprint using the player's previous safe position.
function guard_truck_body()
{
    level endon( #"game_ended" );
    note( "road_truck_guard", "on" );
    forward = ( 0.6499, -0.7600, 0 );
    side = ( 0.7600, 0.6499, 0 );
    while ( isdefined( self ) )
    {
        foreach ( player in level.players )
        {
            if ( !isalive( player ) )
            {
                player.nd_before_truck = undefined;
                continue;
            }
            delta = player.origin - self.origin;
            along = delta[ 0 ] * forward[ 0 ] + delta[ 1 ] * forward[ 1 ];
            across = delta[ 0 ] * side[ 0 ] + delta[ 1 ] * side[ 1 ];
            inside = along > -185 && along < 185 && across > -60 && across < 60 &&
                     delta[ 2 ] > -72 && delta[ 2 ] < 144;
            if ( !inside )
                player.nd_before_truck = player.origin;
            else if ( isdefined( player.nd_before_truck ) )
            {
                level.nd_truck_pushes = ( level.nd_truck_pushes ?? 0 ) + 1;
                if ( level.nd_truck_pushes == 1 )
                    note( "truck_push_first_ms", gettime() - level.nd_first_spawn );
                note( "truck_push_last_ms", gettime() - level.nd_first_spawn );
                note( "truck_pushes", level.nd_truck_pushes );
                player setorigin( player.nd_before_truck );
            }
        }
        waitframe();
    }
}

// Grabs the map's truck (entity 2480) and its collision brush (entity 3093)
// in the first frames, before anything can rename or lose them.
function grab_truck_ents()
{
    level endon( #"game_ended" );
    for ( frame = 0; frame < 600; frame++ )
    {
        if ( !isdefined( level.nd_native_truck ) )
            level.nd_native_truck = getent( "pap_quest_step_2_spawn_node_truck_future", "script_noteworthy" );
        if ( !isdefined( level.nd_truck_clip ) )
            level.nd_truck_clip = getent( "pap_quest_step_2_collision_truck_future", "script_noteworthy" );
        if ( isdefined( level.nd_native_truck ) && isdefined( level.nd_truck_clip ) )
        {
            note( "road_truck_grab_frame", frame );
            return;
        }
        waitframe();
    }
    note( "road_truck_grab_frame", "never_found" );
}

// The map's truck is animated. At startup the map's truck step
// (namespace_575f4843912c9847 in srv_zm_sat_mantis) plays
// sat_fxanim_zm_truck_mil_move_start on it at the blocking node and links the
// collision brush to it. Survival skips that step, so the map plays
// sat_fxanim_zm_truck_mil_move, which drives truck and brush down the street.
// Script writes to either position are undone by the animation (0.2.26,
// 0.2.27), and moving the brush mid-drive froze the client (0.2.22, 0.2.25).
// So once the drive is over the map's own start animation is played again at
// the blocking node, as regular Paradox Junction has it. This is the 0.2.28
// setup the user confirmed ("collision is perfect"); a later rewrite had
// replaced it with a copy truck whose collision did not work.
function hold_truck_seal()
{
    level endon( #"game_ended" );

    clip = level.nd_truck_clip;
    if ( !isdefined( clip ) )
        clip = getent( "pap_quest_step_2_collision_truck_future", "script_noteworthy" );
    native = level.nd_native_truck;
    if ( !isdefined( native ) )
        native = getent( "pap_quest_step_2_spawn_node_truck_future", "script_noteworthy" );
    if ( !isdefined( native ) || !isdefined( clip ) )
    {
        note( "road_truck_status", isdefined( native ) ? "clip_missing" : "native_truck_missing" );
        spawn_copy_truck( native );
        return;
    }

    note( "road_truck_status", "waiting_for_drive" );
    save();
    note( "road_truck_watch_ms", gettime() - level.nd_first_spawn );
    // A motionless brush at the starting node can still be waiting to move.
    // The end of the native drive has a distinct, repeatable position.
    still = wait_until_still( clip, 60000, ( 55119.883, -31766.066, 543.140 ) );
    note( "road_truck_clip_still", still );
    if ( !still || !isdefined( native ) || !isdefined( clip ) )
    {
        note( "road_truck_status", "drive_unconfirmed" );
        save();
        return;
    }
    note( "road_truck_clip_settled_at", clip.origin );
    note( "road_truck_clip_settled_ms", gettime() - level.nd_first_spawn );
    if ( repark_native_truck( native, clip ) )
    {
        level thread block_truck_navigation();
        level thread keep_native_truck_parked( native, clip );
        return;
    }
    spawn_copy_truck( native );
}

// Require two seconds of stillness. Initial parking also requires the
// destination of the native Survival drive.
function wait_until_still( ent, limit_ms, expected_origin )
{
    started = gettime();
    last = ent.origin;
    still_since = gettime();
    while ( isdefined( ent ) && gettime() - started < limit_ms )
    {
        wait 0.25;
        if ( !isdefined( ent ) )
            return 0;
        if ( distancesquared( ent.origin, last ) > 1 ||
             ( isdefined( expected_origin ) && distancesquared( ent.origin, expected_origin ) > 16 * 16 ) )
        {
            last = ent.origin;
            still_since = gettime();
            continue;
        }
        if ( gettime() - still_since >= 2000 )
            return 1;
    }
    return 0;
}

function repark_native_truck( native, clip )
{
    native show();
    native solid();
    native function_dae6e5d99b6beb( "sat_fxanim_zm_truck_mil_move_start", ( 54967, -31567, -128 ), ( 2.88011, -49.456, 0 ) );
    clip solid();
    wait 1;
    if ( !isdefined( native ) || !isdefined( clip ) )
        return 0;
    note( "road_truck_native_after", native.origin );
    note( "road_truck_clip_after_set", clip.origin );
    parked = distancesquared( clip.origin, ( 54970, -31566, 549 ) ) < 64 * 64;
    note( "road_truck_status", parked ? "native_truck_reparked" : "repark_failed" );
    if ( parked )
        note( "road_truck_parked_ms", gettime() - level.nd_first_spawn );
    save();
    return parked;
}

// If anything drives the truck away again, it is parked again once still.
function keep_native_truck_parked( native, clip )
{
    level endon( #"game_ended" );
    reparks = 0;
    while ( isdefined( native ) && isdefined( clip ) && reparks < 5 )
    {
        wait 1;
        if ( !isdefined( clip ) || distancesquared( clip.origin, ( 54970, -31566, 549 ) ) < 64 * 64 )
            continue;
        if ( !wait_until_still( clip, 30000 ) || !isdefined( native ) )
            continue;
        reparks++;
        note( "road_truck_reparks", reparks );
        repark_native_truck( native, clip );
    }
}

// Fallback only: a copy of the truck at the blocking node, with the edge
// guard instead of collision.
function spawn_copy_truck( native )
{
    level.nd_parked_truck = spawn( "script_model", ( 54967, -31567, -128 ) );
    parked = level.nd_parked_truck;
    if ( !isdefined( parked ) )
    {
        note( "road_truck_status", "spawn_failed" );
        save();
        return;
    }
    parked setmodel( "veh_sat_zm_truck_mil_us_truck_large_dst_fxanim" );
    parked.angles = ( 2.88011, -49.456, 0 );
    parked show();
    parked solid();
    parked thread guard_truck_body();
    level thread block_truck_navigation();
    if ( isdefined( native ) )
    {
        native hide();
        native notsolid();
    }
    note( "road_truck_fallback", "copy_truck_and_guard" );
    save();
}

function block_truck_navigation()
{
    level endon( #"game_ended" );
    // Use the same AI obstacle as the junk piles once the truck is parked.
    waitframe();
    level.nd_truck_nav = function_6575994e0b3dcc16( ( 54967, -31567, -60 ), ( 185, 68, 74 ), ( 0, -49.456, 0 ) );
    note( "road_truck_nav", isdefined( level.nd_truck_nav ) ? "blocked" : "missing" );
    save();
}

function trinity_zones()
{
    return [ "zone_street_1_f", "zone_street_2_f", "zone_street_3_f", "zone_street_4_f",
             "zone_street_5_f", "zone_street_5_f_garage", "zone_street_6_f", "zone_street_7_f" ];
}

function relocate_nuketown_exfil()
{
    level endon( #"game_ended" );
    while ( level.nd_state != "off" )
    {
        exfil = level.var_d59cf14644e9665e;
        if ( istrue( drop_mode_selected() ) && isdefined( exfil ) && isdefined( exfil.var_c7cfc464905e7bcd ) &&
             !isdefined( exfil.var_d867cc41c15a2fd1 ) &&
             !namespace_60b3bdcc70f79fc6::function_f0bb112fe637e41c( "exfil_window_active" ) )
        {
            sites = exfil.var_c7cfc464905e7bcd;
            kept = [];
            excluded = [];
            stale_objective = 0;
            foreach ( site in sites )
            {
                if ( !isdefined( site ) )
                    continue;
                if ( exfil_marker_outside_playable_area( site ) ||
                     exfil_marker_outside_playable_area( site.var_b03fab8f4be015ad ) ||
                     exfil_marker_outside_playable_area( site.var_815c0da84aabce29 ) )
                {
                    excluded[ excluded.size ] = site;
                    stale_objective = stale_objective || isdefined( site.var_c6883f07ae9a466 );
                    continue;
                }
                kept[ kept.size ] = site;
            }

            level.nd_exfil_setup = "no_replacement_needed";
            if ( excluded.size > 0 )
            {
                // Prefer a ruined-side portal template, including the sealed booth.
                level.nd_exfil_setup = "no_usable_template";
                create_exfil_from_sites( excluded, exfil.var_60451de0b132b4cd, 1 );
                create_exfil_from_sites( kept, exfil.var_60451de0b132b4cd, 1 );
                create_exfil_from_sites( excluded, exfil.var_60451de0b132b4cd, 0 );

                if ( stale_objective )
                    namespace_6538eb3d75c4239b::function_ca4b478da8448624( 0, 0 );
                foreach ( site in excluded )
                {
                    site namespace_6538eb3d75c4239b::function_bb6c83c5d8558eb1( 0, 0, 0 );
                    if ( isdefined( site.var_4cf63ec91b753a3c ) )
                        site.var_4cf63ec91b753a3c.var_63b713bfea7c9e7c = undefined;
                }
                if ( istrue( level.nd_exfil_ready ) )
                    kept[ kept.size ] = level.nd_exfil_booth;
                exfil.var_c7cfc464905e7bcd = kept;
            }

            note( "exfil_sites_excluded", excluded.size );
            note( "exfil_sites_remaining", exfil.var_c7cfc464905e7bcd.size );
            if ( istrue( level.nd_exfil_ready ) )
            {
                level.nd_exfil_setup = "registered";
                note( "exfil_replacement_origin", level.nd_exfil_booth.origin );
                note( "exfil_interaction_origin", level.nd_exfil_booth.var_b03fab8f4be015ad.origin );
                level thread add_exfil_collision();
            }
            note( "exfil_replacement_status", level.nd_exfil_setup );
            save();
            if ( istrue( level.nd_exfil_ready ) )
                level.nd_exfil_booth namespace_6538eb3d75c4239b::function_bb6c83c5d8558eb1( 0, 0, 0 );
            return;
        }
        wait 0.25;
    }
}

function create_exfil_from_sites( sites, model, ruined_side )
{
    if ( istrue( level.nd_exfil_ready ) )
        return;
    foreach ( site in sites )
    {
        if ( !isdefined( site ) || !isdefined( site.origin ) )
            continue;
        if ( ruined_side ? !in_ruined_timeline( site.origin ) : in_ruined_timeline( site.origin ) )
            continue;
        create_exfil_replacement( site, model );
        if ( istrue( level.nd_exfil_ready ) )
            return;
    }
}

// Move the booth and its interaction into the cul-de-sac. The old portal
// destination group still links to the native extraction sequence.
function create_exfil_replacement( source, model )
{
    if ( !isdefined( model ) )
    {
        level.nd_exfil_setup = "missing_booth_model";
        return;
    }
    portal = source.var_5fc9666ddf44b5a0;
    if ( !isdefined( portal ) || !isdefined( portal.var_9a6c71ddc479ec9f ) )
    {
        level.nd_exfil_setup = "missing_portal_link";
        return;
    }
    destinations = namespace_60b3bdcc70f79fc6::function_4129ebc30c6186ec( portal.var_9a6c71ddc479ec9f, "targetname" );
    if ( !isdefined( destinations ) || destinations.size < 4 )
    {
        level.nd_exfil_setup = "incomplete_portal_destinations";
        return;
    }

    level.nd_exfil_booth = spawnstruct();
    booth = level.nd_exfil_booth;
    booth.origin = ( 57320, -32092, -122 );
    booth.angles = ( 0, 154, 0 );
    booth.var_94650194e2160349 = source.var_94650194e2160349;
    booth.var_e866b658199d3d44 = source.var_e866b658199d3d44;
    booth.var_5542f497e2de8809 = source.var_5542f497e2de8809;
    booth.var_b78ab1d96704e340 = source.var_b78ab1d96704e340;
    booth.var_5fc9666ddf44b5a0 = portal;
    forward = anglestoforward( booth.angles );
    booth.var_815c0da84aabce29 = spawnstruct();
    booth.var_815c0da84aabce29.origin = booth.origin + forward * 300;
    booth.var_815c0da84aabce29.angles = booth.angles;
    booth.var_e78d1323ef173b = spawnstruct();
    booth.var_e78d1323ef173b.origin = booth.origin + forward * 150;
    booth.var_e78d1323ef173b.angles = booth.angles;

    // The booth faces the yard. Keep the use point in front of the solid brush.
    interact = spawnstruct();
    interact.origin = booth.origin + forward * 38 + ( 0, 0, 40 );
    interact.angles = booth.angles;
    booth.var_b03fab8f4be015ad = interact;

    level.nd_exfil_setup = "spawning_booth";
    booth.var_6434f4d7be44b03d = spawnscriptable( model, booth.origin, booth.angles );
    if ( !isdefined( booth.var_6434f4d7be44b03d ) )
    {
        level.nd_exfil_setup = "booth_spawn_failed";
        return;
    }
    level.nd_exfil_setup = "spawning_interaction";
    booth.var_4cf63ec91b753a3c = spawnscriptable( "zm_sat_exfil_scriptable_interact", interact.origin );
    if ( !isdefined( booth.var_4cf63ec91b753a3c ) )
    {
        booth.var_6434f4d7be44b03d freescriptable();
        level.nd_exfil_setup = "interaction_spawn_failed";
        return;
    }
    level.nd_exfil_setup = "binding_interaction";
    booth.var_4cf63ec91b753a3c.var_63b713bfea7c9e7c = booth;
    namespace_7fc982453bce8e6a::function_2558ae94964fd952( booth.var_4cf63ec91b753a3c,
        &namespace_6538eb3d75c4239b::function_cc7cbc67cac45bf1, undefined, undefined, &namespace_6538eb3d75c4239b::function_ac8d0e7bd667ef23 );
    booth.var_4cf63ec91b753a3c namespace_7fc982453bce8e6a::function_e4a4753e6eac02d7();
    level.nd_exfil_ready = 1;
}

function add_exfil_collision()
{
    level endon( #"game_ended" );
    while ( !isdefined( level.nd_perk_source ) )
        wait 0.25;

    source = level.nd_perk_source;
    if ( !isdefined( source.brush ) )
    {
        note( "exfil_collision", "no_brush" );
        save();
        return;
    }

    booth = level.nd_exfil_booth;
    turn = booth.angles[ 1 ] - source.yaw;
    off = source.offset;
    f = anglestoforward( ( 0, turn, 0 ) );
    pivot = ( off[ 0 ] * f[ 0 ] - off[ 1 ] * f[ 1 ], off[ 0 ] * f[ 1 ] + off[ 1 ] * f[ 0 ], off[ 2 ] );
    clip = spawn( "script_model", booth.origin + pivot );
    if ( isdefined( clip ) )
    {
        clip.angles = source.brush.angles + ( 0, turn, 0 );
        clip clonebrushmodeltoscriptmodel( source.brush );
        clip solid();
        level.nd_exfil_clip = clip;
    }
    note( "exfil_collision", isdefined( level.nd_exfil_clip ) ? "cloned" : "spawn_failed" );
    save();
}

function exfil_marker_outside_playable_area( marker )
{
    if ( !isdefined( marker ) || !isdefined( marker.origin ) )
        return 0;
    return !in_ruined_timeline( marker.origin ) || in_trinity( marker.origin ) || in_truck_corridor( marker.origin );
}

function close_sealed_zones()
{
    level endon( #"game_ended" );
    names = trinity_zones();
    previous_count = -1;
    while ( true )
    {
        if ( isdefined( level.var_63a203e154ffeca0 ) )
        {
            closed = 0;
            foreach ( name in names )
            {
                zone = namespace_63a203e154ffeca0::get_zone_struct( name );
                if ( !isdefined( zone ) )
                    continue;
                // The native truck move and later zone updates can reopen these.
                if ( istrue( zone.var_4dc255bc20838308 ) )
                    namespace_63a203e154ffeca0::set_zone_enabled( name, 0 );
                closed++;
            }
            if ( closed != previous_count )
            {
                note( "sealed_zones_status", "checked" );
                note( "sealed_zones_closed", closed );
                previous_count = closed;
                save();
            }
        }
        wait 0.25;
    }
}

function round_enemies()
{
    if ( isdefined( level.var_9e5c1a9e0a29d3ce[ #"zombie" ][ #"get_round_enemies" ] ) )
        return level namespace_60b3bdcc70f79fc6::function_81557bcd4ddf6a05( #"zombie", #"get_round_enemies" );
    return undefined;
}

function restrict_tedd_locations()
{
    level endon( #"game_ended" );
    sealed_zones = trinity_zones();
    excluded = 0;
    while ( level.nd_state != "off" )
    {
        // Survival builds and filters this keyed pool independently of zone
        // spawning. The task selector reads it again each time it rolls.
        if ( istrue( drop_mode_selected() ) && isdefined( level.var_31998b7ccf36d152 ) )
        {
            sites = level.var_31998b7ccf36d152;
            kept = playable_tedd_sites( sites, sealed_zones, true );
            level.var_31998b7ccf36d152 = kept;
            // The native round scheduler can cache this list before the first
            // filter pass, especially when resuming on a later round.
            level.var_3ee17ac0fad9fb3e = playable_tedd_sites( level.var_3ee17ac0fad9fb3e, sealed_zones, false );
            level.var_aa683977d9d7ac47 = playable_tedd_sites( level.var_aa683977d9d7ac47, sealed_zones, false );
            level.var_25a70c08764c4ac6 = playable_tedd_sites( level.var_25a70c08764c4ac6, sealed_zones, false );
            remove_sealed_tedd_console( sealed_zones );
            if ( kept.size != sites.size )
            {
                excluded += sites.size - kept.size;
                note( "tedd_sites_excluded", excluded );
                note( "tedd_sites_remaining", kept.size );
                save();
            }
        }
        wait 0.25;
    }
}

function playable_tedd_sites( sites, sealed_zones, keyed )
{
    if ( !isdefined( sites ) )
        return undefined;
    kept = [];
    foreach ( key, site in sites )
    {
        if ( tedd_site_sealed( site, sealed_zones ) )
            continue;
        kept[ keyed ? key : kept.size ] = site;
    }
    return kept.size == sites.size ? sites : kept;
}

function remove_sealed_tedd_console( sealed_zones )
{
    if ( tedd_site_sealed( level.var_4833eef421ac6267, sealed_zones ) )
        level.var_4833eef421ac6267 = undefined;
    site = level.var_a3eb428773fa9129;
    if ( !tedd_site_sealed( site, sealed_zones ) || isdefined( level.var_fd94a3cfab1edb0 ) ||
         !isdefined( site.var_8fe329a6d815cd29.var_4cf63ec91b753a3c ) ||
         istrue( site.var_8fe329a6d815cd29.var_2f3e90aef9e60bdd ) || isdefined( site.var_77dc9d6c136a06a6 ) )
        return;
    // Use the stock immediate cleanup for an idle console and let the native
    // scheduler pick its next task from the playable lists.
    site namespace_5142a8ce69f42029::function_3d9183b4c60042fd( 1 );
    level.var_a3eb428773fa9129 = undefined;
    level.var_8cff5e93e7f5e8 = undefined;
    note( "tedd_sealed_console", "removed" );
    save();
}

function tedd_site_sealed( site, sealed_zones )
{
    if ( !isdefined( site ) )
        return 0;
    foreach ( zone in sealed_zones )
    {
        if ( site.var_7048dfcc1763176d == zone )
            return 1;
    }
    // This is the position the native selector uses to look up its zone.
    pos = site.var_78ed774afe1cc998 ?? site.origin;
    return isdefined( pos ) && ( in_trinity( pos ) || in_truck_corridor( pos ) );
}

// A Lucky Egg entry links the Mr. Peeks perch to the egg landing marker.
// Keep the pair only when both ends are on the playable side of the seal.
function restrict_lucky_egg_locations()
{
    level endon( #"game_ended" );
    for ( frame = 0; frame < 2400 && !isdefined( level.var_103d11662a9d894b ); frame++ )
        waitframe();
    if ( !isdefined( level.var_103d11662a9d894b ) )
        return;

    kept = [];
    sites = level.var_103d11662a9d894b;
    foreach ( site in sites )
    {
        if ( !isdefined( site ) || !isdefined( site.var_78ed774afe1cc998 ) ||
             !isdefined( site.var_9a6c71ddc479ec9f ) || !lucky_egg_site_accessible( site.var_78ed774afe1cc998 ) )
            continue;
        landing = namespace_60b3bdcc70f79fc6::function_6141deaf935abd8f( site.var_9a6c71ddc479ec9f, "targetname" );
        if ( isdefined( landing ) && isdefined( landing.var_78ed774afe1cc998 ) && lucky_egg_site_accessible( landing.var_78ed774afe1cc998 ) )
            kept[ kept.size ] = site;
    }
    level.var_103d11662a9d894b = kept;
    note( "lucky_egg_sites", kept.size );
    note( "lucky_egg_sites_excluded", sites.size - kept.size );
    save();
}

function lucky_egg_site_accessible( pos )
{
    return in_ruined_timeline( pos ) && !in_trinity( pos ) && !in_truck_corridor( pos );
}

function in_ruined_timeline( pos )
{
    // Paradox Junction's ruined timeline bounds, as used by Pre-Nuked.
    return pos[ 0 ] > 51000 && pos[ 0 ] < 59000 && pos[ 1 ] > -35000 && pos[ 1 ] < -28000;
}

// An invisible wall for any gap around the trucks: a player who steps into
// Trinity Ave goes back to where they were a moment ago. The first entry
// points are logged so the gaps can be closed with props.
function keep_out_of_trinity()
{
    level endon( #"game_ended" );
    back = ( 55187, -31502, -118 );
    // Outdoor zombie entries in the ruined cul-de-sac.
    entries = [ ( 55872, -30074.5, -126.22 ), ( 56832.9, -30992.2, -128.778 ),
                ( 55634.4, -31745.4, -125.069 ), ( 54966, -31157.7, -124.752 ) ];
    returned = 0;
    moved = 0;
    while ( true )
    {
        foreach ( player in level.players )
        {
            if ( !isalive( player ) )
                continue;
            if ( !in_trinity( player.origin ) )
            {
                player.nd_safe_origin = player.origin;
                continue;
            }
            returned++;
            if ( returned <= 8 )
            {
                note( "trinity_entry_" + returned, player.origin );
                note( "trinity_entry_" + returned + "_from", player.nd_safe_origin ?? back );
            }
            player setorigin( player.nd_safe_origin ?? back );
            note( "players_returned_from_trinity", returned );
            save();
        }
        enemies = round_enemies();
        if ( isdefined( enemies ) )
        {
            foreach ( enemy in enemies )
            {
                if ( !isdefined( enemy.origin ) || !isalive( enemy ) )
                    continue;
                if ( !in_trinity( enemy.origin ) && !in_truck_corridor( enemy.origin ) )
                    continue;
                enemy dontinterpolate();
                enemy setorigin( entries[ moved % entries.size ] );
                moved++;
                note( "zombies_moved_from_trinity", moved );
            }
        }
        wait 0.1;
    }
}

// The instance loader looks up the target, while Survival also uses the
// tagged sites. A grouped instance can hold markers from either lookup.
function leave_out_sealed_box()
{
    level endon( #"game_ended" );
    level.nd_boxes_checked = true;
    level.nd_sealed_box_markers = [];
    level.nd_past_box_markers = [];
    level.nd_box_lists = [];
    for ( frame = 0; frame < 2400; frame++ )
    {
        if ( level.nd_state == "off" )
            return;
        tagged = seal_box_list( "script_noteworthy", "survival_future_magicbox" );
        grouped = seal_box_list( "target", "zm_sat_mantis_magicbox_instance" );
        if ( tagged && grouped )
        {
            note( "sealed_box_sites", level.nd_sealed_box_markers.size );
            note( "sealed_box_frame", frame );
            note( "past_box_marked", level.nd_past_box_markers.size );
            level thread restore_past_box_timelines();
            return;
        }
        waitframe();
    }
    note( "sealed_box_sites", level.nd_sealed_box_markers.size );
}

function seal_box_list( key, name )
{
    if ( isdefined( level.nd_box_lists[ key ] ) )
        return true;
    sites = namespace_60b3bdcc70f79fc6::function_4129ebc30c6186ec( name, key );
    if ( sites.size == 0 )
        return false;

    kept = [];
    foreach ( box in sites )
    {
        if ( !isdefined( box.origin ) || !( in_trinity( box.origin ) || in_truck_corridor( box.origin ) ) )
        {
            kept[ kept.size ] = box;
            mark_past_box_marker( box );
            continue;
        }
        // The native builder also checks the variant on cached instances.
        if ( box.var_425493a02a4c27a0 == "nuked_drops_sealed_box" )
            continue;
        original = spawnstruct();
        original.marker = box;
        original.variants = box.var_425493a02a4c27a0;
        level.nd_sealed_box_markers[ level.nd_sealed_box_markers.size ] = original;
        box.var_425493a02a4c27a0 = "nuked_drops_sealed_box";
    }

    original_list = spawnstruct();
    original_list.name = name;
    original_list.sites = sites;
    level.nd_box_lists[ key ] = original_list;
    level.var_7619345e0810ba9b[ key ][ name ] = kept;
    return true;
}

// The native builder picks the Box model from the site's timeline. Marking
// the Nuketown sites as past before it runs makes it build the past Box,
// standing on its table, with the native start and activation untouched.
function mark_past_box_marker( box )
{
    if ( !isdefined( box ) || !isdefined( box.origin ) || istrue( box.nd_past_marker ) || !in_ruined_timeline( box.origin ) ||
         !isdefined( box.var_b950f2b583690e36 ) || box.var_b950f2b583690e36 == "past" || isdefined( box.var_97c6497c84d770a ) )
        return;
    original = spawnstruct();
    original.marker = box;
    original.timeline = box.var_b950f2b583690e36;
    original.origin = box.origin;
    original.site_origin = box.var_78ed774afe1cc998;
    level.nd_past_box_markers[ level.nd_past_box_markers.size ] = original;
    box.nd_past_marker = true;
    lift = past_box_lift( box.origin );
    box.var_b950f2b583690e36 = "past";
    // Both fields can be the same struct origin, so set each from the saved
    // value rather than adding the lift twice.
    box.origin = original.origin + ( 0, 0, lift );
    if ( isdefined( original.site_origin ) )
        box.var_78ed774afe1cc998 = original.site_origin + ( 0, 0, lift );
}

// Waits for each past Box to be built, then starts the timeline hold. The
// hold alone writes the site's timeline from then on.
function restore_past_box_timelines()
{
    level endon( #"game_ended" );
    pending = level.nd_past_box_markers;
    for ( frame = 0; frame < 2400 && pending.size > 0; frame++ )
    {
        waiting = [];
        foreach ( original in pending )
        {
            if ( !isdefined( original.marker ) )
                continue;
            if ( !isdefined( original.marker.var_97c6497c84d770a ) )
                waiting[ waiting.size ] = original;
        }
        pending = waiting;
        if ( pending.size > 0 )
            waitframe();
    }
    note( "past_box_unbuilt", pending.size );
    save();
    level thread hold_past_box_timelines();
}

// The Box reads the site's timeline when it places the floating weapon, so
// a past Box on a future site floats it at the future Box's height. The
// timeline also limits where the Box may move. With no current timeline
// set, the sites simply stay past. Otherwise a site reads past only while a
// player is at its Box or the Box is in use.
function hold_past_box_timelines()
{
    level endon( #"game_ended" );
    if ( istrue( level.nd_past_box_holding ) )
        return;
    level.nd_past_box_holding = true;
    note( "box_hold_sites", level.nd_past_box_markers.size );
    save();
    logged = "unset";
    while ( true )
    {
        current = current_box_timeline();
        shown = isdefined( current ) ? current : "none";
        if ( shown != logged )
        {
            note( "box_current_timeline", shown );
            save();
            logged = shown;
        }
        foreach ( original in level.nd_past_box_markers )
        {
            site = original.marker;
            if ( !isdefined( site ) || !isdefined( site.var_97c6497c84d770a ) )
                continue;
            if ( !isdefined( current ) || past_box_in_use( site ) )
                site.var_b950f2b583690e36 = "past";
            else
                site.var_b950f2b583690e36 = original.timeline;
        }
        waitframe();
    }
}

function current_box_timeline()
{
    state = level.var_279c72faaba8e9eb;
    if ( !isdefined( state ) || !isdefined( state.var_d7c782e81ea64a95 ) )
        return undefined;
    return state.var_d7c782e81ea64a95.var_6b09472177ca8529;
}

function past_box_in_use( site )
{
    trigger = site.var_97c6497c84d770a.var_4cf63ec91b753a3c;
    if ( isdefined( trigger ) && istrue( trigger.var_6365ea93403efebd ) )
        return true;
    if ( !isdefined( site.origin ) )
        return false;
    foreach ( player in level.players )
    {
        if ( isdefined( player ) && isalive( player ) && distance2dsquared( player.origin, site.origin ) < 160 * 160 &&
             abs( player.origin[ 2 ] - site.origin[ 2 ] ) < 120 )
            return true;
    }
    return false;
}

// A site the swap fallback replaced follows the same timeline hold.
function register_past_box_site( box, timeline )
{
    if ( !isdefined( level.nd_past_box_markers ) )
        level.nd_past_box_markers = [];
    foreach ( original in level.nd_past_box_markers )
        if ( original.marker == box )
            return;
    original = spawnstruct();
    original.marker = box;
    original.timeline = timeline;
    level.nd_past_box_markers[ level.nd_past_box_markers.size ] = original;
    level thread hold_past_box_timelines();
}

function restore_box_sites()
{
    if ( !isdefined( level.nd_box_lists ) )
        return;
    // A rejected mode keeps the stock Box where it has not been built yet.
    foreach ( original in level.nd_past_box_markers )
    {
        if ( !isdefined( original.marker ) || isdefined( original.marker.var_97c6497c84d770a ) )
            continue;
        original.marker.var_b950f2b583690e36 = original.timeline;
        original.marker.origin = original.origin;
        original.marker.var_78ed774afe1cc998 = original.site_origin;
        original.marker.nd_past_marker = undefined;
    }
    foreach ( key, list in level.nd_box_lists )
        level.var_7619345e0810ba9b[ key ][ list.name ] = list.sites;
    foreach ( original in level.nd_sealed_box_markers )
        if ( isdefined( original.marker ) )
            original.marker.var_425493a02a4c27a0 = original.variants;
}

function use_past_mystery_boxes()
{
    level endon( #"game_ended" );
    for ( frame = 0; frame < 120 && !isdefined( level.var_1bbb5557537e2c0c ); frame++ )
        waitframe();
    if ( !isdefined( level.var_1bbb5557537e2c0c ) )
    {
        note( "past_box_result", "native sites unavailable" );
        save();
        return;
    }

    // The native builder spawns the stock Boxes shortly after the list.
    waited = 0;
    while ( waited < 200 && !stock_boxes_ready() )
    {
        waitframe();
        waited++;
    }
    note( "past_box_wait_frames", waited );

    replaced = 0;
    checked = 0;
    past = "past";
    foreach ( box in level.var_1bbb5557537e2c0c )
    {
        if ( isdefined( box ) && isdefined( box.origin ) && !in_ruined_timeline( box.origin ) && isdefined( box.var_b950f2b583690e36 ) )
        {
            past = box.var_b950f2b583690e36;
            break;
        }
    }
    if ( past == "past" && isdefined( level.nd_box_lists[ "target" ] ) )
    {
        foreach ( marker in level.nd_box_lists[ "target" ].sites )
        {
            if ( isdefined( marker ) && marker.script_parameters == "past" )
            {
                past = marker.var_b950f2b583690e36 ?? marker.script_parameters;
                break;
            }
        }
    }
    note( "past_box_failure", "" );
    note( "past_box_model", "" );
    note( "past_box_selector", past );
    log_box_markers();
    failed = [];
    native = 0;
    foreach ( box in level.var_1bbb5557537e2c0c )
    {
        if ( !isdefined( box ) || !isdefined( box.origin ) || !in_ruined_timeline( box.origin ) || in_trinity( box.origin ) || in_truck_corridor( box.origin ) )
            continue;
        checked++;
        if ( is_past_box_model( box.var_97c6497c84d770a ) )
        {
            native++;
            replaced++;
            continue;
        }
        if ( replace_mystery_box_model( box, past ) )
            replaced++;
        else
            failed[ failed.size ] = box;
    }
    note( "past_box_native", native );
    note( "box_current_timeline_at_spawn", isdefined( current_box_timeline() ) ? current_box_timeline() : "none" );
    foreach ( box in level.var_1bbb5557537e2c0c )
    {
        if ( !isdefined( box ) || !isdefined( box.origin ) || !in_ruined_timeline( box.origin ) || in_trinity( box.origin ) || in_truck_corridor( box.origin ) )
            continue;
        register_past_box_site( box, "future" );
    }
    level thread hold_past_box_timelines();
    note( "past_box_result", replaced + "/" + checked + " sites replaced" );
    note( "past_box_first_failure", failed.size > 0 ? level.nd_past_box_failure_detail : "none" );
    save();

    // The Box the match starts with can still be settling while the screen
    // is black. Try it again until it takes, leaving the stock Box meanwhile.
    attempt = 0;
    while ( failed.size > 0 && attempt < 30 )
    {
        wait 0.5;
        attempt++;
        remaining = [];
        foreach ( box in failed )
        {
            if ( replace_mystery_box_model( box, past ) )
                replaced++;
            else
                remaining[ remaining.size ] = box;
        }
        failed = remaining;
        note( "past_box_retries", attempt );
        note( "past_box_result", replaced + "/" + checked + " sites replaced" );
        save();
    }
}

function stock_boxes_ready()
{
    foreach ( box in level.var_1bbb5557537e2c0c )
    {
        if ( !isdefined( box ) || !isdefined( box.origin ) || !in_ruined_timeline( box.origin ) || in_trinity( box.origin ) || in_truck_corridor( box.origin ) )
            continue;
        if ( !isdefined( box.var_97c6497c84d770a ) || !isdefined( box.var_97c6497c84d770a.var_4cf63ec91b753a3c ) )
            return false;
    }
    return true;
}

// Records each Box marker's timeline variant, so a failed swap shows which
// value the past sites really use.
function log_box_markers()
{
    index = 0;
    foreach ( key, list in level.nd_box_lists )
    {
        foreach ( marker in list.sites )
        {
            if ( index >= 12 || !isdefined( marker ) )
                continue;
            note( "box_marker_" + index + "_list", key );
            note( "box_marker_" + index, isdefined( marker.origin ) ? marker.origin : "no origin" );
            note( "box_marker_" + index + "_variant", isdefined( marker.var_b950f2b583690e36 ) ? marker.var_b950f2b583690e36 : "none" );
            note( "box_marker_" + index + "_parameters", isdefined( marker.script_parameters ) ? marker.script_parameters : "none" );
            index++;
        }
    }
    note( "box_marker_count", index );
}

function replace_mystery_box_model( box, past )
{
    stock = box.var_97c6497c84d770a;
    trigger = isdefined( stock ) ? stock.var_4cf63ec91b753a3c : undefined;
    if ( !isdefined( trigger ) || istrue( trigger.var_6365ea93403efebd ) )
    {
        level.nd_past_box_failure_detail = "stock purchase trigger unavailable or busy";
        note( "past_box_failure", level.nd_past_box_failure_detail );
        return false;
    }

    // The native builder resolves the timeline's model and animations from
    // its bundle. Restore the site's real timeline before it can rotate.
    timeline = box.var_b950f2b583690e36;
    override = box.var_16c78d02bcf00cbc;
    active = box.var_9870f882980ab31b;
    uses = box.var_410b736ba41817c2;
    moves = box.var_1c98168ff9213851;
    ping = box.var_7a56e95c47567b86;
    // The past Box model carries its own wooden stand below the crate, so it
    // needs the site lifted to stand on the ground like at the past sites.
    site_origin = box.var_78ed774afe1cc998;
    box_origin = box.origin;
    if ( istrue( active ) )
        trigger function_a2bb1000bb138aff( 0 );
    // Sites marked before the native build were already lifted.
    lift = istrue( box.nd_past_marker ) ? 0 : past_box_lift( box_origin );
    if ( isdefined( site_origin ) )
        box.var_78ed774afe1cc998 = site_origin + ( 0, 0, lift );
    if ( isdefined( box_origin ) )
        box.origin = box_origin + ( 0, 0, lift );
    box.var_b950f2b583690e36 = past;
    box.var_16c78d02bcf00cbc = undefined;
    box.var_97c6497c84d770a = undefined;
    box.var_7a56e95c47567b86 = undefined;
    box.nd_past_box_built = false;
    box thread build_past_box();
    for ( frame = 0; frame < 12 && !istrue( box.nd_past_box_built ); frame++ )
        waitframe();
    if ( !istrue( box.nd_past_box_built ) )
        box notify( #"nd_past_box_abort" );
    candidate = box.var_97c6497c84d770a;
    box.var_b950f2b583690e36 = timeline;
    box.var_16c78d02bcf00cbc = override;
    box.var_410b736ba41817c2 = uses;
    box.var_1c98168ff9213851 = moves;

    if ( isdefined( candidate ) )
    {
        note( "past_box_model", candidate.model ?? "unidentified" );
        if ( istrue( candidate.nd_box_bound ) && candidate.model == "t10_zm_mystery_box_all_fxanim" )
        {
            if ( istrue( active ) )
            {
                // Activation plays the Box's opening states, which can take
                // a few frames while the match is still starting.
                box thread activate_past_box( candidate );
                for ( frame = 0; frame < 100 && !istrue( candidate.nd_box_active ); frame++ )
                    waitframe();
            }
            if ( !istrue( active ) || istrue( candidate.nd_box_active ) )
            {
                if ( isdefined( ping ) )
                    ping function_9f2ac922a6ca86b9();
                stock notify( #"delete_magicbox_pings" );
                free_mystery_box_model( stock );
                register_past_box_site( box, timeline );
                return true;
            }
        }
    }

    box notify( #"nd_past_box_abort" );
    box.var_78ed774afe1cc998 = site_origin;
    box.origin = box_origin;
    box.var_97c6497c84d770a = stock;
    box.var_9870f882980ab31b = active;
    if ( isdefined( box.var_7a56e95c47567b86 ) )
        box.var_7a56e95c47567b86 function_9f2ac922a6ca86b9();
    box.var_7a56e95c47567b86 = ping;
    if ( istrue( active ) )
        trigger namespace_705d991e4db4f3c6::function_de48127d5b3b7e8c();
    if ( isdefined( candidate ) && candidate != stock )
        free_mystery_box_model( candidate );
    if ( !istrue( box.nd_past_box_built ) )
        reason = "native builder did not finish";
    else if ( !isdefined( candidate ) )
        reason = "native builder left no model";
    else if ( istrue( candidate.nd_box_bound ) )
        reason = "past model did not activate";
    else
        reason = "native builder did not bind the past model";
    reason = reason + ( istrue( active ) ? " (active Box)" : " (idle Box)" );
    level.nd_past_box_failure_detail = reason;
    note( "past_box_failure", reason );
    return false;
}

function is_past_box_model( model )
{
    return isdefined( model ) && function_9922b1d39dd0034b( model ) && isdefined( model.model ) && model.model == "t10_zm_mystery_box_all_fxanim";
}

// Height that puts the past Box's stand on the ground at each Nuketown site.
// The ground under the native sites differs, so each was matched in game.
function past_box_lift( origin )
{
    if ( !isdefined( origin ) )
        return 15;
    if ( distance2dsquared( origin, ( 55336, -31142, 0 ) ) < 64 * 64 )
        return 5;   // Spawn, by the truck.
    if ( distance2dsquared( origin, ( 54604, -30045, 0 ) ) < 64 * 64 )
        return 8.5; // Greenhouse.
    return 15;      // Yellow House backyard, and any other site.
}

function build_past_box()
{
    self endon( #"nd_past_box_abort" );
    self namespace_705d991e4db4f3c6::function_ab59e6993557d5b6();
    self.nd_past_box_built = true;
    candidate = self.var_97c6497c84d770a;
    if ( !isdefined( candidate ) )
        return;
    trigger = candidate.var_4cf63ec91b753a3c;
    candidate.nd_box_bound = isdefined( trigger ) && trigger.var_349a0723ed9ac19c == self;
    if ( !isdefined( trigger ) )
        note( "past_box_bind_detail", "no trigger" );
    else if ( !isdefined( trigger.var_349a0723ed9ac19c ) )
        note( "past_box_bind_detail", "trigger has no site" );
    else if ( !candidate.nd_box_bound )
        note( "past_box_bind_detail", "trigger points at another site" );
}

function activate_past_box( candidate )
{
    self endon( #"nd_past_box_abort" );
    self namespace_705d991e4db4f3c6::function_d032ba44d110e870( 1, 0 );
    candidate.nd_box_active = true;
}

function free_mystery_box_model( model )
{
    trigger = model.var_4cf63ec91b753a3c;
    if ( isdefined( trigger ) && trigger != model )
        trigger delete();
    if ( function_9922b1d39dd0034b( model ) )
        model delete();
    else
        model freescriptable();
}
