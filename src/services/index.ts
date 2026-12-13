import axios from 'axios'
import { WireCategory, WireCategoryRequest } from '@/@types/categories'
import { WireItem, WireItemRequest } from '@/@types/items'
import {
  CreateKeysRequest,
  KeyBundleSchema,
  SetKeyVerifierRequest,
  StoredKeyBundle,
  UpdatePasswordRequest,
} from '@/@types/keys'
import {
  WireCreateRecordRequest,
  WireRecord,
  WireRecordRequest,
  WireRecordsByItem,
} from '@/@types/records'
import Config from '@/configs'
import { GetItemsOrderBy } from '@/utils/constants/enums'

const vaultApi = axios.create({
  baseURL: `${Config.VITE_BE_BASE_URL}/protected`,
  headers: {
    'Content-Type': 'application/json',
  },
})

// Reads a fresh token as each request goes out, so a call made long after
// its component rendered never sends a stale one.
export const installTokenInterceptor = (
  getToken: () => Promise<string | null>
) => {
  const id = vaultApi.interceptors.request.use(async (config) => {
    const token = await getToken()
    if (token) config.headers.Authorization = `Bearer ${token}`
    return config
  })
  return () => vaultApi.interceptors.request.eject(id)
}

// GET
const getCategories = async (): Promise<Array<WireCategory>> =>
  vaultApi.get('/categories').then((res) => res.data)

const getItems = async (orderBy: GetItemsOrderBy): Promise<Array<WireItem>> =>
  vaultApi
    .get('/items', { params: { order_by: orderBy } })
    .then((res) => res.data)

const getKeys = async (): Promise<StoredKeyBundle | null> => {
  try {
    const res = await vaultApi.get('/keys')
    return KeyBundleSchema.parse(res.data)
  } catch (err) {
    if (axios.isAxiosError(err) && err.response?.status === 404) return null
    throw err
  }
}

const getRecordsByItem = async (itemId: number): Promise<WireRecordsByItem> =>
  vaultApi.get('/records', { params: { itemId } }).then((res) => res.data)

// POST
const createCategory = async (
  request: WireCategoryRequest
): Promise<WireCategory> =>
  vaultApi.post('/categories', request).then((res) => res.data)

const createItem = async (request: WireItemRequest): Promise<WireItem> =>
  vaultApi.post('/items', request).then((res) => res.data)

const createKeys = async (
  request: CreateKeysRequest
): Promise<StoredKeyBundle> =>
  vaultApi.post('/keys', request).then((res) => KeyBundleSchema.parse(res.data))

const createRecord = async (
  request: WireCreateRecordRequest
): Promise<WireRecord> =>
  vaultApi.post('/records', request).then((res) => res.data)

// PUT
const updatePassword = async (
  request: UpdatePasswordRequest
): Promise<StoredKeyBundle> =>
  vaultApi
    .put('/keys/password', request)
    .then((res) => KeyBundleSchema.parse(res.data))

const setKeyVerifier = async (
  request: SetKeyVerifierRequest
): Promise<void> => {
  await vaultApi.put('/keys/verifier', request)
}

const updateCategory = async (
  request: WireCategoryRequest & { id: number }
): Promise<WireCategory> =>
  vaultApi
    .put(`/categories/${request.id}`, {
      name: request.name,
      color: request.color,
      enc_version: request.enc_version,
    })
    .then((res) => res.data)

const updateItem = async (
  request: WireItemRequest & { id: number }
): Promise<WireItem> =>
  vaultApi
    .put(`/items/${request.id}`, {
      name: request.name,
      category_id: request.category_id,
      enc_version: request.enc_version,
    })
    .then((res) => res.data)

const updateRecord = async (
  request: WireRecordRequest & { id: number }
): Promise<WireRecord> =>
  vaultApi
    .put(`/records/${request.id}`, {
      name: request.name,
      value: request.value,
      enc_version: request.enc_version,
    })
    .then((res) => res.data)

// DELETE
const deleteCategory = async (id: number): Promise<null> =>
  vaultApi.delete(`/categories/${id}`).then((res) => res.data)

const deleteItem = async (id: number): Promise<null> =>
  vaultApi.delete(`/items/${id}`).then((res) => res.data)

const deleteRecord = async (id: number): Promise<null> =>
  vaultApi.delete(`/records/${id}`).then((res) => res.data)

export default {
  createCategory,
  createItem,
  createKeys,
  createRecord,
  deleteCategory,
  deleteItem,
  deleteRecord,
  getCategories,
  getItems,
  getKeys,
  getRecordsByItem,
  setKeyVerifier,
  updateCategory,
  updateItem,
  updatePassword,
  updateRecord,
}
