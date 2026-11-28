import { NavLink, Outlet } from 'react-router'

/** 손님 화면 레이아웃: 카카오톡·인스타그램 인앱 브라우저 기준의 좁은 단일 열 */
export function CustomerLayout() {
  return (
    <main className="customer-layout">
      <Outlet />
    </main>
  )
}

/** 사장님 화면 레이아웃. 로그인 확인(인증 가드)은 M2-7에서 붙인다 */
export function OwnerLayout() {
  return (
    <div className="owner-layout">
      <nav aria-label="사장님 메뉴">
        <NavLink to="/owner/calendar">캘린더</NavLink>
        <NavLink to="/owner/approvals">승인 대기</NavLink>
        <NavLink to="/owner/reservations/new">예약 등록</NavLink>
        <NavLink to="/owner/settings/shop">설정</NavLink>
      </nav>
      <main>
        <Outlet />
      </main>
    </div>
  )
}
