import { afterEach, describe, expect, it, vi } from 'vitest'
import { ApiError, NETWORK_ERROR, apiFetch } from './client'

function mockFetch(response: Response | Error) {
  const fn = vi.fn<typeof fetch>(() =>
    response instanceof Error ? Promise.reject(response) : Promise.resolve(response),
  )
  vi.stubGlobal('fetch', fn)
  return fn
}

function json(status: number, body: unknown) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json' },
  })
}

afterEach(() => {
  vi.unstubAllGlobals()
  document.cookie = 'XSRF-TOKEN=; expires=Thu, 01 Jan 1970 00:00:00 GMT'
})

describe('apiFetch', () => {
  it('성공 응답의 JSON을 돌려주고 쿠키를 함께 보낸다', async () => {
    const fetchFn = mockFetch(json(200, { status: 'UP' }))

    await expect(apiFetch('/api/actuator/health')).resolves.toEqual({ status: 'UP' })
    expect(fetchFn).toHaveBeenCalledWith(
      '/api/actuator/health',
      expect.objectContaining({ credentials: 'include', method: 'GET' }),
    )
  })

  it('공통 오류 형식을 ApiError로 바꾼다', async () => {
    mockFetch(json(409, { code: 'SLOT_TAKEN', message: '이미 예약된 시간', details: [1] }))

    const error = await apiFetch('/api/x').catch((e: unknown) => e)

    expect(error).toBeInstanceOf(ApiError)
    expect(error).toMatchObject({ status: 409, code: 'SLOT_TAKEN', message: '이미 예약된 시간' })
    expect((error as ApiError).details).toEqual([1])
    expect((error as ApiError).isClientError).toBe(true)
  })

  it('JSON이 아닌 오류 응답도 ApiError로 바꾼다', async () => {
    mockFetch(new Response('<html>Bad Gateway</html>', { status: 502 }))

    await expect(apiFetch('/api/x')).rejects.toMatchObject({ status: 502, code: 'INTERNAL_ERROR' })
  })

  it('네트워크 오류는 status 0 NETWORK_ERROR다', async () => {
    mockFetch(new TypeError('Failed to fetch'))

    await expect(apiFetch('/api/x')).rejects.toMatchObject({ status: 0, code: NETWORK_ERROR })
  })

  it('변경 요청에는 CSRF 헤더와 JSON 본문을 붙인다', async () => {
    document.cookie = 'XSRF-TOKEN=abc%3D123'
    const fetchFn = mockFetch(new Response(null, { status: 204 }))

    await apiFetch('/api/owner/x', { method: 'POST', body: { a: 1 } })

    const init = fetchFn.mock.calls[0][1]!
    const headers = init.headers as Headers
    expect(headers.get('X-XSRF-TOKEN')).toBe('abc=123')
    expect(headers.get('Content-Type')).toBe('application/json')
    expect(init.body).toBe('{"a":1}')
  })

  it('조회 요청에는 CSRF 헤더를 붙이지 않는다', async () => {
    document.cookie = 'XSRF-TOKEN=abc'
    const fetchFn = mockFetch(json(200, {}))

    await apiFetch('/api/x')

    const headers = fetchFn.mock.calls[0][1]!.headers as Headers
    expect(headers.has('X-XSRF-TOKEN')).toBe(false)
  })
})
