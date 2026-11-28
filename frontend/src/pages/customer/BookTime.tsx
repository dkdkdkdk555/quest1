import { PagePlaceholder } from '../../components/PagePlaceholder'

export default function BookTime() {
  return (
    <PagePlaceholder
      title="직원·날짜·시간 선택"
      route="/s/:slug/book"
      milestone="M3-8"
      description="직원(또는 상관없음), 날짜, 가능한 시작 시각을 고른다"
    />
  )
}
