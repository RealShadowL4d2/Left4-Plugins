# [L4D2] Next Campaign

Plugin de SourceMod para **Left 4 Dead 2** que gestiona la rotación automática de campañas (secuencial o aleatoria sin repetir), votación post-final de 4 opciones, votaciones de jugadores en partida (`!votenext`), soporte de campañas personalizadas mediante `KeyValues`, selección manual por admin y reinicio automático cuando el servidor queda vacío.

## Características

* **Rotación de campañas:** Modo secuencial o modo aleatorio con historial reciente (`sm_next_mode`, `sm_next_history_size`).
* **Votación post-final:** Al ganar la última campaña (`finale_win`), abre un menú de votación de 4 opciones (1 campaña de rotación + hasta 3 aleatorias válidas) y aplica la ganadora al terminar la cuenta regresiva (`sm_next_finale_vote`).
* **Votación en partida (`!votenext`):** Permite a los jugadores proponer un cambio de campaña con enfriamiento configurable (`sm_next_vote_cooldown`) y quórum/porcentaje mínimo (`sm_next_vote_percent`).
* **Campañas oficiales y custom:** Incluye 20 campañas oficiales y carga campañas adicionales desde `addons/sourcemod/configs/nextcampaign_custom.cfg`, validando cada mapa inicial con `IsMapValid`.
* **Controles de administración:** Comandos para fijar la próxima campaña (`sm_setnext`) o forzar el cambio inmediato con cuenta regresiva (`sm_forcenext`).
* **Auto-reset por inactividad:** Reinicia a la campaña inicial si el servidor permanece sin jugadores humanos durante el tiempo configurado (`sm_next_empty_reset_time`).

## Instalación

1. Compila `l4d_nextcampaign.sp` a `l4d_nextcampaign.smx` (`#pragma semicolon 1`, `#pragma newdecls required`, `<sourcemod>`, `<sdktools>`).
2. Coloca `l4d_nextcampaign.smx` en `left4dead2/addons/sourcemod/plugins/`.
3. (Opcional) Crea `left4dead2/addons/sourcemod/configs/nextcampaign_custom.cfg` para añadir campañas personalizadas.
4. Ajusta los valores generados automáticamente en `left4dead2/cfg/sourcemod/l4d_nextcampaign.cfg`.

## Configuración de campañas custom (`configs/nextcampaign_custom.cfg`)

```text
"CustomCampaigns"
{
	"mi_campana"
	{
		"name"    "Nombre de la Campana"
		"start"   "mapa_inicial"
		"finale"  "mapa_final"
		"prefix"  "prefijo_mapa"
	}
}
