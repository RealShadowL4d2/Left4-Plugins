#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <sdktools>
#include <left4dhooks>

#define PLUGIN_VERSION "3.0"

int g_iTimeLeft;
int g_iElevatorButton = INVALID_ENT_REFERENCE;
int g_iElevatorHint = INVALID_ENT_REFERENCE;
int g_iMapType;

bool g_bLeft4Dead2;
bool g_bLockedButtonPressed;
bool g_bUnlockedButtonPressed;
bool g_bIsCustomMap = false;

float g_vCustomTeleportPos[3];

ConVar g_Cvar_PluginEnable;
ConVar g_Cvar_TeleportTime;
ConVar g_Cvar_RescueClient;
ConVar g_Cvar_GodTime;
ConVar g_Cvar_FastTrigger;
ConVar g_Cvar_ReviveIncap;
ConVar g_Cvar_IncludeBots;

Handle g_hTimer = null;

// Variables para la partícula orbital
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
    C8M4,
    L4D_C8M4
}

public Plugin myinfo =
{
    name = "L4D Elevator Teleport (Fixed)",
    version = PLUGIN_VERSION,
    description = "Ascensores VIP con teletransporte, cuenta regresiva y guardado custom.",
    author = "Shadow L4d2",
    url = ""
};

public APLRes AskPluginLoad2(Handle myself, bool late, char[] error, int err_max)
{
    EngineVersion test = GetEngineVersion();
    if (test == Engine_Left4Dead) 
    {
        g_bLeft4Dead2 = false;
    }
    else if (test == Engine_Left4Dead2) 
    {
        g_bLeft4Dead2 = true;
    }
    else
    {
        strcopy(error, err_max, "Este plugin solo soporta L4D1 y L4D2.");
        return APLRes_SilentFailure;
    }
    return APLRes_Success;
}

public void OnPluginStart()
{
    g_Cvar_PluginEnable = CreateConVar("l4d_elevator_teleport_enable", "1.0", "Habilitar plugin", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_Cvar_TeleportTime = CreateConVar("l4d_elevator_teleport_time", "60.0", "Tiempo de cuenta regresiva", FCVAR_NOTIFY);
    g_Cvar_RescueClient = CreateConVar("l4d_elevator_teleport_entire", "1", "Teletransportar y rescatar a colgados/agarrados", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_Cvar_GodTime = CreateConVar("l4d_elevator_teleport_god", "3.0", "Segundos de invulnerabilidad tras teletransportarse (0 = off).", FCVAR_NOTIFY, true, 0.0, true, 10.0);
    g_Cvar_FastTrigger = CreateConVar("l4d_elevator_teleport_fast", "1", "1 = Acelerar cuenta regresiva a 3s si todos los supervivientes ya estan cerca del ascensor.", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_Cvar_ReviveIncap = CreateConVar("l4d_elevator_teleport_revive_incap", "1", "1 = Levantar automaticamente a supervivientes incapacitados al teletransportar.", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_Cvar_IncludeBots = CreateConVar("l4d_elevator_teleport_bots", "1", "1 = Incluir bots supervivientes en el teletransporte y conteo.", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    
    RegAdminCmd("sm_save_elevator", Cmd_SaveElevator, ADMFLAG_ROOT, "Guardar botón del ascensor custom.");
    RegAdminCmd("sm_save_dest", Cmd_SaveDest, ADMFLAG_ROOT, "Guardar coordenada de destino donde estás parado.");
    RegAdminCmd("sm_tp_elevator_now", Cmd_ForceTeleportNow, ADMFLAG_GENERIC, "Fuerza el teletransporte del ascensor inmediatamente.");
    RegAdminCmd("sm_del_elevator", Cmd_DeleteElevator, ADMFLAG_ROOT, "Elimina la configuracion custom de ascensor del mapa actual.");

    AutoExecConfig(true, "l4d_elevator_teleport");
    
    HookEvent("round_start", Event_RoundReset, EventHookMode_PostNoCopy);
    HookEvent("round_end", Event_RoundReset, EventHookMode_PostNoCopy);
}

public void OnPluginEnd()
{
    ClearElevatorHooks();
    KillOrbitParticle();
    if (g_hTimer != null)
    {
        delete g_hTimer;
        g_hTimer = null;
    }
}

public void OnMapStart()
{
    PrecacheSound("ui/levelup.wav", true);
    PrecacheSound("buttons/button11.wav", true);
    LoadElevatorConfig();
}

public void OnClientPostAdminCheck(int client)
{
    if (client > 0 && IsClientInGame(client) && !IsFakeClient(client))
    {
        if (CheckCommandAccess(client, "sm_save_elevator", ADMFLAG_ROOT))
        {
            CreateTimer(5.0, Timer_RecordatorioComando, GetClientUserId(client), TIMER_FLAG_NO_MAPCHANGE);
        }
    }
}

public Action Timer_RecordatorioComando(Handle timer, any userid)
{
    int client = GetClientOfUserId(userid);
    if (client > 0 && IsClientInGame(client))
    {
        PrintToChat(client, "\x04[CM]\x01 !save_elevator (Mirando al botón) | !save_dest (Donde estás parado)");
    }
    return Plugin_Stop;
}

void LoadElevatorConfig()
{
    ClearElevatorHooks();
    
    g_bLockedButtonPressed = false;
    g_bUnlockedButtonPressed = false;
    
    if (g_hTimer != null) 
    {
        delete g_hTimer;
        g_hTimer = null;
    }
    
    g_iElevatorButton = INVALID_ENT_REFERENCE;
    g_iMapType = 0;
    g_bIsCustomMap = false;
    
    char sCurrentMap[64];
    GetCurrentMap(sCurrentMap, sizeof(sCurrentMap));
    
    char sPath[PLATFORM_MAX_PATH];
    BuildPath(Path_SM, sPath, sizeof(sPath), "data/l4d_elevators.txt");
    
    KeyValues kv = new KeyValues("Elevators");
    if (FileExists(sPath))
    {
        kv.ImportFromFile(sPath);
        if (kv.JumpToKey(sCurrentMap))
        {
            int hammerID = kv.GetNum("hammer_id", -1);
            char sPos[64];
            kv.GetString("dest_pos", sPos, sizeof(sPos), "0 0 0");
            
            if (hammerID != -1 && !StrEqual(sPos, "0 0 0"))
            {
                char sParts[3][16];
                ExplodeString(sPos, " ", sParts, 3, 16);
                g_vCustomTeleportPos[0] = StringToFloat(sParts[0]);
                g_vCustomTeleportPos[1] = StringToFloat(sParts[1]);
                g_vCustomTeleportPos[2] = StringToFloat(sParts[2]);

                int ent = -1;
                while ((ent = FindEntityByClassname(ent, "func_button")) != -1)
                {
                    if (GetEntProp(ent, Prop_Data, "m_iHammerID") == hammerID)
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

    if (!g_bIsCustomMap)
    {
        int entity = -1;
        if (g_bLeft4Dead2)
        {
            if (strcmp(sCurrentMap, "c1m1_hotel") == 0 && (entity = FindByClassTargetName("func_button", "elevator_button")) != -1) g_iMapType = C1M1;
            else if (strcmp(sCurrentMap, "c1m4_atrium") == 0 && (entity = FindByClassTargetName("func_button", "button_elev_3rdfloor")) != -1) g_iMapType = C1M4;
            else if (strcmp(sCurrentMap, "c3m1_plankcountry") == 0 && (entity = FindByClassTargetName("func_button", "ferry_tram_button")) != -1) g_iMapType = C3M1;
            else if (strcmp(sCurrentMap, "c4m2_sugarmill_a") == 0 && (entity = FindByClassTargetName("func_button", "button_inelevator")) != -1) g_iMapType = C4M2;
            else if (strcmp(sCurrentMap, "c4m3_sugarmill_b") == 0 && (entity = FindByClassTargetName("func_button", "button_inelevator")) != -1) g_iMapType = C4M3;
            else if (strcmp(sCurrentMap, "c5m2_park") == 0 && (entity = FindByClassTargetName("trigger_multiple", "finale_decon_trigger")) != -1)
            {
                g_iMapType = C5M2;
                g_iElevatorButton = EntIndexToEntRef(entity);
                HookSingleEntityOutput(entity, "OnStartTouch", OnElevatorLocked);
                HookSingleEntityOutput(entity, "OnEntireTeamStartTouch", OnElevatorUnlocked);
            }
            else if (strcmp(sCurrentMap, "c6m3_port") == 0 && (entity = FindByClassTargetName("func_button", "generator_elevator_button")) != -1) g_iMapType = C6M3;
            else if (strcmp(sCurrentMap, "c7m3_port") == 0 && (entity = FindByClassTargetName("func_button", "bridge_start_button")) != -1) g_iMapType = C7M3;
            else if ((strcmp(sCurrentMap, "l4d_vs_hospital04_interior") == 0 || strcmp(sCurrentMap, "l4d_hospital04_interior") == 0 || strcmp(sCurrentMap, "c8m4_interior") == 0) && (entity = FindByClassTargetName("func_button", "elevator_button")) != -1)
            {
                g_iMapType = C8M4;
            }
        }
        else
        {
            if ((strcmp(sCurrentMap, "l4d_hospital04_interior") == 0 || strcmp(sCurrentMap, "l4d_vs_hospital04_interior") == 0) && (entity = FindByClassTargetName("func_button", "elevator_button")) != -1)
            {
                g_iMapType = L4D_C8M4;
            }
        }

        if (entity != -1 && g_iMapType != C5M2)
        {
            g_iElevatorButton = EntIndexToEntRef(entity);
            HookSingleEntityOutput(entity, "OnUseLocked", OnElevatorLocked);
            HookSingleEntityOutput(entity, "OnPressed", OnElevatorUnlocked);
        }
    }

    if (g_iElevatorButton != INVALID_ENT_REFERENCE)
    {
        AttachHintToElevator(EntRefToEntIndex(g_iElevatorButton));
    }
}

void AttachHintToElevator(int buttonEnt)
{
    if (buttonEnt == INVALID_ENT_REFERENCE || !IsValidEntity(buttonEnt)) return;
    
    char sTargetName[128];
    GetEntPropString(buttonEnt, Prop_Data, "m_iName", sTargetName, sizeof(sTargetName));
    
    if (sTargetName[0] == '\0')
    {
        Format(sTargetName, sizeof(sTargetName), "elevator_button_target_%d", buttonEnt);
        DispatchKeyValue(buttonEnt, "targetname", sTargetName);
    }
    
    int hint = CreateEntityByName("env_instructor_hint");
    if (hint != -1)
    {
        char sHintName[128];
        Format(sHintName, sizeof(sHintName), "elevator_hint_%d", buttonEnt);
        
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
}

void ClearElevatorHooks()
{
    if (g_iElevatorButton != INVALID_ENT_REFERENCE)
    {
        int entity = EntRefToEntIndex(g_iElevatorButton);
        if (entity != INVALID_ENT_REFERENCE && IsValidEntity(entity))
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
    }

    if (g_iElevatorHint != INVALID_ENT_REFERENCE)
    {
        int hint = EntRefToEntIndex(g_iElevatorHint);
        if (hint != INVALID_ENT_REFERENCE && IsValidEntity(hint))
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
    if (client <= 0) return Plugin_Continue; 

    float vOrigin[3], vAngles[3];
    GetClientEyePosition(client, vOrigin);
    GetClientEyeAngles(client, vAngles);

    Handle trace = TR_TraceRayFilterEx(vOrigin, vAngles, MASK_SOLID, RayType_Infinite, TraceFilter_NoPlayers, 0);
    if (TR_DidHit(trace))
    {
        int entity = TR_GetEntityIndex(trace);
        if (entity > MaxClients && IsValidEntity(entity))
        {
            char sClass[64];
            GetEntityClassname(entity, sClass, sizeof(sClass));

            if (StrContains(sClass, "func_button") != -1)
            {
                int hammerID = GetEntProp(entity, Prop_Data, "m_iHammerID");
                
                char sPath[PLATFORM_MAX_PATH];
                BuildPath(Path_SM, sPath, sizeof(sPath), "data/l4d_elevators.txt");

                KeyValues kv = new KeyValues("Elevators");
                if (FileExists(sPath)) kv.ImportFromFile(sPath);

                char sMap[64];
                GetCurrentMap(sMap, sizeof(sMap));

                kv.JumpToKey(sMap, true);
                kv.SetNum("hammer_id", hammerID);

                kv.Rewind();
                kv.ExportToFile(sPath);
                delete kv;
                
                PrintToChat(client, "\x04[Ascensor]\x01 Botón guardado. Ahora ve al destino y usa \x03!save_dest");
                PrintHintText(client, "✅ BOTÓN GUARDADO ✅\nHammerID: %d", hammerID);
                EmitSoundToClient(client, "ui/levelup.wav"); 

                delete trace;
                LoadElevatorConfig();
                
                return Plugin_Continue; 
            }
        }
    }
    delete trace;
    
    PrintToChat(client, "\x04[Ascensor]\x01 Debes mirar directamente al \x03botón\x01 del ascensor."); 
    PrintHintText(client, "❌ ERROR ❌\nMira un botón.");
    EmitSoundToClient(client, "buttons/button11.wav"); 

    return Plugin_Continue; 
}

public Action Cmd_SaveDest(int client, int args)
{
    if (client <= 0) return Plugin_Continue;

    float pos[3];
    GetClientAbsOrigin(client, pos);

    char sPath[PLATFORM_MAX_PATH];
    BuildPath(Path_SM, sPath, sizeof(sPath), "data/l4d_elevators.txt");

    KeyValues kv = new KeyValues("Elevators");
    if (FileExists(sPath)) kv.ImportFromFile(sPath);

    char sMap[64];
    GetCurrentMap(sMap, sizeof(sMap));

    kv.JumpToKey(sMap, true);

    char sPos[64];
    Format(sPos, sizeof(sPos), "%f %f %f", pos[0], pos[1], pos[2]);
    kv.SetString("dest_pos", sPos);

    kv.Rewind();
    kv.ExportToFile(sPath);
    delete kv;

    PrintToChat(client, "\x04[Ascensor]\x01 Destino guardado: \x03%.1f %.1f %.1f", pos[0], pos[1], pos[2]);
    PrintHintText(client, "✅ DESTINO GUARDADO ✅");
    EmitSoundToClient(client, "ui/levelup.wav");

    LoadElevatorConfig();
    return Plugin_Continue;
}

void Event_RoundReset(Event event, const char[] name, bool dontBroadcast)
{
    KillOrbitParticle();
    g_bLockedButtonPressed = false;
    g_bUnlockedButtonPressed = false;
    if (g_hTimer != null) 
    { 
        delete g_hTimer; 
        g_hTimer = null; 
    }
}

public void OnElevatorLocked(const char[] output, int caller, int activator, float delay)
{
    if (!g_Cvar_PluginEnable.BoolValue) return;
    
    if (!g_bLockedButtonPressed && !g_bUnlockedButtonPressed) 
    {
        g_bLockedButtonPressed = true;
        g_iTimeLeft = g_Cvar_TeleportTime.IntValue;
        
        PrintToChatAll("\x04[Ascensor]\x01 Se cerrará en \x03%d\x01 segundos.", g_iTimeLeft);
        PrintHintTextToAll("Tiempo para teletransporte: %d", g_iTimeLeft);
        
        if (g_iElevatorButton != INVALID_ENT_REFERENCE)
        {
            CreateOrbitParticle(EntRefToEntIndex(g_iElevatorButton));
        }
        
        if (g_hTimer != null) delete g_hTimer;
        g_hTimer = CreateTimer(1.0, Timer_CountDown, _, TIMER_REPEAT | TIMER_FLAG_NO_MAPCHANGE);
    }
}
 
public void OnElevatorUnlocked(const char[] output, int caller, int activator, float delay)
{
    if (!g_Cvar_PluginEnable.BoolValue) return;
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
    GetEntPropVector(btn, Prop_Send, "m_vecOrigin", btnPos);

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

    if (g_hTimer != null)
    {
        delete g_hTimer;
        g_hTimer = null;
    }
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
    BuildPath(Path_SM, sPath, sizeof(sPath), "data/l4d_elevators.txt");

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
    ReplyToCommand(client, "[Ascensor] Configuracion custom eliminada para %s.", mapName);
    return Plugin_Handled;
}
 
void Activate_ElevatorTeleport()
{
    float vPos[3];
    
    int btn = EntRefToEntIndex(g_iElevatorButton);
    if (g_bIsCustomMap)
    {
        vPos = g_vCustomTeleportPos;
        if (btn != INVALID_ENT_REFERENCE && IsValidEntity(btn))
        {
            AcceptEntityInput(btn, "unlock");
            AcceptEntityInput(btn, "use");
        }
    }
    else
    {
        if (g_bLeft4Dead2)
        {
            switch(g_iMapType)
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
                    if (entity != -1) { AcceptEntityInput(entity, "unlock"); AcceptEntityInput(entity, "use"); }
                    vPos = { -9667.0, -5970.0, -170.0 }; 
                }
                case C6M3: { vPos = { -744.0, -575.0, 360.0 }; }
                case C7M3: { vPos = { 0.0, -1730.0, 355.0 }; }
                case C8M4: { vPos = { 13427.0, 15225.0, 475.0 }; }
            }
            
            if (g_iMapType != C5M2 && btn != INVALID_ENT_REFERENCE && IsValidEntity(btn))
            {
                if (g_iMapType != C7M3) AcceptEntityInput(btn, "unlock");
                AcceptEntityInput(btn, "use");
            }
        }
        else 
        {
            if (g_iMapType == L4D_C8M4)
            {
                if (btn != INVALID_ENT_REFERENCE && IsValidEntity(btn)) AcceptEntityInput(btn, "unlock");
                vPos = { 13427.0, 15225.0, 475.0 };
            }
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
                CreateTimer(godTime, Timer_RestoreElevatorGod, GetClientUserId(i), TIMER_FLAG_NO_MAPCHANGE);
            }
            
            survivorCount++;
        }
    }
}

public Action Timer_RestoreElevatorGod(Handle timer, int userid)
{
    int client = GetClientOfUserId(userid);
    if (client > 0 && client <= MaxClients && IsClientInGame(client) && IsPlayerAlive(client))
    {
        SetEntProp(client, Prop_Data, "m_takedamage", 2);
    }
    return Plugin_Stop;
}

void Release_HeldSurvivors()
{
    for(int i = 1; i <= MaxClients; i++)
    {
        if(IsRescueClientValid(i) && GetClientTeam(i) == 3)
        {
            bool isHolding = false;
            
            if (HasEntProp(i, Prop_Send, "m_pummelVictim") && GetEntProp(i, Prop_Send, "m_pummelVictim") > 0) isHolding = true;
            else if (HasEntProp(i, Prop_Send, "m_tongueVictim") && GetEntProp(i, Prop_Send, "m_tongueVictim") > 0) isHolding = true;
            else if (HasEntProp(i, Prop_Send, "m_pounceVictim") && GetEntProp(i, Prop_Send, "m_pounceVictim") > 0) isHolding = true;
            else if (g_bLeft4Dead2)
            {
                if (HasEntProp(i, Prop_Send, "m_carryVictim") && GetEntProp(i, Prop_Send, "m_carryVictim") > 0) isHolding = true;
                else if (HasEntProp(i, Prop_Send, "m_jockeyVictim") && GetEntProp(i, Prop_Send, "m_jockeyVictim") > 0) isHolding = true; 
            }

            if (isHolding) ForcePlayerSuicide(i);
        }
    }
}

void ReviveHangedSurvivors()
{
    for(int i = 1; i <= MaxClients; i++)
    {
        if(IsRescueClientValid(i) && GetClientTeam(i) == 2)
        {
            if (HasEntProp(i, Prop_Send, "m_isHangingFromLedge") && GetEntProp(i, Prop_Send, "m_isHangingFromLedge", 1))
            {
                if (L4D_IsPlayerIncapacitated(i))
                {
                    L4D_ReviveSurvivor(i);
                }
                else
                {
                    SetEntProp(i, Prop_Send, "m_isHangingFromLedge", 0);
                    SetEntityHealth(i, 30);
                }
            }
            else if (g_Cvar_ReviveIncap.BoolValue && L4D_IsPlayerIncapacitated(i))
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
        if (strcmp(sTarget, sName) == 0) return entity;
    }
    return -1;
}

// -------------------------------------------------------------
// FUNCIONES DE PARTICULA ORBITAL (Botón)
// -------------------------------------------------------------

void CreateOrbitParticle(int buttonEnt)
{
    if (buttonEnt == INVALID_ENT_REFERENCE || !IsValidEntity(buttonEnt)) return;
    
    int particle = CreateEntityByName("info_particle_system");
    if (particle != -1)
    {
        DispatchKeyValue(particle, "effect_name", "st_elmos_fire"); 
        DispatchKeyValue(particle, "start_active", "1");
        DispatchSpawn(particle);
        ActivateEntity(particle);
        
        g_iOrbitParticle = EntIndexToEntRef(particle);
        g_fOrbitAngle = 0.0;
        
        if (g_hOrbitTimer != null) delete g_hOrbitTimer;
        g_hOrbitTimer = CreateTimer(0.1, Timer_OrbitParticle, _, TIMER_REPEAT | TIMER_FLAG_NO_MAPCHANGE);
    }
}

public Action Timer_OrbitParticle(Handle timer)
{
    int particle = EntRefToEntIndex(g_iOrbitParticle);
    int button = EntRefToEntIndex(g_iElevatorButton);
    
    if (particle == INVALID_ENT_REFERENCE || button == INVALID_ENT_REFERENCE)
    {
        g_hOrbitTimer = null;
        return Plugin_Stop;
    }
    
    float origin[3];
    GetEntPropVector(button, Prop_Data, "m_vecAbsOrigin", origin); 
    
    g_fOrbitAngle += 15.0;
    if (g_fOrbitAngle >= 360.0) g_fOrbitAngle -= 360.0;
    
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
    if (particle != INVALID_ENT_REFERENCE && IsValidEntity(particle))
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
    int particle = CreateEntityByName("info_particle_system");
    if (particle != -1)
    {
        DispatchKeyValue(particle, "effect_name", "st_elmos_fire"); 
        DispatchKeyValue(particle, "start_active", "1");
        
        TeleportEntity(particle, pos, NULL_VECTOR, NULL_VECTOR);
        DispatchSpawn(particle);
        ActivateEntity(particle);

        SetVariantString("OnUser1 !self:Kill::1.5:-1");
        AcceptEntityInput(particle, "AddOutput");
        AcceptEntityInput(particle, "FireUser1");
    }
}
