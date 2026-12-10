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

bool IsReportRecipient(int recipient, int client)
{
	return (recipient == client || IsSpectating(recipient, client)) && IsSettingEnabled(recipient, SETTINGS_DISTBUG_ENABLED);
}

bool HasReportRecipient(int client)
{
	for (int recipient = 1; recipient <= MaxClients; recipient++)
	{
		if (IsReportRecipient(recipient, client))
		{
			return true;
		}
	}
	return false;
}

void PrintStats(int client, PlayerData pd)
{
	for (int recipient = 1; recipient <= MaxClients; recipient++)
	{
		if (IsReportRecipient(recipient, client))
		{
			PrintStatsTo(recipient, client, pd);
		}
	}
}

void PrintStatsTo(int recipient, int client, PlayerData pd)
{
	// beams!
	// Walk-offs come often, so a Fall's beams wait for sm_distbugalways.
	bool beams = pd.jumpType != JUMPTYPE_FALL || IsSettingEnabled(recipient, SETTINGS_ALWAYS_PRINT);
	if (beams && IsSettingEnabled(recipient, SETTINGS_SHOW_VEER_BEAM))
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
		TE_SendToClient(recipient);

		// x axis
		GCTE_SetupBeamPoints(.start = jumpPos, .end = beamEnd, .modelIndex = g_beamSprite,
							 .life = 5.0, .width = 1.0, .endWidth = 1.0, .colour = {255, 0, 255, 95});
		TE_SendToClient(recipient);
		// y axis
		GCTE_SetupBeamPoints(.start = landPos, .end = beamEnd, .modelIndex = g_beamSprite,
							 .life = 5.0, .width = 1.0, .endWidth = 1.0, .colour = {0, 255, 0, 95});
		TE_SendToClient(recipient);
	}

	if (beams && IsSettingEnabled(recipient, SETTINGS_SHOW_JUMP_BEAM))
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
			TE_SendToClient(recipient);
		}
	}

	if (ShouldReport(recipient, client, pd, GOKZ_CHAT_REPORT_OPTION))
	{
		FormatChatStats(recipient, client, pd);
	}
	if (ShouldReport(recipient, client, pd, GOKZ_CONSOLE_REPORT_OPTION))
	{
		PrintConsoleStats(recipient, client, pd);
	}
	PlayJumpstatSound(recipient, client, pd);
	if (IsSettingEnabled(recipient, SETTINGS_SHOW_HUD_GRAPH))
	{
		ShowHudGraph(recipient, client, pd);
	}
}

void PrintConsoleStats(int recipient, int client, PlayerData pd)
{
	char consoleStats[1024];
	FormatConsoleHeader(client, pd, consoleStats, sizeof(consoleStats));
	PrintToConsole(recipient, "%s", consoleStats);

	if (!IsSettingEnabled(recipient, SETTINGS_DISABLE_STRAFE_STATS))
	{
		// Each ext bracket pads to the widest of its kind in the table, from (+0.00)'s 7, and Loss to one more than its widest, from 7, so the columns stay aligned.
		int gainExtWidth = 7;
		int lossExtWidth = 7;
		int lossWidth = 7;
		int listed = GCIntMin(pd.strafeCount, MAX_TABLE_STRAFES);
		for (int s = 0; s < listed; s++)
		{
			Strafe strafe;
			g_strafes[client].GetArray(s, strafe);
			char gainExt[16];
			char lossExt[16];
			FormatStrafeExts(strafe, gainExt, lossExt, sizeof(gainExt));
			gainExtWidth = GCIntMax(gainExtWidth, strlen(gainExt));
			lossExtWidth = GCIntMax(lossExtWidth, strlen(lossExt));
			char value[16];
			lossWidth = GCIntMax(lossWidth, FormatRounded(value, sizeof(value), strafe.loss, 2) + 2);
		}
		char gainLabel[32] = "Gain";
		char lossLabel[32] = "Loss";
		PadRight(gainLabel, sizeof(gainLabel), 8 + gainExtWidth);
		PadRight(lossLabel, sizeof(lossLabel), 2 + lossWidth + lossExtWidth);
		PrintToConsole(recipient, "\n #.  Sync  %s%sMax      Airtime  BA  OL  DA  Width  AvgGain  GainEff  AngRatio(Avg/Med/Max)",
			gainLabel, lossLabel);
		for (int s = 0; s < listed; s++)
		{
			Strafe strafe;
			g_strafes[client].GetArray(s, strafe);
			char gainExt[16];
			char lossExt[16];
			FormatStrafeExts(strafe, gainExt, lossExt, sizeof(gainExt));
			PadRight(gainExt, sizeof(gainExt), gainExtWidth);
			PadRight(lossExt, sizeof(lossExt), lossExtWidth);
			char gain[16];
			char loss[16];
			char max[16];
			char width[16];
			char avgGain[16];
			char airtime[16];
			FormatRounded(gain, sizeof(gain), strafe.gain, 2, 7);
			// Loss keeps its minus at zero, so the minus takes the pad space before the size.
			FormatRounded(loss, sizeof(loss), strafe.loss, 2, lossWidth);
			loss[FindCharInString(loss, ' ', true)] = '-';
			FormatRounded(max, sizeof(max), strafe.max, 2, 10);
			FormatRounded(airtime, sizeof(airtime), strafe.calls * GetTickInterval(), 3, 8);
			FormatRounded(width, sizeof(width), strafe.width, 1, 6);
			FormatRounded(avgGain, sizeof(avgGain), strafe.gain / strafe.calls, 2, 6);
			char gainEff[16];
			FormatGainEff(strafe.gain, strafe.maxGain, gainEff, sizeof(gainEff));
			char angRatio[32] = "N/A";
			if (strafe.angRatioCount)
			{
				char avg[16];
				char med[16];
				char most[16];
				FormatRounded(avg, sizeof(avg), strafe.angRatioAvg, 2);
				FormatRounded(med, sizeof(med), strafe.angRatioMed, 2);
				FormatRounded(most, sizeof(most), strafe.angRatioMax, 2);
				FormatEx(angRatio, sizeof(angRatio), "%s/%s/%s", avg, med, most);
			}
			PrintToConsole(recipient, "%2i.%4i%%%s %s%s %s%s%s%6i%4i%4i%s°%s     %-9s%s",
				s + 1,
				Percent(strafe.sync, strafe.calls),
				gain,
				gainExt,
				loss,
				lossExt,
				max,
				airtime,
				strafe.badAngles,
				strafe.overlap,
				strafe.deadair,
				width,
				avgGain,
				gainEff,
				angRatio
			);
		}
		if (pd.strafeCount > listed)
		{
			int more = pd.strafeCount - listed;
			PrintToConsole(recipient, "... %i more %s, counted in the totals", more, more == 1 ? "strafe" : "strafes");
		}
	}

	if (IsLadderJump(pd.jumpType) && pd.ladderTicks * GetTickInterval() <= MAX_AIR_SECONDS)
	{
		char attached[16];
		FormatRounded(attached, sizeof(attached), pd.ladderTicks * GetTickInterval(), 4);
		char grab[32];
		// A chain's later glides rise from the glide before, so the jump belongs to the chain's first, and a press on the ladder (an early grab) always starts a chain.
		if (pd.jumpType == JUMPTYPE_LAG && (pd.lastJumpType != JUMPTYPE_LAG || pd.jumpGrab < 0) && pd.jumpGrab <= MAX_GRAB_TICKS)
		{
			if (pd.jumpGrab == 0)
			{
				strcopy(grab, sizeof(grab), " | ✓ Grab");
			}
			else
			{
				FormatEx(grab, sizeof(grab), " | %s%i Grab", pd.jumpGrab > 0 ? "+" : "", pd.jumpGrab);
			}
		}
		PrintToConsole(recipient, "\nLadder: %ss Attached%s", attached, grab);
	}

	if (!IsSettingEnabled(recipient, SETTINGS_DISABLE_STRAFE_GRAPH))
	{
		char forwardRow[1024];
		char keysLeft[1024];
		char keysRight[1024];
		char mouseLeft[1024];
		char mouseRight[1024];
		char speedRow[1024];
		BuildConsoleGraph(client, pd, forwardRow, keysLeft, keysRight, mouseLeft, mouseRight, speedRow, sizeof(forwardRow));
		// The rows are built a byte per column, and █ takes three, so it replaces | only here.
		ReplaceString(forwardRow, sizeof(forwardRow), "|", "█");
		ReplaceString(keysLeft, sizeof(keysLeft), "|", "█");
		ReplaceString(keysRight, sizeof(keysRight), "|", "█");
		ReplaceString(mouseLeft, sizeof(mouseLeft), "|", "█");
		ReplaceString(mouseRight, sizeof(mouseRight), "|", "█");
		// One row per print, since a print holds at most 1024 bytes.
		PrintToConsole(recipient, "\nStrafe keys:\n%c: %s", GetButtonLetter(pd.forwardButton), forwardRow);
		PrintToConsole(recipient, "L: %s", keysLeft);
		PrintToConsole(recipient, "R: %s", keysRight);
		PrintToConsole(recipient, "Mouse movement/speed:\nL: %s", mouseLeft);
		PrintToConsole(recipient, "R: %s", mouseRight);
		PrintToConsole(recipient, "S: %s\n\n", speedRow);
	}
}

int Percent(int part, int whole)
{
	return RoundFloat(PercentOf(part, whole));
}

float PercentOf(int part, int whole)
{
	return whole ? float(part) / float(whole) * 100.0 : 0.0;
}

void PadRight(char[] buffer, int maxlength, int width)
{
	int length = strlen(buffer);
	while (length < width && length < maxlength - 1)
	{
		buffer[length++] = ' ';
	}
	buffer[length] = '\0';
}

void FormatStrafeExts(Strafe strafe, char[] gainExt, char[] lossExt, int maxlength)
{
	char value[16];
	FormatRounded(value, sizeof(value), strafe.extGain, 2);
	FormatEx(gainExt, maxlength, "(+%s)", value);
	FormatRounded(value, sizeof(value), strafe.extLoss, 2);
	FormatEx(lossExt, maxlength, "(-%s)", value);
}

// SourceMod's %f cuts digits, so this prints as C's printf does: rounded to the decimals, an exact half to the even digit, right-justified to the width, but with no minus when every digit is zero.
int FormatRounded(char[] buffer, int maxlength, float value, int decimals, int width = 0)
{
	char format[16];
	char digits[32];
	FormatEx(format, sizeof(format), "0%%.%if", decimals + 1);
	int last = FormatEx(digits, sizeof(digits), format, FloatAbs(value)) - 1;
	int next = digits[last] - '0';
	digits[last] = '\0';
	bool exactHalf = next == 5 && FloatFraction(value * Pow(2.0, float(decimals + 1))) == 0.0;
	if (next > 5 || next == 5 && (!exactHalf || (digits[last - 1] - '0') % 2 == 1))
	{
		int i = last - 1;
		while (digits[i] == '9' || digits[i] == '.')
		{
			if (digits[i] == '9')
			{
				digits[i] = '0';
			}
			i--;
		}
		digits[i]++;
	}
	int start = digits[0] == '0' ? 1 : 0;
	bool negative;
	for (int i = start; i < last && value < 0.0; i++)
	{
		negative = negative || digits[i] > '0';
	}
	int pad;
	while (pad < width - (last - start) - view_as<int>(negative))
	{
		buffer[pad++] = ' ';
	}
	return pad + FormatEx(buffer[pad], maxlength - pad, "%s%s", negative ? "-" : "", digits[start]);
}

// A strafe whose calls can't gain speed, such as one with no calls, has no best gain to compare with.
void FormatGainEff(float gain, float maxGain, char[] buffer, int maxlength)
{
	if (maxGain > 0.0)
	{
		FormatEx(buffer, maxlength, "%i%%", RoundFloat(gain / maxGain * 100.0));
	}
	else
	{
		strcopy(buffer, maxlength, "N/A");
	}
}

void FormatOffset(PlayerData pd, char[] buffer, int maxlength)
{
	bool lag = pd.jumpType == JUMPTYPE_LAG;
	// A glide ending at the next grab has no landing to compare with its start floor.
	if (lag && pd.jumpGrabbedLadder)
	{
		strcopy(buffer, maxlength, "N/A");
		return;
	}
	FormatRounded(buffer, maxlength, pd.landPos[2] - (lag ? pd.lagFloorZ : pd.jumpPos[2]), 2);
	if (buffer[0] != '-')
	{
		Format(buffer, maxlength, "+%s", buffer);
	}
}

void FormatDeviation(PlayerData pd, char[] buffer, int maxlength)
{
	float signedDeviation = GetSignedDeviation(pd);
	FormatRounded(buffer, maxlength, FloatAbs(signedDeviation), 1);
	if (!StrEqual(buffer, "0.0"))
	{
		StrCat(buffer, maxlength, signedDeviation > 0.0 ? " L" : " R");
	}
}

char GetButtonLetter(int button)
{
	switch (button)
	{
		case IN_BACK:
		{
			return 'S';
		}
		case IN_MOVELEFT:
		{
			return 'A';
		}
		case IN_MOVERIGHT:
		{
			return 'D';
		}
	}
	return 'W';
}

bool HasRelease(PlayerData pd)
{
	return pd.jumpType == JUMPTYPE_LJ || IsLadderJump(pd.jumpType) || pd.jumpType == JUMPTYPE_WJ
		|| pd.jumpType == JUMPTYPE_LWJ;
}

bool HasTick(PlayerData pd)
{
	return pd.jumpType == JUMPTYPE_BH || pd.jumpType == JUMPTYPE_MBH || pd.jumpType == JUMPTYPE_DBH
		|| pd.jumpType == JUMPTYPE_WJ || pd.jumpType == JUMPTYPE_LBH || pd.jumpType == JUMPTYPE_LWJ;
}

void FormatConsoleHeader(int client, PlayerData pd, char[] buffer, int maxlength)
{
	char segments[5][32];
	int count;
	if (pd.jumpDir != JUMPDIR_FORWARDS)
	{
		strcopy(segments[count++], sizeof(segments[]), g_jumpDirString[pd.jumpDir]);
	}
	if (HasBlock(pd))
	{
		FormatEx(segments[count++], sizeof(segments[]), "%i Block", RoundFloat(pd.jumpBlockDist));
	}
	if (HasEdge(pd))
	{
		FormatRounded(segments[count], sizeof(segments[]), pd.jumpEdge, 2);
		StrCat(segments[count++], sizeof(segments[]), " Edge");
	}
	if (pd.jumpLandEdge >= 0.0 && pd.jumpLandEdge < MAX_EDGE)
	{
		FormatRounded(segments[count], sizeof(segments[]), pd.jumpLandEdge, 2);
		StrCat(segments[count++], sizeof(segments[]), " Landing Edge");
	}
	else if (HasMiss(pd))
	{
		FormatRounded(segments[count], sizeof(segments[]), -pd.jumpLandEdge, 2);
		StrCat(segments[count++], sizeof(segments[]), " Miss");
	}
	char brackets[256];
	if (count)
	{
		ImplodeStrings(segments, count, " | ", brackets, sizeof(brackets));
		Format(brackets, sizeof(brackets), " [%s]", brackets);
	}
	if (pd.jumpTypeReason[0])
	{
		Format(brackets, sizeof(brackets), "%s (%s)", brackets, pd.jumpTypeReason);
	}
	if (pd.jumpReason[0])
	{
		Format(brackets, sizeof(brackets), "%s (%s)", brackets, pd.jumpReason);
	}

	char release[32];
	if (HasRelease(pd))
	{
		if (pd.jumpRelease == RELEASE_HELD)
		{
			strcopy(release, sizeof(release), " | No Release");
		}
		else if (pd.jumpRelease == RELEASE_NO_KEY)
		{
			FormatEx(release, sizeof(release), " | No %c", GetButtonLetter(pd.forwardButton));
		}
		else
		{
			FormatEx(release, sizeof(release), " | %s%i Release", pd.jumpRelease > 0 ? "+" : "", pd.jumpRelease);
		}
	}
	char extras[64];
	if (HasTick(pd))
	{
		if (pd.prespeedFog == 1)
		{
			strcopy(extras, sizeof(extras), " | ✓ Tick");
		}
		else
		{
			FormatEx(extras, sizeof(extras), " | +%i Tick%s", pd.prespeedFog - 1, DidModeCountPerf(client) ? " (perf)" : "");
		}
	}
	if (pd.prespeedStamina != 0.0)
	{
		char stamina[16];
		FormatRounded(stamina, sizeof(stamina), pd.prespeedStamina, 1);
		Format(extras, sizeof(extras), "%s | %s Stamina", extras, stamina);
	}

	char gainEff[16];
	FormatGainEff(pd.jumpTotals.gain, pd.jumpTotals.maxGain, gainEff, sizeof(gainEff));
	float tickInterval = GetTickInterval();
	char distance[16];
	char sync[16];
	char pre[16];
	char max[16];
	char height[16];
	char airpath[16];
	char deviation[16];
	char airtime[16];
	char offset[16];
	char crouchedEnd[16];
	char crouched[16];
	char jumpoffAngle[16];
	FormatRounded(distance, sizeof(distance), pd.jumpDistance, 4);
	FormatRounded(sync, sizeof(sync), PercentOf(pd.jumpTotals.sync, pd.jumpTotals.calls), 1);
	FormatRounded(pre, sizeof(pre), pd.jumpPrespeed, 2);
	FormatRounded(max, sizeof(max), pd.jumpMaxspeed, 2);
	FormatRounded(height, sizeof(height), pd.jumpHeight, 2);
	FormatRounded(airpath, sizeof(airpath), pd.jumpAirpath, 3);
	FormatDeviation(pd, deviation, sizeof(deviation));
	FormatRounded(airtime, sizeof(airtime), pd.jumpAirtime * tickInterval, 4);
	FormatOffset(pd, offset, sizeof(offset));
	FormatRounded(crouchedEnd, sizeof(crouchedEnd), pd.jumpDuckEnd * tickInterval, 2);
	FormatRounded(crouched, sizeof(crouched), pd.jumpDuck * tickInterval, 2);
	FormatRounded(jumpoffAngle, sizeof(jumpoffAngle), pd.jumpJumpoffAngle, 3);

	char mode[8];
	int gokzMode = GetGOKZMode(client);
	if (gokzMode != -1)
	{
		FormatEx(mode, sizeof(mode), "%s | ", gC_ModeNamesShort[gokzMode]);
	}

	FormatEx(buffer, maxlength, "\n"...CONSOLE_PREFIX..." %s%s: %s%s\n"...\
		"%s%i %s | %s%% Sync | %s Pre | %s Max | %i%% BA | %i%% OL | %i%% DA | %s Height%s%s\n"...\
		"%s GainEff | %s Airpath | %s Deviation | %s Airtime | %s Offset | %s/%s Crouched | %s Jumpoff Angle",
		pd.failedJump ? "FAILED " : "",
		pd.jumpType == JUMPTYPE_FALL ? "Fall" : g_jumpTypes[pd.jumpType],
		distance,
		brackets,

		mode,
		pd.strafeCount,
		pd.strafeCount == 1 ? "Strafe" : "Strafes",
		sync,
		pre,
		max,
		Percent(pd.jumpTotals.badAngles, pd.jumpTotals.calls),
		Percent(pd.jumpTotals.overlap, pd.jumpTotals.calls),
		Percent(pd.jumpTotals.deadair, pd.jumpTotals.calls),
		height,
		release,
		extras,

		gainEff,
		airpath,
		deviation,
		airtime,
		offset,
		crouchedEnd,
		crouched,
		jumpoffAngle
	);
}

bool HasBlock(PlayerData pd)
{
	return GCIsFloatInRange(pd.jumpBlockDist,
		g_jumpRange[pd.jumpType][0].FloatValue,
		g_jumpRange[pd.jumpType][1].FloatValue);
}

bool HasEdge(PlayerData pd)
{
	return pd.jumpEdge >= 0.0 && pd.jumpEdge < MAX_EDGE;
}

bool HasMiss(PlayerData pd)
{
	return pd.jumpLandEdge < 0.0 && pd.jumpLandEdge > -MAX_EDGE;
}

bool DoesJumpCount(PlayerData pd)
{
	return !pd.failedJump && !pd.jumpLower && !pd.jumpHigher && !pd.jumpReason[0] && !pd.jumpTypeReason[0]
		&& pd.jumpType != JUMPTYPE_FALL;
}

void FormatChatStats(int recipient, int client, PlayerData pd)
{
	char color[8];
	GetJumpColour(client, pd, color, sizeof(color));

	char release[32];
	// RELEASE_HELD counts as more than 10 ticks late, and RELEASE_NO_KEY as more than 20 early.
	if (HasRelease(pd) && pd.jumpRelease >= -20)
	{
		char key = GetButtonLetter(pd.forwardButton);
		if (pd.jumpRelease > 10)
		{
			FormatEx(release, sizeof(release), " | {r}✗ {g}%c", key);
		}
		else if (pd.jumpRelease > 0)
		{
			FormatEx(release, sizeof(release), " | {r}+%i {g}%c", pd.jumpRelease, key);
		}
		else if (pd.jumpRelease == 0)
		{
			FormatEx(release, sizeof(release), " | {gr}✓ {g}%c", key);
		}
		else
		{
			FormatEx(release, sizeof(release), " | {sb}%i {g}%c", pd.jumpRelease, key);
		}
	}
	char edge[32];
	if (HasEdge(pd))
	{
		char value[16];
		FormatRounded(value, sizeof(value), pd.jumpEdge, 2);
		FormatEx(edge, sizeof(edge), " | {ol}%s {g}Edge", value);
	}
	char tick[32];
	if (HasTick(pd))
	{
		if (pd.prespeedFog == 1)
		{
			strcopy(tick, sizeof(tick), " | {gr}✓ {g}Tick");
		}
		else
		{
			FormatEx(tick, sizeof(tick), " | %s+%i {g}Tick", DidModeCountPerf(client) ? "{gr}" : "{r}", pd.prespeedFog - 1);
		}
	}

	char distance[16];
	// Cut off, never rounded up, as SourceMod's %f prints it.
	FormatEx(distance, sizeof(distance), "%.1f", pd.jumpDistance);
	CPrintToChat(recipient, CHAT_PREFIX..." %s%s%s{g}: %s%s{g} | {ol}%i {g}%s | {ol}%i%% {g}Sync | {ol}%i {g}Pre | {ol}%i {g}Max%s%s%s",
		color,
		g_jumpTypes[pd.jumpType],
		pd.failedJump ? "-F" : "",
		color,
		distance,
		pd.strafeCount,
		pd.strafeCount == 1 ? "Strafe" : "Strafes",
		Percent(pd.jumpTotals.sync, pd.jumpTotals.calls),
		RoundFloat(pd.jumpPrespeed),
		RoundFloat(pd.jumpMaxspeed),
		edge,
		release,
		tick
	);

	if (!IsSettingEnabled(recipient, SETTINGS_ADV_CHAT_STATS))
	{
		return;
	}

	char block[32];
	if (HasBlock(pd))
	{
		FormatEx(block, sizeof(block), "{ol}%i {g}Block | ", RoundFloat(pd.jumpBlockDist));
	}
	char deviation[32];
	if (HasBlock(pd))
	{
		char value[16];
		FormatDeviation(pd, value, sizeof(value));
		FormatEx(deviation, sizeof(deviation), " | {ol}%s {g}Dev", value);
	}
	char miss[32];
	if (HasMiss(pd))
	{
		char value[16];
		FormatRounded(value, sizeof(value), -pd.jumpLandEdge, 2);
		FormatEx(miss, sizeof(miss), " | {ol}%s {g}Miss", value);
	}
	char gainEff[16];
	FormatGainEff(pd.jumpTotals.gain, pd.jumpTotals.maxGain, gainEff, sizeof(gainEff));
	char stamina[32];
	if (pd.prespeedStamina != 0.0)
	{
		char value[16];
		FormatRounded(value, sizeof(value), pd.prespeedStamina, 1);
		FormatEx(stamina, sizeof(stamina), " | {ol}%s {g}Stamina", value);
	}

	char height[16];
	char airtime[16];
	char airpath[16];
	char offset[16];
	FormatRounded(height, sizeof(height), pd.jumpHeight, 2);
	FormatRounded(airtime, sizeof(airtime), pd.jumpAirtime * GetTickInterval(), 3);
	FormatRounded(airpath, sizeof(airpath), pd.jumpAirpath, 3);
	FormatOffset(pd, offset, sizeof(offset));

	CPrintToChat(recipient, "%s{ol}%s {g}Height | {ol}%ss {g}Airtime | {ol}%s {g}GainEff | {ol}%s {g}Airpath | {ol}%i%% {g}BA | {ol}%i%% {g}OL | {ol}%i%% {g}DA%s%s | {ol}%s {g}Offset%s",
		block,
		height,
		airtime,
		gainEff,
		airpath,
		Percent(pd.jumpTotals.badAngles, pd.jumpTotals.calls),
		Percent(pd.jumpTotals.overlap, pd.jumpTotals.calls),
		Percent(pd.jumpTotals.deadair, pd.jumpTotals.calls),
		deviation,
		miss,
		offset,
		stamina
	);
}

// Positive when the landing is left of the jump's axis.
float GetSignedDeviation(PlayerData pd)
{
	float deltaX = pd.landPos[0] - pd.jumpPos[0];
	float deltaY = pd.landPos[1] - pd.jumpPos[1];
	if (FloatAbs(deltaX) > FloatAbs(deltaY))
	{
		return deltaX >= 0.0 ? deltaY : -deltaY;
	}
	return deltaY >= 0.0 ? -deltaX : deltaX;
}

StrafeType GetStrafeType(TickRecord tick, JumpDir jumpDir)
{
	bool moveLeft = !!(tick.buttons & g_jumpDirLeftButton[jumpDir]);
	bool moveRight = !!(tick.buttons & g_jumpDirRightButton[jumpDir]);
	bool velLeft = IsWishspeedMovingLeft(tick.forwardmove, tick.sidemove, jumpDir);
	bool velRight = IsWishspeedMovingRight(tick.forwardmove, tick.sidemove, jumpDir);
	if (moveLeft != moveRight && (velLeft || velRight))
	{
		return moveLeft ? STRAFETYPE_LEFT : STRAFETYPE_RIGHT;
	}
	if (moveLeft && moveRight)
	{
		return velLeft ? STRAFETYPE_OVERLAP_LEFT : velRight ? STRAFETYPE_OVERLAP_RIGHT : STRAFETYPE_OVERLAP;
	}
	if (!moveLeft && !moveRight)
	{
		return velLeft ? STRAFETYPE_NONE_LEFT : velRight ? STRAFETYPE_NONE_RIGHT : STRAFETYPE_NONE;
	}
	return STRAFETYPE_NONE;
}

bool IsLeftStrafeType(StrafeType type)
{
	return type == STRAFETYPE_LEFT || type == STRAFETYPE_OVERLAP_LEFT || type == STRAFETYPE_NONE_LEFT;
}

bool IsRightStrafeType(StrafeType type)
{
	return type == STRAFETYPE_RIGHT || type == STRAFETYPE_OVERLAP_RIGHT || type == STRAFETYPE_NONE_RIGHT;
}

// In the air the mouse and speed rows show the next tick's, so the last air column has none.
void BuildConsoleGraph(int client, PlayerData pd, char[] forwardRow, char[] keysLeft, char[] keysRight,
	char[] mouseLeft, char[] mouseRight, char[] speedRow, int maxlength)
{
	int total = pd.runupTicks + GCIntMin(pd.jumpAirtime, MAX_JUMP_FRAMES);
	int column;
	bool prevKnown = pd.runupPrevKnown;
	bool prevAir = pd.runupPrevAir;
	bool prevContact = pd.runupPrevContact;
	bool prevLadder;
	for (int i = 0; i < total && column < maxlength - 3; i++)
	{
		TickRecord tick;
		g_jumpTicks[client].GetArray(i, tick);
		bool air = tick.call.called;
		bool grabbed = pd.ladderTicks > 0 && i == pd.runupTicks - pd.ladderTicks;
		if ((prevKnown && prevAir && prevContact) || grabbed)
		{
			SetGraphColumn(column++, forwardRow, keysLeft, keysRight, mouseLeft, mouseRight, speedRow, 'v', 'v', 'v', 'v', 'v', 'v');
		}
		if (air && (i == pd.runupTicks || (prevKnown && (!prevAir || prevContact))))
		{
			// \ marks leaving the ground without a jump, and leaving a ladder counts as a jump.
			char takeoff = tick.jumped || prevLadder ? '^' : '\\';
			SetGraphColumn(column++, forwardRow, keysLeft, keysRight, mouseLeft, mouseRight, speedRow,
				takeoff, takeoff, takeoff, MouseChar(tick.yawDiff > 0.0), MouseChar(tick.yawDiff < 0.0), g_speedMarks[client][i]);
		}

		char forwardChar = (tick.buttons & pd.forwardButton) ? '|' : '.';
		if (!air)
		{
			SetGraphColumn(column++, forwardRow, keysLeft, keysRight, mouseLeft, mouseRight, speedRow, forwardChar,
				(tick.buttons & g_jumpDirLeftButton[pd.jumpDir]) ? '|' : '.',
				(tick.buttons & g_jumpDirRightButton[pd.jumpDir]) ? '|' : '.',
				MouseChar(tick.yawDiff > 0.0), MouseChar(tick.yawDiff < 0.0), g_speedMarks[client][i]);
		}
		else
		{
			StrafeType type = GetStrafeType(tick, pd.jumpDir);
			StrafeType leftType = IsRightStrafeType(type) ? STRAFETYPE_NONE : type;
			StrafeType rightType = IsLeftStrafeType(type) ? STRAFETYPE_NONE : type;
			float nextYawDiff = 0.0;
			char nextSpeedMark = '.';
			if (!tick.contact && i + 1 < pd.runupTicks + pd.jumpAirtime)
			{
				TickRecord next;
				g_jumpTicks[client].GetArray(i + 1, next);
				if (next.call.called)
				{
					nextYawDiff = next.yawDiff;
					nextSpeedMark = g_speedMarks[client][i + 1];
				}
			}
			SetGraphColumn(column++, forwardRow, keysLeft, keysRight, mouseLeft, mouseRight, speedRow, forwardChar,
				g_szStrafeType[leftType][0], g_szStrafeType[rightType][0],
				MouseChar(nextYawDiff > 0.0), MouseChar(nextYawDiff < 0.0), nextSpeedMark);
		}
		prevKnown = true;
		prevAir = air;
		prevContact = tick.contact;
		prevLadder = tick.ladder;
	}
	if (pd.jumpAirtime > MAX_JUMP_FRAMES)
	{
		SetGraphColumn(column++, forwardRow, keysLeft, keysRight, mouseLeft, mouseRight, speedRow, '>', '>', '>', '>', '>', '>');
	}
	else if (prevKnown && prevAir && (prevContact || pd.landedByJumpbug))
	{
		SetGraphColumn(column++, forwardRow, keysLeft, keysRight, mouseLeft, mouseRight, speedRow, 'v', 'v', 'v', 'v', 'v', 'v');
	}
	forwardRow[column] = '\0';
	keysLeft[column] = '\0';
	keysRight[column] = '\0';
	mouseLeft[column] = '\0';
	mouseRight[column] = '\0';
	speedRow[column] = '\0';
}

char MouseChar(bool turning)
{
	return turning ? '|' : '.';
}

void SetGraphColumn(int column, char[] forwardRow, char[] keysLeft, char[] keysRight, char[] mouseLeft, char[] mouseRight,
	char[] speedRow, char forwardChar, char leftChar, char rightChar, char mouseLeftChar, char mouseRightChar, char speedChar)
{
	forwardRow[column] = forwardChar;
	keysLeft[column] = leftChar;
	keysRight[column] = rightChar;
	mouseLeft[column] = mouseLeftChar;
	mouseRight[column] = mouseRightChar;
	speedRow[column] = speedChar;
}

// Labels go at each row's right end, since the panel's font is proportional.
void ShowHudGraph(int recipient, int client, PlayerData pd)
{
	char hudStrafeLeft[4096];
	int hslIndex;
	char hudStrafeRight[4096];
	int hsrIndex;
	char hudMouse[4096];
	int hmIndex;
	char hudSpeed[4096];
	int hsIndex;

	char mouseColours[][] = {
		"<font color='#FFBF00'>|",
		"<font color='#000000'>|",
		"<font color='#003FFF'>|"
	};
	char speedMarks[] = "=-+*.";
	char speedColours[][] = {
		"<font color='#40FFA0'>|",
		"<font color='#FFFF40'>|",
		"<font color='#A060FF'>|",
		"<font color='#606060'>|",
		"<font color='#000000'>|"
	};

	// nonsensical default values, so that the first comparison check fails
	StrafeType lastStrafeTypeLeft = STRAFETYPE_NONE_RIGHT + STRAFETYPE_NONE_RIGHT;
	StrafeType lastStrafeTypeRight = STRAFETYPE_NONE_RIGHT + STRAFETYPE_NONE_RIGHT;
	int lastMouseIndex = 9999;
	int lastSpeedIndex = 9999;
	int airTicks = GCIntMin(pd.jumpAirtime, MAX_JUMP_FRAMES);
	for (int i = 0; i < airTicks; i++)
	{
		TickRecord tick;
		g_jumpTicks[client].GetArray(pd.runupTicks + i, tick);
		StrafeType strafeType = GetStrafeType(tick, pd.jumpDir);
		StrafeType strafeTypeLeft = IsRightStrafeType(strafeType) ? STRAFETYPE_NONE : strafeType;
		StrafeType strafeTypeRight = IsLeftStrafeType(strafeType) ? STRAFETYPE_NONE : strafeType;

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

		float nextYawDiff = 0.0;
		char nextSpeedMark = '.';
		if (!tick.contact && i + 1 < pd.jumpAirtime)
		{
			TickRecord next;
			g_jumpTicks[client].GetArray(pd.runupTicks + i + 1, next);
			if (next.call.called)
			{
				nextYawDiff = next.yawDiff;
				nextSpeedMark = g_speedMarks[client][pd.runupTicks + i + 1];
			}
		}
		int mouseIndex = FloatSign(nextYawDiff) + 1;
		if (mouseIndex != lastMouseIndex)
		{
			hmIndex += strcopy(hudMouse[hmIndex], sizeof(hudMouse) - hmIndex, mouseColours[mouseIndex]);
		}
		else
		{
			hudMouse[hmIndex++] = '|';
		}

		int speedIndex = FindCharInString(speedMarks, nextSpeedMark);
		if (speedIndex != lastSpeedIndex)
		{
			hsIndex += strcopy(hudSpeed[hsIndex], sizeof(hudSpeed) - hsIndex, speedColours[speedIndex]);
		}
		else
		{
			hudSpeed[hsIndex++] = '|';
		}

		lastStrafeTypeLeft = strafeTypeLeft;
		lastStrafeTypeRight = strafeTypeRight;
		lastMouseIndex = mouseIndex;
		lastSpeedIndex = speedIndex;
	}
	if (pd.jumpAirtime > MAX_JUMP_FRAMES)
	{
		hslIndex += strcopy(hudStrafeLeft[hslIndex], sizeof(hudStrafeLeft) - hslIndex, "<font color='#FFFFFF'>...");
		hsrIndex += strcopy(hudStrafeRight[hsrIndex], sizeof(hudStrafeRight) - hsrIndex, "<font color='#FFFFFF'>...");
		hmIndex += strcopy(hudMouse[hmIndex], sizeof(hudMouse) - hmIndex, "<font color='#FFFFFF'>...");
		hsIndex += strcopy(hudSpeed[hsIndex], sizeof(hudSpeed) - hsIndex, "<font color='#FFFFFF'>...");
	}
	strcopy(hudStrafeLeft[hslIndex], sizeof(hudStrafeLeft) - hslIndex, "<font color='#FFFFFF'> L");
	strcopy(hudStrafeRight[hsrIndex], sizeof(hudStrafeRight) - hsrIndex, "<font color='#FFFFFF'> R");
	strcopy(hudMouse[hmIndex], sizeof(hudMouse) - hmIndex, "<font color='#FFFFFF'> M");
	strcopy(hudSpeed[hsIndex], sizeof(hudSpeed) - hsIndex, "<font color='#FFFFFF'> S");

	// worst case scenario is roughly 14000 characters :D
	char strafeGraph[HUD_GRAPH_LENGTH];
	FormatEx(strafeGraph, sizeof(strafeGraph), "<u><span class='fontSize-s'>%s<br>%s<br>%s<br>%s",
		hudStrafeLeft, hudStrafeRight, hudMouse, hudSpeed);
	SendHudGraph(recipient, strafeGraph);
}

// A panel sent during the last one's 1 second fade stays hidden, so a graph due around then waits until after it.
void SendHudGraph(int client, const char[] graph)
{
	float now = GetGameTime();
	float expiry = g_hudGraphExpiry[client];
	int send = ++g_hudGraphSends[client];
	if (now >= expiry - 0.25 && now < expiry + 1.5)
	{
		DataPack pack;
		CreateDataTimer(expiry + 1.5 - now, Timer_SendHeldHudGraph, pack, TIMER_FLAG_NO_MAPCHANGE);
		pack.WriteCell(GetClientUserId(client));
		pack.WriteCell(send);
		pack.WriteString(graph);
		return;
	}
	ShowPanel(client, HUD_GRAPH_SECONDS, graph);
	g_hudGraphExpiry[client] = now + HUD_GRAPH_SECONDS;
}

// Only the latest graph held for a player is sent.
public Action Timer_SendHeldHudGraph(Handle timer, DataPack pack)
{
	pack.Reset();
	int client = GetClientOfUserId(pack.ReadCell());
	if (client && pack.ReadCell() == g_hudGraphSends[client])
	{
		char graph[HUD_GRAPH_LENGTH];
		pack.ReadString(graph, sizeof(graph));
		SendHudGraph(client, graph);
	}
	return Plugin_Stop;
}
