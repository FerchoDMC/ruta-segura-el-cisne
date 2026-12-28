# CisneGo — App Móvil Offline-First (Flutter)

Aplicación móvil del proyecto integrador **Ruta Segura El Cisne (Tema 7 — UIDE Semestre 6, Grupo 1)** en la rama `feature-home`, utilizando la identidad visual oficial **Cumbre Villonaco** y el logotipo **Sello del Alba**.

## Qué incluye esta rama (`feature-home`)
- **Identidad visual oficial:** Paleta `Cumbre Villonaco` (Modo Día + Modo Madrugada `5:00 AM` + Modo Adulto Mayor 60–80 con escala `1.22×` y bordes reforzados) y SVGs `Sello del Alba` (`assets/branding/`).
- **Acceso inmediato sin login obligatorio (LOPDP Art. 21):** `V01 · Bienvenida y Descarga Offline` permite entrar directo al mapa en Modo Invitado (seguro para 12–17 años y sin fricción para adultos mayores).
- **Home del Peregrino (`V03 · Mapa E50` + `V04 · Detalle de Estación`):**
  - Mapa `flutter_map` con los **2.724 puntos reales** de `catamayo-loja.gpx` (`assets/geodata/route.json`) y las **14 estaciones reales** (`scenarios.json`) embebidas para operar al 100% sin señal.
  - Sincronización con Supabase (`GET /functions/v1/sync-bundle`) verificando `checksum_sha256` y guardando en **Hive cifrado con AES-256** (`HiveAesCipher` + llave en Android Keystore / iOS Keychain).
  - Detección de GPS simulado (`Position.isMocked`) anti-spoofing.
  - Barra inferior fija con las **4 pestañas validadas en UX/UI** (`Recorrido`, `Consejos`, `Ayuda`, `Perfil`).

## Cómo ejecutarlo localmente (con Flutter SDK instalado)

```bash
cd mobile_cisnego
flutter create . --platforms=android,ios --org ec.edu.uide
flutter pub get
flutter run \
  --dart-define=SUPABASE_URL=https://unlerugkbhdrsfrkalxa.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_eK_ISGXAwg-mX4FXekPqHQ_OFENUjSw
```

Para compilar APK release ofuscado (Ciberseguridad OWASP MASVS):
```bash
flutter build apk --release --obfuscate --split-debug-info=build/symbols \
  --dart-define=SUPABASE_URL=https://unlerugkbhdrsfrkalxa.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_eK_ISGXAwg-mX4FXekPqHQ_OFENUjSw
```
