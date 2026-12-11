#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>

#define PLUGIN_VERSION "2.1.0"

ConVar g_hDifficulty;
ConVar g_hAllTalk;
ConVar g_hCommonLimit;
ConVar g_hMegaMobSize;
ConVar g_hIntensityFactor;
ConVar g_hIntensityDecayTime;

ConVar g_hAnnounceEnable;
ConVar g_hOwnerDiffDirector;
ConVar g_hVoteFlag;
ConVar g_hLockdown;
ConVar g_hBlockAllTalk;
ConVar g_hMaxVoteAttempts;
ConVar g_hAlertOwner;
ConVar g_hLogVotes;
ConVar g_hAutoDiff;
ConVar g_hDirectorPreset;

char   g_sLockedDifficulty[32] = "Normal";
char   g_sLogPath[PLATFORM_MAX_PATH];
bool   g_bLateLoad = false;
bool   g_bChangingDifficulty = false;
bool   g_bOwnerSetDifficulty = false;
int    g_iVoteRequiredFlags = 0;
int    g_iChapterWipes = 0;
float  g_fOwnerVoteGraceUntil = 0.0;
Handle g_hOwnerTimer = null;

bool g_bCoOwner[MAXPLAYERS + 1];
int  g_iVoteAttempts[MAXPLAYERS + 1];

public Plugin myinfo =
{
	name        = "[L4D2] Vote Panel",
	author      = "Shadow L4d2",
	description = "Panel completo de Owner, Anti-Kick, Co-Owners, Dificultad Dinamica, Presets de Director y Bloqueo de votos en L4D2.",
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

bool IsValidHumanClient(int client)
{
	return (client > 0 && client <= MaxClients && IsClientInGame(client) && !IsFakeClient(client));
}

public void OnPluginStart()
{
	CreateConVar("l4d_owner_diff_version", PLUGIN_VERSION, "Version del plugin.", FCVAR_NOTIFY | FCVAR_DONTRECORD);

	BuildPath(Path_SM, g_sLogPath, sizeof(g_sLogPath), "logs/vote_panel.log");

	g_hDifficulty = FindConVar("z_difficulty");
	if (g_hDifficulty != null)
	{
		g_hDifficulty.GetString(g_sLockedDifficulty, sizeof(g_sLockedDifficulty));
		g_hDifficulty.AddChangeHook(OnDifficultyChanged);
	}

	g_hAllTalk            = FindConVar("sv_alltalk");
	g_hCommonLimit        = FindConVar("z_common_limit");
	g_hMegaMobSize        = FindConVar("z_mega_mob_size");
	g_hIntensityFactor    = FindConVar("intensity_factor");
	g_hIntensityDecayTime = FindConVar("intensity_decay_time");

	g_hAnnounceEnable    = CreateConVar("l4d_owner_diff_announce", "1", "1 = Muestra anuncio de comandos al Owner cada 45s.", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_hOwnerDiffDirector = CreateConVar("l4d_owner_diff_director", "1", "1 = Ajusta las CVars del Director segun dificultad/preset.", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_hVoteFlag          = CreateConVar("l4d_owner_vote_flag", "", "Flag adicional con permiso de votacion (ej. 'a' o 'g', vacio = solo Owner/Co-Owner).", FCVAR_NOTIFY);
	g_hLockdown          = CreateConVar("l4d_owner_vote_lockdown", "0", "1 = Modo Bloqueo Total (bloquea todas las votaciones incluidas Kick).", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_hBlockAllTalk      = CreateConVar("l4d_owner_block_alltalk", "1", "1 = Bloquea callvote ChangeAllTalk para no-Owners.", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_hMaxVoteAttempts   = CreateConVar("l4d_owner_vote_max_attempts", "3", "Maximo de intentos de callvote por capitulo para jugadores normales (0 = ilimitado).", FCVAR_NOTIFY, true, 0.0, true, 20.0);
	g_hAlertOwner        = CreateConVar("l4d_owner_vote_alert", "1", "1 = Avisa en privado al Owner cuando alguien intenta votar algo bloqueado.", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_hLogVotes          = CreateConVar("l4d_owner_vote_log", "1", "1 = Registra intentos bloqueados y acciones del Owner en logs/vote_panel.log.", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_hAutoDiff          = CreateConVar("l4d_owner_auto_diff", "0", "0 = Off, 1 = Auto-asistencia tras 3 derrotas seguidas, 2 = Escalar por jugadores humanos.", FCVAR_NOTIFY, true, 0.0, true, 2.0);
	g_hDirectorPreset    = CreateConVar("l4d_owner_director_preset", "0", "Preset Director: 0 = Estandar, 1 = Casual, 2 = Pesadilla.", FCVAR_NOTIFY, true, 0.0, true, 2.0);

	g_hVoteFlag.AddChangeHook(OnVoteFlagChanged);
	UpdateVoteFlags();

	AddCommandListener(Listener_CallVote, "callvote");

	HookEvent("mission_lost", Event_MissionLost, EventHookMode_PostNoCopy);
	HookEvent("round_start", Event_RoundStart, EventHookMode_PostNoCopy);

	RegConsoleCmd("sm_panel", Cmd_MainPanel, "Abre el panel completo de control para el Owner.");
	RegConsoleCmd("sm_votepanel", Cmd_MainPanel, "Abre el panel completo de control para el Owner.");
	RegConsoleCmd("sm_dificultad", Cmd_DifficultyMenu, "Abre el menu de dificultad para el Owner.");
	RegConsoleCmd("sm_facil", Cmd_SetEasy, "Cambia la dificultad a Facil (Owner/Consola).");
	RegConsoleCmd("sm_normal", Cmd_SetNormal, "Cambia la dificultad a Normal (Owner/Consola).");
	RegConsoleCmd("sm_avanzado", Cmd_SetHard, "Cambia la dificultad a Avanzado (Owner/Consola).");
	RegConsoleCmd("sm_experto", Cmd_SetExpert, "Cambia la dificultad a Experto (Owner/Consola).");
	RegConsoleCmd("sm_darvoto", Cmd_CoOwnerMenu, "Otorga o quita permiso temporal de Co-Owner a otro jugador.");
	RegConsoleCmd("sm_bloqueovotos", Cmd_ToggleLockdown, "Activa o desactiva el modo Bloqueo Total de votos.");

	AutoExecConfig(true, "l4d2_vote_panel");

	StartOwnerAnnounceTimer();
	ApplyDirectorTuning(g_sLockedDifficulty);

	if (g_bLateLoad)
	{
		g_iChapterWipes = 0;
	}
}

public void OnVoteFlagChanged(ConVar convar, const char[] oldValue, const char[] newValue)
{
	UpdateVoteFlags();
}

void UpdateVoteFlags()
{
	if (g_hVoteFlag == null)
	{
		g_iVoteRequiredFlags = 0;
		return;
	}

	char sFlag[32];
	g_hVoteFlag.GetString(sFlag, sizeof(sFlag));
	TrimString(sFlag);
	g_iVoteRequiredFlags = (sFlag[0] != '\0') ? ReadFlagString(sFlag) : 0;
}

public void OnConfigsExecuted()
{
	if (!g_bOwnerSetDifficulty && g_hDifficulty != null)
	{
		g_hDifficulty.GetString(g_sLockedDifficulty, sizeof(g_sLockedDifficulty));
	}
	ApplyDirectorTuning(g_sLockedDifficulty);
}

void StartOwnerAnnounceTimer()
{
	if (g_hOwnerTimer != null)
	{
		delete g_hOwnerTimer;
		g_hOwnerTimer = null;
	}
	g_hOwnerTimer = CreateTimer(45.0, Timer_AnnounceOwnerCommands, _, TIMER_REPEAT | TIMER_FLAG_NO_MAPCHANGE);
}

public void OnMapStart()
{
	StartOwnerAnnounceTimer();
	ApplyDirectorTuning(g_sLockedDifficulty);
	g_iChapterWipes = 0;
	for (int i = 1; i <= MaxClients; i++)
	{
		g_iVoteAttempts[i] = 0;
	}
}

public void OnMapEnd()
{
	if (g_hOwnerTimer != null)
	{
		delete g_hOwnerTimer;
		g_hOwnerTimer = null;
	}
}

public void OnPluginEnd()
{
	if (g_hOwnerTimer != null)
	{
		delete g_hOwnerTimer;
		g_hOwnerTimer = null;
	}
}

public void OnClientDisconnect(int client)
{
	if (client > 0 && client <= MaxClients)
	{
		g_bCoOwner[client] = false;
		g_iVoteAttempts[client] = 0;
	}
}

public void Event_RoundStart(Event event, const char[] name, bool dontBroadcast)
{
	if (g_hAutoDiff != null && g_hAutoDiff.IntValue == 2)
	{
		EvaluatePlayerCountDifficulty();
	}
}

public void Event_MissionLost(Event event, const char[] name, bool dontBroadcast)
{
	if (g_hAutoDiff == null || g_hAutoDiff.IntValue != 1)
		return;

	g_iChapterWipes++;
	if (g_iChapterWipes >= 3)
	{
		g_iChapterWipes = 0;
		char lowerDiff[32];
		if (GetEasierDifficulty(g_sLockedDifficulty, lowerDiff, sizeof(lowerDiff)))
		{
			char disp[32];
			GetDifficultyDisplayName(lowerDiff, disp, sizeof(disp));
			ForceSetDifficultyInternal(lowerDiff, disp, "Auto-Asistencia (3 derrotas)");
		}
	}
}

bool GetEasierDifficulty(const char[] cur, char[] outCode, int maxlen)
{
	if (StrEqual(cur, "Impossible", false)) { strcopy(outCode, maxlen, "Hard"); return true; }
	if (StrEqual(cur, "Hard", false))       { strcopy(outCode, maxlen, "Normal"); return true; }
	if (StrEqual(cur, "Normal", false))     { strcopy(outCode, maxlen, "Easy"); return true; }
	return false;
}

void EvaluatePlayerCountDifficulty()
{
	int humans = 0;
	for (int i = 1; i <= MaxClients; i++)
	{
		if (IsValidHumanClient(i) && GetClientTeam(i) == 2)
			humans++;
	}
	if (humans == 0)
		return;

	char targetDiff[32];
	if (humans <= 1) strcopy(targetDiff, sizeof(targetDiff), "Easy");
	else if (humans == 2) strcopy(targetDiff, sizeof(targetDiff), "Normal");
	else strcopy(targetDiff, sizeof(targetDiff), "Hard");

	if (!StrEqual(g_sLockedDifficulty, targetDiff, false))
	{
		char disp[32];
		GetDifficultyDisplayName(targetDiff, disp, sizeof(disp));
		ForceSetDifficultyInternal(targetDiff, disp, "Dificultad Dinamica");
	}
}

void ForceSetDifficultyInternal(const char[] diffCode, const char[] displayName, const char[] sourceLabel)
{
	strcopy(g_sLockedDifficulty, sizeof(g_sLockedDifficulty), diffCode);
	if (g_hDifficulty != null)
	{
		g_bChangingDifficulty = true;
		g_hDifficulty.SetString(g_sLockedDifficulty);
		g_bChangingDifficulty = false;
	}
	ApplyDirectorTuning(diffCode);
	PrintToChatAll("\x04[%s]\x01 Dificultad ajustada a \x03%s\x01.", sourceLabel, displayName);
}

bool IsServerOwner(int client)
{
	if (!IsValidHumanClient(client))
		return false;

	if (!IsDedicatedServer() && client == 1)
		return true;

	return CheckCommandAccess(client, "sm_admin", ADMFLAG_ROOT, true);
}

bool HasVotePrivilege(int client)
{
	if (client == 0)
		return true;
	if (IsServerOwner(client))
		return true;
	if (client > 0 && client <= MaxClients && g_bCoOwner[client])
		return true;

	if (g_iVoteRequiredFlags != 0 && IsValidHumanClient(client))
	{
		int flags = GetUserFlagBits(client);
		if ((flags & g_iVoteRequiredFlags) == g_iVoteRequiredFlags)
			return true;
	}
	return false;
}

bool HasOwnerAccess(int client)
{
	if (client == 0)
		return true;

	return (IsServerOwner(client) || (client > 0 && client <= MaxClients && g_bCoOwner[client]));
}

void AlertOwnerAndLog(int offender, const char[] voteType, const char[] reason)
{
	char offenderName[MAX_NAME_LENGTH];
	if (offender > 0 && offender <= MaxClients && IsClientInGame(offender))
	{
		GetClientName(offender, offenderName, sizeof(offenderName));
	}
	else
	{
		strcopy(offenderName, sizeof(offenderName), "Desconocido");
	}

	if (g_hAlertOwner != null && g_hAlertOwner.BoolValue)
	{
		for (int i = 1; i <= MaxClients; i++)
		{
			if (IsServerOwner(i) || (IsClientInGame(i) && g_bCoOwner[i]))
			{
				PrintToChat(i, "\x04[Alerta Voto]\x01 \x03%s\x01 intento votar \x05%s\x01 (%s).", offenderName, voteType, reason);
			}
		}
	}

	if (g_hLogVotes != null && g_hLogVotes.BoolValue)
	{
		LogToFileEx(g_sLogPath, "[Bloqueado] Jugador '%s' intento callvote '%s' (%s).", offenderName, voteType, reason);
	}
}

public Action Listener_CallVote(int client, const char[] command, int argc)
{
	if (argc < 1)
		return Plugin_Continue;

	char voteType[64];
	GetCmdArg(1, voteType, sizeof(voteType));

	bool privileged = HasVotePrivilege(client);

	if (g_hLockdown != null && g_hLockdown.BoolValue && !privileged)
	{
		if (client > 0 && client <= MaxClients && IsClientInGame(client))
		{
			PrintToChat(client, "\x04[Sistema]\x01 El modo \x03Bloqueo Total\x01 esta activo. Todas las votaciones estan deshabilitadas.");
		}
		AlertOwnerAndLog(client, voteType, "Bloqueo Total activo");
		return Plugin_Handled;
	}

	if (StrEqual(voteType, "Kick", false))
	{
		if (argc >= 2)
		{
			char sTargetUid[16];
			GetCmdArg(2, sTargetUid, sizeof(sTargetUid));
			int target = GetClientOfUserId(StringToInt(sTargetUid));
			if (target > 0 && HasVotePrivilege(target))
			{
				if (client > 0 && client <= MaxClients && IsClientInGame(client))
				{
					PrintToChat(client, "\x04[Sistema]\x01 No puedes votar para expulsar al Owner o Co-Owner de la sala.");
				}
				AlertOwnerAndLog(client, "Kick", "Intento expulsar al Owner/Co-Owner");
				return Plugin_Handled;
			}
		}
	}

	bool blockedCategory = (
		StrEqual(voteType, "ChangeDifficulty", false) ||
		StrEqual(voteType, "ChangeMission", false)    ||
		StrEqual(voteType, "ChangeChapter", false)    ||
		StrEqual(voteType, "ReturnToLobby", false)    ||
		StrEqual(voteType, "RestartGame", false)      ||
		(g_hBlockAllTalk != null && g_hBlockAllTalk.BoolValue && StrEqual(voteType, "ChangeAllTalk", false))
	);

	if (blockedCategory && !privileged)
	{
		if (client > 0 && client <= MaxClients && IsClientInGame(client))
		{
			PrintToChat(client, "\x04[Sistema]\x01 Esta votacion esta \x03bloqueada\x01. Solo el creador de la sala o Co-Owners pueden realizarla.");
		}
		AlertOwnerAndLog(client, voteType, "Categoria restringida");
		return Plugin_Handled;
	}

	if (!privileged && client > 0 && client <= MaxClients && g_hMaxVoteAttempts != null && g_hMaxVoteAttempts.IntValue > 0)
	{
		if (g_iVoteAttempts[client] >= g_hMaxVoteAttempts.IntValue)
		{
			if (IsClientInGame(client))
			{
				PrintToChat(client, "\x04[Sistema]\x01 Alcanzaste el limite de votaciones (%d) en este capitulo.", g_hMaxVoteAttempts.IntValue);
			}
			AlertOwnerAndLog(client, voteType, "Limite anti-spam alcanzado");
			return Plugin_Handled;
		}
		g_iVoteAttempts[client]++;
	}

	if (privileged && StrEqual(voteType, "ChangeDifficulty", false))
	{
		g_fOwnerVoteGraceUntil = GetGameTime() + 30.0;
	}

	return Plugin_Continue;
}

public void OnDifficultyChanged(ConVar convar, const char[] oldValue, const char[] newValue)
{
	if (g_bChangingDifficulty)
		return;

	if (GetGameTime() <= g_fOwnerVoteGraceUntil)
	{
		strcopy(g_sLockedDifficulty, sizeof(g_sLockedDifficulty), newValue);
		g_bOwnerSetDifficulty = true;
		ApplyDirectorTuning(newValue);
		return;
	}

	if (!StrEqual(newValue, g_sLockedDifficulty, false))
	{
		g_bChangingDifficulty = true;
		convar.SetString(g_sLockedDifficulty);
		g_bChangingDifficulty = false;
	}
}

void ApplyOwnerDifficulty(int client, const char[] diffCode, const char[] diffDisplayName)
{
	if (!HasOwnerAccess(client))
	{
		if (client > 0 && client <= MaxClients && IsClientInGame(client))
		{
			PrintToChat(client, "\x04[Sistema]\x01 Solo el creador de la partida o Co-Owner puede usar este comando.");
		}
		return;
	}

	if (StrEqual(g_sLockedDifficulty, diffCode, false))
	{
		ReplyToCommand(client, "[Sistema] La dificultad ya esta configurada en %s.", diffDisplayName);
		return;
	}

	g_bOwnerSetDifficulty = true;
	strcopy(g_sLockedDifficulty, sizeof(g_sLockedDifficulty), diffCode);

	if (g_hDifficulty != null)
	{
		g_bChangingDifficulty = true;
		g_hDifficulty.SetString(g_sLockedDifficulty);
		g_bChangingDifficulty = false;
	}

	ApplyDirectorTuning(diffCode);

	if (client == 0)
	{
		PrintToChatAll("\x04[Consola]\x01 El servidor cambio la dificultad a \x03%s\x01.", diffDisplayName);
	}
	else
	{
		PrintToChatAll("\x04[Owner]\x01 %N cambio la dificultad a \x03%s\x01.", client, diffDisplayName);
	}

	if (g_hLogVotes != null && g_hLogVotes.BoolValue)
	{
		LogToFileEx(g_sLogPath, "[Dificultad] Cambiada a '%s' por '%s'.", diffCode, (client == 0) ? "Consola" : "Owner/Co-Owner");
	}
}

void ApplyDirectorTuning(const char[] diffCode)
{
	if (g_hOwnerDiffDirector == null || !g_hOwnerDiffDirector.BoolValue)
		return;

	float intensityFactor;
	float decayTime;

	if (StrEqual(diffCode, "Easy", false))
	{
		intensityFactor = 0.15;
		decayTime = 45.0;
	}
	else if (StrEqual(diffCode, "Normal", false))
	{
		intensityFactor = 0.25;
		decayTime = 30.0;
	}
	else if (StrEqual(diffCode, "Hard", false))
	{
		intensityFactor = 0.35;
		decayTime = 20.0;
	}
	else if (StrEqual(diffCode, "Impossible", false))
	{
		intensityFactor = 0.50;
		decayTime = 15.0;
	}
	else
	{
		return;
	}

	int preset = (g_hDirectorPreset != null) ? g_hDirectorPreset.IntValue : 0;
	int commonLimit = 30;
	int megaMob = 50;

	if (preset == 1)
	{
		intensityFactor *= 0.75;
		decayTime += 10.0;
		commonLimit = 20;
		megaMob = 35;
	}
	else if (preset == 2)
	{
		intensityFactor = (intensityFactor * 1.4 > 0.85) ? 0.85 : (intensityFactor * 1.4);
		decayTime = (decayTime * 0.65 < 8.0) ? 8.0 : (decayTime * 0.65);
		commonLimit = 45;
		megaMob = 75;
	}

	if (g_hIntensityFactor != null)
		g_hIntensityFactor.SetFloat(intensityFactor);
	if (g_hIntensityDecayTime != null)
		g_hIntensityDecayTime.SetFloat(decayTime);
	if (g_hCommonLimit != null)
		g_hCommonLimit.SetInt(commonLimit);
	if (g_hMegaMobSize != null)
		g_hMegaMobSize.SetInt(megaMob);
}

public Action Cmd_SetEasy(int client, int args)   { ApplyOwnerDifficulty(client, "Easy", "Facil"); return Plugin_Handled; }
public Action Cmd_SetNormal(int client, int args) { ApplyOwnerDifficulty(client, "Normal", "Normal"); return Plugin_Handled; }
public Action Cmd_SetHard(int client, int args)   { ApplyOwnerDifficulty(client, "Hard", "Avanzado"); return Plugin_Handled; }
public Action Cmd_SetExpert(int client, int args) { ApplyOwnerDifficulty(client, "Impossible", "Experto"); return Plugin_Handled; }

public Action Cmd_ToggleLockdown(int client, int args)
{
	if (!HasOwnerAccess(client))
	{
		if (client > 0 && IsClientInGame(client))
			PrintToChat(client, "\x04[Sistema]\x01 Solo el Owner o Co-Owner puede activar el Bloqueo Total.");
		return Plugin_Handled;
	}

	if (g_hLockdown != null)
	{
		bool next = !g_hLockdown.BoolValue;
		g_hLockdown.SetBool(next);
		PrintToChatAll("\x04[Owner]\x01 Modo Bloqueo Total de Votos: \x03%s\x01.", next ? "ACTIVADO" : "DESACTIVADO");
	}
	return Plugin_Handled;
}

public Action Cmd_CoOwnerMenu(int client, int args)
{
	if (client <= 0 || !IsServerOwner(client))
	{
		if (client > 0 && IsClientInGame(client))
			PrintToChat(client, "\x04[Sistema]\x01 Solo el Owner principal puede gestionar Co-Owners.");
		return Plugin_Handled;
	}
	ShowCoOwnerMenu(client);
	return Plugin_Handled;
}

public Action Cmd_MainPanel(int client, int args)
{
	if (client == 0)
	{
		ReplyToCommand(client, "[Owner] Usa: sm_facil, sm_normal, sm_avanzado, sm_experto, sm_bloqueovotos.");
		return Plugin_Handled;
	}
	if (!HasOwnerAccess(client))
	{
		if (IsClientInGame(client))
			PrintToChat(client, "\x04[Sistema]\x01 Solo el Owner o Co-Owner puede abrir el panel de sala.");
		return Plugin_Handled;
	}
	ShowOwnerMainPanel(client);
	return Plugin_Handled;
}

public Action Cmd_DifficultyMenu(int client, int args)
{
	if (client == 0)
	{
		char currentName[32];
		GetDifficultyDisplayName(g_sLockedDifficulty, currentName, sizeof(currentName));
		ReplyToCommand(client, "[Owner] Dificultad actual: %s. Usa sm_facil, sm_normal, sm_avanzado o sm_experto.", currentName);
		return Plugin_Handled;
	}

	if (!HasOwnerAccess(client))
	{
		if (IsClientInGame(client))
			PrintToChat(client, "\x04[Sistema]\x01 Solo el Owner o Co-Owner puede abrir el menu de dificultad.");
		return Plugin_Handled;
	}

	ShowOwnerDifficultyMenu(client);
	return Plugin_Handled;
}

void ShowOwnerMainPanel(int client)
{
	Menu menu = new Menu(MenuHandler_MainPanel);
	char currentName[32];
	GetDifficultyDisplayName(g_sLockedDifficulty, currentName, sizeof(currentName));

	menu.SetTitle("Panel de Sala [Dificultad: %s]", currentName);
	menu.AddItem("diff", "Dificultad y Presets (!dificultad)");
	if (IsServerOwner(client))
	{
		menu.AddItem("coowner", "Co-Owners / Permisos (!darvoto)");
	}
	menu.AddItem("lockdown", (g_hLockdown != null && g_hLockdown.BoolValue) ? "Bloqueo Total: ACTIVADO" : "Bloqueo Total: DESACTIVADO");
	menu.AddItem("alltalk", (g_hAllTalk != null && g_hAllTalk.BoolValue) ? "AllTalk: ACTIVADO" : "AllTalk: DESACTIVADO");
	menu.AddItem("kick", "Expulsar Jugador (Menu)");
	menu.AddItem("restart", "Reiniciar Capitulo Actual");
	menu.ExitButton = true;
	menu.Display(client, 20);
}

public int MenuHandler_MainPanel(Menu menu, MenuAction action, int param1, int param2)
{
	if (action == MenuAction_Select)
	{
		if (!IsValidHumanClient(param1) || !HasOwnerAccess(param1))
			return 0;

		char info[32];
		menu.GetItem(param2, info, sizeof(info));

		if (StrEqual(info, "diff")) ShowOwnerDifficultyMenu(param1);
		else if (StrEqual(info, "coowner")) ShowCoOwnerMenu(param1);
		else if (StrEqual(info, "lockdown"))
		{
			Cmd_ToggleLockdown(param1, 0);
			ShowOwnerMainPanel(param1);
		}
		else if (StrEqual(info, "alltalk"))
		{
			if (g_hAllTalk != null)
			{
				g_hAllTalk.SetBool(!g_hAllTalk.BoolValue);
				PrintToChatAll("\x04[Owner]\x01 AllTalk: \x03%s\x01.", g_hAllTalk.BoolValue ? "ACTIVADO" : "DESACTIVADO");
			}
			ShowOwnerMainPanel(param1);
		}
		else if (StrEqual(info, "kick")) ShowOwnerKickMenu(param1);
		else if (StrEqual(info, "restart")) ShowConfirmRestartMenu(param1);
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}
	return 0;
}

void ShowConfirmRestartMenu(int client)
{
	Menu menu = new Menu(MenuHandler_ConfirmRestart);
	menu.SetTitle("¿Seguro que deseas reiniciar el capitulo?");
	menu.AddItem("yes", "SI, reiniciar capitulo ahora");
	menu.AddItem("no", "No, volver al panel");
	menu.ExitBackButton = true;
	menu.Display(client, 15);
}

public int MenuHandler_ConfirmRestart(Menu menu, MenuAction action, int param1, int param2)
{
	if (action == MenuAction_Select)
	{
		if (!IsValidHumanClient(param1) || !HasOwnerAccess(param1))
			return 0;

		char info[16];
		menu.GetItem(param2, info, sizeof(info));
		if (StrEqual(info, "yes"))
		{
			char mapName[64];
			GetCurrentMap(mapName, sizeof(mapName));
			PrintToChatAll("\x04[Owner]\x01 %N reinicio el capitulo actual.", param1);
			if (g_hLogVotes != null && g_hLogVotes.BoolValue)
				LogToFileEx(g_sLogPath, "[Panel] '%N' reinicio el mapa '%s'.", param1, mapName);
			ForceChangeLevel(mapName, "Owner chapter restart");
		}
		else
		{
			ShowOwnerMainPanel(param1);
		}
	}
	else if (action == MenuAction_Cancel && param2 == MenuCancel_ExitBack && IsValidHumanClient(param1))
	{
		ShowOwnerMainPanel(param1);
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}
	return 0;
}

void ShowOwnerKickMenu(int client)
{
	Menu menu = new Menu(MenuHandler_OwnerKick);
	menu.SetTitle("Expulsar Jugador de la Sala");

	int count = 0;
	for (int i = 1; i <= MaxClients; i++)
	{
		if (!IsValidHumanClient(i) || i == client || IsServerOwner(i))
			continue;

		count++;
		char uidStr[16], name[MAX_NAME_LENGTH];
		IntToString(GetClientUserId(i), uidStr, sizeof(uidStr));
		GetClientName(i, name, sizeof(name));
		menu.AddItem(uidStr, name);
	}

	if (count == 0)
	{
		delete menu;
		PrintToChat(client, "\x04[Sistema]\x01 No hay otros jugadores humanos disponibles para expulsar.");
		ShowOwnerMainPanel(client);
		return;
	}

	menu.ExitBackButton = true;
	menu.Display(client, 20);
}

public int MenuHandler_OwnerKick(Menu menu, MenuAction action, int param1, int param2)
{
	if (action == MenuAction_Select)
	{
		if (!IsValidHumanClient(param1) || !HasOwnerAccess(param1))
			return 0;

		char uidStr[16];
		menu.GetItem(param2, uidStr, sizeof(uidStr));
		int target = GetClientOfUserId(StringToInt(uidStr));
		if (target > 0 && IsClientInGame(target) && !IsServerOwner(target))
		{
			char tName[MAX_NAME_LENGTH];
			GetClientName(target, tName, sizeof(tName));
			if (g_hLogVotes != null && g_hLogVotes.BoolValue)
				LogToFileEx(g_sLogPath, "[Kick] '%N' expulso a '%s'.", param1, tName);
			KickClient(target, "Expulsado por el creador de la sala.");
			PrintToChatAll("\x04[Owner]\x01 \x03%s\x01 fue expulsado de la sala.", tName);
		}
		ShowOwnerMainPanel(param1);
	}
	else if (action == MenuAction_Cancel && param2 == MenuCancel_ExitBack && IsValidHumanClient(param1))
	{
		ShowOwnerMainPanel(param1);
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}
	return 0;
}

void ShowCoOwnerMenu(int client)
{
	Menu menu = new Menu(MenuHandler_CoOwner);
	menu.SetTitle("Permisos de Co-Owner (!darvoto)");

	int count = 0;
	for (int i = 1; i <= MaxClients; i++)
	{
		if (!IsValidHumanClient(i) || i == client || IsServerOwner(i))
			continue;

		count++;
		char uidStr[16], label[64];
		IntToString(GetClientUserId(i), uidStr, sizeof(uidStr));
		FormatEx(label, sizeof(label), "%N [%s]", i, g_bCoOwner[i] ? "CO-OWNER" : "Normal");
		menu.AddItem(uidStr, label);
	}

	if (count == 0)
	{
		delete menu;
		PrintToChat(client, "\x04[Sistema]\x01 No hay otros jugadores humanos conectados.");
		ShowOwnerMainPanel(client);
		return;
	}

	menu.ExitBackButton = true;
	menu.Display(client, 20);
}

public int MenuHandler_CoOwner(Menu menu, MenuAction action, int param1, int param2)
{
	if (action == MenuAction_Select)
	{
		if (!IsServerOwner(param1))
			return 0;

		char uidStr[16];
		menu.GetItem(param2, uidStr, sizeof(uidStr));
		int target = GetClientOfUserId(StringToInt(uidStr));
		if (target > 0 && IsClientInGame(target) && !IsFakeClient(target))
		{
			g_bCoOwner[target] = !g_bCoOwner[target];
			PrintToChat(param1, "\x04[Owner]\x01 %N ahora es: \x03%s\x01.", target, g_bCoOwner[target] ? "CO-OWNER" : "Jugador normal");
			PrintToChat(target, "\x04[Sistema]\x01 El creador de la sala te %s permiso de Co-Owner.", g_bCoOwner[target] ? "\x03otorgo\x01" : "\x03retiro\x01");
		}
		ShowCoOwnerMenu(param1);
	}
	else if (action == MenuAction_Cancel && param2 == MenuCancel_ExitBack && IsValidHumanClient(param1))
	{
		ShowOwnerMainPanel(param1);
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}
	return 0;
}

void ShowOwnerDifficultyMenu(int client)
{
	Menu menu = new Menu(MenuHandler_Difficulty);
	char currentName[32];
	GetDifficultyDisplayName(g_sLockedDifficulty, currentName, sizeof(currentName));

	int preset = (g_hDirectorPreset != null) ? g_hDirectorPreset.IntValue : 0;
	int autoDiff = (g_hAutoDiff != null) ? g_hAutoDiff.IntValue : 0;

	menu.SetTitle("Dificultad [Actual: %s]", currentName);
	menu.AddItem("Easy", "Facil (!facil)");
	menu.AddItem("Normal", "Normal (!normal)");
	menu.AddItem("Hard", "Avanzado (!avanzado)");
	menu.AddItem("Impossible", "Experto (!experto)");
	menu.AddItem("CyclePreset", (preset == 0) ? "Preset Director: Estandar" : ((preset == 1) ? "Preset Director: Casual" : "Preset Director: Pesadilla"));
	menu.AddItem("CycleAutoDiff", (autoDiff == 0) ? "Dificultad Dinamica: OFF" : ((autoDiff == 1) ? "Dificultad Dinamica: Auto-Asistencia" : "Dificultad Dinamica: Por Jugadores"));
	menu.AddItem("ToggleAnnounce", (g_hAnnounceEnable != null && g_hAnnounceEnable.BoolValue) ? "Ocultar anuncio periodico" : "Mostrar anuncio periodico");
	menu.ExitBackButton = true;
	menu.Display(client, 20);
}

public int MenuHandler_Difficulty(Menu menu, MenuAction action, int param1, int param2)
{
	if (action == MenuAction_Select)
	{
		if (!IsValidHumanClient(param1) || !HasOwnerAccess(param1))
			return 0;

		char info[32];
		menu.GetItem(param2, info, sizeof(info));

		if (StrEqual(info, "Easy"))            ApplyOwnerDifficulty(param1, "Easy", "Facil");
		else if (StrEqual(info, "Normal"))     ApplyOwnerDifficulty(param1, "Normal", "Normal");
		else if (StrEqual(info, "Hard"))       ApplyOwnerDifficulty(param1, "Hard", "Avanzado");
		else if (StrEqual(info, "Impossible")) ApplyOwnerDifficulty(param1, "Impossible", "Experto");
		else if (StrEqual(info, "CyclePreset"))
		{
			if (g_hDirectorPreset != null)
			{
				int next = (g_hDirectorPreset.IntValue + 1) % 3;
				g_hDirectorPreset.SetInt(next);
				ApplyDirectorTuning(g_sLockedDifficulty);
				PrintToChat(param1, "\x04[Owner]\x01 Preset de Director cambiado.");
			}
			ShowOwnerDifficultyMenu(param1);
		}
		else if (StrEqual(info, "CycleAutoDiff"))
		{
			if (g_hAutoDiff != null)
			{
				int next = (g_hAutoDiff.IntValue + 1) % 3;
				g_hAutoDiff.SetInt(next);
				PrintToChat(param1, "\x04[Owner]\x01 Dificultad dinamica actualizada.");
			}
			ShowOwnerDifficultyMenu(param1);
		}
		else if (StrEqual(info, "ToggleAnnounce"))
		{
			if (g_hAnnounceEnable != null)
			{
				g_hAnnounceEnable.SetBool(!g_hAnnounceEnable.BoolValue);
				PrintToChat(param1, "\x04[Owner]\x01 Anuncio periodico: \x03%s\x01.", g_hAnnounceEnable.BoolValue ? "ACTIVADO" : "DESACTIVADO");
			}
			ShowOwnerDifficultyMenu(param1);
		}
	}
	else if (action == MenuAction_Cancel && param2 == MenuCancel_ExitBack && IsValidHumanClient(param1))
	{
		ShowOwnerMainPanel(param1);
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}
	return 0;
}

void GetDifficultyDisplayName(const char[] diffCode, char[] buffer, int maxlen)
{
	if (StrEqual(diffCode, "Easy", false))            strcopy(buffer, maxlen, "Facil");
	else if (StrEqual(diffCode, "Normal", false))     strcopy(buffer, maxlen, "Normal");
	else if (StrEqual(diffCode, "Hard", false))       strcopy(buffer, maxlen, "Avanzado");
	else if (StrEqual(diffCode, "Impossible", false)) strcopy(buffer, maxlen, "Experto");
	else                                              strcopy(buffer, maxlen, diffCode);
}

public Action Timer_AnnounceOwnerCommands(Handle timer)
{
	if (g_hAnnounceEnable == null || !g_hAnnounceEnable.BoolValue)
		return Plugin_Continue;

	char currentName[32];
	GetDifficultyDisplayName(g_sLockedDifficulty, currentName, sizeof(currentName));

	for (int i = 1; i <= MaxClients; i++)
	{
		if (IsServerOwner(i))
		{
			PrintToChat(i, "\x04[Owner]\x01 Dificultad: \x03%s\x01 | Panel: \x04!panel\x01, \x04!dificultad\x01, \x04!darvoto\x01, \x04!bloqueovotos", currentName);
		}
	}
	return Plugin_Continue;
}
