# L4D2 AutoBhop (v3.1.0)

Plugin de AutoBhop direccional para **Left 4 Dead 2** con velocímetro HUD, estela visual, asistencia de *air-strafe*, reglas por equipo, cookies y menú de configuración.

## Comandos
- `!bhp` / `!bhop` — Activa o desactiva el AutoBhop.
- `!bhopmenu` — Abre el menú de configuración personal.
- `!bhophud` — Activa o desactiva el velocímetro HUD.
- `!givebhop <jugador>` *(Admin)* — Otorga o revoca AutoBhop.

## ConVars principales
- `sm_bhop_enable` (`1`) — Activa o desactiva el plugin.
- `sm_bhop_allow_all` (`0`) — `0` = solo Host/Admin, `1` = todos los jugadores.
- `sm_bhop_speed` (`20.0`) — Velocidad añadida en cada salto.
- `sm_bhop_maxspeed` (`500.0`) — Límite máximo de velocidad.
- `sm_bhop_hud_enable` (`1`) — Habilita el velocímetro HUD.
- `sm_bhop_trail_enable` (`1`) — Habilita la estela visual.
- `sm_bhop_airstrafe` (`1`) — Asistencia de dirección en el aire.
- `sm_bhop_team` (`0`) — `0` = todos, `1` = solo Supervivientes, `2` = solo Infectados.

## Instalación
1. Copia `plugins/l4d2_autobhop.smx` en `left4dead2/addons/sourcemod/plugins/`.
2. Reinicia el servidor o ejecuta `sm plugins load l4d2_autobhop`.
