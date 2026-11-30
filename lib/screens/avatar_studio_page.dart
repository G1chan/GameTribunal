import 'dart:math' as math;
import 'package:confetti/confetti.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../models/avatar_config.dart';
import '../models/shop_item.dart';
import '../services/auth_service.dart';
import '../services/user_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/custom_avatar_view.dart';

class AvatarStudioPage extends StatefulWidget {
  const AvatarStudioPage({super.key});

  @override
  State<AvatarStudioPage> createState() => _AvatarStudioPageState();
}

class _AvatarStudioPageState extends State<AvatarStudioPage> {
  static const _slots = [
    (id: 'hat', label: '머리 장식', icon: Icons.workspace_premium_outlined),
    (id: 'outfit', label: '의상', icon: Icons.checkroom_rounded),
    (id: 'prop', label: '손 소품', icon: Icons.gavel_rounded),
    (id: 'hair', label: '헤어', icon: Icons.face_retouching_natural_rounded),
    (id: 'face', label: '표정', icon: Icons.mood_rounded),
    (id: 'skin', label: '피부 · 배경', icon: Icons.palette_outlined),
  ];

  late final ConfettiController _confettiController = ConfettiController(
    duration: const Duration(milliseconds: 1300),
  );

  AvatarConfig? _draft;
  String _selectedSlot = 'hat';
  int _bounceTick = 0;
  bool _isSaving = false;
  bool _isPurchasing = false;

  @override
  void dispose() {
    _confettiController.dispose();
    super.dispose();
  }

  void _updateDraft(AvatarConfig next) {
    setState(() {
      _draft = next;
      _bounceTick++;
    });
  }

  void _randomize(UserProfile profile) {
    final rng = math.Random();
    T pickUnlocked<T extends AvatarPartOption>(List<T> list) {
      final unlocked = list
          .where((o) => AvatarCatalog.isUnlocked(o, profile.ownedAvatarParts))
          .toList();
      return unlocked[rng.nextInt(unlocked.length)];
    }

    final current = _draft ?? profile.avatarConfig;
    _updateDraft(
      current.copyWith(
        skin: pickUnlocked(AvatarCatalog.skins).id,
        hair: pickUnlocked(AvatarCatalog.hairs).id,
        hairColor: AvatarCatalog
            .hairColors[rng.nextInt(AvatarCatalog.hairColors.length)]
            .hex,
        face: pickUnlocked(AvatarCatalog.faces).id,
        outfit: pickUnlocked(AvatarCatalog.outfits).id,
        hat: pickUnlocked(AvatarCatalog.hats).id,
        prop: pickUnlocked(AvatarCatalog.props).id,
        bgColor: AvatarCatalog
            .bgColors[rng.nextInt(AvatarCatalog.bgColors.length)]
            .hex,
      ),
    );
  }

  Future<void> _buyPart(UserProfile profile, ShopItem item) async {
    if (_isPurchasing) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text('${item.name} 구매'),
        content: Text(
          '${item.price} P로 해금하고 바로 장착할까요?\n(보유: ${profile.points} P · 명예의 전당 누적 포인트 유지)',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogCtx, true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.red),
            child: Text('${item.price} P 결제'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isPurchasing = true);
    try {
      await UserService.instance.purchaseShopItem(
        uid: profile.uid,
        item: item,
      );
      if (!mounted) return;
      _confettiController.play();
      if (item.avatarSlot != null && item.avatarPartId != null) {
        final cur = _draft ?? profile.avatarConfig;
        _updateDraft(cur.withSlot(item.avatarSlot!, item.avatarPartId!));
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${item.name} 해금 완료! 바로 착용되었습니다.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _isPurchasing = false);
    }
  }

  List<AvatarPartOption> _lockedEquippedParts(
    AvatarConfig draft,
    List<String> ownedParts,
  ) {
    final locked = <AvatarPartOption>[];
    for (final slot in const ['hat', 'outfit', 'prop', 'hair', 'face']) {
      final selectedId = draft.valueForSlot(slot);
      for (final opt in AvatarCatalog.optionsForSlot(slot)) {
        if (opt.id == selectedId && !AvatarCatalog.isUnlocked(opt, ownedParts)) {
          locked.add(opt);
        }
      }
    }
    return locked;
  }

  Future<void> _saveAvatar(UserProfile profile) async {
    final draft = _draft ?? profile.avatarConfig;
    final locked = _lockedEquippedParts(draft, profile.ownedAvatarParts);
    if (locked.isNotEmpty) {
      final names = locked.map((e) => e.label).join(', ');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('미보유 파츠($names)가 착용 중입니다. 먼저 구매하거나 무료 파츠로 변경해 주세요.'),
        ),
      );
      return;
    }

    if (_isSaving) return;
    setState(() => _isSaving = true);
    try {
      await UserService.instance.saveAvatarConfig(profile.uid, draft);
      if (!mounted) return;
      _confettiController.play();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('아바타 저장 완료! 법정 광장과 프로필에 즉시 반영됩니다.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('아바타 저장 실패: $e')),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Color _parseHex(String hex) {
    final clean = hex.replaceAll('#', '');
    return Color(int.parse('FF$clean', radix: 16));
  }

  @override
  Widget build(BuildContext context) {
    final uid = AuthService.instance.currentUser?.uid;
    if (uid == null) {
      return const Scaffold(body: Center(child: Text('로그인이 필요합니다.')));
    }

    return StreamBuilder<UserProfile?>(
      stream: UserService.instance.watchUser(uid),
      builder: (context, snapshot) {
        final profile = snapshot.data;
        if (profile == null) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final draft = _draft ?? profile.avatarConfig;
        final lockedEquipped =
            _lockedEquippedParts(draft, profile.ownedAvatarParts);
        final slotOptions = AvatarCatalog.optionsForSlot(_selectedSlot);

        return Scaffold(
          appBar: AppBar(
            leading: IconButton(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 19),
            ),
            title: const Text(
              '아바타 스튜디오',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
            ),
            actions: [
              Container(
                margin: const EdgeInsets.only(right: 8),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: context.redPaleColor,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  '${profile.points} P',
                  style: const TextStyle(
                    color: AppColors.red,
                    fontWeight: FontWeight.w900,
                    fontSize: 12,
                  ),
                ),
              ),
              IconButton(
                tooltip: '랜덤 스타일',
                onPressed: () => _randomize(profile),
                icon: const Icon(Icons.casino_outlined),
              ),
            ],
          ),
          body: Stack(
            children: [
              Column(
                children: [
                  // 1) 상단 법정 무대 프리뷰
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          _parseHex(draft.bgColor),
                          AppColors.field,
                        ],
                      ),
                      border: Border.all(
                        color: AppColors.primary.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black38,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                '${profile.nickname} · Lv.${profile.level}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            if (lockedEquipped.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF59E0B)
                                      .withValues(alpha: 0.25),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: const Color(0xFFF59E0B),
                                  ),
                                ),
                                child: Text(
                                  '피팅 체험 중 (미보유 ${lockedEquipped.length}개)',
                                  style: const TextStyle(
                                    color: Color(0xFFFDE047),
                                    fontSize: 10,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        CustomAvatarView(
                          config: draft,
                          size: 138,
                          fullBody: true,
                          includeBackground: false,
                        )
                            .animate(key: ValueKey(_bounceTick))
                            .scale(
                              begin: const Offset(0.92, 0.92),
                              end: const Offset(1.0, 1.0),
                              duration: 380.ms,
                              curve: Curves.elasticOut,
                            ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Expanded(
                              child: InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: () => _updateDraft(
                                  draft.copyWith(
                                    useAsProfile: !draft.useAsProfile,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      draft.useAsProfile
                                          ? Icons.check_box_rounded
                                          : Icons
                                              .check_box_outline_blank_rounded,
                                      size: 18,
                                      color: Colors.white,
                                    ),
                                    const SizedBox(width: 6),
                                    const Flexible(
                                      child: Text(
                                        '프로필 사진 대신 아바타 표시',
                                        style: TextStyle(
                                          color: Colors.white70,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            FilledButton.icon(
                              onPressed: _isSaving
                                  ? null
                                  : () => _saveAvatar(profile),
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.red,
                                visualDensity: VisualDensity.compact,
                              ),
                              icon: const Icon(Icons.check_rounded, size: 17),
                              label: Text(_isSaving ? '저장 중...' : '스타일 저장'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // 2) 카테고리 선택 칩
                  SizedBox(
                    height: 44,
                    child: ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      scrollDirection: Axis.horizontal,
                      itemCount: _slots.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (_, index) {
                        final s = _slots[index];
                        final selected = _selectedSlot == s.id;
                        return ChoiceChip(
                          avatar: Icon(
                            s.icon,
                            size: 16,
                            color: selected
                                ? AppColors.red
                                : context.mutedColor,
                          ),
                          label: Text(s.label),
                          selected: selected,
                          selectedColor: context.redPaleColor,
                          labelStyle: TextStyle(
                            color: selected ? AppColors.red : context.inkColor,
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                          ),
                          onSelected: (_) =>
                              setState(() => _selectedSlot = s.id),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 8),

                  // 3) 헤어/배경 컬러 바 (해당 슬롯일 때만 노출)
                  if (_selectedSlot == 'hair')
                    _ColorPaletteBar(
                      title: '헤어 컬러',
                      colors: AvatarCatalog.hairColors,
                      selectedHex: draft.hairColor,
                      onSelect: (hex) =>
                          _updateDraft(draft.copyWith(hairColor: hex)),
                    ),
                  if (_selectedSlot == 'skin')
                    _ColorPaletteBar(
                      title: '배경 컬러',
                      colors: AvatarCatalog.bgColors,
                      selectedHex: draft.bgColor,
                      onSelect: (hex) =>
                          _updateDraft(draft.copyWith(bgColor: hex)),
                    ),

                  // 4) 파츠 그리드
                  Expanded(
                    child: GridView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        childAspectRatio: 0.80,
                      ),
                      itemCount: slotOptions.length,
                      itemBuilder: (_, index) {
                        final opt = slotOptions[index];
                        final unlocked = AvatarCatalog.isUnlocked(
                          opt,
                          profile.ownedAvatarParts,
                        );
                        final selected =
                            draft.valueForSlot(_selectedSlot) == opt.id;
                        final shopItem = opt.isPremium
                            ? ShopCatalog.findByAvatarPartId(opt.id)
                            : null;
                        final previewConfig =
                            draft.withSlot(_selectedSlot, opt.id);

                        return InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => _updateDraft(previewConfig),
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: context.surfaceColor,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: selected
                                    ? AppColors.red
                                    : context.lineColor,
                                width: selected ? 2 : 1,
                              ),
                            ),
                            child: Column(
                              children: [
                                Expanded(
                                  child: Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(10),
                                        child: CustomAvatarView(
                                          config: previewConfig,
                                          size: 62,
                                          fullBody: _selectedSlot == 'outfit' ||
                                              _selectedSlot == 'prop',
                                        ),
                                      ),
                                      if (!unlocked)
                                        Positioned(
                                          top: 0,
                                          right: 0,
                                          child: Container(
                                            padding: const EdgeInsets.all(3),
                                            decoration: const BoxDecoration(
                                              color: Color(0xFFF59E0B),
                                              shape: BoxShape.circle,
                                            ),
                                            child: const Icon(
                                              Icons.lock_rounded,
                                              size: 11,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  opt.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                if (unlocked)
                                  Text(
                                    selected ? '착용 중' : '보유/무료',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: selected
                                          ? AppColors.red
                                          : context.mutedColor,
                                    ),
                                  )
                                else if (shopItem != null)
                                  SizedBox(
                                    height: 22,
                                    child: FilledButton(
                                      onPressed: (_isPurchasing ||
                                              profile.points < shopItem.price)
                                          ? null
                                          : () => _buyPart(profile, shopItem),
                                      style: FilledButton.styleFrom(
                                        backgroundColor: AppColors.red,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                        ),
                                        minimumSize: Size.zero,
                                        tapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                      ),
                                      child: Text(
                                        '${shopItem.price} P',
                                        style: const TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        )
                            .animate()
                            .fadeIn(
                              duration: 220.ms,
                              delay: (index * 35).ms,
                            )
                            .slideY(begin: 0.06, end: 0);
                      },
                    ),
                  ),
                ],
              ),

              // 축하 폭죽 오버레이
              Align(
                alignment: Alignment.topCenter,
                child: ConfettiWidget(
                  confettiController: _confettiController,
                  blastDirectionality: BlastDirectionality.explosive,
                  shouldLoop: false,
                  numberOfParticles: 24,
                  colors: const [
                    AppColors.primary,
                    AppColors.gold,
                    Color(0xFF38BDF8),
                    Color(0xFF10B981),
                    Color(0xFFEC4899),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ColorPaletteBar extends StatelessWidget {
  const _ColorPaletteBar({
    required this.title,
    required this.colors,
    required this.selectedHex,
    required this.onSelect,
  });

  final String title;
  final List<({String hex, String label})> colors;
  final String selectedHex;
  final ValueChanged<String> onSelect;

  Color _parseHex(String hex) {
    final clean = hex.replaceAll('#', '');
    return Color(int.parse('FF$clean', radix: 16));
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
      child: Row(
        children: [
          Text(
            title,
            style: TextStyle(
              color: context.mutedColor,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: colors.map((c) {
                  final isSelected = selectedHex == c.hex;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => onSelect(c.hex),
                      child: Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          color: _parseHex(c.hex),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isSelected
                                ? AppColors.red
                                : Colors.white.withValues(alpha: 0.4),
                            width: isSelected ? 2.6 : 1.2,
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}