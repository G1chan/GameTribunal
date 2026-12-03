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

/// Flame 기반 2D 실시간 대법정 광장 게임 엔진
class CourtroomPlazaGame extends FlameGame with TapCallbacks {
  CourtroomPlazaGame({
    required this.myUid,
    required this.onMoveSelf,
    required this.onTapOtherAvatar,
    this.onUseToolOnAvatar,
  });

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
  Color backgroundColor() => const Color(0xFF231610);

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
      // 아바타가 손에 든 뿅망치를 직접 휘두르는 근접 스윙 애니메이션 실행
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
    //    - 나를 터치하면 항상 내 프로필 시트 오픈
    //    - 다른 배심원을 도구 장착 상태에서 터치하면 해당 상대를 직접 타격/투척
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

    // 2) 법정 플로어 바닥 탭 → 내 아바타 이동 + 골드 리플 이펙트
    final nx = (tapPos.x / size.x).clamp(0.08, 0.92);
    final ny = (tapPos.y / size.y).clamp(0.36, 0.89);

    add(
      _TapRippleComponent(
        position: Vector2(nx * size.x, ny * size.y),
      )..priority = -10,
    );

    moveMyAvatarLocal(nx, ny);
    onMoveSelf(nx, ny);
  }
}

/// 자연스러운 클래식 원목 대법정 배경 렌더링 컴포넌트
class _CourtroomFloorComponent extends Component
    with HasGameReference<CourtroomPlazaGame> {
  @override
  void render(Canvas canvas) {
    final w = game.size.x;
    final h = game.size.y;
    if (w <= 0 || h <= 0) return;

    final wallH = (h * 0.25).clamp(58.0, 96.0);
    final railY = wallH + (h * 0.08).clamp(18.0, 34.0);

    // 1) 상단 원목 판넬 벽면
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

    // 2) 좌/우 클래식 대리석 기둥 & 따뜻한 벽등 글로우
    _drawPillarAndSconce(canvas, x: w * 0.12, wallH: wallH);
    _drawPillarAndSconce(canvas, x: w * 0.88, wallH: wallH);

    // 3) 따뜻한 마호가니 원목 마룻바닥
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

    // 4) 중앙 버건디·골드 레드 카펫 러너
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

    // 5) 좌/우 원목 변론대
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

    // 6) 방청석 / 배심원 플로어 경계 원목 난간
    _drawWoodenRailing(canvas, 12, carpetLeft - 10, railY);
    _drawWoodenRailing(canvas, carpetLeft + carpetW + 10, w - 12, railY);

    // 7) 상단 중앙 마호가니 재판장 단상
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
      '⚖️ 겜문철 대법정',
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

/// 바닥 터치 시 퍼져나가는 황금 이동 리플 이펙트
class _TapRippleComponent extends PositionComponent {
  _TapRippleComponent({required super.position});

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
      ..color = const Color(0xFFF5C156).withValues(alpha: (1 - t) * 0.8)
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

    // 충격파 링
    canvas.drawCircle(
      Offset.zero,
      7 + t * 22,
      Paint()
        ..color = color.withValues(alpha: opacity * 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2 * (1 - t * 0.5),
    );

    // 6방향 스파크 점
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
  final String kind; // 'snowball' | 'stone'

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
      // 명중 시 깔끔한 파편 & 충격 링만 표시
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

/// 개별 배심원 2D 아바타 컴포넌트 (전신 SVG + 직접 뿅망치 스윙 + 이동 보간 + 말풍선 + 피격 리액션)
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

  // 손에 든 뿅망치 직접 휘두르기 애니메이션 상태
  double _swingElapsed = 0;
  double _swingDuration = 0;
  double _swingFacing = -1.0; // -1.0: 좌측 스윙, +1.0: 우측 스윙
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
    if (isMe) return const Color(0xFFFACC15);
    if (_state.level >= 20) return const Color(0xFFF59E0B);
    if (_state.level >= 10) return const Color(0xFFEF4444);
    if (_state.level >= 5) return const Color(0xFF38BDF8);
    return const Color(0xFFE2E8F0);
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

  /// 손에 든 뿅망치로 직접 내려찍는 모션 시작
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
      // 상대 옆 30px 지점까지 대시 → 내려찍기 → 제자리 복귀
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

      // 정확히 망치가 내려찍히는 시점(0.42)에 타격 판정 및 충격파 생성
      if (!_swingImpactFired && totalT >= 0.42) {
        _swingImpactFired = true;
        target.applyHitReaction('hammer');
        game.spawnImpactBurst(
          Vector2(target.position.x, target.position.y - 44),
        );
      }
    } else {
      // 혼자 테스트: 앞쪽으로 살짝 도약하며 힘차게 휘두르기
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

  /// 현재 스윙 진행도에 따른 뿅망치 각도 및 모션 블러 강도 계산
  ({double angle, double scale, double trailAlpha}) _hammerSwingPose() {
    final t = (_swingElapsed / _swingDuration).clamp(0.0, 1.0);
    if (_swingTarget != null) {
      // 대시(0~0.26): 머리 뒤로 치켜들기 → 스윙(0.26~0.44): 빠르게 내려찍기 → 회수(0.44~1.0)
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
      // 혼자 테스트 스윙: 치켜들기(0~0.28) → 내려찍기(0.28~0.48) → 복귀(0.48~1.0)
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

    canvas.save();
    canvas.translate(_lungeOffset.dx, _lungeOffset.dy);

    // 1) 발밑 바닥 그림자 & 레벨/본인 링
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(0, 1), width: 38, height: 13),
      Paint()..color = Colors.black.withValues(alpha: 0.34),
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: 38, height: 13),
      Paint()
        ..color = accentColor.withValues(alpha: isMe ? 0.95 : 0.65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = isMe ? 2.2 : 1.4,
    );

    // 2) 걷기 바운스 / 대기 호흡 / 피격 흔들림 계산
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
      Paint()..color = const Color(0xFF1A110C).withValues(alpha: 0.80),
    );
    canvas.drawRRect(
      pillRect,
      Paint()
        ..color = accentColor.withValues(alpha: 0.65)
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

  /// 손에 든 뿅망치를 직접 치켜들어 내려찍는 그래픽 + 스윙 모션 호
  void _drawSwingingHammer(Canvas canvas, double bobY) {
    final pose = _hammerSwingPose();

    canvas.save();
    if (_swingFacing > 0) {
      canvas.scale(-1, 1);
    }

    // 스윙 시 궤적 모션 호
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
    // 손잡이
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-2.2, -16, 4.4, 20),
        const Radius.circular(2.2),
      ),
      Paint()..color = const Color(0xFFFACC15),
    );
    // 뿅망치 빨간 헤드 + 노란 띠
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
      Paint()..color = Colors.black.withValues(alpha: 0.28 * opacity),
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