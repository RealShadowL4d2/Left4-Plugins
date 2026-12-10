# Changelog - L4D2 AutoBhop

## v3.1.0
- Soporte completo de AutoBhop direccional con aceleración progresiva y límite de velocidad (`sm_bhop_speed`, `sm_bhop_maxspeed`).
- Asistencia de *air-strafe* configurable (`sm_bhop_airstrafe`, `sm_bhop_airstrafe_rate`).
- Velocímetro HUD y racha de saltos (`!bhophud`).
- Estela luminosa según velocidad (`sm_bhop_trail_enable`, `sm_bhop_trail_minspeed`).
- Reglas por equipo (`sm_bhop_team`), soporte para Tank (`sm_bhop_tank`), vida mínima (`sm_bhop_min_hp`) y modo solo adrenalina (`sm_bhop_adrenaline_only`).
- Preferencias guardadas con `clientprefs` (cookies) y menú interactivo (`!bhopmenu`).
- Validaciones `HasEntProp` y limpieza de estados al morir, cambiar de equipo, desconectar, fin de ronda/mapa y descarga del plugin.
