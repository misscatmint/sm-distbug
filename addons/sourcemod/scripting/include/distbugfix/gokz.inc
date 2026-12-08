#if defined _distbug_gokz_included
	#endinput
#endif
#define _distbug_gokz_included

// Copied from GOKZ's includes, so distbug builds and loads without GOKZ.

#define GOKZ_CORE_LIBRARY      "gokz-core"
#define GOKZ_MODE_OPTION       "GOKZ - Mode" // gC_CoreOptionNames[Option_Mode]
#define GOKZ_JUMPSTATS_LIBRARY "gokz-jumpstats"
#define GOKZ_CHAT_REPORT_OPTION    "GOKZ JS - Chat Report" // a minimum tier, 0 off
#define GOKZ_CONSOLE_REPORT_OPTION "GOKZ JS - Console Report"
#define GOKZ_TIERS_CFG         "cfg/sourcemod/gokz/gokz-jumpstats-tiers.cfg"
#define GOKZ_MAX_JUMP_DISTANCE 500.0 // JS_MAX_JUMP_DISTANCE

enum
{
	Mode_Vanilla = 0,
	Mode_SimpleKZ,
	Mode_KZTimer,
	MODE_COUNT
};

enum
{
	DistanceTier_None = 0,
	DistanceTier_Meh,
	DistanceTier_Impressive,
	DistanceTier_Perfect,
	DistanceTier_Godlike,
	DistanceTier_Ownage,
	DistanceTier_Wrecker,
	DISTANCETIER_COUNT
};

/**
 * Gets the current value of a player's option.
 *
 * @param client        Client index.
 * @param option        Option name.
 * @return              Current value of option, or -1 (int) if option isn't registered.
 */
native any GOKZ_GetOption(int client, const char[] option);

/**
 * Gets whether player's last takeoff was a perfect bunnyhop as adjusted by GOKZ.
 *
 * @param client        Client index.
 * @return              Whether player's last takeoff was a GOKZ perfect b-hop.
 */
native bool GOKZ_GetHitPerf(int client);
