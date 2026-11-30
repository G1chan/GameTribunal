import 'package:cloud_firestore/cloud_firestore.dart';

typedef JsonMap = Map<String, dynamic>;

/// OpenStreetMap 지도에 표시되는 오프라인/온라인 게임 팟 모델
class GameParty {
  const GameParty({
    required this.id,
    required this.hostUid,
    required this.hostNickname,
    required this.game,
    required this.title,
    required this.placeName,
    required this.description,
    required this.lat,
    required this.lng,
    required this.maxMembers,
    required this.memberUids,
    required this.createdAt,
  });

  final String id;
  final String hostUid;
  final String hostNickname;
  final String game;
  final String title;
  final String placeName;
  final String description;
  final double lat;
  final double lng;
  final int maxMembers;
  final List<String> memberUids;
  final DateTime createdAt;

  bool isJoined(String? uid) => uid != null && memberUids.contains(uid);
  bool get isFull => memberUids.length >= maxMembers;

  factory GameParty.fromDoc(DocumentSnapshot<JsonMap> doc) {
    final data = doc.data() ?? const <String, dynamic>{};
    final ts = data['createdAt'] as Timestamp?;
    return GameParty(
      id: doc.id,
      hostUid: (data['hostUid'] as String?) ?? '',
      hostNickname: (data['hostNickname'] as String?) ?? '배심원',
      game: (data['game'] as String?) ?? '리그 오브 레전드',
      title: (data['title'] as String?) ?? '게임 팟 모집',
      placeName: (data['placeName'] as String?) ?? '지정 위치',
      description: (data['description'] as String?) ?? '',
      lat: (data['lat'] as num?)?.toDouble() ?? 36.0190,
      lng: (data['lng'] as num?)?.toDouble() ?? 129.3435,
      maxMembers: ((data['maxMembers'] as num?)?.toInt() ?? 5).clamp(2, 10),
      memberUids: (data['memberUids'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const <String>[],
      createdAt: ts?.toDate() ?? DateTime.now(),
    );
  }
}

class PartyService {
  PartyService._();
  static final instance = PartyService._();

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  CollectionReference<JsonMap> get _parties => _db.collection('parties');

  Stream<List<GameParty>> watchParties({int limit = 50}) {
    return _parties
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .map((snap) => snap.docs.map(GameParty.fromDoc).toList());
  }

  Future<void> createParty({
    required String hostUid,
    required String hostNickname,
    required String game,
    required String title,
    required String placeName,
    required String description,
    required double lat,
    required double lng,
    required int maxMembers,
  }) async {
    await _parties.add({
      'hostUid': hostUid,
      'hostNickname': hostNickname,
      'game': game,
      'title': title.trim(),
      'placeName': placeName.trim(),
      'description': description.trim(),
      'lat': lat,
      'lng': lng,
      'maxMembers': maxMembers.clamp(2, 10),
      'memberUids': [hostUid],
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> toggleJoin({
    required String partyId,
    required String uid,
    required bool currentlyJoined,
  }) async {
    final docRef = _parties.doc(partyId);
    await _db.runTransaction((tx) async {
      final snap = await tx.get(docRef);
      if (!snap.exists) throw StateError('이미 종료된 팟입니다.');
      final data = snap.data() ?? const <String, dynamic>{};
      final members = (data['memberUids'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          <String>[];
      final maxMembers = (data['maxMembers'] as num?)?.toInt() ?? 5;

      if (currentlyJoined) {
        members.remove(uid);
      } else {
        if (members.contains(uid)) return;
        if (members.length >= maxMembers) {
          throw StateError('모집 정원이 모두 찼습니다.');
        }
        members.add(uid);
      }
      tx.update(docRef, {'memberUids': members});
    });
  }

  Future<void> deleteParty(String partyId) async {
    await _parties.doc(partyId).delete();
  }
}