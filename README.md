# 소규모 매장 예약 서비스

직원 1~5명 매장(미용실·네일숍·필라테스)의 **중복 예약 방지**와 **노쇼 방지**를 위한 예약 서비스 1차 버전.

| 문서 | 내용 |
|---|---|
| [`docs/PRD.md`](docs/PRD.md) | 기획·설계 (문제 정의, 범위, 흐름, API, 설계 질문, 지표, 기술 스택, 아키텍처) |
| [`docs/db_schema.sql`](docs/db_schema.sql) | DB 스키마 원본 (한국어 COMMENT 포함) |
| [`docs/ERD.html`](docs/ERD.html) | 스키마 검수용 ERD (브라우저로 열기) |
| [`.claude/PLAN.md`](.claude/PLAN.md) · [`.claude/STATUS.md`](.claude/STATUS.md) | 개발 계획과 진행 상태 |

## 구조

```
backend/    Spring Boot 3.5 · Java 21 · Gradle — REST API (모듈형 모놀리스)
frontend/   React · TypeScript · Vite — 손님·사장님 모바일 웹 SPA
infra/      로컬 개발용 docker-compose (PostgreSQL 16)
docs/       PRD, DB 스키마, ERD
```

## 사전 요구사항

- Java 21
- Node.js 22 이상
- Docker (로컬 DB와 Testcontainers 테스트에 필요)

## 로컬 실행

```bash
# 1. DB (PostgreSQL 16, localhost:5432, DB·계정·비밀번호 모두 shopbooking)
docker compose -f infra/docker-compose.yml up -d

# 2. 백엔드 (http://localhost:8080)
cd backend
./gradlew bootRun --args='--spring.profiles.active=local'

# 3. 프론트엔드 (http://localhost:5173, /api 요청은 8080으로 프록시)
cd frontend
npm install
npm run dev
```

동작 확인: 브라우저에서 <http://localhost:5173/api/actuator/health> → `{"status":"UP"}`

## 테스트

```bash
cd backend && ./gradlew test          # 단위 + Testcontainers(PostgreSQL 16) 통합 테스트, Docker 필요
cd frontend && npm run lint && npm test && npm run build
```

GitHub Actions(`.github/workflows/ci.yml`)가 푸시·PR마다 같은 검사를 실행한다.

## 설정 값

| 환경 변수 | 용도 | 비고 |
|---|---|---|
| `SPRING_PROFILES_ACTIVE` | `local` / `test` / `prod` | |
| `DB_URL`, `DB_USERNAME`, `DB_PASSWORD` | prod DB 접속 | local은 `application-local.yml` 기본값 사용 |
| `APP_TOKEN_ACTIVE_VERSION` | 예약·링크 토큰 암호화에 쓸 키 버전 (예: `v1`) | PLAN P12·S15 |
| `APP_TOKEN_KEYS_<버전>` | 버전별 AES-256 키 (base64, 32바이트). 예: `APP_TOKEN_KEYS_V1` | prod는 비밀 관리자에서 주입. **저장소에 커밋 금지**. 키 생성: `openssl rand -base64 32` |
