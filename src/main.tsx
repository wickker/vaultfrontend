import { StrictMode } from 'react'
import { createRoot } from 'react-dom/client'
import { registerSW } from 'virtual:pwa-register'
import App from './App.tsx'
import './index.css'
import Config from './configs/index.ts'
import ToastProvider from './contexts/useToastContext'
import {
  browserUpdateEnv,
  createUpdateScheduler,
  parseUpdateCheckSeconds,
} from './utils/functions/pwaUpdate'

if (!Config.VITE_CLERK_PUBLISHABLE_KEY) {
  throw new Error('Missing Clerk publishable key')
}

const updates = createUpdateScheduler(
  () => void updateSW(true),
  parseUpdateCheckSeconds(Config.VITE_UPDATE_CHECK_SECONDS),
  browserUpdateEnv()
)
const updateSW = registerSW({
  immediate: true,
  onNeedRefresh: updates.onNeedRefresh,
  onRegisteredSW: (_url, registration) =>
    registration && updates.onRegistered(registration),
})

createRoot(document.getElementById('root')!).render(
  <StrictMode>
    <ToastProvider>
      <App />
    </ToastProvider>
  </StrictMode>
)
