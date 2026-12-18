# 00 — Diagnóstico del Entorno y Workspace

**Proyecto:** Ruta Segura El Cisne  
**Fase:** Fase 0 — Inicialización del proyecto y diagnóstico geoespacial  
**Responsable técnico:** Fernando Castillo Arrobo  
**Fecha de diagnóstico:** 2026-12-18  

---

## 1. Resumen ejecutivo

El entorno de desarrollo cuenta con las herramientas base necesarias (Windows 10/11 64-bit, Godot 4.8 estable, Python 3.15.2, Git 2.56.1 y Blender 5.3.1), pero **requiere acciones de configuración antes de iniciar la compilación y exportación WebXR**:

1. **Plantillas de exportación Web de Godot 4.8 instaladas y verificadas** en `C:\Users\ferch\AppData\Roaming\Godot\export_templates\4.8.stable\` (`8` archivos: Web, Web con extensiones, monohilo y monohilo con extensiones, en variantes `debug` y `release`).
2. **Herramientas fuera del `PATH` del sistema:** Godot 4.8 está en `Downloads` y Blender 5.3.1 en `Program Files`, sin entradas en el `PATH`. Python 3.15.2 se ejecuta vía `py` o ruta absoluta, mientras que `python.exe` en `WindowsApps` corresponde al alias de Microsoft Store.
3. **Repositorio Git local inicializado:** El workspace `C:\Users\ferch\Desktop\Simulacion` cuenta con repositorio Git local (`.gitignore` y commits de referencia), pendiente únicamente de vincular remoto en GitHub cuando se autorice la publicación.
4. **Archivo GPX copiado al proyecto:** El archivo original `catamayo-loja.gpx` se encontraba únicamente en `Downloads` (junto a un duplicado idéntico `catamayo-loja (1).gpx`). Se copió sin modificaciones a `geodata/raw/catamayo-loja.gpx` para garantizar reproducibilidad.

---

## 2. Inventario verificado del entorno

| Componente | Estado | Versión / Ruta observada | Notas / Acción requerida |
| :--- | :--- | :--- | :--- |
| **Sistema Operativo** | Verificado | `Microsoft Windows NT 10.0.26300.0` (64-bit) | Entorno local de desarrollo. |
| **Godot Engine** | Instalado (no en `PATH`) | `4.8.stable.official.6b1d9928d`<br>`C:\Users\ferch\Downloads\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64.exe` y `Godot_v4.8-stable_win64_console.exe` | Mover o fijar ruta estable (opcional) y verificar compatibilidad de exportación WebXR. |
| **Plantillas de exportación** | **Instaladas y verificadas** | `C:\Users\ferch\AppData\Roaming\Godot\export_templates\4.8.stable\` (`8` archivos `.zip`: `web_*`, `web_dlink_*`, `web_nothreads_*`, `web_dlink_nothreads_*`) | Listas para exportación Web monohilo (`variant/thread_support=false`). |
| **Python** | Instalado | `Python 3.15.2` (`pip 26.2.2`)<br>`C:\Users\ferch\AppData\Local\Python\pythoncore-3.15-64\python.exe` | Accesible mediante `py`. Sin paquetes geoespaciales externos (`pyproj` no requerido; procesador implementado con biblioteca estándar). |
| **Git** | Instalado (en `PATH`) | `git version 2.56.1.windows.2`<br>`C:\Program Files\Git\cmd\git.exe` | Listo para usar. |
| **Blender** | Instalado (no en `PATH`) | `Blender 5.3.1`<br>`C:\Program Files\Blender Foundation\Blender 5.3\blender.exe` | Disponible para modelado low-poly estilizado (exportación `.glb`/`.gltf`). |
| **Directorio de trabajo** | Inicializado en Fase 0 | `C:\Users\ferch\Desktop\Simulacion` | Estaba vacío (`0` archivos). Se creó la estructura modular base. |
| **Repositorio Git / Remoto** | **No inicializado** | `fatal: not a git repository` | Ejecutar `git init`, configurar `.gitignore` y vincular repositorio remoto en GitHub para GitHub Pages. |
| **Fuente GPX** | Verificado y copiado | `geodata/raw/catamayo-loja.gpx` (`362,571` bytes)<br>SHA-256: `AAC54FD7888F0AA11BFE193469E15B21A323791024F778961C23C912405764B1` | Idéntico al archivo en `C:\Users\ferch\Downloads\catamayo-loja.gpx`. |

---

## 3. Dependencias requeridas antes de GPE S8

1. **Plantillas de exportación de Godot 4.8 (`4.8.stable`)** para exportación Web (sin Thread Support para compatibilidad directa con GitHub Pages sin cabeceras COOP/COEP).
2. **Repositorio GitHub + GitHub Pages** (rama `main` carpeta `/docs` o GitHub Actions) para servir la compilación WebXR sobre **HTTPS** obligatorio.
3. **Dispositivo Meta Quest** en la misma red o con acceso HTTPS público para pruebas reales de WebXR (no se asume funcionamiento en visor hasta ejecutar prueba física).

---

## 4. Riesgos y bloqueantes detectados

| ID | Riesgo / Bloqueante | Severidad | Mitigación |
| :--- | :--- | :--- | :--- |
| **B-01** | Ausencia de plantillas de exportación en Godot 4.8 | **Resuelto** | Plantillas `4.8.stable` instaladas y verificadas en `%APPDATA%\Godot\export_templates\4.8.stable\`. |
| **B-02** | Sin repositorio remoto ni publicación HTTPS | **Alta (Bloqueante WebXR)** | WebXR requiere contexto seguro (`https://` o `localhost`). Crear repositorio en GitHub y habilitar Pages sobre `/docs` o workflow CI. |
| **R-01** | `Thread Support` en exportación Web | **Media** | GitHub Pages no permite configurar cabeceras `Cross-Origin-Opener-Policy` / `Cross-Origin-Embedder-Policy` de forma nativa. Exportar **sin Thread Support**. |
| **R-02** | Alias `WindowsApps\python.exe` | **Baja** | Invocar siempre `py` o la ruta explícita de Python 3.15.2 en scripts locales. |
| **R-03** | Pruebas en Meta Quest pendientes | **Media** | No validar WebXR únicamente en escritorio; planificar sesión de prueba real en visor vía URL HTTPS de GitHub Pages. |
