# 13 — Validación de Fase 3 (`v0.3.0-dev`)

**Fecha de ejecución:** 2026-12-19  
**Rama:** `feature/v0.3.0-survival-inventory`  
**Commit base:** `e669478`  
**Godot:** `Godot_v4.8-stable_win64_console.exe` (`4.8.stable.official.6b1d9928d`)  
**Python:** pruebas unitarias con `py -m unittest discover -s tests -v`

> Todos los resultados de este documento corresponden a ejecuciones reales locales. No se realizaron pruebas físicas en Meta Quest, Android ni navegador real.

---

## 1. Commits atómicos de la rama

| Hash | Mensaje |
| :--- | :--- |
| `4871324db85ecb77a49849fc5f91a89d377dd522` | `feat(objetos): agregar catalogo, iconos y modelos low-poly` |
| `294b7fd7a8dc681062eac1d0c8f938e8e096d4fb` | `feat(supervivencia): centralizar configuracion e integrar inventario en estado fisico` |
| `9fef4d6a11552604bbd6f7c124a9051be56de33e` | `feat(ui): ampliar HUD con inventario, avisos y controles tactiles; agregar panel XR` |
| `4e4768ffd116253c5a379e53f13962dcbb5d1779` | `feat(interaccion): integrar objetos, descanso, portal y panel XR en escena principal` |
| `2650282f20b47a0f18c8a3f24a98f551c5cf2b24` | `test(fase3): agregar suites de inventario, supervivencia e integracion` |

El commit de documentación se añade al cierre de la rama y su hash se reporta en la entrega.

## 2. Importación del proyecto

Comando:

```powershell
Godot_v4.8-stable_win64_console.exe --headless --path . --import --quit
```

Resultado real: finalizó sin errores de carga/importación. Se emitieron únicamente avisos preexistentes de UID duplicado entre `res://docs/index*.png` y `res://build/web/index*.png` (archivos no modificados en esta fase).

## 3. Pruebas automatizadas finales

| Suite | Comando (script en `tests/`) | Resultado real | Salida |
| :--- | :--- | :---: | :---: |
| Python geoespacial | `py -m unittest discover -s tests -v` | **4/4 OK** (`Ran 4 tests in 0.018s`) | `0` |
| Fase 1 Godot | `test_fase1_godot.gd` | **24/24 PASS**, `fallos = 0` | `0` |
| Física Hotfix 1.1 | `test_fisica_hotfix11.gd` | **24/24 PASS**, `fallos = 0` | `0` |
| Fase 3 — Inventario | `test_fase3_inventario.gd` | **110/110 PASS**, `fallos = 0` | `0` |
| Fase 3 — Supervivencia | `test_fase3_supervivencia.gd` | **58/58 PASS**, `fallos = 0` | `0` |
| Fase 3 — Integración | `test_fase3_integracion.gd` | **182/182 PASS**, `fallos = 0` | `0` |

Cada suite Godot se ejecutó con:

```powershell
Godot_v4.8-stable_win64_console.exe --headless --path . --script res://tests/<suite>.gd
```

En las cinco suites Godot el conteo de `SCRIPT ERROR` fue `0` y en las suites nuevas no se registraron `FAIL`.

### Cobertura destacada

- **Inventario:** carga del catálogo (7 objetos), iconos SVG originales, modelos instanciables, estado inicial vacío, 6 espacios, `8.0 kg`, duplicados por UID, mismo tipo con UID distinto, rechazo por espacios y por peso, consumo con tope 100, no consumibles, eliminación y configurabilidad.
- **Supervivencia:** estado inicial `100/70/75/0`, límites `0–100`, fórmula de velocidad y consumo por peso (ratio 0.5 y 1.0), desgaste por metro, penalización por resistencia baja, independencia de FPS, ausencia de recuperación pasiva, descanso explícito por `delta` en dos frecuencias, consumo, portal sin desgaste y configuración personalizada.
- **Integración real en escena:** `InputMap` PC (`E`, `I`, `1–6`, `F`, `G`, `T`), HUD 2D con 6 espacios/iconos/avisos textuales, descanso en zona de `e01`, recuperación en tiempo real, cancelaciones (movimiento, salida, teletransporte, portal), estación `e02` con 11 suministros y UIDs únicos, modelos 3D instanciados, límites de peso y espacios con los datos reales de la estación, soltado seguro, persistencia al regenerar, recogida de objeto soltado, panel XR bajo demanda anclado al mundo sin alterar la rotación de `XRCamera3D`, controles XR simulados por señales de controladores y controles táctiles por botones del HUD.

## 4. Verificación de no regresión y restricciones

| Verificación | Resultado real |
| :--- | :--- |
| `git diff --name-only -- docs geodata` | Vacío (0 archivos modificados) |
| Datos geográficos procesados / GPX | Sin cambios |
| `SafeSpawnResolver` y colisiones | Sin cambios; suites Fase 1 y Física 24/24 |
| Velocidad base de locomoción | `3.2 m/s` verificada en pruebas |
| `docs/` publicación estable | Sin modificar, sin copiar build nuevo |
| Fusión con `main` / push remoto | No realizado |

## 5. Build local de revisión

Comando ejecutado:

```powershell
Godot_v4.8-stable_win64_console.exe --headless --path . --export-debug "Web" "build/review-v0.3.0/index.html"
```

Resultado real: **salida `0`**, duración medida **5.73 s**, preset `Web` monohilo con renderizador `Compatibility` y modo Debug. El destino `build/review-v0.3.0/` está ignorado por Git y no se copió a `docs/`.

### Artefactos generados

| Archivo | Bytes | SHA-256 (primeros 16 hex) |
| :--- | ---: | :--- |
| `index.html` | 5,452 | `4ddabcfc0c2ec974` |
| `index.js` | 320,194 | `b7f6d9d0d8611ef2` |
| `index.pck` | 1,956,352 | `5b6fd099a46b4e72` |
| `index.wasm` | 32,196,286 | `90945496878119c8` |
| `index.png` | 21,443 | `3cb4495c0b98dfbe` |
| `index.icon.png` | 5,687 | `bf68dd0bf74c96e9` |
| `index.apple-touch-icon.png` | 11,928 | `4de9a93ef69d22e5` |
| `index.audio.worklet.js` | 7,298 | `5b476a9c9ce642c0` |
| `index.audio.position.worklet.js` | 2,968 | `9563a71ccf01e408` |

La exportación emitió únicamente los avisos preexistentes de UID duplicado entre `docs/` y `build/web/`; no hubo errores.

## 6. Validación pendiente (no ejecutada / no afirmada)

| Ítem | Estado | Motivo |
| :--- | :---: | :--- |
| Revisión visual interactiva con `F5` | Pendiente | Requiere sesión interactiva con render |
| Carga del build en navegador de escritorio | Pendiente | No se abrió navegador real en esta validación |
| Carga del build en Chrome/Edge/Firefox con WebGL2 | Pendiente | Sin automatización de navegador configurada |
| Controles táctiles en Android/iOS físico | Pendiente | Sin dispositivo físico disponible |
| WebXR inmersivo en Meta Quest 2/3 | Pendiente | Sin visor físico; nombres de acciones XR no verificados en runtime real |
| Ajuste fino de UI/legibilidad en visor | Pendiente | Requiere sesión XR física |
| Publicación GitHub Pages / merge a `main` | No autorizado | Requiere revisión y autorización posterior |

No se debe interpretar ninguna ejecución headless como prueba física en Meta Quest. Los resultados de esta fase son evidencia automatizada local y build generado, no validación de hardware.
