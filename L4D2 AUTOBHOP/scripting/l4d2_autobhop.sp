#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <sdktools>
#include <clientprefs>

#define PLUGIN_VERSION "3.1.0"
#define TEAM_SURVIVOR 2
#define TEAM_INFECTED 3
#define ZC_TANK 8

ConVar g_cvEnable;
ConVar g_cvAllowAll;
ConVar g_cvSpeedBoost;
ConVar g_cvMaxSpeed;
ConVar g_cvJumpCooldown;
ConVar g_cvPersistRound;
ConVar g_cvJumpSound;

ConVar g_cvHudEnable;
ConVar g_cvTrailEnable;
ConVar g_cvTrailMinSpeed;
ConVar g_cvAirStrafe;
ConVar g_cvAirStrafeRate;
ConVar g_cvTeamMode;
ConVar g_cvAllowTank;
ConVar g_cvMinHealth;
ConVar g_cvAdrenalineOnly;

Cookie g_hCookieEnabled = null;
Cookie g_hCookieHud = null;
Cookie g_hCookieTrail = null;
Cookie g_hCookieSound = null;

bool g_bLateLoad = false;
bool g_bBhopEnabled[MAXPLAYERS + 1];
bool g_bAdminGranted[MAXPLAYERS + 1];
bool g_bPrefHud[MAXPLAYERS + 1];
bool g_bPrefTrail[MAXPLAYERS + 1];
bool g_bPrefSound[MAXPLAYERS + 1];

bool g_bPendingBoost[MAXPLAYERS + 1];
float g_flLastJump[MAXPLAYERS + 1];
float g_flGroundSince[MAXPLAYERS + 1];
float g_flLastHudUpdate[MAXPLAYERS + 1];
float g_flLastTrailEmit[MAXPLAYERS + 1];

int g_iJumpStreak[MAXPLAYERS + 1];
int g_iBestStreak[MAXPLAYERS + 1];
float g_flBestSpeed[MAXPLAYERS + 1];

int g_iTrailSprite = -1;

public Plugin myinfo =
{
	name = "L4D2 AutoBhop",
	author = "Shadow L4d2",
	description = "AutoBhop direccional con velocimetro HUD, estela, air-strafe, reglas por equipo, cookies y menu.",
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

	g_bLateLoad = late;
	return APLRes_Success;
}

void InitMapResources()
{
	PrecacheSound("ambient/machines/teleport5.wav", true);
	g_iTrailSprite = PrecacheModel("materials/sprites/laserbeam.vmt", true);
}

public void OnPluginStart()
{
	CreateConVar("sm_bhop_version", PLUGIN_VERSION, "Version de L4D2 AutoBhop", FCVAR_NOTIFY | FCVAR_DONTRECORD);

	g_cvEnable = CreateConVar("sm_bhop_enable", "1", "Activar o desactivar el plugin (0/1).", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_cvAllowAll = CreateConVar("sm_bhop_allow_all", "0", "Permitir a todos los jugadores usar Bhop (0 = Host/Admin, 1 = Todos).", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_cvSpeedBoost = CreateConVar("sm_bhop_speed", "20.0", "Velocidad anadida en cada salto.", FCVAR_NOTIFY, true, 0.0, true, 250.0);
	g_cvMaxSpeed = CreateConVar("sm_bhop_maxspeed", "500.0", "Limite maximo de velocidad.", FCVAR_NOTIFY, true, 100.0, true, 1200.0);
	g_cvJumpCooldown = CreateConVar("sm_bhop_cooldown", "0.20", "Tiempo minimo entre impulsos de Bhop en segundos.", FCVAR_NOTIFY, true, 0.05, true, 2.0);
	g_cvPersistRound = CreateConVar("sm_bhop_persist", "1", "Mantener el AutoBhop activado entre rondas, mapas y respawns (0/1).", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_cvJumpSound = CreateConVar("sm_bhop_sound", "1", "Reproducir sonido al recibir impulso de Bhop (0/1).", FCVAR_NOTIFY, true, 0.0, true, 1.0);

	g_cvHudEnable = CreateConVar("sm_bhop_hud_enable", "1", "Permitir el velocimetro HUD y racha de saltos (0/1).", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_cvTrailEnable = CreateConVar("sm_bhop_trail_enable", "1", "Permitir la estela luminosa segun velocidad (0/1).", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_cvTrailMinSpeed = CreateConVar("sm_bhop_trail_minspeed", "310.0", "Velocidad minima (u/s) para dibujar estela visual.", FCVAR_NOTIFY, true, 150.0, true, 1000.0);
	g_cvAirStrafe = CreateConVar("sm_bhop_airstrafe", "1", "Activar asistencia suave de direccion en el aire (0/1).", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_cvAirStrafeRate = CreateConVar("sm_bhop_airstrafe_rate", "0.08", "Fuerza de giro en air-strafe.", FCVAR_NOTIFY, true, 0.01, true, 0.50);
	g_cvTeamMode = CreateConVar("sm_bhop_team", "0", "Equipos permitidos (0 = Todos, 1 = Solo Supervivientes, 2 = Solo Infectados).", FCVAR_NOTIFY, true, 0.0, true, 2.0);
	g_cvAllowTank = CreateConVar("sm_bhop_tank", "1", "Permitir AutoBhop al Tank (0/1).", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_cvMinHealth = CreateConVar("sm_bhop_min_hp", "0", "Vida minima en Supervivientes para recibir aceleracion (0 = sin limite).", FCVAR_NOTIFY, true, 0.0, true, 100.0);
	g_cvAdrenalineOnly = CreateConVar("sm_bhop_adrenaline_only", "0", "Exigir efecto de adrenalina en Supervivientes para acelerar (0/1).", FCVAR_NOTIFY, true, 0.0, true, 1.0);

	HookConVarChange(g_cvAllowAll, OnAllowAllChanged);

	g_hCookieEnabled = RegClientCookie("sm_bhop_pref_enabled", "Preferencia AutoBhop activo", CookieAccess_Public);
	g_hCookieHud = RegClientCookie("sm_bhop_pref_hud", "Preferencia Velocimetro HUD AutoBhop", CookieAccess_Public);
	g_hCookieTrail = RegClientCookie("sm_bhop_pref_trail", "Preferencia Estela visual AutoBhop", CookieAccess_Public);
	g_hCookieSound = RegClientCookie("sm_bhop_pref_sound", "Preferencia Sonido AutoBhop", CookieAccess_Public);

	AutoExecConfig(true, "l4d2_autobhop");

	RegConsoleCmd("sm_bhp", Cmd_ToggleBhop, "Activa o desactiva el AutoBhop.");
	RegConsoleCmd("sm_bhop", Cmd_ToggleBhop, "Activa o desactiva el AutoBhop.");
	RegConsoleCmd("sm_bhopmenu", Cmd_BhopMenu, "Abre el menu de configuracion de AutoBhop.");
	RegConsoleCmd("sm_bhophud", Cmd_ToggleHud, "Activa o desactiva el velocimetro HUD de Bhop.");
	RegAdminCmd("sm_givebhop", Cmd_GiveBhop, ADMFLAG_GENERIC, "Otorga o revoca AutoBhop a un jugador o grupo.");

	HookEvent("player_death", Event_ResetClientBhop, EventHookMode_Post);
	HookEvent("player_team", Event_ResetClientBhop, EventHookMode_Post);
	HookEvent("round_start", Event_ResetAllBhop, EventHookMode_PostNoCopy);
	HookEvent("round_end", Event_ResetAllBhop, EventHookMode_PostNoCopy);

	LoadTranslations("common.phrases");
	ResetAllBhopStates(true);

	if (g_bLateLoad)
	{
		InitMapResources();
	}

	for (int i = 1; i <= MaxClients; i++)
	{
		if (IsClientInGame(i) && !IsFakeClient(i) && AreClientCookiesCached(i))
		{
			OnClientCookiesCached(i);
		}
	}
}

public void OnMapStart()
{
	InitMapResources();
}

public void OnConfigsExecuted()
{
	ResetAllBhopStates(!g_cvPersistRound.BoolValue);
}

public void OnMapEnd()
{
	ResetAllBhopStates(!g_cvPersistRound.BoolValue);
}

public void OnPluginEnd()
{
	ResetAllBhopStates(true);
}

public void OnClientConnected(int client)
{
	if (client <= 0 || client > MaxClients)
		return;

	g_bAdminGranted[client] = false;
	InitDefaultPrefs(client);
	g_iBestStreak[client] = 0;
	g_flBestSpeed[client] = 0.0;
	ResetClientBhopState(client, true);
}

public void OnClientPutInServer(int client)
{
	ResetClientBhopState(client, !g_cvPersistRound.BoolValue);
}

public void OnClientCookiesCached(int client)
{
	if (client <= 0 || client > MaxClients || !IsClientInGame(client) || IsFakeClient(client))
		return;

	g_bPrefHud[client] = LoadBoolCookie(client, g_hCookieHud, true);
	g_bPrefTrail[client] = LoadBoolCookie(client, g_hCookieTrail, true);
	g_bPrefSound[client] = LoadBoolCookie(client, g_hCookieSound, true);

	if (LoadBoolCookie(client, g_hCookieEnabled, false) && CanToggleBhop(client))
	{
		g_bBhopEnabled[client] = true;
	}
}

public void OnClientDisconnect(int client)
{
	if (client <= 0 || client > MaxClients)
		return;

	g_bAdminGranted[client] = false;
	InitDefaultPrefs(client);
	g_iBestStreak[client] = 0;
	g_flBestSpeed[client] = 0.0;
	ResetClientBhopState(client, true);
}

void InitDefaultPrefs(int client)
{
	g_bPrefHud[client] = true;
	g_bPrefTrail[client] = true;
	g_bPrefSound[client] = true;
}

bool LoadBoolCookie(int client, Cookie cookie, bool defaultVal)
{
	if (cookie == null)
		return defaultVal;

	char val[8];
	cookie.Get(client, val, sizeof(val));
	if (val[0] == '\0')
		return defaultVal;

	return (StringToInt(val) != 0);
}

void SaveBoolCookie(int client, Cookie cookie, bool val)
{
	if (cookie != null && AreClientCookiesCached(client))
	{
		cookie.Set(client, val ? "1" : "0");
	}
}

public void OnAllowAllChanged(ConVar convar, const char[] oldValue, const char[] newValue)
{
	if (!convar.BoolValue)
	{
		for (int i = 1; i <= MaxClients; i++)
		{
			if (IsClientInGame(i) && !IsFakeClient(i) && g_bBhopEnabled[i] && !CanToggleBhop(i))
			{
				ResetClientBhopState(i, true);
				PrintToChat(i, "\x04[Bhop]\x01 El acceso publico al AutoBhop fue desactivado por un administrador.");
			}
		}
	}
}

void ResetClientBhopState(int client, bool fullReset)
{
	if (client <= 0 || client > MaxClients)
		return;

	if (fullReset)
	{
		g_bBhopEnabled[client] = false;
	}

	g_bPendingBoost[client] = false;
	g_flLastJump[client] = 0.0;
	g_flGroundSince[client] = 0.0;
	g_flLastHudUpdate[client] = 0.0;
	g_flLastTrailEmit[client] = 0.0;
	g_iJumpStreak[client] = 0;
}

void ResetAllBhopStates(bool fullReset)
{
	for (int i = 1; i <= MaxClients; i++)
	{
		ResetClientBhopState(i, fullReset);
	}
}

public void Event_ResetClientBhop(Event event, const char[] name, bool dontBroadcast)
{
	int client = GetClientOfUserId(event.GetInt("userid"));
	ResetClientBhopState(client, !g_cvPersistRound.BoolValue);
}

public void Event_ResetAllBhop(Event event, const char[] name, bool dontBroadcast)
{
	ResetAllBhopStates(!g_cvPersistRound.BoolValue);
}

bool CanToggleBhop(int client)
{
	if (g_cvAllowAll.BoolValue || g_bAdminGranted[client])
		return true;

	if (IsListenServerHost(client))
		return true;

	return CheckCommandAccess(client, "sm_bhop", ADMFLAG_GENERIC, false);
}

bool IsPinnedBySpecial(int client)
{
	static const char sPinProps[][] =
	{
		"m_tongueOwner",
		"m_pounceAttacker",
		"m_jockeyAttacker",
		"m_pummelAttacker",
		"m_carryAttacker"
	};

	for (int i = 0; i < sizeof(sPinProps); i++)
	{
		if (HasEntProp(client, Prop_Send, sPinProps[i]) && GetEntPropEnt(client, Prop_Send, sPinProps[i]) > 0)
			return true;
	}

	return false;
}

bool CanUseBhopNow(int client)
{
	int team = GetClientTeam(client);
	if (team != TEAM_SURVIVOR && team != TEAM_INFECTED)
		return false;

	int teamMode = g_cvTeamMode.IntValue;
	if (teamMode == 1 && team != TEAM_SURVIVOR)
		return false;
	if (teamMode == 2 && team != TEAM_INFECTED)
		return false;

	if (team == TEAM_INFECTED)
	{
		if (HasEntProp(client, Prop_Send, "m_isGhost") && GetEntProp(client, Prop_Send, "m_isGhost", 1) != 0)
			return false;

		if (!g_cvAllowTank.BoolValue && HasEntProp(client, Prop_Send, "m_zombieClass") && GetEntProp(client, Prop_Send, "m_zombieClass") == ZC_TANK)
			return false;
	}
	else
	{
		if (HasEntProp(client, Prop_Send, "m_isIncapacitated") && GetEntProp(client, Prop_Send, "m_isIncapacitated", 1) != 0)
			return false;
		if (HasEntProp(client, Prop_Send, "m_isHangingFromLedge") && GetEntProp(client, Prop_Send, "m_isHangingFromLedge", 1) != 0)
			return false;
		if (IsPinnedBySpecial(client))
			return false;
	}

	return true;
}

bool HasBoostEligibility(int client)
{
	if (GetClientTeam(client) != TEAM_SURVIVOR)
		return true;

	int minHp = g_cvMinHealth.IntValue;
	if (minHp > 0 && GetClientHealth(client) < minHp)
		return false;

	if (g_cvAdrenalineOnly.BoolValue)
	{
		if (!HasEntProp(client, Prop_Send, "m_bAdrenalineActive") || GetEntProp(client, Prop_Send, "m_bAdrenalineActive") == 0)
			return false;
	}

	return true;
}

// =========================================================================
// Comandos y Menu Interactivo (!bhop, !bhopmenu, !bhophud, !givebhop)
// =========================================================================

public Action Cmd_ToggleBhop(int client, int args)
{
	if (client <= 0 || client > MaxClients || !IsClientInGame(client) || IsFakeClient(client))
		return Plugin_Handled;

	if (!g_cvEnable.BoolValue)
	{
		PrintToChat(client, "\x04[Bhop]\x01 El AutoBhop esta desactivado en el servidor.");
		return Plugin_Handled;
	}

	if (!CanToggleBhop(client))
	{
		PrintToChat(client, "\x04[Bhop]\x01 No tienes permiso para activar el AutoBhop.");
		return Plugin_Handled;
	}

	SetClientBhopEnabled(client, !g_bBhopEnabled[client], true);
	return Plugin_Handled;
}

void SetClientBhopEnabled(int client, bool enable, bool saveCookie)
{
	g_bBhopEnabled[client] = enable;
	g_bPendingBoost[client] = false;
	g_flLastJump[client] = 0.0;
	g_iJumpStreak[client] = 0;

	if (saveCookie)
	{
		SaveBoolCookie(client, g_hCookieEnabled, enable);
	}

	if (enable)
	{
		PrintHintText(client, "AUTO-BHOP: ACTIVADO\nManten ESPACIO para saltar. Menu: !bhopmenu");
		PrintToChat(client, "\x04[Bhop]\x01 Has \x03ACTIVADO\x01 el auto-salto. Usa \x04!bhopmenu\x01 para opciones.");
	}
	else
	{
		PrintHintText(client, "AUTO-BHOP: DESACTIVADO");
		PrintToChat(client, "\x04[Bhop]\x01 Has \x03DESACTIVADO\x01 el auto-salto.");
	}
}

public Action Cmd_ToggleHud(int client, int args)
{
	if (client <= 0 || client > MaxClients || !IsClientInGame(client) || IsFakeClient(client))
		return Plugin_Handled;

	g_bPrefHud[client] = !g_bPrefHud[client];
	SaveBoolCookie(client, g_hCookieHud, g_bPrefHud[client]);
	PrintToChat(client, "\x04[Bhop]\x01 Velocimetro HUD: \x03%s\x01.", g_bPrefHud[client] ? "ACTIVADO" : "DESACTIVADO");
	return Plugin_Handled;
}

public Action Cmd_BhopMenu(int client, int args)
{
	if (client <= 0 || client > MaxClients || !IsClientInGame(client) || IsFakeClient(client))
		return Plugin_Handled;

	ShowBhopMenu(client);
	return Plugin_Handled;
}

void ShowBhopMenu(int client)
{
	Menu menu = new Menu(MenuHandler_Bhop);
	menu.SetTitle("AutoBhop L4D2 - Menu\nRecord: %.0f u/s | Mejor Racha: %d", g_flBestSpeed[client], g_iBestStreak[client]);

	char line[64];
	FormatEx(line, sizeof(line), "Auto-Bhop: %s", g_bBhopEnabled[client] ? "[SI]" : "[NO]");
	menu.AddItem("toggle", line, CanToggleBhop(client) ? ITEMDRAW_DEFAULT : ITEMDRAW_DISABLED);

	FormatEx(line, sizeof(line), "Velocimetro HUD: %s", g_bPrefHud[client] ? "[SI]" : "[NO]");
	menu.AddItem("hud", line);

	FormatEx(line, sizeof(line), "Estela de velocidad: %s", g_bPrefTrail[client] ? "[SI]" : "[NO]");
	menu.AddItem("trail", line);

	FormatEx(line, sizeof(line), "Sonido de impulso: %s", g_bPrefSound[client] ? "[SI]" : "[NO]");
	menu.AddItem("sound", line);

	menu.ExitButton = true;
	menu.Display(client, 20);
}

public int MenuHandler_Bhop(Menu menu, MenuAction action, int client, int item)
{
	if (action == MenuAction_End)
	{
		delete menu;
		return 0;
	}

	if (action != MenuAction_Select || client <= 0 || client > MaxClients || !IsClientInGame(client))
		return 0;

	char key[16];
	menu.GetItem(item, key, sizeof(key));

	if (StrEqual(key, "toggle"))
	{
		if (g_cvEnable.BoolValue && CanToggleBhop(client))
		{
			SetClientBhopEnabled(client, !g_bBhopEnabled[client], true);
		}
		else
		{
			PrintToChat(client, "\x04[Bhop]\x01 No disponible o sin permisos.");
		}
	}
	else if (StrEqual(key, "hud"))
	{
		g_bPrefHud[client] = !g_bPrefHud[client];
		SaveBoolCookie(client, g_hCookieHud, g_bPrefHud[client]);
	}
	else if (StrEqual(key, "trail"))
	{
		g_bPrefTrail[client] = !g_bPrefTrail[client];
		SaveBoolCookie(client, g_hCookieTrail, g_bPrefTrail[client]);
	}
	else if (StrEqual(key, "sound"))
	{
		g_bPrefSound[client] = !g_bPrefSound[client];
		SaveBoolCookie(client, g_hCookieSound, g_bPrefSound[client]);
	}

	ShowBhopMenu(client);
	return 0;
}

public Action Cmd_GiveBhop(int client, int args)
{
	if (args < 1)
	{
		ReplyToCommand(client, "[Bhop] Uso: sm_givebhop <jugador/@all/@survivors> [1/0]");
		return Plugin_Handled;
	}

	char targetArg[64], stateArg[8];
	GetCmdArg(1, targetArg, sizeof(targetArg));

	bool hasExplicitState = (args >= 2);
	bool explicitVal = false;
	if (hasExplicitState)
	{
		GetCmdArg(2, stateArg, sizeof(stateArg));
		explicitVal = (StringToInt(stateArg) != 0);
	}

	char targetName[MAX_TARGET_LENGTH];
	int targets[MAXPLAYERS + 1];
	bool tnIsMl = false;
	int targetCount = ProcessTargetString(targetArg, client, targets, MaxClients, COMMAND_FILTER_CONNECTED | COMMAND_FILTER_NO_IMMUNITY, targetName, sizeof(targetName), tnIsMl);

	if (targetCount <= 0)
	{
		ReplyToTargetError(client, targetCount);
		return Plugin_Handled;
	}

	for (int i = 0; i < targetCount; i++)
	{
		int t = targets[i];
		if (!IsClientInGame(t) || IsFakeClient(t))
			continue;

		bool newState = hasExplicitState ? explicitVal : !g_bBhopEnabled[t];
		g_bAdminGranted[t] = newState;
		SetClientBhopEnabled(t, newState, false);
	}

	if (client == 0)
		PrintToServer("[Bhop] Cambio el AutoBhop a %s", targetName);
	else
		ShowActivity2(client, "[Bhop] ", "cambio el AutoBhop a %s", targetName);

	return Plugin_Handled;
}

// =========================================================================
// Fisicas de Movimiento, Air-Strafe, Estela y Velocimetro
// =========================================================================

bool ComputeBoostDirection(int client, int buttons, const float velocity[3], float dir[3])
{
	float fmove = 0.0;
	float smove = 0.0;

	if ((buttons & IN_FORWARD) != 0) fmove += 1.0;
	if ((buttons & IN_BACK) != 0) fmove -= 1.0;
	if ((buttons & IN_MOVERIGHT) != 0) smove += 1.0;
	if ((buttons & IN_MOVELEFT) != 0) smove -= 1.0;

	if (fmove != 0.0 || smove != 0.0)
	{
		float eyeAngles[3], fwd[3], right[3];
		GetClientEyeAngles(client, eyeAngles);
		eyeAngles[0] = 0.0;
		eyeAngles[2] = 0.0;

		GetAngleVectors(eyeAngles, fwd, right, NULL_VECTOR);
		dir[0] = fwd[0] * fmove + right[0] * smove;
		dir[1] = fwd[1] * fmove + right[1] * smove;
		dir[2] = 0.0;

		if (GetVectorLength(dir) > 0.001)
		{
			NormalizeVector(dir, dir);
			return true;
		}
	}

	float horizSpeed = SquareRoot(velocity[0] * velocity[0] + velocity[1] * velocity[1]);
	if (horizSpeed > 20.0)
	{
		dir[0] = velocity[0] / horizSpeed;
		dir[1] = velocity[1] / horizSpeed;
		dir[2] = 0.0;
		return true;
	}

	return false;
}

void ApplyAirBhopBoost(int client, int buttons)
{
	if (!HasBoostEligibility(client))
		return;

	float boostAmount = g_cvSpeedBoost.FloatValue;
	float velocity[3];
	GetEntPropVector(client, Prop_Data, "m_vecVelocity", velocity);

	float maxSpeed = g_cvMaxSpeed.FloatValue;
	float horizSpeed = SquareRoot(velocity[0] * velocity[0] + velocity[1] * velocity[1]);

	if (boostAmount > 0.0 && horizSpeed < maxSpeed)
	{
		float dir[3];
		if (ComputeBoostDirection(client, buttons, velocity, dir))
		{
			velocity[0] += dir[0] * boostAmount;
			velocity[1] += dir[1] * boostAmount;

			float newHorizSpeed = SquareRoot(velocity[0] * velocity[0] + velocity[1] * velocity[1]);
			if (newHorizSpeed > maxSpeed)
			{
				float scale = maxSpeed / newHorizSpeed;
				velocity[0] *= scale;
				velocity[1] *= scale;
				newHorizSpeed = maxSpeed;
			}

			TeleportEntity(client, NULL_VECTOR, NULL_VECTOR, velocity);
			horizSpeed = newHorizSpeed;

			if (g_cvJumpSound.BoolValue && g_bPrefSound[client])
			{
				EmitSoundToClient(client, "ambient/machines/teleport5.wav", SOUND_FROM_PLAYER, SNDCHAN_AUTO, SNDLEVEL_NORMAL, SND_NOFLAGS, 0.4);
			}
		}
	}

	g_iJumpStreak[client]++;
	if (g_iJumpStreak[client] > g_iBestStreak[client])
	{
		g_iBestStreak[client] = g_iJumpStreak[client];
	}

	if (horizSpeed > g_flBestSpeed[client])
	{
		g_flBestSpeed[client] = horizSpeed;
	}
}

void ApplyAirStrafeControl(int client, int buttons)
{
	if ((buttons & (IN_MOVELEFT | IN_MOVERIGHT)) == 0)
		return;

	float velocity[3];
	GetEntPropVector(client, Prop_Data, "m_vecVelocity", velocity);

	float horizSpeed = SquareRoot(velocity[0] * velocity[0] + velocity[1] * velocity[1]);
	if (horizSpeed < 180.0)
		return;

	float wishDir[3];
	if (!ComputeBoostDirection(client, buttons, velocity, wishDir))
		return;

	float rate = g_cvAirStrafeRate.FloatValue * (GetTickInterval() * 30.0);
	if (rate > 0.35)
		rate = 0.35;

	float curX = velocity[0] / horizSpeed;
	float curY = velocity[1] / horizSpeed;

	float blendX = curX + (wishDir[0] - curX) * rate;
	float blendY = curY + (wishDir[1] - curY) * rate;
	float blendLen = SquareRoot(blendX * blendX + blendY * blendY);

	if (blendLen > 0.001)
	{
		velocity[0] = (blendX / blendLen) * horizSpeed;
		velocity[1] = (blendY / blendLen) * horizSpeed;
		TeleportEntity(client, NULL_VECTOR, NULL_VECTOR, velocity);
	}
}

void UpdateHudAndTrail(int client, float now, bool onGround)
{
	float velocity[3];
	GetEntPropVector(client, Prop_Data, "m_vecVelocity", velocity);
	float horizSpeed = SquareRoot(velocity[0] * velocity[0] + velocity[1] * velocity[1]);

	if (horizSpeed > g_flBestSpeed[client])
	{
		g_flBestSpeed[client] = horizSpeed;
	}

	if (g_cvHudEnable.BoolValue && g_bPrefHud[client] && (!onGround || g_iJumpStreak[client] > 0) && (now - g_flLastHudUpdate[client]) >= 0.15)
	{
		g_flLastHudUpdate[client] = now;
		PrintHintText(client, "BHOP | Vel: %.0f / %.0f u/s | Racha: %d (Max: %d)", horizSpeed, g_cvMaxSpeed.FloatValue, g_iJumpStreak[client], g_iBestStreak[client]);
	}

	if (g_cvTrailEnable.BoolValue && g_bPrefTrail[client] && !onGround && g_iTrailSprite > 0 && horizSpeed >= g_cvTrailMinSpeed.FloatValue && (now - g_flLastTrailEmit[client]) >= 0.35)
	{
		g_flLastTrailEmit[client] = now;
		float ratio = horizSpeed / g_cvMaxSpeed.FloatValue;

		int color[4];
		if (ratio >= 0.90)
		{
			color[0] = 255; color[1] = 175; color[2] = 0; color[3] = 230;
		}
		else if (ratio >= 0.70)
		{
			color[0] = 50; color[1] = 255; color[2] = 80; color[3] = 210;
		}
		else
		{
			color[0] = 0; color[1] = 210; color[2] = 255; color[3] = 190;
		}

		TE_SetupBeamFollow(client, g_iTrailSprite, 0, 0.38, 3.0, 0.8, 1, color);
		TE_SendToAll();
	}
}

public Action OnPlayerRunCmd(int client, int &buttons, int &impulse, float vel[3], float angles[3], int &weapon)
{
	if (!g_cvEnable.BoolValue || client <= 0 || client > MaxClients || !IsClientInGame(client) || IsFakeClient(client) || !IsPlayerAlive(client))
		return Plugin_Continue;

	if (!g_bBhopEnabled[client])
		return Plugin_Continue;

	if (!CanUseBhopNow(client))
	{
		g_bPendingBoost[client] = false;
		g_iJumpStreak[client] = 0;
		return Plugin_Continue;
	}

	MoveType moveType = GetEntityMoveType(client);
	if (moveType == MOVETYPE_LADDER || moveType == MOVETYPE_NOCLIP)
	{
		g_bPendingBoost[client] = false;
		g_iJumpStreak[client] = 0;
		return Plugin_Continue;
	}

	int waterLevel = 0;
	if (HasEntProp(client, Prop_Send, "m_nWaterLevel"))
		waterLevel = GetEntProp(client, Prop_Send, "m_nWaterLevel");
	else if (HasEntProp(client, Prop_Data, "m_nWaterLevel"))
		waterLevel = GetEntProp(client, Prop_Data, "m_nWaterLevel");

	if (waterLevel >= 2)
	{
		g_bPendingBoost[client] = false;
		g_iJumpStreak[client] = 0;
		return Plugin_Continue;
	}

	int flags = GetEntityFlags(client);
	bool onGround = ((flags & FL_ONGROUND) != 0);
	float now = GetGameTime();

	if (onGround)
	{
		if (g_flGroundSince[client] <= 0.0)
			g_flGroundSince[client] = now;
		else if ((now - g_flGroundSince[client]) > 0.35 && g_iJumpStreak[client] > 0)
			g_iJumpStreak[client] = 0;
	}
	else
	{
		g_flGroundSince[client] = 0.0;
	}

	if (g_bPendingBoost[client])
	{
		g_bPendingBoost[client] = false;
		if (!onGround)
		{
			ApplyAirBhopBoost(client, buttons);
		}
	}

	if (!onGround && g_cvAirStrafe.BoolValue && HasBoostEligibility(client))
	{
		ApplyAirStrafeControl(client, buttons);
	}

	UpdateHudAndTrail(client, now, onGround);

	if ((buttons & IN_JUMP) != 0)
	{
		if (!onGround)
		{
			buttons &= ~IN_JUMP;
			return Plugin_Changed;
		}

		if ((now - g_flLastJump[client]) >= g_cvJumpCooldown.FloatValue)
		{
			g_flLastJump[client] = now;
			g_bPendingBoost[client] = true;
			g_flGroundSince[client] = 0.0;
		}
	}

	return Plugin_Continue;
}

bool IsListenServerHost(int client)
{
	if (IsDedicatedServer())
		return false;

	return (client == 1);
}
