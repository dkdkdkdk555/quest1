import { Link } from 'react-router'

export default function NotFound() {
  return (
    <section className="placeholder">
      <h1>페이지를 찾을 수 없습니다</h1>
      <p>예약 링크를 다시 확인해 주세요.</p>
      <Link to="/owner/login">사장님 로그인</Link>
    </section>
  )
}
