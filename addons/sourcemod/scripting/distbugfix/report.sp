bool IsSpectating(int spectator, int target)
{
	if (spectator != target && GCIsValidClient(spectator))
	{
		int specMode = GetEntProp(spectator, Prop_Send, "m_iObserverMode");
		if (specMode == 4 || specMode == 5)
		{
			if (GetEntPropEnt(spectator, Prop_Send, "m_hObserverTarget") == target)
			{
				return true;
			}
		}
	}
	return false;
}

void ClientAndSpecsPrintChat(int client, const char[] format, any ...)
{
	static char message[1024];
	VFormat(message, sizeof(message), format, 3);
	CPrintToChat(client, "%s", message);

	for (int spec = 1; spec <= MaxClients; spec++)
	{
		if (IsSpectating(spec, client) && IsSettingEnabled(spec, SETTINGS_DISTBUG_ENABLED))
		{
			CPrintToChat(spec, "%s", message);
		}
	}
}

void ClientAndSpecsPrintConsole(int client, const char[] format, any ...)
{
	static char message[1024];
	VFormat(message, sizeof(message), format, 3);
	PrintToConsole(client, "%s", message);

	for (int spec = 1; spec < MAXPLAYERS; spec++)
	{
		if (IsSpectating(spec, client) && IsSettingEnabled(spec, SETTINGS_DISTBUG_ENABLED))
		{
			PrintToConsole(spec, "%s", message);
		}
	}
}

void PrintStats(int client, PlayerData pd)
{
	// beams!
	if (IsSettingEnabled(client, SETTINGS_SHOW_VEER_BEAM))
	{
		float beamEnd[3];
		beamEnd[0] = pd.landPos[0];
		beamEnd[1] = pd.jumpPos[1];
		beamEnd[2] = pd.landPos[2];
		float jumpPos[3];
		float landPos[3];
		for (int i = 0; i < 3; i++)
		{
			jumpPos[i] = pd.jumpPos[i];
			landPos[i] = pd.landPos[i];
		}

		GCTE_SetupBeamPoints(.start = jumpPos, .end = landPos, .modelIndex = g_beamSprite,
							 .life = 5.0, .width = 1.0, .endWidth = 1.0, .colour = {255, 255, 255, 95});
		TE_SendToClient(client);

		// x axis
		GCTE_SetupBeamPoints(.start = jumpPos, .end = beamEnd, .modelIndex = g_beamSprite,
							 .life = 5.0, .width = 1.0, .endWidth = 1.0, .colour = {255, 0, 255, 95});
		TE_SendToClient(client);
		// y axis
		GCTE_SetupBeamPoints(.start = landPos, .end = beamEnd, .modelIndex = g_beamSprite,
							 .life = 5.0, .width = 1.0, .endWidth = 1.0, .colour = {0, 255, 0, 95});
		TE_SendToClient(client);
	}

	if (IsSettingEnabled(client, SETTINGS_SHOW_JUMP_BEAM))
	{
		float beamPos[3];
		float lastBeamPos[3];
		beamPos[0] = pd.jumpPos[0];
		beamPos[1] = pd.jumpPos[1];
		beamPos[2] = pd.jumpPos[2];
		for (int i = 1; i < pd.jumpAirtime && i < MAX_JUMP_FRAMES; i++)
		{
			lastBeamPos = beamPos;
			beamPos[0] = pd.jumpBeamX[i];
			beamPos[1] = pd.jumpBeamY[i];

			int colour[4] = {255, 191, 0, 255};
			if (pd.jumpBeamColour[i] == JUMPBEAM_LOSS)
			{
				colour = {255, 0, 255, 255};
			}
			else if (pd.jumpBeamColour[i] == JUMPBEAM_GAIN)
			{
				colour = {0, 127, 0, 255};
			}
			else if (pd.jumpBeamColour[i] == JUMPBEAM_DUCK)
			{
				colour = {0, 31, 127, 255};
			}

			GCTE_SetupBeamPoints(.start = lastBeamPos, .end = beamPos, .modelIndex = g_beamSprite,
							 .life = 5.0, .width = 1.0, .endWidth = 1.0, .colour = colour);
			TE_SendToClient(client);
		}
	}

	char fwdRelease[32] = "";
	if (pd.jumpFwdRelease == 0)
	{
		FormatEx(fwdRelease, sizeof(fwdRelease), "Fwd: {gr}0");
	}
	else if (GCIntAbs(pd.jumpFwdRelease) > 16)
	{
		FormatEx(fwdRelease, sizeof(fwdRelease), "Fwd: {dr}No");
	}
	else if (pd.jumpFwdRelease > 0)
	{
		FormatEx(fwdRelease, sizeof(fwdRelease), "Fwd: {dr}+%i", pd.jumpFwdRelease);
	}
	else
	{
		FormatEx(fwdRelease, sizeof(fwdRelease), "Fwd: {sb}%i", pd.jumpFwdRelease);
	}

	char edge[32] = "";
	char chatEdge[32] = "";
	bool hasEdge = false;
	if (pd.jumpEdge >= 0.0 && pd.jumpEdge < MAX_EDGE)
	{
		FormatEx(edge, sizeof(edge), "Edge: %.4f", pd.jumpEdge);
		FormatEx(chatEdge, sizeof(chatEdge), "Edge: {l}%.2f{g}", pd.jumpEdge);
		hasEdge = true;
	}

	char block[32] = "";
	char chatBlock[32] = "";
	bool hasBlock = false;
	if (GCIsFloatInRange(pd.jumpBlockDist,
		g_jumpRange[pd.jumpType][0].FloatValue,
		g_jumpRange[pd.jumpType][1].FloatValue))
	{
		FormatEx(block, sizeof(block), "Block: %i", RoundFloat(pd.jumpBlockDist));
		FormatEx(chatBlock, sizeof(chatBlock), "({l}%i{g})", RoundFloat(pd.jumpBlockDist));
		hasBlock = true;
	}

	char landEdge[32] = "";
	bool hasLandEdge = false;
	if (FloatAbs(pd.jumpLandEdge) < MAX_EDGE)
	{
		FormatEx(landEdge, sizeof(landEdge), "Land Edge: %.4f", pd.jumpLandEdge);
		hasLandEdge = true;
	}

	char fog[32];
	bool hasFOG = false;
	if (pd.prespeedFog <= MAX_BHOP_FRAMES && pd.prespeedFog >= 0)
	{
		FormatEx(fog, sizeof(fog), "FOG: %i", pd.prespeedFog);
		hasFOG = true;
	}

	char stamina[32];
	bool hasStamina = false;
	if (pd.prespeedStamina != 0.0)
	{
		FormatEx(stamina, sizeof(stamina), "Stamina: %.1f", pd.prespeedStamina);
		hasStamina = true;
	}

	char offset[32];
	bool hasOffset = false;
	if (pd.jumpGroundZ != pd.jumpPos[2])
	{
		FormatEx(offset, sizeof(offset), "Ground offset: %.4f", pd.jumpPos[2] - pd.jumpGroundZ);
		hasOffset = true;
	}

	char chatStats[1024];
	if (!IsSettingEnabled(client, SETTINGS_ADV_CHAT_STATS))
	{
		FormatEx(chatStats, sizeof(chatStats), CHAT_PREFIX..." {g}%s%s: {l}%.3f {d}[{g}%s%sVeer: {l}%.1f"...CHAT_SPACER...\
													"%s"...CHAT_SPACER..."Sync: {l}%.0f"...CHAT_SPACER..."Max: {l}%.0f{d}]",
			pd.failedJump ? "F " : "",
			g_jumpTypes[pd.jumpType],
			pd.jumpDistance,

			chatEdge,
			hasEdge ? CHAT_SPACER : "",
			pd.jumpVeer,
			fwdRelease,
			pd.jumpSync,
			pd.jumpMaxspeed
		);
	}
	else
	{
		FormatEx(chatStats, sizeof(chatStats), CHAT_PREFIX..." {g}%s%s: {l}%.4f {d}[{g}%s%s%s%sPre: {l}%.2f"...CHAT_SPACER..."Airpath: {l}%.3f"...CHAT_SPACER...\
												"Max: {l}%.1f"...CHAT_SPACER..."Veer: {l}%.1f"...CHAT_SPACER..."Sync: {l}%.0f"...CHAT_SPACER...\
												"%s{l}%i"...CHAT_SPACER..."%s"...CHAT_SPACER..."OL/DA: {l}%i{g}/{l}%i{d}]",
			pd.failedJump ? "F " : "",
			g_jumpTypes[pd.jumpType],
			pd.jumpDistance,

			chatEdge,
			hasBlock ? " " : "",
			chatBlock,
			hasEdge ? CHAT_SPACER : "",
			pd.jumpPrespeed,
			pd.jumpAirpath,
			pd.jumpMaxspeed,
			pd.jumpVeer,
			pd.jumpSync,
			pd.jumpType != JUMPTYPE_LAJ ? "Jump Ang: " : "Air: ",
			pd.jumpType != JUMPTYPE_LAJ ? RoundFloat(pd.jumpJumpoffAngle) : pd.jumpAirtime,
			fwdRelease,
			pd.jumpOverlap,
			pd.jumpDeadair
		);
	}

	ClientAndSpecsPrintChat(client, "%s", chatStats);

	// TODO: remove jump direction from ladderjumps
	char consoleStats[1024];
	FormatEx(consoleStats, sizeof(consoleStats), "\n"...CONSOLE_PREFIX..." %s%s: %.5f [%s%s%s%sVeer: %.4f | %s | Sync: %.2f | Max: %.3f]\n"...\
												   "[%s%sPre: %.4f | OL/DA: %i/%i | Jumpoff Angle: %.3f | Airpath: %.4f]\n"...\
												   "[Strafes: %i | Airtime: %i | Jump Direction: %s | %s%sHeight: %.4f%s%s%s%s]",
		pd.failedJump ? "FAILED " : "",
		g_jumpTypes[pd.jumpType],
		pd.jumpDistance,
		block,
		hasBlock ? " | " : "",
		edge,
		hasEdge ? " | " : "",
		pd.jumpVeer,
		fwdRelease,
		pd.jumpSync,
		pd.jumpMaxspeed,

		landEdge,
		hasLandEdge ? " | " : "",
		pd.jumpPrespeed,
		pd.jumpOverlap,
		pd.jumpDeadair,
		pd.jumpJumpoffAngle,
		pd.jumpAirpath,

		pd.strafeCount + 1,
		pd.jumpAirtime,
		g_jumpDirString[pd.jumpDir],
		fog,
		hasFOG ? " | " : "",
		pd.jumpHeight,
		hasOffset ? " | " : "",
		offset,
		hasStamina ? " | " : "",
		stamina
	);

	CRemoveTags(consoleStats, sizeof(consoleStats));
	ClientAndSpecsPrintConsole(client, consoleStats);

	if (!IsSettingEnabled(client, SETTINGS_DISABLE_STRAFE_STATS))
	{
		ClientAndSpecsPrintConsole(client, " #.  Sync    Gain   Loss   Max  Air  OL  DA  AvgGain  Avg efficiency, (max efficiency)");
		for (int strafe; strafe <= pd.strafeCount && strafe < MAX_STRAFES; strafe++)
		{
			ClientAndSpecsPrintConsole(client, "%2i. %5.1f%% %6.2f %6.2f  %5.1f %3i %3i %3i  %3.2f     %3i%% (%3i%%)",
				strafe + 1,
				pd.strafeSync[strafe],
				pd.strafeGain[strafe],
				pd.strafeLoss[strafe],
				pd.strafeMax[strafe],
				pd.strafeAirtime[strafe],
				pd.strafeOverlap[strafe],
				pd.strafeDeadair[strafe],
				pd.strafeAvgGain[strafe],
				RoundFloat(pd.strafeAvgEfficiency[strafe]),
				RoundFloat(pd.strafeMaxEfficiency[strafe])
			);
		}
	}

	// hud text
	char strafeLeft[512] = "";
	int slIndex;
	char strafeRight[512] = "";
	int srIndex;
	char mouseLeft[512] = "";
	int mlIndex;
	char mouseRight[512] = "";
	int mrIndex;

	char hudStrafeLeft[4096] = "";
	int hslIndex;
	char hudStrafeRight[4096] = "";
	int hsrIndex;
	char hudMouse[4096] = "";
	int hmIndex;

	char mouseColours[][] = {
		"<font color='#FFBF00'>|",
		"<font color='#000000'>|",
		"<font color='#003FFF'>|"
	};

	// nonsensical default values, so that the first comparison check fails
	StrafeType lastStrafeTypeLeft = STRAFETYPE_NONE_RIGHT + STRAFETYPE_NONE_RIGHT;
	StrafeType lastStrafeTypeRight = STRAFETYPE_NONE_RIGHT + STRAFETYPE_NONE_RIGHT;
	int lastMouseIndex = 9999;
	for (int i = 0; i < pd.jumpAirtime && i < MAX_JUMP_FRAMES; i++)
	{
		StrafeType strafeTypeLeft = pd.strafeGraph[i];
		StrafeType strafeTypeRight = pd.strafeGraph[i];

		if (strafeTypeLeft == STRAFETYPE_RIGHT
			|| strafeTypeLeft == STRAFETYPE_NONE_RIGHT
			|| strafeTypeLeft == STRAFETYPE_OVERLAP_RIGHT)
		{
			strafeTypeLeft = STRAFETYPE_NONE;
		}

		if (strafeTypeRight == STRAFETYPE_LEFT
			|| strafeTypeRight == STRAFETYPE_NONE_LEFT
			|| strafeTypeRight == STRAFETYPE_OVERLAP_LEFT)
		{
			strafeTypeRight = STRAFETYPE_NONE;
		}

		slIndex += strcopy(strafeLeft[slIndex], sizeof(strafeLeft) - slIndex, g_szStrafeType[strafeTypeLeft]);
		srIndex += strcopy(strafeRight[srIndex], sizeof(strafeRight) - srIndex, g_szStrafeType[strafeTypeRight]);

		char mouseChar[] = "█";
		if (pd.mouseGraph[i] == 0.0)
		{
			mouseLeft[mlIndex++] = '.';
			mouseRight[mrIndex++] = '.';
		}
		else if (pd.mouseGraph[i] < 0.0)
		{
			mouseLeft[mlIndex++] = '.';
			mrIndex += strcopy(mouseRight[mrIndex], sizeof(mouseRight) - mrIndex, mouseChar);
		}
		else if (pd.mouseGraph[i] > 0.0)
		{
			mlIndex += strcopy(mouseLeft[mlIndex], sizeof(mouseLeft) - mlIndex, mouseChar);
			mouseRight[mrIndex++] = '.';
		}

		if (i == 0)
		{
			hslIndex += strcopy(hudStrafeLeft, sizeof(hudStrafeLeft), "<font color='#FFFFFF'>L: ");
			hsrIndex += strcopy(hudStrafeRight, sizeof(hudStrafeRight), "<font color='#FFFFFF'>R: ");
			hmIndex += strcopy(hudMouse, sizeof(hudMouse), "<font color='#FFFFFF'>M: ");
		}

		if (lastStrafeTypeLeft != strafeTypeLeft)
		{
			hslIndex += strcopy(hudStrafeLeft[hslIndex], sizeof(hudStrafeLeft) - hslIndex, g_szStrafeTypeColour[strafeTypeLeft]);
		}
		else
		{
			hudStrafeLeft[hslIndex++] = '|';
		}

		if (lastStrafeTypeRight != strafeTypeRight)
		{
			hsrIndex += strcopy(hudStrafeRight[hsrIndex], sizeof(hudStrafeRight) - hsrIndex, g_szStrafeTypeColour[strafeTypeRight]);
		}
		else
		{
			hudStrafeRight[hsrIndex++] = '|';
		}

		int mouseIndex = FloatSign(pd.mouseGraph[i]) + 1;
		if (mouseIndex != lastMouseIndex)
		{
			hmIndex += strcopy(hudMouse[hmIndex], sizeof(hudMouse) - hmIndex, mouseColours[mouseIndex]);
		}
		else
		{
			hudMouse[hmIndex++] = '|';
		}

		lastStrafeTypeLeft = strafeTypeLeft;
		lastStrafeTypeRight = strafeTypeRight;
		lastMouseIndex = mouseIndex;
	}

	mouseLeft[mlIndex] = '\0';
	mouseRight[mrIndex] = '\0';
	hudStrafeLeft[hslIndex] = '\0';
	hudStrafeRight[hsrIndex] = '\0';
	hudMouse[hmIndex] = '\0';

	bool showHudGraph = IsSettingEnabled(client, SETTINGS_SHOW_HUD_GRAPH);
	if (showHudGraph)
	{
		// worst case scenario is roughly 11000 characters :D
		char strafeGraph[11000];
		FormatEx(strafeGraph, sizeof(strafeGraph), "<u><span class='fontSize-s'>%s<br>%s<br>%s", hudStrafeLeft, hudStrafeRight, hudMouse);

		// TODO: sometimes just after a previous panel has faded out a new panel can't be shown, fix!
		ShowPanel(client, 3, strafeGraph);
	}
	if (!IsSettingEnabled(client, SETTINGS_DISABLE_STRAFE_GRAPH))
	{
		ClientAndSpecsPrintConsole(client, "\nStrafe keys:\nL: %s\nR: %s", strafeLeft, strafeRight);
		ClientAndSpecsPrintConsole(client, "Mouse movement:\nL: %s\nR: %s\n\n", mouseLeft, mouseRight);
	}
}
