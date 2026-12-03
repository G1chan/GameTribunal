# 겜문철 (GameTribunal)

> **게이머들의 억울한 교전 과실을 VAR 영상 판독 · 집단 지성 · 2D 실시간 대법정으로 판정하는 커뮤니티 재판소**  
> 리그 오브 레전드 · 발로란트 · 오버워치 2 지원 · Flutter + Firebase + Flame 2D + On-Device AI + OpenStreetMap

---

## 프로젝트 소개

**겜문철(GameTribunal)**은 팀 게임 중 발생하는 분쟁과 과실 논란을 **VAR 리플레이 정밀 판독(A-B 구간 반복 · 핀치/버튼 확대 · 타임스탬프 점프)**, **편승 효과를 차단한 블라인드 1인 1표 투표**, **Flame 기반 2D 실시간 원목 대법정 광장**, **온디바이스 Gemma AI 3줄 판결 요약**, **공식 판결문 PDF 발급**, **OpenStreetMap 기반 내 주변 게임 팟 지도**까지 하나로 결합한 오픈소스 기반 크로스플랫폼 애플리케이션입니다.

단순 게시판형 투표 앱을 넘어 **투표·댓글 활동 → 포인트/XP 획득 → 아바타 스튜디오 꾸미기 및 상점 파츠 해금 → 2D 대법정 광장 입장·자유 이동·말풍선·뿅망치/투척 인터랙션**으로 이어지는 순환형 게이미피케이션 구조로 설계되었습니다.

---

## 주요 기능

### 1. 인증 · 온보딩 · 테마 · 타이포그래피
* **이메일 & 소셜 인증:** 이메일/비밀번호 로그인·회원가입 및 Google 소셜 로그인 지원
* **관심 종목 온보딩:** 리그 오브 레전드, 발로란트, 오버워치 2 중 관심 종목(최대 3개) 선택 → 홈 피드 우선 추천 및 새 사건 알림 연동
* **다크 / 라이트 모드 및 전용 폰트:** 옵시디언 퍼플 다크 테마 기본 제공, MY 탭 스위치로 실시간 전환 및 Firestore(`darkMode`) 영구 저장, **나눔스퀘어라운드(`NanumSquareRound`)** 전 화면 적용
* **프로필 사진 & 커스텀 SVG 아바타 전환:** Cloudinary 프로필 이미지 업로드 또는 아바타 스튜디오에서 제작한 치비 SVG 아바타를 프로필로 사용 선택
* **계정 설정:** 상점 `닉네임 변경권` 소모 방식 닉네임 변경(AI 모더레이션 검사), 비밀번호 재설정 메일 발송, 회원 탈퇴

### 2. VAR 정밀 영상 판독 · 블라인드 투표 · 사건 초대 QR
* **VAR 플레이어 고도화:** 5단계 배속(`0.25x`~`1.5x`), `-3초 / +3초` 미세 탐색, 전체 반복, **A-B 구간 반복(`A 시작` ~ `B 끝` 자동 루프)**, **`InteractiveViewer` 기반 `1.0x`~`3.5x` 핀치·버튼 화면 확대**
* **타임스탬프 판독 댓글 연동:** `+ 현재 시간` 버튼으로 재생 시점 자동 삽입, 댓글 타임스탬프 칩 클릭 시 영상 상단 스크롤 및 해당 시점 즉시 점프·재생
* **블라인드 1인 1표 투표:** Firestore 트랜잭션 중복 방지, 투표 전 결과 비공개, 투표 시 배심원 티어 및 상위 티어(플래티넘 이상) 여부 기록
* **사건 배심원 초대 QR 코드 (`qr_flutter`):** 사건별 QR 코드 모달 생성 및 링크 원클릭 복사로 오프라인 발표·친구 공유 즉시 참여 지원

### 3. 커스텀 아바타 스튜디오 & Flame 2D 원목 대법정 광장
* **본디 스타일 아바타 스튜디오 (`flutter_svg` + `hive_ce` + `flutter_animate` + `confetti`):**
  * 6개 슬롯(피부 · 헤어 · 표정 · 의상 · 머리 장식 · 손 소품) 및 헤어/배경 컬러 팔레트 조합
  * 상점 프리미엄 파츠 13종(**사이버 광선검**, 법정 판사 가발, 대법관 법복, 황금 판사봉, 챌린저 왕관, 클린 천사링, 게이밍 헤드셋 등) 사전 피팅 체험 및 원클릭 포인트 해금
  * `Hive CE` 로컬 캐싱(웹 IndexedDB / 모바일 로컬 DB)으로 앱 재실행 및 피드 스크롤 시 깜빡임 없이 즉시 렌더링
* **Flame 2D 실시간 대법정 광장 (`flame` + `flame_audio` + `firebase_database`):**
  * **반블라인드(A안) 입장:** 과실 판정 투표 완료 시 폭죽(`confetti`)·판사봉 효과음과 함께 내 커스텀 아바타로 클래식 원목 대법정(재판장 단상 · 레드 카펫 · 마호가니 마룻바닥)에 입장
  * **실시간 멀티플레이어 이동 & 임시 말풍선:** Firebase Realtime Database(WebSocket + `onDisconnect()` 자동 퇴장, 미설정 시 Firestore 폴백)로 진영 구분 없는 자유 이동, 레벨 티어 링 표시, 7초 자동 페이드아웃 말풍선을 실시간 동기화
  * **실시간 장난감 인터랙션 & 5종 효과음:** 도구 바에서 **뿅망치(직접 대시 스윙 · 모션 호 · 충격파 · 납작 피격/별 회전)** 및 **눈덩이·돌멩이(포물선 투척 · 파편 이펙트 · 흔들림 리액션)** 장착·실행 지원, 원클릭 액션 버튼(최근접 배심원 자동 조준 / 1인 테스트) 및 5종 MP3 효과음(`gavel`, `pop`, `step`, `bonk`, `throw`) 재생
  * **전체화면 대법정 모드 & 배심원 미니 프로필:** 바닥 터치 이동, 아바타 터치 시 배심원 미니 프로필 오픈, 빠른 외치기 칩 및 사건 판독 댓글 동시 등록 지원

### 4. 자동 정산 · 온디바이스 AI 요약 · 공식 판결문 PDF 발급
* **60:40 유효 판결 정산 & 연속 적중 스트릭:** 마감 시 최소 참여 인원 충족 및 60:40 이상 격차 시 유효 판결 확정, 적중 보너스(`+20 XP`, `+15 P`) 및 연속 적중 스트릭(`currentStreak` / `bestStreak`) 자동 갱신
* **온디바이스 AI 모더레이션 & 3줄 판결 요약:** Gemma AI 모델(`flutter_edge_ai` / `litertlm`)을 활용한 유해성 필터링 및 `핵심 쟁점 · 신청인 요지 · 상대방 요지 · 종합 결론` 3줄 요약 생성
* **데이터 시각화 & 공식 판결문 PDF (`fl_chart` + `pdf` + `printing`):**
  * 도넛 차트·상위 티어(플래티넘 이상) 비교 분포 시각화 및 PNG 캡처 저장·공유(`screenshot` + `share_plus`)
  * **한글 폰트(`NanumGothic`)와 대법정 붉은 직인 도장이 포함된 공식 판결문 PDF 즉시 발급·인쇄**

### 5. OpenStreetMap 내 주변 게임 팟 지도 (`flutter_map` + `latlong2`)
* **100% 오픈소스 지도 기반 게임 팟 찾기:** API 키·유료 결제 없이 동작하는 OpenStreetMap 타일 위에 오프라인 PC방·듀오·내전 모임 핀 등록
* **실시간 모집 및 참여 관리:** 종목별 필터, 지역 바로가기 칩(`포항` · `서울` · `부산` · `대전`), 지도 탭 좌표 지정, 정원 관리 트랜잭션(참여/취소) 및 방장 모집 마감 지원

### 6. 게이미피케이션 · 포인트 상점 · 랭킹 & 알림
* **일일 배심원 미션 & 이중 포인트 경제:** 하루 3건 판정 달성 시 보너스(`+25 P`, `+30 XP`) 지급, 소비용 `points`와 명예의 전당 랭킹용 `totalEarnedPoints` 분리
* **4단계 자동 진화 아바타 테두리:** 레벨 구간별(`Lv.1~4 실버` · `Lv.5~9 사파이어` · `Lv.10~19 루비` · `Lv.20+ 챌린저 골드`) 회전 광택 테두리 자동 진화
* **무한 스크롤 & Shimmer 스켈레톤:** 15건 단위 피드 페이지네이션, 검색/필터/긴급 재판 부스트 우선 정렬, 2탭 알림 센터 및 FCM 웹 푸시 지원

---

## 기술 스택 및 활용 오픈소스

| 분류 | 오픈소스 / 기술 | 적용 역할 |
| :--- | :--- | :--- |
| **Framework & Hosting** | `Flutter` (Dart), `Firebase Hosting` | Web · Android · iOS 크로스플랫폼 UI 및 웹 호스팅 배포 |
| **2D Game & Audio** | `flame`, `flame_audio` | 2D 원목 대법정 렌더링, 터치 이동, Y-depth 정렬, 말풍선, 뿅망치/투척 이펙트, 5종 MP3 효과음 |
| **Avatar & Local Cache** | `flutter_svg`, `hive_ce`, `hive_ce_flutter` | 6레이어 벡터 SVG 아바타 조립 렌더링 및 IndexedDB/로컬 캐싱 |
| **Motion & Feedback** | `flutter_animate`, `confetti` | 아바타 스튜디오 바운스, 상점 카드 전환, 구매·투표 완료 폭죽 연출 |
| **Open-Source Map** | `flutter_map`, `latlong2` | OpenStreetMap 기반 내 주변 게임 팟 · PC방 모임 지도 |
| **QR & Official PDF** | `qr_flutter`, `pdf`, `printing` | 사건 초대 QR 코드 생성, 한글 공식 판결문 PDF 발급 및 인쇄 |
| **On-Device AI** | `flutter_edge_ai`, `flutter_edge_ai_litertlm` | Gemma 온디바이스 유해성 모더레이션 및 3줄 판결 요약 추론 |
| **Realtime & Backend** | `firebase_auth`, `cloud_firestore`, `firebase_database`, `firebase_messaging` | 인증, 트랜잭션, WebSocket 광장 동기화(`onDisconnect`), 푸시 알림 |
| **Video & Chart** | `video_player`, `chewie`, `fl_chart`, `screenshot`, `share_plus` | VAR A-B 반복·확대 영상 판독, 도넛 차트 시각화, PNG 캡처·공유 |
| **Media & Typography** | `Cloudinary API`, `file_picker`, `http`, `NanumSquareRound` | 증거 영상·프로필 이미지 업로드, 전용 한글 폰트 |

---

## 데이터베이스 스키마

### Cloud Firestore
```text
firestore
├── users/{uid}
│   ├── nickname, email, photoUrl, favoriteGames[], onboardingCompleted, darkMode
│   ├── avatarConfig { skin, hair, hairColor, face, outfit, hat, prop, bgColor, useAsProfile }
│   ├── ownedAvatarParts[], ownedTitles[], equippedTitleId, nicknameTickets, boostTickets
│   ├── xp, level, points, totalEarnedPoints, totalVotes, validJudgedCount, hitCount
│   ├── currentStreak, bestStreak, dailyMissionDate, dailyVotesCount, dailyMissionClaimed
│   ├── bookmarkedCaseIds[], notificationsEnabled, lastNotificationReadAt, fcmTokens[]
│   ├── myVotes/{caseId}
│   └── notifications/{notifId}
├── cases/{caseId}
│   ├── authorUid, authorNickname, game, title, type, tier, description
│   ├── partyAStatement, partyBStatement, issues[], videoUrl, thumbnailUrl, boostedUntil
│   ├── leftVotes, rightVotes, commentCount, status, winner, reportedBy[], createdAt, expiresAt
│   ├── votes/{voterUid}
│   ├── comments/{commentId}
│   └── plaza/{avatarUid} (Realtime DB 미설정 시 폴백)
├── parties/{partyId}
│   └── hostUid, hostNickname, game, title, placeName, description, lat, lng, maxMembers, memberUids[]
└── reports/{reportId}
```

### Firebase Realtime Database (WebSocket 광장 동기화)
```text
plazas/{caseId}/avatars/{uid}
└── uid, nickname, level, nx, ny, avatarConfig, bubbleText, bubbleAtMs,
    actionType, actionTargetUid, actionAtMs, updatedAtMs
```

---

## 로컬 실행 · 테스트 · 배포

```bash
# 1. 의존성 설치
flutter pub get

# 2. 정적 분석 및 도메인 정책 단위 테스트
flutter analyze
flutter test test/domain_policy_test.dart

# 3. Chrome 웹 로컬 실행
flutter run -d chrome

# 4. Firebase Hosting 프로덕션 빌드 및 배포
flutter build web --release
firebase deploy --only hosting
```