import axios, { AxiosRequestConfig } from 'axios'
import { WireCategory, WireCategoryRequest } from '@/@types/categories'
import { WireItem, WireItemRequest } from '@/@types/items'
import {
  CreateKeysRequest,
  KeyBundleSchema,
  SetKeyVerifierRequest,
  StoredKeyBundle,
  UpdatePasswordRequest,
} from '@/@types/keys'
import { MigrationStatus, MigrationStatusSchema } from '@/@types/migration'
import {
  WireCreateRecordRequest,
  WireRecord,
  WireRecordRequest,
  WireRecordsByItem,
} from '@/@types/records'
import Config from '@/configs'

const vaultApi = axios.create({
  baseURL: `${Config.VITE_BE_BASE_URL}/protected`,
  headers: {
    'Content-Type': 'application/json',
  },
})

// GET
const getCategories =
  (config: Promise<AxiosRequestConfig>) =>
  async (): Promise<Array<WireCategory>> =>
    vaultApi.get('/categories', await config).then((res) => res.data)

const getItems =
  (config: Promise<AxiosRequestConfig>) => async (): Promise<Array<WireItem>> =>
    vaultApi.get('/items', await config).then((res) => res.data)

const getKeys =
  (config: Promise<AxiosRequestConfig>) =>
  async (): Promise<StoredKeyBundle | null> => {
    try {
      const res = await vaultApi.get('/keys', await config)
      return KeyBundleSchema.parse(res.data)
    } catch (err) {
      if (axios.isAxiosError(err) && err.response?.status === 404) return null
      throw err
    }
  }

const getMigrationStatus =
  (config: Promise<AxiosRequestConfig>) => async (): Promise<MigrationStatus> =>
    vaultApi
      .get('/migration/status', await config)
      .then((res) => MigrationStatusSchema.parse(res.data))

const getRecordsByItem =
  (config: Promise<AxiosRequestConfig>) =>
  async (): Promise<WireRecordsByItem> =>
    vaultApi.get('/records', await config).then((res) => res.data)

// POST
const createCategory =
  (config: Promise<AxiosRequestConfig>) =>
  async (request: WireCategoryRequest): Promise<WireCategory> =>
    vaultApi.post('/categories', request, await config).then((res) => res.data)

const createItem =
  (config: Promise<AxiosRequestConfig>) =>
  async (request: WireItemRequest): Promise<WireItem> =>
    vaultApi.post('/items', request, await config).then((res) => res.data)

const createKeys =
  (config: Promise<AxiosRequestConfig>) =>
  async (request: CreateKeysRequest): Promise<StoredKeyBundle> =>
    vaultApi
      .post('/keys', request, await config)
      .then((res) => KeyBundleSchema.parse(res.data))

const createRecord =
  (config: Promise<AxiosRequestConfig>) =>
  async (request: WireCreateRecordRequest): Promise<WireRecord> =>
    vaultApi.post('/records', request, await config).then((res) => res.data)

// PUT
const updatePassword =
  (config: Promise<AxiosRequestConfig>) =>
  async (request: UpdatePasswordRequest): Promise<StoredKeyBundle> =>
    vaultApi
      .put('/keys/password', request, await config)
      .then((res) => KeyBundleSchema.parse(res.data))

const setKeyVerifier =
  (config: Promise<AxiosRequestConfig>) =>
  async (request: SetKeyVerifierRequest): Promise<void> => {
    await vaultApi.put('/keys/verifier', request, await config)
  }

const updateCategory =
  (config: Promise<AxiosRequestConfig>) =>
  async (
    request: WireCategoryRequest & { id: number }
  ): Promise<WireCategory> =>
    vaultApi
      .put(
        `/categories/${request.id}`,
        {
          name: request.name,
          color: request.color,
          enc_version: request.enc_version,
        },
        await config
      )
      .then((res) => res.data)

const updateItem =
  (config: Promise<AxiosRequestConfig>) =>
  async (request: WireItemRequest & { id: number }): Promise<WireItem> =>
    vaultApi
      .put(
        `/items/${request.id}`,
        {
          name: request.name,
          category_id: request.category_id,
          enc_version: request.enc_version,
        },
        await config
      )
      .then((res) => res.data)

const updateRecord =
  (config: Promise<AxiosRequestConfig>) =>
  async (request: WireRecordRequest & { id: number }): Promise<WireRecord> =>
    vaultApi
      .put(
        `/records/${request.id}`,
        {
          name: request.name,
          value: request.value,
          enc_version: request.enc_version,
        },
        await config
      )
      .then((res) => res.data)

// DELETE
const deleteCategory =
  (config: Promise<AxiosRequestConfig>) =>
  async (id: number): Promise<null> =>
    vaultApi.delete(`/categories/${id}`, await config).then((res) => res.data)

const deleteItem =
  (config: Promise<AxiosRequestConfig>) =>
  async (id: number): Promise<null> =>
    vaultApi.delete(`/items/${id}`, await config).then((res) => res.data)

const deleteRecord =
  (config: Promise<AxiosRequestConfig>) =>
  async (id: number): Promise<null> =>
    vaultApi.delete(`/records/${id}`, await config).then((res) => res.data)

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
  getMigrationStatus,
  getRecordsByItem,
  setKeyVerifier,
  updateCategory,
  updateItem,
  updatePassword,
  updateRecord,
}
