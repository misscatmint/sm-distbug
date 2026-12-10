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
#define GOKZ_MASTER_OPTION     "GOKZ JS - Master Switch" // 0 off
#define GOKZ_ALWAYS_OPTION     "GOKZ JS - Jumpstats Always" // 1 on
#define GOKZ_SOUND_OPTION      "GOKZ JS - Sounds" // a minimum tier, 0 off
#define GOKZ_TIERS_CFG         "cfg/sourcemod/gokz/gokz-jumpstats-tiers.cfg"
#define GOKZ_SOUNDS_CFG        "cfg/sourcemod/gokz/gokz-jumpstats-sounds.cfg"
#define GOKZ_MAX_JUMP_DISTANCE 500.0 // JS_MAX_JUMP_DISTANCE

enum
{
	Mode_Vanilla = 0,
	Mode_SimpleKZ,
	Mode_KZTimer,
	MODE_COUNT
};

stock char gC_ModeNamesShort[MODE_COUNT][] =
{
	"VNL",
	"SKZ",
	"KZT"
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

/**
 * Emit a sound to a player via GOKZ Core.
 *
 * @param client        Client index.
 * @param sample        Sound file name relative to the "sound" folder.
 * @param volume        Sound volume.
 * @param description   Optional description.
 */
native void GOKZ_EmitSoundToClient(int client, const char[] sample, float volume = SNDVOL_NORMAL, const char[] description = "");
