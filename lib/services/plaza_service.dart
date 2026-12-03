import 'dart:async';
import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';
import '../models/avatar_config.dart';

/// 2D 법정 광장에 입장한 배심원 아바타 실시간 상태
class PlazaAvatarState {
  const PlazaAvatarState({
    required this.uid,
    required this.nickname,
    required this.side,
    required this.level,
    required this.nx,
    required this.ny,
    required this.avatarConfig,
    required this.updatedAtMs,
    this.bubbleText,
    this.bubbleAtMs,
    this.actionType,
    this.actionTargetUid,
    this.actionAtMs,
  });

  final String uid;
  final String nickname;
  final String side;
  final int level;
  final double nx; // 0.0 ~ 1.0 정규화 X 좌표
  final double ny; // 0.0 ~ 1.0 정규화 Y 좌표
  final AvatarConfig avatarConfig;
  final int updatedAtMs;
  final String? bubbleText;
  final int? bubbleAtMs;
  final String? actionType; // 'hammer' | 'snowball' | 'stone'
  final String? actionTargetUid;
  final int? actionAtMs;

  static const int bubbleDurationMs = 7000;

  bool get hasActiveBubble {
    if (bubbleText == null || bubbleText!.trim().isEmpty || bubbleAtMs == null) {
      return false;
    }
    final elapsed = DateTime.now().millisecondsSinceEpoch - bubbleAtMs!;
    return elapsed >= -2000 && elapsed < bubbleDurationMs;
  }

  double get bubbleOpacity {
    if (!hasActiveBubble) return 0;
    final elapsed = DateTime.now().millisecondsSinceEpoch - bubbleAtMs!;
    if (elapsed <= bubbleDurationMs - 1500) return 1.0;
    return ((bubbleDurationMs - elapsed) / 1500).clamp(0.0, 1.0);
  }

  PlazaAvatarState copyWith({
    String? nickname,
    int? level,
    double? nx,
    double? ny,
    AvatarConfig? avatarConfig,
    int? updatedAtMs,
    String? bubbleText,
    int? bubbleAtMs,
    String? actionType,
    String? actionTargetUid,
    int? actionAtMs,
  }) {
    return PlazaAvatarState(
      uid: uid,
      nickname: nickname ?? this.nickname,
      side: side,
      level: level ?? this.level,
      nx: nx ?? this.nx,
      ny: ny ?? this.ny,
      avatarConfig: avatarConfig ?? this.avatarConfig,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
      bubbleText: bubbleText ?? this.bubbleText,
      bubbleAtMs: bubbleAtMs ?? this.bubbleAtMs,
      actionType: actionType ?? this.actionType,
      actionTargetUid: actionTargetUid ?? this.actionTargetUid,
      actionAtMs: actionAtMs ?? this.actionAtMs,
    );
  }

  Map<String, dynamic> toMap() => {
        'uid': uid,
        'nickname': nickname,
        'side': side,
        'level': level,
        'nx': nx,
        'ny': ny,
        'avatarConfig': avatarConfig.toMap(),
        'updatedAtMs': updatedAtMs,
        'bubbleText': bubbleText,
        'bubbleAtMs': bubbleAtMs,
        'actionType': actionType,
        'actionTargetUid': actionTargetUid,
        'actionAtMs': actionAtMs,
      };

  factory PlazaAvatarState.fromMap(String uid, Map<dynamic, dynamic> map) {
    final rawAvatar = map['avatarConfig'];
    return PlazaAvatarState(
      uid: uid,
      nickname: (map['nickname'] as String?)?.trim().isNotEmpty == true
          ? (map['nickname'] as String).trim()
          : '배심원',
      side: (map['side'] as String?) ?? 'neutral',
      level: (map['level'] as num?)?.toInt() ?? 1,
      nx: ((map['nx'] as num?)?.toDouble() ?? 0.5).clamp(0.08, 0.92),
      ny: ((map['ny'] as num?)?.toDouble() ?? 0.65).clamp(0.36, 0.89),
      avatarConfig: rawAvatar is Map
          ? AvatarConfig.fromMap(rawAvatar)
          : const AvatarConfig(),
      updatedAtMs: (map['updatedAtMs'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch,
      bubbleText: map['bubbleText'] as String?,
      bubbleAtMs: (map['bubbleAtMs'] as num?)?.toInt(),
      actionType: map['actionType'] as String?,
      actionTargetUid: map['actionTargetUid'] as String?,
      actionAtMs: (map['actionAtMs'] as num?)?.toInt(),
    );
  }
}

/// 법정 광장 실시간 멀티플레이어 동기화 서비스
/// - Firebase Realtime Database(WebSocket + onDisconnect) 우선 사용
/// - RTDB URL 미설정 환경에서는 Firestore 서브컬렉션으로 자동 폴백
class PlazaService {
  PlazaService._();
  static final instance = PlazaService._();

  static const _envRtdbUrl = String.fromEnvironment('RTDB_URL');
  static const _staleThresholdMs = 10 * 60 * 1000;

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  String? get _resolvedRtdbUrl {
    if (_envRtdbUrl.isNotEmpty) return _envRtdbUrl;
    try {
      final url = Firebase.app().options.databaseURL;
      if (url != null && url.trim().isNotEmpty) return url.trim();
    } catch (_) {}
    return null;
  }

  bool get isUsingRealtimeDb => _resolvedRtdbUrl != null;

  FirebaseDatabase? get _rtdb {
    final url = _resolvedRtdbUrl;
    if (url == null) return null;
    return FirebaseDatabase.instanceFor(
      app: Firebase.app(),
      databaseURL: url,
    );
  }

  /// 법정 플로어 전역에 자연스럽게 배치할 스폰 좌표 생성
  ({double nx, double ny}) spawnPoint() {
    final rng = math.Random();
    final nx = 0.16 + rng.nextDouble() * 0.68;
    final ny = 0.46 + rng.nextDouble() * 0.36;
    return (nx: nx, ny: ny);
  }

  /// 사건 광장에 접속 중인 모든 배심원 아바타 실시간 구독
  Stream<List<PlazaAvatarState>> watchPlaza(String caseId) {
    final db = _rtdb;
    if (db != null) {
      return db.ref('plazas/$caseId/avatars').onValue.map((event) {
        final raw = event.snapshot.value;
        if (raw is! Map) return const <PlazaAvatarState>[];
        final list = <PlazaAvatarState>[];
        raw.forEach((key, value) {
          if (value is Map) {
            list.add(PlazaAvatarState.fromMap(key.toString(), value));
          }
        });
        return list;
      });
    }

    return _firestore
        .collection('cases')
        .doc(caseId)
        .collection('plaza')
        .snapshots()
        .map((snap) {
      final now = DateTime.now().millisecondsSinceEpoch;
      return snap.docs
          .map((d) => PlazaAvatarState.fromMap(d.id, d.data()))
          .where((a) => now - a.updatedAtMs < _staleThresholdMs)
          .toList();
    });
  }

  /// 내 아바타 법정 광장 입장 등록
  Future<PlazaAvatarState> joinPlaza({
    required String caseId,
    required String uid,
    required String nickname,
    required int level,
    required AvatarConfig avatarConfig,
    String side = 'neutral',
  }) async {
    final spawn = spawnPoint();
    final state = PlazaAvatarState(
      uid: uid,
      nickname: nickname,
      side: side,
      level: level,
      nx: spawn.nx,
      ny: spawn.ny,
      avatarConfig: avatarConfig,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );

    try {
      final db = _rtdb;
      if (db != null) {
        final ref = db.ref('plazas/$caseId/avatars/$uid');
        await ref.onDisconnect().remove();
        await ref.set(state.toMap());
      } else {
        await _firestore
            .collection('cases')
            .doc(caseId)
            .collection('plaza')
            .doc(uid)
            .set(state.toMap());
      }
    } catch (e) {
      debugPrint('광장 입장 동기화 건너뜀: $e');
    }
    return state;
  }

  /// 아바타 꾸미기 변경 시 현재 좌표는 유지하고 외형/닉네임/레벨만 갱신
  Future<void> updateAvatarAppearance({
    required String caseId,
    required String uid,
    required String nickname,
    required int level,
    required AvatarConfig avatarConfig,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final payload = {
      'nickname': nickname,
      'level': level,
      'avatarConfig': avatarConfig.toMap(),
      'updatedAtMs': now,
    };

    try {
      final db = _rtdb;
      if (db != null) {
        await db.ref('plazas/$caseId/avatars/$uid').update(payload);
      } else {
        await _firestore
            .collection('cases')
            .doc(caseId)
            .collection('plaza')
            .doc(uid)
            .set(payload, SetOptions(merge: true));
      }
    } catch (e) {
      debugPrint('아바타 외형 동기화 건너뜀: $e');
    }
  }

  /// 내 아바타 이동 좌표 동기화
  Future<void> moveAvatar({
    required String caseId,
    required String uid,
    required double nx,
    required double ny,
  }) async {
    final clampedX = nx.clamp(0.08, 0.92);
    final clampedY = ny.clamp(0.36, 0.89);
    final now = DateTime.now().millisecondsSinceEpoch;

    try {
      final db = _rtdb;
      if (db != null) {
        await db.ref('plazas/$caseId/avatars/$uid').update({
          'nx': clampedX,
          'ny': clampedY,
          'updatedAtMs': now,
        });
      } else {
        await _firestore
            .collection('cases')
            .doc(caseId)
            .collection('plaza')
            .doc(uid)
            .set(
          {
            'nx': clampedX,
            'ny': clampedY,
            'updatedAtMs': now,
          },
          SetOptions(merge: true),
        );
      }
    } catch (e) {
      debugPrint('광장 이동 동기화 건너뜀: $e');
    }
  }

  /// 내 아바타 머리 위 임시 말풍선 브로드캐스트
  Future<void> sendBubble({
    required String caseId,
    required String uid,
    required String text,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    final clipped =
        trimmed.length > 48 ? '${trimmed.substring(0, 48)}…' : trimmed;
    final now = DateTime.now().millisecondsSinceEpoch;

    try {
      final db = _rtdb;
      if (db != null) {
        await db.ref('plazas/$caseId/avatars/$uid').update({
          'bubbleText': clipped,
          'bubbleAtMs': now,
          'updatedAtMs': now,
        });
      } else {
        await _firestore
            .collection('cases')
            .doc(caseId)
            .collection('plaza')
            .doc(uid)
            .set(
          {
            'bubbleText': clipped,
            'bubbleAtMs': now,
            'updatedAtMs': now,
          },
          SetOptions(merge: true),
        );
      }
    } catch (e) {
      debugPrint('광장 말풍선 동기화 건너뜀: $e');
    }
  }

  /// 다른 배심원에게 장난감/투척 액션 브로드캐스트 ('hammer' | 'snowball' | 'stone')
  Future<void> sendAction({
    required String caseId,
    required String uid,
    required String actionType,
    required String targetUid,
    required int actionAtMs,
  }) async {
    final payload = {
      'actionType': actionType,
      'actionTargetUid': targetUid,
      'actionAtMs': actionAtMs,
      'updatedAtMs': actionAtMs,
    };

    try {
      final db = _rtdb;
      if (db != null) {
        await db.ref('plazas/$caseId/avatars/$uid').update(payload);
      } else {
        await _firestore
            .collection('cases')
            .doc(caseId)
            .collection('plaza')
            .doc(uid)
            .set(payload, SetOptions(merge: true));
      }
    } catch (e) {
      debugPrint('광장 액션 동기화 건너뜀: $e');
    }
  }

  /// 광장 퇴장 시 아바타 즉시 제거
  Future<void> leavePlaza({
    required String caseId,
    required String uid,
  }) async {
    try {
      final db = _rtdb;
      if (db != null) {
        await db.ref('plazas/$caseId/avatars/$uid').remove();
      } else {
        await _firestore
            .collection('cases')
            .doc(caseId)
            .collection('plaza')
            .doc(uid)
            .delete();
      }
    } catch (e) {
      debugPrint('광장 퇴장 정리 건너뜀: $e');
    }
  }
}