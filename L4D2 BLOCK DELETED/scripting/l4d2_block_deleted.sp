#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <sdktools>
#include <left4dhooks>

#define PLUGIN_VERSION "1.6.0"
#define TEAM_SURVIVOR  2
#define TEAM_INFECTED  3

ConVar g_cvSpawnRange;
ConVar g_cvSpawnDistance;
ConVar g_cvBlockEnabled;
ConVar g_cvBlockDistance;
ConVar g_cvMinDistance;

ConVar g_cvBlockSmoker;
ConVar g_cvBlockBoomer;
ConVar g_cvBlockHunter;
ConVar g_cvBlockSpitter;
ConVar g_cvBlockJockey;
ConVar g_cvBlockCharger;
ConVar g_cvBlockTank;
ConVar g_cvBlockVersus;
ConVar g_cvBlockFov;
ConVar g_cvMaxRetries;
ConVar g_cvGameMode;

ConVar g_cvGhostLifetime;
ConVar g_cvGhostFrustration;
ConVar g_cvGhostDelayMin;
ConVar g_cvGhostDelayMax;

float g_fGhostPos[MAXPLAYERS + 1][3];
bool g_bLateLoad = false;
bool g_bDebugMode = false;
bool g_bVersusBlocked = false;
int g_iConsecutiveBlocks = 0;

int g_iOrigSpawnRange = -1;
int g_iOrigSpawnDistance = -1;

public Plugin myinfo =
{
	name        = "L4D2 SI Spawn Vision Block",
	author      = "Real Shadow",
	description = "Evita que los infectados especiales aparezcan en la linea de vision o muy cerca de los supervivientes en L4D2.",
	version     = PLUGIN_VERSION,
	url         = ""
};

public APLRes AskPluginLoad2(Handle myself, bool late, char[] error, int err_max)
{
	if (GetEngineVersion() != Engine_Left4Dead2)
	{
		strcopy(error, err_max, "Este plugin requiere el motor de Left 4 Dead 2.");
		return APLRes_SilentFailure;
	}

	g_bLateLoad = late;
	return APLRes_Success;
}

public void OnPluginStart()
{
	CreateConVar("sm_spawn_block_version", PLUGIN_VERSION, "Version de SI Spawn Vision Block.", FCVAR_NOTIFY | FCVAR_DONTRECORD);

	g_cvBlockEnabled  = CreateConVar("sm_spawn_block_enabled", "1", "0 apaga el plugin, 1 lo enciende.", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_cvBlockDistance = CreateConVar("sm_spawn_block_distance", "0", "0 usa la distancia del Director. Mayor que 0 fuerza esa distancia.", FCVAR_NOTIFY, true, 0.0);
	g_cvMinDistance   = CreateConVar("sm_spawn_min_distance", "150", "Distancia minima de seguridad para evitar spawn kill.", FCVAR_NOTIFY, true, 0.0);

	g_cvBlockSmoker   = CreateConVar("sm_spawn_block_smoker", "1", "Bloquear spawn de Smoker si es visto.", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_cvBlockBoomer   = CreateConVar("sm_spawn_block_boomer", "1", "Bloquear spawn de Boomer si es visto.", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_cvBlockHunter   = CreateConVar("sm_spawn_block_hunter", "1", "Bloquear spawn de Hunter si es visto.", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_cvBlockSpitter  = CreateConVar("sm_spawn_block_spitter", "1", "Bloquear spawn de Spitter si es visto.", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_cvBlockJockey   = CreateConVar("sm_spawn_block_jockey", "1", "Bloquear spawn de Jockey si es visto.", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_cvBlockCharger  = CreateConVar("sm_spawn_block_charger", "1", "Bloquear spawn de Charger si es visto.", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_cvBlockTank     = CreateConVar("sm_spawn_block_tank", "0", "Bloquear spawn de Tank si es visto.", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_cvBlockVersus   = CreateConVar("sm_spawn_block_versus", "1", "1 = Activo en modo Versus, 0 = Desactivado en Versus.", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_cvBlockFov      = CreateConVar("sm_spawn_block_fov", "105.0", "Angulo de vision (FOV en grados) para considerar visible un spawn (0 o 360 = 360 grados).", FCVAR_NOTIFY, true, 0.0, true, 360.0);
	g_cvMaxRetries    = CreateConVar("sm_spawn_block_max_retries", "6", "Maximo de bloqueos consecutivos antes de permitir un spawn (0 = sin limite).", FCVAR_NOTIFY, true, 0.0, true, 50.0);

	RegAdminCmd("sm_spawn_debug", CmdToggleDebug, ADMFLAG_GENERIC, "Activa o desactiva el modo debug del spawn.");

	HookEvent("round_start", Event_RoundStart, EventHookMode_PostNoCopy);

	g_cvSpawnRange    = FindConVar("director_special_initial_spawn_range");
	g_cvSpawnDistance = FindConVar("director_special_spawn_distance");
	g_cvGameMode      = FindConVar("mp_gamemode");

	g_cvGhostLifetime    = FindConVar("z_ghost_lifetime");
	g_cvGhostFrustration = FindConVar("z_ghost_frustration");
	g_cvGhostDelayMin    = FindConVar("z_ghost_delay_min");
	g_cvGhostDelayMax    = FindConVar("z_ghost_delay_max");

	g_cvBlockEnabled.AddChangeHook(OnSettingChanged);
	g_cvBlockDistance.AddChangeHook(OnSettingChanged);
	g_cvBlockVersus.AddChangeHook(OnSettingChanged);
	if (g_cvGameMode != null)
	{
		g_cvGameMode.AddChangeHook(OnSettingChanged);
	}

	AutoExecConfig(true, "l4d2_si_spawn_block");

	UpdateVersusState();
	ApplySpawnDistance();
	ApplyGhostSettings();

	if (g_bLateLoad)
	{
		g_iConsecutiveBlocks = 0;
	}
}

public void OnMapStart()
{
	g_iConsecutiveBlocks = 0;
	UpdateVersusState();
	ApplySpawnDistance();
	ApplyGhostSettings();
}

public void OnPluginEnd()
{
	RestoreOriginalSpawnCvars();
	g_iConsecutiveBlocks = 0;
}

void RestoreOriginalSpawnCvars()
{
	if (g_cvSpawnRange != null && g_iOrigSpawnRange >= 0)
	{
		g_cvSpawnRange.SetInt(g_iOrigSpawnRange);
	}
	if (g_cvSpawnDistance != null && g_iOrigSpawnDistance >= 0)
	{
		g_cvSpawnDistance.SetInt(g_iOrigSpawnDistance);
	}
}

public void OnConfigsExecuted()
{
	UpdateVersusState();
	ApplySpawnDistance();
	ApplyGhostSettings();
}

public void OnSettingChanged(ConVar convar, const char[] oldValue, const char[] newValue)
{
	UpdateVersusState();
	ApplySpawnDistance();
	ApplyGhostSettings();
}

void UpdateVersusState()
{
	g_bVersusBlocked = false;
	if (!g_cvBlockVersus.BoolValue && g_cvGameMode != null)
	{
		char mode[32];
		g_cvGameMode.GetString(mode, sizeof(mode));
		if (StrContains(mode, "versus", false) != -1)
		{
			g_bVersusBlocked = true;
		}
	}
}

public Action CmdToggleDebug(int client, int args)
{
	g_bDebugMode = !g_bDebugMode;
	ReplyToCommand(client, "[Spawn Debug] Modo debug %s.", g_bDebugMode ? "activado" : "desactivado");
	return Plugin_Handled;
}

void ApplySpawnDistance()
{
	if (g_cvSpawnRange != null && g_iOrigSpawnRange < 0)
	{
		g_iOrigSpawnRange = g_cvSpawnRange.IntValue;
	}
	if (g_cvSpawnDistance != null && g_iOrigSpawnDistance < 0)
	{
		g_iOrigSpawnDistance = g_cvSpawnDistance.IntValue;
	}

	int dist = g_cvBlockDistance.IntValue;
	if (g_cvBlockEnabled.BoolValue && !g_bVersusBlocked && dist > 0)
	{
		if (g_cvSpawnRange != null)
		{
			g_cvSpawnRange.SetInt(dist);
		}
		if (g_cvSpawnDistance != null)
		{
			g_cvSpawnDistance.SetInt(dist);
		}
	}
	else
	{
		RestoreOriginalSpawnCvars();
	}
}

void ApplyGhostSettings()
{
	if (g_cvBlockEnabled.BoolValue && !g_bVersusBlocked)
	{
		if (g_cvGhostLifetime != null)
		{
			g_cvGhostLifetime.SetInt(0);
		}
		if (g_cvGhostFrustration != null)
		{
			g_cvGhostFrustration.SetInt(0);
		}
		if (g_cvGhostDelayMin != null)
		{
			g_cvGhostDelayMin.SetInt(0);
		}
		if (g_cvGhostDelayMax != null)
		{
			g_cvGhostDelayMax.SetInt(0);
		}
	}
}

public void L4D_OnEnterGhostState(int client)
{
	if (!g_cvBlockEnabled.BoolValue || g_bVersusBlocked)
		return;

	if (client > 0 && client <= MaxClients && IsClientInGame(client) && GetClientTeam(client) == TEAM_INFECTED)
	{
		GetClientAbsOrigin(client, g_fGhostPos[client]);
		CreateTimer(0.1, Timer_KeepGhostPosition, GetClientUserId(client), TIMER_FLAG_NO_MAPCHANGE);
	}
}

public Action Timer_KeepGhostPosition(Handle timer, int userid)
{
	int client = GetClientOfUserId(userid);
	if (client > 0 && client <= MaxClients && IsClientInGame(client) && IsPlayerAlive(client) && GetClientTeam(client) == TEAM_INFECTED)
	{
		TeleportEntity(client, g_fGhostPos[client], NULL_VECTOR, NULL_VECTOR);
	}
	return Plugin_Stop;
}

public Action L4D_OnSpawnSpecial(int &zombieClass, const float vecPos[3], const float vecAng[3])
{
	if (!g_cvBlockEnabled.BoolValue || g_bVersusBlocked)
		return Plugin_Continue;

	if (vecPos[0] == 0.0 && vecPos[1] == 0.0 && vecPos[2] == 0.0)
		return Plugin_Continue;

	int maxRetries = g_cvMaxRetries.IntValue;
	if (maxRetries > 0 && g_iConsecutiveBlocks >= maxRetries)
	{
		g_iConsecutiveBlocks = 0;
		if (g_bDebugMode)
		{
			LogDebugMessage(vecPos, "permitido por limite de reintentos consecutivos");
		}
		return Plugin_Continue;
	}

	if (IsTooCloseToSurvivors(vecPos))
	{
		g_iConsecutiveBlocks++;
		if (g_bDebugMode)
		{
			LogDebugMessage(vecPos, "cancelado por distancia minima de seguridad");
		}
		return Plugin_Handled;
	}

	bool shouldBlock = false;
	switch (zombieClass)
	{
		case 1: shouldBlock = g_cvBlockSmoker.BoolValue;
		case 2: shouldBlock = g_cvBlockBoomer.BoolValue;
		case 3: shouldBlock = g_cvBlockHunter.BoolValue;
		case 4: shouldBlock = g_cvBlockSpitter.BoolValue;
		case 5: shouldBlock = g_cvBlockJockey.BoolValue;
		case 6: shouldBlock = g_cvBlockCharger.BoolValue;
		case 8: shouldBlock = g_cvBlockTank.BoolValue;
		default: return Plugin_Continue;
	}

	if (!shouldBlock)
	{
		g_iConsecutiveBlocks = 0;
		return Plugin_Continue;
	}

	if (IsSpawnVisibleToSurvivors(vecPos))
	{
		g_iConsecutiveBlocks++;
		if (g_bDebugMode)
		{
			LogDebugMessage(vecPos, "cancelado porque un superviviente lo estaba viendo");
		}
		return Plugin_Handled;
	}

	g_iConsecutiveBlocks = 0;
	return Plugin_Continue;
}

bool IsTooCloseToSurvivors(const float spawnPos[3])
{
	float minDist = g_cvMinDistance.FloatValue;
	if (minDist <= 0.0)
		return false;

	for (int i = 1; i <= MaxClients; i++)
	{
		if (!IsClientInGame(i) || !IsPlayerAlive(i) || GetClientTeam(i) != TEAM_SURVIVOR)
			continue;

		float playerPos[3];
		GetClientAbsOrigin(i, playerPos);

		if (GetVectorDistance(spawnPos, playerPos) < minDist)
			return true;
	}
	return false;
}

bool IsSpawnVisibleToSurvivors(const float spawnPos[3])
{
	float fov = g_cvBlockFov.FloatValue;
	bool useFov = (fov > 0.0 && fov < 360.0);
	float minDot = useFov ? Cosine(DegToRad(fov * 0.5)) : -1.0;

	for (int i = 1; i <= MaxClients; i++)
	{
		if (!IsClientInGame(i) || !IsPlayerAlive(i) || GetClientTeam(i) != TEAM_SURVIVOR)
			continue;

		float eyePos[3];
		GetClientEyePosition(i, eyePos);

		if (useFov)
		{
			float eyeAng[3], fwd[3], toSpawn[3];
			GetClientEyeAngles(i, eyeAng);
			GetAngleVectors(eyeAng, fwd, NULL_VECTOR, NULL_VECTOR);
			SubtractVectors(spawnPos, eyePos, toSpawn);
			if (GetVectorLength(toSpawn) <= 0.001)
			{
				return true;
			}
			NormalizeVector(toSpawn, toSpawn);

			if (GetVectorDotProduct(fwd, toSpawn) < minDot)
			{
				continue;
			}
		}

		Handle trace = TR_TraceRayFilterEx(eyePos, spawnPos, MASK_SHOT, RayType_EndPoint, TraceFilter_IgnorePlayers, i);
		bool hit = (trace != null && TR_DidHit(trace));
		if (trace != null)
		{
			delete trace;
		}
		if (!hit)
		{
			return true;
		}
	}

	return false;
}

void LogDebugMessage(const float vecPos[3], const char[] reason)
{
	char msg[256];
	FormatEx(msg, sizeof(msg), "[Spawn Debug] Spawn %s en %.1f, %.1f, %.1f.", reason, vecPos[0], vecPos[1], vecPos[2]);

	PrintToServer(msg);

	for (int i = 1; i <= MaxClients; i++)
	{
		if (IsClientInGame(i) && !IsFakeClient(i) && CheckCommandAccess(i, "sm_spawn_debug", ADMFLAG_GENERIC))
		{
			PrintToChat(i, msg);
		}
	}
}

public bool TraceFilter_IgnorePlayers(int entity, int contentsMask, any data)
{
	return (entity < 1 || entity > MaxClients);
}

public void Event_RoundStart(Event event, const char[] name, bool dontBroadcast)
{
	g_iConsecutiveBlocks = 0;
	UpdateVersusState();
	ApplySpawnDistance();
	ApplyGhostSettings();
}
