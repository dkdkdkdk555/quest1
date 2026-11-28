/**
 * API 호출 래퍼.
 * - 같은 도메인의 /api 로 요청하고 쿠키(사장님 세션)를 함께 보낸다.
 * - 변경 요청에는 CSRF 토큰(쿠키 XSRF-TOKEN → 헤더 X-XSRF-TOKEN)을 붙인다. 발급은 M2.
 * - 2xx가 아니면 서버 공통 오류 형식 { code, message, details } 을 ApiError로 던진다 (PRD 5장).
 */

export type ErrorBody = {
  code: string
  message: string
  details?: unknown
}

export class ApiError extends Error {
  readonly status: number
  readonly code: string
  readonly details?: unknown

  constructor(status: number, body: ErrorBody) {
    super(body.message)
    this.name = 'ApiError'
    this.status = status
    this.code = body.code
    this.details = body.details
  }

  /** 4xx는 다시 보내도 결과가 같으므로 재시도하지 않는다 */
  get isClientError(): boolean {
    return this.status >= 400 && this.status < 500
  }
}

/** 네트워크 끊김 등으로 응답을 받지 못했을 때 */
export const NETWORK_ERROR = 'NETWORK_ERROR'

const SAFE_METHODS = new Set(['GET', 'HEAD', 'OPTIONS'])

export function readCookie(name: string): string | undefined {
  return document.cookie
    .split('; ')
    .find((part) => part.startsWith(`${name}=`))
    ?.slice(name.length + 1)
}

export type ApiRequestInit = Omit<RequestInit, 'body'> & { body?: unknown }

export async function apiFetch<T>(path: string, init: ApiRequestInit = {}): Promise<T> {
  const method = (init.method ?? 'GET').toUpperCase()
  const headers = new Headers(init.headers)
  headers.set('Accept', 'application/json')

  let body: BodyInit | undefined
  if (init.body !== undefined) {
    headers.set('Content-Type', 'application/json')
    body = JSON.stringify(init.body)
  }
  if (!SAFE_METHODS.has(method)) {
    const csrf = readCookie('XSRF-TOKEN')
    if (csrf) headers.set('X-XSRF-TOKEN', decodeURIComponent(csrf))
  }

  let response: Response
  try {
    response = await fetch(path, { ...init, method, headers, body, credentials: 'include' })
  } catch {
    throw new ApiError(0, { code: NETWORK_ERROR, message: '네트워크 연결을 확인해 주세요.' })
  }

  if (!response.ok) {
    throw new ApiError(response.status, await parseErrorBody(response))
  }
  if (response.status === 204) {
    return undefined as T
  }
  const text = await response.text()
  return (text ? JSON.parse(text) : undefined) as T
}

async function parseErrorBody(response: Response): Promise<ErrorBody> {
  try {
    const data = (await response.json()) as Partial<ErrorBody>
    if (typeof data.code === 'string' && typeof data.message === 'string') {
      return { code: data.code, message: data.message, details: data.details }
    }
  } catch {
    // JSON이 아닌 응답 (프록시 오류 페이지 등)
  }
  return {
    code: response.status >= 500 ? 'INTERNAL_ERROR' : 'UNKNOWN_ERROR',
    message: '요청을 처리하지 못했습니다. 잠시 후 다시 시도해 주세요.',
  }
}
