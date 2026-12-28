import 'package:latlong2/latlong.dart';

class StationPoint {
  const StationPoint({
    required this.codigo,
    required this.nombre,
    required this.tipo,
    required this.kmRuta,
    required this.lat,
    required this.lon,
    required this.altitudM,
    required this.pendientePct,
    required this.capacidadLitros,
    required this.stockActualLitros,
    required this.estadoSaturacion,
    required this.esperaEstimadaMin,
    required this.tramoCodigo,
    required this.tramoDificultad,
    required this.indiceRiesgoHidrico,
    this.demandaAguaLh,
    this.temperaturaC,
    this.esEscenarioSimulado = true,
  });

  final String codigo;
  final String nombre;
  final String tipo; // hidratacion | descanso | donacion | emergencia | tutorial | meta
  final double kmRuta;
  final double lat;
  final double lon;
  final double altitudM;
  final double pendientePct;
  final int capacidadLitros;
  final int stockActualLitros;
  final String estadoSaturacion; // disponible | moderada | saturada | sin_agua | informativa
  final int esperaEstimadaMin;
  final String tramoCodigo;
  final String tramoDificultad;
  final String indiceRiesgoHidrico; // bajo | medio | alto
  final double? demandaAguaLh;
  final double? temperaturaC;
  final bool esEscenarioSimulado;

  LatLng get latLng => LatLng(lat, lon);

  double get stockRatio =>
      capacidadLitros > 0 ? (stockActualLitros / capacidadLitros).clamp(0.0, 1.0) : 0.0;

  String get tipoLabel {
    switch (tipo) {
      case 'hidratacion':
        return 'Punto de hidratación';
      case 'descanso':
        return 'Punto de descanso';
      case 'donacion':
        return 'Punto de donación';
      case 'emergencia':
        return 'Puesto de socorro';
      case 'meta':
        return 'Llegada (Loja)';
      default:
        return 'Inicio (Catamayo)';
    }
  }

  factory StationPoint.fromSupabaseJson(Map<String, dynamic> j) {
    return StationPoint(
      codigo: j['codigo'] as String,
      nombre: j['nombre'] as String,
      tipo: j['tipo'] as String,
      kmRuta: (j['km_ruta'] as num).toDouble(),
      lat: (j['lat'] as num).toDouble(),
      lon: (j['lon'] as num).toDouble(),
      altitudM: (j['altitud_m'] as num).toDouble(),
      pendientePct: (j['pendiente_pct'] as num).toDouble(),
      capacidadLitros: (j['capacidad_litros'] as num?)?.toInt() ?? 0,
      stockActualLitros: (j['stock_actual_litros'] as num?)?.toInt() ?? 0,
      estadoSaturacion: (j['estado_saturacion'] as String?) ?? 'disponible',
      esperaEstimadaMin: (j['espera_estimada_min'] as num?)?.toInt() ?? 0,
      tramoCodigo: (j['tramo_codigo'] as String?) ?? 'seg_00',
      tramoDificultad: (j['tramo_dificultad'] as String?) ?? 'media',
      indiceRiesgoHidrico: (j['indice_riesgo_hidrico'] as String?) ?? 'medio',
      demandaAguaLh: (j['demanda_agua_lh'] as num?)?.toDouble(),
      temperaturaC: (j['temperatura_c'] as num?)?.toDouble(),
      esEscenarioSimulado: (j['es_escenario_simulado'] as bool?) ?? true,
    );
  }

  factory StationPoint.fromLocalScenarioJson(Map<String, dynamic> s) {
    final gpx = s['gpx'] as Map<String, dynamic>;
    final tipo = s['tipo'] as String;
    final slope = (gpx['slope_pct'] as num).toDouble();
    final isWater = tipo == 'hidratacion' || tipo == 'donacion';
    return StationPoint(
      codigo: s['id'] as String,
      nombre: s['nombre'] as String,
      tipo: tipo,
      kmRuta: ((gpx['route_dist_m'] as num).toDouble()) / 1000.0,
      lat: (gpx['lat'] as num).toDouble(),
      lon: (gpx['lon'] as num).toDouble(),
      altitudM: (gpx['ele_smooth_m'] as num).toDouble(),
      pendientePct: slope,
      capacidadLitros: isWater ? 450 : (tipo == 'emergencia' ? 300 : 150),
      stockActualLitros: isWater ? 390 : (tipo == 'emergencia' ? 280 : 140),
      estadoSaturacion: (tipo == 'tutorial' || tipo == 'meta') ? 'informativa' : 'disponible',
      esperaEstimadaMin: (tipo == 'tutorial' || tipo == 'meta') ? 0 : 3,
      tramoCodigo: 'gpx_local',
      tramoDificultad: slope >= 10 ? 'critica' : (slope >= 5 ? 'alta' : 'media'),
      indiceRiesgoHidrico: slope >= 10 ? 'alto' : (slope >= 5 ? 'medio' : 'bajo'),
      esEscenarioSimulado: true,
    );
  }
}

class OfflineBundleData {
  const OfflineBundleData({
    required this.stations,
    required this.routePolyline,
    required this.syncedFromCloud,
    required this.disclaimer,
    this.checksumSha256,
    this.lastUpdatedIso,
  });

  final List<StationPoint> stations;
  final List<LatLng> routePolyline;
  final bool syncedFromCloud;
  final String disclaimer;
  final String? checksumSha256;
  final String? lastUpdatedIso;
}
