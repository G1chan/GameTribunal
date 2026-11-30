import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../services/auth_service.dart';
import '../services/party_service.dart';
import '../services/user_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/juror_profile_sheet.dart';
import '../widgets/user_avatar.dart';

class GamePartyMapPage extends StatefulWidget {
  const GamePartyMapPage({super.key});

  @override
  State<GamePartyMapPage> createState() => _GamePartyMapPageState();
}

class _GamePartyMapPageState extends State<GamePartyMapPage> {
  static const _games = ['전체', '리그 오브 레전드', '발로란트', '오버워치 2'];
  static const _cityPresets = [
    (label: '포항', point: LatLng(36.0190, 129.3435)),
    (label: '서울', point: LatLng(37.5665, 126.9780)),
    (label: '부산', point: LatLng(35.1595, 129.0598)),
    (label: '대전', point: LatLng(36.3721, 127.3604)),
  ];

  final _mapController = MapController();
  late final Stream<List<GameParty>> _partiesStream;

  String _selectedGame = '전체';
  LatLng _pickedPoint = const LatLng(36.0190, 129.3435);
  bool _hasCustomPin = false;

  @override
  void initState() {
    super.initState();
    _partiesStream = PartyService.instance.watchParties();
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  Color _gameColor(String game) => switch (game) {
        '리그 오브 레전드' => const Color(0xFF7C3AED),
        '발로란트' => const Color(0xFFEF4444),
        '오버워치 2' => const Color(0xFFF97316),
        _ => AppColors.primary,
      };

  Future<void> _openCreatePartySheet() async {
    final user = AuthService.instance.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('로그인이 필요합니다.')),
      );
      return;
    }

    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.surfaceColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (_) => _CreatePartySheet(pickedPoint: _pickedPoint),
    );

    if (created == true && mounted) {
      setState(() => _hasCustomPin = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('게임 팟이 OpenStreetMap 지도에 등록되었습니다!')),
      );
    }
  }

  void _showPartyDetailSheet(GameParty party) {
    final uid = AuthService.instance.currentUser?.uid;
    final isHost = uid != null && party.hostUid == uid;
    final joined = party.isJoined(uid);
    final accent = _gameColor(party.game);

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.surfaceColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      party.game,
                      style: TextStyle(
                        color: accent,
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '모집 ${party.memberUids.length} / ${party.maxMembers}명',
                    style: const TextStyle(
                      color: AppColors.red,
                      fontWeight: FontWeight.w900,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                party.title,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(
                    Icons.location_on_outlined,
                    size: 16,
                    color: sheetCtx.mutedColor,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      party.placeName,
                      style: TextStyle(
                        color: sheetCtx.mutedColor,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
              if (party.description.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  party.description,
                  style: const TextStyle(fontSize: 13, height: 1.45),
                ),
              ],
              const SizedBox(height: 12),
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  showJurorProfileSheet(
                    context,
                    uid: party.hostUid,
                    fallbackNickname: party.hostNickname,
                  );
                },
                child: Row(
                  children: [
                    LiveUserAvatar(uid: party.hostUid, radius: 15),
                    const SizedBox(width: 8),
                    Text(
                      '방장: ${party.hostNickname}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 16,
                      color: sheetCtx.mutedColor,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (isHost)
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      Navigator.pop(sheetCtx);
                      await PartyService.instance.deleteParty(party.id);
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('팟 모집을 마감했습니다.')),
                      );
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.red,
                      side: const BorderSide(color: AppColors.red),
                      minimumSize: const Size.fromHeight(44),
                    ),
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    label: const Text('모집 마감 및 삭제'),
                  ),
                )
              else
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: (uid == null || (!joined && party.isFull))
                        ? null
                        : () async {
                            Navigator.pop(sheetCtx);
                            try {
                              await PartyService.instance.toggleJoin(
                                partyId: party.id,
                                uid: uid,
                                currentlyJoined: joined,
                              );
                              if (!mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    joined
                                        ? '팟 참여를 취소했습니다.'
                                        : '팟 참여 신청이 완료되었습니다!',
                                  ),
                                ),
                              );
                            } catch (e) {
                              if (!mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('$e')),
                              );
                            }
                          },
                    style: FilledButton.styleFrom(
                      backgroundColor:
                          joined ? const Color(0xFF475569) : AppColors.red,
                      minimumSize: const Size.fromHeight(46),
                    ),
                    child: Text(
                      joined
                          ? '참여 취소하기'
                          : (party.isFull ? '모집 정원 마감' : '이 팟에 참여하기'),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 19),
        ),
        title: const Text(
          '내 주변 게임 팟 지도 (OSM)',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openCreatePartySheet,
        backgroundColor: AppColors.red,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_location_alt_rounded),
        label: Text(
          _hasCustomPin ? '찍은 위치에 팟 등록' : '새 게임 팟 등록',
          style: const TextStyle(fontWeight: FontWeight.w900),
        ),
      ),
      body: StreamBuilder<List<GameParty>>(
        stream: _partiesStream,
        builder: (context, snapshot) {
          final allParties = snapshot.data ?? const <GameParty>[];
          final filtered = _selectedGame == '전체'
              ? allParties
              : allParties.where((p) => p.game == _selectedGame).toList();

          return Column(
            children: [
              SizedBox(
                height: 44,
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  scrollDirection: Axis.horizontal,
                  children: [
                    ..._games.map((g) {
                      final active = _selectedGame == g;
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(g),
                          selected: active,
                          visualDensity: VisualDensity.compact,
                          selectedColor: context.redPaleColor,
                          labelStyle: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: active ? AppColors.red : context.mutedColor,
                          ),
                          onSelected: (_) => setState(() => _selectedGame = g),
                        ),
                      );
                    }),
                    const VerticalDivider(width: 14, indent: 10, endIndent: 10),
                    ..._cityPresets.map(
                      (c) => Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ActionChip(
                          visualDensity: VisualDensity.compact,
                          avatar: const Icon(
                            Icons.my_location_rounded,
                            size: 13,
                          ),
                          label: Text(
                            c.label,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          onPressed: () {
                            _mapController.move(c.point, 13.0);
                            setState(() => _pickedPoint = c.point);
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Stack(
                  children: [
                    FlutterMap(
                      mapController: _mapController,
                      options: MapOptions(
                        initialCenter: _pickedPoint,
                        initialZoom: 13.0,
                        onTap: (_, point) {
                          setState(() {
                            _pickedPoint = point;
                            _hasCustomPin = true;
                          });
                        },
                      ),
                      children: [
                        TileLayer(
                          urlTemplate:
                              'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: 'com.gametribunal.app',
                        ),
                        MarkerLayer(
                          markers: [
                            if (_hasCustomPin)
                              Marker(
                                point: _pickedPoint,
                                width: 42,
                                height: 42,
                                child: const Icon(
                                  Icons.add_location_rounded,
                                  color: AppColors.gold,
                                  size: 38,
                                ),
                              ),
                            ...filtered.map(
                              (p) => Marker(
                                point: LatLng(p.lat, p.lng),
                                width: 120,
                                height: 56,
                                child: GestureDetector(
                                  key: ValueKey(p.id),
                                  onTap: () => _showPartyDetailSheet(p),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _gameColor(p.game),
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          boxShadow: const [
                                            BoxShadow(
                                              color: Colors.black38,
                                              blurRadius: 4,
                                            ),
                                          ],
                                        ),
                                        child: Text(
                                          '${p.placeName} (${p.memberUids.length}/${p.maxMembers})',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 10,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                      ),
                                      Icon(
                                        Icons.location_pin,
                                        color: _gameColor(p.game),
                                        size: 26,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    Positioned(
                      top: 10,
                      left: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.72),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Text(
                          '지도를 탭해 핀을 찍고 아래 버튼으로 팟을 등록하세요',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: 8,
                      left: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.85),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text(
                          '© OpenStreetMap contributors',
                          style: TextStyle(
                            color: Colors.black87,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                height: 126,
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                decoration: BoxDecoration(
                  color: context.surfaceColor,
                  border: Border(top: BorderSide(color: context.lineColor)),
                ),
                child: filtered.isEmpty
                    ? Center(
                        child: Text(
                          '아직 등록된 게임 팟이 없습니다. 지도를 탭해 첫 모임을 열어보세요!',
                          style: TextStyle(
                            color: context.mutedColor,
                            fontSize: 12.5,
                          ),
                        ),
                      )
                    : ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 10),
                        itemBuilder: (_, index) {
                          final p = filtered[index];
                          final accent = _gameColor(p.game);
                          return InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () {
                              _mapController.move(LatLng(p.lat, p.lng), 14.5);
                              _showPartyDetailSheet(p);
                            },
                            child: Container(
                              width: 224,
                              padding: const EdgeInsets.all(11),
                              decoration: BoxDecoration(
                                color: context.bgColor,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: context.lineColor),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        p.game,
                                        style: TextStyle(
                                          color: accent,
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                      const Spacer(),
                                      Text(
                                        '${p.memberUids.length}/${p.maxMembers}명',
                                        style: const TextStyle(
                                          color: AppColors.red,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    p.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                  const Spacer(),
                                  Text(
                                    '📍 ${p.placeName} · ${p.hostNickname}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: context.mutedColor,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// 팟 등록 바텀시트 전용 위젯 (닫힘 애니메이션 완료 후 컨트롤러 안전 해제)
class _CreatePartySheet extends StatefulWidget {
  const _CreatePartySheet({required this.pickedPoint});
  final LatLng pickedPoint;

  @override
  State<_CreatePartySheet> createState() => _CreatePartySheetState();
}

class _CreatePartySheetState extends State<_CreatePartySheet> {
  final _titleController = TextEditingController();
  final _placeController = TextEditingController();
  final _descController = TextEditingController();

  String _game = '리그 오브 레전드';
  int _maxMembers = 5;
  bool _isSaving = false;
  String? _errorText;

  @override
  void dispose() {
    _titleController.dispose();
    _placeController.dispose();
    _descController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSaving) return;
    final user = AuthService.instance.currentUser;
    if (user == null) {
      setState(() => _errorText = '로그인이 필요합니다.');
      return;
    }

    if (_titleController.text.trim().isEmpty ||
        _placeController.text.trim().isEmpty) {
      setState(() => _errorText = '팟 제목과 장소 이름을 모두 입력해 주세요.');
      return;
    }

    setState(() {
      _isSaving = true;
      _errorText = null;
    });

    try {
      final profile = await UserService.instance.ensureUserDocument(user);
      await PartyService.instance.createParty(
        hostUid: user.uid,
        hostNickname: profile.nickname,
        game: _game,
        title: _titleController.text,
        placeName: _placeController.text,
        description: _descController.text,
        lat: widget.pickedPoint.latitude,
        lng: widget.pickedPoint.longitude,
        maxMembers: _maxMembers,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorText = '팟 등록 실패: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        18,
        16,
        18,
        MediaQuery.of(context).viewInsets.bottom + 18,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '새 게임 팟 · PC방 모임 등록',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 4),
            Text(
              '선택 좌표: ${widget.pickedPoint.latitude.toStringAsFixed(4)}, ${widget.pickedPoint.longitude.toStringAsFixed(4)} (지도 탭으로 변경 가능)',
              style: TextStyle(color: context.mutedColor, fontSize: 11.5),
            ),
            if (_errorText != null) ...[
              const SizedBox(height: 8),
              Text(
                _errorText!,
                style: const TextStyle(
                  color: AppColors.red,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _game,
              decoration: const InputDecoration(
                labelText: '게임 종목',
                isDense: true,
              ),
              items: const ['리그 오브 레전드', '발로란트', '오버워치 2']
                  .map((g) => DropdownMenuItem(value: g, child: Text(g)))
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _game = v);
              },
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _titleController,
              decoration: const InputDecoration(
                labelText: '팟 제목',
                hintText: '예: 자랭 5인방 / 칼바람 내전 구해요',
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _placeController,
              decoration: const InputDecoration(
                labelText: '장소 / PC방 이름',
                hintText: '예: 영일대 앞 긱스타 PC방 / 온라인 디스코드',
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _descController,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: '모집 조건 및 설명',
                hintText: '티어, 시간대, 마이크 여부 등을 적어주세요',
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                const Text(
                  '최대 모집 인원',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
                const Spacer(),
                IconButton(
                  onPressed: _maxMembers > 2
                      ? () => setState(() => _maxMembers--)
                      : null,
                  icon: const Icon(Icons.remove_circle_outline),
                ),
                Text(
                  '$_maxMembers명',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 15,
                  ),
                ),
                IconButton(
                  onPressed: _maxMembers < 10
                      ? () => setState(() => _maxMembers++)
                      : null,
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _isSaving ? null : _submit,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.red,
                  minimumSize: const Size.fromHeight(46),
                ),
                child: Text(_isSaving ? '등록 중...' : '지도에 팟 등록하기'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}