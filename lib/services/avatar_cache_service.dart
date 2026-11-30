import 'package:flutter/foundation.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import '../models/avatar_config.dart';

/// Hive CE 기반 아바타 설정 로컬 캐시 서비스 (웹 IndexedDB / 모바일 로컬 DB 자동 지원)
class AvatarCacheService {
  AvatarCacheService._();
  static final instance = AvatarCacheService._();

  static const _boxName = 'gametribunal_avatar_cache';
  Box<String>? _box;

  Future<void> init() async {
    if (_box != null && _box!.isOpen) return;
    try {
      await Hive.initFlutter();
      _box = await Hive.openBox<String>(_boxName);
    } catch (e) {
      debugPrint('Hive CE 아바타 캐시 초기화 건너뜀: $e');
    }
  }

  AvatarConfig? getCached(String uid) {
    if (uid.isEmpty || _box == null || !_box!.isOpen) return null;
    final raw = _box!.get(uid);
    if (raw == null || raw.isEmpty) return null;
    return AvatarConfig.fromJsonString(raw);
  }

  Future<void> save(String uid, AvatarConfig config) async {
    if (uid.isEmpty || _box == null || !_box!.isOpen) return;
    try {
      await _box!.put(uid, config.toJsonString());
    } catch (e) {
      debugPrint('Hive CE 아바타 캐시 저장 건너뜀: $e');
    }
  }
}