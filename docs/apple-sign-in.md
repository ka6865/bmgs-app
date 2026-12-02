# Apple 로그인 운영 메모

## 식별자 (비밀 아님)
- Team ID `5GWA9MF48H`, App ID(Bundle) `kr.bgms.app`, Services ID `kr.bgms.web`
- 인증 키 `BGMS Apple Auth` / Key ID `8NNJ8ZRNF6` (Sign In with Apple + APNs Production)
- Supabase 프로젝트 `kolwueoejdasoqyopkao` → Auth Providers → Apple: Client IDs `kr.bgms.web,kr.bgms.app`

## 비밀 보관
- `.p8` 원본: `~/.config/bgms/apple/AuthKey_8NNJ8ZRNF6.p8` (권한 600, 저장소 밖). Apple은 재다운로드를 허용하지 않으므로 비밀번호 관리자 등에 백업한다.
- 저장소 `.gitignore`에 `*.p8`가 있다. JWT는 파일로 남기지 않는다.

## 6개월 client secret 갱신
Supabase의 Apple "Secret Key (for OAuth)"는 Android/웹 OAuth 흐름에만 쓰인다. iOS 네이티브 로그인은 영향이 없지만 만료되면 Android Apple 로그인이 실패한다.

1. `node scripts/apple_client_secret.mjs | pbcopy` (만료일은 터미널에 출력됨)
2. Supabase Dashboard → Authentication → Sign In / Providers → Apple → Secret Key에 붙여넣고 Save
3. `printf '' | pbcopy`로 클립보드 비우기
4. 다음 만료일 2주 전으로 캘린더 알림 등록

현재 secret 만료: **2027-05-31** (2026-12-03 생성) → 2027-05-15 전후 갱신.

## 남은 일
- 서버 `pubg-map-app-local/app/api/auth/delete-account`는 Supabase 사용자만 삭제하고 Apple 토큰 해지(`https://appleid.apple.com/auth/revoke`)를 하지 않는다. App Store 심사 5.1.1(v) 대응으로 추가 필요.
