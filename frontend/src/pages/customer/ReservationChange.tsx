import { PagePlaceholder } from '../../components/PagePlaceholder'

export default function ReservationChange() {
  return (
    <PagePlaceholder
      title="예약 변경"
      route="/r/:accessToken/change"
      milestone="M5-9"
      description="같은 시술로 새 시간·직원을 고른다 (변경 마감 전만)"
    />
  )
}
