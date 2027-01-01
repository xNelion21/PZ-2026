import { fetchUtils, type DataProvider } from 'react-admin'
import simpleRestProvider from 'ra-data-simple-rest'

const baseUrl = import.meta.env.DEV
  ? '/api'
  : (import.meta.env.VITE_API_URL || '/api').replace(/\/+$/, '')

const rest = simpleRestProvider(baseUrl)

// Spring zwraca całą listę podróży, bez nagłówka Content-Range.
export const dataProvider: DataProvider = {
  ...rest,
  async getList(resource, params) {
    if (resource !== 'trips') return rest.getList(resource, params)

    const { json } = await fetchUtils.fetchJson(`${baseUrl}/trips`, { signal: params.signal })
    if (!Array.isArray(json)) throw new Error('Niepoprawny format listy podróży.')

    const { sort, pagination } = params
    if (sort) {
      const collator = new Intl.Collator('pl', { numeric: true })
      const direction = sort.order === 'ASC' ? 1 : -1
      json.sort((a, b) => direction * collator.compare(a[sort.field] ?? '', b[sort.field] ?? ''))
    }
    const total = json.length
    if (!pagination) return { data: json, total }
    const start = (pagination.page - 1) * pagination.perPage
    return { data: json.slice(start, start + pagination.perPage), total }
  },
}
