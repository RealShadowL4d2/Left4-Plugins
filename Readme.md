# Left4-Plugins

Colección de plugins en **SourceMod / SourcePawn** y configuraciones para **Left 4 Dead 2**, desarrollados por **RealShadowL4d2** para servidores locales, escucha (*listen server*) y dedicados.

---

## 📦 Contenido del repositorio

### Plugins de SourceMod
- **Autobhop**
- **L4D2 EPIC KILL REWARDS**
- **L4D2 Elevator Teleporte Fix**
- **L4D2 Items Pass**
- **L4D2 NextCamPaign**
- **L4d2 Witch Boss**

### Configuración incluida (`autoexec.cfg`)
El archivo `autoexec.cfg` incluye ajustes listos para usar:
- **Mira fija**: `cl_crosshair_dynamic 0` para mantener la mira estática.
- **Modo limpio con la tecla `z`**: alterna la visibilidad del arma en pantalla (`r_drawviewmodel`) y del HUD (`cl_drawhud`) mediante el alias `modo_limpio`.
- **Configuración de FastDL**: habilita las descargas del servidor (`sv_allowdownload 1`, `sv_allowupload 1`, `sv_consistency 0`) apuntando a la URL de FastDL.

---

## 🌐 URL de FastDL

```text
https://realshadowl4d2.github.io/l4d2-fastdl/fastdl/
```

---

## 🛠️ Instalación rápida

1. **Plugins de SourceMod**
   - Asegúrate de tener instalados **MetaMod:Source** y **SourceMod** en tu servidor/juego.
   - Copia los archivos `.smx` (y los archivos adicionales que requiera cada plugin) dentro de:
     ```text
     left4dead2/addons/sourcemod/plugins/
     ```
   - Reinicia el servidor o cambia de mapa para cargar los plugins.

2. **Archivo de configuración (`autoexec.cfg`)**
   - Copia `autoexec.cfg` en la carpeta:
     ```text
     left4dead2/cfg/autoexec.cfg
     ```
   - El archivo se ejecutará automáticamente al iniciar Left 4 Dead 2 (también puedes cargarlo manualmente desde la consola con `exec autoexec.cfg`).
