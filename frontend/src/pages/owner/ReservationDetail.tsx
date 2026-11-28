import { PagePlaceholder } from '../../components/PagePlaceholder'

export default function ReservationDetail() {
  return (
    <PagePlaceholder
      title="예약 상세"
      route="/owner/reservations/:id"
      milestone="M6-6"
      description="입금 확인, 방문·노쇼·취소 처리, 시간·직원 변경을 한다"
    />
  )
}
