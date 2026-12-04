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

void OnMapStart_GOKZ()
{
	KeyValues kv = new KeyValues("tiers");
	tiersLoaded = LoadTiers(kv);
	delete kv;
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

void GetJumpColour(int client, PlayerData pd, char[] buffer, int maxlength)
{
	int mode = GetGOKZMode(client);
	if (!DoesJumpCount(pd) || pd.jumpType == JUMPTYPE_LAG)
	{
		strcopy(buffer, maxlength, "{g}");
		return;
	}
	if (mode == -1 || !tiersLoaded)
	{
		strcopy(buffer, maxlength, "{l}");
		return;
	}
	int tier = DistanceTier_None;
	while (tier + 1 < DISTANCETIER_COUNT && pd.jumpDistance <= GOKZ_MAX_JUMP_DISTANCE
		&& pd.jumpDistance >= tiers[pd.jumpType][mode][tier + 1])
	{
		tier++;
	}
	strcopy(buffer, maxlength, tier < DistanceTier_Impressive ? "{g}" : tierColours[tier]);
}
