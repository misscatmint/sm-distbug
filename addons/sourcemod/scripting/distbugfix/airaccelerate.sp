static ConVar airMaxWishspeed;
static int surfaceFrictionOffset;
static int gameMovementPlayerOffset;
static int gameMovementMvOffset;
static int moveDataVelocityOffset;
static int moveDataOriginOffset;
static int moveDataMaxSpeedOffset;
static int entityRefOffset;

void OnPluginStart_AirAccelerate()
{
	GameData gameData = LoadGameConfigFile("distbugfix.games");
	if (!gameData)
	{
		SetFailState("Failed to load gamedata distbugfix.games.");
	}

	gameMovementPlayerOffset = GetGameDataKey(gameData, "CGameMovement::player");
	gameMovementMvOffset = GetGameDataKey(gameData, "CGameMovement::mv");
	moveDataVelocityOffset = GetGameDataKey(gameData, "CMoveData::m_vecVelocity");
	moveDataOriginOffset = GetGameDataKey(gameData, "CMoveData::m_vecAbsOrigin");
	moveDataMaxSpeedOffset = GetGameDataKey(gameData, "CMoveData::m_flMaxSpeed");

	// The gamedata's friction offset counts back from this netprop, as in gokz-momsurffix.
	int netprop = FindSendPropInfo("CBasePlayer", "m_ubEFNoInterpParity");
	if (netprop <= 0)
	{
		SetFailState("Failed to find CBasePlayer::m_ubEFNoInterpParity.");
	}
	surfaceFrictionOffset = netprop - GetGameDataKey(gameData, "CBasePlayer::m_surfaceFriction");

	airMaxWishspeed = FindConVar("sv_air_max_wishspeed");
	if (!airMaxWishspeed)
	{
		SetFailState("Failed to find ConVar sv_air_max_wishspeed.");
	}

	DynamicDetour detour = DynamicDetour.FromConf(gameData, "distbugfix::CGameMovement::AirAccelerate");
	if (!detour)
	{
		SetFailState("Failed to find the CGameMovement::AirAccelerate detour config.");
	}
	if (!detour.Enable(Hook_Pre, Detour_AirAccelerate)
		|| !detour.Enable(Hook_Post, Detour_AirAcceleratePost))
	{
		SetFailState("Failed to enable the CGameMovement::AirAccelerate detour.");
	}
	delete gameData;
}

static int GetGameDataKey(GameData gameData, const char[] key)
{
	char buffer[16];
	if (!gameData.GetKeyValue(key, buffer, sizeof(buffer)))
	{
		SetFailState("Failed to get %s from gamedata distbugfix.games.", key);
	}
	return StringToInt(buffer);
}

static int GetClientFromGameMovement(Address gameMovement)
{
	// Looked up on first use: the world entity may not exist at plugin start.
	if (!entityRefOffset)
	{
		int angRotation = FindDataMapInfo(0, "m_angRotation");
		int viewOffset = FindDataMapInfo(0, "m_vecViewOffset");
		if (angRotation == -1 || viewOffset == -1 || angRotation + 0x0C != viewOffset - 0x04)
		{
			LogError("Failed to find the CBaseEntity::m_RefEHandle offset.");
			return -1;
		}
		entityRefOffset = angRotation + 0x0C;
	}
	Address player = view_as<Address>(LoadFromAddress(gameMovement + view_as<Address>(gameMovementPlayerOffset), NumberType_Int32));
	return EntRefToEntIndex(LoadFromAddress(player + view_as<Address>(entityRefOffset), NumberType_Int32) | (1 << 31));
}

static void GetMoveDataVelocity(Address gameMovement, float velocity[3])
{
	Address moveData = view_as<Address>(LoadFromAddress(gameMovement + view_as<Address>(gameMovementMvOffset), NumberType_Int32));
	for (int i = 0; i < 3; i++)
	{
		velocity[i] = view_as<float>(LoadFromAddress(moveData + view_as<Address>(moveDataVelocityOffset + i * 4), NumberType_Int32));
	}
}

static void GetMoveDataOrigin(Address gameMovement, float origin[3])
{
	Address moveData = view_as<Address>(LoadFromAddress(gameMovement + view_as<Address>(gameMovementMvOffset), NumberType_Int32));
	for (int i = 0; i < 3; i++)
	{
		origin[i] = view_as<float>(LoadFromAddress(moveData + view_as<Address>(moveDataOriginOffset + i * 4), NumberType_Int32));
	}
}

static float GetMoveDataMaxSpeed(Address gameMovement)
{
	Address moveData = view_as<Address>(LoadFromAddress(gameMovement + view_as<Address>(gameMovementMvOffset), NumberType_Int32));
	return view_as<float>(LoadFromAddress(moveData + view_as<Address>(moveDataMaxSpeedOffset), NumberType_Int32));
}

public MRESReturn Detour_AirAccelerate(Address gameMovement, DHookParam params)
{
	int client = GetClientFromGameMovement(gameMovement);
	if (GCIsValidClient(client, true))
	{
		GetMoveDataVelocity(gameMovement, g_pd[client].tickCall.velocityPre);
		if (g_pd[client].takeoffPending)
		{
			g_pd[client].takeoffPending = false;
			float origin[3];
			GetMoveDataOrigin(gameMovement, origin);
			// The engine's jump ducks a fake client not holding duck, lifting it 9 off the ground
			// before this call, unless a plugin patches that out as gokz-replays does.
			float ground[3];
			if (IsFakeClient(client) && !GCTraceGround(client, origin, ground))
			{
				origin[2] -= 9.0;
			}
			SetTakeoff(client, g_pd[client], origin, g_pd[client].tickCall.velocityPre);
		}
	}
	return MRES_Ignored;
}

public MRESReturn Detour_AirAcceleratePost(Address gameMovement, DHookParam params)
{
	int client = GetClientFromGameMovement(gameMovement);
	if (!GCIsValidClient(client, true))
	{
		return MRES_Ignored;
	}

	g_pd[client].tickCall.called = true;
	params.GetVector(1, g_pd[client].tickCall.wishdir);
	g_pd[client].tickCall.wishspeed = params.Get(2);
	g_pd[client].tickCall.accel = params.Get(3);
	GetMoveDataVelocity(gameMovement, g_pd[client].tickCall.velocityPost);
	g_pd[client].tickCall.surfaceFriction = GetEntDataFloat(client, surfaceFrictionOffset);
	g_pd[client].tickCall.airMaxWishspeed = airMaxWishspeed.FloatValue;
	g_pd[client].tickCall.maxspeed = GetMoveDataMaxSpeed(gameMovement);
	float angles[3];
	GetClientEyeAngles(client, angles);
	g_pd[client].tickCall.currentYaw = angles[1];
	return MRES_Ignored;
}
