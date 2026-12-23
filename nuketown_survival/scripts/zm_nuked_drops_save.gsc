// Nuketown 1.3: Save & Quit, in Nuketown's own save file. Kronos keeps one
// saved game per map, so a Nuketown save, a Pre-Nuked save and a regular
// Paradox Junction save used to replace each other. Kronos writes and reads the
// file that its save slot setting (0xa29c4a22748b998f) names: a Nuketown match
// is saved as "nuketown_survival", kronos/saves/nuketown_survival.json, next to
// Paradox Junction's own zm_sat_mantis.json. The match itself always runs in the
// game's own mode and saves that mode.
// After a restart Kronos looks for the saves of its own maps only. Ours is
// remembered as "nuketown_survival=<tag>:<drops>:<options>" in kronos_bo6_var,
// which Kronos' own menu script keeps in kronos/bo6/picks.json. The tag is
// nuketown_survival, nuketown_cursed or nuketown_mayhem; the drops and the two
// options are what the save cannot hold itself (nd_drop_state and
// nd_match_options). zm_nuked_drops_nuketown_post.lua lists and resumes it.
// A new match has Paradox Junction's slot, as Kronos sets it, until it is saved.
// A resumed one has ours, so that nothing can load the other save into it.
// Survival and Cursed Survival both end in the same native callback
// ("save_and_end_game"); it is called unchanged from nd_save_commit.
// Nothing here uses a Kronos script, so a Kronos update cannot unlink it.

autoexec nd_save_register()
{
    if ( getdvar( "mapname" ) != "zm_sat_mantis" && getdvar( "ui_mapname" ) != "zm_sat_mantis" )
        return;
    level.nd_save_calls = 0;
    level.nd_save_mode = "";
    level.nd_save_word = "none";
    level.nd_save_before = "";
    level.nd_save_filled = 0;
    level.nd_save_status = "waiting";
    level.nd_save_slot_wait = 0;
    level.nd_save_slot_restores = 0;
    level.nd_save_slot = getdvar( @"hash_a29c4a22748b998f", "" );
    // Read by the mod's Lua: "0" nothing to save yet, "1" ready, other: no save.
    setdvar( @"nd_save_ready", "off" );
    level thread nd_save_watch();
}

function nd_save_ready()
{
    return isdefined( level.var_2e516cf97e871b87 ) &&
        isdefined( level.var_2e516cf97e871b87[ "save_and_end_game" ] ) &&
        isdefined( level.var_2e516cf97e871b87[ "save_and_end_game" ][ 0 ] );
}

function nd_save_watch()
{
    level endon( #"game_ended" );
    level.nd_save_wait = 0;
    // zm_nuked_drops.gsc decides whether this is a Nuketown match.
    while ( level.nd_save_wait < 480 && ( !isdefined( level.nd_state ) || level.nd_state == "undecided" || !nd_save_ready() ) )
    {
        level.nd_save_wait++;
        wait 0.25;
    }
    if ( !isdefined( level.nd_state ) || level.nd_state != "on" )
        return;
    if ( !nd_save_ready() )
    {
        level.nd_save_status = "native_callback_missing";
        nd_save_record();
        return;
    }
    // Kronos' Cursed Survival save accepts exactly one callback here, so the
    // native one is replaced in place and called from nd_save_commit.
    level.nd_save_original = level.var_2e516cf97e871b87[ "save_and_end_game" ][ 0 ];
    level.var_2e516cf97e871b87[ "save_and_end_game" ][ 0 ] = &nd_save_commit;
    if ( level.var_2e516cf97e871b87[ "save_and_end_game" ][ 0 ] != &nd_save_commit )
    {
        level.nd_save_status = "hook_rejected";
        nd_save_record();
        return;
    }
    level.nd_save_status = "ready";
    setdvar( @"nd_save_ready", "0" );
    nd_save_record();
    while ( true )
    {
        nd_save_slot_guard();
        if ( !level.nd_save_filled && nd_save_has_round() )
        {
            level.nd_save_filled = 1;
            setdvar( @"nd_save_ready", "1" );
            nd_save_record();
        }
        wait 0.25;
    }
}

// The game fills its save when a round ends. A save before that is an empty
// file, and it would replace a good one. The same test as Kronos' own Cursed
// Survival save. A resumed match has the save it was started from.
function nd_save_has_round()
{
    if ( !function_fadc83555f3e1fe8() )
        return false;
    saved_round = function_bf58d097edbbe69a( "save", "round_num" );
    return isdefined( saved_round ) && saved_round >= 1;
}

// Kronos' Cursed Survival save checks that the save slot is Paradox Junction's.
// In a resumed match the Lua names that one just before it asks for a save. If
// Kronos then refuses the save, ours is set back here.
function nd_save_slot_guard()
{
    // The last part: a request Kronos has not answered yet.
    if ( level.nd_save_slot != "nuketown_survival" ||
         getdvar( @"hash_a29c4a22748b998f", "" ) == "nuketown_survival" ||
         getdvarint( @"hash_3542944c39af6cb2", 0 ) > 0 &&
         getdvarint( @"hash_3542944c39af6cb2", 0 ) != getdvarint( @"hash_22e2fd409b215382", 0 ) )
    {
        level.nd_save_slot_wait = 0;
        return;
    }
    level.nd_save_slot_wait++;
    if ( level.nd_save_slot_wait < 6 )
        return;
    level.nd_save_slot_wait = 0;
    level.nd_save_slot_restores++;
    nd_save_release();
    nd_save_record();
}

// The match goes on with the slot it was started with.
function nd_save_release()
{
    setdvar( @"hash_a29c4a22748b998f", level.nd_save_slot );
}

// As is_mr_peeks_mayhem in zm_nuked_drops.gsc: Kronos keeps the Cursed Survival
// game mode while Mayhem runs.
function nd_save_mayhem()
{
    if ( getdvar( @"hash_7bc9dcdec9171781", "" ) == "zm_sat_mantis" )
        return getdvarint( @"hash_c275a6196ec42d5f", 0 ) == 1;
    load_token = getdvar( @"hash_89cdd504cc46b123", "" );
    return load_token != "" && getdvar( @"hash_c4b72492e1380ab4", "0" ) == "1" &&
        getdvar( @"hash_62cbd2fb71a5f387", "0" ) == "1" &&
        getdvar( @"hash_6277c0fb7148f4fc", "" ) == "zm_sat_mantis" &&
        getdvar( @"hash_514a6ae7e5a1e22a", "" ) == load_token;
}

// The entry of the Nuketown save in Kronos' list, "" without one.
function nd_save_listed()
{
    entries = strtok( getdvar( "kronos_bo6_var", "" ), ";" );
    for ( i = 0; i < entries.size; i++ )
    {
        words = strtok( entries[ i ], "=" );
        if ( words.size == 2 && words[ 0 ] == "nuketown_survival" )
            return words[ 1 ];
    }
    return "";
}

// Our entry goes last, because Kronos cuts a full list from the front. Every
// other entry stays as it is. An empty word takes ours out.
function nd_save_list( word )
{
    entries = strtok( getdvar( "kronos_bo6_var", "" ), ";" );
    text = "";
    for ( i = 0; i < entries.size; i++ )
    {
        words = strtok( entries[ i ], "=" );
        if ( words.size < 1 || words[ 0 ] != "nuketown_survival" )
            text = text + entries[ i ] + ";";
    }
    if ( word != "" )
        text = text + "nuketown_survival=" + word + ";";
    setdvar( "kronos_bo6_var", text );
}

function nd_save_commit( value )
{
    level.nd_save_calls++;
    level.nd_save_mode = getdvar( @"hash_da1eb79d992f0e28", "" );
    word = "";
    if ( level.nd_save_mode == "zm_rb_survival" )
        word = "nuketown_survival";
    if ( level.nd_save_mode == "zm_rb_r_mod_survival" )
        word = nd_save_mayhem() ? "nuketown_mayhem" : "nuketown_cursed";
    if ( word == "" || !nd_save_has_round() )
    {
        // The Lua does not ask for a save here; should something else do it,
        // the match goes on and the last Nuketown save stays as it is.
        level.nd_save_status = word == "" ? "refused_unknown_mode" : "refused_nothing_to_save";
        nd_save_release();
        nd_save_record();
        return;
    }
    word = word + ":" + getdvar( @"nd_drop_state", "v1_0" ) + ":" + getdvar( @"nd_match_options", "11" );
    level.nd_save_before = nd_save_listed();
    level.nd_save_word = word;
    nd_save_list( word );
    setdvar( @"hash_a29c4a22748b998f", "nuketown_survival" );
    if ( getdvar( @"hash_a29c4a22748b998f", "" ) != "nuketown_survival" || nd_save_listed() != word )
    {
        level.nd_save_status = "refused_no_own_slot";
        nd_save_undo();
        return;
    }
    self [[ level.nd_save_original ]]( value );
    level.nd_save_status = "native_save_called";
    nd_save_record();
    level thread nd_save_settle();
}

function nd_save_undo()
{
    nd_save_list( level.nd_save_before );
    nd_save_release();
    nd_save_record();
}

// The native save sets both of these as soon as it accepts. If neither is set,
// nothing was written and the match goes on.
function nd_save_settle()
{
    wait 1;
    if ( level.var_e3805050a2c5f924 || level.var_c5c2570873b080b2 )
    {
        level.nd_save_status = "saved_match_ending";
        nd_save_record();
        return;
    }
    level.nd_save_status = "native_save_refused";
    nd_save_undo();
}

function nd_save_record()
{
    nengine_store_set( "nuked_drops", "save_status", level.nd_save_status );
    nengine_store_set( "nuked_drops", "save_calls", level.nd_save_calls );
    nengine_store_set( "nuked_drops", "save_filled", level.nd_save_filled );
    nengine_store_set( "nuked_drops", "save_mode_seen", level.nd_save_mode == "" ? "none" : level.nd_save_mode );
    nengine_store_set( "nuked_drops", "save_word", level.nd_save_word );
    nengine_store_set( "nuked_drops", "save_listed", nd_save_listed() == "" ? "none" : nd_save_listed() );
    nengine_store_set( "nuked_drops", "save_slot_start", level.nd_save_slot == "" ? "none" : level.nd_save_slot );
    nengine_store_set( "nuked_drops", "save_slot_now", getdvar( @"hash_a29c4a22748b998f", "none" ) );
    nengine_store_set( "nuked_drops", "save_load", getdvar( @"hash_89cdd504cc46b123", "none" ) );
    nengine_store_set( "nuked_drops", "save_slot_restores", level.nd_save_slot_restores );
    nengine_store_set( "nuked_drops", "save_csm_status", getdvar( @"hash_ed9b0e46d505c12f", "none" ) );
    nengine_store_set( "nuked_drops", "save_route", isdefined( level.nd_route_result ) ? level.nd_route_result : "none" );
    nengine_store_save( "nuked_drops", "runtime" );
}
