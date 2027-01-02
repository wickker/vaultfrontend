import { BiHomeAlt } from 'react-icons/bi'
import { FaRegUser } from 'react-icons/fa'
import { useLocation, useNavigate } from 'react-router'
import IconButton from '@/components/commons/IconButton'
import { Route } from '@/utils/constants/enums'
import { mc } from '@/utils/functions/commons'

const routes = [
  {
    path: Route.DASHBOARD,
    label: 'Home',
    icon: <BiHomeAlt className='h-6 w-6' />,
  },
  {
    path: Route.PROFILE,
    label: 'Profile',
    icon: <FaRegUser className='h-5 w-5' />,
  },
]

const FooterNavigation = () => {
  const location = useLocation()
  const navigate = useNavigate()

  return (
    <nav
      aria-label='Main'
      className='flex h-[52px] items-center justify-around p-4 text-slate-400'
    >
      {routes.map((route) => {
        const isSelected = location.pathname === route.path

        return (
          <IconButton
            label={route.label}
            aria-current={isSelected ? 'page' : undefined}
            className={mc(isSelected && 'text-app-default')}
            onClick={() => void navigate(route.path)}
            key={route.path}
          >
            {route.icon}
          </IconButton>
        )
      })}
    </nav>
  )
}

export default FooterNavigation
