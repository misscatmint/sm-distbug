
#include <sourcemod>
#include <sdktools>
#include <sdkhooks>
#include <clientprefs>
#include <dhooks>
#include <colors>

#pragma newdecls required
#pragma semicolon 1

#if defined DEBUG
#define DEBUG_CHAT PrintToChat
#define DEBUG_CHATALL PrintToChatAll
#define DEBUG_CONSOLE PrintToConsole
#else
stock void DEBUG_CHAT(any ...) {}
stock void DEBUG_CHATALL(any ...) {}
stock void DEBUG_CONSOLE(any ...) {}
#endif

#include <gamechaos>
#include <distbugfix>
#include <distbugfix/gokz>

char g_jumpTypes[JumpType][] = {
	"NONE",
	"LJ",
	"WJ",
	"LAJ",
	"LAG",
	"BH",
	"MBH",
	"DBH",
	"LAH",
	"JB",
	"LBH",
	"LWJ",
	"FL",
};

stock char g_szStrafeType[StrafeType][] = {
	"$", // STRAFETYPE_OVERLAP
	".", // STRAFETYPE_NONE
	
	"|", // STRAFETYPE_LEFT
	"#", // STRAFETYPE_OVERLAP_LEFT
	"H", // STRAFETYPE_NONE_LEFT
	
	"|", // STRAFETYPE_RIGHT
	"#", // STRAFETYPE_OVERLAP_RIGHT
	"H", // STRAFETYPE_NONE_RIGHT
};

stock char g_szStrafeTypeColour[][] = {
	"<font color='#FF00FF'>|", // overlap
	"<font color='#000000'>|", // none
	"<font color='#FFFFFF'>|", // left
	"<font color='#00BFBF'>|", // overlap_left
	"<font color='#408040'>|", // none_left
	"<font color='#FFFFFF'>|", // right
	"<font color='#00BFBF'>|", // overlap_right
	"<font color='#408040'>|", // none_right
};

stock bool g_jumpTypePrintable[JumpType] = {
	false, // JUMPTYPE_NONE,
	
	true, // longjump
	true, // weirdjump
	true, // ladderjump
	true, // ladder glide
	true, // bunnyhop
	true, // multi bunnyhop
	true, // drop bunnyhop
	true, // ladderhop
	true, // jumpbug
	true, // lowpre bunnyhop
	true, // lowpre weirdjump
	true, // fall
};

stock char g_jumpDirString[JumpDir][] = {
	"Forwards",
	"Backwards",
	"Sideways",
	"Sideways"
};

stock int g_jumpDirForwardButton[JumpDir] = {
	IN_FORWARD,
	IN_BACK,
	IN_MOVELEFT,
	IN_MOVERIGHT,
};

stock int g_jumpDirLeftButton[JumpDir] = {
	IN_MOVELEFT,
	IN_MOVERIGHT,
	IN_BACK,
	IN_FORWARD,
};

stock int g_jumpDirRightButton[JumpDir] = {
	IN_MOVERIGHT,
	IN_MOVELEFT,
	IN_FORWARD,
	IN_BACK,
};

bool g_lateLoad;

PlayerData g_pd[MAXPLAYERS + 1];
PlayerData g_failstatPD[MAXPLAYERS + 1];
TickRecord g_tickRing[MAXPLAYERS + 1][MAX_RUNUP_TICKS];
ArrayList g_jumpTicks[MAXPLAYERS + 1]; // TickRecords
ArrayList g_strafes[MAXPLAYERS + 1]; // Strafes
char g_speedMarks[MAXPLAYERS + 1][MAX_TICKS + 1]; // one past the graph, which a cut graph's last column shows
float g_hudGraphExpiry[MAXPLAYERS + 1];
int g_hudGraphSends[MAXPLAYERS + 1];
int g_beamSprite;

ConVar g_gravity;
ConVar g_maxvelocity;

ConVar g_jumpRange[JumpType][2];

#include "distbugfix/clientprefs.sp"
#include "distbugfix/airaccelerate.sp"
#include "distbugfix/teleport.sp"
#include "distbugfix/report.sp"
#include "distbugfix/gokz.sp"

public Plugin myinfo =
{
	name = "Distance Bug Fix",
	author = "GameChaos, catmint",
	description = "Fixes longjump distance bug",
	version = DISTBUG_VERSION,
	url = "https://github.com/misscatmint/sm-distbug"
};

public APLRes AskPluginLoad2(Handle myself, bool late, char[] error, int err_max)
{
	g_lateLoad = late;
	MarkNativeAsOptional("GOKZ_GetOption");
	MarkNativeAsOptional("GOKZ_GetHitPerf");
	MarkNativeAsOptional("GOKZ_EmitSoundToClient");
	
	return APLRes_Success;
}

public void OnPluginStart()
{
	RegConsoleCmd("sm_distbug", Command_Distbug, "Toggle distbug on/off.");
	RegConsoleCmd("sm_distbugversion", Command_Distbugversion, "Print distbug version.");
	
	RegConsoleCmd("sm_distbugbeam", CommandBeam, "Toggle jump beam.");
	RegConsoleCmd("sm_distbugveerbeam", CommandVeerbeam, "Toggle veer beam.");
	RegConsoleCmd("sm_distbughudgraph", CommandHudgraph, "Toggle hud strafe graph.");
	RegConsoleCmd("sm_strafestats", CommandStrafestats, "Toggle distbug strafestats.");
	RegConsoleCmd("sm_distbugstrafegraph", CommandStrafegraph, "Toggle console strafe graph.");
	RegConsoleCmd("sm_distbugadvchat", CommandAdvchat, "Toggle advanced chat stats.");
	RegConsoleCmd("sm_distbugalways", CommandAlways, "Toggle printing every jump.");
	RegConsoleCmd("sm_distbughelp", CommandHelp, "Distbug command list.");
	
	g_gravity = FindConVar("sv_gravity");
	g_maxvelocity = FindConVar("sv_maxvelocity");
	
	g_jumpRange[JUMPTYPE_LJ][0] = CreateConVar("distbug_lj_min_dist", "210.0");
	g_jumpRange[JUMPTYPE_LJ][1] = CreateConVar("distbug_lj_max_dist", "310.0");
	
	g_jumpRange[JUMPTYPE_WJ][0] = CreateConVar("distbug_wj_min_dist", "210.0");
	g_jumpRange[JUMPTYPE_WJ][1] = CreateConVar("distbug_wj_max_dist", "390.0");
	
	g_jumpRange[JUMPTYPE_LAJ][0] = CreateConVar("distbug_laj_min_dist", "70.0");
	g_jumpRange[JUMPTYPE_LAJ][1] = CreateConVar("distbug_laj_max_dist", "250.0");
	
	g_jumpRange[JUMPTYPE_BH][0] = CreateConVar("distbug_bh_min_dist", "210.0");
	g_jumpRange[JUMPTYPE_BH][1] = CreateConVar("distbug_bh_max_dist", "390.0");
	
	for (int i = 0; i < 2; i++)
	{
		g_jumpRange[JUMPTYPE_MBH][i] = g_jumpRange[JUMPTYPE_BH][i];
		g_jumpRange[JUMPTYPE_DBH][i] = g_jumpRange[JUMPTYPE_BH][i];
		g_jumpRange[JUMPTYPE_JB][i] = g_jumpRange[JUMPTYPE_BH][i];
		g_jumpRange[JUMPTYPE_LAH][i] = g_jumpRange[JUMPTYPE_LAJ][i];
		g_jumpRange[JUMPTYPE_LAG][i] = g_jumpRange[JUMPTYPE_LAJ][i];
		g_jumpRange[JUMPTYPE_LBH][i] = g_jumpRange[JUMPTYPE_BH][i];
		g_jumpRange[JUMPTYPE_LWJ][i] = g_jumpRange[JUMPTYPE_WJ][i];
		g_jumpRange[JUMPTYPE_FALL][i] = g_jumpRange[JUMPTYPE_WJ][i];
	}
	
	AutoExecConfig(.name = DISTBUG_CONFIG_NAME);
	
	HookEvent("player_jump", Event_PlayerJump);
	HookEvent("player_spawn", Event_PlayerSpawn);
	
	for (int client = 0; client <= MAXPLAYERS; client++)
	{
		g_jumpTicks[client] = new ArrayList(sizeof(TickRecord));
		g_strafes[client] = new ArrayList(sizeof(Strafe));
	}

	OnPluginStart_Clientprefs();
	OnPluginStart_AirAccelerate();
	OnPluginStart_Teleport();
	if (g_lateLoad)
	{
		for (int client = 1; client <= MaxClients; client++)
		{
			if (GCIsValidClient(client))
			{
				OnClientPutInServer(client);
			}
			if (IsClientConnected(client) && AreClientCookiesCached(client))
			{
				OnClientCookiesCached(client);
			}
		}
	}
}

public void OnMapStart()
{
	g_beamSprite = PrecacheModel("materials/sprites/laserbeam.vmt");
	OnMapStart_GOKZ();
}

public void OnClientConnected(int client)
{
	PlayerData empty;
	g_pd[client] = empty;
	g_failstatPD[client] = empty;
	for (int i = 0; i < MAX_RUNUP_TICKS; i++)
	{
		g_tickRing[client][i].tickCount = -1;
	}
	OnClientConnected_Clientprefs(client);
}

public void Event_PlayerSpawn(Event event, const char[] name, bool dontBroadcast)
{
	int client = GetClientOfUserId(event.GetInt("userid"));
	ResetJump(g_pd[client]);
	g_pd[client].hitHeadWhileRising = false;
	g_pd[client].crouchbugTick = -1;
	g_pd[client].lastTeleportTick = g_pd[client].tickCount;
	for (int i = 0; i < MAX_RUNUP_TICKS; i++)
	{
		g_tickRing[client][i].tickCount = -1;
	}
}

public void OnClientPutInServer(int client)
{
	SDKHook(client, SDKHook_PostThinkPost, PlayerPostThink);
	OnClientPutInServer_Teleport(client);
	g_pd[client].tickCount = 0;
	g_pd[client].crouchbugTick = -1;
	g_hudGraphExpiry[client] = 0.0;
}

public void OnClientCookiesCached(int client)
{
	OnClientCookiesCached_Clientprefs(client);
}

public void Event_PlayerJump(Event event, const char[] name, bool dontBroadcast)
{
	int client = GetClientOfUserId(event.GetInt("userid"));
	if (GCIsValidClient(client, true))
	{
		g_pd[client].airFromJump = true;
		g_pd[client].lastJumpTick = g_pd[client].tickCount;
		// A press that leaves the player on the ladder came inside the grab's window and starts its glide, not a jump.
		if (g_pd[client].movetype == MOVETYPE_LADDER && GetEntityMoveType(client) == MOVETYPE_LADDER)
		{
			return;
		}
		char typeReason[64];
		JumpType jumpType = GetJumpType(client, g_pd[client], typeReason, sizeof(typeReason));
		if (jumpType == JUMPTYPE_JB && g_pd[client].trackingJump)
		{
			OnPlayerLanded(client, g_pd[client], g_failstatPD[client], true);
		}
		OnPlayerJumped(client, g_pd[client], jumpType);
		g_pd[client].takeoffPending = true;
		strcopy(g_pd[client].jumpTypeReason, sizeof(PlayerData::jumpTypeReason), typeReason);
		
		g_pd[client].lastGroundPosWalkedOff = false;
	}
}

public Action Command_Distbugversion(int client, int args)
{
	ReplyToCommand(client, "Distbugfix version: %s", DISTBUG_VERSION);
	return Plugin_Handled;
}

public Action Command_Distbug(int client, int args)
{
	ToggleSetting(client, SETTINGS_DISTBUG_ENABLED);
	CPrintToChat(client, "%s Distbug has been %s", CHAT_PREFIX,
		IsSettingEnabled(client, SETTINGS_DISTBUG_ENABLED) ? "enabled." : "disabled.");
	
	return Plugin_Handled;
}

public Action CommandBeam(int client, int args)
{
	ToggleSetting(client, SETTINGS_SHOW_JUMP_BEAM);
	CPrintToChat(client, "%s Jump beam has been %s", CHAT_PREFIX,
		IsSettingEnabled(client, SETTINGS_SHOW_JUMP_BEAM) ? "enabled." : "disabled.");
	
	return Plugin_Handled;
}

public Action CommandVeerbeam(int client, int args)
{
	ToggleSetting(client, SETTINGS_SHOW_VEER_BEAM);
	CPrintToChat(client, "%s Veer beam has been %s", CHAT_PREFIX,
		IsSettingEnabled(client, SETTINGS_SHOW_VEER_BEAM) ? "enabled." : "disabled.");
	
	return Plugin_Handled;
}

public Action CommandHudgraph(int client, int args)
{
	ToggleSetting(client, SETTINGS_SHOW_HUD_GRAPH);
	CPrintToChat(client, "%s Hud stats have been %s", CHAT_PREFIX,
		IsSettingEnabled(client, SETTINGS_SHOW_HUD_GRAPH) ? "enabled." : "disabled.");
	
	return Plugin_Handled;
}

public Action CommandStrafestats(int client, int args)
{
	ToggleSetting(client, SETTINGS_DISABLE_STRAFE_STATS);
	CPrintToChat(client, "%s Strafe stats have been %s", CHAT_PREFIX,
		IsSettingEnabled(client, SETTINGS_DISABLE_STRAFE_STATS) ? "disabled." : "enabled.");
	
	return Plugin_Handled;
}

public Action CommandStrafegraph(int client, int args)
{
	ToggleSetting(client, SETTINGS_DISABLE_STRAFE_GRAPH);
	CPrintToChat(client, "%s Console strafe graph has been %s", CHAT_PREFIX,
		IsSettingEnabled(client, SETTINGS_DISABLE_STRAFE_GRAPH) ? "disabled." : "enabled.");
	
	return Plugin_Handled;
}

public Action CommandAdvchat(int client, int args)
{
	ToggleSetting(client, SETTINGS_ADV_CHAT_STATS);
	CPrintToChat(client, "%s Advanced chat stats have been %s", CHAT_PREFIX,
		IsSettingEnabled(client, SETTINGS_ADV_CHAT_STATS) ? "enabled." : "disabled.");
	
	return Plugin_Handled;
}

public Action CommandAlways(int client, int args)
{
	ToggleSetting(client, SETTINGS_ALWAYS_PRINT);
	CPrintToChat(client, "%s {g}You have %s always-on distbug.", CHAT_PREFIX,
		IsSettingEnabled(client, SETTINGS_ALWAYS_PRINT) ? "enabled" : "disabled");

	return Plugin_Handled;
}

public Action CommandHelp(int client, int args)
{
	CPrintToChat(client, "%s Look in the console for a list of distbug commands!", CHAT_PREFIX);
	PrintToConsole(client, "%s", "Distbug command list:\n" ...\
		"sm_distbug            - Toggle distbug on/off.\n" ...\
		"sm_distbugversion     - Print distbug version.\n" ...\
		"sm_distbugbeam        - Toggle jump beam.\n" ...\
		"sm_distbugveerbeam    - Toggle veer beam.\n" ...\
		"sm_distbughudgraph    - Toggle hud strafe graph.\n" ...\
		"sm_strafestats        - Toggle distbug strafestats.\n" ...\
		"sm_distbugstrafegraph - Toggle console strafe graph.\n" ...\
		"sm_distbugadvchat     - Toggle advanced chat stats.\n" ...\
		"sm_distbugalways      - Toggle printing every jump.\n" ...\
		"sm_distbughelp        - Distbug command list.");
	PrintToConsole(client, "%s", "\nStrafe keys:\n" ...\
		"W: (or S: A: D:)  forward key\n" ...\
		"L: R:  █  key held            .  no movement in this direction\n" ...\
		"       ^  left the surface    v  landed or grabbed a ladder\n" ...\
		"       \\  walked off\n" ...\
		"       >  the jump continued past the first 150 ticks\n" ...\
		"       In the air:\n" ...\
		"       $  both keys, not moving\n" ...\
		"       #  both keys, still moving in this direction\n" ...\
		"       H  no keys, still moving in this direction");
	PrintToConsole(client, "%s", "\nMouse movement/speed:\n" ...\
		"L: R:  █  turning in this direction\n" ...\
		"S:     =  on target           -  too slow\n" ...\
		"       +  too fast            *  a wall changed your speed\n" ...\
		"       .  nothing to judge\n" ...\
		"       On the ground or a ladder, = means turning at least half as fast as takeoff needs");
	PrintToConsole(client, "%s", "\nColumns:\n" ...\
		"Sync       % of the strafe's ticks where your speed went up\n" ...\
		"Gain (+N)  speed gained, and in brackets from pushes and triggers\n" ...\
		"Loss (-N)  speed lost, and in brackets to pushes and triggers\n" ...\
		"           (walls count in Gain and Loss)\n" ...\
		"Max        top speed in the strafe\n" ...\
		"Airtime    how long the strafe lasted, in seconds\n" ...\
		"BA         bad angle: keys held, speed didn't change\n" ...\
		"OL         both strafe keys held, cancelling out\n" ...\
		"DA         no movement keys held\n" ...\
		"Width      degrees you turned\n" ...\
		"AvgGain    gain per tick\n" ...\
		"GainEff    gain as a % of the best possible\n" ...\
		"AngRatio   your angle: 0 best, down to -1 too slow, up to 1 too fast\n" ...\
		"...        more strafes than the table lists, still counted in the totals");
	// Two prints, since PrintToConsole cuts a message after 1021 bytes.
	PrintToConsole(client, "%s", "\nReport:\n" ...\
		"Block          block distance, on block jumps\n" ...\
		"Edge           how far from the block's edge you were at takeoff\n" ...\
		"Landing Edge   how far past the landing block's edge you landed\n" ...\
		"Miss           how far short of the landing block's edge you fell\n" ...\
		"Pre            speed when you jumped\n" ...\
		"Max            top speed in the air\n" ...\
		"Height         highest point above takeoff, or for a LAG above the floor it\n" ...\
		"               started on\n" ...\
		"Release        ticks from takeoff to letting go of the forward key (- early, + late,\n" ...\
		"               ✗ more than 10 late)\n" ...\
		"Tick           ✓ jumped on the first tick after landing, +N that many ticks later,\n" ...\
		"               (perf) or green in chat when your mode still counted a perf\n" ...\
		"Attached       seconds from grabbing the ladder to leaving it, up to 10 (LAJ, LAG)\n" ...\
		"Grab           ticks from your jump to grabbing the ladder on a LAG (+ grabbed\n" ...\
		"               after jumping, within 10, ✓ same tick, - jumped after grabbing)");
	PrintToConsole(client, "%s", "Airpath        your path's length over the straight distance (1 is straight)\n" ...\
		"Deviation      how far sideways you landed from a straight jump\n" ...\
		"Airtime        seconds in the air\n" ...\
		"Offset         how much higher (+) or lower (-) you landed than you jumped,\n" ...\
		"               or for a LAG than the floor it started on\n" ...\
		"Crouched       seconds ducked right before landing / in the whole jump\n" ...\
		"Jumpoff Angle  degrees between where you looked at takeoff and where you went\n" ...\
		"Stamina        jump fatigue when you jumped: your upward speed was that % lower (VNL)");
	PrintToConsole(client, "%s", "\nHUD graph (sm_distbughudgraph), one column per air tick:\n" ...\
		"L R  white   key held, moving that way\n" ...\
		"     teal    both keys, still moving that way\n" ...\
		"     green   no keys, still moving that way\n" ...\
		"     magenta both keys, not moving\n" ...\
		"M    amber turning right, blue turning left\n" ...\
		"S    mint on target, violet too fast, yellow too slow,\n" ...\
		"     dark grey a wall changed your speed\n" ...\
		"...  the jump continued past the first 150 ticks");
	PrintToConsole(client, "%s", "\nBeams (sm_distbugbeam, sm_distbugveerbeam), shown for 5 seconds:\n" ...\
		"Jump beam  your path, drawn at takeoff height, one piece per tick:\n" ...\
		"           amber same speed, green gained, magenta lost,\n" ...\
		"           blue ducking\n" ...\
		"Veer beam  white from takeoff to landing, magenta and green split it\n" ...\
		"           along the map's grid. The shorter one is your Deviation");
	return Plugin_Handled;
}

public Action OnPlayerRunCmd(int client, int& buttons, int& impulse, float vel[3], float angles[3], int& weapon, int& subtype, int& cmdnum, int& tickcount, int& seed, int mouse[2])
{
	if (!GCIsValidClient(client, true))
	{
		return Plugin_Continue;
	}
	
	// Read before the move, which applies a base velocity set by an output and clears it, as GOKZ reads it.
	float baseVelocity[3];
	GetEntPropVector(client, Prop_Data, "m_vecBaseVelocity", baseVelocity);
	if (FloatAbs(baseVelocity[0]) > EPSILON || FloatAbs(baseVelocity[1]) > EPSILON || FloatAbs(baseVelocity[2]) > EPSILON)
	{
		g_pd[client].lastPushTick = g_pd[client].tickCount;
	}
	
	return Plugin_Continue;
}

public void PlayerPostThink(int client)
{
	if (!GCIsValidClient(client, true))
	{
		return;
	}
	
	int flags = GetEntityFlags(client);
	// Playback can rewrite a fake client's flags, as GOKZ replays drop FL_ONGROUND when ducked, and its ground entity stays right.
	if (IsFakeClient(client))
	{
		flags = GetEntPropEnt(client, Prop_Data, "m_hGroundEntity") != -1 ? flags | FL_ONGROUND : flags & ~FL_ONGROUND;
	}
	g_pd[client].lastButtons = g_pd[client].buttons;
	g_pd[client].buttons = GetClientButtons(client);
	g_pd[client].lastFlags = g_pd[client].flags;
	g_pd[client].flags = flags;
	g_pd[client].lastPosition = g_pd[client].position;
	g_pd[client].lastAngles   = g_pd[client].angles;
	g_pd[client].lastVelocity = g_pd[client].velocity;
	GetClientAbsOrigin(client, g_pd[client].position);
	g_pd[client].angles = g_pd[client].moveAngles;
	GCGetClientVelocity(client, g_pd[client].velocity);
	// A teleport after this tick's move ends the jump with this tick, as the move left the player.
	bool teleportedAfterMove = g_pd[client].teleportedAfterMove;
	if (teleportedAfterMove)
	{
		SwapTeleported(g_pd[client]);
	}
	GetEntPropVector(client, Prop_Send, "m_vecLadderNormal", g_pd[client].ladderNormal);
	
	// Read first, so the tick that leaves a ladder counts as the first in the air.
	g_pd[client].lastMovetype = g_pd[client].movetype;
	g_pd[client].movetype = GetEntityMoveType(client);
	// GOKZ's replays put a bot on a ladder before its move and the move drops it off, so its ladder ticks read as walking.
	bool lastBotLadder = g_pd[client].botLadder;
	g_pd[client].botLadder = IsFakeClient(client)
		&& g_pd[client].moveStartMovetype == MOVETYPE_LADDER
		&& g_pd[client].movetype != MOVETYPE_LADDER
		&& g_pd[client].lastMovetype != MOVETYPE_LADDER;
	if (g_pd[client].botLadder)
	{
		g_pd[client].lastGroundPosWalkedOff = false;
	}
	if (g_pd[client].movetype == MOVETYPE_LADDER)
	{
		// Jump held inside the window a grab opens leaves the speed untouched, which is a ladder glide.
		bool gliding = g_pd[client].lastJumpHeldTick == g_pd[client].tickCount
			&& GetEntPropFloat(client, Prop_Data, "m_ignoreLadderJumpTime") > GetGameTime();
		bool grabbed = g_pd[client].lastMovetype != MOVETYPE_LADDER;
		bool jumped = g_pd[client].lastJumpTick == g_pd[client].tickCount;
		if (grabbed)
		{
			g_pd[client].ladderGrabTick = g_pd[client].tickCount;
		}
		g_pd[client].ladderGlide = gliding && (grabbed || jumped || g_pd[client].ladderGlide);
	}

	if (flags & FL_ONGROUND)
	{
		g_pd[client].framesInAir = 0;
		g_pd[client].framesOnGround++;
	}
	else if (g_pd[client].movetype != MOVETYPE_LADDER && !g_pd[client].botLadder)
	{
		g_pd[client].framesInAir++;
		g_pd[client].framesOnGround = 0;
	}
	g_pd[client].stamina = GCGetClientStamina(client);
	g_pd[client].gravity = GetEntityGravity(client);
	// The engine's ladder code leaves entity gravity at 0, which means 1.
	if (g_pd[client].gravity == 0.0)
	{
		g_pd[client].gravity = 1.0;
	}
	
	// LJ stuff
	RecordTick(g_pd[client]);

	if (g_pd[client].movetype == MOVETYPE_NOCLIP)
	{
		g_pd[client].lastNoclipTick = g_pd[client].tickCount;
	}
	bool walkedOff;
	if (g_pd[client].framesInAir == 1 && !g_pd[client].airFromJump
		&& !g_pd[client].botLadder && !lastBotLadder)
	{
		g_pd[client].lastGroundPos = g_pd[client].lastPosition;
		g_pd[client].lastGroundPosWalkedOff = true;
		walkedOff = true;
	}

	if (!g_pd[client].trackingJump
		&& g_pd[client].movetype == MOVETYPE_WALK
		&& g_pd[client].lastMovetype == MOVETYPE_LADDER)
	{
		// Held to the window's end, a glide dismounts without rising, which stays a LAJ.
		bool glided = g_pd[client].ladderGlide && g_pd[client].velocity[2] > 0.0;
		OnPlayerJumped(client, g_pd[client], glided ? JUMPTYPE_LAG : JUMPTYPE_LAJ);
		g_pd[client].lastGroundPosWalkedOff = false;
		g_pd[client].airFromJump = true;
	}

	if (flags & FL_ONGROUND && g_pd[client].movetype != MOVETYPE_LADDER)
	{
		g_pd[client].floorPos = g_pd[client].position;
	}

	// A teleport into the air is no walk-off.
	if (walkedOff
		&& !g_pd[client].trackingJump
		&& g_pd[client].movetype == MOVETYPE_WALK
		&& g_pd[client].lastMovetype != MOVETYPE_LADDER
		&& g_pd[client].lastTeleportTick != g_pd[client].tickCount)
	{
		OnPlayerJumped(client, g_pd[client], JUMPTYPE_FALL);
		// It left the ground where the last ground tick ended.
		SetTakeoff(client, g_pd[client], g_pd[client].lastPosition, g_pd[client].velocity);
	}

	if (g_pd[client].framesOnGround == 1)
	{
		TrackJump(client, g_pd[client], g_failstatPD[client]);
		OnPlayerLanded(client, g_pd[client], g_failstatPD[client]);
	}

	if (g_pd[client].trackingJump)
	{
		TrackJump(client, g_pd[client], g_failstatPD[client]);
	}
	if (teleportedAfterMove)
	{
		if (g_pd[client].trackingJump)
		{
			EndJumpAtTeleport(client, g_pd[client], g_failstatPD[client], g_pd[client].position);
		}
		SwapTeleported(g_pd[client]);
	}

	g_tickRing[client][g_pd[client].tickCount % MAX_RUNUP_TICKS] = g_pd[client].tick;
	if (g_pd[client].tick.contact)
	{
		g_pd[client].airFromJump = false;
	}
	g_pd[client].tickCall.called = false;
	g_pd[client].takeoffPending = false;
	g_pd[client].tickFloorHit = false;
	g_pd[client].tickMoveCalled = false;
	g_pd[client].tickTouched = false;
	g_pd[client].tickSideTouched = false;
	g_pd[client].tickCount++;
	
	
#if defined(DEBUG)
	SetHudTextParams(-1.0, 0.2, 0.02, 255, 255, 255, 255, 0, 0.0, 0.0, 0.0);
	ShowHudText(client, -1, "pos: %f %f %f", g_pd[client].position[0], g_pd[client].position[1], g_pd[client].position[2]);
#endif
}

void RecordTick(PlayerData pd)
{
	pd.tick.tickCount = pd.tickCount;
	pd.tick.call = pd.tickCall;
	pd.tick.buttons = pd.buttons;
	pd.tick.forwardmove = pd.forwardmove;
	pd.tick.sidemove = pd.sidemove;
	pd.tick.yawDiff = GCNormaliseYaw(pd.angles[1] - pd.lastAngles[1]);
	pd.tick.speed = GCGetVectorLength2D(pd.velocity);
	pd.tick.extGain = 0.0;
	pd.tick.collisionGain = 0.0;
	pd.tick.moved = false;
	if (pd.tickCall.called)
	{
		pd.tick.extGain = GCGetVectorLength2D(pd.tickCall.velocityPre) - GCGetVectorLength2D(pd.lastVelocity);
		pd.tick.collisionGain = pd.tick.speed - GCGetVectorLength2D(pd.tickCall.velocityPost);
		pd.tick.moved = pd.tickCall.velocityPost[0] != pd.velocity[0]
			|| pd.tickCall.velocityPost[1] != pd.velocity[1];
	}
	pd.tick.ducked = !!(pd.flags & FL_DUCKING);
	pd.tick.ladder = pd.movetype == MOVETYPE_LADDER || pd.botLadder;
	pd.tick.contact = pd.tick.ladder || !!(pd.flags & FL_ONGROUND);
	pd.tick.jumped = pd.airFromJump;
}

void SetJumpTick(int client, int index, TickRecord tick)
{
	if (index >= g_jumpTicks[client].Length)
	{
		g_jumpTicks[client].Resize(index + 1);
	}
	g_jumpTicks[client].SetArray(index, tick);
}

void BuildRunup(int client, PlayerData pd)
{
	pd.runupTicks = 0;
	pd.runupPrevKnown = false;
	bool ladder = IsLadderJump(pd.jumpType) || pd.jumpType == JUMPTYPE_LAH;
	pd.ladderTicks = ladder ? pd.tickCount - pd.ladderGrabTick : 0;
	int first = pd.tickCount;
	for (int tick = pd.tickCount - 1; tick >= 0 && tick >= pd.tickCount - MAX_RUNUP_TICKS; tick--)
	{
		TickRecord record;
		record = g_tickRing[client][tick % MAX_RUNUP_TICKS];
		if (record.tickCount != tick)
		{
			break;
		}

		bool cut = (record.call.called && record.jumped)
			|| (!record.call.called && !record.ladder && record.speed == 0.0);
		if (ladder)
		{
			cut = tick < pd.ladderGrabTick;
		}
		else if (!cut && pd.runupTicks >= RUNUP_TICKS)
		{
			cut = !(pd.jumpType == JUMPTYPE_WJ && record.call.called);
		}
		if (cut)
		{
			pd.runupPrevKnown = true;
			pd.runupPrevAir = record.call.called;
			pd.runupPrevContact = record.contact;
			break;
		}
		pd.runupTicks++;
		first = tick;
	}
	for (int tick = first; tick < pd.tickCount; tick++)
	{
		SetJumpTick(client, tick - first, g_tickRing[client][tick % MAX_RUNUP_TICKS]);
	}

	pd.forwardButton = g_jumpDirForwardButton[pd.jumpDir];
	if (IsLadderJump(pd.jumpType))
	{
		pd.forwardButton = IN_FORWARD;
		// The key comes from the stay's last RUNUP_TICKS ticks, however much of it the run-up shows.
		for (int i = pd.runupTicks - 1; i >= 0 && i >= pd.runupTicks - RUNUP_TICKS; i--)
		{
			TickRecord tick;
			g_jumpTicks[client].GetArray(i, tick);
			if (!tick.ladder)
			{
				break;
			}
			if (tick.buttons & (IN_FORWARD | IN_BACK))
			{
				pd.forwardButton = (tick.buttons & IN_FORWARD) ? IN_FORWARD : IN_BACK;
				break;
			}
		}
	}

	pd.releaseRef = pd.runupTicks;
	int refTick = pd.tickCount;
	if (pd.jumpType == JUMPTYPE_WJ)
	{
		pd.releaseRef = -1;
		for (int i = pd.runupTicks - 1; i >= 0; i--)
		{
			TickRecord tick;
			g_jumpTicks[client].GetArray(i, tick);
			bool prevGrounded = pd.runupPrevKnown && !pd.runupPrevAir;
			if (i > 0)
			{
				TickRecord prev;
				g_jumpTicks[client].GetArray(i - 1, prev);
				prevGrounded = !prev.call.called;
			}
			if (tick.call.called && prevGrounded)
			{
				pd.releaseRef = i;
				refTick = tick.tickCount;
				break;
			}
		}
	}

	pd.releaseEarly = RELEASE_NO_KEY;
	for (int tick = refTick - 1; tick >= 0 && tick >= refTick - RUNUP_TICKS; tick--)
	{
		int index = tick % MAX_RUNUP_TICKS;
		if (g_tickRing[client][index].tickCount != tick)
		{
			break;
		}
		if (g_tickRing[client][index].buttons & pd.forwardButton)
		{
			pd.releaseEarly = refTick - 1 - tick;
			break;
		}
	}
}

void ResetJump(PlayerData pd)
{
	// NOTE: only resets things that need to be reset
	for (int i = 0; i < 3; i++)
	{
		pd.jumpPos[i] = 0.0;
		pd.landPos[i] = 0.0;
	}
	pd.trackingJump = false;
	pd.failedJump = false;
	pd.jumpGotFailstats = false;
	pd.teleportedBeforeMove = false;
	pd.teleportedAfterMove = false;
	
	// Jump data
	// pd.jumpType = JUMPTYPE_NONE;
	// NOTE: don't reset jumpType or lastJumpType
	pd.jumpMaxspeed = 0.0;
	pd.jumpEdge = 0.0;
	pd.jumpBlockDist = 0.0;
	pd.jumpHeight = 0.0;
	pd.jumpAirtime = 0;
	pd.jumpAirpath = 0.0;
	pd.jumpLower = false;
	pd.jumpHigher = false;
	pd.landedByJumpbug = false;
	pd.jumpGrabbedLadder = false;
	pd.jumpReason[0] = '\0';
	pd.jumpTypeReason[0] = '\0';
	pd.jumpTouchTicks = 0;
}

// A LAG is measured as a LAJ, except its Height and Offset, which start from its floor.
bool IsLadderJump(JumpType jumpType)
{
	return jumpType == JUMPTYPE_LAJ || jumpType == JUMPTYPE_LAG;
}

JumpType GetJumpType(int client, PlayerData pd, char[] reason, int maxlength)
{
	if (pd.movetype == MOVETYPE_LADDER)
	{
		return JUMPTYPE_LAH;
	}
	if (pd.framesOnGround == 0)
	{
		return JUMPTYPE_JB;
	}
	if (pd.crouchbugTick != -1 && pd.tickCount - pd.crouchbugTick <= MAX_CROUCHBUG_TICKS)
	{
		strcopy(reason, maxlength, "Crouchbugged before");
	}
	if (pd.framesOnGround > MAX_BHOP_FRAMES)
	{
		return JUMPTYPE_LJ;
	}
	JumpType jumpType = GetBhopType(client, pd, reason, maxlength);
	if (pd.hitHeadWhileRising)
	{
		strcopy(reason, maxlength, "Touched while rising before");
	}
	return jumpType;
}

JumpType GetBhopType(int client, PlayerData pd, char[] reason, int maxlength)
{
	float groundZ = GetGroundZ(client, pd.position);
	if (pd.lastGroundPosWalkedOff)
	{
		float fall = GetGroundZ(client, pd.lastGroundPos) - groundZ;
		if (fall <= 0.0)
		{
			strcopy(reason, maxlength, "No jump before");
			return JUMPTYPE_BH;
		}
		if (fall > MAX_WEIRDJUMP_DROP)
		{
			char value[16];
			FormatRounded(value, sizeof(value), fall, 1);
			FormatEx(reason, maxlength, "Fell too far: %s/64.0 max", value);
		}
		return JUMPTYPE_WJ;
	}
	switch (pd.jumpType)
	{
		case JUMPTYPE_LJ:
		{
			float drop = pd.takeoffZ - groundZ;
			if (drop < MIN_DROPBHOP_DROP)
			{
				return JUMPTYPE_BH;
			}
			if (drop > MAX_DROPBHOP_DROP)
			{
				char value[16];
				FormatRounded(value, sizeof(value), drop, 1);
				FormatEx(reason, maxlength, "Fell too far: %s/132.0 max", value);
			}
			return JUMPTYPE_DBH;
		}
		case JUMPTYPE_LAJ, JUMPTYPE_LAG, JUMPTYPE_LAH:
		{
			strcopy(reason, maxlength, "After a ladder");
			return JUMPTYPE_BH;
		}
		case JUMPTYPE_NONE:
		{
			strcopy(reason, maxlength, "No jump before");
			return JUMPTYPE_BH;
		}
	}
	return JUMPTYPE_MBH;
}

bool IsWishspeedMovingLeft(float forwardspeed, float sidespeed, JumpDir jumpDir)
{
	if (jumpDir == JUMPDIR_FORWARDS)
	{
		return sidespeed < 0.0;
	}
	else if (jumpDir == JUMPDIR_BACKWARDS)
	{
		return sidespeed > 0.0;
	}
	else if (jumpDir == JUMPDIR_LEFT)
	{
		return forwardspeed < 0.0;
	}
	// else if (jumpDir == JUMPDIR_RIGHT)
	return forwardspeed > 0.0;
}

bool IsWishspeedMovingRight(float forwardspeed, float sidespeed, JumpDir jumpDir)
{
	if (jumpDir == JUMPDIR_FORWARDS)
	{
		return sidespeed > 0.0;
	}
	else if (jumpDir == JUMPDIR_BACKWARDS)
	{
		return sidespeed < 0.0;
	}
	else if (jumpDir == JUMPDIR_LEFT)
	{
		return forwardspeed > 0.0;
	}
	// else if (jumpDir == JUMPDIR_RIGHT)
	return forwardspeed < 0.0;
}

void TrackJump(int client, PlayerData pd, PlayerData failstatPD)
{
#if defined(DEBUG)
	SetHudTextParams(-1.0, 0.2, 0.02, 255, 255, 255, 255, 0, 0.0, 0.0, 0.0);
	ShowHudText(1, -1, "FOG: %i\njumpAirtime: %i\ntrackingJump: %i", pd.framesOnGround, pd.jumpAirtime, pd.trackingJump);
#endif
	
	if (pd.framesOnGround > MAX_BHOP_FRAMES
		&& pd.jumpAirtime && pd.trackingJump)
	{
		ResetJump(pd);
	}
	
	if (pd.jumpType == JUMPTYPE_NONE
		|| !g_jumpTypePrintable[pd.jumpType])
	{
		pd.trackingJump = false;
		return;
	}
	
	float frametime = GetTickInterval();
	// crusty teleport detection
	{
		float posDelta[3];
		SubtractVectors(pd.position, pd.lastPosition, posDelta);
		
		float moveLength = GetVectorLength(posDelta);
		// NOTE: 1.73205081 * sv_maxvelocity is the max velocity magnitude you can get.
		// A teleport before this tick's move ends the jump with the tick before.
		if (pd.teleportedBeforeMove || moveLength > g_maxvelocity.FloatValue * 1.73205081 * frametime)
		{
			EndJumpAtTeleport(client, pd, failstatPD, pd.lastPosition);
			return;
		}
	}
	
	// GOKZ's KZTimer mode gives a player no max speed until their first ground tick, so such a bot doesn't follow its recording.
	if (IsFakeClient(client) && pd.tickCall.called && pd.tickCall.maxspeed <= 0.0)
	{
		ResetJump(pd);
		return;
	}

	if ((pd.lastMovetype == MOVETYPE_WALK && pd.movetype == MOVETYPE_LADDER) || pd.botLadder)
	{
		pd.jumpGrabbedLadder = true;
		// Each glide of a chain is its own LAG, ending at the next grab.
		EndJumpInAir(client, pd, failstatPD, pd.lastPosition, pd.jumpType == JUMPTYPE_LAG ? "" : "Grabbed a ladder");
		return;
	}

	if (pd.movetype != MOVETYPE_WALK)
	{
		ResetJump(pd);
	}

	CheckJumpValid(client, pd);

	int beamIndex = pd.jumpAirtime;
	SetJumpTick(client, pd.runupTicks + beamIndex, pd.tick);
	if (beamIndex < MAX_JUMP_FRAMES)
	{
		pd.jumpBeamX[beamIndex] = pd.position[0];
		pd.jumpBeamY[beamIndex] = pd.position[1];
		pd.jumpBeamColour[beamIndex] = JUMPBEAM_NEUTRAL;
	}
	pd.jumpAirtime++;
	
	
	float speed = GCGetVectorLength2D(pd.velocity);
	if (speed > pd.jumpMaxspeed)
	{
		pd.jumpMaxspeed = speed;
	}
	
	float lastSpeed = GCGetVectorLength2D(pd.lastVelocity);
	if (speed > lastSpeed && beamIndex < MAX_JUMP_FRAMES)
	{
		pd.jumpBeamColour[beamIndex] = JUMPBEAM_GAIN;
	}
	else if (speed < lastSpeed && beamIndex < MAX_JUMP_FRAMES)
	{
		pd.jumpBeamColour[beamIndex] = JUMPBEAM_LOSS;
	}
	
	if (pd.flags & FL_DUCKING && beamIndex < MAX_JUMP_FRAMES)
	{
		pd.jumpBeamColour[beamIndex] = JUMPBEAM_DUCK;
	}
	
	float height = pd.position[2] - (pd.jumpType == JUMPTYPE_LAG ? pd.lagFloorZ : pd.jumpPos[2]);
	if (height > pd.jumpHeight)
	{
		pd.jumpHeight = height;
	}
	
	// check for failstat after jump tracking is done
	// A landing tick has no falling speed to interpolate the crossing from.
	if (!(pd.flags & FL_ONGROUND))
	{
		if (pd.position[2] >= pd.jumpPos[2])
		{
			// A duck can lift the feet back to the block level after dropping below it.
			pd.jumpGotFailstats = false;
		}
		else if (!pd.jumpGotFailstats)
		{
			pd.jumpGotFailstats = true;
			failstatPD = pd;
		}
	}
	
	// airpath.
	// NOTE: Track airpath after failstatPD has been saved, so
	// we don't track the last frame of failstats. That should
	// happen inside of FinishTrackingJump, because we need the real landing position.
	if (!pd.framesOnGround)
	{
		// NOTE: there's a special case for landing frame.
		float delta[3];
		SubtractVectors(pd.position, pd.lastPosition, delta);
		pd.jumpAirpath += GCGetVectorLength2D(delta);
	}

	if (pd.jumpAirtime >= RoundFloat(MAX_AIR_SECONDS / frametime) && !(pd.flags & FL_ONGROUND))
	{
		char reason[64];
		FormatEx(reason, sizeof(reason), "In the air for more than %i seconds", MAX_AIR_SECONDS);
		EndJumpInAir(client, pd, failstatPD, pd.position, reason);
	}
}

// A teleport's destination and the air past the limit aren't part of the jump, so it ends at origin.
void EndJumpInAir(int client, PlayerData pd, PlayerData failstatPD, const float origin[3], const char[] reason)
{
	if (pd.trackingJump && HasAirTick(client, pd) && HasReportRecipient(client))
	{
		pd.landPos = origin;
		// TrackJump already counted the move that reached the origin in the Airpath.
		pd.lastPosition = origin;
		pd.jumpDistance = GCGetVectorDistance2D(pd.jumpPos, pd.landPos);
		if (!IsLadderJump(pd.jumpType))
		{
			pd.jumpDistance += 32.0;
		}
		SetJumpReason(pd, reason);
		FinishTrackingJump(client, pd);
		// Ending in the air leaves no landing to measure a block to, only the takeoff Edge.
		CalcBlock(client, pd, .landed = false);
		if (pd.jumpGotFailstats && CalcFailstat(client, failstatPD))
		{
			KeepMissedBlock(pd, failstatPD);
		}
		PrintStats(client, pd);
	}
	ResetJump(pd);
}

void EndJumpAtTeleport(int client, PlayerData pd, PlayerData failstatPD, const float origin[3])
{
	// A bot's teleports come from playback controls, its recorded teleports or the map, so its jump ends unprinted.
	if (IsFakeClient(client))
	{
		ResetJump(pd);
		return;
	}
	pd.jumpReason[0] = '\0';
	EndJumpInAir(client, pd, failstatPD, origin, "Teleported");
}

void SwapTeleported(PlayerData pd)
{
	float swap[3];
	swap = pd.position;
	pd.position = pd.teleportPos;
	pd.teleportPos = swap;
	swap = pd.velocity;
	pd.velocity = pd.teleportVelocity;
	pd.teleportVelocity = swap;
}

void CheckJumpValid(int client, PlayerData pd)
{
	if (!pd.jumpReason[0] && !(pd.buttons & IN_LEFT) != !(pd.buttons & IN_RIGHT))
	{
		SetJumpReason(pd, "Turnbinds");
	}
	if (pd.gravity != 1.0)
	{
		SetJumpReason(pd, "Player gravity scale changed");
	}
	if (pd.lastPushTick == pd.tickCount)
	{
		SetJumpReason(pd, "Boosted");
	}
	bool possibleEdgebug = !pd.jumpReason[0] && pd.tickMoveCalled && pd.tickMoveVelocityPre[2] < 0.0
		&& pd.tickMoveVelocity[2] > pd.tickMoveVelocityPre[2] && pd.tickMoveVelocity[2] > -JS_EPSILON;
	if (pd.tickSideTouched && !pd.jumpReason[0])
	{
		pd.jumpWallTick = pd.tickCount;
		SetJumpReason(pd, "Touched a wall or slope");
	}
	if (pd.tickTouched && !(pd.flags & FL_ONGROUND) && pd.tickMoveVelocityPre[2] > 0.0)
	{
		pd.hitHeadWhileRising = true;
	}
	// No touch on a tick that ends on the ground counts, as GOKZ voids a jump for touches only off the ground.
	if (!pd.jumpReason[0] && pd.tickTouched && !(pd.flags & FL_ONGROUND))
	{
		pd.jumpTouchTicks++;
		if (pd.jumpTouchTicks * GetTickInterval() > JS_TOUCH_GRACE_PERIOD)
		{
			SetJumpReason(pd, "Touched a ceiling");
		}
	}
	float speed = GCGetVectorLength2D(pd.velocity);
	float actualSpeed = GCGetVectorDistance2D(pd.position, pd.lastPosition) / GetTickInterval();
	if (FloatAbs(speed - actualSpeed) > JS_SPEED_MODIFICATION_TOLERANCE && pd.jumpAirtime != 0)
	{
		// After a slowdown, the next tick is compared with the speed actually moved, as GOKZ does.
		if (actualSpeed <= pd.jumpTickSpeed)
		{
			speed = actualSpeed;
		}
		// Not for fake clients, whose playback can move them between reads, as GOKZ skips its own check for them.
		else if (FloatAbs(actualSpeed) > EPSILON && !IsFakeClient(client))
		{
			SetJumpReason(pd, "Invalid gains");
		}
	}
	pd.jumpTickSpeed = speed;
	if (possibleEdgebug && !(pd.flags & FL_ONGROUND))
	{
		SetJumpReason(pd, "Edgebugged");
	}
	if (!pd.jumpReason[0] && GetEntProp(client, Prop_Data, "m_nWaterLevel") > 0)
	{
		SetJumpReason(pd, "Touched water");
	}
	// Falling only slows a jump's rise, so speed upward from anything else is a boost, as GOKZ rules.
	if (pd.jumpAirtime != 0 && !(pd.flags & FL_ONGROUND) && pd.velocity[2] > pd.lastVelocity[2])
	{
		SetJumpReason(pd, "Boosted");
	}
}

// The first reason found is the one reported, except that a teleport replaces it.
void SetJumpReason(PlayerData pd, const char[] reason)
{
	if (!pd.jumpReason[0])
	{
		strcopy(pd.jumpReason, sizeof(pd.jumpReason), reason);
	}
}

// Returns whether it found a block where the jump crossed takeoff height, which the jump then missed.
bool CalcFailstat(int client, PlayerData pd)
{
	// The crossing tick's move ran straight at its starting velocity until anything it hit clipped it.
	float fixedVelocity[3];
	if (pd.tickCall.called)
	{
		fixedVelocity = pd.tickMoveVelocityPre;
	}
	else
	{
		// undo half the gravity
		float gravity = g_gravity.FloatValue * pd.gravity;
		float frametime = GetTickInterval();
		fixedVelocity = pd.velocity;
		fixedVelocity[2] += gravity * 0.5 * frametime;
	}
	
	// fix incorrect distance when ducking / unducking at the right time
	float lastPosition[3];
	lastPosition = pd.lastPosition;
	bool lastDucking = !!(pd.lastFlags & FL_DUCKING);
	bool ducking = !!(pd.flags & FL_DUCKING);
	if (!lastDucking && ducking)
	{
		lastPosition[2] += 9.0;
	}
	else if (lastDucking && !ducking)
	{
		lastPosition[2] -= 9.0;
	}
	
	GetRealLandingOrigin(pd.jumpPos[2], lastPosition, fixedVelocity, pd.landPos);
	pd.jumpDistance = GCGetVectorDistance2D(pd.jumpPos, pd.landPos);
	if (!IsLadderJump(pd.jumpType))
	{
		pd.jumpDistance += 32.0;
	}
	CalcBlock(client, pd, true);
	return HasBlock(pd);
}

// The first line stays at takeoff height, everything else runs to where the jump ended.
void KeepMissedBlock(PlayerData pd, PlayerData failstatPD)
{
	pd.failedJump = true;
	pd.jumpDistance = failstatPD.jumpDistance;
	pd.jumpBlockDist = failstatPD.jumpBlockDist;
	pd.jumpEdge = failstatPD.jumpEdge;
	pd.jumpLandEdge = failstatPD.jumpLandEdge;
	// A wall first touched on the crossing tick itself is most often the missed block's face.
	bool blockFace = failstatPD.jumpWallTick == failstatPD.tickCount;
	pd.failstatHadReason = (failstatPD.jumpReason[0] && !blockFace) || failstatPD.jumpTypeReason[0];
}

void OnPlayerJumped(int client, PlayerData pd, JumpType jumpType)
{
	pd.lastJumpType = pd.jumpType;
	pd.hitHeadWhileRising = false;
	ResetJump(pd);
	pd.jumpType = jumpType;
	if (g_jumpTypePrintable[jumpType] && pd.tickCount - pd.lastNoclipTick > NOCLIP_RESET_TICKS)
	{
		pd.trackingJump = true;
	}
	if (pd.tickCount - pd.lastPushTick <= JS_MAX_PUSH_TICKS)
	{
		SetJumpReason(pd, "Boosted");
	}
	
	pd.prespeedFog = pd.framesOnGround;
	pd.prespeedStamina = pd.stamina;
	
	// DEBUG_CHAT(1, "jump type: %s last jump type: %s", g_jumpTypes[jumpType], g_jumpTypes[pd.lastJumpType])
	
	// jump direction
	float speed = GCGetVectorLength2D(pd.velocity);
	pd.jumpDir = JUMPDIR_FORWARDS;
	// NOTE: Ladderjump pres can be super wild and can generate random
	// jump directions, so default to forward for ladderjumps.
	if (speed > 50.0 && !IsLadderJump(pd.jumpType))
	{
		float velDir = RadToDeg(ArcTangent2(pd.velocity[1], pd.velocity[0]));
		float dir = GCNormaliseYaw(pd.angles[1] - velDir);
		
		if (GCIsFloatInRange(dir, 67.5, 135.0))
		{
			pd.jumpDir = JUMPDIR_RIGHT;
		}
		if (GCIsFloatInRange(dir, -135.0, -67.5))
		{
			pd.jumpDir = JUMPDIR_LEFT;
		}
		else if (dir > 135.0 || dir < -135.0)
		{
			pd.jumpDir = JUMPDIR_BACKWARDS;
		}
	}
	
	BuildRunup(client, pd);

	if (!IsLadderJump(jumpType))
	{
		pd.jumpAngles = pd.angles;
		// The jump's own move replaces this when it reaches the air step.
		SetTakeoff(client, pd, pd.position, pd.velocity);
		
		DEBUG_CHAT(client, "jumppos z: %f", pd.jumpPos[2]);
	}
	else
	{
		// NOTE: for ladderjump set prespeed and stamina to values that don't get shown
		pd.prespeedFog = -1;
		pd.prespeedStamina = 0.0;
		pd.jumpPos = pd.lastPosition;
		pd.jumpAngles = pd.lastAngles;
		
		pd.jumpPrespeed = GCGetVectorLength2D(pd.lastVelocity);
		// A push off the ladder sets the speed before the exit tick's air step.
		if (pd.tickCall.called)
		{
			pd.jumpPrespeed = GCGetVectorLength2D(pd.tickCall.velocityPre);
		}
		
		// find ladder top
		
		float traceOrigin[3];
		// 10 units is the furthest away from the ladder surface you can get while still being on the ladder
		traceOrigin[0] = pd.jumpPos[0] - 10.0 * pd.ladderNormal[0];
		traceOrigin[1] = pd.jumpPos[1] - 10.0 * pd.ladderNormal[1];
		traceOrigin[2] = pd.jumpPos[2] + 400.0 * GetTickInterval(); // ~400 ups is the fastest vertical speed on ladders
		
		float traceEnd[3];
		traceEnd = traceOrigin;
		traceEnd[2] = pd.jumpPos[2] - 400.0 * GetTickInterval();
		
		// Always the standing hull, as GOKZ, so a duck on the ladder doesn't change the height.
		float mins[3] = {-16.0, -16.0, 0.0};
		float maxs[3] = {16.0, 16.0, 72.0};
		
		TR_TraceHullFilter(traceOrigin, traceEnd, mins, maxs, CONTENTS_LADDER, GCTraceEntityFilterPlayer);
		
		pd.ladderTopInside = TR_StartSolid();
		pd.jumpGroundZ = pd.jumpPos[2];
		if (TR_DidHit() && !pd.ladderTopInside)
		{
			float result[3];
			TR_GetEndPosition(result);
			pd.jumpGroundZ = result[2];
		}
		if (jumpType == JUMPTYPE_LAG)
		{
			pd.lagFloorZ = GetGroundZ(client, pd.floorPos);
			pd.jumpGrab = pd.ladderGrabTick - pd.lastJumpTick;
		}
	}
	pd.takeoffZ = pd.jumpPos[2];

	if (IsLadderJump(jumpType) || jumpType == JUMPTYPE_LAH)
	{
		// A ladder leaning over the player still allows a ladderhop.
		float tilt = IsLadderJump(jumpType) ? FloatAbs(pd.ladderNormal[2]) : pd.ladderNormal[2];
		if (tilt > EPSILON)
		{
			SetJumpReason(pd, "Non-vertical ladder");
		}
		if (jumpType == JUMPTYPE_LAH && pd.position[2] - pd.jumpGroundZ > JS_EPSILON * 2.0)
		{
			SetJumpReason(pd, "Non-ground hop");
		}
	}
}

// The ground 2 units below an origin, or the origin's own height when there is none.
float GetGroundZ(int client, const float origin[3])
{
	float ground[3];
	if (GCTraceGround(client, origin, ground))
	{
		return ground[2];
	}
	return origin[2];
}

// The takeoff sits on the ground, since the tick a player lands can end up to 2 above it.
void SetTakeoff(int client, PlayerData pd, const float origin[3], const float velocity[3])
{
	pd.jumpPos = origin;
	pd.jumpPos[2] = GetGroundZ(client, origin);
	pd.jumpGroundZ = pd.jumpPos[2];
	pd.takeoffZ = pd.jumpPos[2];
	pd.jumpPrespeed = GCGetVectorLength2D(velocity);
	pd.jumpType = GetModeJumpType(client, pd);
}

// A jump that never moved through the air, such as stepping off a ladder onto the ground, is no jump.
bool HasAirTick(int client, PlayerData pd)
{
	int total = pd.runupTicks + pd.jumpAirtime;
	for (int i = pd.runupTicks; i < total; i++)
	{
		TickRecord tick;
		g_jumpTicks[client].GetArray(i, tick);
		if (tick.call.called)
		{
			return true;
		}
	}
	return false;
}

void OnPlayerLanded(int client, PlayerData pd, PlayerData failstatPD, bool jumpbug = false)
{
	// A crouchbug's unduck grounds the player before the move, so the tick runs no air move.
	if (!jumpbug && !pd.tickCall.called && (pd.lastFlags & FL_DUCKING) && !(pd.flags & FL_DUCKING))
	{
		pd.crouchbugTick = pd.tickCount;
	}
	pd.landedDucked = !!(pd.flags & FL_DUCKING);
	float position[3];
	position = pd.position;
	if (jumpbug)
	{
		// The jump fires before the tick's move, after the unduck has lowered the origin 9 to the ground.
		pd.landedByJumpbug = true;
		pd.lastPosition = pd.position;
		if (pd.flags & FL_DUCKING)
		{
			position[2] -= 9.0;
		}
	}
	
	if (!pd.trackingJump
		|| pd.jumpType == JUMPTYPE_NONE
		|| !g_jumpTypePrintable[pd.jumpType]
		|| !HasAirTick(client, pd))
	{
		ResetJump(pd);
		return;
	}

	// Everything below only feeds the report.
	if (!HasReportRecipient(client))
	{
		ResetJump(pd);
		return;
	}
	
	pd.landGroundZ = position[2];
	float landGround[3];
	if (GCTraceGround(client, position, landGround))
	{
		pd.landGroundZ = landGround[2];
	}
	
	// Lower by more than GOKZ's offset tolerance, from the ground heights alone.
	pd.jumpLower = pd.jumpGroundZ - pd.landGroundZ > 0.03125;
	pd.jumpHigher = pd.landGroundZ - pd.jumpGroundZ > 0.03125;
	bool missedBlock = pd.jumpLower && pd.jumpGotFailstats && CalcFailstat(client, failstatPD);
	
	// A LAJ has to land level with the ladder top it left from, as in GOKZ.
	if (pd.jumpType == JUMPTYPE_LAJ && !pd.ladderTopInside && FloatAbs(pd.jumpGroundZ - pd.landGroundZ) > 0.03125)
	{
		SetJumpReason(pd, "Offset landing");
	}

	float landOrigin[3];
	float gravity = g_gravity.FloatValue * pd.gravity;
	float frametime = GetTickInterval();
	float fixedVelocity[3];
	float airOrigin[3];
	
	// fix incorrect landing position
	float lastPosition[3];
	lastPosition = pd.lastPosition;
	bool lastDucking = !!(pd.lastFlags & FL_DUCKING);
	bool ducking = !!(pd.flags & FL_DUCKING);
	if (!lastDucking && ducking)
	{
		lastPosition[2] += 9.0;
	}
	else if (lastDucking && !ducking)
	{
		lastPosition[2] -= 9.0;
	}
	
	// The jump lands where the move first touched the floor, not where it went on to.
	if (pd.tickFloorHit)
	{
		landOrigin = pd.tickFloorContact;
	}
	else
	{
		if (jumpbug)
		{
			// A jumpbug's unduck grounded the player before this tick's move.
			fixedVelocity = pd.velocity;
			airOrigin = position;
		}
		else if (pd.tickCall.called)
		{
			// The move ended above the floor, with the second half of its gravity still to come.
			fixedVelocity = pd.tickMoveVelocity;
			fixedVelocity[2] -= gravity * 0.5 * frametime;
			airOrigin = pd.position;
		}
		else
		{
			// A crouchbug's unduck grounded the player before the move.
			fixedVelocity = pd.lastVelocity;
			airOrigin = lastPosition;
		}
		ReplayToGround(pd.landGroundZ, gravity, airOrigin, fixedVelocity, landOrigin);
	}
	pd.landPos = landOrigin;
	
	pd.jumpDistance = (GCGetVectorDistance2D(pd.jumpPos, pd.landPos));
	if (!IsLadderJump(pd.jumpType))
	{
		pd.jumpDistance += 32.0;
	}
	
	FinishTrackingJump(client, pd);
	CalcBlock(client, pd);
	if (missedBlock)
	{
		KeepMissedBlock(pd, failstatPD);
	}
	PrintStats(client, pd);
	ResetJump(pd);
}

void CalcStrafeStats(int client, PlayerData pd)
{
	g_strafes[client].Clear();
	Strafe strafe;
	Strafe empty;
	int strafeStart = -1;
	pd.jumpTotals = empty;
	pd.jumpDuck = 0;
	pd.jumpDuckEnd = 0;
	for (int i = 0; i < pd.jumpAirtime; i++)
	{
		TickRecord tick;
		g_jumpTicks[client].GetArray(pd.runupTicks + i, tick);
		if (!tick.call.called)
		{
			continue;
		}

		int turn = FloatSign(tick.yawDiff);
		if (strafeStart == -1 || (strafe.turn != 0 && strafe.turn == -turn))
		{
			if (strafeStart != -1)
			{
				FinishStrafe(client, pd, strafe, strafeStart, i);
			}
			strafeStart = i;
			strafe = empty;
			strafe.turn = turn;
		}
		else if (strafe.turn == 0)
		{
			strafe.turn = turn;
		}

		float pre = GCGetVectorLength2D(tick.call.velocityPre);
		float post = GCGetVectorLength2D(tick.call.velocityPost);
		float change[3];
		SubtractVectors(tick.call.velocityPost, tick.call.velocityPre, change);
		strafe.calls++;
		if (tick.call.wishspeed == 0.0)
		{
			if ((tick.buttons & IN_FORWARD && tick.buttons & IN_BACK)
				|| (tick.buttons & IN_MOVELEFT && tick.buttons & IN_MOVERIGHT))
			{
				strafe.overlap++;
			}
			else
			{
				strafe.deadair++;
			}
		}
		else if (GCGetVectorLength2D(change) <= JS_EPSILON)
		{
			strafe.badAngles++;
		}
		else if (post - pre > JS_EPSILON)
		{
			strafe.sync++;
		}

		strafe.maxGain += tick.call.CalcIdealGain();
		AddStrafeGain(strafe, post - pre);
		AddStrafeGain(strafe, tick.collisionGain);
		if (tick.extGain > 0.0)
		{
			strafe.extGain += tick.extGain;
		}
		else
		{
			strafe.extLoss -= tick.extGain;
		}
		strafe.width += FloatAbs(tick.yawDiff);
		strafe.max = GCFloatMax(strafe.max, tick.speed);

		pd.jumpDuckEnd = tick.ducked ? pd.jumpDuckEnd + 1 : 0;
		if (tick.ducked)
		{
			pd.jumpDuck++;
		}
	}
	if (strafeStart != -1)
	{
		FinishStrafe(client, pd, strafe, strafeStart, pd.jumpAirtime);
	}
	pd.strafeCount = g_strafes[client].Length;
}

void FinishStrafe(int client, PlayerData pd, Strafe strafe, int start, int end)
{
	CalcAngleRatioStats(client, pd, strafe, start, end);
	g_strafes[client].PushArray(strafe);
	pd.jumpTotals.calls += strafe.calls;
	pd.jumpTotals.sync += strafe.sync;
	pd.jumpTotals.badAngles += strafe.badAngles;
	pd.jumpTotals.overlap += strafe.overlap;
	pd.jumpTotals.deadair += strafe.deadair;
	pd.jumpTotals.gain += strafe.gain;
	pd.jumpTotals.maxGain += strafe.maxGain;
}

void AddStrafeGain(Strafe strafe, float speedChange)
{
	if (speedChange > 0.0)
	{
		strafe.gain += speedChange;
	}
	else
	{
		strafe.loss -= speedChange;
	}
}

void CalcAngleRatioStats(int client, PlayerData pd, Strafe strafe, int start, int end)
{
	ArrayList ratios = new ArrayList();
	float total;
	for (int i = start; i < end; i++)
	{
		TickRecord tick;
		g_jumpTicks[client].GetArray(pd.runupTicks + i, tick);
		AACall call;
		call = tick.call;
		float pre = GCGetVectorLength2D(call.velocityPre);
		if (!call.called || pre == 0.0)
		{
			continue;
		}

		float angle = GetWishAngle(call, strafe.turn);
		float minYaw = GCNormaliseYaw(call.CalcMinYaw());
		float idealYaw = GCNormaliseYaw(call.CalcIdealYaw());
		float maxYaw = GCNormaliseYaw(call.CalcMaxYaw());
		float post = GCGetVectorLength2D(call.velocityPost);
		if (angle > maxYaw + 20.0 || angle < minYaw - 20.0)
		{
			continue;
		}

		float gainRatio = (post - pre) / call.CalcIdealGain();
		float ratio = 1.0;
		if (angle < minYaw)
		{
			ratio = -1.0;
		}
		else if (angle < idealYaw)
		{
			ratio = gainRatio - 1.0;
		}
		else if (angle < maxYaw)
		{
			ratio = 1.0 - gainRatio;
		}
		ratios.Push(ratio);
		total += ratio;
	}

	int count = ratios.Length;
	strafe.angRatioCount = count;
	if (count)
	{
		ratios.Sort(Sort_Ascending, Sort_Float);
		strafe.angRatioAvg = total / count;
		strafe.angRatioMed = ratios.Get(count / 2);
		strafe.angRatioMax = ratios.Get(count - 1);
	}
	delete ratios;
}

// Flipped into the frame where the ideal angle is positive.
float GetWishAngle(AACall call, int turn)
{
	float velocityYaw = RadToDeg(ArcTangent2(call.velocityPre[1], call.velocityPre[0]));
	// A call with no keys has no wish direction, so the view yaw stands in.
	float wishYaw = call.wishspeed != 0.0 ? RadToDeg(ArcTangent2(call.wishdir[1], call.wishdir[0])) : call.currentYaw;
	float angle = GCNormaliseYaw(wishYaw - velocityYaw);
	float idealYaw = GCNormaliseYaw(call.CalcIdealYaw());
	if (turn == -1 || (turn == 0
		&& FloatAbs(GCNormaliseYaw(angle - idealYaw)) > FloatAbs(GCNormaliseYaw(-angle - idealYaw))))
	{
		angle = -angle;
	}
	if (angle < 0.0 && GCGetVectorLength2D(call.velocityPost) > GCGetVectorLength2D(call.velocityPre))
	{
		angle = -angle;
	}
	return angle;
}

void CalcSpeedMarks(int client, PlayerData pd)
{
	int total = pd.runupTicks + GCIntMin(pd.jumpAirtime, MAX_JUMP_FRAMES + 1);
	int firstTurn;
	float groundNeed;
	if (pd.strafeCount)
	{
		Strafe first;
		g_strafes[client].GetArray(0, first);
		firstTurn = first.turn;
		TickRecord takeoff;
		g_jumpTicks[client].GetArray(pd.runupTicks, takeoff);
		groundNeed = takeoff.call.CalcIdealTurn() / 2.0;
	}
	int turn;
	for (int i = 0; i < total; i++)
	{
		TickRecord tick;
		g_jumpTicks[client].GetArray(i, tick);
		if (!tick.call.called)
		{
			turn = 0;
			bool onTarget = firstTurn != 0
				&& FloatSign(tick.yawDiff) == firstTurn && FloatAbs(tick.yawDiff) >= groundNeed;
			g_speedMarks[client][i] = onTarget ? '=' : '.';
			continue;
		}

		// A tick's strafe turns the way its fall last turned, or first turns if it hasn't yet.
		if (tick.yawDiff != 0.0)
		{
			turn = FloatSign(tick.yawDiff);
		}
		for (int j = i; turn == 0 && j + 1 < total; j++)
		{
			TickRecord current;
			g_jumpTicks[client].GetArray(j, current);
			TickRecord next;
			g_jumpTicks[client].GetArray(j + 1, next);
			if (current.contact || !next.call.called)
			{
				break;
			}
			turn = FloatSign(next.yawDiff);
		}

		float gain = GCGetVectorLength2D(tick.call.velocityPost) - GCGetVectorLength2D(tick.call.velocityPre);
		if (tick.moved)
		{
			g_speedMarks[client][i] = '*';
		}
		else if (tick.call.wishspeed == 0.0)
		{
			g_speedMarks[client][i] = '.';
		}
		else if (gain >= 0.7 * tick.call.CalcIdealGain())
		{
			g_speedMarks[client][i] = '=';
		}
		else
		{
			g_speedMarks[client][i] = GetWishAngle(tick.call, turn) < GCNormaliseYaw(tick.call.CalcIdealYaw()) ? '-' : '+';
		}
		if (tick.contact)
		{
			turn = 0;
		}
	}
}

void CalcRelease(int client, PlayerData pd)
{
	int total = pd.runupTicks + pd.jumpAirtime;
	pd.jumpRelease = RELEASE_NO_KEY;
	if (pd.releaseRef < 0 || pd.releaseRef >= total)
	{
		return;
	}
	TickRecord tick;
	g_jumpTicks[client].GetArray(pd.releaseRef, tick);
	if (!(tick.buttons & pd.forwardButton))
	{
		if (pd.releaseEarly != RELEASE_NO_KEY)
		{
			pd.jumpRelease = -pd.releaseEarly;
		}
		return;
	}
	pd.jumpRelease = RELEASE_HELD;
	for (int i = pd.releaseRef; i < total; i++)
	{
		g_jumpTicks[client].GetArray(i, tick);
		if (!(tick.buttons & pd.forwardButton))
		{
			pd.jumpRelease = i - pd.releaseRef;
			return;
		}
	}
}

void FinishTrackingJump(int client, PlayerData pd)
{
	// finish up stats:
	CalcStrafeStats(client, pd);
	CalcSpeedMarks(client, pd);
	CalcRelease(client, pd);

	// airpath!
	{
		float delta[3];
		SubtractVectors(pd.landPos, pd.lastPosition, delta);
		pd.jumpAirpath += GCGetVectorLength2D(delta);
		float distance = IsLadderJump(pd.jumpType) ? pd.jumpDistance : pd.jumpDistance - 32.0;
		pd.jumpAirpath = distance > 0.0 ? pd.jumpAirpath / distance : 0.0;
	}

	// jumpoff angle!
	{
		float airpathDir[3];
		SubtractVectors(pd.landPos, pd.jumpPos, airpathDir);
		NormalizeVector(airpathDir, airpathDir);

		float airpathAngles[3];
		GetVectorAngles(airpathDir, airpathAngles);
		float airpathYaw = GCNormaliseYaw(airpathAngles[1]);

		pd.jumpJumpoffAngle = GCNormaliseYaw(airpathYaw - pd.jumpAngles[1]);
	}
}

void ClearBlock(PlayerData pd)
{
	pd.jumpBlockDist = -1.0;
	pd.jumpLandEdge = -9999.9;
	pd.jumpEdge = -1.0;
}

void CalcBlock(int client, PlayerData pd, bool checkOffset = false, bool landed = true)
{
	ClearBlock(pd);
	// A lower or air ending has no block level with the takeoff, but still measures its Edge there.
	bool level = landed && !pd.jumpLower;
	// Calculate block distance and jumpoff edge
	if (!IsLadderJump(pd.jumpType))
	{
		int blockAxis = FloatAbs(pd.landPos[1] - pd.jumpPos[1]) > FloatAbs(pd.landPos[0] - pd.jumpPos[0]);
		int blockDir = FloatSign(pd.jumpPos[blockAxis] - pd.landPos[blockAxis]);
		
		float jumpOrigin[3];
		float landOrigin[3];
		jumpOrigin = pd.jumpPos;
		landOrigin = pd.landPos;
		if (!level)
		{
			landOrigin[2] = pd.jumpPos[2];
		}
		// move origins 2 units down, so we can touch the side of the lj blocks
		jumpOrigin[2] -= 2.0;
		landOrigin[2] -= 2.0;
		
		// extend land origin, so if we fail within 16 units of the block we can still get the block distance.
		landOrigin[blockAxis] -= float(blockDir) * 16.0;
		
		float tempPos[3];
		tempPos = landOrigin;
		tempPos[blockAxis] += (jumpOrigin[blockAxis] - landOrigin[blockAxis]) / 2.0;
		
		float jumpEdge[3];
		bool edge = GCTraceBlock(tempPos, jumpOrigin, jumpEdge);
		
		tempPos = jumpOrigin;
		tempPos[blockAxis] += (landOrigin[blockAxis] - jumpOrigin[blockAxis]) / 2.0;
		
		bool block;
		float landEdge[3];
		block = level && GCTraceBlock(tempPos, landOrigin, landEdge);
		
		if (edge && block && AreBlockFacesParallel(pd, jumpEdge, landEdge, blockAxis, blockDir))
		{
			pd.jumpBlockDist = (FloatAbs(landEdge[blockAxis] - jumpEdge[blockAxis]) + 32.0);
			pd.jumpLandEdge = ((landEdge[blockAxis] - pd.landPos[blockAxis]) * float(blockDir));
		}
		
		if (edge && jumpEdge[blockAxis] - tempPos[blockAxis] != 0.0)
		{
			// The box stops 0.03125 short of the face.
			pd.jumpEdge = FloatAbs(jumpOrigin[blockAxis] - jumpEdge[blockAxis]) - 0.03125;
		}
	}
	else
	{
		int blockAxis = FloatAbs(pd.landPos[1] - pd.jumpPos[1]) > FloatAbs(pd.landPos[0] - pd.jumpPos[0]);
		int blockDir = FloatSign(pd.jumpPos[blockAxis] - pd.landPos[blockAxis]);
		
		// find ladder front
		
		float traceOrigin[3];
		// 10 units is the furthest away from the ladder surface you can get while still being on the ladder
		traceOrigin[0] = pd.jumpPos[0];
		traceOrigin[1] = pd.jumpPos[1];
		traceOrigin[2] = pd.jumpPos[2] - 400.0 * GetTickInterval(); // ~400 ups is the fastest vertical speed on ladders
		
		// leave enough room to trace the front of the ladder
		traceOrigin[blockAxis] += blockDir * 40.0;
		
		float traceEnd[3];
		traceEnd = traceOrigin;
		traceEnd[blockAxis] -= blockDir * 50.0;
		
		float mins[3];
		GetClientMins(client, mins);
		
		float maxs[3];
		GetClientMaxs(client, maxs);
		maxs[2] = mins[2];
		
		TR_TraceHullFilter(traceOrigin, traceEnd, mins, maxs, CONTENTS_LADDER, GCTraceEntityFilterPlayer);
		
		float jumpEdge[3];
		if (TR_DidHit())
		{
			TR_GetEndPosition(jumpEdge);
			DEBUG_CHAT(1, "ladder front: %f %f %f", jumpEdge[0], jumpEdge[1], jumpEdge[2]);
			
			float jumpOrigin[3];
			float landOrigin[3];
			jumpOrigin = pd.jumpPos;
			landOrigin = pd.landPos;
			// move origins 2 units down, so we can touch the side of the lj blocks
			jumpOrigin[2] -= 2.0;
			landOrigin[2] -= 2.0;
			
			// extend land origin, so if we fail within 16 units of the block we can still get the block distance.
			landOrigin[blockAxis] -= float(blockDir) * 16.0;
			
			float tempPos[3];
			tempPos = jumpOrigin;
			tempPos[blockAxis] += (landOrigin[blockAxis] - jumpOrigin[blockAxis]) / 2.0;
			
			float landEdge[3];
			bool land = level && GCTraceBlock(tempPos, landOrigin, landEdge);
			if (land)
			{
				float faceStart[3];
				faceStart = landEdge;
				faceStart[blockAxis] -= blockDir * 15.9;
				float faceEnd[3];
				faceEnd = landEdge;
				faceEnd[blockAxis] -= blockDir * 16.1;
				land = IsFaceAligned(faceStart, faceEnd, blockAxis);
			}
			if (land && checkOffset)
			{
				// A failstat's block has to be level with the ladder top, as in GOKZ.
				float rayStart[3];
				rayStart = landEdge;
				rayStart[blockAxis] -= blockDir * 17.0;
				float rayEnd[3];
				rayEnd = rayStart;
				rayStart[2] = pd.jumpGroundZ + 1.0;
				rayEnd[2] = pd.jumpGroundZ - 1.0;
				TR_TraceRayFilter(rayStart, rayEnd, MASK_PLAYERSOLID, RayType_EndPoint, GCTraceEntityFilterPlayer);

				land = false;
				if (TR_DidHit())
				{
					float normal[3];
					TR_GetPlaneNormal(INVALID_HANDLE, normal);
					float blockTop[3];
					TR_GetEndPosition(blockTop);
					land = FloatAbs(normal[2] - 1.0) <= 0.000001
						&& FloatAbs(blockTop[2] - 0.03125 - pd.jumpGroundZ) <= 0.03125;
				}
			}
			DEBUG_CHAT(1, "tracing from %f %f %f to %f %f %f", tempPos[0], tempPos[1], tempPos[2], landOrigin[0], landOrigin[1], landOrigin[2]);
			
			if (land)
			{
				pd.jumpBlockDist = (FloatAbs(landEdge[blockAxis] - jumpEdge[blockAxis]));
				pd.jumpLandEdge = ((landEdge[blockAxis] - pd.landPos[blockAxis]) * float(blockDir));
			}
			
			pd.jumpEdge = FloatAbs(jumpOrigin[blockAxis] - jumpEdge[blockAxis]);
		}
	}
}

// A block counts only when both faces are axis-aligned on one side of the jump, as GOKZ checks.
bool AreBlockFacesParallel(PlayerData pd, const float jumpEdge[3], const float landEdge[3], int blockAxis, int blockDir)
{
	int devAxis = 1 - blockAxis;
	// Points just in front of each face, 16 past where the box traces' centers stopped.
	float jumpFace = jumpEdge[blockAxis] + blockDir * 16.0;
	float landFace = landEdge[blockAxis] - blockDir * 16.0;
	float offset = blockDir * 0.1;
	float deviation = FloatAbs(pd.landPos[devAxis] - pd.jumpPos[devAxis]) + 32.0;
	for (int side = -1; side <= 1; side += 2)
	{
		float start[3];
		start[devAxis] = (pd.jumpPos[devAxis] + pd.landPos[devAxis]) / 2.0 + side * deviation;
		start[2] = pd.jumpPos[2] - 1.0;
		float end[3];
		end = start;
		start[blockAxis] = jumpFace - offset;
		end[blockAxis] = jumpFace + offset;
		if (IsFaceAligned(start, end, blockAxis))
		{
			start[blockAxis] = landFace + offset;
			end[blockAxis] = landFace - offset;
			if (IsFaceAligned(start, end, blockAxis))
			{
				return true;
			}
		}
	}
	return false;
}

bool IsFaceAligned(const float start[3], const float end[3], int axis)
{
	TR_TraceRayFilter(start, end, MASK_PLAYERSOLID, RayType_EndPoint, GCTraceEntityFilterPlayer);
	if (!TR_DidHit())
	{
		return false;
	}
	float normal[3];
	TR_GetPlaneNormal(INVALID_HANDLE, normal);
	return FloatAbs(FloatAbs(normal[axis]) - 1.0) <= 0.000001;
}
