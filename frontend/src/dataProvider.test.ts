import { afterEach, expect, it, vi } from 'vitest'
import { dataProvider } from './dataProvider'

afterEach(() => vi.unstubAllGlobals())

it('obsługuje tablicę z API bez Content-Range, sortuje przed podziałem na strony', async () => {
  const request = vi.fn().mockResolvedValue(Response.json([{ id: 11 }, { id: 2 }, { id: 1 }]))
  vi.stubGlobal('fetch', request)
  const result = await dataProvider.getList('trips', {
    sort: { field: 'id', order: 'ASC' },
    pagination: { page: 2, perPage: 2 },
  })
  expect(request).toHaveBeenCalledWith('/api/trips', expect.anything())
  expect(result).toEqual({ data: [{ id: 11 }], total: 3 })
})

it('rozpoznaje pustą listę jako poprawną odpowiedź', async () => {
  vi.stubGlobal('fetch', async () => Response.json([]))
  expect(await dataProvider.getList('trips', {})).toEqual({ data: [], total: 0 })
})

it.each([401, 403])('odróżnia HTTP %i od awarii i nie ukrywa błędu przed widokami', async status => {
  vi.stubGlobal('fetch', async () => new Response(null, { status }))
  await expect(dataProvider.getList('trips', {})).rejects.toMatchObject({ status })
})

it('odrzuca stronę HTML zwróconą zamiast listy', async () => {
  vi.stubGlobal('fetch', async () => new Response('<html></html>'))
  await expect(dataProvider.getList('trips', {})).rejects.toThrow('Niepoprawny format listy podróży.')
})

it('obsługuje brak połączenia', async () => {
  vi.stubGlobal('fetch', vi.fn().mockRejectedValue(new TypeError('Failed to fetch')))
  await expect(dataProvider.getList('trips', {})).rejects.toThrow('Failed to fetch')
})
