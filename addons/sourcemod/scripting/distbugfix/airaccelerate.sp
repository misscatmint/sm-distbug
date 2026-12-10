static ConVar airMaxWishspeed;
static int surfaceFrictionOffset;
static int gameMovementPlayerOffset;
static int gameMovementMvOffset;
static int moveDataVelocityOffset;
static int moveDataOriginOffset;
static int moveDataMaxSpeedOffset;
static int moveDataViewAnglesOffset;
static int moveDataButtonsOffset;
static int moveDataForwardMoveOffset;
static int moveDataSideMoveOffset;
static int entityRefOffset;
static int traceEndposOffset;
static int tracePlaneOffset;
static ConVar standableNormal;
static int moveClient;
static Address moveData;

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
	moveDataViewAnglesOffset = GetGameDataKey(gameData, "CMoveData::m_vecViewAngles");
	moveDataButtonsOffset = GetGameDataKey(gameData, "CMoveData::m_nButtons");
	moveDataForwardMoveOffset = GetGameDataKey(gameData, "CMoveData::m_flForwardMove");
	moveDataSideMoveOffset = GetGameDataKey(gameData, "CMoveData::m_flSideMove");
	traceEndposOffset = GetGameDataKey(gameData, "CGameTrace::endpos");
	tracePlaneOffset = GetGameDataKey(gameData, "CGameTrace::plane");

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

	standableNormal = FindConVar("sv_standable_normal");
	if (!standableNormal)
	{
		SetFailState("Failed to find ConVar sv_standable_normal.");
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

	DynamicDetour playerMove = DynamicDetour.FromConf(gameData, "distbugfix::CCSGameMovement::PlayerMove");
	if (!playerMove || !playerMove.Enable(Hook_Pre, Detour_PlayerMove)
		|| !playerMove.Enable(Hook_Post, Detour_PlayerMovePost))
	{
		SetFailState("Failed to enable the CCSGameMovement::PlayerMove detour.");
	}

	DynamicDetour tryPlayerMove = DynamicDetour.FromConf(gameData, "distbugfix::CGameMovement::TryPlayerMove");
	if (!tryPlayerMove || !tryPlayerMove.Enable(Hook_Post, Detour_TryPlayerMovePost))
	{
		SetFailState("Failed to enable the CGameMovement::TryPlayerMove detour.");
	}

	Address moveHelper = gameData.GetAddress("IMoveHelper::sm_pSingleton");
	DynamicHook addToTouched = DynamicHook.FromConf(gameData, "distbugfix::IMoveHelper::AddToTouched");
	if (moveHelper == Address_Null || !addToTouched
		|| addToTouched.HookRaw(Hook_Pre, moveHelper, Hook_AddToTouched) == INVALID_HOOK_ID)
	{
		SetFailState("Failed to hook IMoveHelper::AddToTouched.");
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

static Address GetMoveData(Address gameMovement)
{
	return view_as<Address>(LoadFromAddress(gameMovement + view_as<Address>(gameMovementMvOffset), NumberType_Int32));
}

static void GetMoveDataVelocity(Address mv, float velocity[3])
{
	for (int i = 0; i < 3; i++)
	{
		velocity[i] = view_as<float>(LoadFromAddress(mv + view_as<Address>(moveDataVelocityOffset + i * 4), NumberType_Int32));
	}
}

static void GetMoveDataOrigin(Address mv, float origin[3])
{
	for (int i = 0; i < 3; i++)
	{
		origin[i] = view_as<float>(LoadFromAddress(mv + view_as<Address>(moveDataOriginOffset + i * 4), NumberType_Int32));
	}
}

static float GetMoveDataMaxSpeed(Address mv)
{
	return view_as<float>(LoadFromAddress(mv + view_as<Address>(moveDataMaxSpeedOffset), NumberType_Int32));
}

static void GetMoveDataViewAngles(Address mv, float angles[3])
{
	for (int i = 0; i < 3; i++)
	{
		angles[i] = view_as<float>(LoadFromAddress(mv + view_as<Address>(moveDataViewAnglesOffset + i * 4), NumberType_Int32));
	}
}

// At PostThink a fake client the move took off its ladder already reads as walking, so keep its movetype from before the move.
public MRESReturn Detour_PlayerMove(Address gameMovement)
{
	int client = GetClientFromGameMovement(gameMovement);
	if (GCIsValidClient(client, true) && IsFakeClient(client))
	{
		g_pd[client].moveStartMovetype = GetEntityMoveType(client);
	}
	return MRES_Ignored;
}

// After the move, so every plugin's changes to its inputs are in, and still before PostThink.
public MRESReturn Detour_PlayerMovePost(Address gameMovement)
{
	int client = GetClientFromGameMovement(gameMovement);
	if (!GCIsValidClient(client, true))
	{
		return MRES_Ignored;
	}

	Address mv = GetMoveData(gameMovement);
	g_pd[client].forwardmove = view_as<float>(LoadFromAddress(mv + view_as<Address>(moveDataForwardMoveOffset), NumberType_Int32));
	g_pd[client].sidemove = view_as<float>(LoadFromAddress(mv + view_as<Address>(moveDataSideMoveOffset), NumberType_Int32));
	if (LoadFromAddress(mv + view_as<Address>(moveDataButtonsOffset), NumberType_Int32) & IN_JUMP)
	{
		g_pd[client].lastJumpHeldTick = g_pd[client].tickCount;
	}
	GetMoveDataViewAngles(mv, g_pd[client].moveAngles);
	return MRES_Ignored;
}

public MRESReturn Detour_AirAccelerate(Address gameMovement, DHookParam params)
{
	int client = GetClientFromGameMovement(gameMovement);
	if (GCIsValidClient(client, true))
	{
		GetMoveDataVelocity(GetMoveData(gameMovement), g_pd[client].tickCall.velocityPre);
		if (g_pd[client].takeoffPending)
		{
			g_pd[client].takeoffPending = false;
			float origin[3];
			GetMoveDataOrigin(GetMoveData(gameMovement), origin);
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
	GetMoveDataVelocity(GetMoveData(gameMovement), g_pd[client].tickCall.velocityPost);
	g_pd[client].tickCall.surfaceFriction = GetEntDataFloat(client, surfaceFrictionOffset);
	g_pd[client].tickCall.airMaxWishspeed = airMaxWishspeed.FloatValue;
	g_pd[client].tickCall.maxspeed = GetMoveDataMaxSpeed(GetMoveData(gameMovement));
	float angles[3];
	GetMoveDataViewAngles(GetMoveData(gameMovement), angles);
	g_pd[client].tickCall.currentYaw = angles[1];

	// AirMove adds the base velocity before TryPlayerMove.
	float baseVelocity[3];
	GetEntPropVector(client, Prop_Data, "m_vecBaseVelocity", baseVelocity);
	AddVectors(g_pd[client].tickCall.velocityPost, baseVelocity, g_pd[client].tickMoveVelocityPre);
	moveClient = client;
	moveData = GetMoveData(gameMovement);
	return MRES_Ignored;
}

public MRESReturn Detour_TryPlayerMovePost(DHookReturn ret, DHookParam params)
{
	if (!moveClient)
	{
		return MRES_Ignored;
	}
	GetMoveDataVelocity(moveData, g_pd[moveClient].tickMoveVelocity);
	g_pd[moveClient].tickMoveCalled = true;
	moveClient = 0;
	return MRES_Ignored;
}

// The air move's first touch of ground it could stand on is where a jump lands, wherever the move goes after it.
public MRESReturn Hook_AddToTouched(DHookReturn ret, DHookParam params)
{
	if (!moveClient)
	{
		return MRES_Ignored;
	}
	float normal[3];
	params.GetObjectVarVector(1, tracePlaneOffset, ObjectValueType_Vector, normal);
	if (!g_pd[moveClient].tickFloorHit && normal[2] >= standableNormal.FloatValue)
	{
		g_pd[moveClient].tickFloorHit = true;
		params.GetObjectVarVector(1, traceEndposOffset, ObjectValueType_Vector, g_pd[moveClient].tickFloorContact);
	}
	g_pd[moveClient].tickTouched = true;
	// A touch whose hit normal leans sideways is a wall, not a floor or ceiling.
	if (FloatAbs(normal[0]) > JS_EPSILON || FloatAbs(normal[1]) > JS_EPSILON)
	{
		g_pd[moveClient].tickSideTouched = true;
	}
	return MRES_Ignored;
}
