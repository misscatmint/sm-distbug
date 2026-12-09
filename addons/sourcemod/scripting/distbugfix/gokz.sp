static char modeKeys[MODE_COUNT][] = {"vanilla", "simplekz", "kztimer"};
static char tierKeys[DISTANCETIER_COUNT][] = {"", "meh", "impressive", "perfect", "godlike", "ownage", "wrecker"};
// GOKZ's tier chat colors, as CS:GO's color codes: grey, grey, blue, green, darkred, gold, orchid.
static char tierColours[DISTANCETIER_COUNT][] = {"\x08", "\x08", "\x0B", "\x04", "\x02", "\x10", "\x0E"};
// The tiers config's section for each type. DBH uses BH's tiers, and LAGs and falls have none.
static char typeKeys[JumpType][] = {
	"",
	"longjump",
	"weirdjump",
	"ladderjump",
	"",
	"bhop",
	"multibhop",
	"bhop",
	"ladderhop",
	"jumpbug",
	"lowprebhop",
	"lowpreweirdjump",
	"",
};
static float tiers[JumpType][MODE_COUNT][DISTANCETIER_COUNT];
static bool tiersLoaded;
static char sounds[DISTANCETIER_COUNT][256];
static bool soundsLoaded;

void OnMapStart_GOKZ()
{
	KeyValues kv = new KeyValues("tiers");
	tiersLoaded = LoadTiers(kv);
	delete kv;
	kv = new KeyValues("sounds");
	soundsLoaded = LoadSounds(kv);
	delete kv;
}

static bool LoadSounds(KeyValues kv)
{
	if (!kv.ImportFromFile(GOKZ_SOUNDS_CFG))
	{
		return false;
	}
	for (int tier = DistanceTier_Impressive; tier < DISTANCETIER_COUNT; tier++)
	{
		kv.GetString(tierKeys[tier], sounds[tier], sizeof(sounds[]));
	}
	return true;
}

static bool LoadTiers(KeyValues kv)
{
	if (!kv.ImportFromFile(GOKZ_TIERS_CFG))
	{
		return false;
	}
	for (JumpType type = JUMPTYPE_LJ; type < view_as<JumpType>(sizeof(typeKeys)); type++)
	{
		if (!typeKeys[type][0])
		{
			continue;
		}
		if (!kv.JumpToKey(typeKeys[type]))
		{
			return false;
		}
		for (int mode = 0; mode < MODE_COUNT; mode++)
		{
			if (!kv.JumpToKey(modeKeys[mode]))
			{
				return false;
			}
			for (int tier = DistanceTier_Meh; tier < DISTANCETIER_COUNT; tier++)
			{
				tiers[type][mode][tier] = kv.GetFloat(tierKeys[tier]);
			}
			kv.GoBack();
		}
		kv.GoBack();
	}
	return true;
}

int GetGOKZMode(int client)
{
	if (!LibraryExists(GOKZ_CORE_LIBRARY))
	{
		return -1;
	}
	int mode = GOKZ_GetOption(client, GOKZ_MODE_OPTION);
	return mode >= 0 && mode < MODE_COUNT ? mode : -1;
}

// GOKZ sets it at each takeoff, so at landing it still tells the jump's own.
bool DidModeCountPerf(int client)
{
	return LibraryExists(GOKZ_CORE_LIBRARY) && GOKZ_GetHitPerf(client);
}

// Runs again when the jump's own move replaces the Pre, so a lowpre type can turn back.
JumpType GetModeJumpType(int client, PlayerData pd)
{
	bool kzt = GetGOKZMode(client) == Mode_KZTimer;
	if (pd.jumpType == JUMPTYPE_BH || pd.jumpType == JUMPTYPE_LBH)
	{
		return kzt && pd.jumpPrespeed < 360.0 ? JUMPTYPE_LBH : JUMPTYPE_BH;
	}
	if (pd.jumpType == JUMPTYPE_WJ || pd.jumpType == JUMPTYPE_LWJ)
	{
		return kzt && pd.jumpPrespeed < 300.0 ? JUMPTYPE_LWJ : JUMPTYPE_WJ;
	}
	return pd.jumpType;
}

// The jump's GOKZ tier by its distance, or -1 without a GOKZ mode or the tiers, and for a LAG.
int GetJumpTier(int client, PlayerData pd)
{
	int mode = GetGOKZMode(client);
	if (mode == -1 || !tiersLoaded || pd.jumpType == JUMPTYPE_LAG)
	{
		return -1;
	}
	int tier = DistanceTier_None;
	while (tier + 1 < DISTANCETIER_COUNT && pd.jumpDistance <= GOKZ_MAX_JUMP_DISTANCE
		&& pd.jumpDistance >= tiers[pd.jumpType][mode][tier + 1])
	{
		tier++;
	}
	return tier;
}

void GetJumpColour(int client, PlayerData pd, char[] buffer, int maxlength)
{
	if (!DoesJumpCount(pd) || pd.jumpType == JUMPTYPE_LAG)
	{
		strcopy(buffer, maxlength, "{g}");
		return;
	}
	int tier = GetJumpTier(client, pd);
	if (tier == -1)
	{
		strcopy(buffer, maxlength, "{l}");
		return;
	}
	strcopy(buffer, maxlength, tier < DistanceTier_Impressive ? "{g}" : tierColours[tier]);
}

// With sm_distbugalways off: the recipient's GOKZ report tier, or the type's range without gokz-jumpstats or a tier.
bool ShouldReport(int recipient, int jumper, PlayerData pd, const char[] gokzOption)
{
	if (IsSettingEnabled(recipient, SETTINGS_ALWAYS_PRINT))
	{
		return true;
	}
	// A LAG has no tier, so it prints at any landing height and distance unless the GOKZ option is Disabled.
	bool lag = pd.jumpType == JUMPTYPE_LAG;
	bool counts = lag ? !pd.jumpReason[0] && !pd.jumpTypeReason[0] : DoesJumpCount(pd);
	if (pd.failedJump ? pd.failstatHadReason || pd.jumpType == JUMPTYPE_FALL : !counts)
	{
		return false;
	}
	if (lag)
	{
		return !LibraryExists(GOKZ_JUMPSTATS_LIBRARY) || GOKZ_GetOption(recipient, gokzOption) != 0;
	}
	int tier = LibraryExists(GOKZ_JUMPSTATS_LIBRARY) ? GetJumpTier(jumper, pd) : -1;
	int minTier = tier == -1 ? -1 : GOKZ_GetOption(recipient, gokzOption);
	if (minTier < 0 || minTier >= DISTANCETIER_COUNT)
	{
		return GCIsFloatInRange(pd.jumpDistance, g_jumpRange[pd.jumpType][0].FloatValue, g_jumpRange[pd.jumpType][1].FloatValue);
	}
	return minTier != 0 && tier >= minTier;
}

// GOKZ plays its own sound when the recipient's GOKZ jumpstats are on, unless the jumper's always-report replaces it.
void PlayJumpstatSound(int recipient, int jumper, PlayerData pd)
{
	if (!soundsLoaded || !LibraryExists(GOKZ_JUMPSTATS_LIBRARY) || !DoesJumpCount(pd))
	{
		return;
	}
	int tier = GetJumpTier(jumper, pd);
	if (tier <= DistanceTier_Meh
		|| GOKZ_GetOption(recipient, GOKZ_MASTER_OPTION) != 0 && GOKZ_GetOption(jumper, GOKZ_ALWAYS_OPTION) != 1)
	{
		return;
	}
	int minTier = GOKZ_GetOption(recipient, GOKZ_SOUND_OPTION);
	if (minTier != 0 && minTier <= tier)
	{
		GOKZ_EmitSoundToClient(recipient, sounds[tier], _, "Jumpstats");
	}
}
