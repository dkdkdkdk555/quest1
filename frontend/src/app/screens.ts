/** PRD 3장 화면별 경로. 라우트 테스트가 모든 경로가 열리는지 확인하는 데 쓴다 */
export const SCREENS = [
  {
    title: '매장 첫 화면·시술 목록',
    route: '/s/:slug',
  },
  {
    title: '직원·날짜·시간 선택',
    route: '/s/:slug/book',
  },
  {
    title: '연락처 입력·인증',
    route: '/s/:slug/book/verify',
  },
  {
    title: '예약 완료',
    route: '/r/:accessToken/complete',
  },
  {
    title: '예약 확인·취소',
    route: '/r/:accessToken',
  },
  {
    title: '예약 변경',
    route: '/r/:accessToken/change',
  },
  {
    title: '사장님 로그인',
    route: '/owner/login',
  },
  {
    title: '매장 가입',
    route: '/owner/signup',
  },
  {
    title: '오늘·주간 캘린더',
    route: '/owner/calendar',
  },
  {
    title: '예약 상세',
    route: '/owner/reservations/:id',
  },
  {
    title: '수동 예약 등록',
    route: '/owner/reservations/new',
  },
  {
    title: '승인 대기 목록',
    route: '/owner/approvals',
  },
  {
    title: '매장·영업시간·휴무 설정',
    route: '/owner/settings/shop',
  },
  {
    title: '예약 정책 설정',
    route: '/owner/settings/policy',
  },
  {
    title: '직원·근무시간 설정',
    route: '/owner/settings/staff',
  },
  {
    title: '시술 설정',
    route: '/owner/settings/services',
  },
] as const
