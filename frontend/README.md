# Panel administracyjny Dziennika podróży

Aplikacja webowa w React Admin, TypeScript i Material UI. FE-01 udostępnia menu, cztery puste widoki i dataProvider do komunikacji z API. Logowanie i ochrona tras są przewidziane w FE-16.

## Uruchomienie lokalne

Wymagany Node.js (sprawdzono na 24.11.1) z npm. W katalogu `frontend` wykonaj w PowerShellu przy pierwszym uruchomieniu

```powershell
npm.cmd ci
Copy-Item .env.example .env
```

Jeśli masz już własny plik `.env`, zachowaj go. W kolejnych sesjach wystarczy `npm.cmd run dev`. W systemach z powłoką Bash użyj `npm` i `cp` zamiast `npm.cmd` i `Copy-Item`.

Otwórz [localhost:5173](http://localhost:5173/). W IntelliJ z obsługą npm można też uruchomić skrypt `dev` z pliku `package.json`. Vite odświeża widok po zapisaniu zmian.

## API

W `.env` ustaw pełny adres bazowy API wraz ze ścieżką, np. `VITE_API_URL=http://localhost:8080/api`. Po zmianie uruchom ponownie Vite. Zmienne z prefiksem `VITE_` są publiczne, więc nie umieszczaj w nich sekretów.

W trybie deweloperskim przeglądarka wysyła żądanie pod `/api/trips` do Vite, które przekazuje je do skonfigurowanego serwera. W wersji produkcyjnej adres zostaje wbudowany podczas `npm run build`. Bez ustawionej zmiennej wersja produkcyjna używa `/api` pod tym samym adresem co panel. Przy różnych domenach lub portach potrzebna jest odpowiednia konfiguracja CORS albo reverse proxy.

Puste widoki działają bez backendu i nie pobierają danych. Aby sprawdzić przekazywanie żądań przez Vite, uruchom Spring Boot i otwórz [lokalny endpoint podróży](http://localhost:5173/api/trips). Bez logowania spodziewana jest odpowiedź 401 lub 403. Ten endpoint dotyczy podróży bieżącego użytkownika.

## Weryfikacja

- `npm test` uruchamia testy dataProvidera w Vitest.
- `npm run build` sprawdza typy i buduje aplikację w `dist/`.
- `npm run preview` udostępnia lokalny podgląd po kompilacji.
