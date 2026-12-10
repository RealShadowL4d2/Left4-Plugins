# Changelog — L4D2 Elevator Teleport Fix

Registro de cambios y notas de versión para **L4D2 Elevator Teleport Fix**.

---

## [3.1.0]

### Corregido y mejorado
- **Configuración unificada en `data/l4d_elevators.txt`**: Unificada la ruta de `!del_elevator` (`sm_del_elevator` / `Cmd_DeleteElevator`) con `data/l4d_elevators.txt` (`ELEVATOR_DATA_FILE`) para coincidir con `LoadElevatorConfig`, `!save_elevator` (`Cmd_SaveElevator`) y `!save_dest` (`Cmd_SaveDest`), recargando la configuración automáticamente tras eliminar.
- **Validación con `HasEntProp`**: Añadidas comprobaciones `HasEntProp` antes de acceder a propiedades de entidades (como `m_iHammerID`, `m_vecOrigin`, `m_vecMins`, `m_vecMaxs` y propiedades de jugador/entidad) para evitar errores en tiempo de ejecución.
- **Corrección de `EntRefToEntIndex`**: Corregido el uso de `EntRefToEntIndex` en `Activate_ElevatorTeleport` y `OnElevatorLocked` para validar que el índice de entidad siga siendo válido antes de enviar entradas (`AcceptEntityInput`) o crear la partícula orbital.
- **Limpieza en `OnPluginEnd`**: Añadida limpieza completa en `OnPluginEnd` (así como en `OnMapEnd` y `OnClientDisconnect`) para cerrar timers activos, eliminar la partícula orbital e indicador `env_instructor_hint` y restaurar el estado de invulnerabilidad (`g_bGodActive`).
- **Posición real y rescate unificado**: Añadido `GetEntityCenterPos` para calcular el centro real de entidades brush en `AreAllSurvivorsNearElevator`, `CreateOrbitParticle` y `Timer_OrbitParticle`; unificado `ReviveHangedSurvivors` mediante `L4D_ReviveSurvivor` para supervivientes colgados del borde e incapacitados.
- **Flujo exclusivo para L4D2 y retorno de comandos**: Unificado el flujo al motor de Left 4 Dead 2, limpiado el tag `int userid` en `Timer_RecordatorioComando` y añadido retorno `Plugin_Handled` en `!save_elevator` y `!save_dest`.

---

## [3.0.0]

### Añadido
- **Ascensores personalizados por mapa (`data/l4d_elevators.txt`)**: Soporte para guardar y gestionar botones y destinos personalizados por mapa mediante los comandos `!save_elevator` (`sm_save_elevator`), `!save_dest` (`sm_save_dest`) y `!del_elevator` (`sm_del_elevator`).
- **Teletransporte forzado**: Comando `!tp_elevator_now` (`sm_tp_elevator_now`) para ejecutar el teletransporte del ascensor de forma inmediata.
- **Cuenta regresiva y mejoras de juego**: Aceleración por cercanía (`l4d_elevator_teleport_fast`), reanimación automática de incapacitados (`l4d_elevator_teleport_revive_incap`), control de bots (`l4d_elevator_teleport_bots`), invulnerabilidad temporal (`l4d_elevator_teleport_god`), indicador `env_instructor_hint` y partículas orbitales/de llegada.
