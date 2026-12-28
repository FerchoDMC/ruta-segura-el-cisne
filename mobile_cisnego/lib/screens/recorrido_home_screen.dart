import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../models/station_point.dart';
import '../providers/app_state_provider.dart';
import '../theme/cumbre_villonaco_theme.dart';
import 'station_detail_sheet.dart';

/// V03 · Mapa E50 (Home / Pestaña 1: Recorrido).
/// Mapa topográfico protagonista con controles flotantes limpios y hoja inferior ergonómica.
class RecorridoHomeScreen extends StatefulWidget {
  const RecorridoHomeScreen({super.key, required this.onJumpToSos});

  final VoidCallback onJumpToSos;

  @override
  State<RecorridoHomeScreen> createState() => _RecorridoHomeScreenState();
}

class _RecorridoHomeScreenState extends State<RecorridoHomeScreen> {
  final MapController _mapController = MapController();

  Color _pinColor(BuildContext context, String tipo) {
    final c = context.cumbre;
    switch (tipo) {
      case 'hidratacion':
      case 'donacion':
        return c.waterSolid;
      case 'emergencia':
        return c.sosSolid;
      default:
        return c.accentSolid;
    }
  }

  IconData _pinIcon(String tipo) {
    switch (tipo) {
      case 'hidratacion':
      case 'donacion':
        return Icons.water_drop_rounded;
      case 'emergencia':
        return Icons.health_and_safety_rounded;
      case 'meta':
        return Icons.flag_rounded;
      default:
        return Icons.chair_alt_rounded;
    }
  }

  void _openStationDetail(BuildContext context, StationPoint station, double distM) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.cumbre.bgSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => StationDetailSheet(station: station, distanceMeters: distM),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.cumbre;
    final state = context.watch<AppStateProvider>();
    final bundle = state.bundle;
    final stations = state.filteredStations;
    final nearest = state.nearestActionableStation;
    final polyline = bundle?.routePolyline ?? const <LatLng>[];

    return Stack(
      children: [
        // 1. Mapa interactivo de la vía E50 Catamayo–Loja
        FlutterMap(
          mapController: _mapController,
          options: MapOptions(
            initialCenter: state.currentPosition,
            initialZoom: 13.0,
            minZoom: 11.0,
            maxZoom: 18.0,
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'ec.edu.uide.cisnego',
            ),
            if (polyline.isNotEmpty)
              PolylineLayer(
                polylines: [
                  Polyline(
                    points: polyline,
                    strokeWidth: 7,
                    color: c.bgSurface,
                  ),
                  Polyline(
                    points: polyline,
                    strokeWidth: 4,
                    color: c.accentSolid,
                  ),
                ],
              ),
            MarkerLayer(
              markers: [
                // Marcador de posición actual del peregrino
                Marker(
                  point: state.currentPosition,
                  width: 34,
                  height: 34,
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: c.accentSolid.withValues(alpha: 0.2),
                    ),
                    child: Center(
                      child: Container(
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: c.bgSurface,
                          border: Border.all(color: c.textPrimary, width: 3.5),
                        ),
                      ),
                    ),
                  ),
                ),
                // Marcadores de las 14 estaciones reales GPX
                ...stations.map((s) {
                  final dist = state.distanceToStationMeters(s);
                  return Marker(
                    point: s.latLng,
                    width: 40,
                    height: 40,
                    child: Semantics(
                      label: '${s.nombre}, ${s.tipoLabel}',
                      button: true,
                      child: GestureDetector(
                        onTap: () => _openStationDetail(context, s, dist),
                        child: Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: _pinColor(context, s.tipo),
                            border: Border.all(color: c.bgSurface, width: 2.5),
                            boxShadow: const [
                              BoxShadow(
                                color: Colors.black26,
                                blurRadius: 4,
                                offset: Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Icon(_pinIcon(s.tipo), size: 19, color: Colors.white),
                        ),
                      ),
                    ),
                  );
                }),
              ],
            ),
          ],
        ),

        // 2. Controles superiores flotantes (sin barra clínica pesada)
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    // Píldora de estado offline / sincronizado
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                        decoration: BoxDecoration(
                          color: c.bgSurface,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: c.borderDefault),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 9,
                              height: 9,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: state.isOffline ? c.warnSolid : c.accentSolid,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                state.isOffline
                                    ? 'Sin señal · Mapa local'
                                    : (bundle?.syncedFromCloud == true
                                        ? 'En línea · Datos ML al día'
                                        : 'Catamayo–Loja · GPX local'),
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),

                    // Botón rápido SOS inconfundible
                    Semantics(
                      label: 'Abrir centro de emergencias SOS',
                      button: true,
                      child: Material(
                        color: c.sosSolid,
                        borderRadius: BorderRadius.circular(999),
                        child: InkWell(
                          onTap: widget.onJumpToSos,
                          borderRadius: BorderRadius.circular(999),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                            child: Row(
                              children: [
                                Icon(Icons.shield_rounded, size: 16, color: c.sosOnSolid),
                                const SizedBox(width: 5),
                                Text(
                                  'SOS',
                                  style: TextStyle(
                                    color: c.sosOnSolid,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),

                // Alerta de seguridad si se detecta Fake GPS (OWASP MASVS / Anti-Spoofing)
                if (state.mockGpsDetected) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: c.sosTint,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: c.sosSolid),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.gps_off_rounded, size: 18, color: c.sosSolid),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Ubicación simulada detectada: los sellos QR y reportes están pausados.',
                            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                  color: c.sosSolid,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 10),

                // Filtros rápidos horizontales
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _FilterPill(
                        label: 'Todos',
                        active: state.selectedFilter == 'todos',
                        onTap: () => state.setFilter('todos'),
                      ),
                      const SizedBox(width: 8),
                      _FilterPill(
                        label: 'Hidratación',
                        active: state.selectedFilter == 'hidratacion',
                        onTap: () => state.setFilter('hidratacion'),
                      ),
                      const SizedBox(width: 8),
                      _FilterPill(
                        label: 'Descanso',
                        active: state.selectedFilter == 'descanso',
                        onTap: () => state.setFilter('descanso'),
                      ),
                      const SizedBox(width: 8),
                      _FilterPill(
                        label: 'Socorro',
                        active: state.selectedFilter == 'emergencia',
                        onTap: () => state.setFilter('emergencia'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),

        // 3. Hoja inferior fija con el punto más cercano y 1 solo CTA lleno
        if (nearest != null)
          Positioned(
            left: 12,
            right: 12,
            bottom: 12,
            child: _NearestStationCard(
              station: nearest,
              distanceMeters: state.distanceToStationMeters(nearest),
              onOpenDetail: () => _openStationDetail(
                context,
                nearest,
                state.distanceToStationMeters(nearest),
              ),
              onCenterMap: () => _mapController.move(nearest.latLng, 15.0),
            ),
          ),
      ],
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.cumbre;
    return Material(
      color: active ? c.accentSolid : c.bgSurface,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: active ? c.accentSolid : c.borderDefault),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: active ? c.accentOnSolid : c.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

class _NearestStationCard extends StatelessWidget {
  const _NearestStationCard({
    required this.station,
    required this.distanceMeters,
    required this.onOpenDetail,
    required this.onCenterMap,
  });

  final StationPoint station;
  final double distanceMeters;
  final VoidCallback onOpenDetail;
  final VoidCallback onCenterMap;

  @override
  Widget build(BuildContext context) {
    final c = context.cumbre;
    final senior = context.watch<AppStateProvider>().seniorMode;
    final distText = distanceMeters >= 1000
        ? '${(distanceMeters / 1000).toStringAsFixed(2)} km'
        : '${distanceMeters.round()} m';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.bgSurface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: c.borderDefault, width: senior ? 2 : 1),
        boxShadow: const [
          BoxShadow(
            color: Colors.black12,
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.water_drop_rounded, size: 16, color: c.waterSolid),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Punto más cercano',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: c.waterSolid,
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
              Text(
                'Km ${station.kmRuta.toStringAsFixed(1)} · ${station.pendientePct.toStringAsFixed(1)}%',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: c.textSecondary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            station.nombre,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 6),
          Text(
            'A $distText · Espera ~${station.esperaEstimadaMin} min · Riesgo ${station.indiceRiesgoHidrico}',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: c.textSecondary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: onOpenDetail,
                  child: const Text('Ver estación y guía'),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton(
                onPressed: onCenterMap,
                child: const Icon(Icons.my_location_rounded, size: 20),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
