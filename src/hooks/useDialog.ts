import { RefObject, useEffect } from 'react'
import { useIsPresent } from 'motion/react'
import useLatest from './useLatest'

const FOCUSABLE =
  'a[href], button:not([disabled]), input:not([disabled]), select:not([disabled]), textarea:not([disabled]), [tabindex]:not([tabindex="-1"])'

const focusablesIn = (el: HTMLElement) =>
  Array.from(el.querySelectorAll<HTMLElement>(FOCUSABLE)).filter(
    (e) => e.getClientRects().length > 0
  )

// A button that is disabled while its list reloads, such as the + that opened a
// dialog, takes focus once it is enabled again, unless focus has gone elsewhere.
const restoreFocus = (opener: Element | null) => {
  if (!(opener instanceof HTMLElement) || !opener.isConnected) return
  if (!opener.matches(':disabled')) {
    opener.focus()
    return
  }
  const observer = new MutationObserver(() => {
    if (opener.matches(':disabled')) return
    observer.disconnect()
    if (document.activeElement === document.body) opener.focus()
  })
  observer.observe(opener, { attributes: true, attributeFilter: ['disabled'] })
  setTimeout(() => observer.disconnect(), 5000)
}

// Open dialogs, oldest first. Only the newest reacts to the keyboard, so Escape
// in a menu opened from a modal closes the menu and leaves the modal.
const openDialogs: Array<HTMLElement> = []

// Makes `ref` behave as a modal dialog while it is mounted and present:
// focus moves in, Tab stays inside, Escape calls `onClose`, and focus goes back
// to whatever held it before when the dialog leaves.
const useDialog = (ref: RefObject<HTMLElement>, onClose: () => void) => {
  const latestOnClose = useLatest(onClose)
  const isPresent = useIsPresent()

  useEffect(() => {
    const dialog = ref.current
    if (!isPresent || !dialog) return

    const opener = document.activeElement
    openDialogs.push(dialog)
    if (!dialog.contains(document.activeElement))
      (focusablesIn(dialog)[0] ?? dialog).focus()

    const handleKeyDown = (e: KeyboardEvent) => {
      if (e.defaultPrevented || e.isComposing) return
      if (openDialogs[openDialogs.length - 1] !== dialog) return

      if (e.key === 'Escape') {
        e.preventDefault()
        latestOnClose.current()
        return
      }
      if (e.key !== 'Tab') return

      const items = focusablesIn(dialog)
      const first = items[0]
      const last = items[items.length - 1]
      const active = document.activeElement
      if (!first || !last) {
        e.preventDefault()
        dialog.focus()
      } else if (e.shiftKey && (active === first || active === dialog)) {
        e.preventDefault()
        last.focus()
      } else if (!e.shiftKey && active === last) {
        e.preventDefault()
        first.focus()
      } else if (!dialog.contains(active)) {
        e.preventDefault()
        first.focus()
      }
    }
    document.addEventListener('keydown', handleKeyDown)

    return () => {
      document.removeEventListener('keydown', handleKeyDown)
      openDialogs.splice(openDialogs.indexOf(dialog), 1)
      restoreFocus(opener)
    }
  }, [isPresent, ref, latestOnClose])
}

export default useDialog
