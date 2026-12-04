import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../services/auth_service.dart';
import '../services/minigame_service.dart';
import '../services/sound_effect_service.dart';
import '../services/user_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

enum _GamePhase { ready, playing, gameOver }

enum _HoleState { empty, up, whacked, missed }

class _MoleHole {
  _HoleState state = _HoleState.empty;
  bool isGolden = false;
  int stateStartedMs = 0;
  int stayDurationMs = 1200;
  int lastPoints = 0;
}

class MoleMinigamePage extends StatefulWidget {
  const MoleMinigamePage({super.key});

  @override
  State<MoleMinigamePage> createState() => _MoleMinigamePageState();
}

class _MoleMinigamePageState extends State<MoleMinigamePage> {
  static const int _holeCount = 9;
  static const int _maxConsecutiveMisses = 5;

  final _rng = math.Random();
  final List<_MoleHole> _holes = List.generate(_holeCount, (_) => _MoleHole());

  late final Stream<List<ArcadeScoreEntry>> _scoresStream;
  Timer? _tickTimer;

  _GamePhase _phase = _GamePhase.ready;
  int _score = 0;
  int _combo = 0;
  int _maxCombo = 0;
  int _level = 1;
  int _consecutiveMisses = 0;
  int _caughtCount = 0;

  int _startedAtMs = 0;
  int _nextSpawnAtMs = 0;

  bool _isSavingScore = false;
  bool _isNewRecord = false;
  int? _personalBest;

  @override
  void initState() {
    super.initState();
    _scoresStream = MinigameService.instance.watchTopScores(limit: 15);
  }

  @override
  void dispose() {
    _tickTimer?.cancel();
    super.dispose();
  }

  void _startGame() {
    _tickTimer?.cancel();
    final now = DateTime.now().millisecondsSinceEpoch;

    for (final hole in _holes) {
      hole
        ..state = _HoleState.empty
        ..isGolden = false
        ..stateStartedMs = 0
        ..stayDurationMs = 1200
        ..lastPoints = 0;
    }

    setState(() {
      _phase = _GamePhase.playing;
      _score = 0;
      _combo = 0;
      _maxCombo = 0;
      _level = 1;
      _consecutiveMisses = 0;
      _caughtCount = 0;
      _isNewRecord = false;
      _startedAtMs = now;
      _nextSpawnAtMs = now + 350;
    });

    unawaited(SoundEffectService.instance.playBubblePop());
    _tickTimer = Timer.periodic(
      const Duration(milliseconds: 45),
      (_) => _onTick(),
    );
  }

  void _onTick() {
    if (!mounted || _phase != _GamePhase.playing) return;

    final now = DateTime.now().millisecondsSinceEpoch;
    final elapsedSec = (now - _startedAtMs) / 1000.0;

    // 시간이 지날수록 레벨 상승 & 출현/체류 속도 가속
    final nextLevel = 1 + (elapsedSec ~/ 7);
    final spawnIntervalMs =
        (940 - elapsedSec * 15.5).clamp(220.0, 940.0).round();
    final moleStayMs = (1280 - elapsedSec * 17.0).clamp(390.0, 1280.0).round();
    final maxActiveMoles = elapsedSec < 10
        ? 1
        : (elapsedSec < 24 ? 2 : (elapsedSec < 42 ? 3 : 4));

    var changed = false;
    var triggerOver = false;

    if (nextLevel != _level) {
      _level = nextLevel;
      changed = true;
    }

    // 1) 각 구멍 타이머 만료 처리
    for (final hole in _holes) {
      final age = now - hole.stateStartedMs;
      if (hole.state == _HoleState.up && age >= hole.stayDurationMs) {
        hole
          ..state = _HoleState.missed
          ..stateStartedMs = now;
        _consecutiveMisses++;
        _combo = 0;
        changed = true;
        if (_consecutiveMisses >= _maxConsecutiveMisses) {
          triggerOver = true;
          break;
        }
      } else if (hole.state == _HoleState.whacked && age >= 300) {
        hole.state = _HoleState.empty;
        changed = true;
      } else if (hole.state == _HoleState.missed && age >= 280) {
        hole.state = _HoleState.empty;
        changed = true;
      }
    }

    if (triggerOver) {
      _finishGame();
      return;
    }

    // 2) 새 두더지 출현 처리
    final activeCount = _holes.where((h) => h.state == _HoleState.up).length;
    if (now >= _nextSpawnAtMs && activeCount < maxActiveMoles) {
      final emptyIndices = <int>[];
      for (var i = 0; i < _holes.length; i++) {
        if (_holes[i].state == _HoleState.empty) emptyIndices.add(i);
      }

      if (emptyIndices.isNotEmpty) {
        final pick = emptyIndices[_rng.nextInt(emptyIndices.length)];
        final isGolden = _rng.nextDouble() < 0.16;
        final jitter = _rng.nextInt(140) - 70;
        final stay = isGolden
            ? (moleStayMs * 0.82).clamp(340.0, 1100.0).round()
            : (moleStayMs + jitter).clamp(380, 1320);

        _holes[pick]
          ..state = _HoleState.up
          ..isGolden = isGolden
          ..stateStartedMs = now
          ..stayDurationMs = stay;

        final intervalJitter = _rng.nextInt(130) - 55;
        _nextSpawnAtMs = now + (spawnIntervalMs + intervalJitter).clamp(190, 1000);
        changed = true;
      }
    }

    if (changed && mounted) {
      setState(() {});
    }
  }

  void _tapHole(int index) {
    if (_phase != _GamePhase.playing) return;
    final hole = _holes[index];
    if (hole.state != _HoleState.up) return;

    final now = DateTime.now().millisecondsSinceEpoch;
    _combo++;
    if (_combo > _maxCombo) _maxCombo = _combo;
    _caughtCount++;
    _consecutiveMisses = 0; // 잡으면 연속 놓침 스택 초기화

    final basePoints = hole.isGolden ? 300 : 100;
    final comboBonus = (_combo >= 5 ? 50 : 0) + (_combo >= 12 ? 50 : 0);
    final gained = basePoints + comboBonus;
    _score += gained;

    hole
      ..state = _HoleState.whacked
      ..stateStartedMs = now
      ..lastPoints = gained;

    unawaited(SoundEffectService.instance.playBonk());
    setState(() {});
  }

  Future<void> _finishGame() async {
    _tickTimer?.cancel();
    unawaited(SoundEffectService.instance.playGavel());

    setState(() {
      _phase = _GamePhase.gameOver;
      _isSavingScore = true;
    });

    final user = AuthService.instance.currentUser;
    if (user == null) {
      if (mounted) setState(() => _isSavingScore = false);
      return;
    }

    try {
      final profile = await UserService.instance.ensureUserDocument(user);
      final res = await MinigameService.instance.submitScore(
        uid: user.uid,
        nickname: profile.nickname,
        score: _score,
        maxCombo: _maxCombo,
        maxLevel: _level,
      );
      if (!mounted) return;
      setState(() {
        _isNewRecord = res.isNewRecord;
        _personalBest = res.bestScore;
        _isSavingScore = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isSavingScore = false);
    }
  }

  String _rankOrdinal(int index) => switch (index) {
        0 => '1ST',
        1 => '2ND',
        2 => '3RD',
        _ => '${index + 1}TH',
      };

  Color _rankColor(int index) => switch (index) {
        0 => const Color(0xFFFACC15),
        1 => const Color(0xFFE2E8F0),
        2 => const Color(0xFFFB923C),
        _ => const Color(0xFF38BDF8),
      };

  @override
  Widget build(BuildContext context) {
    final myUid = AuthService.instance.currentUser?.uid;
    final muted = SoundEffectService.instance.isMuted;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 19),
        ),
        title: const Text(
          '뿅망치 두더지 아케이드',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
        ),
        actions: [
          IconButton(
            tooltip: muted ? '효과음 켜기' : '효과음 끄기',
            onPressed: () {
              SoundEffectService.instance.toggleMute();
              setState(() {});
            },
            icon: Icon(
              muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: StreamBuilder<List<ArcadeScoreEntry>>(
          stream: _scoresStream,
          builder: (context, snap) {
            final scores = snap.data ?? const <ArcadeScoreEntry>[];
            final myRankIdx = myUid == null
                ? -1
                : scores.indexWhere((e) => e.uid == myUid);

            if (_phase == _GamePhase.gameOver) {
              return _buildGameOverView(
                context,
                scores: scores,
                myUid: myUid,
                myRankIdx: myRankIdx,
              );
            }

            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                // 1) 상단 오락실 점수 HUD
                _buildScoreHud(context),
                const SizedBox(height: 12),

                // 2) 연속 놓침 경고 게이지 (5번 연속 놓치면 종료)
                _buildMissGauge(context),
                const SizedBox(height: 14),

                // 3) 3x3 두더지 보드 (준비 중이면 시작 오버레이 포함)
                _buildGameBoard(context),

                // 4) 준비 화면 하단 미니 TOP 5 미리보기
                if (_phase == _GamePhase.ready) ...[
                  const SizedBox(height: 18),
                  _buildRetroLeaderboardCard(
                    context,
                    scores: scores.take(5).toList(),
                    myUid: myUid,
                    title: 'HIGH SCORES · TOP 5',
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildScoreHud(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF140E24),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.primary.withValues(alpha: 0.55),
          width: 1.4,
        ),
      ),
      child: Row(
        children: [
          _HudCell(
            label: 'SCORE',
            value: _score.toString().padLeft(6, '0'),
            valueColor: const Color(0xFFFACC15),
          ),
          _HudCell(
            label: 'LEVEL',
            value: 'LV.$_level',
            valueColor: const Color(0xFF38BDF8),
          ),
          _HudCell(
            label: 'COMBO',
            value: '${_combo}x',
            valueColor:
                _combo >= 5 ? const Color(0xFFFB7185) : Colors.white,
          ),
        ],
      ),
    );
  }

  Widget _buildMissGauge(BuildContext context) {
    final danger = _consecutiveMisses >= 4;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
      decoration: BoxDecoration(
        color: context.surfaceColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: danger ? const Color(0xFFEF4444) : context.lineColor,
          width: danger ? 1.5 : 1,
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.warning_amber_rounded,
            size: 18,
            color: danger ? const Color(0xFFEF4444) : const Color(0xFFF59E0B),
          ),
          const SizedBox(width: 7),
          Text(
            '연속 놓침 ($_consecutiveMisses/$_maxConsecutiveMisses)',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w900,
              color: danger ? const Color(0xFFEF4444) : context.inkColor,
            ),
          ),
          const Spacer(),
          Row(
            children: List.generate(_maxConsecutiveMisses, (i) {
              final active = i < _consecutiveMisses;
              return Container(
                width: 18,
                height: 18,
                margin: const EdgeInsets.only(left: 5),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: active
                      ? const Color(0xFFEF4444)
                      : context.lineColor.withValues(alpha: 0.45),
                  border: Border.all(
                    color: active
                        ? const Color(0xFFFCA5A5)
                        : context.lineColor,
                  ),
                ),
                child: active
                    ? const Icon(
                        Icons.close_rounded,
                        size: 12,
                        color: Colors.white,
                      )
                    : null,
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildGameBoard(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1.0,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFF3E261B),
              Color(0xFF281710),
            ],
          ),
          border: Border.all(
            color: const Color(0xFFD99B38).withValues(alpha: 0.7),
            width: 2,
          ),
          boxShadow: const [
            BoxShadow(
              color: Colors.black38,
              blurRadius: 12,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: Stack(
          children: [
            GridView.builder(
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _holeCount,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
              ),
              itemBuilder: (_, index) => _MoleHoleTile(
                hole: _holes[index],
                onTap: () => _tapHole(index),
              ),
            ),
            if (_phase == _GamePhase.ready)
              Positioned.fill(
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF0E091A).withValues(alpha: 0.86),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text(
                        'ARCADE MINI-GAME',
                        style: TextStyle(
                          color: Color(0xFF38BDF8),
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 2.2,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        '🔨 뿅망치 두더지 잡기',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Color(0xFFFACC15),
                          fontSize: 23,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        '시간이 지날수록 두더지가 점점 빨라집니다!\n황금 두더지는 300점 · 5마리 연속 놓치면 GAME OVER',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 12.5,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 20),
                      FilledButton.icon(
                        onPressed: _startGame,
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFEF4444),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 26,
                            vertical: 14,
                          ),
                        ),
                        icon: const Icon(Icons.play_arrow_rounded, size: 22),
                        label: const Text(
                          'GAME START',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.2,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildGameOverView(
    BuildContext context, {
    required List<ArcadeScoreEntry> scores,
    required String? myUid,
    required int myRankIdx,
  }) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        // 고전 오락실 스타일 GAME OVER 스코어보드
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: const Color(0xFF0E091A),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFFACC15), width: 2),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.35),
                blurRadius: 16,
              ),
            ],
          ),
          child: Column(
            children: [
              const Text(
                'GAME OVER',
                style: TextStyle(
                  color: Color(0xFFEF4444),
                  fontSize: 30,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 3.0,
                ),
              ),
              const SizedBox(height: 6),
              if (_isNewRecord)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFACC15).withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFFACC15)),
                  ),
                  child: const Text(
                    '★ NEW HIGH SCORE! ★',
                    style: TextStyle(
                      color: Color(0xFFFACC15),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.0,
                    ),
                  ),
                )
              else
                const Text(
                  '5마리 연속 놓침으로 게임 종료',
                  style: TextStyle(color: Colors.white60, fontSize: 12),
                ),
              const SizedBox(height: 14),
              const Text(
                'FINAL SCORE',
                style: TextStyle(
                  color: Color(0xFF38BDF8),
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 2.0,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _score.toString().padLeft(6, '0'),
                style: const TextStyle(
                  color: Color(0xFFFACC15),
                  fontSize: 36,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 2.5,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _StatPill(label: '잡은 수', value: '$_caughtCount마리'),
                  _StatPill(label: '도달 레벨', value: 'LV.$_level'),
                  _StatPill(label: '최대 콤보', value: '${_maxCombo}x'),
                  if (myRankIdx >= 0)
                    _StatPill(
                      label: '현재 랭크',
                      value: _rankOrdinal(myRankIdx),
                      highlight: true,
                    ),
                ],
              ),
              if (_isSavingScore) ...[
                const SizedBox(height: 10),
                const Text(
                  '랭킹 기록 등록 중...',
                  style: TextStyle(color: Colors.white54, fontSize: 11),
                ),
              ] else if (_personalBest != null) ...[
                const SizedBox(height: 10),
                Text(
                  '내 역대 최고 기록: ${_personalBest.toString().padLeft(6, '0')} PTS',
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white70,
                        side: const BorderSide(color: Colors.white30),
                        minimumSize: const Size.fromHeight(46),
                      ),
                      child: const Text(
                        '광장으로',
                        style: TextStyle(fontWeight: FontWeight.w900),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      onPressed: _startGame,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFEF4444),
                        minimumSize: const Size.fromHeight(46),
                      ),
                      icon: const Icon(Icons.replay_rounded, size: 20),
                      label: const Text(
                        'PLAY AGAIN',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.0,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 고전 오락실 전체 명예의 전당 랭킹판
        _buildRetroLeaderboardCard(
          context,
          scores: scores,
          myUid: myUid,
          title: 'HALL OF FAME · HIGH SCORES',
        ),
      ],
    );
  }

  Widget _buildRetroLeaderboardCard(
    BuildContext context, {
    required List<ArcadeScoreEntry> scores,
    required String? myUid,
    required String title,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF100B1D),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0xFF38BDF8).withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        children: [
          Text(
            title,
            style: const TextStyle(
              color: Color(0xFFFACC15),
              fontSize: 13.5,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.8,
            ),
          ),
          const SizedBox(height: 10),
          const Row(
            children: [
              SizedBox(
                width: 44,
                child: Text(
                  'RANK',
                  style: TextStyle(
                    color: Color(0xFF38BDF8),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  'NAME',
                  style: TextStyle(
                    color: Color(0xFF38BDF8),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              SizedBox(
                width: 48,
                child: Text(
                  'LV',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Color(0xFF38BDF8),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              SizedBox(
                width: 74,
                child: Text(
                  'SCORE',
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    color: Color(0xFF38BDF8),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
          const Divider(color: Colors.white24, height: 14),
          if (scores.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Text(
                '아직 등록된 기록이 없습니다. 첫 1ST 주인공이 되어보세요!',
                style: TextStyle(color: Colors.white60, fontSize: 12),
              ),
            )
          else
            ...List.generate(scores.length, (index) {
              final entry = scores[index];
              final isMe = myUid != null && entry.uid == myUid;
              final rankCol = _rankColor(index);
              return Container(
                margin: const EdgeInsets.only(bottom: 4),
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: isMe
                      ? AppColors.primary.withValues(alpha: 0.28)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                  border: isMe
                      ? Border.all(
                          color: const Color(0xFFFACC15).withValues(alpha: 0.6),
                        )
                      : null,
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 44,
                      child: Text(
                        _rankOrdinal(index),
                        style: TextStyle(
                          color: rankCol,
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        isMe ? '★ ${entry.nickname}' : entry.nickname,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: isMe ? const Color(0xFFFDE047) : Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 48,
                      child: Text(
                        'LV.${entry.maxLevel}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 74,
                      child: Text(
                        entry.bestScore.toString().padLeft(6, '0'),
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          color: rankCol,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _HudCell extends StatelessWidget {
  const _HudCell({
    required this.label,
    required this.value,
    required this.valueColor,
  });

  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            label,
            style: const TextStyle(
              color: Colors.white54,
              fontSize: 10,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.4,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              color: valueColor,
              fontSize: 17,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.8,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          label,
          style: const TextStyle(color: Colors.white54, fontSize: 10),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            color: highlight ? const Color(0xFFFACC15) : Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w900,
          ),
        ),
      ],
    );
  }
}

/// 개별 두더지 구멍 타일 (솟아오르기 · 황금 왕관 · 피격 납작/별 · 뿅망치 타격 연출)
class _MoleHoleTile extends StatelessWidget {
  const _MoleHoleTile({
    required this.hole,
    required this.onTap,
  });

  final _MoleHole hole;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isVisible =
        hole.state == _HoleState.up || hole.state == _HoleState.whacked;
    final isWhacked = hole.state == _HoleState.whacked;
    final isMissed = hole.state == _HoleState.missed;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => onTap(),
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF1F120C),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isMissed
                ? const Color(0xFFEF4444)
                : (isWhacked
                    ? const Color(0xFFFACC15)
                    : const Color(0xFF6B4128)),
            width: isMissed || isWhacked ? 2 : 1.2,
          ),
        ),
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            // 바닥 구멍 타원
            Positioned(
              bottom: 12,
              child: Container(
                width: 68,
                height: 20,
                decoration: BoxDecoration(
                  color: const Color(0xFF0C0604),
                  borderRadius: BorderRadius.circular(34),
                  border: Border.all(
                    color: const Color(0xFF5A3724),
                    width: 1.5,
                  ),
                ),
              ),
            ),

            // 두더지 캐릭터
            AnimatedPositioned(
              duration: const Duration(milliseconds: 110),
              curve: Curves.easeOutBack,
              bottom: isVisible ? 18 : -10,
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 90),
                opacity: isVisible ? 1.0 : 0.0,
                child: AnimatedScale(
                  duration: const Duration(milliseconds: 90),
                  scale: isWhacked ? 0.86 : 1.0,
                  child: _CuteMoleAvatar(
                    isGolden: hole.isGolden,
                    isWhacked: isWhacked,
                  ),
                ),
              ),
            ),

            // 피격 시 뿅망치 타격 아이콘 & 획득 점수 팝업
            if (isWhacked) ...[
              const Positioned(
                top: 4,
                right: 6,
                child: CustomPaint(
                  size: Size(34, 34),
                  painter: _MiniHammerPainter(),
                ),
              ),
              Positioned(
                top: 6,
                left: 6,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '+${hole.lastPoints}',
                    style: TextStyle(
                      color: hole.isGolden
                          ? const Color(0xFFFACC15)
                          : const Color(0xFF7DD3FC),
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
            ],

            // 놓쳤을 때 붉은 링 표시
            if (isMissed)
              const Icon(
                Icons.close_rounded,
                color: Color(0xFFEF4444),
                size: 32,
              ),
          ],
        ),
      ),
    );
  }
}

class _CuteMoleAvatar extends StatelessWidget {
  const _CuteMoleAvatar({
    required this.isGolden,
    required this.isWhacked,
  });

  final bool isGolden;
  final bool isWhacked;

  @override
  Widget build(BuildContext context) {
    final bodyColor =
        isGolden ? const Color(0xFFF59E0B) : const Color(0xFF8B5A3C);
    final bellyColor =
        isGolden ? const Color(0xFFFDE68A) : const Color(0xFFD6B49A);

    return SizedBox(
      width: 56,
      height: 58,
      child: Stack(
        alignment: Alignment.bottomCenter,
        clipBehavior: Clip.none,
        children: [
          // 두더지 몸통
          Container(
            width: 50,
            height: isWhacked ? 40 : 48,
            decoration: BoxDecoration(
              color: bodyColor,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(26),
                bottom: Radius.circular(12),
              ),
              border: Border.all(
                color: isGolden
                    ? const Color(0xFFFEF08A)
                    : const Color(0xFF4A2B18),
                width: 1.8,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // 눈
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: isWhacked
                      ? const [
                          Text(
                            '×',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w900,
                              height: 1,
                            ),
                          ),
                          SizedBox(width: 10),
                          Text(
                            '×',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w900,
                              height: 1,
                            ),
                          ),
                        ]
                      : [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: const BoxDecoration(
                              color: Color(0xFF1C1917),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Container(
                            width: 6,
                            height: 6,
                            decoration: const BoxDecoration(
                              color: Color(0xFF1C1917),
                              shape: BoxShape.circle,
                            ),
                          ),
                        ],
                ),
                const SizedBox(height: 3),
                // 주둥이 & 분홍 코
                Container(
                  width: 22,
                  height: 12,
                  decoration: BoxDecoration(
                    color: bellyColor,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  alignment: Alignment.topCenter,
                  padding: const EdgeInsets.only(top: 2),
                  child: Container(
                    width: 8,
                    height: 5,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFB7185),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // 황금 두더지 왕관
          if (isGolden)
            const Positioned(
              top: 0,
              child: Icon(
                Icons.workspace_premium_rounded,
                color: Color(0xFFFDE047),
                size: 18,
              ),
            ),
        ],
      ),
    );
  }
}

class _MiniHammerPainter extends CustomPainter {
  const _MiniHammerPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(size.width * 0.6, size.height * 0.65);
    canvas.rotate(-0.95);

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-2.2, -12, 4.4, 18),
        const Radius.circular(2),
      ),
      Paint()..color = const Color(0xFFFACC15),
    );
    final head = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-11, -20, 22, 10),
      const Radius.circular(4),
    );
    canvas.drawRRect(head, Paint()..color = const Color(0xFFEF4444));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-3.5, -20, 7, 10),
        const Radius.circular(1.5),
      ),
      Paint()..color = const Color(0xFFFDE047),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}