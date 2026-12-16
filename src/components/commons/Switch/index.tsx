type SwitchProps = {
  checked: boolean
  // What the switch turns on or off, such as "Numbers".
  label: string
  onChange: () => void
}

const Switch = ({ checked, label, onChange }: SwitchProps) => {
  return (
    <label className='contents'>
      <span className='sr-only'>{label}</span>
      <input
        type='checkbox'
        className='peer sr-only'
        checked={checked}
        onChange={onChange}
      />
      <div className="peer bg-app-default peer-checked:bg-app-default relative h-6 w-11 rounded-full opacity-20 peer-checked:opacity-100 peer-focus-visible:ring-2 peer-focus-visible:ring-slate-300 peer-focus-visible:ring-offset-2 peer-focus-visible:outline-none after:absolute after:start-[2px] after:top-[2px] after:h-5 after:w-5 after:rounded-full after:bg-white after:transition-all after:content-[''] peer-checked:after:translate-x-full" />
    </label>
  )
}

export default Switch
