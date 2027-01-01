import { useState } from 'react'
import { QueryClient, useQueryClient } from '@tanstack/react-query'
import { useLocation, useNavigate } from 'react-router'
import { z } from 'zod'
import {
  ModalLocationState,
  ModalLocationStateSchema,
  Path,
} from '@/@types/commons'
import { RelativeRoute, Route } from '@/utils/constants/enums'

const HOME: Path = { pathname: Route.DASHBOARD, search: '', hash: '' }

export const previousLocationOf = (state: unknown): Path | undefined =>
  ModalLocationStateSchema.safeParse(state).data?.previousLocation

export const useOpenModal = <M>() => {
  const navigate = useNavigate()
  const { pathname, search, hash } = useLocation()

  return (modal: M) => {
    void navigate(RelativeRoute.MODAL, {
      state: {
        previousLocation: { pathname, search, hash },
        modal,
      } satisfies ModalLocationState,
    })
  }
}

// The target is resolved once, when the modal opens. A later cache update,
// such as the modal's own delete, must not swap or empty the form's row.
export const useModalTarget = <M, T>(
  schema: z.ZodType<M>,
  resolve: (modal: M, queryClient: QueryClient) => T | undefined
) => {
  const location = useLocation()
  const queryClient = useQueryClient()
  const [modalSnapshot] = useState(() => {
    const parsed = ModalLocationStateSchema.safeParse(location.state)
    const modal = schema.safeParse(parsed.data?.modal)
    return {
      previousLocation: parsed.data?.previousLocation ?? HOME,
      target: modal.success ? resolve(modal.data, queryClient) : undefined,
    }
  })

  return modalSnapshot
}
