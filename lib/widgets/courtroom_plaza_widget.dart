import 'dart:async';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import '../screens/avatar_studio_page.dart';
import '../services/auth_service.dart';
import '../services/plaza_service.dart';
import '../services/sound_effect_service.dart';
import '../services/user_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'courtroom_plaza_game.dart';
import 'juror_profile_sheet.dart';
export 'courtroom_plaza_game.dart' show PlazaTheme;

/// 외부(사건 상세 빠른 댓글 등)에서 광장 내 내 아바타 말풍선을 띄우기 위한 컨트롤러
class CourtroomPlazaController {
  void Function(String text)? _onShout;

  void shout(String text) => _onShout?.call(text);
}

/// 2D 대법정 / 메인 광장 공용 위젯
class CourtroomPlazaWidget extends StatefulWidget {
  const CourtroomPlazaWidget({
    super.key,
    required this.caseId,
    required this.isUnlocked,
    this.mySide,
    this.controller,
    this.onPostAsComment,
    this.height = 310,
    this.managePresence = true,
    this.isFullscreen = false,
    this.initialAvatars = const <PlazaAvatarState>[],
    this.title = '2D 배심원 대법정',
    this.benchTitle = '⚖️ 겜문철 대법정',
    this.showQuickShouts = true,
    this.theme = PlazaTheme.courtroom,
  });

  final String caseId;
  final bool isUnlocked;
  final String? mySide;
  final CourtroomPlazaController? controller;
  final Future<bool> Function(String text)? onPostAsComment;
  final double height;
  final bool managePresence;
  final bool isFullscreen;
  final List<PlazaAvatarState> initialAvatars;
  final String title;
  final String benchTitle;
  final bool showQuickShouts;
  final PlazaTheme theme;

  @override
  State<CourtroomPlazaWidget> createState() => _CourtroomPlazaWidgetState();
}

class _CourtroomPlazaWidgetState extends State<CourtroomPlazaWidget> {
  static const _quickShouts = [
    '명백한 과실!',
    '억울합니다!',
    '반박 불가',
    '판사님!',
    '다시 돌려봐요',
  ];

  static const _toolItems = [
    (tool: PlazaTool.normal, label: '🚶 기본'),
    (tool: PlazaTool.hammer, label: '🔨 뿅망치'),
    (tool: PlazaTool.snowball, label: '❄️ 눈덩이'),
    (tool: PlazaTool.stone, label: '🪨 돌멩이'),
  ];

  final _shoutController = TextEditingController();

  CourtroomPlazaGame? _game;
  StreamSubscription<List<PlazaAvatarState>>? _plazaSub;
  StreamSubscription<UserProfile?>? _profileSub;

  late List<PlazaAvatarState> _latestAvatars = List.of(widget.initialAvatars);
  UserProfile? _myProfile;
  PlazaTool _selectedTool = PlazaTool.normal;
  bool _joined = false;
  bool _postAlsoToComments = false;
  bool _isSendingShout = false;
  DateTime _lastMoveSent = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastActionSent = DateTime.fromMillisecondsSinceEpoch(0);

  String? get _uid => AuthService.instance.currentUser?.uid;

  @override
  void initState() {
    super.initState();
    widget.controller?._onShout = _handleExternalShout;
    if (widget.isUnlocked) {
      _activatePlaza();
    }
  }

  @override
  void didUpdateWidget(covariant CourtroomPlazaWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?._onShout = null;
      widget.controller?._onShout = _handleExternalShout;
    }
    if (!oldWidget.isUnlocked && widget.isUnlocked) {
      _activatePlaza();
    }
  }

  @override
  void dispose() {
    widget.controller?._onShout = null;
    _plazaSub?.cancel();
    _profileSub?.cancel();
    _shoutController.dispose();
    if (widget.managePresence && _joined && _uid != null) {
      unawaited(
        PlazaService.instance.leavePlaza(caseId: widget.caseId, uid: _uid!),
      );
    }
    super.dispose();
  }

  void _activatePlaza() {
    if (_game != null) return;
    final uid = _uid ?? '';

    _game = CourtroomPlazaGame(
      myUid: uid,
      benchTitle: widget.benchTitle,
      theme: widget.theme,
      onMoveSelf: _handleMoveSelf,
      onTapOtherAvatar: (targetUid, targetNick) {
        if (!mounted) return;
        showJurorProfileSheet(
          context,
          uid: targetUid,
          fallbackNickname: targetNick,
        );
      },
      onUseToolOnAvatar: _handleUseToolOnAvatar,
    )..activeTool = _selectedTool;

    if (_latestAvatars.isNotEmpty) {
      _game!.syncAvatars(_latestAvatars);
    }

    _plazaSub = PlazaService.instance.watchPlaza(widget.caseId).listen((list) {
      if (!mounted) return;
      _latestAvatars = list;
      _game?.syncAvatars(list);
      setState(() {});
    });

    if (uid.isNotEmpty) {
      _profileSub = UserService.instance.watchUser(uid).listen((profile) {
        final prevAvatar = _myProfile?.avatarConfig;
        final prevNick = _myProfile?.nickname;
        final prevLevel = _myProfile?.level;
        _myProfile = profile;
        if (profile == null) return;

        if (!_joined) {
          _joined = true;
          if (widget.managePresence) {
            unawaited(_joinNow(profile));
          }
        } else if (widget.managePresence &&
            (prevAvatar != profile.avatarConfig ||
                prevNick != profile.nickname ||
                prevLevel != profile.level)) {
          unawaited(
            PlazaService.instance.updateAvatarAppearance(
              caseId: widget.caseId,
              uid: uid,
              nickname: profile.nickname,
              level: profile.level,
              avatarConfig: profile.avatarConfig,
            ),
          );
        }
      });
    }
  }

  Future<void> _joinNow(UserProfile profile) async {
    final uid = _uid;
    if (uid == null) return;

    final joinedState = await PlazaService.instance.joinPlaza(
      caseId: widget.caseId,
      uid: uid,
      nickname: profile.nickname,
      level: profile.level,
      avatarConfig: profile.avatarConfig,
    );

    if (!mounted) return;
    if (_latestAvatars.every((a) => a.uid != uid)) {
      _latestAvatars = [..._latestAvatars, joinedState];
      _game?.syncAvatars(_latestAvatars);
      setState(() {});
    }
  }

  void _selectTool(PlazaTool tool) {
    setState(() => _selectedTool = tool);
    _game?.activeTool = tool;
  }

  void _triggerActionButton() {
    if (_selectedTool == PlazaTool.normal) return;
    final targetUid =
        _game?.findNearestOtherAvatarUid() ?? CourtroomPlazaGame.airTargetId;
    _handleUseToolOnAvatar(targetUid, _selectedTool);
  }

  void _handleUseToolOnAvatar(String targetUid, PlazaTool tool) {
    final uid = _uid;
    if (uid == null || tool == PlazaTool.normal) return;

    final now = DateTime.now();
    if (now.difference(_lastActionSent).inMilliseconds < 650) return;
    _lastActionSent = now;

    final nowMs = now.millisecondsSinceEpoch;
    final actionType = tool.name;

    _game?.triggerAction(
      actorUid: uid,
      targetUid: targetUid,
      actionType: actionType,
      actionAtMs: nowMs,
    );

    if (tool == PlazaTool.hammer) {
      unawaited(SoundEffectService.instance.playBonk());
    } else {
      unawaited(SoundEffectService.instance.playThrow());
    }

    unawaited(
      PlazaService.instance.sendAction(
        caseId: widget.caseId,
        uid: uid,
        actionType: actionType,
        targetUid: targetUid,
        actionAtMs: nowMs,
      ),
    );
  }

  void _handleMoveSelf(double nx, double ny) {
    final uid = _uid;
    if (uid == null) return;
    unawaited(SoundEffectService.instance.playStep());

    final now = DateTime.now();
    if (now.difference(_lastMoveSent).inMilliseconds < 180) return;
    _lastMoveSent = now;

    unawaited(
      PlazaService.instance.moveAvatar(
        caseId: widget.caseId,
        uid: uid,
        nx: nx,
        ny: ny,
      ),
    );
  }

  void _handleExternalShout(String text) {
    final uid = _uid;
    if (uid == null || !widget.isUnlocked) return;
    _game?.showMyBubbleLocal(text);
    unawaited(SoundEffectService.instance.playBubblePop());
    unawaited(
      PlazaService.instance.sendBubble(
        caseId: widget.caseId,
        uid: uid,
        text: text,
      ),
    );
  }

  Future<void> _sendShout(String rawText, {bool allowCommentPost = true}) async {
    final text = rawText.trim();
    final uid = _uid;
    if (text.isEmpty || uid == null || _isSendingShout) return;

    setState(() => _isSendingShout = true);
    try {
      if (allowCommentPost &&
          _postAlsoToComments &&
          widget.onPostAsComment != null) {
        final ok = await widget.onPostAsComment!(text);
        if (!ok) return;
      }

      _game?.showMyBubbleLocal(text);
      unawaited(SoundEffectService.instance.playBubblePop());
      await PlazaService.instance.sendBubble(
        caseId: widget.caseId,
        uid: uid,
        text: text,
      );
      if (mounted && rawText == _shoutController.text) {
        _shoutController.clear();
      }
    } finally {
      if (mounted) setState(() => _isSendingShout = false);
    }
  }

  void _openFullscreen() {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(
            title: Text(
              widget.title,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
            ),
            actions: [
              IconButton(
                tooltip: '내 아바타 꾸미기',
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const AvatarStudioPage()),
                ),
                icon: const Icon(Icons.auto_fix_high_rounded),
              ),
            ],
          ),
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: CourtroomPlazaWidget(
                caseId: widget.caseId,
                isUnlocked: true,
                theme: widget.theme,
                title: widget.title,
                benchTitle: widget.benchTitle,
                showQuickShouts: widget.showQuickShouts,
                onPostAsComment: widget.onPostAsComment,
                managePresence: false,
                isFullscreen: true,
                initialAvatars: _latestAvatars,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isUnlocked) {
      return _LockedPlazaCard(
        onOpenStudio: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const AvatarStudioPage()),
        ),
      );
    }

    final muted = SoundEffectService.instance.isMuted;

    final canvasWidget = ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: _game != null
          ? GameWidget(game: _game!)
          : const Center(child: CircularProgressIndicator()),
    );

    final hintText = switch (_selectedTool) {
      PlazaTool.normal => '바닥 터치: 이동 · 캐릭터 터치: 프로필 확인',
      PlazaTool.hammer => '오른쪽 [때리기] 버튼 또는 다른 배심원을 터치하세요',
      PlazaTool.snowball => '오른쪽 [던지기] 버튼 또는 다른 배심원을 터치하세요',
      PlazaTool.stone => '오른쪽 [던지기] 버튼 또는 다른 배심원을 터치하세요',
    };

    final actionButtonLabel = switch (_selectedTool) {
      PlazaTool.normal => '액션',
      PlazaTool.hammer => '🔨 때리기',
      PlazaTool.snowball => '❄️ 던지기',
      PlazaTool.stone => '🪨 던지기',
    };

    return Container(
      decoration: BoxDecoration(
        color: context.surfaceColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0xFFD99B38).withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        mainAxisSize: widget.isFullscreen ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 상단 헤더 바
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 6),
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: Color(0xFF10B981),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  widget.title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFD99B38).withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '접속 ${_latestAvatars.length}명',
                    style: const TextStyle(
                      color: Color(0xFFF59E0B),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: muted ? '효과음 켜기' : '효과음 끄기',
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    SoundEffectService.instance.toggleMute();
                    setState(() {});
                  },
                  icon: Icon(
                    muted
                        ? Icons.volume_off_rounded
                        : Icons.volume_up_rounded,
                    size: 19,
                    color: context.mutedColor,
                  ),
                ),
                if (!widget.isFullscreen)
                  IconButton(
                    tooltip: '전체 화면으로 크게 보기',
                    visualDensity: VisualDensity.compact,
                    onPressed: _openFullscreen,
                    icon: const Icon(
                      Icons.open_in_full_rounded,
                      size: 18,
                      color: AppColors.primary,
                    ),
                  ),
              ],
            ),
          ),

          // Flame 2D 원목 광장 캔버스
          if (widget.isFullscreen)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: SizedBox.expand(child: canvasWidget),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: SizedBox(
                height: widget.height,
                width: double.infinity,
                child: canvasWidget,
              ),
            ),

          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: Row(
              children: [
                Icon(
                  Icons.touch_app_rounded,
                  size: 14,
                  color: _selectedTool == PlazaTool.normal
                      ? context.mutedColor
                      : AppColors.red,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    hintText,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: _selectedTool == PlazaTool.normal
                          ? context.mutedColor
                          : AppColors.red,
                      fontSize: 11,
                      fontWeight: _selectedTool == PlazaTool.normal
                          ? FontWeight.normal
                          : FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                InkWell(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const AvatarStudioPage()),
                  ),
                  child: const Text(
                    '아바타 꾸미기 >',
                    style: TextStyle(
                      color: AppColors.primary,
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // 장난감 선택 칩 + 우측 실행 버튼
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 36,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _toolItems.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 6),
                      itemBuilder: (_, index) {
                        final item = _toolItems[index];
                        final active = _selectedTool == item.tool;
                        return ChoiceChip(
                          label: Text(item.label),
                          selected: active,
                          visualDensity: VisualDensity.compact,
                          selectedColor: context.redPaleColor,
                          labelStyle: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w900,
                            color: active ? AppColors.red : context.inkColor,
                          ),
                          onSelected: (_) => _selectTool(item.tool),
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _selectedTool == PlazaTool.normal
                      ? null
                      : _triggerActionButton,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.red,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    minimumSize: const Size(74, 34),
                  ),
                  child: Text(
                    actionButtonLabel,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),

          // 빠른 말풍선 외치기 칩 (사건 법정에서만 표시, 메인 광장에서는 숨김)
          if (widget.showQuickShouts)
            SizedBox(
              height: 34,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                scrollDirection: Axis.horizontal,
                itemCount: _quickShouts.length,
                separatorBuilder: (_, __) => const SizedBox(width: 6),
                itemBuilder: (_, index) {
                  final shout = _quickShouts[index];
                  return ActionChip(
                    label: Text(
                      shout,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _sendShout(shout, allowCommentPost: false),
                  );
                },
              ),
            ),

          // 광장 말풍선 입력바
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _shoutController,
                        maxLength: 48,
                        onSubmitted: (v) => _sendShout(v),
                        decoration: const InputDecoration(
                          counterText: '',
                          isDense: true,
                          hintText: '광장에서 말풍선 외치기 (7초 표시)',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _isSendingShout
                          ? null
                          : () => _sendShout(_shoutController.text),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        minimumSize: const Size(64, 42),
                      ),
                      child: Text(_isSendingShout ? '...' : '외치기'),
                    ),
                  ],
                ),
                if (widget.onPostAsComment != null)
                  Row(
                    children: [
                      SizedBox(
                        width: 24,
                        height: 26,
                        child: Checkbox(
                          value: _postAlsoToComments,
                          activeColor: AppColors.primary,
                          onChanged: (v) => setState(
                            () => _postAlsoToComments = v ?? false,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: GestureDetector(
                          onTap: () => setState(
                            () => _postAlsoToComments = !_postAlsoToComments,
                          ),
                          child: Text(
                            '외친 내용을 사건 판독 댓글로도 함께 등록 (+15 XP)',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: context.mutedColor,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LockedPlazaCard extends StatelessWidget {
  const _LockedPlazaCard({required this.onOpenStudio});
  final VoidCallback onOpenStudio;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF362117),
            Color(0xFF22140D),
          ],
        ),
        border: Border.all(
          color: const Color(0xFFD99B38).withValues(alpha: 0.55),
        ),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.gavel_rounded,
            color: Color(0xFFFDE047),
            size: 32,
          ),
          const SizedBox(height: 8),
          const Text(
            '2D 배심원 대법정 광장 (블라인드 잠금)',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w900,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 5),
          const Text(
            '위에서 과실 판정 투표를 완료하면 내 커스텀 아바타로 대법정 광장에 입장해\n다른 배심원들과 자유롭게 이동하며 말풍선·뿅망치·눈싸움으로 소통할 수 있습니다.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white70,
              fontSize: 12,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: onOpenStudio,
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFFFDE68A),
              side: BorderSide(
                color: const Color(0xFFD99B38).withValues(alpha: 0.65),
              ),
              visualDensity: VisualDensity.compact,
            ),
            icon: const Icon(Icons.auto_fix_high_rounded, size: 15),
            label: const Text(
              '입장 전 내 아바타 미리 꾸미기',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}