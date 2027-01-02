import { RefObject, useEffect, useEffectEvent } from 'react'
import { useIsPresent } from 'motion/react'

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

const useDialog = (ref: RefObject<HTMLElement | null>, onClose: () => void) => {
  const onEscape = useEffectEvent(onClose)
  const isPresent = useIsPresent()

  useEffect(() => {
    const dialog = ref.current
    if (!isPresent || !dialog) return

    const opener = document.activeElement
    openDialogs.push(dialog)
    if (!dialog.contains(document.activeElement))
      (
        dialog.querySelector<HTMLElement>('[data-autofocus]') ??
        focusablesIn(dialog)[0] ??
        dialog
      ).focus()

    const handleKeyDown = (e: KeyboardEvent) => {
      if (e.defaultPrevented || e.isComposing) return
      if (openDialogs[openDialogs.length - 1] !== dialog) return

      if (e.key === 'Escape') {
        e.preventDefault()
        onEscape()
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
      // Whoever closed the dialog may already have put focus where it belongs.
      const active = document.activeElement
      if (active === document.body || dialog.contains(active))
        restoreFocus(opener)
    }
  }, [isPresent, ref])
}

export default useDialog
