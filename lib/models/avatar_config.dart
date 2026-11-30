import 'dart:convert';
import 'package:flutter/material.dart';

/// 아바타 꾸미기 파츠 메타데이터
class AvatarPartOption {
  const AvatarPartOption({
    required this.id,
    required this.slot,
    required this.label,
    required this.previewColor,
    this.isPremium = false,
    this.shopItemId,
  });

  final String id;
  final String slot; // skin | hair | face | outfit | hat | prop
  final String label;
  final Color previewColor;
  final bool isPremium;
  final String? shopItemId;
}

/// Firestore users/{uid}.avatarConfig 및 Hive CE 로컬 캐시에 저장되는 아바타 설정
class AvatarConfig {
  const AvatarConfig({
    this.skin = 'skin_peach',
    this.hair = 'hair_short',
    this.hairColor = '#1E1B4B',
    this.face = 'face_smile',
    this.outfit = 'outfit_hoodie',
    this.hat = 'hat_none',
    this.prop = 'prop_none',
    this.bgColor = '#2A2246',
    this.useAsProfile = false,
  });

  final String skin;
  final String hair;
  final String hairColor;
  final String face;
  final String outfit;
  final String hat;
  final String prop;
  final String bgColor;
  final bool useAsProfile;

  AvatarConfig copyWith({
    String? skin,
    String? hair,
    String? hairColor,
    String? face,
    String? outfit,
    String? hat,
    String? prop,
    String? bgColor,
    bool? useAsProfile,
  }) {
    return AvatarConfig(
      skin: skin ?? this.skin,
      hair: hair ?? this.hair,
      hairColor: hairColor ?? this.hairColor,
      face: face ?? this.face,
      outfit: outfit ?? this.outfit,
      hat: hat ?? this.hat,
      prop: prop ?? this.prop,
      bgColor: bgColor ?? this.bgColor,
      useAsProfile: useAsProfile ?? this.useAsProfile,
    );
  }

  AvatarConfig withSlot(String slot, String partId) => switch (slot) {
        'skin' => copyWith(skin: partId),
        'hair' => copyWith(hair: partId),
        'face' => copyWith(face: partId),
        'outfit' => copyWith(outfit: partId),
        'hat' => copyWith(hat: partId),
        'prop' => copyWith(prop: partId),
        _ => this,
      };

  String valueForSlot(String slot) => switch (slot) {
        'skin' => skin,
        'hair' => hair,
        'face' => face,
        'outfit' => outfit,
        'hat' => hat,
        'prop' => prop,
        _ => '',
      };

  Map<String, dynamic> toMap() => {
        'skin': skin,
        'hair': hair,
        'hairColor': hairColor,
        'face': face,
        'outfit': outfit,
        'hat': hat,
        'prop': prop,
        'bgColor': bgColor,
        'useAsProfile': useAsProfile,
      };

  String toJsonString() => jsonEncode(toMap());

  factory AvatarConfig.fromMap(Map<dynamic, dynamic>? map) {
    if (map == null) return const AvatarConfig();
    return AvatarConfig(
      skin: (map['skin'] as String?) ?? 'skin_peach',
      hair: (map['hair'] as String?) ?? 'hair_short',
      hairColor: (map['hairColor'] as String?) ?? '#1E1B4B',
      face: (map['face'] as String?) ?? 'face_smile',
      outfit: (map['outfit'] as String?) ?? 'outfit_hoodie',
      hat: (map['hat'] as String?) ?? 'hat_none',
      prop: (map['prop'] as String?) ?? 'prop_none',
      bgColor: (map['bgColor'] as String?) ?? '#2A2246',
      useAsProfile: (map['useAsProfile'] as bool?) ?? false,
    );
  }

  factory AvatarConfig.fromJsonString(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) return AvatarConfig.fromMap(decoded);
    } catch (_) {}
    return const AvatarConfig();
  }

  @override
  bool operator ==(Object other) =>
      other is AvatarConfig &&
      skin == other.skin &&
      hair == other.hair &&
      hairColor == other.hairColor &&
      face == other.face &&
      outfit == other.outfit &&
      hat == other.hat &&
      prop == other.prop &&
      bgColor == other.bgColor &&
      useAsProfile == other.useAsProfile;

  @override
  int get hashCode => Object.hash(
        skin,
        hair,
        hairColor,
        face,
        outfit,
        hat,
        prop,
        bgColor,
        useAsProfile,
      );
}

/// 아바타 전체 파츠 카탈로그 (무료 기본 파츠 + 상점 해금 파츠)
class AvatarCatalog {
  AvatarCatalog._();

  static const List<({String hex, String label})> hairColors = [
    (hex: '#1E1B4B', label: '미드나잇'),
    (hex: '#6B3E26', label: '체스트넛'),
    (hex: '#E2E8F0', label: '실버'),
    (hex: '#7C3AED', label: '네온 퍼플'),
    (hex: '#E11D48', label: '크림슨'),
    (hex: '#0284C7', label: '사파이어'),
  ];

  static const List<({String hex, String label})> bgColors = [
    (hex: '#2A2246', label: '옵시디언'),
    (hex: '#1E3A5F', label: '코트 블루'),
    (hex: '#4C1D3D', label: '로열 와인'),
    (hex: '#164E3F', label: '에메랄드'),
    (hex: '#3F3F46', label: '스틸 그레이'),
  ];

  static const List<AvatarPartOption> skins = [
    AvatarPartOption(
      id: 'skin_peach',
      slot: 'skin',
      label: '피치',
      previewColor: Color(0xFFFFD7BA),
    ),
    AvatarPartOption(
      id: 'skin_ivory',
      slot: 'skin',
      label: '아이보리',
      previewColor: Color(0xFFFFE8D6),
    ),
    AvatarPartOption(
      id: 'skin_warm',
      slot: 'skin',
      label: '웜베이지',
      previewColor: Color(0xFFE6B89C),
    ),
    AvatarPartOption(
      id: 'skin_tan',
      slot: 'skin',
      label: '태닝',
      previewColor: Color(0xFFC68B59),
    ),
    AvatarPartOption(
      id: 'skin_mint',
      slot: 'skin',
      label: '사이버 민트',
      previewColor: Color(0xFFA7F3D0),
    ),
  ];

  static const List<AvatarPartOption> hairs = [
    AvatarPartOption(
      id: 'hair_short',
      slot: 'hair',
      label: '단정 숏컷',
      previewColor: Color(0xFF475569),
    ),
    AvatarPartOption(
      id: 'hair_bob',
      slot: 'hair',
      label: '둥근 단발',
      previewColor: Color(0xFF64748B),
    ),
    AvatarPartOption(
      id: 'hair_spiky',
      slot: 'hair',
      label: '열혈 스파이키',
      previewColor: Color(0xFF334155),
    ),
    AvatarPartOption(
      id: 'hair_twin',
      slot: 'hair',
      label: '양갈래 포니',
      previewColor: Color(0xFF6366F1),
    ),
    AvatarPartOption(
      id: 'hair_cyber',
      slot: 'hair',
      label: '사이버 네온컷',
      previewColor: Color(0xFFA855F7),
      isPremium: true,
      shopItemId: 'avatar_hair_cyber',
    ),
  ];

  static const List<AvatarPartOption> faces = [
    AvatarPartOption(
      id: 'face_smile',
      slot: 'face',
      label: '자신만만',
      previewColor: Color(0xFF10B981),
    ),
    AvatarPartOption(
      id: 'face_serious',
      slot: 'face',
      label: '엄근진 판사',
      previewColor: Color(0xFF3B82F6),
    ),
    AvatarPartOption(
      id: 'face_wink',
      slot: 'face',
      label: '장난 윙크',
      previewColor: Color(0xFFF59E0B),
    ),
    AvatarPartOption(
      id: 'face_surprised',
      slot: 'face',
      label: '억울 폭발',
      previewColor: Color(0xFFEF4444),
    ),
    AvatarPartOption(
      id: 'face_sunglasses',
      slot: 'face',
      label: '쿨 선글라스',
      previewColor: Color(0xFF1E293B),
      isPremium: true,
      shopItemId: 'avatar_face_sunglasses',
    ),
    AvatarPartOption(
      id: 'face_laser',
      slot: 'face',
      label: '팩트폭격 광안',
      previewColor: Color(0xFFEC4899),
      isPremium: true,
      shopItemId: 'avatar_face_laser',
    ),
  ];

  static const List<AvatarPartOption> outfits = [
    AvatarPartOption(
      id: 'outfit_hoodie',
      slot: 'outfit',
      label: '게이머 후드',
      previewColor: Color(0xFF7C3AED),
    ),
    AvatarPartOption(
      id: 'outfit_jersey',
      slot: 'outfit',
      label: '프로 유니폼',
      previewColor: Color(0xFF2563EB),
    ),
    AvatarPartOption(
      id: 'outfit_suit',
      slot: 'outfit',
      label: '배심원 셔츠',
      previewColor: Color(0xFF334155),
    ),
    AvatarPartOption(
      id: 'outfit_judge_robe',
      slot: 'outfit',
      label: '대법관 법복',
      previewColor: Color(0xFF18181B),
      isPremium: true,
      shopItemId: 'avatar_outfit_judge_robe',
    ),
    AvatarPartOption(
      id: 'outfit_cyber_jacket',
      slot: 'outfit',
      label: '사이버 자켓',
      previewColor: Color(0xFF06B6D4),
      isPremium: true,
      shopItemId: 'avatar_outfit_cyber_jacket',
    ),
    AvatarPartOption(
      id: 'outfit_royal_cape',
      slot: 'outfit',
      label: '챌린저 망토',
      previewColor: Color(0xFFD97706),
      isPremium: true,
      shopItemId: 'avatar_outfit_royal_cape',
    ),
  ];

  static const List<AvatarPartOption> hats = [
    AvatarPartOption(
      id: 'hat_none',
      slot: 'hat',
      label: '착용 안 함',
      previewColor: Color(0xFF64748B),
    ),
    AvatarPartOption(
      id: 'hat_cap',
      slot: 'hat',
      label: '스트릿 볼캡',
      previewColor: Color(0xFFEF4444),
    ),
    AvatarPartOption(
      id: 'hat_headset',
      slot: 'hat',
      label: '게이밍 헤드셋',
      previewColor: Color(0xFF0EA5E9),
      isPremium: true,
      shopItemId: 'avatar_hat_headset',
    ),
    AvatarPartOption(
      id: 'hat_judge_wig',
      slot: 'hat',
      label: '법정 판사 가발',
      previewColor: Color(0xFFE2E8F0),
      isPremium: true,
      shopItemId: 'avatar_hat_judge_wig',
    ),
    AvatarPartOption(
      id: 'hat_crown',
      slot: 'hat',
      label: '챌린저 왕관',
      previewColor: Color(0xFFF59E0B),
      isPremium: true,
      shopItemId: 'avatar_hat_crown',
    ),
    AvatarPartOption(
      id: 'hat_halo',
      slot: 'hat',
      label: '클린 천사링',
      previewColor: Color(0xFFFDE047),
      isPremium: true,
      shopItemId: 'avatar_hat_halo',
    ),
  ];

  static const List<AvatarPartOption> props = [
    AvatarPartOption(
      id: 'prop_none',
      slot: 'prop',
      label: '없음',
      previewColor: Color(0xFF64748B),
    ),
    AvatarPartOption(
      id: 'prop_gavel',
      slot: 'prop',
      label: '황금 판사봉',
      previewColor: Color(0xFFD97706),
      isPremium: true,
      shopItemId: 'avatar_prop_gavel',
    ),
    AvatarPartOption(
      id: 'prop_ward',
      slot: 'prop',
      label: '사이버 광선검',
      previewColor: Color(0xFF06B6D4),
      isPremium: true,
      shopItemId: 'avatar_prop_ward',
    ),
    AvatarPartOption(
      id: 'prop_trophy',
      slot: 'prop',
      label: '명예 트로피',
      previewColor: Color(0xFFEAB308),
      isPremium: true,
      shopItemId: 'avatar_prop_trophy',
    ),
  ];

  static List<AvatarPartOption> optionsForSlot(String slot) => switch (slot) {
        'skin' => skins,
        'hair' => hairs,
        'face' => faces,
        'outfit' => outfits,
        'hat' => hats,
        'prop' => props,
        _ => const <AvatarPartOption>[],
      };

  static bool isUnlocked(AvatarPartOption option, List<String> ownedParts) =>
      !option.isPremium || ownedParts.contains(option.id);
}

/// AvatarConfig를 본디 스타일 치비 벡터 SVG 문자열로 조립하는 빌더
/// (원형 프로필, 스튜디오, 2단계 Flame 2D 법정 광장에서 동일하게 재사용)
class AvatarSvgBuilder {
  AvatarSvgBuilder._();

  static String _skinHex(String id) => switch (id) {
        'skin_ivory' => '#FFE8D6',
        'skin_warm' => '#E6B89C',
        'skin_tan' => '#C68B59',
        'skin_mint' => '#A7F3D0',
        _ => '#FFD7BA',
      };

  static String _skinShadowHex(String id) => switch (id) {
        'skin_ivory' => '#F3CBB0',
        'skin_warm' => '#CE9879',
        'skin_tan' => '#A86E40',
        'skin_mint' => '#6EE7B7',
        _ => '#F4B892',
      };

  static String build(
    AvatarConfig config, {
    bool fullBody = true,
    bool includeBackground = true,
  }) {
    final skin = _skinHex(config.skin);
    final skinShadow = _skinShadowHex(config.skin);
    final hair = config.hairColor;
    final viewBox = fullBody ? '0 4 120 140' : '14 14 92 92';

    final bgLayer = includeBackground
        ? '<rect x="0" y="0" width="120" height="150" fill="${config.bgColor}"/>'
            '<circle cx="60" cy="56" r="44" fill="#FFFFFF" fill-opacity="0.06"/>'
        : '';

    final shadowLayer = fullBody
        ? '<ellipse cx="60" cy="135" rx="24" ry="5.5" fill="#000000" fill-opacity="0.28"/>'
        : '';

    final backHairLayer = _backHairSvg(config.hair, hair);
    final capeBackLayer = config.outfit == 'outfit_royal_cape'
        ? '<path d="M35 80 L23 124 Q60 132 97 124 L85 80 Z" fill="#991B1B"/>'
            '<path d="M37 82 L28 120 Q60 127 92 120 L83 82 Z" fill="#DC2626"/>'
        : '';
    final legsLayer = fullBody ? _legsSvg(config.outfit) : '';
    final bodyLayer = _outfitSvg(config.outfit, skin);
    final headLayer = '''
      <rect x="54" y="73" width="12" height="11" rx="5" fill="$skinShadow"/>
      <circle cx="35" cy="57" r="5" fill="$skin"/>
      <circle cx="85" cy="57" r="5" fill="$skin"/>
      <circle cx="60" cy="55" r="25" fill="$skin"/>
      <ellipse cx="45" cy="61" rx="4.2" ry="2.4" fill="#FB7185" fill-opacity="0.35"/>
      <ellipse cx="75" cy="61" rx="4.2" ry="2.4" fill="#FB7185" fill-opacity="0.35"/>
    ''';
    final faceLayer = _faceSvg(config.face);
    final frontHairLayer = _frontHairSvg(config.hair, hair);
    final hatLayer = _hatSvg(config.hat);
    final propLayer = _propSvg(config.prop);

    return '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="$viewBox">
  $bgLayer
  $shadowLayer
  $capeBackLayer
  $backHairLayer
  $legsLayer
  $bodyLayer
  $headLayer
  $faceLayer
  $frontHairLayer
  $hatLayer
  $propLayer
</svg>
''';
  }

  static String _backHairSvg(String hairId, String color) => switch (hairId) {
        'hair_bob' =>
          '<path d="M32 54 C30 76 36 86 44 86 L76 86 C84 86 90 76 88 54 C88 34 76 26 60 26 C44 26 32 34 32 54 Z" fill="$color"/>',
        'hair_twin' => '''
          <circle cx="29" cy="55" r="11" fill="$color"/>
          <circle cx="91" cy="55" r="11" fill="$color"/>
          <circle cx="34" cy="48" r="3" fill="#F472B6"/>
          <circle cx="86" cy="48" r="3" fill="#F472B6"/>
          <circle cx="60" cy="48" r="27" fill="$color"/>
        ''',
        'hair_cyber' =>
          '<path d="M31 54 L26 78 L38 74 L44 84 L76 84 L82 74 L94 78 L89 54 C88 33 76 24 60 24 C44 24 32 33 31 54 Z" fill="$color"/>',
        _ => '<circle cx="60" cy="48" r="26.5" fill="$color"/>',
      };

  static String _frontHairSvg(String hairId, String color) => switch (hairId) {
        'hair_spiky' => '''
          <path d="M34 49 L38 26 L48 36 L58 21 L67 35 L79 25 L86 48 C78 39 68 38 60 40 C50 38 41 41 34 49 Z" fill="$color"/>
          <path d="M44 37 L53 45 L58 37 L66 46 L73 37" fill="none" stroke="#FFFFFF" stroke-opacity="0.16" stroke-width="2" stroke-linecap="round"/>
        ''',
        'hair_bob' =>
          '<path d="M34 50 C36 31 48 27 60 27 C72 27 84 31 86 50 C80 41 72 40 60 40 C48 40 40 41 34 50 Z" fill="$color"/>',
        'hair_twin' =>
          '<path d="M35 49 C37 31 48 27 60 27 C72 27 83 31 85 49 C78 40 69 42 60 36 C51 42 42 40 35 49 Z" fill="$color"/>',
        'hair_cyber' => '''
          <path d="M34 50 C36 30 48 26 60 26 C72 26 84 30 86 50 L79 40 L69 47 L60 37 L50 47 L41 40 Z" fill="$color"/>
          <path d="M44 34 Q60 29 76 34" fill="none" stroke="#38BDF8" stroke-width="2.6" stroke-linecap="round"/>
        ''',
        _ =>
          '<path d="M35 49 C37 31 48 27 60 27 C72 27 83 31 85 49 C79 40 70 38 60 38 C50 38 41 40 35 49 Z" fill="$color"/>',
      };

  static String _faceSvg(String faceId) => switch (faceId) {
        'face_serious' => '''
          <line x1="44" y1="49" x2="54" y2="51" stroke="#1E293B" stroke-width="2.4" stroke-linecap="round"/>
          <line x1="76" y1="49" x2="66" y2="51" stroke="#1E293B" stroke-width="2.4" stroke-linecap="round"/>
          <circle cx="49" cy="56" r="2.8" fill="#1E293B"/>
          <circle cx="71" cy="56" r="2.8" fill="#1E293B"/>
          <line x1="54" y1="67" x2="66" y2="67" stroke="#1E293B" stroke-width="2.3" stroke-linecap="round"/>
        ''',
        'face_wink' => '''
          <circle cx="49" cy="55" r="3.1" fill="#1E293B"/>
          <circle cx="50" cy="54" r="1" fill="#FFFFFF"/>
          <path d="M67 55 Q71 51 75 55" fill="none" stroke="#1E293B" stroke-width="2.4" stroke-linecap="round"/>
          <path d="M53 65 Q60 72 67 65" fill="none" stroke="#1E293B" stroke-width="2.4" stroke-linecap="round"/>
        ''',
        'face_surprised' => '''
          <circle cx="49" cy="55" r="3.4" fill="#1E293B"/>
          <circle cx="71" cy="55" r="3.4" fill="#1E293B"/>
          <circle cx="50" cy="54" r="1.2" fill="#FFFFFF"/>
          <circle cx="72" cy="54" r="1.2" fill="#FFFFFF"/>
          <ellipse cx="60" cy="67" rx="4.2" ry="5" fill="#991B1B"/>
          <ellipse cx="60" cy="69" rx="2.6" ry="2.2" fill="#F87171"/>
        ''',
        'face_sunglasses' => '''
          <rect x="38" y="49" width="19" height="11" rx="4" fill="#0F172A" stroke="#F59E0B" stroke-width="1.5"/>
          <rect x="63" y="49" width="19" height="11" rx="4" fill="#0F172A" stroke="#F59E0B" stroke-width="1.5"/>
          <line x1="57" y1="54" x2="63" y2="54" stroke="#F59E0B" stroke-width="2"/>
          <line x1="42" y1="52" x2="48" y2="52" stroke="#FFFFFF" stroke-opacity="0.45" stroke-width="1.6" stroke-linecap="round"/>
          <line x1="67" y1="52" x2="73" y2="52" stroke="#FFFFFF" stroke-opacity="0.45" stroke-width="1.6" stroke-linecap="round"/>
          <path d="M54 67 Q60 70 67 65" fill="none" stroke="#1E293B" stroke-width="2.3" stroke-linecap="round"/>
        ''',
        'face_laser' => '''
          <ellipse cx="49" cy="55" rx="6" ry="3.5" fill="#EC4899" fill-opacity="0.45"/>
          <ellipse cx="71" cy="55" rx="6" ry="3.5" fill="#EC4899" fill-opacity="0.45"/>
          <circle cx="49" cy="55" r="2.8" fill="#FFF1F2"/>
          <circle cx="71" cy="55" r="2.8" fill="#FFF1F2"/>
          <line x1="43" y1="49" x2="54" y2="51" stroke="#1E293B" stroke-width="2.2" stroke-linecap="round"/>
          <line x1="77" y1="49" x2="66" y2="51" stroke="#1E293B" stroke-width="2.2" stroke-linecap="round"/>
          <path d="M54 67 Q60 71 66 67" fill="none" stroke="#1E293B" stroke-width="2.3" stroke-linecap="round"/>
        ''',
        _ => '''
          <circle cx="49" cy="55" r="3.1" fill="#1E293B"/>
          <circle cx="71" cy="55" r="3.1" fill="#1E293B"/>
          <circle cx="50" cy="54" r="1.1" fill="#FFFFFF"/>
          <circle cx="72" cy="54" r="1.1" fill="#FFFFFF"/>
          <path d="M53 65 Q60 71 67 65" fill="none" stroke="#1E293B" stroke-width="2.4" stroke-linecap="round"/>
        ''',
      };

  static String _legsSvg(String outfitId) {
    final pantsColor = switch (outfitId) {
      'outfit_judge_robe' => '#18181B',
      'outfit_royal_cape' => '#78350F',
      'outfit_cyber_jacket' => '#0F172A',
      _ => '#1E293B',
    };
    final shoeColor = switch (outfitId) {
      'outfit_royal_cape' => '#F59E0B',
      'outfit_cyber_jacket' => '#06B6D4',
      _ => '#F8FAFC',
    };
    return '''
      <rect x="46" y="109" width="11" height="20" rx="5" fill="$pantsColor"/>
      <rect x="63" y="109" width="11" height="20" rx="5" fill="$pantsColor"/>
      <rect x="43" y="125" width="15" height="8" rx="4" fill="$shoeColor"/>
      <rect x="62" y="125" width="15" height="8" rx="4" fill="$shoeColor"/>
    ''';
  }

  static String _outfitSvg(String outfitId, String skin) {
    final arms = '''
      <rect x="29" y="83" width="11" height="22" rx="5.5" fill="${_sleeveColor(outfitId)}"/>
      <rect x="80" y="83" width="11" height="22" rx="5.5" fill="${_sleeveColor(outfitId)}"/>
      <circle cx="34.5" cy="105" r="4.5" fill="$skin"/>
      <circle cx="85.5" cy="105" r="4.5" fill="$skin"/>
    ''';

    final torso = switch (outfitId) {
      'outfit_jersey' => '''
        <rect x="38" y="79" width="44" height="35" rx="12" fill="#2563EB"/>
        <path d="M38 92 L82 92 L82 99 L38 99 Z" fill="#F8FAFC"/>
        <path d="M52 79 L60 88 L68 79" fill="none" stroke="#FFFFFF" stroke-width="2.5"/>
        <circle cx="60" cy="95.5" r="3" fill="#EF4444"/>
      ''',
      'outfit_suit' => '''
        <rect x="38" y="79" width="44" height="35" rx="12" fill="#334155"/>
        <polygon points="52,79 68,79 60,96" fill="#F8FAFC"/>
        <polygon points="58,83 62,83 63,100 60,104 57,100" fill="#7C3AED"/>
      ''',
      'outfit_judge_robe' => '''
        <rect x="36" y="78" width="48" height="38" rx="12" fill="#18181B"/>
        <polygon points="51,79 69,79 60,94" fill="#FFFFFF"/>
        <rect x="57" y="88" width="6" height="13" rx="2" fill="#E2E8F0"/>
        <path d="M40 80 L48 114 M80 80 L72 114" stroke="#F59E0B" stroke-width="2.4"/>
      ''',
      'outfit_cyber_jacket' => '''
        <rect x="38" y="79" width="44" height="35" rx="12" fill="#0F172A"/>
        <path d="M44 80 L44 113 M76 80 L76 113" stroke="#06B6D4" stroke-width="2.5"/>
        <rect x="52" y="88" width="16" height="16" rx="4" fill="#1E293B" stroke="#A855F7" stroke-width="1.8"/>
        <circle cx="60" cy="96" r="3.5" fill="#38BDF8"/>
      ''',
      'outfit_royal_cape' => '''
        <rect x="38" y="79" width="44" height="35" rx="12" fill="#78350F"/>
        <rect x="38" y="79" width="44" height="9" rx="4" fill="#F59E0B"/>
        <circle cx="48" cy="83.5" r="3" fill="#FEF08A"/>
        <circle cx="72" cy="83.5" r="3" fill="#FEF08A"/>
        <path d="M48 84 Q60 91 72 84" fill="none" stroke="#FDE047" stroke-width="2.2"/>
        <polygon points="60,92 64,100 60,107 56,100" fill="#38BDF8"/>
      ''',
      _ => '''
        <rect x="38" y="79" width="44" height="35" rx="12" fill="#7C3AED"/>
        <path d="M48 80 Q60 89 72 80" fill="none" stroke="#C4B5FD" stroke-width="2.8" stroke-linecap="round"/>
        <line x1="55" y1="84" x2="55" y2="96" stroke="#F8FAFC" stroke-width="2" stroke-linecap="round"/>
        <line x1="65" y1="84" x2="65" y2="96" stroke="#F8FAFC" stroke-width="2" stroke-linecap="round"/>
        <rect x="49" y="99" width="22" height="10" rx="5" fill="#6D28D9"/>
      ''',
    };

    return '$arms$torso';
  }

  static String _sleeveColor(String outfitId) => switch (outfitId) {
        'outfit_jersey' => '#1D4ED8',
        'outfit_suit' => '#1E293B',
        'outfit_judge_robe' => '#18181B',
        'outfit_cyber_jacket' => '#0F172A',
        'outfit_royal_cape' => '#92400E',
        _ => '#6D28D9',
      };

  static String _hatSvg(String hatId) => switch (hatId) {
        'hat_cap' => '''
          <path d="M35 42 C36 25 48 21 60 21 C72 21 84 25 85 42 Z" fill="#EF4444"/>
          <path d="M33 41 Q62 35 92 43 Q72 46 33 41 Z" fill="#B91C1C"/>
          <circle cx="60" cy="31" r="4" fill="#FFFFFF"/>
        ''',
        'hat_headset' => '''
          <path d="M31 54 C31 24 44 19 60 19 C76 19 89 24 89 54" fill="none" stroke="#0EA5E9" stroke-width="4.5" stroke-linecap="round"/>
          <rect x="25" y="45" width="9" height="20" rx="4.5" fill="#0F172A" stroke="#38BDF8" stroke-width="2"/>
          <rect x="86" y="45" width="9" height="20" rx="4.5" fill="#0F172A" stroke="#38BDF8" stroke-width="2"/>
          <path d="M89 62 Q84 72 72 70" fill="none" stroke="#38BDF8" stroke-width="2" stroke-linecap="round"/>
        ''',
        'hat_judge_wig' => '''
          <path d="M31 54 C28 32 41 20 60 20 C79 20 92 32 89 54" fill="#F1F5F9" stroke="#CBD5E1" stroke-width="1.5"/>
          <circle cx="33" cy="48" r="6" fill="#E2E8F0"/>
          <circle cx="33" cy="57" r="6" fill="#F1F5F9"/>
          <circle cx="34" cy="66" r="5.5" fill="#E2E8F0"/>
          <circle cx="87" cy="48" r="6" fill="#E2E8F0"/>
          <circle cx="87" cy="57" r="6" fill="#F1F5F9"/>
          <circle cx="86" cy="66" r="5.5" fill="#E2E8F0"/>
          <path d="M40 31 Q60 26 80 31" fill="none" stroke="#CBD5E1" stroke-width="2"/>
          <path d="M38 37 Q60 32 82 37" fill="none" stroke="#CBD5E1" stroke-width="2"/>
        ''',
        'hat_crown' => '''
          <polygon points="41,34 45,16 53,26 60,12 67,26 75,16 79,34" fill="#F59E0B" stroke="#FEF08A" stroke-width="1.5" stroke-linejoin="round"/>
          <rect x="41" y="31" width="38" height="6" rx="2.5" fill="#D97706"/>
          <circle cx="60" cy="24" r="2.6" fill="#38BDF8"/>
          <circle cx="49" cy="29" r="2" fill="#EF4444"/>
          <circle cx="71" cy="29" r="2" fill="#EF4444"/>
        ''',
        'hat_halo' => '''
          <ellipse cx="60" cy="17" rx="18" ry="5" fill="none" stroke="#FDE047" stroke-width="3.6"/>
          <ellipse cx="60" cy="17" rx="18" ry="5" fill="none" stroke="#FFFFFF" stroke-width="1.2" stroke-opacity="0.7"/>
        ''',
        _ => '',
      };

  static String _propSvg(String propId) => switch (propId) {
        'prop_gavel' => '''
          <g transform="translate(88, 76) rotate(18)">
            <rect x="5" y="10" width="4.5" height="24" rx="2" fill="#92400E"/>
            <rect x="-2" y="2" width="18" height="9" rx="3" fill="#F59E0B" stroke="#FEF08A" stroke-width="1.3"/>
            <rect x="0" y="3" width="3" height="7" rx="1" fill="#B45309"/>
            <rect x="11" y="3" width="3" height="7" rx="1" fill="#B45309"/>
          </g>
        ''',
        'prop_ward' => '''
          <g transform="translate(86, 102) rotate(15)">
            <rect x="-6.5" y="-53" width="13" height="50" rx="6.5" fill="#22D3EE" fill-opacity="0.22"/>
            <rect x="-4.0" y="-51" width="8.0" height="47" rx="4.0" fill="#38BDF8" fill-opacity="0.62"/>
            <rect x="-1.9" y="-49" width="3.8" height="44" rx="1.9" fill="#FFFFFF"/>
            <polygon points="0,-57 1.3,-53 5,-51.5 1.3,-50 0,-46 -1.3,-50 -5,-51.5 -1.3,-53" fill="#E0F2FE" fill-opacity="0.92"/>
            <rect x="-4.6" y="-5.5" width="9.2" height="3.6" rx="1.3" fill="#CBD5E1"/>
            <rect x="-3.2" y="-2.2" width="6.4" height="14.2" rx="2.0" fill="#334155" stroke="#94A3B8" stroke-width="0.8"/>
            <rect x="-3.4" y="0.6" width="6.8" height="2.2" rx="0.8" fill="#F59E0B"/>
            <rect x="-2.4" y="4.8" width="4.8" height="1.5" rx="0.5" fill="#0F172A"/>
            <rect x="-2.4" y="7.8" width="4.8" height="1.5" rx="0.5" fill="#0F172A"/>
            <rect x="-3.6" y="11.2" width="7.2" height="2.6" rx="1.1" fill="#94A3B8"/>
          </g>
        ''',
        'prop_trophy' => '''
          <g transform="translate(86, 78)">
            <path d="M4 4 L18 4 L16 16 C15 20 7 20 6 16 Z" fill="#FACC15" stroke="#FEF08A" stroke-width="1.2"/>
            <path d="M4 6 C0 6 0 13 5 13 M18 6 C22 6 22 13 17 13" fill="none" stroke="#EAB308" stroke-width="2"/>
            <rect x="9.5" y="18" width="3" height="6" fill="#D97706"/>
            <rect x="5" y="24" width="12" height="4" rx="1.5" fill="#92400E"/>
          </g>
        ''',
        _ => '',
      };
}