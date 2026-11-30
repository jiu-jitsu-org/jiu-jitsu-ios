# R — 웹 화면 점검 (headless 촬영, 2026-11-30)

- 대상: 웹 `qa/1204-fe-qa` (origin/develop bb7aa2b), `next dev -p 3417`, dev API
- 촬영: headless Chromium(playwright-core), 393x852 · 320x568, 라이트, 터치·모바일 흉내. 200% 글자 확대는 **근사치**(모든 글자 크기·px 줄높이를 스크립트로 2배) — 실제 iOS 글자 크기 설정과 다를 수 있어 `실기기 확인`.
- 로그인: 웹은 네이티브가 넘긴 토큰으로만 로그인(`/api/auth/session` POST)하고 dev 전용 로그인 길이 없음 → **게스트로만** 봄. 알림함 목록 · 모두 읽음 · 댓글 입력 · 내 글 메뉴는 확인 못 함.
- 홈 피드 주소는 `/community`가 아니라 `/` (`/community`는 404 — 링크가 없어 결함 아님).
- 자동 점검(모든 캡처): 가로 스크롤 0건, 화면 밖으로 삐져나간 요소 0건, 깨진 사진 0건, 한글 □ 0건, 실패 요청 0건(일부러 막은 것 제외). 무한 스크롤 정상(20→30→…→70개, 393·320 둘 다).
- 콘솔: 오류 0건. 경고 1종(R-9).
- 이번 주 써 볼 주제(주제 배너): dev 서버 카테고리 6개 모두 `weeklyTopic: null`이라 화면에 안 나옴 → **확인 못 함**. 글쓰기 `?topic=`도 서버 주제와 같을 때만 보여 재현 불가.

| id | 심각도 | 페르소나 | 무엇이 어떻게 보이나(화면 말로) | 원인(파일:줄) | 고칠 방법 | 분류 |
|---|---|---|---|---|---|---|
| R-1 | P2 | P3 지하철 | 홈에서 카테고리 탭('대회' 등)을 눌렀는데 망이 끊기면, 탭 아래가 **텅 빈 채**로 남음. '잠시 문제가 생겼어요 / 재시도'는 있지만 화면 아래로 밀려 안 보임(393에서도 안 보임). '전체' 탭으로 돌아와도 같음. 캡처 `393state-feed-tab2-offline-8s.png`, `393state-feed-tab-offline.png` | `src/features/community/presentation/feed-error-state.tsx:64-66` — `min-h-screen justify-center`로 화면 높이 가운데에 두는데, 홈에서는 위에 밸런스 게임 판(약 460px)이 있어 그만큼 아래로 밀림. 호출 `home-feed.tsx:593` | 홈 목록 자리에서는 `className`으로 높이를 줄이고 위에서 띄우기(카테고리 빈 화면 `pt-20`과 같은 방식) | 앱·웹 고침 |
| R-2 | P2 | P1 처음이 | '전체' 탭 글이 0개일 때 '아직 등록된 글이 없어요' 안내가 화면 맨 아래(393: y=817/852)에 걸치고 '글쓰기' 버튼은 화면 밖. 320에서는 안내 전체가 화면 밖(y=718/568). 카테고리 탭 빈 화면은 정상. 캡처 `393state-feed-all-empty.png`, `320state-feed-all-empty.png`, 비교 `393state-feed-category-empty.png` | `src/features/community/presentation/feed-empty-state.tsx:22` — `min-h-screen pt-[35vh]`가 밸런스 판 아래에서 다시 35vh를 띄움 | 카테고리 빈 화면(`home-feed.tsx` FilteredEmptyState `pt-20 pb-[91px]`)과 같은 여백으로 | 앱·웹 고침 |
| R-3 | P2 | P1 처음이 · P8 | 게스트가 `/community/write` 주소로 바로 들어오면 글쓰기 화면이 그대로 열리고, 다 쓴 뒤 '등록'(✓)을 눌러도 **아무 반응이 없음**(401, 안내·창 없음, 콘솔에만 오류). 홈의 글쓰기 버튼은 '앱에서 계속할 수 있어요' 창을 띄우는데 이 길만 빠짐. 캡처 `320-write-filled.png` → `320-write-guest-submit.png`(같은 화면), 비교 `393-feed-guest-fab.png` | `src/features/community/presentation/post-write-screen.tsx:1265-1267` — 401이면 `requestNativeLogin("write")`만 부르는데, 이건 앱 브릿지로만 보내고(`shared/lib/native-bridge/native-bridge.ts:166-171`) 브라우저에서는 아무 일도 안 함 | 브릿지가 없으면 홈과 같은 '앱에서 계속할 수 있어요' 창(`shared/ui/open-in-app-prompt.tsx`)을 띄우기. 가능하면 들어올 때 게스트를 먼저 막기 | 앱·웹 고침 |
| R-4 | P3 | P1 처음이 | 게스트로 알림함을 열면 가운데 '로그인 후 이용할 수 있어요' 한 줄만 있고 누를 것이 없음(막다른 길). 다른 곳은 '앱에서 계속하기' 버튼을 줌. 캡처 `393-notifications.png` | `src/features/community/presentation/notifications/inbox-screen.tsx:61` — `EmptyState`에 `action` 없음. 같은 모양 `blocked-members/blocked-members-screen.tsx:58`, `my-activity/my-activity-screen.tsx:83` | '앱에서 계속하기' 버튼을 붙일지 결정(세 화면 같이) | UI 논의 |
| R-5 | P2 | P6 작은 화면 | 320 폭에서 피드 글에 붙은 대회 카드가 대회 이름·장소를 크게 자름: '마왕족발배 주짓수 챔피…', '경기 부천시 …'(장소 칸 76px). 관심 하트+숫자가 오른쪽 자리를 차지해서. 캡처 `320-feed-competition-card-truncate.png` | `src/features/competition/presentation/post-competition-card.tsx:88`(이름 `truncate`), `:115`(장소 `truncate`), 하트 `:119-132` | 작은 폭에서 이름 2줄 허용(`line-clamp-2`) 또는 장소를 이름 아래 한 줄로 | UI 논의 |
| R-6 | P2 | P6 접근성 | 44px보다 작은 누를 곳이 많음(측정값). 피드 글 ⋮ 메뉴 **32x28**, 글 상세 반응 버튼(댓글·좋아요·북마크) 높이 **28**, 댓글 '댓글쓰기'·'좋아요' 높이 28, 카테고리 탭·글쓰기 카테고리 칩 높이 32, 상세 카테고리 링크 24, 검색 지우기 ✕ 32x32, 최근 검색 지우기 36x36, '앱으로 보기' 79x32, 피드 '더보기' 41x24, 글쓰기 '#'(태그 추가) **9x21**(아래 '태그' 버튼이 대신 있음). 피드 반응 버튼만 위아래로 넓힌 영역이 있음(36x44). 로그 `log-393.json` | ⋮ `feed/feed-card-menu.tsx:184`, `feed/feed-card.tsx:406` / 상세 반응 `reaction-bar-button.tsx:63` / 댓글 반응 `comment-reaction-styles.ts:20` / 넓힌 영역 예 `comment-reaction-styles.ts:49-50`(`REACTION_HIT_AREA`) / '#' `post-write-screen.tsx:1598` | 보이는 크기는 두고 `REACTION_HIT_AREA`처럼 눌리는 영역만 44로 넓히기(⋮·상세 반응·댓글 반응부터) | 앱·웹 고침 |
| R-7 | P3 | P1 · P8 | '앱에서 계속할 수 있어요' 창의 설명 글이 낱말 중간에서 줄바꿈: '…OSS 앱에서 로 / 그인 후…', '…누를 수 있어 / 요.' (393). 캡처 `393-feed-guest-fab.png`, `393-detail-guest-like.png` | `src/shared/ui/open-in-app-prompt.tsx:163` — 설명 `<p>`에 `break-keep` 없음(대회 화면들은 `break-keep` 씀). 같은 모양 `community/presentation/confirm-dialog.tsx:106`도 없음(이쪽은 화면 확인 못 함) | 두 설명 `<p>`에 `break-keep` | 앱·웹 고침 |
| R-8 | P2 | P6 큰 글씨 | 200% 글자 확대(근사)에서: 밸런스 게임 시계가 두 줄로 깨짐('03:33 / :04'), '진행 중' 알약 안 글자가 세로로 넘침, 대회 카드 날짜 타일('11월 28')이 흰 칸 밖으로 넘침. 글·댓글·검색 본문은 줄바꿈 정상. 캡처 `393z200-feed.png`, `393z200-feed-s1.png`, `393z200-detail-comments-269.png`, `393z200-search-results.png` | 날짜 타일 고정 크기 `post-competition-card.tsx:78`(`size-12`) / 시계 `balance/balance-hero-parts.tsx:65~` / 알약 `balance/balance-hero-board.tsx:315`(`h-7`) — 앱 웹뷰가 실제로 글자 확대를 넘기는지는 확인 못 함 | 실기기 큰 글씨에서 먼저 확인 → 넘치면 날짜 타일 `min-size`, 시계 `whitespace-nowrap`+축소 | 실기기 확인 |
| R-9 | P3 | — | 댓글이 있는 글 상세마다 콘솔 경고: `/images/comment/oss-hand.png`를 미리 받았는데 안 씀(댓글 없음 그림). 화면엔 영향 없음, 쓸데없는 다운로드 1건 | 그림은 `comment-empty.tsx:26`에서만 씀. 미리 받기 `<link rel=preload>`를 누가 넣는지는 **확인 못 함**(코드에 preload 없음 → React/Next 자동 삽입 추정) | 원인 확인 후 필요 없으면 막기 | 앱·웹 고침 |
| R-10 | P3 | P8 | 남이 지운 댓글도 모두에게 '삭제**한** 댓글입니다.'로 보임(내가 지운 것처럼 읽힘). 알림함은 '삭제**된** 댓글이에요'. 캡처 `320-detail-replies-265-s2.png` | `src/features/community/presentation/comment-item.tsx:80` vs `notifications/inbox-copy.ts:36` | 문구 통일 여부 결정(시킨 문구인지 먼저 확인) | UI 논의 |
| R-11 | P3 | — | 글 상세에서 제목·메타·본문은 왼쪽 18px, 바로 아래 태그('# 태클')·'댓글' 제목·대회 카드는 16px — 2px 들쭉날쭉. 제목 쪽 2px은 아바타 옆 시각 보정으로 일부러 넣은 것 | 보정 `post-detail-body.tsx:35-36`(`pl-0.5`), 피드 `feed/feed-card.tsx:204-208`. 실측 `probe7.js` 결과 | 태그 줄도 같은 블록이면 함께 2px 들일지 결정(작음) | UI 논의 |

## 정상 확인한 것 (결함 아님)

- 검색: 빈 화면 · 최근 검색(긴 검색어 말줄임 '…' 정상) · 결과(검색어 파란 강조) · 결과 없음('…' 글이 아직 없어요 + '이 주제로 글쓰기') · 오프라인('잠시 문제가 생겼어요/재시도') · 느린 망 뼈대.
- 홈 탭 전환 느린 망: 회색 뼈대 카드 표시. 오프라인 '전체' 탭 다시 시도 화면 정상(R-1은 위치 문제).
- 글 상세: 사진 2장 가로 넘김, 사진 못 받을 때 '이미지를 불러올 수 없어요 / 재시도', 프로필 사진 실패 시 기본 얼굴, 없는 글 '삭제된 게시글이에요 / 다른 글 보러 가기', 긴 URL 제목·본문 줄바꿈, 대댓글 들여쓰기·'작성자' 표시·삭제 자리표시, '댓글 더보기', '○○의 다른 글' 가로 목록.
- 게스트 좋아요/글쓰기 버튼 → '앱에서 계속할 수 있어요' 창.
- 글쓰기 320: 긴 본문 · 이모지(🥋) · 긴 URL 줄바꿈, 가로 넘침 없음.

## 참고

- 촬영하려고 웹 워크트리의 `node_modules` 링크(본 폴더를 가리킴)를 Turbopack이 거부해 `npm ci`로 실제 설치로 바꿨고, 본 폴더의 `.env.development`(git 제외 파일)를 복사함. `next dev`가 `AGENTS.md`를 자동으로 고쳐 써서 원래대로 되돌림 — 웹 워크트리 git 상태 깨끗.
- dev 서버가 띄운 Next 개발용 알림('1 Insight')은 Next.js 16.4.2 보안 권고였음(화면 결함 아님, 업그레이드는 범위 밖이라 손대지 않음). 320 캡처 일부 왼쪽 아래 주황 알약이 그것.

## 캡처 목록

폴더: `/private/tmp/claude-501/-Users-benjamin-Documents-dev-jiu-jitsu-ios/31960b81-954e-4c94-a4a8-6d9ba55fa15a/scratchpad/screens/` (스크립트 `run.js`, `probe*.js`, 자동 점검 로그 `log-393.json` · `log-320.json` · `log-zoom.json` · `log-state.json`). 이름 끝 `-sN`은 같은 화면을 아래로 내려 가며 찍은 N번째 장.

**393x852 (iPhone 17)**
- `393-feed-top.png` — 홈 첫 화면(앱 배너 · 밸런스 게임 · 탭 · 첫 글)
- `393-feed-tab0.png` ~ `393-feed-tab6.png` — 카테고리 탭 7개 각각(전체 · 도장 · 대회 · 훈련 · 도복 · 몸관리 · 매트 위 수다)
- `393-feed-tablast-scrolled.png` — 마지막 탭까지 탭 줄을 민 모습
- `393-feed-bottom.png` — 무한 스크롤 6번 뒤(70개)
- `393-feed-guest-fab.png` — 게스트 글쓰기 버튼 → '앱에서 계속할 수 있어요'(R-7)
- `393-search-empty.png` / `393-search-recent.png` / `393-search-results.png` / `393-search-results-bottom.png` / `393-search-noresult.png` — 검색 빈 화면 · 최근 검색 · '테스트' 결과 · 결과 끝 · 결과 없음
- `393-detail-photo-251.png`, `-s0`, `-s1` — 사진 2장 글
- `393-detail-photo2-244.png`, `-s0`, `-s1` — 사진 글 2
- `393-detail-comments-269.png`, `-s0`~`-s4` — 댓글 25개 글(끝에 '댓글 더보기' · 다른 글)
- `393-detail-replies-265.png`, `-s0`~`-s3` — 대댓글 11개 글
- `393-detail-url-266.png`, `-s0`, `-s1` — 제목이 긴 URL인 글
- `393-detail-long-257.png`, `-s0`, `-s1` — 긴 본문 글
- `393-detail-guest-like.png` — 게스트 좋아요 → 창(R-7 '있어 / 요.')
- `393-write.png` — 게스트 글쓰기 빈 화면
- `393-notifications.png` — 게스트 알림함(R-4)

**320x568 (SE 급)**
- `320-feed-top.png`, `320-feed-tab0`~`6.png`, `320-feed-tablast-scrolled.png`, `320-feed-bottom.png` — 홈 · 탭 · 무한 스크롤 (개발 알림 알약 보임)
- `320-feed-competition-card-truncate.png` — 대회 카드 이름·장소 잘림(R-5)
- `320-search-empty.png` / `320-search-recent.png` / `320-search-results.png` / `320-search-results-bottom.png` / `320-search-noresult.png` — 검색 5상태
- `320-detail-photo-251.png`, `320-detail-comments-269.png`, `320-detail-url-266.png`, `320-detail-long-257.png` — 상세 첫 화면
- `320-detail-replies-265.png`, `-s0`~`-s5` — 대댓글 · '삭제한 댓글입니다.'(R-10)
- `320-write.png` — 글쓰기 빈 화면
- `320-write-filled.png` / `320-write-filled-bottom.png` — 긴 제목·본문·이모지·URL·태그 넣은 모습
- `320-write-guest-submit.png` — 게스트 '등록' 3초 뒤, 변화 없음(R-3)
- `320-notifications.png` — 게스트 알림함
- `320state-feed-all-empty.png` — '전체' 0개, 안내가 화면 밖(R-2)
- `320state-feed-category-empty.png` — 카테고리 0개(정상)

**상태 (393)**
- `393state-feed-tab-offline.png` — 오프라인 '대회' 탭, 빈 화면(R-1)
- `393state-feed-tab2-offline-8s.png` / `393state-feed-tab1-offline-8s.png` — 8초 기다려도 빈 화면(R-1)
- `393state-feed-scroll-offline.png` — 오프라인 '전체' 탭 다시 시도 화면
- `393state-feed-tab-loading.png` — 느린 망 탭 전환 뼈대
- `393state-feed-all-empty.png` — '전체' 0개, 안내가 맨 아래(R-2)
- `393state-feed-category-empty.png` — 카테고리 0개(정상)
- `393state-feed-imgfail.png` — 사진 서버 막힘, 피드
- `393state-search-offline.png` / `393state-search-loading.png` — 검색 오프라인 · 느린 망
- `393state-detail-comments-offline.png`, `-s0`~`-s2` — 댓글 API 막음(서버에서 미리 그려 영향 없음)
- `393state-detail-notfound.png` — 없는 글
- `393state-detail-photo-imgfail.png` — 사진 못 받음 → '이미지를 불러올 수 없어요'

**200% 글자 확대 근사 (393)**
- `393z200-feed.png`, `-s0`~`-s3` — 홈: 시계 두 줄 · '진행 중' 넘침 · 날짜 타일 넘침(R-8)
- `393z200-detail-comments-269.png`, `-s0`~`-s3` — 상세 · 댓글
- `393z200-detail-photo-251.png`, `-s0`, `-s1` — 사진 상세
- `393z200-search-results.png`, `-s0`~`-s3` — 검색 결과

**기타**
- `devonly-insight.png` — Next 개발 알림(보안 권고) 내용

## R 처리 결과 (상세·글쓰기 쪽)

웹 `qa/1204-fe-qa` 작업 폴더에서 고침(커밋 전). 검증: `npx tsc --noEmit` 통과, 바꾼 파일 `npx eslint` 0건. 홈 · 검색 · 알림함 쪽(R-1 · R-2 · R-4 · R-5, R-6 피드 · 검색)은 그쪽 담당.

| id | 처리 | 한 줄 |
|---|---|---|
| R-3 | 고침 | 글쓰기 401이면 `promptLogin` — 앱은 로그인 알럿, 브라우저 게스트는 '앱에서 계속할 수 있어요' 창(홈 글쓰기 버튼과 같은 길) |
| R-6 | 고침(상세 · 댓글) | 상세 반응(댓글 · 좋아요 · 북마크 · 공유) · 댓글 반응(답글 · 좋아요 · ⋮) 28 → 누르는 영역만 위아래 8씩 44, 상세 카테고리 링크 24 → 44. 보이는 크기 그대로 |
| R-7 | 고침 | '앱에서 계속할 수 있어요' 창 · 확인창 설명에 `break-keep`(낱말 중간 줄바꿈 없음) |
| R-9 | 남김 | 원인 확인 못 함 — 서버 컴포넌트 전송(RSC)은 그림을 미리 받지 않고, 코드에 preload도 없음. 화면 영향 없어 둠 |
| R-10 | 고침 | F3-10과 같음. 알림함의 '~이에요'는 토스트 말투라 따르지 않고 자리 표시 말투('~입니다.')로 "삭제된 댓글입니다." |
| R-11 | 남김 | 태그 줄을 제목(18)에 맞출지 댓글 · 대회 카드(16)에 맞출지 디자인 결정 필요 |
| R-11 (추가) | 고침 | 상세 태그 줄 왼쪽 끝을 본문 글줄에 맞춰 2 들임(`pl-0.5`), 글자 크기 그대로 (`post-detail-view.tsx`) |

## R 처리 결과 (feed 쪽)

| id | 처리 | 한 줄 |
|---|---|---|
| R-1 | 고침 | 홈 목록 자리의 실패 화면을 화면 가운데 대신 탭 아래에서 띄움(카테고리 빈 화면과 같은 위 80 · 아래 91) |
| R-2 | 고침 | '전체' 빈 화면도 같은 여백으로 — 안내와 '글쓰기'가 탭 바로 아래에 보임 |
| R-4 | 고침(알림함만) | 비로그인 알림함 빈 화면에 kit 버튼 '로그인'(다른 화면에 있는 라벨). 누르면 다른 곳과 같은 로그인 안내 길. 차단 목록 · 내 활동은 범위 밖이라 그대로 |
| R-5 | 남김 | UI 논의 — 대회 카드가 피드와 글 상세에 같이 쓰여 두 줄 허용은 두 화면 카드 높이가 바뀜. 이름 2줄 / 장소 아랫줄 중 디자인 결정 필요 |
| R-6 | 고침(피드 · 검색 · 알림함 쪽) | 보이는 크기는 두고 누르는 자리만 넓힘 — 카드 ⋮ 44x44, 카테고리 탭 칩 높이 44, 피드 '더보기' 높이 44, 검색 지우기 × · 최근 검색 × 높이 44, '앱으로 보기' 높이 44, 알림함 뒤로가기 · '모두 읽음' · '이 대회 알림 받지 않기' 높이 44 |
