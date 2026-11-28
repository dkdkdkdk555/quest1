import { PagePlaceholder } from '../../components/PagePlaceholder'

export default function Verify() {
  return (
    <PagePlaceholder
      title="연락처 입력·인증"
      route="/s/:slug/book/verify"
      milestone="M4-10"
      description="이름·휴대폰 입력과 인증번호 확인 후 예약을 요청한다"
    />
  )
}
