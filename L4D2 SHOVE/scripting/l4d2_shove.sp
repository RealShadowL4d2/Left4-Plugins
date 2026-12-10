#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <sdktools>
#include <sdkhooks>

#define PLUGIN_VERSION "5.1.0"
#define MAX_SAFE_ENTITIES 1980
#define FX_PARRY_SPARKS "sparks_generic"
#define FX_PARRY_DEBRIS "charger_wall_impact_debris"

ConVar g_cvEnable;
ConVar g_cvDelay;
ConVar g_cvBots;
ConVar g_cvFlag;
ConVar g_cvPerWeapon;
ConVar g_cvAdrenaline;
ConVar g_cvParry;
ConVar g_cvParryRad;
ConVar g_cvParryDmg;
ConVar g_cvAoe360;
ConVar g_cvAoeRad;
ConVar g_cvDamageCI;
ConVar g_cvDamageSI;
ConVar g_cvPushForce;
ConVar g_cvFireMode;
ConVar g_cvBurstMax;
ConVar g_cvBurstPause;
ConVar g_cvHud;

StringMap g_hWeaponSecondaryCache = null;
StringMap g_hWeaponZoomCache = null;
GlobalForward g_hFwdShoveReset = null;

bool  g_bLateLoad = false;
int   g_iRequiredFlags = 0;
bool  g_bPrevAttack2[MAXPLAYERS + 1];
float g_fNextShoveReset[MAXPLAYERS + 1];
float g_fNextShoveFx[MAXPLAYERS + 1];
float g_fLastShoveTime[MAXPLAYERS + 1];
float g_fBurstLockUntil[MAXPLAYERS + 1];
int   g_iBurstCount[MAXPLAYERS + 1];
int   g_iParryCount[MAXPLAYERS + 1];

public Plugin myinfo =
{
	name        = "[L4D2] Shove Infinito",
	author      = "Shadow L4d2",
	description = "Empuje infinito en L4D2 con Parry de rocas/especiales, AoE 360, Adrenalina Turbo, Fuego, Velocidad por arma y permisos.",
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
	CreateNative("L4D2_ResetShoveCooldown", Native_ResetShoveCooldown);
	RegPluginLibrary("l4d2_shove");
	return APLRes_Success;
}

bool CanCreateSafeEntity(int reserve = 32)
{
	return (GetEntityCount() < (MAX_SAFE_ENTITIES - reserve));
}

public void OnPluginStart()
{
	CreateConVar("sm_shove_version", PLUGIN_VERSION, "Version de Shove Infinito.", FCVAR_NOTIFY | FCVAR_DONTRECORD);
	g_cvEnable     = CreateConVar("sm_shove_enable", "1", "Activa o desactiva el empuje infinito (0 = Off, 1 = On).", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_cvDelay      = CreateConVar("sm_shove_delay", "0.28", "Pausa base en segundos entre empujes (0.0 = instantaneo).", FCVAR_NOTIFY, true, 0.0, true, 2.0);
	g_cvBots       = CreateConVar("sm_shove_bots", "0", "Permite empuje infinito en Bots supervivientes (0 = No, 1 = Si).", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_cvFlag       = CreateConVar("sm_shove_flag", "", "Flag de acceso requerida (vacio = todos, ej. 'a' o 'o' para VIP/Admin).", FCVAR_NOTIFY);
	g_cvPerWeapon  = CreateConVar("sm_shove_per_weapon", "1", "Ajusta velocidad segun arma (0.18s pistola/SMG, 0.28s rifle, 0.40s objeto pesado).", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_cvAdrenaline = CreateConVar("sm_shove_adrenaline", "1", "Adrenalina acelera el empuje (0.12s) y multiplica alcance/retroceso x1.5.", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_cvParry      = CreateConVar("sm_shove_parry", "1", "Permite hacer Parry a rocas de Tank y saltos/lenguas de Especiales.", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_cvParryRad   = CreateConVar("sm_shove_parry_radius", "130.0", "Alcance para Parry a rocas/especiales frente al jugador.", FCVAR_NOTIFY, true, 60.0, true, 300.0);
	g_cvParryDmg   = CreateConVar("sm_shove_parry_damage", "25.0", "Danio infligido al Especial cortado con Parry.", FCVAR_NOTIFY, true, 0.0, true, 200.0);
	g_cvAoe360     = CreateConVar("sm_shove_360", "1", "Activa empuje radial 360 alrededor del jugador.", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_cvAoeRad     = CreateConVar("sm_shove_aoe_radius", "105.0", "Radio del empuje radial y efectos de fuerza.", FCVAR_NOTIFY, true, 50.0, true, 250.0);
	g_cvDamageCI   = CreateConVar("sm_shove_damage_ci", "12.0", "Danio extra de culatazo a Infectados Comunes (0 = sin danio).", FCVAR_NOTIFY, true, 0.0, true, 100.0);
	g_cvDamageSI   = CreateConVar("sm_shove_damage_si", "6.0", "Danio extra de culatazo a Infectados Especiales (0 = sin danio).", FCVAR_NOTIFY, true, 0.0, true, 100.0);
	g_cvPushForce  = CreateConVar("sm_shove_push_force", "260.0", "Fuerza fisica de empuje extra hacia atras (0 = off).", FCVAR_NOTIFY, true, 0.0, true, 800.0);
	g_cvFireMode   = CreateConVar("sm_shove_fire_mode", "1", "Empuje igneo: 0 = Off, 1 = Solo con balas incendiarias equipadas, 2 = Siempre.", FCVAR_NOTIFY, true, 0.0, true, 2.0);
	g_cvBurstMax   = CreateConVar("sm_shove_burst_max", "0", "Limite de empujes seguidos antes de pausa anti-spam (0 = ilimitado).", FCVAR_NOTIFY, true, 0.0, true, 50.0);
	g_cvBurstPause = CreateConVar("sm_shove_burst_pause", "1.2", "Duracion de la pausa si se supera sm_shove_burst_max.", FCVAR_NOTIFY, true, 0.2, true, 10.0);
	g_cvHud        = CreateConVar("sm_shove_hud", "1", "Muestra aviso HUD al lograr un Parry.", FCVAR_NOTIFY, true, 0.0, true, 1.0);

	g_cvFlag.AddChangeHook(OnFlagChanged);
	UpdateRequiredFlags();

	RegAdminCmd("sm_shove_status", Cmd_ShoveStatus, ADMFLAG_ROOT, "Muestra el estado interno, cache, parries y configuracion del plugin.");

	HookEvent("round_start", Event_RoundStart, EventHookMode_PostNoCopy);

	g_hWeaponSecondaryCache = new StringMap();
	g_hWeaponZoomCache = new StringMap();
	g_hFwdShoveReset = new GlobalForward("L4D2_OnShoveReset", ET_Ignore, Param_Cell, Param_Cell);

	AutoExecConfig(true, "l4d2_shove");

	if (g_bLateLoad)
	{
		InitMapEffects();
		for (int i = 1; i <= MaxClients; i++)
		{
			ResetClientData(i);
		}
	}
}

public void OnFlagChanged(ConVar convar, const char[] oldValue, const char[] newValue)
{
	UpdateRequiredFlags();
}

void UpdateRequiredFlags()
{
	if (g_cvFlag == null)
	{
		g_iRequiredFlags = 0;
		return;
	}

	char sFlag[32];
	g_cvFlag.GetString(sFlag, sizeof(sFlag));
	TrimString(sFlag);
	g_iRequiredFlags = (sFlag[0] != '\0') ? ReadFlagString(sFlag) : 0;
}

void PrecacheEffectName(const char[] effectName)
{
	if (effectName[0] == '\0')
		return;

	int table = FindStringTable("ParticleEffectNames");
	if (table != INVALID_STRING_TABLE && FindStringIndex(table, effectName) == INVALID_STRING_INDEX)
	{
		bool save = LockStringTables(false);
		AddToStringTable(table, effectName);
		LockStringTables(save);
	}
}

void SpawnWorldParticle(const char[] effectName, const float pos[3], float lifetime)
{
	if (effectName[0] == '\0' || !CanCreateSafeEntity(32))
		return;

	PrecacheEffectName(effectName);
	int fx = CreateEntityByName("info_particle_system");
	if (fx <= MaxClients || !IsValidEntity(fx))
		return;

	DispatchKeyValue(fx, "effect_name", effectName);
	DispatchKeyValue(fx, "start_active", "1");
	TeleportEntity(fx, pos, NULL_VECTOR, NULL_VECTOR);
	DispatchSpawn(fx);
	ActivateEntity(fx);
	AcceptEntityInput(fx, "Start");

	CreateTimer(lifetime, Timer_KillEntRef, EntIndexToEntRef(fx), TIMER_FLAG_NO_MAPCHANGE);
}

public Action Timer_KillEntRef(Handle timer, any ref)
{
	int ent = EntRefToEntIndex(view_as<int>(ref));
	if (ent > MaxClients && IsValidEntity(ent))
	{
		AcceptEntityInput(ent, "Kill");
	}
	return Plugin_Stop;
}

void InitMapEffects()
{
	PrecacheEffectName(FX_PARRY_SPARKS);
	PrecacheEffectName(FX_PARRY_DEBRIS);
}

public void OnMapStart()
{
	InitMapEffects();

	for (int i = 1; i <= MaxClients; i++)
	{
		ResetClientData(i);
	}
}

public void Event_RoundStart(Event event, const char[] name, bool dontBroadcast)
{
	for (int i = 1; i <= MaxClients; i++)
	{
		ResetClientData(i);
	}
}

void ResetClientData(int client)
{
	if (client <= 0 || client > MaxClients)
		return;

	g_fNextShoveReset[client] = 0.0;
	g_fNextShoveFx[client] = 0.0;
	g_fLastShoveTime[client] = 0.0;
	g_fBurstLockUntil[client] = 0.0;
	g_iBurstCount[client] = 0;
	g_bPrevAttack2[client] = false;
	g_iParryCount[client] = 0;
}

public void OnClientDisconnect(int client)
{
	ResetClientData(client);
}

public void OnPluginEnd()
{
	delete g_hWeaponSecondaryCache;
	g_hWeaponSecondaryCache = null;

	delete g_hWeaponZoomCache;
	g_hWeaponZoomCache = null;

	delete g_hFwdShoveReset;
	g_hFwdShoveReset = null;
}

public any Native_ResetShoveCooldown(Handle plugin, int numParams)
{
	int client = GetNativeCell(1);
	if (!IsValidActiveSurvivor(client))
		return false;

	int activeWeapon = GetEntPropEnt(client, Prop_Send, "m_hActiveWeapon");
	return ResetWeaponSecondaryCooldown(client, activeWeapon, GetGameTime(), true, false);
}

bool HasShovePermission(int client)
{
	if (g_iRequiredFlags == 0 || IsFakeClient(client))
		return true;

	int userFlags = GetUserFlagBits(client);
	return ((userFlags & ADMFLAG_ROOT) != 0 || (userFlags & g_iRequiredFlags) == g_iRequiredFlags);
}

bool IsValidActiveSurvivor(int client)
{
	if (client <= 0 || client > MaxClients || !IsClientInGame(client) || !IsPlayerAlive(client) || GetClientTeam(client) != 2)
		return false;

	if (IsFakeClient(client) && (g_cvBots == null || !g_cvBots.BoolValue))
		return false;

	if (!HasShovePermission(client))
		return false;

	if (GetEntityMoveType(client) == MOVETYPE_LADDER)
		return false;

	if (HasEntProp(client, Prop_Send, "m_isIncapacitated") && GetEntProp(client, Prop_Send, "m_isIncapacitated", 1) > 0)
		return false;

	if (HasEntProp(client, Prop_Send, "m_isHangingFromLedge") && GetEntProp(client, Prop_Send, "m_isHangingFromLedge", 1) > 0)
		return false;

	if (HasEntProp(client, Prop_Send, "m_iCurrentUseAction") && GetEntProp(client, Prop_Send, "m_iCurrentUseAction") != 0)
		return false;

	if (HasEntProp(client, Prop_Send, "m_reviveTarget") && GetEntPropEnt(client, Prop_Send, "m_reviveTarget") > 0)
		return false;

	if (HasEntProp(client, Prop_Send, "m_tongueOwner") && GetEntPropEnt(client, Prop_Send, "m_tongueOwner") > 0)
		return false;

	if (HasEntProp(client, Prop_Send, "m_pounceAttacker") && GetEntPropEnt(client, Prop_Send, "m_pounceAttacker") > 0)
		return false;

	if (HasEntProp(client, Prop_Send, "m_jockeyAttacker") && GetEntPropEnt(client, Prop_Send, "m_jockeyAttacker") > 0)
		return false;

	if (HasEntProp(client, Prop_Send, "m_pummelAttacker") && GetEntPropEnt(client, Prop_Send, "m_pummelAttacker") > 0)
		return false;

	if (HasEntProp(client, Prop_Send, "m_carryAttacker") && GetEntPropEnt(client, Prop_Send, "m_carryAttacker") > 0)
		return false;

	return true;
}

bool IsZoomWeaponCached(const char[] cls)
{
	bool isZoom = false;
	if (g_hWeaponZoomCache != null && g_hWeaponZoomCache.GetValue(cls, isZoom))
		return isZoom;

	isZoom = (StrContains(cls, "sniper", false) != -1 || StrContains(cls, "hunting", false) != -1 || StrContains(cls, "sg552", false) != -1);
	if (g_hWeaponZoomCache != null)
	{
		g_hWeaponZoomCache.SetValue(cls, isZoom);
	}
	return isZoom;
}

bool HasSecondaryAttackCached(int weapon, const char[] cls)
{
	bool hasProp = false;
	if (g_hWeaponSecondaryCache != null && g_hWeaponSecondaryCache.GetValue(cls, hasProp))
		return hasProp;

	hasProp = HasEntProp(weapon, Prop_Send, "m_flNextSecondaryAttack");
	if (g_hWeaponSecondaryCache != null)
	{
		g_hWeaponSecondaryCache.SetValue(cls, hasProp);
	}
	return hasProp;
}

bool IsAdrenalineActive(int client)
{
	if (g_cvAdrenaline == null || !g_cvAdrenaline.BoolValue)
		return false;

	return (HasEntProp(client, Prop_Send, "m_bAdrenalineActive") && GetEntProp(client, Prop_Send, "m_bAdrenalineActive") != 0);
}

bool HasIncendiaryLoaded(int weapon)
{
	if (weapon <= MaxClients || !IsValidEntity(weapon))
		return false;

	if (HasEntProp(weapon, Prop_Send, "m_upgradeBitVec") && HasEntProp(weapon, Prop_Send, "m_nUpgradedPrimaryAmmoLoaded"))
	{
		int bits = GetEntProp(weapon, Prop_Send, "m_upgradeBitVec");
		int loaded = GetEntProp(weapon, Prop_Send, "m_nUpgradedPrimaryAmmoLoaded");
		return ((bits & 1) != 0 && loaded > 0);
	}
	return false;
}

float ComputeWeaponDelay(int client, const char[] cls)
{
	float baseDelay = (g_cvDelay != null) ? g_cvDelay.FloatValue : 0.28;
	if (baseDelay <= 0.0)
		return 0.0;

	if (IsAdrenalineActive(client))
		return 0.12;

	if (g_cvPerWeapon == null || !g_cvPerWeapon.BoolValue)
		return baseDelay;

	if (StrEqual(cls, "weapon_gascan") || StrEqual(cls, "weapon_propanetank") || StrEqual(cls, "weapon_oxygentank") ||
		StrEqual(cls, "weapon_fireworkcrate") || StrEqual(cls, "weapon_cola_bottles") || StrEqual(cls, "weapon_gnome"))
	{
		return 0.40;
	}

	if (StrContains(cls, "pistol", false) != -1 || StrContains(cls, "smg", false) != -1 || StrContains(cls, "melee", false) != -1)
	{
		return 0.18;
	}

	return baseDelay;
}

void ClearClientShovePenalty(int client)
{
	if (HasEntProp(client, Prop_Send, "m_iShovePenalty") && GetEntProp(client, Prop_Send, "m_iShovePenalty") != 0)
	{
		SetEntProp(client, Prop_Send, "m_iShovePenalty", 0);
	}
	if (HasEntProp(client, Prop_Send, "m_flNextShoveTime"))
	{
		SetEntPropFloat(client, Prop_Send, "m_flNextShoveTime", 0.0);
	}
}

public bool TraceFilter_WorldOnly(int entity, int contentsMask, any data)
{
	return (entity == 0);
}

bool HasClearLOS(const float startPos[3], const float endPos[3])
{
	Handle tr = TR_TraceRayFilterEx(startPos, endPos, MASK_SOLID_BRUSHONLY, RayType_EndPoint, TraceFilter_WorldOnly);
	bool clear = true;
	if (tr != null)
	{
		if (TR_DidHit(tr))
			clear = false;
		delete tr;
	}
	return clear;
}

void TryShoveParry(int client, const float eyePos[3], const float fwd[3], float radius)
{
	if (g_cvParry == null || !g_cvParry.BoolValue)
		return;

	float sparkDir[3] = { 0.0, 0.0, 1.0 };

	int rock = -1;
	while ((rock = FindEntityByClassname(rock, "tank_rock")) != -1)
	{
		if (rock <= MaxClients || !IsValidEntity(rock))
			continue;

		float rPos[3];
		GetEntPropVector(rock, Prop_Send, "m_vecOrigin", rPos);
		float dist = GetVectorDistance(eyePos, rPos);
		if (dist > radius + 15.0)
			continue;

		float toTarget[3];
		SubtractVectors(rPos, eyePos, toTarget);
		if (GetVectorLength(toTarget) > 0.1)
			NormalizeVector(toTarget, toTarget);

		float dot = GetVectorDotProduct(fwd, toTarget);
		if (dot >= 0.30 || dist <= 65.0)
		{
			TE_SetupSparks(rPos, sparkDir, 2, 2);
			TE_SendToAll();
			SpawnWorldParticle(FX_PARRY_DEBRIS, rPos, 0.9);
			SpawnWorldParticle(FX_PARRY_SPARKS, rPos, 0.7);
			AcceptEntityInput(rock, "Kill");

			g_iParryCount[client]++;
			if (g_cvHud != null && g_cvHud.BoolValue && !IsFakeClient(client))
			{
				PrintHintText(client, "[PARRY #%d] Destruiste la roca del Tank!", g_iParryCount[client]);
			}
		}
	}

	float pDmg = (g_cvParryDmg != null) ? g_cvParryDmg.FloatValue : 25.0;
	for (int i = 1; i <= MaxClients; i++)
	{
		if (!IsClientInGame(i) || !IsPlayerAlive(i) || GetClientTeam(i) != 3)
			continue;

		int zClass = HasEntProp(i, Prop_Send, "m_zombieClass") ? GetEntProp(i, Prop_Send, "m_zombieClass") : 0;
		bool airborneAttack = ((zClass == 3 || zClass == 5) && (GetEntityFlags(i) & FL_ONGROUND) == 0);
		bool smokerPulling = (zClass == 1 && HasEntProp(i, Prop_Send, "m_tongueVictim") && GetEntPropEnt(i, Prop_Send, "m_tongueVictim") > 0);
		if (!airborneAttack && !smokerPulling)
			continue;

		float siPos[3];
		GetClientEyePosition(i, siPos);
		float dist = GetVectorDistance(eyePos, siPos);
		if (dist > radius)
			continue;

		float toSi[3];
		SubtractVectors(siPos, eyePos, toSi);
		if (GetVectorLength(toSi) > 0.1)
			NormalizeVector(toSi, toSi);

		float dot = GetVectorDotProduct(fwd, toSi);
		if (dot < 0.25 && dist > 60.0)
			continue;
		if (!HasClearLOS(eyePos, siPos))
			continue;

		float knock[3];
		knock[0] = toSi[0] * 380.0;
		knock[1] = toSi[1] * 380.0;
		knock[2] = 220.0;
		TeleportEntity(i, NULL_VECTOR, NULL_VECTOR, knock);

		if (pDmg > 0.0)
		{
			SDKHooks_TakeDamage(i, client, client, pDmg, DMG_CLUB, -1, NULL_VECTOR, NULL_VECTOR);
		}

		TE_SetupSparks(siPos, sparkDir, 2, 2);
		TE_SendToAll();
		SpawnWorldParticle(FX_PARRY_SPARKS, siPos, 0.7);

		g_iParryCount[client]++;
		if (g_cvHud != null && g_cvHud.BoolValue && !IsFakeClient(client))
		{
			PrintHintText(client, "[PARRY #%d] Cortaste el ataque de %N!", g_iParryCount[client], i);
		}
	}
}

void PerformAdvancedShoveEffects(int client, int activeWeapon)
{
	float now = GetGameTime();
	if (now < g_fNextShoveFx[client])
		return;

	bool adren = IsAdrenalineActive(client);
	float delayMin = adren ? 0.12 : 0.20;
	g_fNextShoveFx[client] = now + delayMin;

	float eyePos[3], eyeAng[3], fwd[3];
	GetClientEyePosition(client, eyePos);
	GetClientEyeAngles(client, eyeAng);
	GetAngleVectors(eyeAng, fwd, NULL_VECTOR, NULL_VECTOR);
	NormalizeVector(fwd, fwd);

	float parryRad = (g_cvParryRad != null) ? g_cvParryRad.FloatValue : 130.0;
	if (adren) parryRad *= 1.3;
	TryShoveParry(client, eyePos, fwd, parryRad);

	bool doAoe = (g_cvAoe360 != null && g_cvAoe360.BoolValue);
	float dmgCI = (g_cvDamageCI != null) ? g_cvDamageCI.FloatValue : 0.0;
	float dmgSI = (g_cvDamageSI != null) ? g_cvDamageSI.FloatValue : 0.0;
	float push = (g_cvPushForce != null) ? g_cvPushForce.FloatValue : 0.0;
	int fireMode = (g_cvFireMode != null) ? g_cvFireMode.IntValue : 0;
	bool applyFire = (fireMode == 2 || (fireMode == 1 && HasIncendiaryLoaded(activeWeapon)));

	if (!doAoe && dmgCI <= 0.0 && dmgSI <= 0.0 && push <= 0.0 && !applyFire)
		return;

	float aoeRad = (g_cvAoeRad != null) ? g_cvAoeRad.FloatValue : 105.0;
	if (adren)
	{
		aoeRad *= 1.3;
		push *= 1.5;
	}

	if (dmgCI > 0.0 || applyFire)
	{
		int ci = -1;
		float ciPos[3];
		while ((ci = FindEntityByClassname(ci, "infected")) != -1)
		{
			if (ci <= MaxClients || !IsValidEntity(ci))
				continue;

			int hp = HasEntProp(ci, Prop_Data, "m_iHealth") ? GetEntProp(ci, Prop_Data, "m_iHealth") : 1;
			if (hp <= 0)
				continue;

			GetEntPropVector(ci, Prop_Send, "m_vecOrigin", ciPos);
			ciPos[2] += 36.0;
			float d = GetVectorDistance(eyePos, ciPos);
			if (d > aoeRad)
				continue;

			if (!doAoe)
			{
				float dirCI[3];
				SubtractVectors(ciPos, eyePos, dirCI);
				if (GetVectorLength(dirCI) > 0.1) NormalizeVector(dirCI, dirCI);
				if (GetVectorDotProduct(fwd, dirCI) < 0.35 && d > 55.0)
					continue;
			}

			if (!HasClearLOS(eyePos, ciPos))
				continue;

			if (applyFire)
			{
				IgniteEntity(ci, 2.5);
			}
			if (dmgCI > 0.0)
			{
				SDKHooks_TakeDamage(ci, client, client, dmgCI, DMG_CLUB, -1, NULL_VECTOR, NULL_VECTOR);
			}
		}
	}

	if (dmgSI > 0.0 || push > 0.0)
	{
		float siPos[3], pVel[3];
		for (int i = 1; i <= MaxClients; i++)
		{
			if (!IsClientInGame(i) || !IsPlayerAlive(i) || GetClientTeam(i) != 3)
				continue;

			GetClientEyePosition(i, siPos);
			float d = GetVectorDistance(eyePos, siPos);
			if (d > aoeRad)
				continue;

			float toSi[3];
			SubtractVectors(siPos, eyePos, toSi);
			toSi[2] = 0.0;
			if (GetVectorLength(toSi) > 0.1) NormalizeVector(toSi, toSi);

			if (!doAoe && GetVectorDotProduct(fwd, toSi) < 0.35 && d > 55.0)
				continue;

			if (!HasClearLOS(eyePos, siPos))
				continue;

			if (push > 0.0)
			{
				int zClass = HasEntProp(i, Prop_Send, "m_zombieClass") ? GetEntProp(i, Prop_Send, "m_zombieClass") : 0;
				float mult = (zClass == 8) ? 0.35 : 1.0;
				pVel[0] = toSi[0] * push * mult;
				pVel[1] = toSi[1] * push * mult;
				pVel[2] = 175.0 * mult;
				TeleportEntity(i, NULL_VECTOR, NULL_VECTOR, pVel);
			}

			if (dmgSI > 0.0)
			{
				SDKHooks_TakeDamage(i, client, client, dmgSI, DMG_CLUB, -1, NULL_VECTOR, NULL_VECTOR);
			}
		}
	}
}

bool ResetWeaponSecondaryCooldown(int client, int activeWeapon, float time, bool forceImmediate = false, bool freshPress = false)
{
	if (activeWeapon <= MaxClients || !IsValidEntity(activeWeapon))
		return false;

	char cls[64];
	GetEntityClassname(activeWeapon, cls, sizeof(cls));
	if (cls[0] == '\0')
		return false;

	ClearClientShovePenalty(client);

	if (IsZoomWeaponCached(cls) || !HasSecondaryAttackCached(activeWeapon, cls))
		return false;

	if (!forceImmediate)
	{
		if (time < g_fBurstLockUntil[client])
			return false;
		if (time < g_fNextShoveReset[client])
			return false;
	}

	float nextAttack = GetEntPropFloat(activeWeapon, Prop_Send, "m_flNextSecondaryAttack");
	if (nextAttack > time)
	{
		int burstMax = (g_cvBurstMax != null) ? g_cvBurstMax.IntValue : 0;
		if (!forceImmediate && burstMax > 0)
		{
			if (time - g_fLastShoveTime[client] > 1.5)
				g_iBurstCount[client] = 0;

			g_iBurstCount[client]++;
			g_fLastShoveTime[client] = time;
			if (g_iBurstCount[client] >= burstMax)
			{
				float pause = (g_cvBurstPause != null) ? g_cvBurstPause.FloatValue : 1.2;
				g_fBurstLockUntil[client] = time + pause;
				g_iBurstCount[client] = 0;
				if (!IsFakeClient(client))
					PrintHintText(client, "Descanso breve de empuje (%.1fs)", pause);
				return false;
			}
		}

		float delay = ComputeWeaponDelay(client, cls);
		SetEntPropFloat(activeWeapon, Prop_Send, "m_flNextSecondaryAttack", time);
		g_fNextShoveReset[client] = time + delay;

		PerformAdvancedShoveEffects(client, activeWeapon);

		if (g_hFwdShoveReset != null)
		{
			Call_StartForward(g_hFwdShoveReset);
			Call_PushCell(client);
			Call_PushCell(activeWeapon);
			Call_Finish();
		}
		return true;
	}

	if (freshPress && !forceImmediate)
	{
		PerformAdvancedShoveEffects(client, activeWeapon);
	}

	return false;
}

public Action Cmd_ShoveStatus(int client, int args)
{
	bool enabled = (g_cvEnable != null && g_cvEnable.BoolValue);
	bool bots = (g_cvBots != null && g_cvBots.BoolValue);
	float delay = (g_cvDelay != null) ? g_cvDelay.FloatValue : 0.0;
	int secCount = (g_hWeaponSecondaryCache != null) ? g_hWeaponSecondaryCache.Size : 0;
	int zoomCount = (g_hWeaponZoomCache != null) ? g_hWeaponZoomCache.Size : 0;

	ReplyToCommand(client, "[Shove] v%s (L4D2) | Activo: %s | Delay: %.2fs | Parry: %s | 360: %s | FireMode: %d | Bots: %s | Cache Sec/Zoom: %d/%d",
		PLUGIN_VERSION,
		enabled ? "SI" : "NO",
		delay,
		(g_cvParry != null && g_cvParry.BoolValue) ? "SI" : "NO",
		(g_cvAoe360 != null && g_cvAoe360.BoolValue) ? "SI" : "NO",
		(g_cvFireMode != null) ? g_cvFireMode.IntValue : 0,
		bots ? "SI" : "NO",
		secCount,
		zoomCount);
	return Plugin_Handled;
}

public Action OnPlayerRunCmd(
	int client,
	int &buttons,
	int &impulse,
	float vel[3],
	float angles[3],
	int &weapon,
	int &subtype,
	int &cmdnum,
	int &tickcount,
	int &seed,
	int mouse[2])
{
	if (client <= 0 || client > MaxClients)
		return Plugin_Continue;

	bool atk2 = (buttons & IN_ATTACK2) != 0;
	bool freshAtk2 = (atk2 && !g_bPrevAttack2[client]);
	g_bPrevAttack2[client] = atk2;

	if (g_cvEnable == null || !g_cvEnable.BoolValue)
		return Plugin_Continue;

	if (!atk2 || !IsValidActiveSurvivor(client))
		return Plugin_Continue;

	int activeWeapon = GetEntPropEnt(client, Prop_Send, "m_hActiveWeapon");
	ResetWeaponSecondaryCooldown(client, activeWeapon, GetGameTime(), false, freshAtk2);

	return Plugin_Continue;
}
