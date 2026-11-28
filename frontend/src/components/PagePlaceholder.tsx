type Props = {
  title: string
  route: string
  milestone: string
  description: string
}

/** 화면 골격 (M0-6). 각 화면은 표시된 단계에서 구현한다 */
export function PagePlaceholder({ title, route, milestone, description }: Props) {
  return (
    <section className="placeholder">
      <h1>{title}</h1>
      <p>{description}</p>
      <dl>
        <dt>경로</dt>
        <dd>
          <code>{route}</code>
        </dd>
        <dt>구현 단계</dt>
        <dd>{milestone}</dd>
      </dl>
    </section>
  )
}
