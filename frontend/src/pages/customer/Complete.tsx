import { PagePlaceholder } from '../../components/PagePlaceholder'

export default function Complete() {
  return (
    <PagePlaceholder
      title="예약 완료"
      route="/r/:accessToken/complete"
      milestone="M4-12"
      description="확정·입금 대기·승인 대기 결과와 다음 행동을 안내한다"
    />
  )
}
