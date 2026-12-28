import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';

import '../providers/app_state_provider.dart';
import '../theme/cumbre_villonaco_theme.dart';
import 'recorrido_home_screen.dart';

/// Shell principal de CisneGo con las 4 pestañas validadas en Card Sorting (PE-2.3 / TA-2.3):
/// 1. Recorrido  2. Consejos  3. Ayuda (SOS)  4. Perfil (Pasaporte + Accesibilidad)
class HomeShellScreen extends StatefulWidget {
  const HomeShellScreen({super.key});

  @override
  State<HomeShellScreen> createState() => _HomeShellScreenState();
}

class _HomeShellScreenState extends State<HomeShellScreen> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final c = context.cumbre;

    final pages = [
      RecorridoHomeScreen(onJumpToSos: () => setState(() => _index = 2)),
      const _TipsStubView(),
      const _SosStubView(),
      const _ProfileQuickView(),
    ];

    return Scaffold(
      body: IndexedStack(index: _index, children: pages),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: c.borderDefault)),
        ),
        child: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (i) => setState(() => _index = i),
          destinations: [
            NavigationDestination(
              icon: Icon(Icons.map_outlined, color: c.textSecondary),
              selectedIcon: Icon(Icons.map_rounded, color: c.accentSolid),
              label: 'Recorrido',
            ),
            NavigationDestination(
              icon: Icon(Icons.water_drop_outlined, color: c.textSecondary),
              selectedIcon: Icon(Icons.water_drop_rounded, color: c.accentSolid),
              label: 'Consejos',
            ),
            NavigationDestination(
              icon: Icon(Icons.shield_outlined, color: c.sosSolid),
              selectedIcon: Icon(Icons.shield_rounded, color: c.sosSolid),
              label: 'Ayuda',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline_rounded, color: c.textSecondary),
              selectedIcon: Icon(Icons.person_rounded, color: c.accentSolid),
              label: 'Perfil',
            ),
          ],
        ),
      ),
    );
  }
}

class _TipsStubView extends StatelessWidget {
  const _TipsStubView();

  @override
  Widget build(BuildContext context) {
    final c = context.cumbre;
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text('Autocuidado en Ruta', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 6),
          Text(
            'Sugerencias de descanso e hidratación según pendiente del Cerro Villonaco (módulo V06).',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: c.textSecondary),
          ),
          const SizedBox(height: 20),
          Card(
            child: ListTile(
              leading: Icon(Icons.water_drop_rounded, color: c.waterSolid),
              title: const Text('Recordatorio de hidratación'),
              subtitle: const Text('Bebe 250 ml cada 20–30 min en subidas > 8%.'),
            ),
          ),
          const SizedBox(height: 10),
          Card(
            child: ListTile(
              leading: Icon(Icons.terrain_rounded, color: c.warnSolid),
              title: const Text('Pausa preventiva en Villonaco'),
              subtitle: const Text('Tramos seg_02 a seg_05 superan 14% de pendiente máxima.'),
            ),
          ),
        ],
      ),
    );
  }
}

class _SosStubView extends StatelessWidget {
  const _SosStubView();

  @override
  Widget build(BuildContext context) {
    final c = context.cumbre;
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text('Emergencias y Ayuda', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 6),
          Text(
            'Atención rápida incluso sin cobertura móvil (módulo V07–V08).',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: c.textSecondary),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: c.sosSolid,
              foregroundColor: c.sosOnSolid,
            ),
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Simulación académica: llamada rápida al ECU 911')),
              );
            },
            icon: const Icon(Icons.call_rounded),
            label: const Text('Llamar a ECU 911'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('SMS offline preparado con tramo GPX actual')),
              );
            },
            icon: const Icon(Icons.sms_rounded),
            label: const Text('Enviar SMS offline con mi kilómetro'),
          ),
        ],
      ),
    );
  }
}

class _ProfileQuickView extends StatelessWidget {
  const _ProfileQuickView();

  @override
  Widget build(BuildContext context) {
    final c = context.cumbre;
    final state = context.watch<AppStateProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final monoLogo = isDark
        ? 'assets/branding/cisnego_sello_alba_mono_dark.svg'
        : 'assets/branding/cisnego_sello_alba_mono_light.svg';

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SvgPicture.asset(monoLogo, width: 48, height: 48),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      state.isGuestMode ? 'Modo Invitado (Sin cuenta)' : 'Perfil Seudónimo',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    Text(
                      'Cero datos personales almacenados · LOPDP',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(color: c.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  value: state.seniorMode,
                  onChanged: state.setSeniorMode,
                  activeColor: c.accentSolid,
                  title: const Text('Texto grande (Adulto mayor 60–80)'),
                ),
                Divider(height: 1, color: c.borderDefault),
                SwitchListTile(
                  value: state.dawnDarkMode,
                  onChanged: state.setDawnDarkMode,
                  activeColor: c.accentSolid,
                  title: const Text('Modo Madrugada (5:00 AM)'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: state.syncing ? null : state.refreshBundleSilent,
            icon: const Icon(Icons.sync_rounded),
            label: Text(
              state.syncing ? 'Sincronizando...' : 'Actualizar paquete offline (Supabase)',
            ),
          ),
        ],
      ),
    );
  }
}
