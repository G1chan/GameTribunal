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

/// Flame 기반 2D 실시간 대법정 광장 게임 엔진
class CourtroomPlazaGame extends FlameGame with TapCallbacks {
  CourtroomPlazaGame({
    required this.myUid,
    required this.onMoveSelf,
    required this.onTapOtherAvatar,
  });

  final String myUid;
  final void Function(double nx, double ny) onMoveSelf;
  final void Function(String uid, String nickname) onTapOtherAvatar;

  final Map<String, _PlazaAvatarComponent> _avatars = {};
  List<PlazaAvatarState> _pendingStates = const [];
  bool _isMountedReady = false;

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

  /// 외부 스트림에서 내려온 아바타 목록을 Flame 월드에 동기화
  void syncAvatars(List<PlazaAvatarState> states) {
    _pendingStates = states;
    if (!_isMountedReady) return;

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
    }

    final toRemove = _avatars.keys
        .where((uid) => !incomingIds.contains(uid))
        .toList();
    for (final uid in toRemove) {
      final comp = _avatars.remove(uid);
      comp?.removeFromParent();
    }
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

    // 1) 앞쪽(y가 큰) 아바타부터 히트 테스트 → 다른 유저 탭 시 미니 프로필 오픈
    final sorted = _avatars.values.toList()
      ..sort((a, b) => b.position.y.compareTo(a.position.y));
    for (final avatar in sorted) {
      if (avatar.containsPointCanvas(tapPos)) {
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

    // 벽면 웨인스코팅(세로 원목 몰딩)
    final moldingPaint = Paint()
      ..color = const Color(0xFF1F120C).withValues(alpha: 0.45)
      ..strokeWidth = 1.2;
    const panelSpacing = 42.0;
    for (double x = panelSpacing; x < w; x += panelSpacing) {
      canvas.drawLine(Offset(x, 0), Offset(x, wallH), moldingPaint);
    }
    // 벽면 하단 걸레받이 몰딩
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

    // 마룻바닥 나뭇결 판자 라인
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
      final stagger = (rowIdx.isEven ? 0.0 : 34.0);
      for (double x = stagger + 54; x < w; x += 72) {
        canvas.drawLine(Offset(x, y - plankH), Offset(x, y), plankLinePaint);
      }
      rowIdx++;
    }

    // 4) 중앙 버건디·골드 레드 카펫 러너 (재판장 단상에서 하단 입구까지)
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
    // 카펫 양쪽 황금 테두리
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

    // 5) 좌/우 원목 변론대 (상단 단상 양옆에 단정하게 배치)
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

    // 6) 방청석 / 배심원 플로어 경계 원목 난간 (중앙 레드 카펫 통로 개방)
    _drawWoodenRailing(canvas, 12, carpetLeft - 10, railY);
    _drawWoodenRailing(canvas, carpetLeft + carpetW + 10, w - 12, railY);

    // 7) 상단 중앙 마호가니 재판장 단상 (Judge's Bench)
    final benchW = (w * 0.48).clamp(166.0, 260.0);
    final benchH = (wallH * 0.70).clamp(40.0, 62.0);
    final benchLeft = (w - benchW) * 0.5;
    final benchTop = wallH - benchH + 14;

    // 재판장 등받이 가죽 의자 (단상 뒤쪽 중앙)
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

    // 단상 그림자
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(benchLeft - 3, benchTop + 6, benchW + 6, benchH),
        const Radius.circular(8),
      ),
      Paint()..color = Colors.black.withValues(alpha: 0.35),
    );

    // 단상 본체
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
    // 단상 상판 턱 (밝은 원목 하이라이트)
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(benchLeft - 4, benchTop - 2, benchW + 8, 9),
        const Radius.circular(4),
      ),
      Paint()..color = const Color(0xFF8C5332),
    );
    // 단상 전면 원목 장식 프레임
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

    // 단상 위 작은 판사봉 & 받침대 (오른쪽 상판)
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
        Rect.fromCenter(center: Offset(gavelX + 2, gavelY - 5), width: 9, height: 5),
        const Radius.circular(1.5),
      ),
      Paint()..color = const Color(0xFFD99B38),
    );

    // 단상 중앙 황금 현판 텍스트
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

    // 8) 천장 중앙 은은한 법정 스포트라이트 비네팅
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
    // 기둥 본체
    final pillarRect = Rect.fromLTWH(x - 8, 0, 16, wallH);
    canvas.drawRect(
      pillarRect,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF4A3122), Color(0xFF6B4834), Color(0xFF3E271A)],
        ).createShader(pillarRect),
    );
    // 벽등 온기 글로우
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
      RRect.fromRectAndRadius(rect.shift(const Offset(0, 3)), const Radius.circular(4)),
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
    // 바닥 그림자
    canvas.drawLine(
      Offset(startX, y + 6),
      Offset(endX, y + 6),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.25)
        ..strokeWidth = 3,
    );
    // 난간 기둥
    final postPaint = Paint()
      ..color = const Color(0xFF6E4127)
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    for (double x = startX + 6; x <= endX - 6; x += 26) {
      canvas.drawLine(Offset(x, y - 3), Offset(x, y + 5), postPaint);
    }
    // 상단 가로 난간봉
    canvas.drawLine(
      Offset(startX, y - 3),
      Offset(endX, y - 3),
      Paint()
        ..color = const Color(0xFF8E5838)
        ..strokeWidth = 4.5
        ..strokeCap = StrokeCap.round,
    );
    // 황금 장식 끝단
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

/// 개별 배심원 2D 아바타 컴포넌트 (전신 SVG + 레벨 티어 링 + 이동 보간 + 임시 말풍선)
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
  bool _isMoving = false;
  bool _isRemoved = false;
  int _loadGen = 0;
  AvatarConfig? _loadedConfig;
  PictureInfo? _pictureInfo;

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
    priority = position.y.round();
  }

  @override
  void update(double dt) {
    super.update(dt);
    _animTime += dt;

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

    _syncPixelPosition();
  }

  @override
  void render(Canvas canvas) {
    final accentColor = _tierRingColor;

    // 1) 발밑 자연스러운 바닥 그림자 & 레벨/본인 링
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

    // 2) 걷기 바운스 / 대기 호흡 오프셋
    final bobY = _isMoving
        ? -math.sin(_animTime * 16).abs() * 5.5
        : math.sin(_animTime * 2.8) * 1.4;

    // 3) 전신 SVG 캐릭터 렌더링
    final info = _pictureInfo;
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
      // 디코딩 직전의 짧은 프레임용 실루엣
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