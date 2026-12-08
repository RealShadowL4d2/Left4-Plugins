# Changelog

## [5.1.0]

### Cambiado
* Mejorada `DetectCampaignAndFinale` para evaluar primero coincidencias exactas de mapa final (`g_sCampFinale`), luego mapas iniciales exactos (`g_sCampStart`) y finalmente prefijos (`g_sCampPrefix`) ordenados por mayor longitud.
* Calculado el porcentaje de aprobación de `Handler_CampaignVoteResult` sobre `num_clients` (`quorum`) y limpiado `g_iVoteTargetIdx` al cerrar la votación.
* Extraída la función auxiliar `AppendCampaignEntry` en `LoadAllCampaigns` para evitar duplicación al cargar campañas oficiales y personalizadas.
* Limpiado `g_bHasVotedFinale` en `Event_RoundStart` y eliminada la variable local sin usar en `AskPluginLoad2`.

## [5.0.0]

### Añadido
* Rotación secuencial (`sm_next_mode 0`) y aleatoria con historial sin repetir (`sm_next_mode 1`, `sm_next_history_size`).
* Votación post-final de 4 candidatos (`sm_next_finale_vote`) y votación de jugadores mediante `sm_votenext` / `sm_votecamp`.
* Carga de campañas personalizadas desde `configs/nextcampaign_custom.cfg` con validación de mapas (`IsMapValid`).
* Comandos de usuario (`sm_next`, `sm_campaigns`, `sm_campanas`, `sm_votenext`, `sm_votecamp`) y administración (`sm_setnext`, `sm_forcenext`).
* Banner de bienvenida por mapa (`sm_next_banner`), sonido de cuenta regresiva (`sm_next_sound`) y reinicio por servidor vacío (`sm_next_empty_reset_time`).
