// Nuketown 1.3: a resumed Cursed Survival match through Kronos' own Cursed
// Survival script, without changing any Kronos file. That script decides once,
// in its autoexec, whether it brings Save & Quit and Mr. Peeks Mayhem back, and
// it only goes on when the save slot is Paradox Junction's. A resumed Nuketown
// match has its own slot (zm_nuked_drops_save.gsc). The game reads the save file
// once, at the first question about it: this script asks that first, then names
// Paradox Junction's slot only while it runs that autoexec. Kronos' guard
// level.var_11c90d8820dc7f81 stops its autoexec from running twice.
// New matches have Paradox Junction's slot, and Kronos handles them by itself.
// This script is separate so that, should a Kronos update rename that function,
// only resumed Cursed Survival matches are affected.
#using script_7b40423219e7a186;

autoexec nd_cursed_resume()
{
    if ( getdvar( "mapname" ) != "zm_sat_mantis" && getdvar( "ui_mapname" ) != "zm_sat_mantis" )
        return;
    if ( getdvar( @"hash_a29c4a22748b998f", "" ) != "nuketown_survival" ||
         getdvar( @"hash_da1eb79d992f0e28", "" ) != "zm_rb_r_mod_survival" )
        return;
    if ( isdefined( level.var_11c90d8820dc7f81 ) )
    {
        level.nd_route_result = "csm_ran_first";
        return;
    }
    level.nd_route_save_loaded = function_8eee0591fd5c5449() ? 1 : 0;
    setdvar( @"hash_a29c4a22748b998f", "zm_sat_mantis" );
    namespace_72f24af86aefd63a::function_5c2fcf9dda67fce4();
    setdvar( @"hash_a29c4a22748b998f", "nuketown_survival" );
    level.nd_route_result = "helper_ran_csm";
}
