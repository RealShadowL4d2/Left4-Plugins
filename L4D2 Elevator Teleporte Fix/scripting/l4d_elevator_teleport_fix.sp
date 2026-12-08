#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <sdktools>
#include <left4dhooks>

#define PLUGIN_VERSION "3.1.0"
#define MAX_SAFE_ENTITIES 1980
#define ELEVATOR_DATA_FILE "data/l4d_elevators.txt"

int g_iTimeLeft;
int g_iElevatorButton = INVALID_ENT_REFERENCE;
int g_iElevatorHint = INVALID_ENT_REFERENCE;
int g_iMapType;

bool g_bLockedButtonPressed;
bool g_bUnlockedButtonPressed;
bool g_bIsCustomMap = false;
bool g_bGodActive[MAXPLAYERS + 1];

float g_vCustomTeleportPos[3];

ConVar g_Cvar_PluginEnable;
ConVar g_Cvar_TeleportTime;
ConVar g_Cvar_RescueClient;
ConVar g_Cvar_GodTime;
ConVar g_Cvar_FastTrigger;
ConVar g_Cvar_ReviveIncap;
ConVar g_Cvar_IncludeBots;

Handle g_hTimer = null;
Handle g_hOrbitTimer = null;
int g_iOrbitParticle = INVALID_ENT_REFERENCE;
float g_fOrbitAngle = 0.0;

enum
{
	C1M1 = 1,
	C1M4,
	C3M1,
	C4M2,
	C4M3,
	C5M2,
	C6M3,
	C7M3,
	C8M4
}

public Plugin myinfo =
{
	name = "L4D2 Elevator Teleport",
	version = PLUGIN_VERSION,
	description = "Ascensores con teletransporte, cuenta regresiva, rescate y guardado custom para L4D2.",
	author = "Shadow L4d2",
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

bool CanCreateSafeEntity(int reserve = 32)
{
	return (GetEntityCount() < (MAX_SAFE_ENTITIES - reserve));
}

void GetEntityCenterPos(int entity, float outPos[3])
{
	if (HasEntProp(entity, Prop_Data, "m_vecAbsOrigin"))
	{
		GetEntPropVector(entity, Prop_Data, "m_vecAbsOrigin", outPos);
		if (outPos[0] != 0.0 || outPos[1] != 0.0 || outPos[2] != 0.0)
			return;
	}

	if (HasEntProp(entity, Prop_Send, "m_vecOrigin"))
	{
		GetEntPropVector(entity, Prop_Send, "m_vecOrigin", outPos);
		if (outPos[0] != 0.0 || outPos[1] != 0.0 || outPos[2] != 0.0)
			return;
	}

	if (HasEntProp(entity, Prop_Send, "m_vecMins") && HasEntProp(entity, Prop_Send, "m_vecMaxs"))
	{
		float mins[3], maxs[3];
		GetEntPropVector(entity, Prop_Send, "m_vecMins", mins);
		GetEntPropVector(entity, Prop_Send, "m_vecMaxs", maxs);
		outPos[0] = (mins[0] + maxs[0]) * 0.5;
		outPos[1] = (mins[1] + maxs[1]) * 0.5;
		outPos[2] = (mins[2] + maxs[2]) * 0.5;
	}
}

void ClearClientElevatorGod(int client)
{
	if (client < 1 || client > MaxClients)
		return;

	if (g_bGodActive[client] && IsClientInGame(client))
	{
		SetEntProp(client, Prop_Data, "m_takedamage", 2);
	}
	g_bGodActive[client] = false;
}

void StopCountdownTimer()
{
	if (g_hTimer != null)
	{
		delete g_hTimer;
		g_hTimer = null;
	}
}

public void OnPluginStart()
{
	CreateConVar("l4d_elevator_teleport_version", PLUGIN_VERSION, "Version de L4D2 Elevator Teleport.", FCVAR_NOTIFY | FCVAR_DONTRECORD);

	g_Cvar_PluginEnable = CreateConVar("l4d_elevator_teleport_enable", "1", "Habilitar plugin (0/1).", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_Cvar_TeleportTime = CreateConVar("l4d_elevator_teleport_time", "60.0", "Tiempo de cuenta regresiva en segundos.", FCVAR_NOTIFY, true, 3.0, true, 300.0);
	g_Cvar_RescueClient = CreateConVar("l4d_elevator_teleport_entire", "1", "Teletransportar y rescatar a colgados/agarrados (0/1).", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_Cvar_GodTime = CreateConVar("l4d_elevator_teleport_god", "3.0", "Segundos de invulnerabilidad tras teletransportarse (0 = off).", FCVAR_NOTIFY, true, 0.0, true, 10.0);
	g_Cvar_FastTrigger = CreateConVar("l4d_elevator_teleport_fast", "1", "1 = Acelerar cuenta regresiva a 3s si todos los supervivientes estan cerca del ascensor.", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_Cvar_ReviveIncap = CreateConVar("l4d_elevator_teleport_revive_incap", "1", "1 = Levantar automaticamente a supervivientes incapacitados al teletransportar.", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_Cvar_IncludeBots = CreateConVar("l4d_elevator_teleport_bots", "1", "1 = Incluir bots supervivientes en el teletransporte y conteo.", FCVAR_NOTIFY, true, 0.0, true, 1.0);

	RegAdminCmd("sm_save_elevator", Cmd_SaveElevator, ADMFLAG_ROOT, "Guardar boton del ascensor custom.");
	RegAdminCmd("sm_save_dest", Cmd_SaveDest, ADMFLAG_ROOT, "Guardar coordenada de destino donde estas parado.");
	RegAdminCmd("sm_tp_elevator_now", Cmd_ForceTeleportNow, ADMFLAG_GENERIC, "Fuerza el teletransporte del ascensor inmediatamente.");
	RegAdminCmd("sm_del_elevator", Cmd_DeleteElevator, ADMFLAG_ROOT, "Elimina la configuracion custom de ascensor del mapa actual.");

	AutoExecConfig(true, "l4d_elevator_teleport");

	HookEvent("round_start", Event_RoundReset, EventHookMode_PostNoCopy);
	HookEvent("round_end", Event_RoundReset, EventHookMode_PostNoCopy);
}

public void OnMapStart()
{
	PrecacheSound("ui/levelup.wav", true);
	PrecacheSound("buttons/button11.wav", true);
	LoadElevatorConfig();
}

public void OnMapEnd()
{
	StopCountdownTimer();
	KillOrbitParticle();
	ClearElevatorHooks();
	for (int i = 1; i <= MaxClients; i++)
	{
		g_bGodActive[i] = false;
	}
}

public void OnPluginEnd()
{
	StopCountdownTimer();
	KillOrbitParticle();
	ClearElevatorHooks();
	for (int i = 1; i <= MaxClients; i++)
	{
		ClearClientElevatorGod(i);
	}
}

public void OnClientDisconnect(int client)
{
	ClearClientElevatorGod(client);
}

public void OnClientPostAdminCheck(int client)
{
	if (client > 0 && client <= MaxClients && IsClientInGame(client) && !IsFakeClient(client))
	{
		if (CheckCommandAccess(client, "sm_save_elevator", ADMFLAG_ROOT))
		{
			CreateTimer(5.0, Timer_RecordatorioComando, GetClientUserId(client), TIMER_FLAG_NO_MAPCHANGE);
		}
	}
}

public Action Timer_RecordatorioComando(Handle timer, int userid)
{
	int client = GetClientOfUserId(userid);
	if (client > 0 && IsClientInGame(client))
	{
		PrintToChat(client, "\x04[CM]\x01 !save_elevator (Mirando al boton) | !save_dest (Donde estas parado)");
	}
	return Plugin_Stop;
}

void LoadElevatorConfig()
{
	ClearElevatorHooks();
	KillOrbitParticle();
	StopCountdownTimer();

	g_bLockedButtonPressed = false;
	g_bUnlockedButtonPressed = false;
	g_iElevatorButton = INVALID_ENT_REFERENCE;
	g_iMapType = 0;
	g_bIsCustomMap = false;

	char sCurrentMap[64];
	GetCurrentMap(sCurrentMap, sizeof(sCurrentMap));

	char sPath[PLATFORM_MAX_PATH];
	BuildPath(Path_SM, sPath, sizeof(sPath), ELEVATOR_DATA_FILE);

	if (FileExists(sPath))
	{
		KeyValues kv = new KeyValues("Elevators");
		if (kv.ImportFromFile(sPath) && kv.JumpToKey(sCurrentMap, false))
		{
			int hammerID = kv.GetNum("hammer_id", -1);
			char sPos[64];
			kv.GetString("dest_pos", sPos, sizeof(sPos), "0 0 0");

			if (hammerID != -1 && !StrEqual(sPos, "0 0 0"))
			{
				char sParts[3][16];
				if (ExplodeString(sPos, " ", sParts, sizeof(sParts), sizeof(sParts[])) == 3)
				{
					g_vCustomTeleportPos[0] = StringToFloat(sParts[0]);
					g_vCustomTeleportPos[1] = StringToFloat(sParts[1]);
					g_vCustomTeleportPos[2] = StringToFloat(sParts[2]);

					int ent = -1;
					while ((ent = FindEntityByClassname(ent, "func_button")) != -1)
					{
						if (HasEntProp(ent, Prop_Data, "m_iHammerID") && GetEntProp(ent, Prop_Data, "m_iHammerID") == hammerID)
						{
							g_iElevatorButton = EntIndexToEntRef(ent);
							HookSingleEntityOutput(ent, "OnUseLocked", OnElevatorLocked);
							HookSingleEntityOutput(ent, "OnPressed", OnElevatorUnlocked);
							g_bIsCustomMap = true;
							break;
						}
					}
				}
			}
		}
		delete kv;
	}

	if (!g_bIsCustomMap)
	{
		int entity = -1;
		if (strcmp(sCurrentMap, "c1m1_hotel") == 0 && (entity = FindByClassTargetName("func_button", "elevator_button")) != -1)
			g_iMapType = C1M1;
		else if (strcmp(sCurrentMap, "c1m4_atrium") == 0 && (entity = FindByClassTargetName("func_button", "button_elev_3rdfloor")) != -1)
			g_iMapType = C1M4;
		else if (strcmp(sCurrentMap, "c3m1_plankcountry") == 0 && (entity = FindByClassTargetName("func_button", "ferry_tram_button")) != -1)
			g_iMapType = C3M1;
		else if (strcmp(sCurrentMap, "c4m2_sugarmill_a") == 0 && (entity = FindByClassTargetName("func_button", "button_inelevator")) != -1)
			g_iMapType = C4M2;
		else if (strcmp(sCurrentMap, "c4m3_sugarmill_b") == 0 && (entity = FindByClassTargetName("func_button", "button_inelevator")) != -1)
			g_iMapType = C4M3;
		else if (strcmp(sCurrentMap, "c5m2_park") == 0 && (entity = FindByClassTargetName("trigger_multiple", "finale_decon_trigger")) != -1)
		{
			g_iMapType = C5M2;
			g_iElevatorButton = EntIndexToEntRef(entity);
			HookSingleEntityOutput(entity, "OnStartTouch", OnElevatorLocked);
			HookSingleEntityOutput(entity, "OnEntireTeamStartTouch", OnElevatorUnlocked);
		}
		else if (strcmp(sCurrentMap, "c6m3_port") == 0 && (entity = FindByClassTargetName("func_button", "generator_elevator_button")) != -1)
			g_iMapType = C6M3;
		else if (strcmp(sCurrentMap, "c7m3_port") == 0 && (entity = FindByClassTargetName("func_button", "bridge_start_button")) != -1)
			g_iMapType = C7M3;
		else if ((strcmp(sCurrentMap, "c8m4_interior") == 0 || strcmp(sCurrentMap, "l4d_hospital04_interior") == 0 || strcmp(sCurrentMap, "l4d_vs_hospital04_interior") == 0) && (entity = FindByClassTargetName("func_button", "elevator_button")) != -1)
			g_iMapType = C8M4;

		if (entity != -1 && g_iMapType != C5M2)
		{
			g_iElevatorButton = EntIndexToEntRef(entity);
			HookSingleEntityOutput(entity, "OnUseLocked", OnElevatorLocked);
			HookSingleEntityOutput(entity, "OnPressed", OnElevatorUnlocked);
		}
	}

	if (g_iElevatorButton != INVALID_ENT_REFERENCE && g_iMapType != C5M2)
	{
		AttachHintToElevator(EntRefToEntIndex(g_iElevatorButton));
	}
}

void AttachHintToElevator(int buttonEnt)
{
	if (buttonEnt <= MaxClients || !IsValidEntity(buttonEnt) || !CanCreateSafeEntity(32))
		return;

	char sTargetName[128];
	GetEntPropString(buttonEnt, Prop_Data, "m_iName", sTargetName, sizeof(sTargetName));

	if (sTargetName[0] == '\0')
	{
		FormatEx(sTargetName, sizeof(sTargetName), "elevator_button_target_%d", buttonEnt);
		DispatchKeyValue(buttonEnt, "targetname", sTargetName);
	}

	int hint = CreateEntityByName("env_instructor_hint");
	if (hint == -1 || !IsValidEntity(hint))
		return;

	char sHintName[128];
	FormatEx(sHintName, sizeof(sHintName), "elevator_hint_%d", buttonEnt);

	DispatchKeyValue(hint, "targetname", sHintName);
	DispatchKeyValue(hint, "hint_target", sTargetName);
	DispatchKeyValue(hint, "hint_icon_onscreen", "use_binding");
	DispatchKeyValue(hint, "hint_icon_offscreen", "icon_interact");
	DispatchKeyValue(hint, "hint_binding", "+use");
	DispatchKeyValue(hint, "hint_caption", "Llamar/Usar Ascensor");
	DispatchKeyValue(hint, "hint_color", "255 255 255");
	DispatchKeyValue(hint, "hint_auto_start", "1");
	DispatchKeyValue(hint, "hint_nooffscreen", "0");
	DispatchKeyValue(hint, "hint_timeout", "0");
	DispatchKeyValue(hint, "hint_static", "1");

	DispatchSpawn(hint);
	AcceptEntityInput(hint, "ShowHint");

	g_iElevatorHint = EntIndexToEntRef(hint);
}

void ClearElevatorHooks()
{
	if (g_iElevatorButton != INVALID_ENT_REFERENCE)
	{
		int entity = EntRefToEntIndex(g_iElevatorButton);
		if (entity > MaxClients && IsValidEntity(entity))
		{
			if (g_iMapType == C5M2)
			{
				UnhookSingleEntityOutput(entity, "OnStartTouch", OnElevatorLocked);
				UnhookSingleEntityOutput(entity, "OnEntireTeamStartTouch", OnElevatorUnlocked);
			}
			else
			{
				UnhookSingleEntityOutput(entity, "OnUseLocked", OnElevatorLocked);
				UnhookSingleEntityOutput(entity, "OnPressed", OnElevatorUnlocked);
			}
		}
		g_iElevatorButton = INVALID_ENT_REFERENCE;
	}

	if (g_iElevatorHint != INVALID_ENT_REFERENCE)
	{
		int hint = EntRefToEntIndex(g_iElevatorHint);
		if (hint > MaxClients && IsValidEntity(hint))
		{
			AcceptEntityInput(hint, "Kill");
		}
		g_iElevatorHint = INVALID_ENT_REFERENCE;
	}
}

public bool TraceFilter_NoPlayers(int entity, int contentsMask, any data)
{
	return (entity > MaxClients);
}

public Action Cmd_SaveElevator(int client, int args)
{
	if (client <= 0 || !IsClientInGame(client))
		return Plugin_Handled;

	float vOrigin[3], vAngles[3];
	GetClientEyePosition(client, vOrigin);
	GetClientEyeAngles(client, vAngles);

	Handle trace = TR_TraceRayFilterEx(vOrigin, vAngles, MASK_SOLID, RayType_Infinite, TraceFilter_NoPlayers, 0);
	bool saved = false;
	int hammerID = -1;

	if (trace != null)
	{
		if (TR_DidHit(trace))
		{
			int entity = TR_GetEntityIndex(trace);
			if (entity > MaxClients && IsValidEntity(entity))
			{
				char sClass[64];
				GetEntityClassname(entity, sClass, sizeof(sClass));

				if (StrContains(sClass, "func_button") != -1 && HasEntProp(entity, Prop_Data, "m_iHammerID"))
				{
					hammerID = GetEntProp(entity, Prop_Data, "m_iHammerID");
					saved = true;
				}
			}
		}
		delete trace;
	}

	if (saved)
	{
		char sPath[PLATFORM_MAX_PATH];
		BuildPath(Path_SM, sPath, sizeof(sPath), ELEVATOR_DATA_FILE);

		KeyValues kv = new KeyValues("Elevators");
		if (FileExists(sPath))
			kv.ImportFromFile(sPath);

		char sMap[64];
		GetCurrentMap(sMap, sizeof(sMap));

		kv.JumpToKey(sMap, true);
		kv.SetNum("hammer_id", hammerID);

		kv.Rewind();
		kv.ExportToFile(sPath);
		delete kv;

		PrintToChat(client, "\x04[Ascensor]\x01 Boton guardado (HammerID: \x03%d\x01). Ahora ve al destino y usa \x03!save_dest", hammerID);
		PrintHintText(client, "BOTON GUARDADO (HammerID: %d)", hammerID);
		EmitSoundToClient(client, "ui/levelup.wav");

		LoadElevatorConfig();
		return Plugin_Handled;
	}

	PrintToChat(client, "\x04[Ascensor]\x01 Debes mirar directamente al \x03boton\x01 del ascensor.");
	PrintHintText(client, "ERROR: Mira directamente un boton.");
	EmitSoundToClient(client, "buttons/button11.wav");
	return Plugin_Handled;
}

public Action Cmd_SaveDest(int client, int args)
{
	if (client <= 0 || !IsClientInGame(client))
		return Plugin_Handled;

	float pos[3];
	GetClientAbsOrigin(client, pos);

	char sPath[PLATFORM_MAX_PATH];
	BuildPath(Path_SM, sPath, sizeof(sPath), ELEVATOR_DATA_FILE);

	KeyValues kv = new KeyValues("Elevators");
	if (FileExists(sPath))
		kv.ImportFromFile(sPath);

	char sMap[64];
	GetCurrentMap(sMap, sizeof(sMap));

	kv.JumpToKey(sMap, true);

	char sPos[64];
	FormatEx(sPos, sizeof(sPos), "%f %f %f", pos[0], pos[1], pos[2]);
	kv.SetString("dest_pos", sPos);

	kv.Rewind();
	kv.ExportToFile(sPath);
	delete kv;

	PrintToChat(client, "\x04[Ascensor]\x01 Destino guardado: \x03%.1f %.1f %.1f", pos[0], pos[1], pos[2]);
	PrintHintText(client, "DESTINO GUARDADO");
	EmitSoundToClient(client, "ui/levelup.wav");

	LoadElevatorConfig();
	return Plugin_Handled;
}

public void Event_RoundReset(Event event, const char[] name, bool dontBroadcast)
{
	KillOrbitParticle();
	StopCountdownTimer();
	g_bLockedButtonPressed = false;
	g_bUnlockedButtonPressed = false;
	for (int i = 1; i <= MaxClients; i++)
	{
		ClearClientElevatorGod(i);
	}
}

public void OnElevatorLocked(const char[] output, int caller, int activator, float delay)
{
	if (!g_Cvar_PluginEnable.BoolValue)
		return;

	if (!g_bLockedButtonPressed && !g_bUnlockedButtonPressed)
	{
		g_bLockedButtonPressed = true;
		g_iTimeLeft = g_Cvar_TeleportTime.IntValue;

		PrintToChatAll("\x04[Ascensor]\x01 Se cerrara en \x03%d\x01 segundos.", g_iTimeLeft);
		PrintHintTextToAll("Tiempo para teletransporte: %d", g_iTimeLeft);

		int btnEnt = EntRefToEntIndex(g_iElevatorButton);
		if (btnEnt > MaxClients && IsValidEntity(btnEnt))
		{
			CreateOrbitParticle(btnEnt);
		}

		StopCountdownTimer();
		g_hTimer = CreateTimer(1.0, Timer_CountDown, _, TIMER_REPEAT | TIMER_FLAG_NO_MAPCHANGE);
	}
}

public void OnElevatorUnlocked(const char[] output, int caller, int activator, float delay)
{
	if (!g_Cvar_PluginEnable.BoolValue)
		return;
	g_bUnlockedButtonPressed = true;
}

public Action Timer_CountDown(Handle timer)
{
	g_iTimeLeft--;

	if (g_bUnlockedButtonPressed || !g_bLockedButtonPressed)
	{
		KillOrbitParticle();
		g_hTimer = null;
		return Plugin_Stop;
	}

	if (g_iTimeLeft <= 0)
	{
		KillOrbitParticle();
		Release_HeldSurvivors();
		ReviveHangedSurvivors();
		Activate_ElevatorTeleport();
		g_hTimer = null;
		return Plugin_Stop;
	}

	if (g_Cvar_FastTrigger.BoolValue && g_iTimeLeft > 3 && AreAllSurvivorsNearElevator())
	{
		g_iTimeLeft = 3;
		PrintToChatAll("\x04[Ascensor]\x01 Todos estan cerca del ascensor. Teletransporte en \x033s\x01.");
	}

	if (g_iTimeLeft <= 5 && g_iTimeLeft > 0)
	{
		EmitSoundToAll("buttons/button11.wav");
	}

	PrintHintTextToAll("Tiempo para teletransporte: %d", g_iTimeLeft);
	return Plugin_Continue;
}

bool AreAllSurvivorsNearElevator()
{
	int btn = EntRefToEntIndex(g_iElevatorButton);
	if (btn <= MaxClients || !IsValidEntity(btn))
		return false;

	float btnPos[3];
	GetEntityCenterPos(btn, btnPos);

	int checked = 0;
	for (int i = 1; i <= MaxClients; i++)
	{
		if (!IsClientInGame(i) || GetClientTeam(i) != 2 || !IsPlayerAlive(i))
			continue;
		if (!g_Cvar_IncludeBots.BoolValue && IsFakeClient(i))
			continue;

		checked++;
		float pos[3];
		GetClientAbsOrigin(i, pos);
		if (GetVectorDistance(pos, btnPos) > 260.0)
			return false;
	}
	return (checked > 0);
}

public Action Cmd_ForceTeleportNow(int client, int args)
{
	if (!g_Cvar_PluginEnable.BoolValue)
	{
		ReplyToCommand(client, "[Ascensor] El plugin esta desactivado.");
		return Plugin_Handled;
	}

	StopCountdownTimer();
	KillOrbitParticle();
	Release_HeldSurvivors();
	ReviveHangedSurvivors();
	Activate_ElevatorTeleport();
	PrintToChatAll("\x04[Ascensor]\x01 Teletransporte forzado por un administrador.");
	return Plugin_Handled;
}

public Action Cmd_DeleteElevator(int client, int args)
{
	char mapName[64], sPath[PLATFORM_MAX_PATH];
	GetCurrentMap(mapName, sizeof(mapName));
	BuildPath(Path_SM, sPath, sizeof(sPath), ELEVATOR_DATA_FILE);

	if (!FileExists(sPath))
	{
		ReplyToCommand(client, "[Ascensor] No existe archivo de configuracion custom.");
		return Plugin_Handled;
	}

	KeyValues kv = new KeyValues("Elevators");
	if (!kv.ImportFromFile(sPath) || !kv.JumpToKey(mapName, false))
	{
		delete kv;
		ReplyToCommand(client, "[Ascensor] No hay configuracion custom guardada para %s.", mapName);
		return Plugin_Handled;
	}

	kv.DeleteThis();
	kv.Rewind();
	kv.ExportToFile(sPath);
	delete kv;

	g_bIsCustomMap = false;
	ClearElevatorHooks();
	LoadElevatorConfig();
	ReplyToCommand(client, "[Ascensor] Configuracion custom eliminada para %s.", mapName);
	return Plugin_Handled;
}

void Activate_ElevatorTeleport()
{
	float vPos[3];
	int btnEnt = EntRefToEntIndex(g_iElevatorButton);

	if (g_bIsCustomMap)
	{
		vPos = g_vCustomTeleportPos;
		if (btnEnt > MaxClients && IsValidEntity(btnEnt))
		{
			AcceptEntityInput(btnEnt, "unlock");
			AcceptEntityInput(btnEnt, "use");
		}
	}
	else
	{
		switch (g_iMapType)
		{
			case C1M1: { vPos = { 2171.0, 5810.0, 2529.0 }; }
			case C1M4: { vPos = { -4039.0, -3402.0, 598.0 }; }
			case C3M1: { vPos = { -5246.0, 6060.0, 50.0 }; }
			case C4M2: { vPos = { -1475.0, -9558.0, 660.0 }; }
			case C4M3: { vPos = { -1479.0, -9558.0, 175.0 }; }
			case C5M2:
			{
				int entity = FindByClassTargetName("prop_door_rotating", "finale_cleanse_entrance_door");
				if (entity != -1) AcceptEntityInput(entity, "close");

				entity = FindByClassTargetName("prop_door_rotating", "finale_cleanse_exit_door");
				if (entity != -1)
				{
					AcceptEntityInput(entity, "unlock");
					AcceptEntityInput(entity, "use");
				}
				vPos = { -9667.0, -5970.0, -170.0 };
			}
			case C6M3: { vPos = { -744.0, -575.0, 360.0 }; }
			case C7M3: { vPos = { 0.0, -1730.0, 355.0 }; }
			case C8M4: { vPos = { 13427.0, 15225.0, 475.0 }; }
			default: { return; }
		}

		if (g_iMapType != C5M2 && btnEnt > MaxClients && IsValidEntity(btnEnt))
		{
			if (g_iMapType != C7M3)
				AcceptEntityInput(btnEnt, "unlock");
			AcceptEntityInput(btnEnt, "use");
		}
	}

	int survivorCount = 0;
	float godTime = g_Cvar_GodTime.FloatValue;
	for (int i = 1; i <= MaxClients; i++)
	{
		if (IsClientInGame(i) && GetClientTeam(i) == 2 && IsPlayerAlive(i))
		{
			if (!g_Cvar_IncludeBots.BoolValue && IsFakeClient(i))
				continue;

			float tpPos[3];
			tpPos[0] = vPos[0] + Cosine(float(survivorCount) * 90.0) * 35.0;
			tpPos[1] = vPos[1] + Sine(float(survivorCount) * 90.0) * 35.0;
			tpPos[2] = vPos[2];

			TeleportEntity(i, tpPos, NULL_VECTOR, NULL_VECTOR);
			CreateTeleportParticle(tpPos);

			if (godTime > 0.0)
			{
				SetEntProp(i, Prop_Data, "m_takedamage", 0);
				g_bGodActive[i] = true;
				CreateTimer(godTime, Timer_RestoreElevatorGod, GetClientUserId(i), TIMER_FLAG_NO_MAPCHANGE);
			}

			survivorCount++;
		}
	}
}

public Action Timer_RestoreElevatorGod(Handle timer, int userid)
{
	int client = GetClientOfUserId(userid);
	if (client > 0 && client <= MaxClients)
	{
		ClearClientElevatorGod(client);
	}
	return Plugin_Stop;
}

void Release_HeldSurvivors()
{
	for (int i = 1; i <= MaxClients; i++)
	{
		if (IsRescueClientValid(i) && GetClientTeam(i) == 3)
		{
			bool isHolding = false;

			if (GetEntProp(i, Prop_Send, "m_pummelVictim") > 0) isHolding = true;
			else if (GetEntProp(i, Prop_Send, "m_tongueVictim") > 0) isHolding = true;
			else if (GetEntProp(i, Prop_Send, "m_pounceVictim") > 0) isHolding = true;
			else if (GetEntProp(i, Prop_Send, "m_carryVictim") > 0) isHolding = true;
			else if (GetEntProp(i, Prop_Send, "m_jockeyVictim") > 0) isHolding = true;

			if (isHolding)
				ForcePlayerSuicide(i);
		}
	}
}

void ReviveHangedSurvivors()
{
	for (int i = 1; i <= MaxClients; i++)
	{
		if (IsRescueClientValid(i) && GetClientTeam(i) == 2)
		{
			bool isHanging = (HasEntProp(i, Prop_Send, "m_isHangingFromLedge") && GetEntProp(i, Prop_Send, "m_isHangingFromLedge", 1) != 0);
			if (isHanging || (g_Cvar_ReviveIncap.BoolValue && L4D_IsPlayerIncapacitated(i)))
			{
				L4D_ReviveSurvivor(i);
			}
		}
	}
}

bool IsRescueClientValid(int client)
{
	return (g_Cvar_RescueClient.BoolValue && client > 0 && client <= MaxClients && IsClientInGame(client) && IsPlayerAlive(client));
}

int FindByClassTargetName(const char[] sClass, const char[] sTarget)
{
	char sName[64];
	int entity = -1;
	while ((entity = FindEntityByClassname(entity, sClass)) != -1)
	{
		GetEntPropString(entity, Prop_Data, "m_iName", sName, sizeof(sName));
		if (strcmp(sTarget, sName) == 0)
			return entity;
	}
	return -1;
}

// -------------------------------------------------------------
// FUNCIONES DE PARTICULA ORBITAL (Boton)
// -------------------------------------------------------------

void CreateOrbitParticle(int buttonEnt)
{
	if (buttonEnt <= MaxClients || !IsValidEntity(buttonEnt) || !CanCreateSafeEntity(32))
		return;

	KillOrbitParticle();

	float startPos[3];
	GetEntityCenterPos(buttonEnt, startPos);

	int particle = CreateEntityByName("info_particle_system");
	if (particle == -1 || !IsValidEntity(particle))
		return;

	DispatchKeyValue(particle, "effect_name", "st_elmos_fire");
	DispatchKeyValue(particle, "start_active", "1");
	TeleportEntity(particle, startPos, NULL_VECTOR, NULL_VECTOR);
	DispatchSpawn(particle);
	ActivateEntity(particle);

	g_iOrbitParticle = EntIndexToEntRef(particle);
	g_fOrbitAngle = 0.0;

	g_hOrbitTimer = CreateTimer(0.1, Timer_OrbitParticle, _, TIMER_REPEAT | TIMER_FLAG_NO_MAPCHANGE);
}

public Action Timer_OrbitParticle(Handle timer)
{
	int particle = EntRefToEntIndex(g_iOrbitParticle);
	int button = EntRefToEntIndex(g_iElevatorButton);

	if (particle <= MaxClients || !IsValidEntity(particle) || button <= MaxClients || !IsValidEntity(button))
	{
		g_hOrbitTimer = null;
		g_iOrbitParticle = INVALID_ENT_REFERENCE;
		return Plugin_Stop;
	}

	float origin[3];
	GetEntityCenterPos(button, origin);

	g_fOrbitAngle += 15.0;
	if (g_fOrbitAngle >= 360.0)
		g_fOrbitAngle -= 360.0;

	float rad = DegToRad(g_fOrbitAngle);
	float radius = 35.0;

	origin[0] += Cosine(rad) * radius;
	origin[1] += Sine(rad) * radius;
	origin[2] += 15.0 + (Sine(rad * 2.0) * 10.0);

	TeleportEntity(particle, origin, NULL_VECTOR, NULL_VECTOR);
	return Plugin_Continue;
}

void KillOrbitParticle()
{
	if (g_hOrbitTimer != null)
	{
		delete g_hOrbitTimer;
		g_hOrbitTimer = null;
	}

	int particle = EntRefToEntIndex(g_iOrbitParticle);
	if (particle > MaxClients && IsValidEntity(particle))
	{
		AcceptEntityInput(particle, "KillHierarchy");
	}
	g_iOrbitParticle = INVALID_ENT_REFERENCE;
}

// -------------------------------------------------------------
// FUNCIONES DE PARTICULA DE TELETRANSPORTE (Llegada)
// -------------------------------------------------------------

void CreateTeleportParticle(float pos[3])
{
	if (!CanCreateSafeEntity(32))
		return;

	int particle = CreateEntityByName("info_particle_system");
	if (particle == -1 || !IsValidEntity(particle))
		return;

	DispatchKeyValue(particle, "effect_name", "st_elmos_fire");
	DispatchKeyValue(particle, "start_active", "1");

	TeleportEntity(particle, pos, NULL_VECTOR, NULL_VECTOR);
	DispatchSpawn(particle);
	ActivateEntity(particle);

	SetVariantString("OnUser1 !self:Kill::1.5:-1");
	AcceptEntityInput(particle, "AddOutput");
	AcceptEntityInput(particle, "FireUser1");
}
