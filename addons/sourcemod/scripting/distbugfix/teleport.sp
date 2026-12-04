static DynamicHook teleportHook;
static DynamicHook acceptInputHook;

void OnPluginStart_Teleport()
{
	GameData gameData = new GameData("sdktools.games");
	int offset = gameData.GetOffset("Teleport");
	delete gameData;
	if (offset == -1)
	{
		SetFailState("Failed to get the Teleport offset from gamedata sdktools.games.");
	}
	teleportHook = new DynamicHook(offset, HookType_Entity, ReturnType_Void, ThisPointer_CBaseEntity);
	teleportHook.AddParam(HookParamType_VectorPtr);
	teleportHook.AddParam(HookParamType_ObjectPtr);
	teleportHook.AddParam(HookParamType_VectorPtr);
	teleportHook.AddParam(HookParamType_Bool);

	gameData = new GameData("sdktools.games/engine.csgo");
	offset = gameData.GetOffset("AcceptInput");
	delete gameData;
	if (offset == -1)
	{
		SetFailState("Failed to get the AcceptInput offset from gamedata sdktools.games/engine.csgo.");
	}
	acceptInputHook = new DynamicHook(offset, HookType_Entity, ReturnType_Bool, ThisPointer_CBaseEntity);
	acceptInputHook.AddParam(HookParamType_CharPtr);
	acceptInputHook.AddParam(HookParamType_CBaseEntity);
	acceptInputHook.AddParam(HookParamType_CBaseEntity);
	// variant_t, passed by value: a 12-byte union and two ints.
	acceptInputHook.AddParam(HookParamType_Object, 20, DHookPass_ByVal | DHookPass_ODTOR | DHookPass_OCTOR | DHookPass_OASSIGNOP);
	acceptInputHook.AddParam(HookParamType_Int);
}

void OnClientPutInServer_Teleport(int client)
{
	teleportHook.HookEntity(Hook_Pre, client, Hook_Teleport);
	acceptInputHook.HookEntity(Hook_Pre, client, Hook_AcceptInput);
}

// A Teleport without an origin, such as GOKZ setting a player's speed, moves nobody.
public MRESReturn Hook_Teleport(int client, DHookParam params)
{
	if (!params.IsNull(1))
	{
		OnPlayerTeleported(client);
	}
	return MRES_Ignored;
}

// A map can set a player's origin through AddOutput, which moves the player without a Teleport.
public MRESReturn Hook_AcceptInput(int client, DHookReturn ret, DHookParam params)
{
	char input[64];
	params.GetString(1, input, sizeof(input));
	if (!StrEqual(input, "AddOutput"))
	{
		return MRES_Ignored;
	}
	char value[64];
	params.GetObjectVarString(4, 0, ObjectValueType_String, value, sizeof(value));
	char key[16];
	SplitString(value, " ", key, sizeof(key));
	if (StrEqual(key, "origin", false))
	{
		OnPlayerTeleported(client);
	}
	return MRES_Ignored;
}

// The jump ends with the last tick before the teleport, and its PostThink tracks it.
static void OnPlayerTeleported(int client)
{
	g_pd[client].lastTeleportTick = g_pd[client].tickCount;
	if (!g_pd[client].trackingJump || g_pd[client].teleportedBeforeMove || g_pd[client].teleportedAfterMove)
	{
		return;
	}
	if (!g_pd[client].tickCall.called)
	{
		g_pd[client].teleportedBeforeMove = true;
		return;
	}
	g_pd[client].teleportedAfterMove = true;
	GetClientAbsOrigin(client, g_pd[client].teleportPos);
	GetClientEyeAngles(client, g_pd[client].teleportAngles);
	GCGetClientVelocity(client, g_pd[client].teleportVelocity);
}
