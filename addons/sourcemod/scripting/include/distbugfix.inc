
#if defined _distbug_included
	#endinput
#endif
#define _distbug_included

#define DISTBUG_CONFIG_NAME "distbugfix"

#define CHAT_PREFIX     "{l}DB {g}|{d}"
#define CONSOLE_PREFIX  "DB |"
#if !defined DISTBUG_VERSION
#define DISTBUG_VERSION "dev"
#endif

#define MAX_EDGE        32.0
#define MAX_JUMP_FRAMES	150 // for frame based arrays
#define MAX_BHOP_FRAMES	5 // GOKZ's bhop window
#define MAX_CROUCHBUG_TICKS 6 // GOKZ's duckbug window: a jump this soon after a crouchbug landing doesn't count
#define MAX_GRAB_TICKS  10 // the most ticks a LAG's grab can come after its jump and still get a Grab mark
#define RUNUP_TICKS     16
#define MAX_RUNUP_TICKS 64 // also holds a weirdjump's whole fall
#define MAX_TICKS       (MAX_RUNUP_TICKS + MAX_JUMP_FRAMES)
#define MAX_TABLE_STRAFES 48 // GOKZ's strafe array size
#define RELEASE_HELD    9999 // the forward key was still held at landing
#define RELEASE_NO_KEY  -9999 // the forward key wasn't held in the RUNUP_TICKS before the reference
#define HUD_GRAPH_SECONDS 12 // as long as a chat line stays up
#define HUD_GRAPH_LENGTH  14000
#define JS_EPSILON      0.03125 // speed change too small to count as gain
#define JS_TOUCH_GRACE_PERIOD           0.04
#define JS_SPEED_MODIFICATION_TOLERANCE 0.1
#define EPSILON                         0.000001
#define JS_MAX_PUSH_TICKS               2 // a push this close before takeoff is in the takeoff speed
#define MAX_AIR_SECONDS                 10 // a jump still in the air this long ends there, which bounds its stored ticks
#define NOCLIP_RESET_TICKS              4 // GOKZ's noclip delay: no jump is reported this soon after noclip
#define MAX_WEIRDJUMP_DROP              (64.0 + JS_EPSILON)
#define MIN_DROPBHOP_DROP               1.5
#define MAX_DROPBHOP_DROP               132.0

#define MAX_COOKIE_SIZE 32

enum
{
	SETTINGS_DISTBUG_ENABLED      = (1 << 0),
	SETTINGS_SHOW_VEER_BEAM       = (1 << 1),
	SETTINGS_SHOW_JUMP_BEAM       = (1 << 2),
	SETTINGS_SHOW_HUD_GRAPH       = (1 << 3),
	SETTINGS_DISABLE_STRAFE_STATS = (1 << 4),
	SETTINGS_DISABLE_STRAFE_GRAPH = (1 << 5),
	SETTINGS_ADV_CHAT_STATS       = (1 << 6),
	SETTINGS_ALWAYS_PRINT         = (1 << 7),
}

enum JumpType
{
	// unprintable jumptypes. only for tracking
	JUMPTYPE_NONE,
	
	JUMPTYPE_LJ,  // longjump
	JUMPTYPE_WJ,  // weirdjump
	JUMPTYPE_LAJ, // ladderjump
	JUMPTYPE_LAG, // ladder glide
	JUMPTYPE_BH,  // bunnyhop
	JUMPTYPE_MBH, // multi bunnyhop
	JUMPTYPE_DBH, // drop bunnyhop
	JUMPTYPE_LAH, // ladderhop
	JUMPTYPE_JB,  // jumpbug
	JUMPTYPE_LBH, // lowpre bunnyhop, KZT only
	JUMPTYPE_LWJ, // lowpre weirdjump, KZT only
	JUMPTYPE_FALL, // walk-off
};

enum JumpDir
{
	JUMPDIR_FORWARDS,
	JUMPDIR_BACKWARDS,
	JUMPDIR_LEFT,
	JUMPDIR_RIGHT,
};

enum StrafeType
{
	STRAFETYPE_OVERLAP,         // IN_MOVELEFT and IN_MOVERIGHT are overlapping and sidespeed is 0
	STRAFETYPE_NONE,            // IN_MOVELEFT and IN_MOVERIGHT are both not pressed and sidespeed is 0
	
	STRAFETYPE_LEFT,            // only IN_MOVELEFT is down and sidespeed isn't 0.
	STRAFETYPE_OVERLAP_LEFT,    // IN_MOVELEFT and IN_MOVERIGHT are overlapping, but sidespeed is smaller than 0 (not 0)
	STRAFETYPE_NONE_LEFT,       // IN_MOVELEFT and IN_MOVERIGHT are both not pressed and sidespeed is smaller than 0 (not 0)
	
	STRAFETYPE_RIGHT,           // only IN_MOVERIGHT is down and sidespeed isn't 0.
	STRAFETYPE_OVERLAP_RIGHT,   // IN_MOVELEFT and IN_MOVERIGHT are overlapping, but sidespeed is bigger than 0 (not 0)
	STRAFETYPE_NONE_RIGHT,      // IN_MOVELEFT and IN_MOVERIGHT are both not pressed and sidespeed is bigger than 0 (not 0)
};

enum JumpBeamColour
{
	JUMPBEAM_NEUTRAL, // speed stays the same
	JUMPBEAM_LOSS,    // speed loss
	JUMPBEAM_GAIN,    // speed gain
	JUMPBEAM_DUCK,    // duck key down
};

// One CGameMovement::AirAccelerate call, as the engine ran it.
// A call without keys takes the move's max speed as its wish speed for the best angle and gain.
enum struct AACall
{
	bool called;
	float velocityPre[3];
	float wishdir[3];
	float wishspeed;
	float accel;
	float velocityPost[3];
	float surfaceFriction;
	float airMaxWishspeed;
	float maxspeed;
	float currentYaw;

	float CalcAccelSpeed()
	{
		float wishspeed = this.wishspeed == 0.0 ? this.maxspeed : this.wishspeed;
		return this.accel * wishspeed * this.surfaceFriction * GetTickInterval();
	}

	float CalcIdealYaw()
	{
		float accelspeed = this.CalcAccelSpeed();
		if (accelspeed <= 0.0)
		{
			return 180.0;
		}
		float speed = GCGetVectorLength2D(this.velocityPre);
		if (speed == 0.0)
		{
			return 0.0;
		}
		float tmp = this.airMaxWishspeed - accelspeed;
		if (tmp <= 0.0)
		{
			return 90.0;
		}
		if (tmp < speed)
		{
			return RadToDeg(ArcCosine(tmp / speed));
		}
		return 0.0;
	}

	float CalcMinYaw()
	{
		float speed = GCGetVectorLength2D(this.velocityPre);
		if (speed <= this.airMaxWishspeed)
		{
			return 0.0;
		}
		return RadToDeg(ArcCosine(this.airMaxWishspeed / speed));
	}

	float CalcMaxYaw()
	{
		float accelspeed = this.CalcAccelSpeed();
		float speed = GCGetVectorLength2D(this.velocityPre);
		float numer = -this.airMaxWishspeed;
		float denom = speed;
		if (accelspeed <= 2.0 * this.airMaxWishspeed)
		{
			numer = -accelspeed;
			denom = 2.0 * speed;
		}
		if (denom < FloatAbs(numer))
		{
			return this.CalcIdealYaw();
		}
		return RadToDeg(ArcCosine(numer / denom));
	}

	// The most 2D speed this call could have added.
	float CalcIdealGain()
	{
		float speed = GCGetVectorLength2D(this.velocityPre);
		float accelspeed = GCFloatMin(this.CalcAccelSpeed(), this.airMaxWishspeed);
		return SquareRoot(speed * speed + accelspeed * accelspeed
			+ 2.0 * accelspeed * speed * Cosine(DegToRad(this.CalcIdealYaw()))) - speed;
	}

	// How far the velocity turns on this call at the ideal angle, so how fast the view must turn
	// to keep that angle.
	float CalcIdealTurn()
	{
		float speed = GCGetVectorLength2D(this.velocityPre);
		float accelspeed = GCFloatMin(this.CalcAccelSpeed(), this.airMaxWishspeed);
		float idealYaw = DegToRad(this.CalcIdealYaw());
		return RadToDeg(ArcTangent2(accelspeed * Sine(idealYaw), speed + accelspeed * Cosine(idealYaw)));
	}
}

// Per-strafe stats, counted in ticks with an air accelerate call.
enum struct Strafe
{
	int turn; // 1 left, -1 right, 0 not turning yet
	int calls;
	int sync;
	int badAngles;
	int overlap;
	int deadair;
	float gain;
	float loss;
	float extGain;
	float extLoss;
	float max;
	float width;
	float maxGain;
	int angRatioCount;
	float angRatioAvg;
	float angRatioMed;
	float angRatioMax;
}

// What distbug keeps of one tick, for the stats and the graphs.
enum struct TickRecord
{
	int tickCount;
	AACall call; // called on every tick that moved in the air
	int buttons;
	float forwardmove;
	float sidemove;
	float yawDiff;
	float speed; // 2D speed at the end of the tick
	float extGain; // 2D speed change from the last tick's end to the call: pushes, triggers
	float collisionGain; // 2D speed change from the call to the tick's end: walls
	bool moved; // a wall changed the 2D velocity after the call
	bool ducked;
	bool contact; // ended on the ground or a ladder
	bool ladder;
	bool jumped; // in the air since a jump
}

enum struct PlayerData
{
	int tickCount;
	int buttons;
	int lastButtons;
	int flags;
	int lastFlags;
	int framesOnGround;
	int framesInAir;
	MoveType movetype;
	MoveType lastMovetype;
	MoveType moveStartMovetype; // a fake client's movetype when its last move started
	bool botLadder; // a fake client's move started on a ladder and left it on another movetype
	float stamina;
	float forwardmove;
	float sidemove;
	float gravity;
	float angles[3];
	float lastAngles[3];
	float moveAngles[3]; // the view angles the last move ran with
	float position[3];
	float lastPosition[3];
	float velocity[3];
	float lastVelocity[3];
	float lastGroundPos[3]; // last position where the player left the ground.
	float ladderNormal[3];
	bool lastGroundPosWalkedOff;
	bool landedDucked;
	bool airFromJump;
	int ladderGrabTick; // the tick the player last grabbed a ladder
	
	int prespeedFog;
	float prespeedStamina;
	
	float jumpGroundZ;
	bool ladderTopInside; // the LAJ's ladder-top trace started inside the ladder, so it found no top
	float lagFloorZ; // a LAG's Height and Offset reference, the ground under floorPos when it left the ladder
	float jumpPos[3]; // where the jump left from, on the ground under it except for a LAJ
	float takeoffZ; // jumpPos[2], kept through ResetJump for the next jump's type
	float jumpAngles[3];
	float landGroundZ;
	float landPos[3];
	
	bool trackingJump;
	bool takeoffPending; // jumped this tick, and the move hasn't reached the air yet
	bool failedJump;
	bool failstatHadReason; // a reason was set by the tick the failstat crossed takeoff height, other than a wall touch on that tick
	bool jumpGotFailstats;
	bool jumpLower; // landed lower than it took off
	bool jumpHigher; // landed higher than it took off
	bool landedByJumpbug; // ended where a jumpbug touched down
	bool jumpGrabbedLadder; // ended by grabbing a ladder
	char jumpReason[64]; // the reason the jump doesn't count, if any
	char jumpTypeReason[64]; // why the jump breaks its type's rules, if it does
	int jumpWallTick; // the tick a wall touch became the jump's reason
	int jumpTouchTicks;
	float jumpTickSpeed; // the last tick's 2D speed as GOKZ keeps it, for "Invalid gains"
	bool hitHeadWhileRising; // the last jump touched something while rising, which keeps until the next jump starts
	int lastNoclipTick;
	int lastPushTick;
	int lastTeleportTick;
	int lastJumpHeldTick;
	int lastJumpTick; // the tick of the last engine jump event
	int crouchbugTick; // the tick of the last crouchbug landing, or -1
	bool ladderGlide; // jump held, inside the window the grab opened, on every ladder tick since the grab or a jump pressed on the ladder
	float floorPos[3]; // where the player last stood on the ground, off a ladder
	
	// jump data
	JumpType jumpType;
	JumpType lastJumpType;
	JumpDir jumpDir;
	int forwardButton;
	float jumpDistance;
	float jumpPrespeed;
	float jumpMaxspeed;
	float jumpAirpath;
	float jumpEdge;
	float jumpLandEdge;
	float jumpBlockDist;
	float jumpHeight;
	float jumpJumpoffAngle;
	int jumpAirtime;
	int jumpRelease;
	int jumpGrab; // a LAG's grab against its last jump, in ticks
	int releaseRef; // index in ticks of the tick Release counts from
	int releaseEarly; // ticks the forward key was up before releaseRef, or RELEASE_NO_KEY
	int jumpDuck;
	int jumpDuckEnd;
	
	int strafeCount; // the strafes are in g_strafes
	Strafe jumpTotals; // the strafes' sums

	float jumpBeamX[MAX_JUMP_FRAMES];
	float jumpBeamY[MAX_JUMP_FRAMES];
	JumpBeamColour jumpBeamColour[MAX_JUMP_FRAMES];

	AACall tickCall; // this tick's call, if any
	// This tick's air move after the call: the velocity it ended with, and where it first touched a floor.
	float tickMoveVelocity[3];
	bool tickFloorHit;
	float tickFloorContact[3];
	// Whether that move ran, its velocity before it, and its touches.
	bool tickMoveCalled;
	float tickMoveVelocityPre[3];
	bool tickTouched;
	bool tickSideTouched;
	// A teleport during the tracked jump, and when it came after this tick's move, the player just before it.
	bool teleportedBeforeMove;
	bool teleportedAfterMove;
	float teleportPos[3];
	float teleportVelocity[3];
	TickRecord tick; // this tick

	// The run-up's ticks come first in g_jumpTicks, then the jump's own.
	int runupTicks;
	int ladderTicks; // a ladder jump's ticks on the ladder, from its grab
	bool runupPrevKnown; // whether the tick before the run-up was recorded
	bool runupPrevAir;
	bool runupPrevContact;
}

stock void ToggleCVar(ConVar cvar)
{
	cvar.BoolValue = !cvar.BoolValue;
}

stock void GetRealLandingOrigin(float landGroundZ, const float origin[3], const float velocity[3], float result[3])
{
	if ((origin[2] - landGroundZ) == 0.0)
	{
		result = origin;
		return;
	}
	
	// this is like this because it works
	float frametime = GetTickInterval();
	float verticalDistance = origin[2] - (origin[2] + velocity[2] * frametime);
	float fraction = (origin[2] - landGroundZ) / verticalDistance;
	
	float addDistance[3];
	addDistance = velocity;
	ScaleVector(addDistance, frametime * fraction);
	
	AddVectors(origin, addDistance, result);
}

/**
 * Steps the engine's air ticks from the end of a tick until the feet reach the ground:
 * half the gravity, a straight move, then the other half, as the engine moves a player.
 * A player who isn't falling at the tick's end touches down straight below.
 *
 * @param landGroundZ		Height of the ground.
 * @param gravity			sv_gravity times the player's gravity.
 * @param origin			Origin at the end of the tick.
 * @param velocity			Velocity at the end of the tick.
 * @param result			Where the feet reach the ground.
 */
stock void ReplayToGround(float landGroundZ, float gravity, const float origin[3], const float velocity[3], float result[3])
{
	result = origin;
	float frametime = GetTickInterval();
	float halfStep = gravity * 0.5 * frametime;
	float vz = velocity[2];
	if (vz >= 0.0 || halfStep <= 0.0)
	{
		result[2] = landGroundZ;
		return;
	}
	for (;;)
	{
		vz -= halfStep;
		float drop = -vz * frametime;
		float fraction = (result[2] - landGroundZ) / drop;
		if (fraction <= 1.0)
		{
			fraction = GCFloatMax(fraction, 0.0);
			result[0] += velocity[0] * frametime * fraction;
			result[1] += velocity[1] * frametime * fraction;
			result[2] = landGroundZ;
			return;
		}
		result[0] += velocity[0] * frametime;
		result[1] += velocity[1] * frametime;
		result[2] -= drop;
		vz -= halfStep;
	}
}

stock int FloatSign(float value)
{
	if (value > 0.0)
	{
		return 1;
	}
	else if (value < 0.0)
	{
		return -1;
	}
	return 0;
}

stock int FloatSign2(float value)
{
	if (value >= 0.0)
	{
		return 1;
	}
	// else if (value < 0.0)
	return -1;
}

stock void ShowPanel(int client, int duration, const char[] message)
{
	Event show_survival_respawn_status = CreateEvent("show_survival_respawn_status");
	if (show_survival_respawn_status == INVALID_HANDLE)
	{
		return;
	}
	
	show_survival_respawn_status.SetString("loc_token", message);
	show_survival_respawn_status.SetInt("duration", duration);
	show_survival_respawn_status.SetInt("userid", -1);
	
	if (client == -1)
	{
		show_survival_respawn_status.Fire();
	}
	else
	{
		show_survival_respawn_status.FireToClient(client);
		show_survival_respawn_status.Cancel();
	}
}
