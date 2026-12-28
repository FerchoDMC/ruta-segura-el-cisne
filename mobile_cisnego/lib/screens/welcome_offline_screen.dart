import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';

import '../config/app_config.dart';
import '../providers/app_state_provider.dart';
import '../theme/cumbre_villonaco_theme.dart';

/// V01 · Bienvenida y Descarga Offline (Acceso inmediato en Modo Invitado, cero login obligatorio).
/// Cumple LOPDP Art. 21 para menores de 12–17 años y accesibilidad inmediata para adultos mayores.
class WelcomeOfflineScreen extends StatelessWidget {
  const WelcomeOfflineScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.cumbre;
    final state = context.watch<AppStateProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final monoLogo = isDark
        ? 'assets/branding/cisnego_sello_alba_mono_dark.svg'
        : 'assets/branding/cisnego_sello_alba_mono_light.svg';

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Selector rápido de modo madrugada (5:00 AM)
              Align(
                alignment: Alignment.centerRight,
                child: Semantics(
                  label: 'Alternar modo madrugada',
                  child: IconButton.outlined(
                    onPressed: () => state.setDawnDarkMode(!state.dawnDarkMode),
                    style: IconButton.styleFrom(
                      side: BorderSide(color: c.borderDefault),
                    ),
                    icon: Icon(
                      state.dawnDarkMode
                          ? Icons.wb_sunny_rounded
                          : Icons.nightlight_round,
                      color: c.textPrimary,
                    ),
                  ),
                ),
              ),
              const Spacer(),

              // Logo oficial Sello del Alba (versión monocromática limpia)
              Center(
                child: Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: c.borderDefault,
                      width: state.seniorMode ? 2 : 1,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: SvgPicture.asset(
                    monoLogo,
                    semanticsLabel: 'Logotipo Sello del Alba de CisneGo',
                  ),
                ),
              ),
              const SizedBox(height: 20),

              Text(
                AppConfig.appName,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.6,
                      color: c.textPrimary,
                    ),
              ),
              const SizedBox(height: 6),
              Text(
                'Guía sin internet para el tramo Catamayo – Loja (Vía E50). Ubica puntos de hidratación, descanso y ayuda durante la caminata.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: c.textSecondary,
                    ),
              ),
              const SizedBox(height: 28),

              // Switch inmediato para adultos mayores (60–80 años)
              Card(
                child: SwitchListTile(
                  value: state.seniorMode,
                  onChanged: (v) => state.setSeniorMode(v),
                  activeColor: c.accentSolid,
                  secondary: Icon(Icons.text_fields_rounded, color: c.accentSolid),
                  title: Text(
                    'Texto grande (Adulto mayor)',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  subtitle: Text(
                    'Aumenta letras, bordes y botones para leer mejor bajo el sol.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: c.textSecondary,
                        ),
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Aviso breve de privacidad LOPDP
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: c.bgSubtle,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: c.borderDefault),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.verified_user_rounded, size: 20, color: c.accentSolid),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Privacidad LOPDP: puedes usar el mapa, agua y SOS sin crear cuenta ni entregar datos personales.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: c.textSecondary,
                            ),
                      ),
                    ),
                  ],
                ),
              ),

              const Spacer(),

              // Único botón primario lleno en esta vista (regla better-colors)
              FilledButton.icon(
                onPressed: state.syncing ? null : () => state.completeOnboardingAndSync(),
                icon: state.syncing
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: c.accentOnSolid,
                        ),
                      )
                    : const Icon(Icons.download_for_offline_rounded),
                label: Text(
                  state.syncing
                      ? 'Preparando mapa offline...'
                      : 'Guardar datos offline y entrar',
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Estudio académico de escenarios (UIDE Grupo 1) · No es operativo oficial',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: c.textSecondary,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
