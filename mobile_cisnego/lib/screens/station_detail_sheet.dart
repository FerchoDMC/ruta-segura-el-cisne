import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/station_point.dart';
import '../providers/app_state_provider.dart';
import '../theme/cumbre_villonaco_theme.dart';

/// V04 · Detalle de Estación (Hoja modal sobre Recorrido).
/// Reúne métricas reales GPX + predicción ML + acciones de guía, QR y reporte rápido.
class StationDetailSheet extends StatelessWidget {
  const StationDetailSheet({
    super.key,
    required this.station,
    required this.distanceMeters,
  });

  final StationPoint station;
  final double distanceMeters;

  String _formatDistance(double meters) {
    if (meters >= 1000) {
      return '${(meters / 1000).toStringAsFixed(2)} km';
    }
    return '${meters.round()} m';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.cumbre;
    final state = context.watch<AppStateProvider>();
    final isWater = station.tipo == 'hidratacion' || station.tipo == 'donacion';
    final accentHeader = isWater
        ? c.waterSolid
        : (station.tipo == 'emergencia' ? c.sosSolid : c.accentSolid);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: c.borderDefault,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Tipo y estado
            Row(
              children: [
                Icon(
                  isWater
                      ? Icons.water_drop_rounded
                      : (station.tipo == 'emergencia'
                          ? Icons.health_and_safety_rounded
                          : Icons.chair_alt_rounded),
                  size: 18,
                  color: accentHeader,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    station.tipoLabel,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: accentHeader,
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: c.accentTint,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    station.estadoSaturacion.toUpperCase(),
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: c.accentTintText,
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),

            Text(
              station.nombre,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              'Km ${station.kmRuta.toStringAsFixed(2)} · Altitud ${station.altitudM.round()} m · Pendiente ${station.pendientePct.toStringAsFixed(1)}%',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: c.textSecondary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
            ),
            const SizedBox(height: 16),

            // Métricas en fila limpia (sin cajas anidadas)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                border: Border.symmetric(
                  horizontal: BorderSide(color: c.borderDefault),
                ),
              ),
              child: Row(
                children: [
                  _MetricCol(label: 'Distancia', value: _formatDistance(distanceMeters)),
                  _MetricCol(label: 'Espera est.', value: '${station.esperaEstimadaMin} min'),
                  _MetricCol(
                    label: 'Riesgo ML',
                    value: station.indiceRiesgoHidrico.toUpperCase(),
                    valueColor: station.indiceRiesgoHidrico == 'alto'
                        ? c.sosSolid
                        : (station.indiceRiesgoHidrico == 'medio' ? c.warnSolid : c.accentSolid),
                  ),
                ],
              ),
            ),

            if (station.capacidadLitros > 0) ...[
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Nivel de tanque estimado',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: c.textSecondary,
                        ),
                  ),
                  Text(
                    '${station.stockActualLitros} / ${station.capacidadLitros} L',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: station.stockRatio,
                  minHeight: 8,
                  backgroundColor: c.bgSubtle,
                  color: station.stockRatio < 0.25 ? c.sosSolid : c.waterSolid,
                ),
              ),
            ],

            const SizedBox(height: 18),

            // Único CTA primario lleno
            FilledButton.icon(
              onPressed: () {
                Navigator.of(context).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Guía activa hacia ${station.nombre} (${_formatDistance(distanceMeters)})'),
                  ),
                );
              },
              icon: const Icon(Icons.directions_walk_rounded),
              label: const Text('Iniciar guía a pie'),
            ),
            const SizedBox(height: 10),

            // Acciones secundarias neutrales (Pasaporte QR y Reporte rápido)
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _handleAuthGatedAction(
                      context,
                      state.isGuestMode,
                      'Escanear QR para tu Pasaporte',
                    ),
                    icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                    label: const Text('Sello QR'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _handleAuthGatedAction(
                      context,
                      state.isGuestMode,
                      'Reportar estado del puesto',
                    ),
                    icon: const Icon(Icons.flag_outlined, size: 18),
                    label: const Text('Reportar'),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 10),
            Text(
              'Escenario simulado de estudio académico (UIDE Grupo 1).',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: c.textSecondary,
                  ),
            ),
          ],
        ),
      ),
    );
  }

  void _handleAuthGatedAction(BuildContext context, bool isGuest, String actionName) {
    Navigator.of(context).pop();
    final msg = isGuest
        ? '$actionName requiere cuenta seudónima opcional (V02) para proteger los datos contra spam y cumplir LOPDP.'
        : 'Abriendo $actionName...';
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }
}

class _MetricCol extends StatelessWidget {
  const _MetricCol({
    required this.label,
    required this.value,
    this.valueColor,
  });

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final c = context.cumbre;
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(color: c.textSecondary),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: valueColor ?? c.textPrimary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
          ),
        ],
      ),
    );
  }
}
