import { Show } from '@clerk/react'
import Dashboard from './Dashboard'
import Login from './Login'
import { KeysRequired } from '@/components/commons'

const Main = () => {
  return (
    <>
      <Show when='signed-out'>
        <Login />
      </Show>
      <Show when='signed-in'>
        <KeysRequired>
          <Dashboard />
        </KeysRequired>
      </Show>
    </>
  )
}

export default Main
