import { Location } from 'react-router'

export type AppLocation<T = undefined> = {
  props: T
  previousLocation?: Location
  notice?: 'keys-exist'
}

export type AppError = {
  message: string
}

export type OptionItem<T = string> = {
  text: JSX.Element | string
  value: T
}

declare module '@tanstack/react-query' {
  interface Register {
    mutationMeta: { silentStatuses?: Array<number> }
  }
}
