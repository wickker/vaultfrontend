import { ClerkOfflineError } from '@clerk/react/errors'
import axios, { InternalAxiosRequestConfig } from 'axios'
import { beforeEach, expect, it } from 'vitest'

const sent: InternalAxiosRequestConfig[] = []
axios.defaults.adapter = (config) => {
  sent.push(config)
  return Promise.resolve({
    data: null,
    status: 204,
    statusText: 'No Content',
    headers: {},
    config,
  })
}
const { default: vaultApi, installTokenInterceptor } = await import(
  '@/services'
)

beforeEach(() => {
  sent.length = 0
})

it('sends the token it reads as the request goes out', async () => {
  let token = 'first'
  const uninstall = installTokenInterceptor(() => Promise.resolve(token))
  token = 'second'
  await vaultApi.deleteItem(1)
  uninstall()

  expect(sent.map((c) => c.headers.get('Authorization'))).toEqual([
    'Bearer second',
  ])
})

it('sends nothing when Clerk is offline and has no token', async () => {
  const offline = new ClerkOfflineError('offline')
  const uninstall = installTokenInterceptor(() => Promise.reject(offline))
  await expect(vaultApi.deleteItem(1)).rejects.toBe(offline)
  uninstall()

  expect(sent).toEqual([])
})
