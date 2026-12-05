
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

char g_jumpTypes[JumpType][] = {
	"NONE",
	"LJ",
	"WJ",
	"LAJ",
	"BH",
	"CBH",
};

stock char g_szStrafeType[StrafeType][] = {
	"$", // STRAFETYPE_OVERLAP
	".", // STRAFETYPE_NONE
	
	"█", // STRAFETYPE_LEFT
	"#", // STRAFETYPE_OVERLAP_LEFT
	"H", // STRAFETYPE_NONE_LEFT
	
	"█", // STRAFETYPE_RIGHT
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
	true, // bunnyhop
	true, // ducked bunnyhop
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
int g_beamSprite;

ConVar g_airaccelerate;
ConVar g_gravity;
ConVar g_maxvelocity;

ConVar g_jumpRange[JumpType][2];

#include "distbugfix/clientprefs.sp"
#include "distbugfix/airaccelerate.sp"
#include "distbugfix/teleport.sp"
#include "distbugfix/report.sp"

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
	RegConsoleCmd("sm_distbughelp", CommandHelp, "Distbug command list.");
	
	g_airaccelerate = FindConVar("sv_airaccelerate");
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
	
	g_jumpRange[JUMPTYPE_CBH][0] = CreateConVar("distbug_cbh_min_dist", "200.0");
	g_jumpRange[JUMPTYPE_CBH][1] = CreateConVar("distbug_cbh_max_dist", "390.0");
	
	AutoExecConfig(.name = DISTBUG_CONFIG_NAME);
	
	HookEvent("player_jump", Event_PlayerJump);
	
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
}

public void OnClientConnected(int client)
{
	PlayerData empty;
	g_pd[client] = empty;
	g_failstatPD[client] = empty;
	OnClientConnected_Clientprefs(client);
}

public void OnClientPutInServer(int client)
{
	SDKHook(client, SDKHook_PostThinkPost, PlayerPostThink);
	OnClientPutInServer_Teleport(client);
	g_pd[client].tickCount = 0;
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
		bool duckbhop = !!(g_pd[client].flags & FL_DUCKING);
		float groundOffset = GetGroundZ(client, g_pd[client].position) - GetGroundZ(client, g_pd[client].lastGroundPos);
		JumpType jumpType = JUMPTYPE_NONE;
		if (g_pd[client].framesOnGround <= MAX_BHOP_FRAMES)
		{
			if (g_pd[client].lastGroundPosWalkedOff && groundOffset < 0.0)
			{
				jumpType = JUMPTYPE_WJ;
			}
			else
			{
				if (duckbhop)
				{
					jumpType = JUMPTYPE_CBH;
				}
				else
				{
					jumpType = JUMPTYPE_BH;
				}
			}
		}
		else
		{
			jumpType = JUMPTYPE_LJ;
		}
		
		if (jumpType != JUMPTYPE_NONE)
		{
			OnPlayerJumped(client, g_pd[client], jumpType);
			g_pd[client].takeoffPending = true;
		}
		
		// This tick's PostThink reads this position as lastPosition, so the
		// jump doesn't count as a walk-off there.
		g_pd[client].lastGroundPos = g_pd[client].position;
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
		"sm_distbughelp        - Distbug command list.\n");
	return Plugin_Handled;
}

public Action OnPlayerRunCmd(int client, int& buttons, int& impulse, float vel[3], float angles[3], int& weapon, int& subtype, int& cmdnum, int& tickcount, int& seed, int mouse[2])
{
	if (!GCIsValidClient(client, true))
	{
		return Plugin_Continue;
	}
	
	g_pd[client].lastSidemove    = g_pd[client].sidemove;
	g_pd[client].lastForwardmove = g_pd[client].forwardmove;
	g_pd[client].sidemove    = vel[1];
	g_pd[client].forwardmove = vel[0];
	
	return Plugin_Continue;
}

public void PlayerPostThink(int client)
{
	if (!GCIsValidClient(client, true))
	{
		return;
	}
	
	int flags = GetEntityFlags(client);
	g_pd[client].lastButtons = g_pd[client].buttons;
	g_pd[client].buttons = GetClientButtons(client);
	g_pd[client].lastFlags = g_pd[client].flags;
	g_pd[client].flags = flags;
	g_pd[client].lastPosition = g_pd[client].position;
	g_pd[client].lastAngles   = g_pd[client].angles;
	g_pd[client].lastVelocity = g_pd[client].velocity;
	GetClientAbsOrigin(client, g_pd[client].position);
	GetClientEyeAngles(client, g_pd[client].angles);
	GCGetClientVelocity(client, g_pd[client].velocity);
	// A teleport after this tick's move ends the jump with this tick, as the move left the player.
	bool teleportedAfterMove = g_pd[client].teleportedAfterMove;
	if (teleportedAfterMove)
	{
		SwapTeleported(g_pd[client]);
	}
	GetEntPropVector(client, Prop_Send, "m_vecLadderNormal", g_pd[client].ladderNormal);
	
	if (flags & FL_ONGROUND)
	{
		g_pd[client].framesInAir = 0;
		g_pd[client].framesOnGround++;
	}
	else if (g_pd[client].movetype != MOVETYPE_LADDER)
	{
		g_pd[client].framesInAir++;
		g_pd[client].framesOnGround = 0;
	}
	
	g_pd[client].lastMovetype = g_pd[client].movetype;
	g_pd[client].movetype = GetEntityMoveType(client);
	g_pd[client].lastStamina = g_pd[client].stamina;
	g_pd[client].stamina = GCGetClientStamina(client);
	g_pd[client].gravity = GetEntityGravity(client);
	// The engine's ladder code leaves entity gravity at 0, which means 1.
	if (g_pd[client].gravity == 0.0)
	{
		g_pd[client].gravity = 1.0;
	}
	
	// LJ stuff
	if (g_pd[client].framesInAir == 1)
	{
		if (!GCVectorsEqual(g_pd[client].lastGroundPos, g_pd[client].lastPosition))
		{
			g_pd[client].lastGroundPos = g_pd[client].lastPosition;
			g_pd[client].lastGroundPosWalkedOff = true;
		}
	}

	bool forwardReleased = (g_pd[client].lastButtons & g_jumpDirForwardButton[g_pd[client].jumpDir])
		&& !(g_pd[client].buttons & g_jumpDirForwardButton[g_pd[client].jumpDir]);
	if (forwardReleased)
	{
		g_pd[client].fwdReleaseFrame = g_pd[client].tickCount;
	}

	if (!g_pd[client].trackingJump
		&& g_pd[client].movetype == MOVETYPE_WALK
		&& g_pd[client].lastMovetype == MOVETYPE_LADDER)
	{
		OnPlayerJumped(client, g_pd[client], JUMPTYPE_LAJ);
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
			EndTeleportedJump(client, g_pd[client], g_failstatPD[client]);
		}
		SwapTeleported(g_pd[client]);
	}
	g_pd[client].tickCall.called = false;
	g_pd[client].takeoffPending = false;
	g_pd[client].tickFloorHit = false;
	g_pd[client].tickCount++;
	
	
#if defined(DEBUG)
	SetHudTextParams(-1.0, 0.2, 0.02, 255, 255, 255, 255, 0, 0.0, 0.0, 0.0);
	ShowHudText(client, -1, "pos: %f %f %f", g_pd[client].position[0], g_pd[client].position[1], g_pd[client].position[2]);
#endif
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
	pd.jumpSync = 0.0;
	pd.jumpEdge = 0.0;
	pd.jumpBlockDist = 0.0;
	pd.jumpHeight = 0.0;
	pd.jumpAirtime = 0;
	pd.jumpOverlap = 0;
	pd.jumpDeadair = 0;
	pd.jumpAirpath = 0.0;
	
	pd.strafeCount = 0;
	for (int i = 0; i < MAX_STRAFES; i++)
	{
		pd.strafeSync[i] = 0.0;
		pd.strafeGain[i] = 0.0;
		pd.strafeLoss[i] = 0.0;
		pd.strafeMax[i] = 0.0;
		pd.strafeAirtime[i] = 0;
		pd.strafeOverlap[i] = 0;
		pd.strafeDeadair[i] = 0;
		pd.strafeAvgGain[i] = 0.0;
		pd.strafeAvgEfficiency[i] = 0.0;
		pd.strafeAvgEfficiencyCount[i] = 0;
		pd.strafeMaxEfficiency[i] = GC_FLOAT_NEGATIVE_INFINITY;
	}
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

bool IsNewStrafe(PlayerData pd)
{
	if (pd.jumpDir == JUMPDIR_FORWARDS || pd.jumpDir == JUMPDIR_BACKWARDS)
	{
		return ((pd.sidemove > 0.0 && pd.lastSidemove <= 0.0)
				|| (pd.sidemove < 0.0 && pd.lastSidemove >= 0.0))
				&& pd.jumpAirtime != 1;
	}
	// else if (pd.jumpDir == JUMPDIR_LEFT || pd.jumpDir == JUMPDIR_RIGHT)
	return ((pd.forwardmove > 0.0 && pd.lastForwardmove <= 0.0)
				|| (pd.forwardmove < 0.0 && pd.lastForwardmove >= 0.0))
				&& pd.jumpAirtime != 1;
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
			EndTeleportedJump(client, pd, failstatPD);
			return;
		}
	}
	
	if (pd.movetype != MOVETYPE_WALK)
	{
		ResetJump(pd);
	}

	int beamIndex = pd.jumpAirtime;
	if (beamIndex < MAX_JUMP_FRAMES)
	{
		pd.aaCalls[beamIndex] = pd.tickCall;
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
	if (speed > lastSpeed)
	{
		pd.jumpSync++;
		if (beamIndex < MAX_JUMP_FRAMES)
		{
			pd.jumpBeamColour[beamIndex] = JUMPBEAM_GAIN;
		}
	}
	else if (speed < lastSpeed && beamIndex < MAX_JUMP_FRAMES)
	{
		pd.jumpBeamColour[beamIndex] = JUMPBEAM_LOSS;
	}
	
	if (pd.flags & FL_DUCKING && beamIndex < MAX_JUMP_FRAMES)
	{
		pd.jumpBeamColour[beamIndex] = JUMPBEAM_DUCK;
	}
	
	float height = pd.position[2] - pd.jumpPos[2];
	if (height > pd.jumpHeight)
	{
		pd.jumpHeight = height;
	}
	
	if (IsOverlapping(pd.buttons, pd.jumpDir))
	{
		pd.jumpOverlap++;
	}
	
	if (IsDeadAirtime(pd.buttons, pd.jumpDir))
	{
		pd.jumpDeadair++;
	}
	
	// strafestats!
	if (pd.strafeCount + 1 < MAX_STRAFES)
	{
		if (IsNewStrafe(pd))
		{
			pd.strafeCount++;
		}
		
		int strafe = pd.strafeCount;
		
		pd.strafeAirtime[strafe]++;
		
		if (speed > lastSpeed)
		{
			pd.strafeSync[strafe] += 1.0;
			pd.strafeGain[strafe] += speed - lastSpeed;
		}
		else if (speed < lastSpeed)
		{
			pd.strafeLoss[strafe] += lastSpeed - speed;
		}
		
		if (speed > pd.strafeMax[strafe])
		{
			pd.strafeMax[strafe] = speed;
		}
		
		if (IsOverlapping(pd.buttons, pd.jumpDir))
		{
			pd.strafeOverlap[strafe]++;
		}
		
		if (IsDeadAirtime(pd.buttons, pd.jumpDir))
		{
			pd.strafeDeadair[strafe]++;
		}
		
		// efficiency!
		{
			float maxWishspeed = 30.0;
			float airaccelerate = g_airaccelerate.FloatValue;
			// NOTE: Assume 250 maxspeed cos this is KZ!
			float maxspeed = 250.0;
			if (pd.flags & FL_DUCKING)
			{
				maxspeed *= 0.34;
			}
			else if (pd.buttons & IN_SPEED)
			{
				maxspeed *= 0.52;
			}
			
			if (pd.lastStamina > 0)
			{
				float speedScale = GCFloatClamp(1.0 - pd.lastStamina / 100.0, 0.0, 1.0);
				speedScale *= speedScale;
				maxspeed *= speedScale;
			}
			
			// calculate zvel 1 tick before pd.lastVelocity and during movement processing
			float zvel = pd.lastVelocity[2] + (g_gravity.FloatValue * frametime * 0.5 * pd.gravity);
			if (zvel > 0.0 && zvel <= 140.0)
			{
				maxspeed *= 0.25;
			}
			
			float yawdiff = FloatAbs(GCNormaliseYaw(pd.angles[1] - pd.lastAngles[1]));
			float perfectYawDiff = yawdiff;
			if (lastSpeed > 0.0)
			{
				float accelspeed = airaccelerate * maxspeed * frametime;
				if (accelspeed > maxWishspeed)
				{
					accelspeed = maxWishspeed;
				}
				if (lastSpeed >= maxWishspeed)
				{
					perfectYawDiff = RadToDeg(ArcSine(accelspeed / lastSpeed));
				}
				else
				{
					perfectYawDiff = 0.0;
				}
			}
			float efficiency = 100.0;
			if (perfectYawDiff != 0.0)
			{
				efficiency = (yawdiff - perfectYawDiff) / perfectYawDiff * 100.0 + 100.0;
			}
			
			pd.strafeAvgEfficiency[strafe] += efficiency;
			pd.strafeAvgEfficiencyCount[strafe]++;
			if (efficiency > pd.strafeMaxEfficiency[strafe])
			{
				pd.strafeMaxEfficiency[strafe] = efficiency;
			}
			
			DEBUG_CONSOLE(1, "%i\t%f\t%f\t%f\t%f\t%f", strafe, (yawdiff - perfectYawDiff), pd.sidemove, yawdiff, perfectYawDiff, speed);
		}
	}
	
	// strafe type and mouse graph
	if (pd.jumpAirtime - 1 < MAX_JUMP_FRAMES)
	{
		StrafeType strafeType = STRAFETYPE_NONE;
		
		bool moveLeft = !!(pd.buttons & g_jumpDirLeftButton[pd.jumpDir]);
		bool moveRight = !!(pd.buttons & g_jumpDirRightButton[pd.jumpDir]);
		
		bool velLeft = IsWishspeedMovingLeft(pd.forwardmove, pd.sidemove, pd.jumpDir);
		bool velRight = IsWishspeedMovingRight(pd.forwardmove, pd.sidemove, pd.jumpDir);
		bool velIsZero = !velLeft && !velRight;
		
		if (moveLeft && !moveRight && velLeft)
		{
			strafeType = STRAFETYPE_LEFT;
		}
		else if (moveRight && !moveLeft && velRight)
		{
			strafeType = STRAFETYPE_RIGHT;
		}
		else if (moveRight && !moveLeft && velRight)
		{
			strafeType = STRAFETYPE_LEFT;
		}
		else if (moveRight && moveLeft && velIsZero)
		{
			strafeType = STRAFETYPE_OVERLAP;
		}
		else if (moveRight && moveLeft && velLeft)
		{
			strafeType = STRAFETYPE_OVERLAP_LEFT;
		}
		else if (moveRight && moveLeft && velRight)
		{
			strafeType = STRAFETYPE_OVERLAP_RIGHT;
		}
		else if (!moveRight && !moveLeft && velIsZero)
		{
			strafeType = STRAFETYPE_NONE;
		}
		else if (!moveRight && !moveLeft && velLeft)
		{
			strafeType = STRAFETYPE_NONE_LEFT;
		}
		else if (!moveRight && !moveLeft && velRight)
		{
			strafeType = STRAFETYPE_NONE_RIGHT;
		}
		
		pd.strafeGraph[pd.jumpAirtime - 1] = strafeType;
		float yawDiff = GCNormaliseYaw(pd.angles[1] - pd.lastAngles[1]);
		// Offset index by 2 to align mouse movement with button presses.
		int yawIndex = GCIntMax(pd.jumpAirtime - 2, 0);
		pd.mouseGraph[yawIndex] = yawDiff;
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
}

// A teleport's destination isn't part of the jump.
void EndTeleportedJump(int client, PlayerData pd, PlayerData failstatPD)
{
	if (pd.jumpGotFailstats)
	{
		OnPlayerFailstat(client, failstatPD);
	}
	ResetJump(pd);
}

void SwapTeleported(PlayerData pd)
{
	float swap[3];
	swap = pd.position;
	pd.position = pd.teleportPos;
	pd.teleportPos = swap;
	swap = pd.angles;
	pd.angles = pd.teleportAngles;
	pd.teleportAngles = swap;
	swap = pd.velocity;
	pd.velocity = pd.teleportVelocity;
	pd.teleportVelocity = swap;
}

void OnPlayerFailstat(int client, PlayerData pd)
{
	if (!pd.jumpGotFailstats || !IsSettingEnabled(client, SETTINGS_DISTBUG_ENABLED))
	{
		ResetJump(pd);
		return;
	}
	
	pd.failedJump = true;
	
	// undo half the gravity
	float gravity = g_gravity.FloatValue * pd.gravity;
	float frametime = GetTickInterval();
	float fixedVelocity[3];
	fixedVelocity = pd.velocity;
	fixedVelocity[2] += gravity * 0.5 * frametime;
	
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
	if (pd.jumpType != JUMPTYPE_LAJ)
	{
		pd.jumpDistance += 32.0;
	}
	
	FinishTrackingJump(client, pd);
	PrintStats(client, pd);
	ResetJump(pd);
}

void OnPlayerJumped(int client, PlayerData pd, JumpType jumpType)
{
	pd.lastJumpType = pd.jumpType;
	ResetJump(pd);
	pd.jumpType = jumpType;
	if (g_jumpTypePrintable[jumpType])
	{
		pd.trackingJump = true;
	}
	
	pd.prespeedFog = pd.framesOnGround;
	pd.prespeedStamina = pd.stamina;
	
	// DEBUG_CHAT(1, "jump type: %s last jump type: %s", g_jumpTypes[jumpType], g_jumpTypes[pd.lastJumpType])
	
	// jump direction
	float speed = GCGetVectorLength2D(pd.velocity);
	pd.jumpDir = JUMPDIR_FORWARDS;
	// NOTE: Ladderjump pres can be super wild and can generate random
	// jump directions, so default to forward for ladderjumps.
	if (speed > 50.0 && pd.jumpType != JUMPTYPE_LAJ)
	{
		float velDir = RadToDeg(ArcTangent2(pd.velocity[1], pd.velocity[0]));
		float dir = GCNormaliseYaw(pd.angles[1] - velDir);
		
		if (GCIsFloatInRange(dir, 45.0, 135.0))
		{
			pd.jumpDir = JUMPDIR_RIGHT;
		}
		if (GCIsFloatInRange(dir, -135.0, -45.0))
		{
			pd.jumpDir = JUMPDIR_LEFT;
		}
		else if (dir > 135.0 || dir < -135.0)
		{
			pd.jumpDir = JUMPDIR_BACKWARDS;
		}
	}
	
	if (jumpType != JUMPTYPE_LAJ)
	{
		pd.jumpFrame = pd.tickCount;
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
		pd.jumpFrame = pd.tickCount - 1;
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
	pd.jumpPrespeed = GCGetVectorLength2D(velocity);
}

void OnPlayerLanded(int client, PlayerData pd, PlayerData failstatPD)
{
	pd.landedDucked = !!(pd.flags & FL_DUCKING);
	
	if (!pd.trackingJump
		|| pd.jumpType == JUMPTYPE_NONE
		|| !g_jumpTypePrintable[pd.jumpType])
	{
		ResetJump(pd);
		return;
	}

	// Everything below only feeds the report.
	if (!IsSettingEnabled(client, SETTINGS_DISTBUG_ENABLED))
	{
		ResetJump(pd);
		return;
	}

	if (pd.jumpType != JUMPTYPE_LAJ)
	{
		float roughOffset = pd.position[2] - pd.jumpPos[2];
		if (0.0 < roughOffset > 2.0)
		{
			ResetJump(pd);
			return;
		}
	}
	
	{
		float landGround[3];
		GCTraceGround(client, pd.position, landGround);
		pd.landGroundZ = landGround[2];
	}
	
	float offsetTolerance = 0.0001;
	if (!GCIsRoughlyEqual(pd.jumpGroundZ, pd.landGroundZ, offsetTolerance) && pd.jumpGotFailstats)
	{
		OnPlayerFailstat(client, failstatPD);
		return;
	}
	
	// A LAJ has to land level with the ladder top it left from, as in GOKZ.
	if (pd.jumpType == JUMPTYPE_LAJ && !pd.ladderTopInside && FloatAbs(pd.jumpGroundZ - pd.landGroundZ) > 0.03125)
	{
		ResetJump(pd);
		return;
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
		if (pd.tickCall.called)
		{
			// The move ended above the floor, with the second half of its gravity still to come.
			fixedVelocity = pd.tickMoveVelocity;
			fixedVelocity[2] -= gravity * 0.5 * frametime;
			airOrigin = pd.position;
		}
		else
		{
			// An unduck grounded the player before the move.
			fixedVelocity = pd.lastVelocity;
			airOrigin = lastPosition;
		}
		ReplayToGround(pd.landGroundZ, gravity, airOrigin, fixedVelocity, landOrigin);
	}
	pd.landPos = landOrigin;
	
	pd.jumpDistance = (GCGetVectorDistance2D(pd.jumpPos, pd.landPos));
	if (pd.jumpType != JUMPTYPE_LAJ)
	{
		pd.jumpDistance += 32.0;
	}
	
	if (GCIsFloatInRange(pd.jumpDistance,
		g_jumpRange[pd.jumpType][0].FloatValue,
		g_jumpRange[pd.jumpType][1].FloatValue))
	{
		FinishTrackingJump(client, pd);
		PrintStats(client, pd);
	}
	else
	{
		DEBUG_CHAT(client, "bad jump distance %f", pd.jumpDistance);
	}
	ResetJump(pd);
}

void FinishTrackingJump(int client, PlayerData pd)
{
	// finish up stats:
	float xAxisVeer = FloatAbs(pd.landPos[0] - pd.jumpPos[0]);
	float yAxisVeer = FloatAbs(pd.landPos[1] - pd.jumpPos[1]);
	pd.jumpVeer = GCFloatMin(xAxisVeer, yAxisVeer);
	
	pd.jumpFwdRelease = pd.fwdReleaseFrame - pd.jumpFrame;
	pd.jumpSync = (pd.jumpSync / float(pd.jumpAirtime) * 100.0);
	
	for (int strafe; strafe < pd.strafeCount + 1; strafe++)
	{
		// average gain
		pd.strafeAvgGain[strafe] = (pd.strafeGain[strafe] / pd.strafeAirtime[strafe]);
		
		// efficiency!
		if (pd.strafeAvgEfficiencyCount[strafe])
		{
			pd.strafeAvgEfficiency[strafe] /= float(pd.strafeAvgEfficiencyCount[strafe]);
		}
		else
		{
			pd.strafeAvgEfficiency[strafe] = GC_FLOAT_NAN;
		}
		
		// sync
		
		if (pd.strafeAirtime[strafe] != 0.0)
		{
			pd.strafeSync[strafe] = (pd.strafeSync[strafe] / float(pd.strafeAirtime[strafe]) * 100.0);
		}
		else
		{
			pd.strafeSync[strafe] = 0.0;
		}
	}
	
	// airpath!
	{
		float delta[3];
		SubtractVectors(pd.landPos, pd.lastPosition, delta);
		pd.jumpAirpath += GCGetVectorLength2D(delta);
		if (pd.jumpType != JUMPTYPE_LAJ)
		{
			pd.jumpAirpath = (pd.jumpAirpath / (pd.jumpDistance - 32.0));
		}
		else
		{
			pd.jumpAirpath = (pd.jumpAirpath / (pd.jumpDistance));
		}
	}
	
	pd.jumpBlockDist = -1.0;
	pd.jumpLandEdge = -9999.9;
	pd.jumpEdge = -1.0;
	// Calculate block distance and jumpoff edge
	if (pd.jumpType != JUMPTYPE_LAJ)
	{
		int blockAxis = FloatAbs(pd.landPos[1] - pd.jumpPos[1]) > FloatAbs(pd.landPos[0] - pd.jumpPos[0]);
		int blockDir = FloatSign(pd.jumpPos[blockAxis] - pd.landPos[blockAxis]);
		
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
		tempPos = landOrigin;
		tempPos[blockAxis] += (jumpOrigin[blockAxis] - landOrigin[blockAxis]) / 2.0;
		
		float jumpEdge[3];
		bool edge = GCTraceBlock(tempPos, jumpOrigin, jumpEdge);
		
		tempPos = jumpOrigin;
		tempPos[blockAxis] += (landOrigin[blockAxis] - jumpOrigin[blockAxis]) / 2.0;
		
		bool block;
		float landEdge[3];
		block = GCTraceBlock(tempPos, landOrigin, landEdge);
		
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
			bool land = GCTraceBlock(tempPos, landOrigin, landEdge);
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
			if (land && pd.failedJump)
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
