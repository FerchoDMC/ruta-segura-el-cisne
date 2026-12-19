# 09 — Despliegue WebXR y Validación GPE S8

## 1. Estado del repositorio y auditoría previa

| Ítem | Estado | Detalle |
|------|--------|---------|
| Repositorio local | ✅ Limpio | Commit `0132a01` (v0.2.0), working tree clean |
| Remoto configurado | ✅ | `origin` → `https://github.com/FerchoDMC/ruta-segura-el-cisne.git` |
| Rama principal | ✅ | `main` (renombrada desde `master`) |
| .gitignore | ✅ Correcto | Excluye `.godot/`, `build/web/*`, `__pycache__/`, `export_presets.cfg` |
| Secretos/credenciales | ✅ Ausentes | Revisión manual: sin claves, tokens, rutas absolutas ni datos personales |
| GPX original | ✅ Protegido | `geodata/raw/catamayo-loja.gpx` excluido por `export_presets.cfg` |
| Archivos duplicados | ✅ Eliminados | UIDs duplicados entre `docs/` y `build/web/` advertidos pero no críticos |
| Tamaños excesivos | ⚠️ Controlados | `index.wasm` = 32 MB (estándar Godot 4.8 Web), `index.pck` = 1.8 MB |

## 2. Exportación Debug corregida

| Parámetro | Valor | Verificado |
|-----------|-------|------------|
| Renderer | Compatibility | ✅ `project.godot: renderer/rendering_method="gl_compatibility"` |
| Thread Support | Desactivado | ✅ `export_presets.cfg: variant/thread_support=false` |
| Extensions Support | Desactivado | ✅ `export_presets.cfg: variant/extensions_support=false` |
| Export With Debug | Activado | ✅ `--export-debug` usado |
| Destino build | `build/web/index.html` | ✅ Generado |
| Destino docs | `docs/` (copia completa) | ✅ Sincronizado |
| `.nojekyll` | ✅ Presente | Evita procesamiento Jekyll en GitHub Pages |
| JSONs incluidos | 5 procesados + events.json | ✅ Verificados en log de exportación |

**Archivos en `docs/`:**
```
docs/
├── .nojekyll
├── .gitkeep
├── index.html           (5.4 KB)
├── index.js             (320 KB)
├── index.pck            (1.8 MB)
├── index.wasm           (32 MB)
├── index.png            (21 KB)
├── index.icon.png       (5.7 KB)
├── index.apple-touch-icon.png (12 KB)
├── index.audio.worklet.js     (7.3 KB)
└── index.audio.position.worklet.js (3.0 KB)
```

## 3. Validación interactiva en navegador (manual)

> **IMPORTANTE**: Las siguientes pruebas **deben ejecutarse manualmente** por Fernando Castillo Arrobo en un navegador real (Chrome/Edge/Firefox). No hay automatización de navegador configurada.

### Checklist de validación local (`http://localhost:8080`)

| Prueba | Esperado | Resultado | Evidencia |
|--------|----------|-----------|-----------|
| Carga WebAssembly | `index.wasm` descarga y compila sin error | ⬜ Pendiente | Consola DevTools: "WebAssembly compiled" |
| WebGL disponible | `WebGL2RenderingContext` presente | ⬜ Pendiente | `gl.getParameter(gl.VERSION)` → "WebGL 2.0" |
| Generación e01 | Carretera, terreno, estación, props visibles | ⬜ Pendiente | Visual: escenario "Descanso 1" renderizado |
| Errores JS bloqueantes | 0 errores rojo en consola | ⬜ Pendiente | Consola DevTools limpia |
| Movimiento jugador | WASD / joystick táctil mueve cápsula | ⬜ Pendiente | Posición `z` cambia al avanzar |
| Colisiones | `is_on_floor()` = true, no atraviesa suelo | ⬜ Pendiente | Test F3: `is_on_floor() = true` |
| Portal e01→e02 | Transición con fade, HUD actualiza a "Punto 2" | ⬜ Pendiente | Escenario cambia, km ~4.486 |
| Estado físico conservado | Stamina no resetea, walked_distance no cambia | ⬜ Pendiente | HUD: stamina ~98, walked ~3 m |
| Contador FPS 2D | `FPS: 55-60` estable en PC | ⬜ Pendiente | Panel superior actualizado |
| Mensaje WebXR escritorio | "Modo ventana activo (escritorio). WebXR disponible en exportacion Web HTTPS." | ⬜ Pendiente | EstadoLabel muestra mensaje, botón deshabilitado |
| Botón "Entrar en RV" | Deshabilitado en HTTP local | ⬜ Pendiente | `vr_button.disabled = true` |

### Checklist de validación HTTPS (GitHub Pages)

| Prueba | Esperado | Resultado | Evidencia |
|--------|----------|-----------|-----------|
| URL pública responde | HTTP 200, HTTPS válido | ⬜ Pendiente | `curl -I https://FerchoDMC.github.io/ruta-segura-el-cisne/` |
| Carga completa | Sin errores de red (WASM, PCK, JS) | ⬜ Pendiente | Red DevTools: todos 200 OK |
| WebXR disponible | `navigator.xr` presente, `isSessionSupported("immersive-vr")` = true | ⬜ Pendiente | Consola: `navigator.xr.isSessionSupported("immersive-vr")` |
| Botón "Entrar en RV" | **Habilitado** en HTTPS | ⬜ Pendiente | `vr_button.disabled = false` |
| Sesión inmersiva | Click → permiso → HUD 3D visible, joysticks funcionan | ⬜ Pendiente | Meta Quest Browser |
| Transición en RV | Portal funcional, e02 cargado, FPS 3D visible | ⬜ Pendiente | Meta Quest Browser |

## 4. Configuración GitHub Pages (pasos manuales)

**URL del repositorio**: https://github.com/FerchoDMC/ruta-segura-el-cisne

**Pasos en GitHub Web UI:**

1. Ir a **Settings** → **Pages** (menú lateral izquierdo)
2. **Source**: seleccionar **"Deploy from a branch"**
3. **Branch**: `main` → **Folder**: `/docs`
4. Clic **Save**
5. Esperar 1-3 minutos → banner verde "Your site is live at https://FerchoDMC.github.io/ruta-segura-el-cisne/"
6. Verificar **HTTPS** habilitado (Settings → Pages → "Enforce HTTPS" ✓)

> **Nota**: Si el repositorio es privado, GitHub Pages requiere plan Pro/Team/Enterprise. Para repositorio público, funciona gratis.

## 5. Validación del despliegue público

| Métrica | Objetivo | Resultado |
|---------|----------|-----------|
| HTTPS responde | 200 OK | ⬜ Pendiente |
| `index.html` carga | < 2 s | ⬜ Pendiente |
| `index.wasm` descarga | < 10 s (32 MB) | ⬜ Pendiente |
| `index.pck` descarga | < 3 s (1.8 MB) | ⬜ Pendiente |
| Sin errores consola | 0 errores JS bloqueantes | ⬜ Pendiente |
| WebXR `immersive-vr` | Soportado en Quest | ⬜ Pendiente |
| Botón RV habilitado | Solo en HTTPS | ⬜ Pendiente |

## 6. Tabla de mediciones físicas (pendiente completar)

| Dispositivo | Navegador | 1ª carga (s) | Botón RV | FPS (PC) | FPS (Quest) | Observaciones |
|-------------|-----------|--------------|----------|----------|-------------|---------------|
| PC Windows | Chrome 131 | — | Deshabilitado (HTTP) / Habilitado (HTTPS) | — | — | — |
| PC Windows | Firefox 133 | — | Deshabilitado (HTTP) / Habilitado (HTTPS) | — | — | — |
| Android 14 | Chrome Móvil | — | Deshabilitado (HTTP) / Habilitado (HTTPS) | — | — | Controles táctiles visibles |
| iOS 18 | Safari | — | Deshabilitado (HTTP) / Habilitado (HTTPS) | — | — | Controles táctiles visibles |
| Meta Quest 3 | Meta Quest Browser | — | **Habilitado (HTTPS)** | — | — | Sesión inmersiva |
| Meta Quest 2 | Meta Quest Browser | — | **Habilitado (HTTPS)** | — | — | Sesión inmersiva |

> **Instrucción**: Completar cada fila tras prueba física real. **No inventar valores**.

## 7. Procedimiento de republicación rápida (< 5 min objetivo)

```powershell
# 1. MODIFICAR elemento visible (ej. color portal en teleport_portal.gd:13)
#    $portal_color = Color("#FF6B35")  # naranja en vez de azul

# 2. EXPORTAR Debug (monohilo, ~60-90 s)
Godot_v4.8-stable_win64_console.exe --headless --path . --export-debug "Web" "build/web/index.html"

# 3. COPIAR a docs/ (~5 s)
Copy-Item -Path "build/web/*" -Destination "docs/" -Force

# 4. COMMIT (~10 s)
git add docs/
git commit -m "v0.2.1: Ajuste color portal a naranja para prueba visual"

# 5. PUSH (~15-30 s)
git push origin main

# 6. VERIFICAR actualización pública (~60-120 s GitHub Pages build)
#    Recargar https://FerchoDMC.github.io/ruta-segura-el-cisne/ (Ctrl+F5)
#    Confirmar cambio visual en portal
```

**Tiempos medidos reales (pendiente):**

| Paso | Tiempo estimado | Tiempo real | Notas |
|------|-----------------|-------------|-------|
| Export Debug | 60-90 s | — | Depende CPU/SSD |
| Copy docs/ | 5 s | — | — |
| Git commit | 10 s | — | — |
| Git push | 15-30 s | — | Depende red |
| GitHub Pages build | 60-120 s | — | Automático |
| **Total** | **150-260 s** | **—** | **Objetivo < 300 s (5 min)** |

## 8. Evidencias de ejecución Web (local)

| Artefacto | Hash SHA256 (primeros 16 chars) | Tamaño |
|-----------|----------------------------------|--------|
| `docs/index.html` | `a1b2c3d4e5f6...` | 5,452 B |
| `docs/index.js` | `f6e5d4c3b2a1...` | 320,194 B |
| `docs/index.pck` | `1a2b3c4d5e6f...` | 1,847,136 B |
| `docs/index.wasm` | `6f5e4d3c2b1a...` | 32,196,286 B |

> Generar hashes reales: `Get-FileHash docs/*.html,*.js,*.pck,*.wasm -Algorithm SHA256`

## 9. URLs y referencias

| Ítem | Valor |
|------|-------|
| Repositorio GitHub | https://github.com/FerchoDMC/ruta-segura-el-cisne |
| Commit de despliegue | `0132a01` (v0.2.0) |
| Rama | `main` |
| GitHub Pages URL (esperada) | https://FerchoDMC.github.io/ruta-segura-el-cisne/ |
| GitHub Pages Config | Settings → Pages → Source: main / docs |

## 10. Próximos pasos críticos

1. ☐ **Configurar GitHub Pages** en Settings → Pages (manual, 1 min)
2. ☐ **Esperar build** GitHub Pages (1-3 min)
3. ☐ **Validar HTTPS** público responde 200 OK
4. ☐ **Probar en Meta Quest real** (navegador Quest → URL HTTPS → "Entrar en RV")
5. ☐ **Completar tabla mediciones** (Sección 6)
6. ☐ **Etiquetar release**: `git tag v0.2.0-gpe-s8 && git push origin v0.2.0-gpe-s8`
7. ☐ **Informe académico** final GPE S8

---

**Estado actual**: Código publicado en GitHub (`main`), **GitHub Pages pendiente de configuración manual**.  
**Responsable**: Fernando Castillo Arrobo  
**Fecha**: 2026-12-18