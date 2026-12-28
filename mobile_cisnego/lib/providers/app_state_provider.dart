import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../models/station_point.dart';
import '../services/offline_bundle_service.dart';
import '../services/secure_local_storage.dart';

class AppStateProvider extends ChangeNotifier {
  AppStateProvider() {
    _initDefaults();
  }

  bool _onboardingCompleted = false;
  bool _seniorMode = false;
  bool _dawnDarkMode = false;
  bool _isOffline = false;
  bool _syncing = false;
  bool _mockGpsDetected = false;
  bool _isGuestMode = true;

  LatLng _currentPosition = OfflineBundleService.defaultCatamayoStart;
  OfflineBundleData? _bundle;
  String _selectedFilter = 'todos'; // todos | hidratacion | descanso | emergencia
  StreamSubscription<List<ConnectivityResult>>? _connSub;

  bool get onboardingCompleted => _onboardingCompleted;
  bool get seniorMode => _seniorMode;
  bool get dawnDarkMode => _dawnDarkMode;
  bool get isOffline => _isOffline;
  bool get syncing => _syncing;
  bool get mockGpsDetected => _mockGpsDetected;
  bool get isGuestMode => _isGuestMode;
  LatLng get currentPosition => _currentPosition;
  OfflineBundleData? get bundle => _bundle;
  String get selectedFilter => _selectedFilter;

  void _initDefaults() {
    final hour = DateTime.now().hour;
    // Modo madrugada automático entre 4:00 AM y 6:30 AM o de noche (19:00–06:00)
    _dawnDarkMode = hour < 6 || hour >= 19;
  }

  Future<void> bootstrap() async {
    _onboardingCompleted = SecureLocalStorage.readPref<bool>('onboarding_done') ?? false;
    _seniorMode = SecureLocalStorage.readPref<bool>('senior_mode') ?? false;
    final savedDark = SecureLocalStorage.readPref<bool>('dawn_dark_mode');
    if (savedDark != null) _dawnDarkMode = savedDark;

    _bundle = await OfflineBundleService.loadEmbeddedOrCached();
    notifyListeners();

    final conn = await Connectivity().checkConnectivity();
    _isOffline = conn.every((c) => c == ConnectivityResult.none);
    _connSub = Connectivity().onConnectivityChanged.listen((results) {
      final offlineNow = results.every((c) => c == ConnectivityResult.none);
      if (offlineNow != _isOffline) {
        _isOffline = offlineNow;
        notifyListeners();
        if (!offlineNow) {
          refreshBundleSilent();
        }
      }
    });

    await refreshLocation();
    if (!_isOffline) {
      unawaited(refreshBundleSilent());
    }
  }

  Future<void> completeOnboardingAndSync() async {
    _syncing = true;
    notifyListeners();
    try {
      if (!_isOffline) {
        _bundle = await OfflineBundleService.syncFromSupabase();
      } else {
        _bundle ??= await OfflineBundleService.loadEmbeddedOrCached();
      }
    } catch (_) {
      _bundle ??= await OfflineBundleService.loadEmbeddedOrCached();
    } finally {
      _onboardingCompleted = true;
      _syncing = false;
      await SecureLocalStorage.savePref('onboarding_done', true);
      notifyListeners();
    }
  }

  Future<void> refreshBundleSilent() async {
    if (_syncing) return;
    _syncing = true;
    notifyListeners();
    try {
      _bundle = await OfflineBundleService.syncFromSupabase();
    } catch (_) {
      // Mantiene datos locales sin interrumpir al peregrino.
    } finally {
      _syncing = false;
      notifyListeners();
    }
  }

  Future<void> refreshLocation() async {
    final snap = await OfflineBundleService.resolveSafePosition();
    _currentPosition = snap.position;
    _mockGpsDetected = snap.isMocked;
    notifyListeners();
  }

  Future<void> setSeniorMode(bool value) async {
    _seniorMode = value;
    await SecureLocalStorage.savePref('senior_mode', value);
    notifyListeners();
  }

  Future<void> setDawnDarkMode(bool value) async {
    _dawnDarkMode = value;
    await SecureLocalStorage.savePref('dawn_dark_mode', value);
    notifyListeners();
  }

  void setFilter(String filter) {
    _selectedFilter = filter;
    notifyListeners();
  }

  List<StationPoint> get filteredStations {
    final all = _bundle?.stations ?? [];
    if (_selectedFilter == 'todos') return all;
    if (_selectedFilter == 'hidratacion') {
      return all.where((s) => s.tipo == 'hidratacion' || s.tipo == 'donacion').toList();
    }
    return all.where((s) => s.tipo == _selectedFilter).toList();
  }

  /// Devuelve la estación operativa más cercana (priorizando hidratación si filtro es 'todos').
  StationPoint? get nearestActionableStation {
    final list = filteredStations
        .where((s) => s.tipo != 'tutorial' && s.tipo != 'meta')
        .toList();
    if (list.isEmpty) return null;
    list.sort((a, b) {
      final da = OfflineBundleService.distanceMeters(_currentPosition, a.latLng);
      final db = OfflineBundleService.distanceMeters(_currentPosition, b.latLng);
      return da.compareTo(db);
    });
    return list.first;
  }

  double distanceToStationMeters(StationPoint s) {
    return OfflineBundleService.distanceMeters(_currentPosition, s.latLng);
  }

  @override
  void dispose() {
    _connSub?.cancel();
    super.dispose();
  }
}
