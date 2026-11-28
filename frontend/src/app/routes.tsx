import { Navigate, type RouteObject } from 'react-router'
import { CustomerLayout, OwnerLayout } from './layouts'
import NotFound from '../pages/NotFound'
import ShopHome from '../pages/customer/ShopHome'
import BookTime from '../pages/customer/BookTime'
import Verify from '../pages/customer/Verify'
import Complete from '../pages/customer/Complete'
import ReservationView from '../pages/customer/ReservationView'
import ReservationChange from '../pages/customer/ReservationChange'
import Login from '../pages/owner/Login'
import Signup from '../pages/owner/Signup'
import Calendar from '../pages/owner/Calendar'
import ReservationDetail from '../pages/owner/ReservationDetail'
import ReservationNew from '../pages/owner/ReservationNew'
import Approvals from '../pages/owner/Approvals'
import ShopSettings from '../pages/owner/settings/ShopSettings'
import PolicySettings from '../pages/owner/settings/PolicySettings'
import StaffSettings from '../pages/owner/settings/StaffSettings'
import ServiceSettings from '../pages/owner/settings/ServiceSettings'

/** PRD 3장 "화면별 경로" 그대로의 클라이언트 라우트 */
export const routes: RouteObject[] = [
  {
    // 손님: 예약 링크(/s/*)와 예약 접근 토큰 링크(/r/*). 로그인 없음
    element: <CustomerLayout />,
    children: [
      { path: '/s/:slug', element: <ShopHome /> },
      { path: '/s/:slug/book', element: <BookTime /> },
      { path: '/s/:slug/book/verify', element: <Verify /> },
      { path: '/r/:accessToken', element: <ReservationView /> },
      { path: '/r/:accessToken/complete', element: <Complete /> },
      { path: '/r/:accessToken/change', element: <ReservationChange /> },
    ],
  },
  { path: '/owner/login', element: <Login /> },
  { path: '/owner/signup', element: <Signup /> },
  {
    // 사장님: 로그인 필요 (M2-7에서 인증 가드)
    path: '/owner',
    element: <OwnerLayout />,
    children: [
      { index: true, element: <Navigate to="/owner/calendar" replace /> },
      { path: 'calendar', element: <Calendar /> },
      { path: 'reservations/new', element: <ReservationNew /> },
      { path: 'reservations/:id', element: <ReservationDetail /> },
      { path: 'approvals', element: <Approvals /> },
      { path: 'settings/shop', element: <ShopSettings /> },
      { path: 'settings/policy', element: <PolicySettings /> },
      { path: 'settings/staff', element: <StaffSettings /> },
      { path: 'settings/services', element: <ServiceSettings /> },
    ],
  },
  { path: '*', element: <NotFound /> },
]
