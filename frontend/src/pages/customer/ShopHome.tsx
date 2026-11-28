import { PagePlaceholder } from '../../components/PagePlaceholder'

export default function ShopHome() {
  return (
    <PagePlaceholder
      title="매장 첫 화면·시술 목록"
      route="/s/:slug"
      milestone="M3-7"
      description="예약 링크·QR의 도착지. 매장 정보를 보고 시술을 고른다"
    />
  )
}
