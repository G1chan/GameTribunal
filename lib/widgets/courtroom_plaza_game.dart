import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../models/avatar_config.dart';
import '../services/plaza_service.dart';

/// 법정 광장 인터랙션 도구 종류
enum PlazaTool { normal, hammer, snowball, stone }

/// 광장 배경 테마 (사건 상세: 원목 대법정 / 홈 메인: 평화로운 마을 광장)
enum PlazaTheme { courtroom, village }

/// Flame 기반 2D 실시간 대법정 / 마을 광장 게임 엔진
class CourtroomPlazaGame extends FlameGame with TapCallbacks {
  CourtroomPlazaGame({
    required this.myUid,
    required this.onMoveSelf,
    required this.onTapOtherAvatar,
    this.onUseToolOnAvatar,
    this.benchTitle = '⚖️ 겜문철 대법정',
    this.theme = PlazaTheme.courtroom,
  });

  final String benchTitle;
  final PlazaTheme theme;
  static const String airTargetId = '__air__';

  final String myUid;
  final void Function(double nx, double ny) onMoveSelf;
  final void Function(String uid, String nickname) onTapOtherAvatar;
  final void Function(String targetUid, PlazaTool tool)? onUseToolOnAvatar;

  PlazaTool activeTool = PlazaTool.normal;

  final Map<String, _PlazaAvatarComponent> _avatars = {};
  final Map<String, int> _processedActionMs = {};
  List<PlazaAvatarState> _pendingStates = const [];
  bool _isMountedReady = false;
  bool _hasInitialSync = false;

  @override
  Color backgroundColor() => theme == PlazaTheme.village
      ? const Color(0xFF87CEFA)
      : const Color(0xFF231610);

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    add(_CourtroomFloorComponent()..priority = -100);
    _isMountedReady = true;
    if (_pendingStates.isNotEmpty) {
      syncAvatars(_pendingStates);
    }
  }

  /// 내 캐릭터와 가장 가까운 다른 배심원 UID 반환 (혼자 있으면 null)
  String? findNearestOtherAvatarUid() {
    final mine = _avatars[myUid];
    if (mine == null) return null;

    String? bestUid;
    double bestDistSq = double.infinity;
    for (final avatar in _avatars.values) {
      if (avatar.uid == myUid) continue;
      final dx = avatar.position.x - mine.position.x;
      final dy = avatar.position.y - mine.position.y;
      final distSq = dx * dx + dy * dy;
      if (distSq < bestDistSq) {
        bestDistSq = distSq;
        bestUid = avatar.uid;
      }
    }
    return bestUid;
  }

  /// 외부 스트림에서 내려온 아바타 목록을 Flame 월드에 동기화
  void syncAvatars(List<PlazaAvatarState> states) {
    _pendingStates = states;
    if (!_isMountedReady) return;

    final now = DateTime.now().millisecondsSinceEpoch;
    final incomingIds = <String>{};

    for (final s in states) {
      incomingIds.add(s.uid);
      final existing = _avatars[s.uid];
      if (existing != null) {
        existing.applyState(s);
      } else {
        final comp = _PlazaAvatarComponent(
          state: s,
          isMe: s.uid == myUid,
        );
        _avatars[s.uid] = comp;
        add(comp);
      }

      // 새로 들어온 액션 이벤트 감지 및 1회 재생
      final actType = s.actionType;
      final targetUid = s.actionTargetUid;
      final actMs = s.actionAtMs;
      if (actType != null && targetUid != null && actMs != null) {
        final prevMs = _processedActionMs[s.uid] ?? 0;
        if (!_hasInitialSync) {
          _processedActionMs[s.uid] = actMs;
        } else if (actMs > prevMs && (now - actMs).abs() < 6000) {
          _processedActionMs[s.uid] = actMs;
          _spawnActionEffect(
            actorUid: s.uid,
            targetUid: targetUid,
            actionType: actType,
          );
        }
      }
    }

    _hasInitialSync = true;

    final toRemove = _avatars.keys
        .where((uid) => !incomingIds.contains(uid))
        .toList();
    for (final uid in toRemove) {
      final comp = _avatars.remove(uid);
      comp?.removeFromParent();
      _processedActionMs.remove(uid);
    }
  }

  /// 로컬에서 액션을 즉시 발동하고 스트림 중복 재생 방지용 타임스탬프 기록
  void triggerAction({
    required String actorUid,
    required String targetUid,
    required String actionType,
    required int actionAtMs,
  }) {
    _processedActionMs[actorUid] = actionAtMs;
    _spawnActionEffect(
      actorUid: actorUid,
      targetUid: targetUid,
      actionType: actionType,
    );
  }

  void _spawnActionEffect({
    required String actorUid,
    required String targetUid,
    required String actionType,
  }) {
    if (!_isMountedReady || size.x <= 0 || size.y <= 0) return;
    final actor = _avatars[actorUid];
    if (actor == null) return;

    final isAirAction = targetUid == airTargetId;
    final target = isAirAction ? null : _avatars[targetUid];
    if (!isAirAction && target == null) return;

    final facingRight = target != null
        ? target.position.x >= actor.position.x
        : actor.position.x < size.x * 0.5;
    final dir = facingRight ? 1.0 : -1.0;

    if (actionType == 'hammer') {
      actor.startHammerSwing(target: target, facingDir: dir);
    } else if (actionType == 'snowball' || actionType == 'stone') {
      final start = Vector2(actor.position.x, actor.position.y - 28);
      if (target != null) {
        add(
          _ProjectileEffect(
            startPos: start,
            target: target,
            kind: actionType,
          )..priority = 900,
        );
      } else {
        final landSpot = Vector2(
          (actor.position.x + dir * 115).clamp(size.x * 0.12, size.x * 0.88),
          (actor.position.y - 26).clamp(size.y * 0.36, size.y * 0.86),
        );
        add(
          _ProjectileEffect(
            startPos: start,
            fallbackPos: landSpot,
            kind: actionType,
          )..priority = 900,
        );
      }
    }
  }

  /// 타격 순간 깔끔한 충격파 + 스파크 파티클 생성 (텍스트 없음)
  void spawnImpactBurst(Vector2 pos, {Color color = const Color(0xFFFDE047)}) {
    add(_ImpactBurstEffect(position: pos, color: color)..priority = 950);
  }

  /// 내 아바타 즉시 이동 (네트워크 응답 전 낙관적 반영)
  void moveMyAvatarLocal(double nx, double ny) {
    _avatars[myUid]?.setTargetNormalized(nx, ny);
  }

  /// 내 아바타 말풍선 즉시 표시
  void showMyBubbleLocal(String text) {
    _avatars[myUid]?.showBubbleImmediate(text);
  }

  @override
  void onTapDown(TapDownEvent event) {
    super.onTapDown(event);
    if (size.x <= 0 || size.y <= 0) return;
    final tapPos = event.canvasPosition;

    // 1) 앞쪽(y가 큰) 아바타부터 히트 테스트
    final sorted = _avatars.values.toList()
      ..sort((a, b) => b.position.y.compareTo(a.position.y));
    for (final avatar in sorted) {
      if (avatar.containsPointCanvas(tapPos)) {
        if (activeTool != PlazaTool.normal && avatar.uid != myUid) {
          onUseToolOnAvatar?.call(avatar.uid, activeTool);
          return;
        }
        onTapOtherAvatar(avatar.uid, avatar.nickname);
        return;
      }
    }

    // 2) 바닥 탭 → 내 아바타 이동 + 리플 이펙트
    final nx = (tapPos.x / size.x).clamp(0.08, 0.92);
    final ny = (tapPos.y / size.y).clamp(0.36, 0.89);

    add(
      _TapRippleComponent(
        position: Vector2(nx * size.x, ny * size.y),
        color: theme == PlazaTheme.village
            ? const Color(0xFF0EA5E9)
            : const Color(0xFFF5C156),
      )..priority = -10,
    );

    moveMyAvatarLocal(nx, ny);
    onMoveSelf(nx, ny);
  }
}

/// 광장 배경 렌더링 컴포넌트 (테마에 따라 원목 대법정 / 평화로운 마을 광장 분기)
class _CourtroomFloorComponent extends Component
    with HasGameReference<CourtroomPlazaGame> {
  double _time = 0;

  @override
  void update(double dt) {
    super.update(dt);
    _time += dt;
  }

  @override
  void render(Canvas canvas) {
    final w = game.size.x;
    final h = game.size.y;
    if (w <= 0 || h <= 0) return;

    if (game.theme == PlazaTheme.village) {
      _renderVillagePlaza(canvas, w, h);
      return;
    }

    _renderCourtroomPlaza(canvas, w, h);
  }

  /// ☀️ 평화로운 햇살 마을 광장 렌더링 (구름 · 분수대 · 돌바닥 · 나무 · 벤치 · 꽃밭)
  void _renderVillagePlaza(Canvas canvas, double w, double h) {
    final horizonY = (h * 0.24).clamp(54.0, 90.0);

    // 1) 맑은 파스텔 하늘
    final skyRect = Rect.fromLTWH(0, 0, w, horizonY + 8);
    canvas.drawRect(
      skyRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF56BDF8),
            Color(0xFF93DCFC),
            Color(0xFFD8F3FF),
          ],
        ).createShader(skyRect),
    );

    // 따뜻한 햇살 글로우 (좌상단)
    final sunPos = Offset(w * 0.14, horizonY * 0.30);
    canvas.drawCircle(
      sunPos,
      36,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFFFFBEB).withValues(alpha: 0.9),
            const Color(0xFFFDE68A).withValues(alpha: 0.35),
            const Color(0xFFFDE68A).withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromCircle(center: sunPos, radius: 36)),
    );
    canvas.drawCircle(sunPos, 9, Paint()..color = const Color(0xFFFFF9C4));

    // 천천히 흘러가는 뭉게구름 3개
    _drawCloud(canvas, ((w * 0.22 + _time * 6.5) % (w + 90)) - 45, horizonY * 0.34, 1.0);
    _drawCloud(canvas, ((w * 0.68 + _time * 4.2) % (w + 90)) - 45, horizonY * 0.24, 0.85);
    _drawCloud(canvas, ((w * 0.92 + _time * 5.2) % (w + 90)) - 45, horizonY * 0.42, 0.72);

    // 2) 원경 연두빛 구릉 & 아기자기한 마을 지붕들
    final hillPath = ui.Path()
      ..moveTo(0, horizonY + 4)
      ..quadraticBezierTo(w * 0.22, horizonY - 18, w * 0.45, horizonY - 2)
      ..quadraticBezierTo(w * 0.74, horizonY - 22, w, horizonY - 4)
      ..lineTo(w, horizonY + 10)
      ..lineTo(0, horizonY + 10)
      ..close();
    canvas.drawPath(hillPath, Paint()..color = const Color(0xFF86EFAC));

    _drawTinyHouse(canvas, x: w * 0.23, baseY: horizonY + 1, roofColor: const Color(0xFFEA580C));
    _drawTinyHouse(canvas, x: w * 0.32, baseY: horizonY + 2, roofColor: const Color(0xFF2563EB), scale: 0.85);
    _drawTinyHouse(canvas, x: w * 0.72, baseY: horizonY + 1, roofColor: const Color(0xFFDB2777), scale: 0.92);
    _drawTinyHouse(canvas, x: w * 0.80, baseY: horizonY + 2, roofColor: const Color(0xFFD97706), scale: 0.82);

    // 3) 싱그러운 잔디 바탕
    final grassRect = Rect.fromLTWH(0, horizonY, w, h - horizonY);
    canvas.drawRect(
      grassRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF74C365),
            Color(0xFF5CB85C),
            Color(0xFF4CA64C),
          ],
        ).createShader(grassRect),
    );

    // 잔디 위 부드러운 햇빛 줄무늬
    final stripePaint = Paint()..color = Colors.white.withValues(alpha: 0.06);
    for (double y = horizonY + 10; y < h; y += 26) {
      canvas.drawRect(Rect.fromLTWH(0, y, w, 12), stripePaint);
    }

    // 4) 따뜻한 햇살 돌바닥 광장 (라운드 플라자 + 돌 타일 격자 + 중앙 원형 패턴)
    final plazaMarginX = (w * 0.055).clamp(14.0, 28.0);
    final plazaRect = Rect.fromLTRB(
      plazaMarginX,
      horizonY + 10,
      w - plazaMarginX,
      h - 10,
    );
    final plazaRRect = RRect.fromRectAndRadius(
      plazaRect,
      const Radius.circular(26),
    );

    // 연석(테두리) 그림자 & 스톤 보더
    canvas.drawRRect(
      plazaRRect.shift(const Offset(0, 3)),
      Paint()..color = const Color(0xFF2E6B2E).withValues(alpha: 0.35),
    );
    canvas.drawRRect(
      plazaRRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFF6EEDF),
            Color(0xFFECE0C8),
            Color(0xFFE3D3B5),
          ],
        ).createShader(plazaRect),
    );

    // 돌바닥 내부 격자 타일 (클리핑)
    canvas.save();
    canvas.clipRRect(plazaRRect);
    final tileLinePaint = Paint()
      ..color = const Color(0xFFCBB894).withValues(alpha: 0.45)
      ..strokeWidth = 1.0;
    const tileH = 22.0;
    const tileW = 34.0;
    var r = 0;
    for (double y = plazaRect.top + tileH; y < plazaRect.bottom; y += tileH) {
      canvas.drawLine(
        Offset(plazaRect.left, y),
        Offset(plazaRect.right, y),
        tileLinePaint,
      );
      final offset = r.isEven ? 0.0 : tileW * 0.5;
      for (double x = plazaRect.left + offset; x < plazaRect.right; x += tileW) {
        canvas.drawLine(Offset(x, y - tileH), Offset(x, y), tileLinePaint);
      }
      r++;
    }

    // 광장 바닥 중앙 원형 모자이크 문양
    final floorCenter = Offset(w * 0.5, horizonY + (h - horizonY) * 0.57);
    final circleRx = (plazaRect.width * 0.24).clamp(54.0, 96.0);
    final circleRy = (plazaRect.height * 0.22).clamp(26.0, 44.0);
    canvas.drawOval(
      Rect.fromCenter(center: floorCenter, width: circleRx * 2, height: circleRy * 2),
      Paint()..color = const Color(0xFFFAF5E8).withValues(alpha: 0.72),
    );
    canvas.drawOval(
      Rect.fromCenter(center: floorCenter, width: circleRx * 2, height: circleRy * 2),
      Paint()
        ..color = const Color(0xFFD6B98C)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: floorCenter,
        width: circleRx * 1.48,
        height: circleRy * 1.48,
      ),
      Paint()
        ..color = const Color(0xFFE2C9A2)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
    canvas.restore();

    // 광장 외곽 밝은 석재 연석 테두리
    canvas.drawRRect(
      plazaRRect,
      Paint()
        ..color = const Color(0xFFD9C7A3)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4,
    );

    // 5) 좌/우 공원 벤치 & 가로등
    _drawParkBench(canvas, Offset(w * 0.20, horizonY + 26));
    _drawParkBench(canvas, Offset(w * 0.80, horizonY + 26));

    // 6) 상단 중앙 애니메이션 분수대 (버블파이터/마을 광장 시그니처)
    _drawAnimatedFountain(canvas, Offset(w * 0.5, horizonY + 22));

    // 7) 좌/우 둥글둥글한 가로수 & 덤불 + 꽃밭
    _drawCuteTree(canvas, Offset(w * 0.07, horizonY + 18), scale: 1.05);
    _drawCuteTree(canvas, Offset(w * 0.93, horizonY + 18), scale: 1.05);
    _drawCuteTree(canvas, Offset(w * 0.14, horizonY + 6), scale: 0.78);
    _drawCuteTree(canvas, Offset(w * 0.86, horizonY + 6), scale: 0.78);

    // 잔디 가장자리 알록달록 꽃송이
    _drawFlowerPatch(canvas, Offset(w * 0.035, h * 0.56));
    _drawFlowerPatch(canvas, Offset(w * 0.965, h * 0.52));
    _drawFlowerPatch(canvas, Offset(w * 0.04, h * 0.84));
    _drawFlowerPatch(canvas, Offset(w * 0.96, h * 0.82));
    _drawFlowerPatch(canvas, Offset(w * 0.34, horizonY + 10));
    _drawFlowerPatch(canvas, Offset(w * 0.66, horizonY + 10));

    // 8) 상단 우드 마을 팻말 (하늘 위 깔끔하게 배치)
    final signRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(w * 0.5, 16), width: 132, height: 22),
      const Radius.circular(11),
    );
    canvas.drawRRect(
      signRect.shift(const Offset(0, 2)),
      Paint()..color = Colors.black.withValues(alpha: 0.14),
    );
    canvas.drawRRect(
      signRect,
      Paint()..color = const Color(0xFF7C4A27).withValues(alpha: 0.90),
    );
    canvas.drawRRect(
      signRect,
      Paint()
        ..color = const Color(0xFFFDE68A).withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    _drawCenteredText(
      canvas,
      game.benchTitle,
      Offset(w * 0.5, 16),
      const TextStyle(
        color: Color(0xFFFFFBEB),
        fontSize: 10.5,
        fontWeight: FontWeight.w900,
        letterSpacing: 0.3,
      ),
    );
  }

  void _drawCloud(Canvas canvas, double x, double y, double s) {
    final p = Paint()..color = Colors.white.withValues(alpha: 0.88);
    canvas.drawCircle(Offset(x, y), 11 * s, p);
    canvas.drawCircle(Offset(x - 10 * s, y + 3 * s), 8.5 * s, p);
    canvas.drawCircle(Offset(x + 11 * s, y + 3 * s), 8.5 * s, p);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(x, y + 5 * s), width: 28 * s, height: 10 * s),
        Radius.circular(5 * s),
      ),
      p,
    );
  }

  void _drawTinyHouse(
    Canvas canvas, {
    required double x,
    required double baseY,
    required Color roofColor,
    double scale = 1.0,
  }) {
    final w = 22.0 * scale;
    final h = 15.0 * scale;
    canvas.drawRect(
      Rect.fromLTWH(x - w / 2, baseY - h, w, h),
      Paint()..color = const Color(0xFFFFFBEB),
    );
    final roof = ui.Path()
      ..moveTo(x - w * 0.66, baseY - h + 1)
      ..lineTo(x, baseY - h - 10 * scale)
      ..lineTo(x + w * 0.66, baseY - h + 1)
      ..close();
    canvas.drawPath(roof, Paint()..color = roofColor);
    canvas.drawRect(
      Rect.fromCenter(
        center: Offset(x, baseY - h * 0.48),
        width: 5 * scale,
        height: 5 * scale,
      ),
      Paint()..color = const Color(0xFF93C5FD),
    );
  }

  void _drawAnimatedFountain(Canvas canvas, Offset center) {
    // 바닥 그림자
    canvas.drawOval(
      Rect.fromCenter(center: center + const Offset(0, 5), width: 82, height: 28),
      Paint()..color = Colors.black.withValues(alpha: 0.16),
    );
    // 외곽 대리석 수조
    canvas.drawOval(
      Rect.fromCenter(center: center, width: 78, height: 26),
      Paint()..color = const Color(0xFFE5E7EB),
    );
    canvas.drawOval(
      Rect.fromCenter(center: center, width: 78, height: 26),
      Paint()
        ..color = const Color(0xFFCBD5E1)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );

    // 하늘빛 반짝이는 물 수면
    final waterRect = Rect.fromCenter(
      center: center + const Offset(0, -1),
      width: 66,
      height: 18,
    );
    canvas.drawOval(
      waterRect,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0xFF7DD3FC), Color(0xFF0EA5E9)],
        ).createShader(waterRect),
    );

    // 애니메이션 수면 물결 링
    final ripplePhase = (_time * 0.9) % 1.0;
    canvas.drawOval(
      Rect.fromCenter(
        center: center + const Offset(0, -1),
        width: 24 + ripplePhase * 34,
        height: 6 + ripplePhase * 10,
      ),
      Paint()
        ..color = Colors.white.withValues(alpha: (1 - ripplePhase) * 0.65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3,
    );

    // 중앙 기둥 & 상단 작은 수반
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: center + const Offset(0, -11), width: 10, height: 18),
        const Radius.circular(3),
      ),
      Paint()..color = const Color(0xFFF3F4F6),
    );
    canvas.drawOval(
      Rect.fromCenter(center: center + const Offset(0, -18), width: 26, height: 9),
      Paint()..color = const Color(0xFFE5E7EB),
    );
    canvas.drawOval(
      Rect.fromCenter(center: center + const Offset(0, -19), width: 20, height: 6),
      Paint()..color = const Color(0xFF38BDF8),
    );

    // 좌/우 포물선 물줄기 애니메이션
    final nozzle = center + const Offset(0, -20);
    final jetPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;

    final pulse = math.sin(_time * 6) * 1.6;
    for (final dir in [-1.0, 1.0]) {
      final arc = ui.Path()
        ..moveTo(nozzle.dx, nozzle.dy)
        ..quadraticBezierTo(
          nozzle.dx + dir * 13,
          nozzle.dy - 14 + pulse,
          center.dx + dir * 22,
          center.dy - 1,
        );
      canvas.drawPath(arc, jetPaint);

      // 날아가는 물방울 점
      final dropT = (_time * 1.7 + (dir > 0 ? 0.5 : 0.0)) % 1.0;
      final inv = 1 - dropT;
      final dx = inv * inv * nozzle.dx +
          2 * inv * dropT * (nozzle.dx + dir * 13) +
          dropT * dropT * (center.dx + dir * 22);
      final dy = inv * inv * nozzle.dy +
          2 * inv * dropT * (nozzle.dy - 14 + pulse) +
          dropT * dropT * (center.dy - 1);
      canvas.drawCircle(
        Offset(dx, dy),
        2.1,
        Paint()..color = const Color(0xFFE0F2FE),
      );
    }

    // 상단 중앙 물보라
    canvas.drawCircle(
      nozzle + Offset(0, -3 + pulse * 0.5),
      3.5,
      Paint()..color = Colors.white.withValues(alpha: 0.9),
    );
  }

  void _drawParkBench(Canvas canvas, Offset center) {
    // 그림자
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: center + const Offset(0, 6), width: 40, height: 9),
        const Radius.circular(4),
      ),
      Paint()..color = Colors.black.withValues(alpha: 0.16),
    );
    // 벤치 철제 다리
    final legPaint = Paint()
      ..color = const Color(0xFF475569)
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(center + const Offset(-14, -4), center + const Offset(-14, 6), legPaint);
    canvas.drawLine(center + const Offset(14, -4), center + const Offset(14, 6), legPaint);
    // 등받이 & 좌석 원목 판자
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: center + const Offset(0, -5), width: 38, height: 6),
        const Radius.circular(2.5),
      ),
      Paint()..color = const Color(0xFFB45309),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: center + const Offset(0, 1.5), width: 40, height: 5.5),
        const Radius.circular(2.5),
      ),
      Paint()..color = const Color(0xFFD97706),
    );
  }

  void _drawCuteTree(Canvas canvas, Offset base, {double scale = 1.0}) {
    // 나무 그림자
    canvas.drawOval(
      Rect.fromCenter(
        center: base + Offset(0, 3 * scale),
        width: 30 * scale,
        height: 10 * scale,
      ),
      Paint()..color = Colors.black.withValues(alpha: 0.18),
    );
    // 기둥
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: base + Offset(0, -8 * scale),
          width: 7.5 * scale,
          height: 18 * scale,
        ),
        Radius.circular(3 * scale),
      ),
      Paint()..color = const Color(0xFF8B5A2B),
    );
    // 둥근 잎사귀 3단
    canvas.drawCircle(
      base + Offset(-8 * scale, -19 * scale),
      11 * scale,
      Paint()..color = const Color(0xFF22C55E),
    );
    canvas.drawCircle(
      base + Offset(8 * scale, -18 * scale),
      10.5 * scale,
      Paint()..color = const Color(0xFF16A34A),
    );
    canvas.drawCircle(
      base + Offset(0, -25 * scale),
      13 * scale,
      Paint()..color = const Color(0xFF4ADE80),
    );
    // 나무 위 작은 열매/꽃 포인트
    canvas.drawCircle(
      base + Offset(-4 * scale, -26 * scale),
      2.0 * scale,
      Paint()..color = const Color(0xFFFDE047),
    );
    canvas.drawCircle(
      base + Offset(6 * scale, -21 * scale),
      2.0 * scale,
      Paint()..color = const Color(0xFFFDA4AF),
    );
  }

  void _drawFlowerPatch(Canvas canvas, Offset c) {
    const colors = [
      Color(0xFFFDE047),
      Color(0xFFFDA4AF),
      Color(0xFFFFFFFF),
    ];
    const offsets = [
      Offset(-4, -2),
      Offset(4, 1),
      Offset(0, 4),
    ];
    for (var i = 0; i < 3; i++) {
      canvas.drawCircle(c + offsets[i], 2.5, Paint()..color = colors[i]);
    }
  }

  /// ⚖️ 클래식 원목 대법정 렌더링 (사건 상세 전용)
  void _renderCourtroomPlaza(Canvas canvas, double w, double h) {
    final wallH = (h * 0.25).clamp(58.0, 96.0);
    final railY = wallH + (h * 0.08).clamp(18.0, 34.0);

    final wallRect = Rect.fromLTWH(0, 0, w, wallH);
    canvas.drawRect(
      wallRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF2B1B14), Color(0xFF3D251A)],
        ).createShader(wallRect),
    );

    final moldingPaint = Paint()
      ..color = const Color(0xFF1F120C).withValues(alpha: 0.45)
      ..strokeWidth = 1.2;
    const panelSpacing = 42.0;
    for (double x = panelSpacing; x < w; x += panelSpacing) {
      canvas.drawLine(Offset(x, 0), Offset(x, wallH), moldingPaint);
    }
    canvas.drawRect(
      Rect.fromLTWH(0, wallH - 5, w, 5),
      Paint()..color = const Color(0xFF5A3724),
    );

    _drawPillarAndSconce(canvas, x: w * 0.12, wallH: wallH);
    _drawPillarAndSconce(canvas, x: w * 0.88, wallH: wallH);

    final floorRect = Rect.fromLTWH(0, wallH, w, h - wallH);
    canvas.drawRect(
      floorRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF472F21), Color(0xFF352116), Color(0xFF261710)],
        ).createShader(floorRect),
    );

    const plankH = 22.0;
    final plankLinePaint = Paint()
      ..color = const Color(0xFF1B100A).withValues(alpha: 0.34)
      ..strokeWidth = 1.0;
    final plankHighlightPaint = Paint()
      ..color = const Color(0xFFD6A87C).withValues(alpha: 0.05)
      ..strokeWidth = 1.0;
    var rowIdx = 0;
    for (double y = wallH + plankH; y < h; y += plankH) {
      canvas.drawLine(Offset(0, y), Offset(w, y), plankLinePaint);
      canvas.drawLine(Offset(0, y + 1), Offset(w, y + 1), plankHighlightPaint);
      final stagger = rowIdx.isEven ? 0.0 : 34.0;
      for (double x = stagger + 54; x < w; x += 72) {
        canvas.drawLine(Offset(x, y - plankH), Offset(x, y), plankLinePaint);
      }
      rowIdx++;
    }

    final carpetW = (w * 0.24).clamp(76.0, 124.0);
    final carpetLeft = (w - carpetW) * 0.5;
    final carpetRect = Rect.fromLTWH(carpetLeft, wallH, carpetW, h - wallH);
    canvas.drawRect(
      carpetRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Color(0xFF6B1826),
            Color(0xFF8C1D30),
            Color(0xFF6B1826),
          ],
        ).createShader(carpetRect),
    );
    final goldTrimPaint = Paint()
      ..color = const Color(0xFFD99B38).withValues(alpha: 0.85)
      ..strokeWidth = 2.0;
    canvas.drawLine(
      Offset(carpetLeft + 5, wallH),
      Offset(carpetLeft + 5, h),
      goldTrimPaint,
    );
    canvas.drawLine(
      Offset(carpetLeft + carpetW - 5, wallH),
      Offset(carpetLeft + carpetW - 5, h),
      goldTrimPaint,
    );

    final sideDeskW = (w * 0.17).clamp(46.0, 82.0);
    const sideDeskH = 18.0;
    _drawMiniWoodenDesk(
      canvas,
      Rect.fromLTWH(w * 0.06, wallH + 6, sideDeskW, sideDeskH),
    );
    _drawMiniWoodenDesk(
      canvas,
      Rect.fromLTWH(w * 0.94 - sideDeskW, wallH + 6, sideDeskW, sideDeskH),
    );

    _drawWoodenRailing(canvas, 12, carpetLeft - 10, railY);
    _drawWoodenRailing(canvas, carpetLeft + carpetW + 10, w - 12, railY);

    final benchW = (w * 0.48).clamp(166.0, 260.0);
    final benchH = (wallH * 0.70).clamp(40.0, 62.0);
    final benchLeft = (w - benchW) * 0.5;
    final benchTop = wallH - benchH + 14;

    final chairRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(w * 0.5, benchTop - 4),
        width: 34,
        height: 22,
      ),
      const Radius.circular(9),
    );
    canvas.drawRRect(
      chairRect,
      Paint()..color = const Color(0xFF5B1B22),
    );
    canvas.drawRRect(
      chairRect,
      Paint()
        ..color = const Color(0xFFD99B38).withValues(alpha: 0.7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(benchLeft - 3, benchTop + 6, benchW + 6, benchH),
        const Radius.circular(8),
      ),
      Paint()..color = Colors.black.withValues(alpha: 0.35),
    );

    final benchRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(benchLeft, benchTop, benchW, benchH),
      const Radius.circular(6),
    );
    canvas.drawRRect(
      benchRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF6B3C22), Color(0xFF472514)],
        ).createShader(benchRect.outerRect),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(benchLeft - 4, benchTop - 2, benchW + 8, 9),
        const Radius.circular(4),
      ),
      Paint()..color = const Color(0xFF8C5332),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(benchLeft + 8, benchTop + 11, benchW - 16, benchH - 17),
        const Radius.circular(4),
      ),
      Paint()
        ..color = const Color(0xFFD99B38).withValues(alpha: 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    final gavelX = benchLeft + benchW - 26;
    final gavelY = benchTop + 1;
    canvas.drawOval(
      Rect.fromCenter(center: Offset(gavelX, gavelY + 2), width: 12, height: 4),
      Paint()..color = const Color(0xFF2D160B),
    );
    canvas.drawLine(
      Offset(gavelX - 8, gavelY + 1),
      Offset(gavelX + 2, gavelY - 4),
      Paint()
        ..color = const Color(0xFFF5C156)
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(gavelX + 2, gavelY - 5),
          width: 9,
          height: 5,
        ),
        const Radius.circular(1.5),
      ),
      Paint()..color = const Color(0xFFD99B38),
    );

    _drawCenteredText(
      canvas,
      game.benchTitle,
      Offset(w * 0.5, benchTop + benchH * 0.57),
      const TextStyle(
        color: Color(0xFFFDE68A),
        fontSize: 11.5,
        fontWeight: FontWeight.w900,
        letterSpacing: 0.5,
      ),
    );

    final lightRect = Rect.fromLTWH(0, 0, w, h);
    canvas.drawRect(
      lightRect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, -0.35),
          radius: 0.95,
          colors: [
            const Color(0xFFFFE4B5).withValues(alpha: 0.08),
            Colors.transparent,
            Colors.black.withValues(alpha: 0.28),
          ],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(lightRect),
    );
  }

  void _drawPillarAndSconce(
    Canvas canvas, {
    required double x,
    required double wallH,
  }) {
    final pillarRect = Rect.fromLTWH(x - 8, 0, 16, wallH);
    canvas.drawRect(
      pillarRect,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF4A3122), Color(0xFF6B4834), Color(0xFF3E271A)],
        ).createShader(pillarRect),
    );
    final lampCenter = Offset(x, wallH * 0.42);
    canvas.drawCircle(
      lampCenter,
      22,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFFFD580).withValues(alpha: 0.42),
            const Color(0xFFFFB74D).withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromCircle(center: lampCenter, radius: 22)),
    );
    canvas.drawCircle(
      lampCenter,
      4.2,
      Paint()..color = const Color(0xFFFFF3C4),
    );
  }

  void _drawMiniWoodenDesk(Canvas canvas, Rect rect) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        rect.shift(const Offset(0, 3)),
        const Radius.circular(4),
      ),
      Paint()..color = Colors.black.withValues(alpha: 0.25),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(4)),
      Paint()..color = const Color(0xFF5D3721),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(rect.left + 2, rect.top + 2, rect.width - 4, 4),
        const Radius.circular(2),
      ),
      Paint()..color = const Color(0xFF7D4E31),
    );
  }

  void _drawWoodenRailing(Canvas canvas, double startX, double endX, double y) {
    if (endX - startX < 18) return;
    canvas.drawLine(
      Offset(startX, y + 6),
      Offset(endX, y + 6),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.25)
        ..strokeWidth = 3,
    );
    final postPaint = Paint()
      ..color = const Color(0xFF6E4127)
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    for (double x = startX + 6; x <= endX - 6; x += 26) {
      canvas.drawLine(Offset(x, y - 3), Offset(x, y + 5), postPaint);
    }
    canvas.drawLine(
      Offset(startX, y - 3),
      Offset(endX, y - 3),
      Paint()
        ..color = const Color(0xFF8E5838)
        ..strokeWidth = 4.5
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(
      Offset(endX, y - 3),
      3.5,
      Paint()..color = const Color(0xFFD99B38),
    );
    canvas.drawCircle(
      Offset(startX, y - 3),
      3.5,
      Paint()..color = const Color(0xFFD99B38),
    );
  }

  void _drawCenteredText(
    Canvas canvas,
    String text,
    Offset center,
    TextStyle style,
  ) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    tp.paint(canvas, Offset(center.dx - tp.width / 2, center.dy - tp.height / 2));
  }
}

/// 바닥 터치 시 퍼져나가는 이동 리플 이펙트
class _TapRippleComponent extends PositionComponent {
  _TapRippleComponent({
    required super.position,
    this.color = const Color(0xFFF5C156),
  });

  final Color color;
  double _elapsed = 0;
  static const _duration = 0.45;

  @override
  void update(double dt) {
    super.update(dt);
    _elapsed += dt;
    if (_elapsed >= _duration) {
      removeFromParent();
    }
  }

  @override
  void render(Canvas canvas) {
    final t = (_elapsed / _duration).clamp(0.0, 1.0);
    final radius = 8 + t * 22;
    final paint = Paint()
      ..color = color.withValues(alpha: (1 - t) * 0.8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0 * (1 - t * 0.5);
    canvas.drawCircle(Offset.zero, radius, paint);
  }
}

/// 타격 순간 퍼지는 깔끔한 충격파 & 스파크 파티클 (텍스트 없음)
class _ImpactBurstEffect extends PositionComponent {
  _ImpactBurstEffect({
    required super.position,
    required this.color,
  });

  final Color color;
  double _elapsed = 0;
  static const _duration = 0.42;

  @override
  void update(double dt) {
    super.update(dt);
    _elapsed += dt;
    if (_elapsed >= _duration) {
      removeFromParent();
    }
  }

  @override
  void render(Canvas canvas) {
    final t = (_elapsed / _duration).clamp(0.0, 1.0);
    final opacity = (1.0 - t).clamp(0.0, 1.0);

    canvas.drawCircle(
      Offset.zero,
      7 + t * 22,
      Paint()
        ..color = color.withValues(alpha: opacity * 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2 * (1 - t * 0.5),
    );

    for (var i = 0; i < 6; i++) {
      final angle = (math.pi * 2 / 6) * i + 0.25;
      final dist = 6 + t * 24;
      final px = math.cos(angle) * dist;
      final py = math.sin(angle) * dist;
      canvas.drawCircle(
        Offset(px, py),
        2.6 * (1 - t * 0.6),
        Paint()..color = color.withValues(alpha: opacity),
      );
    }
  }
}

/// ❄️ 눈덩이 / 🪨 돌멩이 포물선 투척 및 명중 파편 컴포넌트 (텍스트 없음)
class _ProjectileEffect extends Component {
  _ProjectileEffect({
    required this.startPos,
    required this.kind,
    this.target,
    this.fallbackPos,
  }) : assert(target != null || fallbackPos != null);

  final Vector2 startPos;
  final _PlazaAvatarComponent? target;
  final Vector2? fallbackPos;
  final String kind;

  double _elapsed = 0;
  bool _impactTriggered = false;

  static const _flightDuration = 0.42;
  static const _burstDuration = 0.42;
  static const _totalDuration = _flightDuration + _burstDuration;

  @override
  void update(double dt) {
    super.update(dt);
    _elapsed += dt;
    if (_elapsed >= _flightDuration && !_impactTriggered) {
      _impactTriggered = true;
      if (target != null && target!.isMounted) {
        target!.applyHitReaction(kind);
      }
    }
    if (_elapsed >= _totalDuration) {
      removeFromParent();
    }
  }

  @override
  void render(Canvas canvas) {
    final targetCenter = target != null
        ? Offset(target!.position.x, target!.position.y - 28)
        : Offset(fallbackPos!.x, fallbackPos!.y);
    final isSnow = kind == 'snowball';

    if (_elapsed < _flightDuration) {
      final t = (_elapsed / _flightDuration).clamp(0.0, 1.0);
      final x = ui.lerpDouble(startPos.x, targetCenter.dx, t)!;
      final linearY = ui.lerpDouble(startPos.y, targetCenter.dy, t)!;
      final arcY = linearY - math.sin(t * math.pi) * 44;
      final cur = Offset(x, arcY);

      if (isSnow) {
        canvas.drawCircle(
          cur,
          9,
          Paint()..color = const Color(0xFFBAE6FD).withValues(alpha: 0.55),
        );
        canvas.drawCircle(
          cur,
          6.5,
          Paint()..color = Colors.white,
        );
      } else {
        canvas.save();
        canvas.translate(cur.dx, cur.dy);
        canvas.rotate(t * 10);
        final rockPath = ui.Path()
          ..moveTo(-7, -2)
          ..lineTo(-2, -7)
          ..lineTo(6, -5)
          ..lineTo(8, 3)
          ..lineTo(1, 7)
          ..lineTo(-6, 5)
          ..close();
        canvas.drawPath(rockPath, Paint()..color = const Color(0xFF94A3B8));
        canvas.drawPath(
          rockPath,
          Paint()
            ..color = const Color(0xFF334155)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4,
        );
        canvas.restore();
      }
    } else {
      final bt = ((_elapsed - _flightDuration) / _burstDuration).clamp(0.0, 1.0);
      final opacity = (1.0 - bt).clamp(0.0, 1.0);
      final particleColor = isSnow ? Colors.white : const Color(0xFFCBD5E1);
      final ringColor =
          isSnow ? const Color(0xFF7DD3FC) : const Color(0xFF94A3B8);

      canvas.drawCircle(
        targetCenter,
        6 + bt * 18,
        Paint()
          ..color = ringColor.withValues(alpha: opacity * 0.7)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8 * (1 - bt * 0.5),
      );

      for (var i = 0; i < 8; i++) {
        final angle = (math.pi * 2 / 8) * i + 0.3;
        final dist = 6 + bt * 26;
        final px = targetCenter.dx + math.cos(angle) * dist;
        final py = targetCenter.dy + math.sin(angle) * dist + bt * 8;
        canvas.drawCircle(
          Offset(px, py),
          isSnow ? 3.2 * (1 - bt * 0.5) : 2.8 * (1 - bt * 0.5),
          Paint()..color = particleColor.withValues(alpha: opacity),
        );
      }
    }
  }
}

/// 개별 배심원 2D 아바타 컴포넌트
class _PlazaAvatarComponent extends PositionComponent
    with HasGameReference<CourtroomPlazaGame> {
  _PlazaAvatarComponent({
    required PlazaAvatarState state,
    required this.isMe,
  })  : _state = state,
        _currentNx = state.nx,
        _currentNy = state.ny,
        _targetNx = state.nx,
        _targetNy = state.ny;

  final bool isMe;
  PlazaAvatarState _state;

  double _currentNx;
  double _currentNy;
  double _targetNx;
  double _targetNy;

  double _animTime = 0;
  double _hitTimer = 0;
  String _lastHitType = '';
  bool _isMoving = false;
  bool _isRemoved = false;
  int _loadGen = 0;
  AvatarConfig? _loadedConfig;
  PictureInfo? _pictureInfo;

  double _swingElapsed = 0;
  double _swingDuration = 0;
  double _swingFacing = -1.0;
  bool _swingImpactFired = false;
  _PlazaAvatarComponent? _swingTarget;
  Offset _lungeOffset = Offset.zero;

  bool get _isSwingingHammer =>
      _swingDuration > 0 && _swingElapsed < _swingDuration;

  String get uid => _state.uid;
  String get nickname => _state.nickname;

  static const double _avatarWidth = 54;
  static const double _avatarHeight = 63;

  Color get _tierRingColor {
    if (isMe) return const Color(0xFFF59E0B);
    if (_state.level >= 20) return const Color(0xFFF59E0B);
    if (_state.level >= 10) return const Color(0xFFEF4444);
    if (_state.level >= 5) return const Color(0xFF0EA5E9);
    return const Color(0xFF64748B);
  }

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    _syncPixelPosition();
    await _loadAvatarPicture(_state.avatarConfig);
  }

  @override
  void onRemove() {
    _isRemoved = true;
    _swingTarget = null;
    _loadGen++;
    _pictureInfo?.picture.dispose();
    _pictureInfo = null;
    super.onRemove();
  }

  void applyState(PlazaAvatarState next) {
    final needReload =
        _pictureInfo == null || next.avatarConfig != _loadedConfig;
    _state = next;
    _targetNx = next.nx;
    _targetNy = next.ny;
    if (needReload) {
      unawaited(_loadAvatarPicture(next.avatarConfig));
    }
  }

  void applyHitReaction(String actionType) {
    _hitTimer = 0.60;
    _lastHitType = actionType;
  }

  void startHammerSwing({
    _PlazaAvatarComponent? target,
    required double facingDir,
  }) {
    _swingTarget = target;
    _swingFacing = facingDir >= 0 ? 1.0 : -1.0;
    _swingElapsed = 0;
    _swingDuration = target != null ? 0.68 : 0.48;
    _swingImpactFired = false;
    _lungeOffset = Offset.zero;
  }

  void setTargetNormalized(double nx, double ny) {
    _targetNx = nx.clamp(0.08, 0.92);
    _targetNy = ny.clamp(0.36, 0.89);
  }

  void showBubbleImmediate(String text) {
    _state = _state.copyWith(
      nx: _currentNx,
      ny: _currentNy,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
      bubbleText: text,
      bubbleAtMs: DateTime.now().millisecondsSinceEpoch,
    );
  }

  Future<void> _loadAvatarPicture(AvatarConfig config) async {
    final gen = ++_loadGen;
    try {
      final svg = AvatarSvgBuilder.build(
        config,
        fullBody: true,
        includeBackground: false,
      );
      final info = await vg.loadPicture(SvgStringLoader(svg), null);
      if (gen != _loadGen || _isRemoved) {
        info.picture.dispose();
        return;
      }
      _pictureInfo?.picture.dispose();
      _pictureInfo = info;
      _loadedConfig = config;
    } catch (e) {
      debugPrint('아바타 SVG 로드 실패: $e');
    }
  }

  bool containsPointCanvas(Vector2 tapPos) {
    final rect = Rect.fromCenter(
      center: Offset(position.x, position.y - _avatarHeight * 0.48),
      width: _avatarWidth * 0.9,
      height: _avatarHeight,
    );
    return rect.contains(Offset(tapPos.x, tapPos.y));
  }

  void _syncPixelPosition() {
    if (game.size.x <= 0 || game.size.y <= 0) return;
    position.setValues(_currentNx * game.size.x, _currentNy * game.size.y);
    priority = _isSwingingHammer
        ? (position.y + _lungeOffset.dy).round() + 30
        : position.y.round();
  }

  void _updateHammerSwing(double dt) {
    if (!_isSwingingHammer) {
      _lungeOffset = Offset.zero;
      return;
    }

    _swingElapsed += dt;
    final target = _swingTarget;
    final hasTarget = target != null && target.isMounted;

    if (hasTarget) {
      final desiredX = target.position.x - _swingFacing * 30 - position.x;
      final desiredY = target.position.y + 3 - position.y;
      final totalT = (_swingElapsed / _swingDuration).clamp(0.0, 1.0);

      double dashFactor;
      if (totalT < 0.26) {
        dashFactor = Curves.easeOutCubic.transform(totalT / 0.26);
      } else if (totalT < 0.70) {
        dashFactor = 1.0;
      } else {
        dashFactor =
            1.0 - Curves.easeInOutCubic.transform((totalT - 0.70) / 0.30);
      }
      _lungeOffset = Offset(desiredX * dashFactor, desiredY * dashFactor);

      if (!_swingImpactFired && totalT >= 0.42) {
        _swingImpactFired = true;
        target.applyHitReaction('hammer');
        game.spawnImpactBurst(
          Vector2(target.position.x, target.position.y - 44),
        );
      }
    } else {
      final totalT = (_swingElapsed / _swingDuration).clamp(0.0, 1.0);
      final hop = math.sin(totalT * math.pi);
      _lungeOffset = Offset(_swingFacing * 14 * hop, -5 * hop);

      if (!_swingImpactFired && totalT >= 0.45) {
        _swingImpactFired = true;
        game.spawnImpactBurst(
          Vector2(
            position.x + _lungeOffset.dx + _swingFacing * 32,
            position.y + _lungeOffset.dy - 24,
          ),
        );
      }
    }

    if (_swingElapsed >= _swingDuration) {
      _swingDuration = 0;
      _swingElapsed = 0;
      _swingTarget = null;
      _lungeOffset = Offset.zero;
    }
  }

  ({double angle, double scale, double trailAlpha}) _hammerSwingPose() {
    final t = (_swingElapsed / _swingDuration).clamp(0.0, 1.0);
    if (_swingTarget != null) {
      if (t < 0.26) {
        final p = Curves.easeOut.transform(t / 0.26);
        return (
          angle: ui.lerpDouble(-0.35, 0.95, p)!,
          scale: ui.lerpDouble(1.0, 1.25, p)!,
          trailAlpha: 0.0,
        );
      } else if (t < 0.44) {
        final p = Curves.easeInCubic.transform((t - 0.26) / 0.18);
        return (
          angle: ui.lerpDouble(0.95, -1.78, p)!,
          scale: 1.32,
          trailAlpha: math.sin(p * math.pi) * 0.75,
        );
      } else if (t < 0.68) {
        final p = (t - 0.44) / 0.24;
        return (
          angle: ui.lerpDouble(-1.78, -1.45, p)!,
          scale: ui.lerpDouble(1.32, 1.15, p)!,
          trailAlpha: (1 - p) * 0.35,
        );
      } else {
        final p = Curves.easeOut.transform((t - 0.68) / 0.32);
        return (
          angle: ui.lerpDouble(-1.45, -0.35, p)!,
          scale: ui.lerpDouble(1.15, 1.0, p)!,
          trailAlpha: 0.0,
        );
      }
    } else {
      if (t < 0.28) {
        final p = Curves.easeOut.transform(t / 0.28);
        return (
          angle: ui.lerpDouble(-0.35, 0.95, p)!,
          scale: ui.lerpDouble(1.0, 1.28, p)!,
          trailAlpha: 0.0,
        );
      } else if (t < 0.48) {
        final p = Curves.easeInCubic.transform((t - 0.28) / 0.20);
        return (
          angle: ui.lerpDouble(0.95, -1.78, p)!,
          scale: 1.32,
          trailAlpha: math.sin(p * math.pi) * 0.75,
        );
      } else {
        final p = Curves.easeOut.transform((t - 0.48) / 0.52);
        return (
          angle: ui.lerpDouble(-1.78, -0.35, p)!,
          scale: ui.lerpDouble(1.32, 1.0, p)!,
          trailAlpha: (1 - p) * 0.25,
        );
      }
    }
  }

  @override
  void update(double dt) {
    super.update(dt);
    _animTime += dt;
    if (_hitTimer > 0) {
      _hitTimer = (_hitTimer - dt).clamp(0.0, 1.0);
    }

    final dx = _targetNx - _currentNx;
    final dy = _targetNy - _currentNy;
    final dist = math.sqrt(dx * dx + dy * dy);

    if (dist > 0.002) {
      _isMoving = true;
      const moveSpeed = 0.52;
      final step = moveSpeed * dt;
      if (step >= dist) {
        _currentNx = _targetNx;
        _currentNy = _targetNy;
      } else {
        _currentNx += (dx / dist) * step;
        _currentNy += (dy / dist) * step;
      }
    } else {
      _isMoving = false;
    }

    _updateHammerSwing(dt);
    _syncPixelPosition();
  }

  @override
  void render(Canvas canvas) {
    final accentColor = _tierRingColor;
    final isVillage = game.theme == PlazaTheme.village;

    canvas.save();
    canvas.translate(_lungeOffset.dx, _lungeOffset.dy);

    // 1) 발밑 그림자 & 본인/레벨 링
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(0, 1), width: 38, height: 13),
      Paint()..color = Colors.black.withValues(alpha: isVillage ? 0.22 : 0.34),
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: 38, height: 13),
      Paint()
        ..color = accentColor.withValues(alpha: isMe ? 0.95 : 0.65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = isMe ? 2.2 : 1.4,
    );

    // 2) 걷기 바운스 / 대기 호흡 / 피격 흔들림
    final bobY = _isMoving
        ? -math.sin(_animTime * 16).abs() * 5.5
        : math.sin(_animTime * 2.8) * 1.4;

    var shakeX = 0.0;
    var scaleX = 1.0;
    var scaleY = 1.0;
    if (_hitTimer > 0) {
      if (_lastHitType == 'hammer') {
        final squash = math.sin((_hitTimer / 0.60) * math.pi) * 0.28;
        scaleY = 1.0 - squash;
        scaleX = 1.0 + squash * 0.7;
      } else {
        shakeX = math.sin(_hitTimer * 52) * 5.0 * (_hitTimer / 0.60);
      }
    }

    // 3) 전신 SVG 캐릭터 + 손에 든 도구 렌더링
    final info = _pictureInfo;
    canvas.save();
    canvas.translate(shakeX, 0);
    canvas.scale(scaleX, scaleY);

    if (info != null && info.size.width > 0 && info.size.height > 0) {
      canvas.save();
      canvas.translate(
        -_avatarWidth / 2,
        -_avatarHeight + 3 + bobY,
      );
      canvas.scale(
        _avatarWidth / info.size.width,
        _avatarHeight / info.size.height,
      );
      canvas.drawPicture(info.picture);
      canvas.restore();
    } else {
      canvas.drawCircle(
        Offset(0, -34 + bobY),
        10,
        Paint()..color = const Color(0xFFFFD7BA),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(0, -16 + bobY),
            width: 22,
            height: 20,
          ),
          const Radius.circular(8),
        ),
        Paint()..color = accentColor.withValues(alpha: 0.85),
      );
    }

    if (_isSwingingHammer) {
      _drawSwingingHammer(canvas, bobY);
    } else if (isMe && game.activeTool != PlazaTool.normal) {
      _drawHeldTool(canvas, game.activeTool, bobY);
    }
    canvas.restore();

    // 뿅망치 피격 시 머리 위 어지럼 별 회전
    if (_hitTimer > 0 && _lastHitType == 'hammer') {
      for (var i = 0; i < 3; i++) {
        final angle = _animTime * 9 + (math.pi * 2 / 3) * i;
        final sx = math.cos(angle) * 15;
        final sy = -_avatarHeight - 4 + math.sin(angle) * 4;
        canvas.drawCircle(
          Offset(sx, sy),
          2.6,
          Paint()..color = const Color(0xFFFDE047),
        );
      }
    }

    // 4) 발밑 닉네임 태그
    final nameText = isMe ? '★ ${_state.nickname}' : _state.nickname;
    final namePainter = TextPainter(
      text: TextSpan(
        text: nameText,
        style: TextStyle(
          color: isMe ? const Color(0xFFFDE047) : Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: 88);

    final pillRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: const Offset(0, 15),
        width: namePainter.width + 12,
        height: 16,
      ),
      const Radius.circular(8),
    );
    canvas.drawRRect(
      pillRect,
      Paint()..color = const Color(0xFF1A110C).withValues(alpha: 0.78),
    );
    canvas.drawRRect(
      pillRect,
      Paint()
        ..color = accentColor.withValues(alpha: 0.75)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    namePainter.paint(
      canvas,
      Offset(-namePainter.width / 2, 15 - namePainter.height / 2),
    );

    // 5) 머리 위 7초 임시 말풍선
    if (_state.hasActiveBubble) {
      _drawSpeechBubble(
        canvas,
        _state.bubbleText!,
        yBottom: -_avatarHeight - 4 + bobY,
        opacity: _state.bubbleOpacity,
        borderColor: accentColor,
      );
    }

    canvas.restore();
  }

  void _drawSwingingHammer(Canvas canvas, double bobY) {
    final pose = _hammerSwingPose();

    canvas.save();
    if (_swingFacing > 0) {
      canvas.scale(-1, 1);
    }

    if (pose.trailAlpha > 0.02) {
      canvas.drawArc(
        Rect.fromCircle(center: Offset(-16, -22 + bobY), radius: 28),
        -math.pi * 0.92,
        math.pi * 0.65,
        false,
        Paint()
          ..color = const Color(0xFFFDE047).withValues(alpha: pose.trailAlpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4.5
          ..strokeCap = StrokeCap.round,
      );
    }

    canvas.translate(-16, -20 + bobY);
    canvas.rotate(pose.angle);
    canvas.scale(pose.scale, pose.scale);
    _paintHammerGeometry(canvas);
    canvas.restore();
  }

  void _paintHammerGeometry(Canvas canvas) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-2.2, -16, 4.4, 20),
        const Radius.circular(2.2),
      ),
      Paint()..color = const Color(0xFFFACC15),
    );
    final head = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-12, -25, 24, 12),
      const Radius.circular(4.5),
    );
    canvas.drawRRect(head, Paint()..color = const Color(0xFFEF4444));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-4, -25, 8, 12),
        const Radius.circular(1.5),
      ),
      Paint()..color = const Color(0xFFFDE047),
    );
    canvas.drawRRect(
      head,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.78)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
  }

  void _drawHeldTool(Canvas canvas, PlazaTool tool, double bobY) {
    final sway = math.sin(_animTime * 4.5) * 0.08;

    canvas.save();
    canvas.translate(-18, -17 + bobY);
    canvas.rotate(-0.35 + sway);

    if (tool == PlazaTool.hammer) {
      _paintHammerGeometry(canvas);
    } else if (tool == PlazaTool.snowball) {
      canvas.drawCircle(
        const Offset(0, -3),
        8.5,
        Paint()..color = const Color(0xFF7DD3FC).withValues(alpha: 0.45),
      );
      canvas.drawCircle(
        const Offset(0, -3),
        6.2,
        Paint()..color = Colors.white,
      );
      canvas.drawCircle(
        const Offset(-2, -5),
        1.8,
        Paint()..color = const Color(0xFFE0F2FE),
      );
    } else if (tool == PlazaTool.stone) {
      final rockPath = ui.Path()
        ..moveTo(-6, -2)
        ..lineTo(-2, -7)
        ..lineTo(5, -5)
        ..lineTo(7, 2)
        ..lineTo(1, 5)
        ..lineTo(-5, 4)
        ..close();
      canvas.drawPath(rockPath, Paint()..color = const Color(0xFF94A3B8));
      canvas.drawPath(
        rockPath,
        Paint()
          ..color = const Color(0xFF334155)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3,
      );
    }

    canvas.restore();
  }

  void _drawSpeechBubble(
    Canvas canvas,
    String text, {
    required double yBottom,
    required double opacity,
    required Color borderColor,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: const Color(0xFF1C1917).withValues(alpha: opacity),
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          height: 1.25,
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      maxLines: 2,
      ellipsis: '…',
    )..layout(maxWidth: 132);

    final boxW = (tp.width + 16).clamp(44.0, 148.0);
    final boxH = tp.height + 10;
    final boxRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(-boxW / 2, yBottom - boxH - 6, boxW, boxH),
      const Radius.circular(10),
    );

    canvas.drawRRect(
      boxRect.shift(const Offset(0, 2)),
      Paint()..color = Colors.black.withValues(alpha: 0.25 * opacity),
    );
    canvas.drawRRect(
      boxRect,
      Paint()..color = const Color(0xFFFFFBF2).withValues(alpha: 0.97 * opacity),
    );
    canvas.drawRRect(
      boxRect,
      Paint()
        ..color = borderColor.withValues(alpha: 0.85 * opacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    final tail = ui.Path()
      ..moveTo(-5, yBottom - 6)
      ..lineTo(5, yBottom - 6)
      ..lineTo(0, yBottom)
      ..close();
    canvas.drawPath(
      tail,
      Paint()..color = const Color(0xFFFFFBF2).withValues(alpha: 0.97 * opacity),
    );

    tp.paint(
      canvas,
      Offset(-tp.width / 2, yBottom - boxH - 6 + (boxH - tp.height) / 2),
    );
  }
}