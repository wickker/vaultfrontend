import { StrictMode } from 'react'
import { createRoot } from 'react-dom/client'
import { MotionConfig } from 'motion/react'
import { registerSW } from 'virtual:pwa-register'
import App from './App.tsx'
import './index.css'
import Config from './configs/index.ts'
import ToastProvider from './contexts/useToastContext'
import {
  browserUpdateEnv,
  createUpdateChecker,
  parseUpdateCheckSeconds,
} from './utils/functions/pwaUpdate'

const updates = createUpdateChecker(
  parseUpdateCheckSeconds(Config.VITE_UPDATE_CHECK_SECONDS),
  browserUpdateEnv()
)
registerSW({
  immediate: true,
  onRegisteredSW: (_url, registration) =>
    registration && updates.onRegistered(registration),
})

createRoot(document.getElementById('root')!).render(
  <StrictMode>
    <MotionConfig reducedMotion='user'>
      <ToastProvider>
        <App />
      </ToastProvider>
    </MotionConfig>
  </StrictMode>
)
