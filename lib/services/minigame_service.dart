import 'package:cloud_firestore/cloud_firestore.dart';

typedef JsonMap = Map<String, dynamic>;

/// 뿅망치 두더지 아케이드 랭킹 기록 모델
class ArcadeScoreEntry {
  const ArcadeScoreEntry({
    required this.uid,
    required this.nickname,
    required this.bestScore,
    required this.maxCombo,
    required this.maxLevel,
    required this.updatedAt,
  });

  final String uid;
  final String nickname;
  final int bestScore;
  final int maxCombo;
  final int maxLevel;
  final DateTime updatedAt;

  factory ArcadeScoreEntry.fromDoc(DocumentSnapshot<JsonMap> doc) {
    final data = doc.data() ?? const <String, dynamic>{};
    final ts = data['updatedAt'] as Timestamp?;
    return ArcadeScoreEntry(
      uid: doc.id,
      nickname: (data['nickname'] as String?)?.trim().isNotEmpty == true
          ? (data['nickname'] as String).trim()
          : 'PLAYER',
      bestScore: (data['bestScore'] as num?)?.toInt() ?? 0,
      maxCombo: (data['maxCombo'] as num?)?.toInt() ?? 0,
      maxLevel: (data['maxLevel'] as num?)?.toInt() ?? 1,
      updatedAt: ts?.toDate() ?? DateTime.now(),
    );
  }
}

class MinigameService {
  MinigameService._();
  static final instance = MinigameService._();

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  CollectionReference<JsonMap> get _scores =>
      _db.collection('minigame_scores');

  /// 실시간 아케이드 명예의 전당 TOP 랭킹 스트림
  Stream<List<ArcadeScoreEntry>> watchTopScores({int limit = 15}) {
    return _scores
        .orderBy('bestScore', descending: true)
        .limit(limit)
        .snapshots()
        .map((snap) => snap.docs.map(ArcadeScoreEntry.fromDoc).toList());
  }

  /// 게임 종료 시 최고 점수 갱신 (기존 기록보다 높을 때만 갱신)
  Future<({bool isNewRecord, int bestScore})> submitScore({
    required String uid,
    required String nickname,
    required int score,
    required int maxCombo,
    required int maxLevel,
  }) async {
    final docRef = _scores.doc(uid);
    return _db.runTransaction((tx) async {
      final snap = await tx.get(docRef);
      final prevData = snap.data();
      final prevBest = (prevData?['bestScore'] as num?)?.toInt() ?? 0;

      if (!snap.exists || score > prevBest) {
        tx.set(docRef, {
          'uid': uid,
          'nickname': nickname,
          'bestScore': score,
          'maxCombo': maxCombo,
          'maxLevel': maxLevel,
          'updatedAt': FieldValue.serverTimestamp(),
        });
        return (isNewRecord: score > 0, bestScore: score);
      }

      if ((prevData?['nickname'] as String?) != nickname) {
        tx.update(docRef, {'nickname': nickname});
      }
      return (isNewRecord: false, bestScore: prevBest);
    });
  }
}