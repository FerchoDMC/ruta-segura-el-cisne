import 'dart:convert';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive_flutter/hive_flutter.dart';

/// Almacenamiento local cifrado con AES-256 (`HiveAesCipher`) cuya llave maestra
/// vive exclusivamente en hardware seguro (Android Keystore / iOS Keychain).
/// Cumple OWASP MASVS-STORAGE y corrige el almacenamiento sin cifrar de LojaGo.
class SecureLocalStorage {
  SecureLocalStorage._();

  static const String _keyAlias = 'cisnego_hive_aes256_master_key_v1';
  static const String _bundleBoxName = 'cisnego_offline_bundle_enc';
  static const String _prefsBoxName = 'cisnego_prefs_enc';

  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  static Box<String>? _bundleBox;
  static Box<dynamic>? _prefsBox;

  static Future<void> init() async {
    await Hive.initFlutter();
    final key = await _loadOrCreateMasterKey();
    final cipher = HiveAesCipher(key);

    _bundleBox ??= await Hive.openBox<String>(_bundleBoxName, encryptionCipher: cipher);
    _prefsBox ??= await Hive.openBox<dynamic>(_prefsBoxName, encryptionCipher: cipher);
  }

  static Future<List<int>> _loadOrCreateMasterKey() async {
    final existing = await _secureStorage.read(key: _keyAlias);
    if (existing != null && existing.isNotEmpty) {
      return base64Url.decode(existing);
    }
    final rng = Random.secure();
    final newKey = List<int>.generate(32, (_) => rng.nextInt(256));
    await _secureStorage.write(key: _keyAlias, value: base64UrlEncode(newKey));
    return newKey;
  }

  static Future<void> saveBundleJson(String rawJson) async {
    await _bundleBox?.put('latest_bundle', rawJson);
  }

  static String? readBundleJson() {
    return _bundleBox?.get('latest_bundle');
  }

  static Future<void> savePref(String key, dynamic value) async {
    await _prefsBox?.put(key, value);
  }

  static T? readPref<T>(String key) {
    return _prefsBox?.get(key) as T?;
  }
}
