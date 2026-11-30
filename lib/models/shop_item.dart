import 'package:flutter/material.dart';

enum ShopItemCategory { consumable, title, avatarPart }

class ShopItem {
  const ShopItem({
    required this.id,
    required this.name,
    required this.description,
    required this.price,
    required this.category,
    required this.assetPath,
    required this.fallbackIcon,
    required this.accentColor,
    this.badgeText,
    this.avatarSlot,
    this.avatarPartId,
  });

  final String id;
  final String name;
  final String description;
  final int price;
  final ShopItemCategory category;
  final String assetPath;
  final IconData fallbackIcon;
  final Color accentColor;
  final String? badgeText;
  final String? avatarSlot;
  final String? avatarPartId;

  bool get isTitle => category == ShopItemCategory.title;
  bool get isAvatarPart => category == ShopItemCategory.avatarPart;
}

class ShopCatalog {
  ShopCatalog._();

  static const String nicknameTicketId = 'ticket_nickname';
  static const String caseBoostId = 'ticket_case_boost';
  static const String titleHawkId = 'title_hawk';
  static const String titleJudgeId = 'title_judge';
  static const String titleChiefId = 'title_chief';

  static const List<ShopItem> items = [
    // 1) 소모품
    ShopItem(
      id: nicknameTicketId,
      name: '닉네임 변경권',
      description: '개인정보 및 계정 설정에서 배심원 닉네임을 1회 변경할 수 있습니다.',
      price: 30,
      category: ShopItemCategory.consumable,
      assetPath: 'assets/images/shop/nickname_ticket.png',
      fallbackIcon: Icons.badge_outlined,
      accentColor: Color(0xFF0EA5E9),
    ),
    ShopItem(
      id: caseBoostId,
      name: '긴급 재판 부스트권',
      description: '내가 제보한 사건에 사용 시 24시간 동안 홈 피드 최상단에 긴급 판정으로 노출됩니다.',
      price: 50,
      category: ShopItemCategory.consumable,
      assetPath: 'assets/images/shop/case_boost.png',
      fallbackIcon: Icons.rocket_launch_rounded,
      accentColor: Color(0xFFF97316),
    ),

    // 2) 특별 칭호
    ShopItem(
      id: titleHawkId,
      name: '칭호 · 예리한 매의 눈',
      description: '프로필, 랭킹, 실시간 토론 닉네임 옆에 전용 에메랄드 칭호 배지가 표시됩니다.',
      price: 40,
      category: ShopItemCategory.title,
      assetPath: 'assets/images/shop/title_hawk.png',
      fallbackIcon: Icons.visibility_rounded,
      accentColor: Color(0xFF10B981),
      badgeText: '예리한 매의 눈',
    ),
    ShopItem(
      id: titleJudgeId,
      name: '칭호 · 솔로랭크 판사',
      description: '프로필, 랭킹, 실시간 토론 닉네임 옆에 전용 사파이어 칭호 배지가 표시됩니다.',
      price: 60,
      category: ShopItemCategory.title,
      assetPath: 'assets/images/shop/title_judge.png',
      fallbackIcon: Icons.gavel_rounded,
      accentColor: Color(0xFF2563EB),
      badgeText: '솔로랭크 판사',
    ),
    ShopItem(
      id: titleChiefId,
      name: '칭호 · 명예 대법관',
      description: '최고 등급의 황금 칭호 배지로 모든 화면에서 시선을 사로잡습니다.',
      price: 100,
      category: ShopItemCategory.title,
      assetPath: 'assets/images/shop/title_chief.png',
      fallbackIcon: Icons.workspace_premium_rounded,
      accentColor: Color(0xFFD97706),
      badgeText: '명예 대법관',
    ),

    // 3) 아바타 꾸미기 파츠 (스튜디오 · 프로필 · 2D 법정 광장 공용)
    ShopItem(
      id: 'avatar_hat_headset',
      name: '머리 장식 · 게이밍 헤드셋',
      description: '프로게이머 감성의 네온 헤드셋을 아바타에 착용합니다.',
      price: 40,
      category: ShopItemCategory.avatarPart,
      assetPath: '',
      fallbackIcon: Icons.headset_mic_rounded,
      accentColor: Color(0xFF0EA5E9),
      avatarSlot: 'hat',
      avatarPartId: 'hat_headset',
    ),
    ShopItem(
      id: 'avatar_hat_judge_wig',
      name: '머리 장식 · 법정 판사 가발',
      description: '영국 대법원 스타일의 클래식 곱슬 판사 가발입니다.',
      price: 65,
      category: ShopItemCategory.avatarPart,
      assetPath: '',
      fallbackIcon: Icons.account_balance_rounded,
      accentColor: Color(0xFF94A3B8),
      avatarSlot: 'hat',
      avatarPartId: 'hat_judge_wig',
    ),
    ShopItem(
      id: 'avatar_hat_crown',
      name: '머리 장식 · 챌린저 왕관',
      description: '보석이 박힌 황금 챌린저 왕관으로 광장에서 존재감을 뽐냅니다.',
      price: 90,
      category: ShopItemCategory.avatarPart,
      assetPath: '',
      fallbackIcon: Icons.workspace_premium_rounded,
      accentColor: Color(0xFFF59E0B),
      avatarSlot: 'hat',
      avatarPartId: 'hat_crown',
    ),
    ShopItem(
      id: 'avatar_hat_halo',
      name: '머리 장식 · 클린 천사링',
      description: '매너 배심원만의 황금빛 천사링이 머리 위에 떠오릅니다.',
      price: 50,
      category: ShopItemCategory.avatarPart,
      assetPath: '',
      fallbackIcon: Icons.auto_awesome_rounded,
      accentColor: Color(0xFFEAB308),
      avatarSlot: 'hat',
      avatarPartId: 'hat_halo',
    ),
    ShopItem(
      id: 'avatar_outfit_judge_robe',
      name: '의상 · 대법관 법복',
      description: '금색 라인과 흰 칼라가 돋보이는 정통 법관 의상입니다.',
      price: 60,
      category: ShopItemCategory.avatarPart,
      assetPath: '',
      fallbackIcon: Icons.checkroom_rounded,
      accentColor: Color(0xFF6366F1),
      avatarSlot: 'outfit',
      avatarPartId: 'outfit_judge_robe',
    ),
    ShopItem(
      id: 'avatar_outfit_cyber_jacket',
      name: '의상 · 사이버 네온 자켓',
      description: '사이버펑크 감성의 아쿠아·퍼플 발광 자켓입니다.',
      price: 55,
      category: ShopItemCategory.avatarPart,
      assetPath: '',
      fallbackIcon: Icons.bolt_rounded,
      accentColor: Color(0xFF06B6D4),
      avatarSlot: 'outfit',
      avatarPartId: 'outfit_cyber_jacket',
    ),
    ShopItem(
      id: 'avatar_outfit_royal_cape',
      name: '의상 · 챌린저 왕실 망토',
      description: '붉은 망토와 황금 견장이 어우러진 최고급 의상입니다.',
      price: 80,
      category: ShopItemCategory.avatarPart,
      assetPath: '',
      fallbackIcon: Icons.shield_rounded,
      accentColor: Color(0xFFD97706),
      avatarSlot: 'outfit',
      avatarPartId: 'outfit_royal_cape',
    ),
    ShopItem(
      id: 'avatar_prop_gavel',
      name: '손 소품 · 황금 판사봉',
      description: '판결을 선고할 때 손에 드는 상징적인 황금 판사봉입니다.',
      price: 45,
      category: ShopItemCategory.avatarPart,
      assetPath: '',
      fallbackIcon: Icons.gavel_rounded,
      accentColor: Color(0xFFD97706),
      avatarSlot: 'prop',
      avatarPartId: 'prop_gavel',
    ),
    ShopItem(
      id: 'avatar_prop_ward',
      name: '손 소품 · 사이버 광선검',
      description: '어두운 대법정에서 네온 아쿠아 빛을 뿜어내는 팩트폭격용 광선검입니다.',
      price: 35,
      category: ShopItemCategory.avatarPart,
      assetPath: '',
      fallbackIcon: Icons.bolt_rounded,
      accentColor: Color(0xFF06B6D4),
      avatarSlot: 'prop',
      avatarPartId: 'prop_ward',
    ),
    ShopItem(
      id: 'avatar_prop_trophy',
      name: '손 소품 · 명예 트로피',
      description: '적중률 상위 배심원에게 어울리는 황금 우승 트로피입니다.',
      price: 70,
      category: ShopItemCategory.avatarPart,
      assetPath: '',
      fallbackIcon: Icons.emoji_events_rounded,
      accentColor: Color(0xFFEAB308),
      avatarSlot: 'prop',
      avatarPartId: 'prop_trophy',
    ),
    ShopItem(
      id: 'avatar_hair_cyber',
      name: '헤어 · 사이버 네온컷',
      description: '네온 아쿠아 브릿지가 들어간 스페셜 헤어스타일입니다.',
      price: 35,
      category: ShopItemCategory.avatarPart,
      assetPath: '',
      fallbackIcon: Icons.face_retouching_natural_rounded,
      accentColor: Color(0xFFA855F7),
      avatarSlot: 'hair',
      avatarPartId: 'hair_cyber',
    ),
    ShopItem(
      id: 'avatar_face_sunglasses',
      name: '표정 · 쿨 선글라스',
      description: '황금 프레임 선글라스로 냉철한 배심원 포스를 연출합니다.',
      price: 35,
      category: ShopItemCategory.avatarPart,
      assetPath: '',
      fallbackIcon: Icons.dark_mode_rounded,
      accentColor: Color(0xFF475569),
      avatarSlot: 'face',
      avatarPartId: 'face_sunglasses',
    ),
    ShopItem(
      id: 'avatar_face_laser',
      name: '표정 · 팩트폭격 광안',
      description: '진실을 꿰뚫어 보는 네온 핑크 광안 표정입니다.',
      price: 50,
      category: ShopItemCategory.avatarPart,
      assetPath: '',
      fallbackIcon: Icons.flare_rounded,
      accentColor: Color(0xFFEC4899),
      avatarSlot: 'face',
      avatarPartId: 'face_laser',
    ),
  ];

  static List<ShopItem> get consumables =>
      items.where((i) => i.category == ShopItemCategory.consumable).toList();

  static List<ShopItem> get titles =>
      items.where((i) => i.category == ShopItemCategory.title).toList();

  static List<ShopItem> get avatarParts =>
      items.where((i) => i.category == ShopItemCategory.avatarPart).toList();

  static ShopItem? findById(String? id) {
    if (id == null) return null;
    for (final item in items) {
      if (item.id == id) return item;
    }
    return null;
  }

  static ShopItem? findByAvatarPartId(String partId) {
    for (final item in avatarParts) {
      if (item.avatarPartId == partId) return item;
    }
    return null;
  }
}