import { QueryClient } from '@tanstack/react-query'
import { ApiError } from '../api/client'

/**
 * 4xx는 다시 보내도 결과가 같으므로 재시도하지 않고, 5xx·네트워크 오류만 1회 재시도한다.
 * 409 SLOT_TAKEN 등은 화면에서 직접 처리한다 (예: 가능 시간 재조회).
 */
export function createQueryClient(): QueryClient {
  return new QueryClient({
    defaultOptions: {
      queries: {
        retry: (failureCount, error) =>
          error instanceof ApiError && error.isClientError ? false : failureCount < 1,
        refetchOnWindowFocus: true,
      },
      mutations: {
        retry: false,
      },
    },
  })
}
