import { QueryClientProvider } from '@tanstack/react-query'
import { render, screen } from '@testing-library/react'
import { RouterProvider, createMemoryRouter } from 'react-router'
import { describe, expect, it } from 'vitest'
import { createQueryClient } from './queryClient'
import { routes } from './routes'
import { SCREENS } from './screens'

function renderAt(path: string) {
  const router = createMemoryRouter(routes, { initialEntries: [path] })
  render(
    <QueryClientProvider client={createQueryClient()}>
      <RouterProvider router={router} />
    </QueryClientProvider>,
  )
  return router
}

/** ':slug' 같은 경로 변수를 예시 값으로 채운다 */
function samplePath(route: string) {
  return route
    .replace(':slug', 'hair-studio')
    .replace(':accessToken', 'tok123')
    .replace(':id', '42')
}

describe('라우트', () => {
  it.each(SCREENS.map((s) => [s.title, s.route] as const))(
    '%s (%s) 화면이 열린다',
    async (title, route) => {
      renderAt(samplePath(route))
      expect(await screen.findByRole('heading', { level: 1, name: title })).toBeInTheDocument()
    },
  )

  it('/owner 는 캘린더로 이동한다', async () => {
    const router = renderAt('/owner')
    expect(await screen.findByRole('heading', { name: '오늘·주간 캘린더' })).toBeInTheDocument()
    expect(router.state.location.pathname).toBe('/owner/calendar')
  })

  it('/owner/reservations/new 는 상세가 아니라 등록 화면이다', async () => {
    renderAt('/owner/reservations/new')
    expect(await screen.findByRole('heading', { name: '수동 예약 등록' })).toBeInTheDocument()
  })

  it('없는 경로는 안내 화면이다', async () => {
    renderAt('/nope')
    expect(
      await screen.findByRole('heading', { name: '페이지를 찾을 수 없습니다' }),
    ).toBeInTheDocument()
  })
})
