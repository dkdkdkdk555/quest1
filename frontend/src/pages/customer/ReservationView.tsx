import { PagePlaceholder } from '../../components/PagePlaceholder'

export default function ReservationView() {
  return (
    <PagePlaceholder
      title="예약 확인·취소"
      route="/r/:accessToken"
      milestone="M5-8"
      description="알림 메시지 링크의 도착지. 상태와 취소·변경 마감 시각을 보고 취소한다"
    />
  )
}
