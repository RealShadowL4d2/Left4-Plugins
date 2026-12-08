#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <sdktools>

#define PLUGIN_VERSION "5.1.0"
#define MAX_CAMPAIGNS 64
#define MAX_HISTORY 16
#define OFFICIAL_CAMPAIGN_COUNT 20

char g_sCurrentMap[64];
int g_iCurrentCampaignIndex = -1;
int g_iForcedNextIndex = -1;
int g_iScheduledNextIndex = -1;
bool g_bIsFinaleMap = false;
bool g_bFinaleWon = false;

int g_iCountdown = 0;
Handle g_hCountdownTimer = null;
Handle g_hEmptyResetTimer = null;

// --- Tabla unificada de campanas (cada entrada representa la campana i) ---
int g_iCampaignCount = 0;
char g_sCampName[MAX_CAMPAIGNS][64];
char g_sCampStart[MAX_CAMPAIGNS][64];
char g_sCampFinale[MAX_CAMPAIGNS][64];
char g_sCampPrefix[MAX_CAMPAIGNS][32];
bool g_bCampValid[MAX_CAMPAIGNS];
bool g_bCampCustom[MAX_CAMPAIGNS];

int g_iHistory[MAX_HISTORY];
int g_iHistoryCount = 0;

// --- Votacion post-final ---
int g_iFinaleVoteCandidates[4];
int g_iFinaleCandidateCount = 0;
int g_iFinaleVotes[4];
bool g_bHasVotedFinale[MAXPLAYERS + 1];

// --- Votacion de jugadores en partida ---
int g_iVoteTargetIdx = -1;
float g_fLastPlayerVoteTime = -9999.0;

// --- Sonido seguro ---
char g_sTickSound[64];

// --- ConVars ---
ConVar g_cvEnable = null;
ConVar g_cvDelay = null;
ConVar g_cvMode = null;
ConVar g_cvHistorySize = null;
ConVar g_cvFinaleVote = null;
ConVar g_cvPlayerVote = null;
ConVar g_cvVoteCooldown = null;
ConVar g_cvVotePercent = null;
ConVar g_cvBanner = null;
ConVar g_cvSound = null;
ConVar g_cvEmptyResetTime = null;
ConVar g_cvGameMode = null;

static const char g_sOfficialNames[OFFICIAL_CAMPAIGN_COUNT][32] = {
	"Dead Center", "Dark Carnival", "Swamp Fever", "Hard Rain", "The Parish",
	"The Passing", "The Sacrifice", "No Mercy", "Crash Course", "Death Toll",
	"Dead Air", "Blood Harvest", "Cold Stream", "The Last Stand",
	"No Mercy (L4D1)", "Crash Course (L4D1)", "Death Toll (L4D1)",
	"Dead Air (L4D1)", "Blood Harvest (L4D1)", "The Sacrifice (L4D1)"
};

static const char g_sOfficialStarts[OFFICIAL_CAMPAIGN_COUNT][32] = {
	"c1m1_hotel", "c2m1_highway", "c3m1_plankcountry", "c4m1_milltown_a", "c5m1_waterfront",
	"c6m1_riverbank", "c7m1_docks", "c8m1_apartment", "c9m1_alleys", "c10m1_caves",
	"c11m1_greenhouse", "c12m1_hilltop", "c13m1_alpinecreek", "c14m1_junkyard",
	"l4d_hospital01_apartment", "l4d_garage01_alleys", "l4d_smalltown01_caves",
	"l4d_airport01_greenhouse", "l4d_farm01_hilltop", "l4d_river01_docks"
};

static const char g_sOfficialFinales[OFFICIAL_CAMPAIGN_COUNT][32] = {
	"c1m4_atrium", "c2m5_concert", "c3m4_plantation", "c4m5_milltown_escape", "c5m5_bridge",
	"c6m3_port", "c7m3_port", "c8m5_rooftop", "c9m2_lots", "c10m5_houseboat",
	"c11m5_runway", "c12m5_cornfield", "c13m4_cutthroatcreek", "c14m2_lighthouse",
	"l4d_hospital05_rooftop", "l4d_garage02_lots", "l4d_smalltown05_houseboat",
	"l4d_airport05_runway", "l4d_farm05_cornfield", "l4d_river03_port"
};

static const char g_sOfficialPrefixes[OFFICIAL_CAMPAIGN_COUNT][16] = {
	"c1m", "c2m", "c3m", "c4m", "c5m",
	"c6m", "c7m", "c8m", "c9m", "c10m",
	"c11m", "c12m", "c13m", "c14m",
	"l4d_hospital", "l4d_garage", "l4d_smalltown",
	"l4d_airport", "l4d_farm", "l4d_river"
};

public Plugin myinfo =
{
	name = "[L4D2] Next Campaign",
	author = "Shadow L4d2",
	description = "Rotacion de campanas (secuencial/aleatoria), votacion post-final y en partida, campanas custom, selector admin y auto-reset.",
	version = PLUGIN_VERSION,
	url = ""
};

public APLRes AskPluginLoad2(Handle myself, bool late, char[] error, int err_max)
{
	if (GetEngineVersion() != Engine_Left4Dead2)
	{
		strcopy(error, err_max, "Este plugin requiere el motor de Left 4 Dead 2.");
		return APLRes_SilentFailure;
	}
	return APLRes_Success;
}

public void OnPluginStart()
{
	CreateConVar("l4d_next_campaign_version", PLUGIN_VERSION, "Version del plugin de rotacion de campanas.", FCVAR_NOTIFY | FCVAR_DONTRECORD);

	g_cvEnable = CreateConVar("sm_next_enable", "1", "Activa o desactiva la rotacion automatica al ganar una campana (0/1).", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_cvDelay = CreateConVar("sm_next_delay", "8", "Segundos de cuenta regresiva al terminar final antes de cambiar de campana.", FCVAR_NOTIFY, true, 2.0, true, 30.0);
	g_cvMode = CreateConVar("sm_next_mode", "0", "Modo de rotacion (0 = Secuencial, 1 = Aleatoria sin repetir).", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_cvHistorySize = CreateConVar("sm_next_history_size", "4", "Campanas recientes recordadas para evitar repetir en modo aleatorio.", FCVAR_NOTIFY, true, 0.0, true, 14.0);
	g_cvFinaleVote = CreateConVar("sm_next_finale_vote", "1", "Abrir menu de votacion rapida con 4 campanas al ganar la final (0/1).", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_cvPlayerVote = CreateConVar("sm_next_player_vote", "1", "Permitir a jugadores iniciar votacion de campana con !votenext (0/1).", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_cvVoteCooldown = CreateConVar("sm_next_vote_cooldown", "120.0", "Segundos de enfriamiento entre votaciones iniciadas por jugadores.", FCVAR_NOTIFY, true, 10.0, true, 600.0);
	g_cvVotePercent = CreateConVar("sm_next_vote_percent", "0.55", "Porcentaje minimo de votos a favor para aprobar !votenext.", FCVAR_NOTIFY, true, 0.1, true, 1.0);
	g_cvBanner = CreateConVar("sm_next_banner", "1", "Mostrar aviso de campana actual y siguiente al entrar al mapa (0/1).", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_cvSound = CreateConVar("sm_next_sound", "1", "Reproducir sonido tic en la cuenta regresiva final (0/1).", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_cvEmptyResetTime = CreateConVar("sm_next_empty_reset_time", "0.0", "Minutos con el servidor vacio para reiniciar a la campana inicial (0 = Desactivado).", FCVAR_NOTIFY, true, 0.0, true, 120.0);

	g_cvGameMode = FindConVar("mp_gamemode");

	AutoExecConfig(true, "l4d_nextcampaign");

	RegConsoleCmd("sm_next", Cmd_NextCampaign, "Muestra la campana actual y la siguiente.");
	RegConsoleCmd("sm_campaigns", Cmd_ListCampaigns, "Muestra la lista de campanas disponibles.");
	RegConsoleCmd("sm_campanas", Cmd_ListCampaigns, "Muestra la lista de campanas disponibles.");
	RegConsoleCmd("sm_votenext", Cmd_PlayerVoteCampaign, "Inicia una votacion para cambiar de campana.");
	RegConsoleCmd("sm_votecamp", Cmd_PlayerVoteCampaign, "Inicia una votacion para cambiar de campana.");

	RegAdminCmd("sm_setnext", Cmd_SetNextCampaign, ADMFLAG_CHANGEMAP, "Elige manualmente la proxima campana al terminar la actual.");
	RegAdminCmd("sm_forcenext", Cmd_ForceNextCampaign, ADMFLAG_CHANGEMAP, "Fuerza el cambio a la siguiente campana con breve cuenta regresiva.");

	HookEvent("finale_win", Event_FinalWin);
	HookEvent("round_start", Event_RoundStart, EventHookMode_PostNoCopy);
	HookEvent("mission_lost", Event_MissionLost, EventHookMode_PostNoCopy);

	LoadAllCampaigns();
	RefreshCurrentMapInfo();
}

// =========================================================================
// Carga de Campanas (Oficiales + Custom KeyValues) & Validacion
// =========================================================================

void AppendCampaignEntry(const char[] name, const char[] startMap, const char[] finaleMap, const char[] prefix, bool isCustom)
{
	if (g_iCampaignCount >= MAX_CAMPAIGNS)
		return;

	int idx = g_iCampaignCount++;
	strcopy(g_sCampName[idx], sizeof(g_sCampName[]), name);
	strcopy(g_sCampStart[idx], sizeof(g_sCampStart[]), startMap);
	strcopy(g_sCampFinale[idx], sizeof(g_sCampFinale[]), (finaleMap[0] != '\0') ? finaleMap : startMap);
	strcopy(g_sCampPrefix[idx], sizeof(g_sCampPrefix[]), prefix);
	g_bCampCustom[idx] = isCustom;
	g_bCampValid[idx] = IsMapValid(startMap);
}

void LoadAllCampaigns()
{
	g_iCampaignCount = 0;

	for (int i = 0; i < OFFICIAL_CAMPAIGN_COUNT && g_iCampaignCount < MAX_CAMPAIGNS; i++)
	{
		AppendCampaignEntry(g_sOfficialNames[i], g_sOfficialStarts[i], g_sOfficialFinales[i], g_sOfficialPrefixes[i], false);
	}

	char cfgPath[PLATFORM_MAX_PATH];
	BuildPath(Path_SM, cfgPath, sizeof(cfgPath), "configs/nextcampaign_custom.cfg");
	if (!FileExists(cfgPath))
		return;

	KeyValues kv = new KeyValues("CustomCampaigns");
	if (!kv.ImportFromFile(cfgPath))
	{
		delete kv;
		return;
	}

	if (kv.GotoFirstSubKey(false))
	{
		do
		{
			if (g_iCampaignCount >= MAX_CAMPAIGNS)
				break;

			char name[64], startMap[64], finaleMap[64], prefix[32];
			kv.GetString("name", name, sizeof(name), "");
			kv.GetString("start", startMap, sizeof(startMap), "");
			kv.GetString("finale", finaleMap, sizeof(finaleMap), "");
			kv.GetString("prefix", prefix, sizeof(prefix), "");

			TrimString(name);
			TrimString(startMap);
			TrimString(finaleMap);
			TrimString(prefix);

			if (name[0] != '\0' && startMap[0] != '\0')
			{
				AppendCampaignEntry(name, startMap, finaleMap, prefix, true);
			}
		}
		while (kv.GotoNextKey(false));
	}

	delete kv;
}

void InitTickSound()
{
	g_sTickSound[0] = '\0';
	if (FileExists("sound/ui/beepclear.wav", true))
	{
		PrecacheSound("ui/beepclear.wav", true);
		strcopy(g_sTickSound, sizeof(g_sTickSound), "ui/beepclear.wav");
	}
}

void RecordHistory(int campIdx)
{
	if (campIdx < 0)
		return;

	if (g_iHistoryCount > 0 && g_iHistory[0] == campIdx)
		return;

	for (int i = MAX_HISTORY - 1; i > 0; i--)
	{
		g_iHistory[i] = g_iHistory[i - 1];
	}

	g_iHistory[0] = campIdx;
	if (g_iHistoryCount < MAX_HISTORY)
	{
		g_iHistoryCount++;
	}
}

bool IsInRecentHistory(int campIdx)
{
	int limit = g_cvHistorySize.IntValue;
	if (limit > g_iHistoryCount)
		limit = g_iHistoryCount;

	for (int i = 0; i < limit; i++)
	{
		if (g_iHistory[i] == campIdx)
			return true;
	}
	return false;
}

void RefreshCurrentMapInfo()
{
	char tempMap[128];
	GetCurrentMap(tempMap, sizeof(tempMap));

	int fwdSlash = FindCharInString(tempMap, '/', true);
	int backSlash = FindCharInString(tempMap, '\\', true);
	int sep = (fwdSlash > backSlash) ? fwdSlash : backSlash;

	if (sep != -1)
		strcopy(g_sCurrentMap, sizeof(g_sCurrentMap), tempMap[sep + 1]);
	else
		strcopy(g_sCurrentMap, sizeof(g_sCurrentMap), tempMap);

	DetectCampaignAndFinale(g_sCurrentMap);
	RecordHistory(g_iCurrentCampaignIndex);
}

void DetectCampaignAndFinale(const char[] mapName)
{
	g_iCurrentCampaignIndex = -1;
	g_bIsFinaleMap = false;

	// 1. Coincidencia exacta de mapa final
	for (int i = 0; i < g_iCampaignCount; i++)
	{
		if (StrEqual(mapName, g_sCampFinale[i], false))
		{
			g_iCurrentCampaignIndex = i;
			g_bIsFinaleMap = true;
			return;
		}
	}

	// 2. Coincidencia exacta de mapa inicial
	for (int i = 0; i < g_iCampaignCount; i++)
	{
		if (StrEqual(mapName, g_sCampStart[i], false))
		{
			g_iCurrentCampaignIndex = i;
			return;
		}
	}

	// 3. Coincidencia por prefijo (mas largo primero para evitar colisiones)
	int bestLen = 0;
	for (int i = 0; i < g_iCampaignCount; i++)
	{
		if (g_sCampPrefix[i][0] == '\0')
			continue;

		int pLen = strlen(g_sCampPrefix[i]);
		if (pLen > bestLen && StrContains(mapName, g_sCampPrefix[i], false) == 0)
		{
			bestLen = pLen;
			g_iCurrentCampaignIndex = i;
		}
	}
}

int PickNextSequentialCampaign(int fromIdx)
{
	if (g_iCampaignCount <= 0)
		return -1;

	int start = (fromIdx < 0) ? 0 : (fromIdx + 1) % g_iCampaignCount;
	for (int offset = 0; offset < g_iCampaignCount; offset++)
	{
		int candidate = (start + offset) % g_iCampaignCount;
		if (g_bCampValid[candidate] && candidate != fromIdx)
			return candidate;
	}

	if (fromIdx >= 0 && g_bCampValid[fromIdx])
		return fromIdx;

	return -1;
}

int PickRandomNoRepeatCampaign(int fromIdx)
{
	int pool[MAX_CAMPAIGNS];
	int count = 0;

	for (int i = 0; i < g_iCampaignCount; i++)
	{
		if (g_bCampValid[i] && i != fromIdx && !IsInRecentHistory(i))
		{
			pool[count++] = i;
		}
	}

	if (count == 0)
	{
		for (int i = 0; i < g_iCampaignCount; i++)
		{
			if (g_bCampValid[i] && i != fromIdx)
			{
				pool[count++] = i;
			}
		}
	}

	if (count == 0)
		return PickNextSequentialCampaign(fromIdx);

	return pool[GetRandomInt(0, count - 1)];
}

int ResolveNextCampaignIndex()
{
	if (g_iForcedNextIndex >= 0 && g_iForcedNextIndex < g_iCampaignCount && g_bCampValid[g_iForcedNextIndex])
		return g_iForcedNextIndex;

	if (g_cvMode.IntValue == 1)
		return PickRandomNoRepeatCampaign(g_iCurrentCampaignIndex);

	return PickNextSequentialCampaign(g_iCurrentCampaignIndex);
}

// =========================================================================
// Ciclo de Mapa, Auto-Reset en Servidor Vacio & Banner
// =========================================================================

void StopCountdownTimer()
{
	if (g_hCountdownTimer != null)
	{
		delete g_hCountdownTimer;
		g_hCountdownTimer = null;
	}
	g_iCountdown = 0;
}

void StopEmptyResetTimer()
{
	if (g_hEmptyResetTimer != null)
	{
		delete g_hEmptyResetTimer;
		g_hEmptyResetTimer = null;
	}
}

public void OnMapStart()
{
	StopCountdownTimer();
	StopEmptyResetTimer();
	g_bFinaleWon = false;
	g_iForcedNextIndex = -1;
	g_iScheduledNextIndex = -1;
	g_iVoteTargetIdx = -1;

	InitTickSound();
	LoadAllCampaigns();
	RefreshCurrentMapInfo();

	CheckScheduleEmptyReset();
}

public void OnMapEnd()
{
	StopCountdownTimer();
	StopEmptyResetTimer();
	g_bFinaleWon = false;
	g_iVoteTargetIdx = -1;
}

public void OnPluginEnd()
{
	StopCountdownTimer();
	StopEmptyResetTimer();
	g_iCurrentCampaignIndex = -1;
	g_bIsFinaleMap = false;
	g_bFinaleWon = false;
	g_iVoteTargetIdx = -1;
}

public void OnClientPostAdminCheck(int client)
{
	if (client <= 0 || client > MaxClients || IsFakeClient(client))
		return;

	StopEmptyResetTimer();

	if (g_cvBanner.BoolValue && IsCampaignSupportedMode())
	{
		CreateTimer(8.0, Timer_ShowChapterBanner, GetClientUserId(client), TIMER_FLAG_NO_MAPCHANGE);
	}
}

public void OnClientDisconnect_Post(int client)
{
	CheckScheduleEmptyReset();
}

int GetHumanPlayerCount()
{
	int count = 0;
	for (int i = 1; i <= MaxClients; i++)
	{
		if (IsClientInGame(i) && !IsFakeClient(i))
		{
			count++;
		}
	}
	return count;
}

void CheckScheduleEmptyReset()
{
	float mins = g_cvEmptyResetTime.FloatValue;
	if (mins <= 0.0 || g_hEmptyResetTimer != null)
		return;

	if (GetHumanPlayerCount() > 0)
		return;

	int defaultIdx = PickNextSequentialCampaign(-1);
	if (defaultIdx < 0 || StrEqual(g_sCurrentMap, g_sCampStart[defaultIdx], false))
		return;

	g_hEmptyResetTimer = CreateTimer(mins * 60.0, Timer_EmptyServerReset, _, TIMER_FLAG_NO_MAPCHANGE);
}

public Action Timer_EmptyServerReset(Handle timer)
{
	g_hEmptyResetTimer = null;

	if (GetHumanPlayerCount() > 0)
		return Plugin_Stop;

	int targetIdx = PickNextSequentialCampaign(-1);
	if (targetIdx >= 0 && g_bCampValid[targetIdx] && !StrEqual(g_sCurrentMap, g_sCampStart[targetIdx], false))
	{
		ServerCommand("changelevel %s", g_sCampStart[targetIdx]);
	}

	return Plugin_Stop;
}

public Action Timer_ShowChapterBanner(Handle timer, int userid)
{
	int client = GetClientOfUserId(userid);
	if (client <= 0 || !IsClientInGame(client) || IsFakeClient(client))
		return Plugin_Stop;

	if (g_iCurrentCampaignIndex >= 0)
	{
		int nextIdx = ResolveNextCampaignIndex();
		if (nextIdx >= 0)
		{
			PrintToChat(client, "\x04[Campana]\x01 Actual: \x03%s\x01 | Siguiente: \x03%s\x01 (\x04!next\x01, \x04!campaigns\x01, \x04!votenext\x01)", g_sCampName[g_iCurrentCampaignIndex], g_sCampName[nextIdx]);
		}
	}

	return Plugin_Stop;
}

// =========================================================================
// Eventos de Partida, Rotacion Final y Votacion Post-Final
// =========================================================================

bool IsCampaignSupportedMode()
{
	if (g_cvGameMode == null)
		return true;

	char mode[32];
	g_cvGameMode.GetString(mode, sizeof(mode));

	if (StrContains(mode, "survival", false) != -1 || StrContains(mode, "scavenge", false) != -1)
		return false;

	return true;
}

bool IsVersusFirstHalf()
{
	if (g_cvGameMode == null)
		return false;

	char mode[32];
	g_cvGameMode.GetString(mode, sizeof(mode));

	if (StrContains(mode, "versus", false) != -1)
	{
		return (GameRules_GetProp("m_bInSecondHalfOfRound") == 0);
	}

	return false;
}

public void Event_RoundStart(Event event, const char[] name, bool dontBroadcast)
{
	StopCountdownTimer();
	g_bFinaleWon = false;
	for (int c = 1; c <= MaxClients; c++)
	{
		g_bHasVotedFinale[c] = false;
	}
}

public void Event_MissionLost(Event event, const char[] name, bool dontBroadcast)
{
	if (!g_bFinaleWon)
	{
		StopCountdownTimer();
	}
}

public Action Event_FinalWin(Event event, const char[] name, bool dontBroadcast)
{
	if (!g_cvEnable.BoolValue || !IsCampaignSupportedMode() || !g_bIsFinaleMap || g_iCurrentCampaignIndex < 0)
		return Plugin_Continue;

	if (IsVersusFirstHalf() || g_hCountdownTimer != null || g_bFinaleWon)
		return Plugin_Continue;

	int nextIdx = ResolveNextCampaignIndex();
	if (nextIdx < 0 || !g_bCampValid[nextIdx])
		return Plugin_Continue;

	g_bFinaleWon = true;
	StartChangeCountdown(nextIdx, g_cvDelay.IntValue, (g_cvFinaleVote.BoolValue && g_iForcedNextIndex == -1));
	return Plugin_Continue;
}

void StartChangeCountdown(int defaultTargetIdx, int seconds, bool openFinaleVote)
{
	StopCountdownTimer();

	if (seconds < 2)
		seconds = 2;

	g_iScheduledNextIndex = defaultTargetIdx;

	PrintToChatAll("\x04[Servidor]\x01 Proxima campana programada: \x03%s", g_sCampName[defaultTargetIdx]);
	PrintHintTextToAll("Cambiando a %s en: %d", g_sCampName[defaultTargetIdx], seconds);

	if (openFinaleVote && GetHumanPlayerCount() > 0)
	{
		LaunchPostFinaleVote(defaultTargetIdx, seconds);
	}

	g_iCountdown = seconds - 1;
	g_hCountdownTimer = CreateTimer(1.0, Timer_ChangeCampaignCountdown, _, TIMER_REPEAT | TIMER_FLAG_NO_MAPCHANGE);
}

void LaunchPostFinaleVote(int defaultIdx, int duration)
{
	g_iFinaleCandidateCount = 0;

	for (int i = 0; i < 4; i++)
	{
		g_iFinaleVoteCandidates[i] = -1;
		g_iFinaleVotes[i] = 0;
	}

	for (int c = 1; c <= MaxClients; c++)
	{
		g_bHasVotedFinale[c] = false;
	}

	g_iFinaleVoteCandidates[g_iFinaleCandidateCount++] = defaultIdx;

	int pool[MAX_CAMPAIGNS];
	int poolCount = 0;
	for (int i = 0; i < g_iCampaignCount; i++)
	{
		if (g_bCampValid[i] && i != defaultIdx && i != g_iCurrentCampaignIndex)
		{
			pool[poolCount++] = i;
		}
	}

	while (g_iFinaleCandidateCount < 4 && poolCount > 0)
	{
		int pick = GetRandomInt(0, poolCount - 1);
		g_iFinaleVoteCandidates[g_iFinaleCandidateCount++] = pool[pick];
		pool[pick] = pool[poolCount - 1];
		poolCount--;
	}

	if (g_iFinaleCandidateCount < 2)
		return;

	for (int c = 1; c <= MaxClients; c++)
	{
		if (!IsClientInGame(c) || IsFakeClient(c))
			continue;

		Menu menu = new Menu(MenuHandler_FinaleVote);
		menu.SetTitle("Elige la proxima campana (%ds):", duration);

		char info[8], label[80];
		for (int i = 0; i < g_iFinaleCandidateCount; i++)
		{
			int idx = g_iFinaleVoteCandidates[i];
			IntToString(i, info, sizeof(info));
			if (i == 0)
				FormatEx(label, sizeof(label), "%s [Rotacion]", g_sCampName[idx]);
			else
				strcopy(label, sizeof(label), g_sCampName[idx]);
			menu.AddItem(info, label);
		}

		menu.ExitButton = true;
		menu.Display(c, duration);
	}
}

public int MenuHandler_FinaleVote(Menu menu, MenuAction action, int client, int item)
{
	if (action == MenuAction_End)
	{
		delete menu;
		return 0;
	}

	if (action != MenuAction_Select || client <= 0 || client > MaxClients || !IsClientInGame(client))
		return 0;

	if (g_bHasVotedFinale[client] || !g_bFinaleWon)
		return 0;

	char info[8];
	menu.GetItem(item, info, sizeof(info));
	int slot = StringToInt(info);

	if (slot >= 0 && slot < g_iFinaleCandidateCount)
	{
		g_bHasVotedFinale[client] = true;
		g_iFinaleVotes[slot]++;
		PrintToChatAll("\x04[Voto]\x01 \x03%N\x01 voto por \x04%s\x01 (%d votos).", client, g_sCampName[g_iFinaleVoteCandidates[slot]], g_iFinaleVotes[slot]);
	}

	return 0;
}

int GetFinaleVoteWinner(int fallbackIdx)
{
	if (g_iFinaleCandidateCount <= 0)
		return fallbackIdx;

	int bestSlot = 0;
	int bestVotes = g_iFinaleVotes[0];

	for (int i = 1; i < g_iFinaleCandidateCount; i++)
	{
		if (g_iFinaleVotes[i] > bestVotes)
		{
			bestVotes = g_iFinaleVotes[i];
			bestSlot = i;
		}
	}

	if (bestVotes <= 0)
		return fallbackIdx;

	int winnerIdx = g_iFinaleVoteCandidates[bestSlot];
	return (winnerIdx >= 0 && g_bCampValid[winnerIdx]) ? winnerIdx : fallbackIdx;
}

public Action Timer_ChangeCampaignCountdown(Handle timer)
{
	if (g_iScheduledNextIndex < 0 || !g_bCampValid[g_iScheduledNextIndex])
	{
		g_hCountdownTimer = null;
		g_iCountdown = 0;
		return Plugin_Stop;
	}

	int activeTarget = g_bFinaleWon ? GetFinaleVoteWinner(g_iScheduledNextIndex) : g_iScheduledNextIndex;

	if (g_iCountdown > 0)
	{
		PrintHintTextToAll("Cambiando a %s en: %d", g_sCampName[activeTarget], g_iCountdown);

		if (g_iCountdown <= 5 && g_cvSound.BoolValue && g_sTickSound[0] != '\0')
		{
			EmitSoundToAll(g_sTickSound);
		}

		g_iCountdown--;
		return Plugin_Continue;
	}

	g_hCountdownTimer = null;
	g_iCountdown = 0;

	if (IsMapValid(g_sCampStart[activeTarget]))
	{
		ServerCommand("changelevel %s", g_sCampStart[activeTarget]);
	}
	else
	{
		LogError("[NextCampaign] Mapa destino invalido: %s", g_sCampStart[activeTarget]);
	}

	return Plugin_Stop;
}

// =========================================================================
// Comandos (!next, !campaigns, !votenext, !setnext, !forcenext)
// =========================================================================

public Action Cmd_NextCampaign(int client, int args)
{
	int nextIdx = ResolveNextCampaignIndex();
	char tag[32];
	strcopy(tag, sizeof(tag), (g_iForcedNextIndex >= 0) ? "Fijada por Admin" : (g_cvMode.IntValue == 1 ? "Aleatoria" : "Rotacion"));

	if (client == 0)
	{
		if (nextIdx >= 0)
			PrintToServer("[Servidor] Proxima campana: %s (%s) [%s]", g_sCampName[nextIdx], g_sCampStart[nextIdx], tag);
		else
			PrintToServer("[Servidor] No hay campanas validas disponibles.");
		return Plugin_Handled;
	}

	if (!IsClientInGame(client))
		return Plugin_Handled;

	if (g_iCurrentCampaignIndex >= 0)
	{
		PrintToChat(client, "\x04[Servidor]\x01 Campana actual: \x03%s", g_sCampName[g_iCurrentCampaignIndex]);
	}

	if (nextIdx >= 0)
		PrintToChat(client, "\x04[Servidor]\x01 Proxima campana: \x03%s\x01 (%s)", g_sCampName[nextIdx], tag);
	else
		PrintToChat(client, "\x04[Servidor]\x01 No se detecto ninguna campana valida.");

	return Plugin_Handled;
}

public Action Cmd_ListCampaigns(int client, int args)
{
	if (client <= 0 || !IsClientInGame(client) || IsFakeClient(client))
		return Plugin_Handled;

	Menu menu = new Menu(MenuHandler_ReadOnlyList);
	int nextIdx = ResolveNextCampaignIndex();
	menu.SetTitle("Campanas Disponibles (%d)\nSiguiente: %s", g_iCampaignCount, (nextIdx >= 0) ? g_sCampName[nextIdx] : "Ninguna");

	char info[8], line[96];
	for (int i = 0; i < g_iCampaignCount; i++)
	{
		if (!g_bCampValid[i])
			continue;

		IntToString(i, info, sizeof(info));
		if (i == g_iCurrentCampaignIndex)
			FormatEx(line, sizeof(line), "%s [ACTUAL]", g_sCampName[i]);
		else if (i == nextIdx)
			FormatEx(line, sizeof(line), "%s [SIGUIENTE]", g_sCampName[i]);
		else if (g_bCampCustom[i])
			FormatEx(line, sizeof(line), "%s [Custom]", g_sCampName[i]);
		else
			strcopy(line, sizeof(line), g_sCampName[i]);

		menu.AddItem(info, line);
	}

	menu.ExitButton = true;
	menu.Display(client, 20);
	return Plugin_Handled;
}

public int MenuHandler_ReadOnlyList(Menu menu, MenuAction action, int param1, int param2)
{
	if (action == MenuAction_End)
	{
		delete menu;
	}
	return 0;
}

public Action Cmd_PlayerVoteCampaign(int client, int args)
{
	if (client <= 0 || !IsClientInGame(client) || IsFakeClient(client))
		return Plugin_Handled;

	if (!g_cvPlayerVote.BoolValue)
	{
		PrintToChat(client, "\x04[Voto]\x01 Las votaciones de campana estan desactivadas.");
		return Plugin_Handled;
	}

	if (IsVoteInProgress())
	{
		PrintToChat(client, "\x04[Voto]\x01 Ya hay una votacion en progreso.");
		return Plugin_Handled;
	}

	float now = GetGameTime();
	float cd = g_cvVoteCooldown.FloatValue;
	if ((now - g_fLastPlayerVoteTime) < cd)
	{
		PrintToChat(client, "\x04[Voto]\x01 Espera \x03%.0fs\x01 antes de iniciar otra votacion.", cd - (now - g_fLastPlayerVoteTime));
		return Plugin_Handled;
	}

	Menu menu = new Menu(MenuHandler_PickVoteCampaign);
	menu.SetTitle("Elige campana para votar cambio:");

	char info[8], label[80];
	for (int i = 0; i < g_iCampaignCount; i++)
	{
		if (!g_bCampValid[i] || i == g_iCurrentCampaignIndex)
			continue;

		IntToString(i, info, sizeof(info));
		strcopy(label, sizeof(label), g_sCampName[i]);
		menu.AddItem(info, label);
	}

	menu.ExitButton = true;
	menu.Display(client, 20);
	return Plugin_Handled;
}

public int MenuHandler_PickVoteCampaign(Menu menu, MenuAction action, int client, int item)
{
	if (action == MenuAction_End)
	{
		delete menu;
		return 0;
	}

	if (action != MenuAction_Select || client <= 0 || !IsClientInGame(client))
		return 0;

	if (IsVoteInProgress())
	{
		PrintToChat(client, "\x04[Voto]\x01 Ya hay una votacion activa.");
		return 0;
	}

	char info[8];
	menu.GetItem(item, info, sizeof(info));
	int targetIdx = StringToInt(info);

	if (targetIdx < 0 || targetIdx >= g_iCampaignCount || !g_bCampValid[targetIdx])
		return 0;

	g_iVoteTargetIdx = targetIdx;
	g_fLastPlayerVoteTime = GetGameTime();

	Menu vote = new Menu(MenuHandler_ConfirmCampaignVote);
	vote.VoteResultCallback = Handler_CampaignVoteResult;
	vote.SetTitle("Cambiar de campana a: %s?", g_sCampName[targetIdx]);
	vote.AddItem("yes", "Si, cambiar ahora");
	vote.AddItem("no", "No, seguir aqui");
	vote.ExitButton = false;
	vote.DisplayVoteToAll(15);

	PrintToChatAll("\x04[Voto]\x01 \x03%N\x01 propuso cambiar a \x04%s\x01.", client, g_sCampName[targetIdx]);
	return 0;
}

public int MenuHandler_ConfirmCampaignVote(Menu menu, MenuAction action, int param1, int param2)
{
	if (action == MenuAction_End)
	{
		delete menu;
	}
	return 0;
}

public void Handler_CampaignVoteResult(Menu menu, int num_votes, int num_clients, const int[][] client_info, int num_items, const int[][] item_info)
{
	if (g_iVoteTargetIdx < 0 || g_iVoteTargetIdx >= g_iCampaignCount || !g_bCampValid[g_iVoteTargetIdx])
	{
		g_iVoteTargetIdx = -1;
		return;
	}

	int yesVotes = 0;
	for (int i = 0; i < num_items; i++)
	{
		char key[8];
		menu.GetItem(item_info[i][VOTEINFO_ITEM_INDEX], key, sizeof(key));
		if (StrEqual(key, "yes"))
		{
			yesVotes = item_info[i][VOTEINFO_ITEM_VOTES];
			break;
		}
	}

	int quorum = (num_clients > 0) ? num_clients : ((num_votes > 0) ? num_votes : 1);
	float ratio = float(yesVotes) / float(quorum);

	if (num_votes > 0 && ratio >= g_cvVotePercent.FloatValue)
	{
		PrintToChatAll("\x04[Voto]\x01 Aprobado (\x03%d/%d\x01). Cambiando a \x04%s\x01...", yesVotes, quorum, g_sCampName[g_iVoteTargetIdx]);
		g_bFinaleWon = false;
		StartChangeCountdown(g_iVoteTargetIdx, 5, false);
	}
	else
	{
		PrintToChatAll("\x04[Voto]\x01 Rechazado (\x03%d/%d\x01 votos a favor).", yesVotes, quorum);
	}

	g_iVoteTargetIdx = -1;
}

public Action Cmd_SetNextCampaign(int client, int args)
{
	if (client <= 0 || !IsClientInGame(client))
		return Plugin_Handled;

	Menu menu = new Menu(MenuHandler_SetNext);
	menu.SetTitle("Fijar Proxima Campana (Admin):");
	menu.AddItem("-1", "[Limpiar seleccion / Automatico]");

	char info[8], line[80];
	for (int i = 0; i < g_iCampaignCount; i++)
	{
		if (!g_bCampValid[i])
			continue;

		IntToString(i, info, sizeof(info));
		if (i == g_iForcedNextIndex)
			FormatEx(line, sizeof(line), "%s [FIJADA]", g_sCampName[i]);
		else
			strcopy(line, sizeof(line), g_sCampName[i]);

		menu.AddItem(info, line);
	}

	menu.ExitButton = true;
	menu.Display(client, 20);
	return Plugin_Handled;
}

public int MenuHandler_SetNext(Menu menu, MenuAction action, int client, int item)
{
	if (action == MenuAction_End)
	{
		delete menu;
		return 0;
	}

	if (action != MenuAction_Select || client <= 0 || !IsClientInGame(client))
		return 0;

	char info[8];
	menu.GetItem(item, info, sizeof(info));
	int choice = StringToInt(info);

	if (choice == -1)
	{
		g_iForcedNextIndex = -1;
		PrintToChatAll("\x04[Admin]\x01 \x03%N\x01 restauro la rotacion automatica de campanas.", client);
	}
	else if (choice >= 0 && choice < g_iCampaignCount && g_bCampValid[choice])
	{
		g_iForcedNextIndex = choice;
		PrintToChatAll("\x04[Admin]\x01 \x03%N\x01 fijo la proxima campana a: \x04%s\x01.", client, g_sCampName[choice]);
	}

	return 0;
}

public Action Cmd_ForceNextCampaign(int client, int args)
{
	int nextIdx = ResolveNextCampaignIndex();
	if (nextIdx < 0 || !g_bCampValid[nextIdx])
	{
		ReplyToCommand(client, "[Servidor] No hay ninguna campana valida para cambiar.");
		return Plugin_Handled;
	}

	g_bFinaleWon = false;
	StartChangeCountdown(nextIdx, 5, false);
	ShowActivity2(client, "[NextCampaign] ", "forzo el cambio de campana a %s", g_sCampName[nextIdx]);
	return Plugin_Handled;
}
