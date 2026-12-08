# [L4D2] Elevator Teleport

Plugin de SourceMod para **Left 4 Dead 2** que gestiona la cuenta regresiva, el teletransporte hacia el ascensor o destino configurado, el rescate de supervivientes colgados o incapacitados, la liberación de infectados especiales que sujetan jugadores y el guardado de ascensores personalizados por mapa.

## Características

* **Cuenta regresiva y teletransporte:** Inicia un contador al activar el botón o disparador del ascensor (`l4d_elevator_teleport_time`) y teletransporta a los supervivientes con efectos visuales (`st_elmos_fire`) y sonido.
* **Aceleración por cercanía (`Fast Trigger`):** Reduce el tiempo restante a 3 segundos si todos los supervivientes válidos están cerca del ascensor (`l4d_elevator_teleport_fast`).
* **Rescate y liberación:** Libera a supervivientes agarrados por infectados especiales (`l4d_elevator_teleport_entire`) y levanta a supervivientes colgados del borde o incapacitados (`l4d_elevator_teleport_revive_incap`).
* **Invulnerabilidad temporal:** Otorga segundos de protección tras teletransportarse (`l4d_elevator_teleport_god`) con limpieza automática al desconectar, cambiar de mapa o terminar la ronda.
* **Soporte de bots:** Permite incluir o excluir bots supervivientes en el conteo y teletransporte (`l4d_elevator_teleport_bots`).
* **Ascensores personalizados por mapa:** Guarda el `HammerID` del botón (`!save_elevator`) y la coordenada de destino (`!save_dest`) en `addons/sourcemod/data/l4d_elevators.txt`, o elimina la configuración del mapa actual con `!del_elevator`.

## Instalación

1. Compila `l4d_elevator_teleport_fix.sp` a `l4d_elevator_teleport_fix.smx` (`#pragma semicolon 1`, `#pragma newdecls required`, `<sourcemod>`, `<sdktools>`, `<left4dhooks>`).
2. Coloca `l4d_elevator_teleport_fix.smx` en `left4dead2/addons/sourcemod/plugins/`.
3. Ajusta las ConVars generadas en `left4dead2/cfg/sourcemod/l4d_elevator_teleport.cfg`.
4. (Opcional) En un mapa sin soporte o con ascensor custom, apunta al botón y usa `!save_elevator`, luego párate en el punto de destino y usa `!save_dest`.

## Comandos

| Comando | Acceso | Descripción |
| :--- | :--- | :--- |
| `sm_save_elevator` (`!save_elevator`) | Admin (`ADMFLAG_ROOT`) | Guarda el `HammerID` del `func_button` al que apuntas para el mapa actual. |
| `sm_save_dest` (`!save_dest`) | Admin (`ADMFLAG_ROOT`) | Guarda tu posición actual (`dest_pos`) como destino de teletransporte del mapa actual. |
| `sm_del_elevator` (`!del_elevator`) | Admin (`ADMFLAG_ROOT`) | Elimina la configuración custom del mapa actual en `data/l4d_elevators.txt`. |
| `sm_tp_elevator_now` (`!tp_elevator_now`) | Admin (`ADMFLAG_GENERIC`) | Fuerza el teletransporte del ascensor de forma inmediata. |

## ConVars

| ConVar | Valor por defecto | Descripción |
| :--- | :--- | :--- |
| `l4d_elevator_teleport_enable` | `1` | Habilita (`1`) o deshabilita (`0`) el plugin. |
| `l4d_elevator_teleport_time` | `60.0` | Segundos de cuenta regresiva al activar el ascensor (`3.0` - `300.0`). |
| `l4d_elevator_teleport_entire` | `1` | Teletransporta y rescata a supervivientes colgados o sujetados (`0`/`1`). |
| `l4d_elevator_teleport_god` | `3.0` | Segundos de invulnerabilidad tras teletransportarse (`0.0` - `10.0`; `0` = desactivado). |
| `l4d_elevator_teleport_fast` | `1` | Acelera la cuenta regresiva a 3s si todos los supervivientes están cerca (`0`/`1`). |
| `l4d_elevator_teleport_revive_incap` | `1` | Levanta automáticamente a supervivientes incapacitados al teletransportar (`0`/`1`). |
| `l4d_elevator_teleport_bots` | `1` | Incluye (`1`) o excluye (`0`) bots supervivientes en el teletransporte y conteo. |
