import { SignedOut, SignedIn } from '@clerk/clerk-react'
import { KeysRequired } from '../commons'
import Dashboard from './Dashboard'
import Login from './Login'

const Main = () => {
  return (
    <>
      <SignedOut>
        <Login />
      </SignedOut>
      <SignedIn>
        <KeysRequired>
          <Dashboard />
        </KeysRequired>
      </SignedIn>
    </>
  )
}

export default Main
