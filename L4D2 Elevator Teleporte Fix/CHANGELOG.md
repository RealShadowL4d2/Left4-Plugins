# Changelog

## [3.1.0]

### Corregido
* Unificada la ruta de `Cmd_DeleteElevator` a `data/l4d_elevators.txt` (`ELEVATOR_DATA_FILE`) para coincidir con `LoadElevatorConfig`, `Cmd_SaveElevator` y `Cmd_SaveDest`, recargando la configuración tras borrar.
* Corregido el uso de `EntRefToEntIndex` en `Activate_ElevatorTeleport` y `OnElevatorLocked` para validar el índice de entidad antes de enviar entradas (`AcceptEntityInput`) o crear la partícula orbital.
* Añadido `GetEntityCenterPos` para obtener la posición real de entidades brush en `AreAllSurvivorsNearElevator`, `CreateOrbitParticle` y `Timer_OrbitParticle`.
* Unificado `ReviveHangedSurvivors` con `L4D_ReviveSurvivor` para colgados del borde e incapacitados.
* Añadida limpieza en `OnMapEnd`, `OnPluginEnd` y `OnClientDisconnect` para timers, partícula orbital, `env_instructor_hint` e invulnerabilidad (`g_bGodActive`), además de retornar `Plugin_Handled` en `Cmd_SaveElevator` y `Cmd_SaveDest`.
* Unificado el flujo al motor de Left 4 Dead 2 y limpiado el tag `int userid` en `Timer_RecordatorioComando`.

## [3.0.0]

### Añadido
* Soporte de guardado de botón (`sm_save_elevator`) y destino (`sm_save_dest`) por mapa en `data/l4d_elevators.txt`.
* Cuenta regresiva con `sm_tp_elevator_now`, aceleración por cercanía (`l4d_elevator_teleport_fast`), revivir incapacitados (`l4d_elevator_teleport_revive_incap`), control de bots (`l4d_elevator_teleport_bots`), invulnerabilidad temporal (`l4d_elevator_teleport_god`), indicador `env_instructor_hint` y partícula orbital/llegada.
