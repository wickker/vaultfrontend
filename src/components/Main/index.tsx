import { Show } from '@clerk/react'
import { KeysRequired } from '../commons'
import Dashboard from './Dashboard'
import Login from './Login'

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
