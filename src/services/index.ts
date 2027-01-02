import axios from 'axios'
import {
  WireCategoriesSchema,
  WireCategoryRequest,
  WireCategorySchema,
} from '@/@types/categories'
import {
  WireItemRequest,
  WireItemSchema,
  WireItemsSchema,
} from '@/@types/items'
import {
  CreateKeysRequest,
  KeyBundleSchema,
  SetKeyVerifierRequest,
  UpdatePasswordRequest,
} from '@/@types/keys'
import {
  WireCreateRecordRequest,
  WireRecordRequest,
  WireRecordSchema,
  WireRecordsByItemSchema,
} from '@/@types/records'
import {
  WireRecordTypeRequest,
  WireRecordTypeSchema,
  WireRecordTypesSchema,
} from '@/@types/recordTypes'
import Config from '@/configs'
import { parse } from '@/services/parse'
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

const getCategories = async () =>
  parse(WireCategoriesSchema, (await vaultApi.get('/categories')).data)

const getItems = async (orderBy: GetItemsOrderBy) =>
  parse(
    WireItemsSchema,
    (await vaultApi.get('/items', { params: { order_by: orderBy } })).data
  )

const getKeys = async () => {
  try {
    return parse(KeyBundleSchema, (await vaultApi.get('/keys')).data)
  } catch (err) {
    if (axios.isAxiosError(err) && err.response?.status === 404) return null
    throw err
  }
}

const getRecordsByItem = async (itemId: number) =>
  parse(
    WireRecordsByItemSchema,
    (await vaultApi.get('/records', { params: { itemId } })).data
  )

const getRecordTypes = async () =>
  parse(WireRecordTypesSchema, (await vaultApi.get('/record-types')).data)

const createCategory = async (request: WireCategoryRequest) =>
  parse(WireCategorySchema, (await vaultApi.post('/categories', request)).data)

const createItem = async (request: WireItemRequest) =>
  parse(WireItemSchema, (await vaultApi.post('/items', request)).data)

const createKeys = async (request: CreateKeysRequest) =>
  parse(KeyBundleSchema, (await vaultApi.post('/keys', request)).data)

const createRecord = async (request: WireCreateRecordRequest) =>
  parse(WireRecordSchema, (await vaultApi.post('/records', request)).data)

const createRecordType = async (request: WireRecordTypeRequest) =>
  parse(
    WireRecordTypeSchema,
    (await vaultApi.post('/record-types', request)).data
  )

const updatePassword = async (request: UpdatePasswordRequest) =>
  parse(KeyBundleSchema, (await vaultApi.put('/keys/password', request)).data)

const setKeyVerifier = async (request: SetKeyVerifierRequest) => {
  await vaultApi.put('/keys/verifier', request)
}

const updateCategory = async (request: WireCategoryRequest & { id: number }) =>
  parse(
    WireCategorySchema,
    (
      await vaultApi.put(`/categories/${request.id}`, {
        name: request.name,
        color: request.color,
        enc_version: request.enc_version,
      })
    ).data
  )

const updateItem = async (request: WireItemRequest & { id: number }) =>
  parse(
    WireItemSchema,
    (
      await vaultApi.put(`/items/${request.id}`, {
        name: request.name,
        category_id: request.category_id,
        enc_version: request.enc_version,
      })
    ).data
  )

const updateRecord = async (request: WireRecordRequest & { id: number }) =>
  parse(
    WireRecordSchema,
    (
      await vaultApi.put(`/records/${request.id}`, {
        name: request.name,
        value: request.value,
        enc_version: request.enc_version,
        record_type_id: request.record_type_id,
      })
    ).data
  )

const updateRecordType = async (
  request: WireRecordTypeRequest & { id: number }
) =>
  parse(
    WireRecordTypeSchema,
    (
      await vaultApi.put(`/record-types/${request.id}`, {
        name: request.name,
        is_hidden: request.is_hidden,
        enc_version: request.enc_version,
      })
    ).data
  )

const deleteRecordType = async (id: number) => {
  await vaultApi.delete(`/record-types/${id}`)
}

const deleteCategory = async (id: number) => {
  await vaultApi.delete(`/categories/${id}`)
}

const deleteItem = async (id: number) => {
  await vaultApi.delete(`/items/${id}`)
}

const deleteRecord = async (id: number) => {
  await vaultApi.delete(`/records/${id}`)
}

export default {
  createCategory,
  createItem,
  createKeys,
  createRecord,
  createRecordType,
  deleteCategory,
  deleteItem,
  deleteRecord,
  deleteRecordType,
  getCategories,
  getItems,
  getKeys,
  getRecordTypes,
  getRecordsByItem,
  setKeyVerifier,
  updateCategory,
  updateItem,
  updatePassword,
  updateRecord,
  updateRecordType,
}
