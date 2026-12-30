# FR Standing Start

Start z miejsca po okrążeniu formującym dla serwerów Assetto Corsa (skrypt online CSP).
*Standing start after a formation lap for Assetto Corsa servers (CSP online script).* **English setup guide: [GUIDE_EN.md](GUIDE_EN.md)**

Kierowcy nie instalują nic. Serwer podaje skrypt każdemu, kto wchodzi na serwer. Potrzebny jest tylko Custom Shaders Patch.

## Jak to działa

1. **Start z gry rozpoczyna okrążenie formujące.** Skrypt zapisuje pole startowe każdego auta, czyli miejsce, w którym stało na starcie (kolejność z kwalifikacji).
2. **Okrążenie formujące.** Obowiązuje limit prędkości (domyślnie 80 km/h). Na ekranie widać numer Twojego pola.
3. **Dojazd do pola.** Od 300 m przed polem skrypt odlicza metry. Pole jest narysowane na asfalcie:
   - zielone: stoisz dobrze,
   - żółte: blisko albo trochę za daleko,
   - czerwone: przestrzelone.

   Biała linia pokazuje, gdzie ma być przód auta. Czerwona linia to granica, za którą jest kara.
4. **Światła.** Wszyscy widzą komunikat „5s do świateł”. Admin klika „Zapal światła” albo światła zapalają się same, gdy wszyscy stoją (opcja `AUTO_LIGHTS = 1`; działa też bez admina na serwerze – wtedy światła zapala gra jednego z kierowców). Zapala się 5 czerwonych świateł, potem jest losowa przerwa i światła gasną. Każdy komputer liczy światła od chwili, gdy komenda dotarła do serwera (z poprawką na ping), więc u wszystkich gasną jednocześnie.
5. **Falstart i przestrzelenie pola.** Kara jest nakładana w chwili zgaszenia świateł i ogłaszana na czacie. Każdy dostaje też swój czas reakcji (od zgaszenia świateł do chwili, gdy auto drgnęło). Gra każdego kierowcy zapisuje 10 ostatnich startów – listę czasów reakcji można skopiować później w oknie „FR Standing Start – ustawienia”.

### Zasady

| Sytuacja | Co się dzieje (domyślnie) |
|---|---|
| Stoisz do 0,5 m przed/za linią pola | OK |
| Za daleko o 0,5–10 m | ostrzeżenie – trzeba cofnąć na pole przed światłami |
| Za daleko o ponad 10 m | **drive-through** (3 okrążenia na odbycie) |
| Obok pola (w lewo/prawo) o ponad 0,5 m | komunikat ze strzałką „← w lewo / w prawo →” i żółta strzałka na asfalcie |
| Cofnięcie po przestrzeleniu do 10 m | można poprawić ustawienie |
| Cofnięcie po przestrzeleniu ponad 10 m | kara zostaje (liczy się najdalszy punkt) |
| Ruch ponad 0,5 m przed zgaszeniem świateł | **falstart → drive-through** |
| Start z boksu (auto w alei/boksie przy starcie z gry, wjazd do alei na formującym albo dołączenie w trakcie procedury) | może przejechać formujące, ale przed światłami musi wrócić do alei; nie widzi świateł startowych, tylko swoje światło wyjazdu; wyjazd dopiero na **zielone**, gdy cała stawka minie punkt 500 m od startu albo po 30 s |
| Start z boksu: wyjazd z alei przed zielonym | **drive-through** |
| Start z boksu: poza aleją przy zapaleniu świateł | **drive-through** |
| Nie stoisz na swoim polu przy zapaleniu świateł (jedziesz, stoisz przed polem, za nim albo obok), do 20 m od pola | **drive-through** |
| Nie stoisz na swoim polu przy zapaleniu świateł, ponad 20 m od pola | **stop & go 10 s** (postój w swoim boksie; auto trzymane na hamulcu do końca kary) |

Gdy kierowca ma dwie kary (np. przestrzelenie i falstart), dostaje jedną, surowszą. Na czacie są opisane obie.

## Instalacja na serwerze (ACSM)

1. W wyścigu (Custom Race / Championship) w polu **Extra Options** (opcje CSP) dopisz na końcu:

```ini
[SCRIPT_...]
SCRIPT = "https://raw.githubusercontent.com/zepansrpl-creator/fr-standing-start/v0.3.5/fr_standing_start.lua"

[FR_STANDING_START]
LANGUAGE = PL
FORMATION_SPEED_KMH = 80
GRID_TOLERANCE_M = 0.5
GRID_WARNING_M = 10.0
OVERSHOOT_PENALTY = DRIVE_THROUGH
JUMP_START_PENALTY = DRIVE_THROUGH
PENALTY_LAPS = 3
AUTO_LIGHTS = 0
```

   Sekcję `[SCRIPT_...]` wpisz dokładnie tak, z trzema kropkami – CSP sam nada jej numer (np. SCRIPT_3). Adres zawiera numer wersji (`v0.3.5`), więc zmiany w repo nie podmienią skryptu w trakcie wyścigu. Nową wersję włączasz, zmieniając numer w adresie.

2. **Start Rule** ustaw na **„Car is Locked Until Start”**, żeby nikt nie dostał kary gry za ruszenie na okrążenie formujące.
3. **Wymagana wersja CSP:** zostaw swoją (3749) albo co najmniej 0.2.x.
4. **Real Penalty** może działać razem ze skryptem – nie włączaj w nim tylko startu za safety carem (start lotny), bo procedury startu by się gryzły. Kary RP za ścinanie liczą się też na okrążeniu formującym (powyżej 40 km/h).
5. **Liczba okrążeń:** okrążenie formujące najpewniej doliczy się do 1. okrążenia. Sprawdzimy to w teście, wtedy wyścig trzeba będzie ustawić na +1 okrążenie.

### Wszystkie ustawienia `[FR_STANDING_START]`

| Klucz | Domyślnie | Opis |
|---|---|---|
| `LANGUAGE` | `EN` | `EN` albo `PL`. Kierowca może przełączyć u siebie. Polski serwer musi mieć `LANGUAGE = PL`. |
| `FORMATION_SPEED_KMH` | `80` | limit na formującym (0 = brak limitu) |
| `APPROACH_ZONE_M` | `300` | od jakiej odległości pokazujemy pole |
| `GRID_TOLERANCE_M` | `0.5` | tolerancja ustawienia |
| `GRID_WARNING_M` | `10.0` | powyżej tego przestrzelenie = kara |
| `LATERAL_TOLERANCE_M` | `0.5` | tyle można stać obok środka pola |
| `ALLOW_REVERSE` | `0` | `1` = cofnięcie poprawia ustawienie |
| `OVERSHOOT_PENALTY` | `DRIVE_THROUGH` | `DRIVE_THROUGH` / `STOP_GO` / `TELEPORT` / `WARNING` |
| `JUMP_START_PENALTY` | `DRIVE_THROUGH` | jak wyżej |
| `LATE_PENALTY` | `DRIVE_THROUGH` | kara za brak na polu przy zapaleniu świateł |
| `LATE_FAR_M` | `20` | ...a przy większej odległości od pola: |
| `LATE_FAR_PENALTY` | `STOP_GO` | kara dla daleko od pola |
| `STOP_GO_SECONDS` | `10` | czas postoju przy stop & go |
| `PIT_RELEASE_M` | `500` | start z boksu: zielone, gdy cała stawka przejedzie tyle metrów od startu |
| `PIT_EXIT_PENALTY` | `DRIVE_THROUGH` | start z boksu: wyjazd z alei przed zielonym |
| `PIT_RELEASE_MAX_S` | `30` | ...albo po tylu sekundach od zgaszenia świateł |
| `PENALTY_LAPS` | `3` | okrążenia na odbycie drive-through |
| `TELEPORT_SECONDS` | `10` | blokada w boksie przy karze `TELEPORT` |
| `JUMP_START_M` | `0.5` | ruch, od którego liczy się falstart |
| `LIGHTS_COUNT` | `5` | liczba świateł (1–10) |
| `LIGHTS_INTERVAL_MS` | `1000` | odstęp między światłami |
| `LIGHTS_LEAD_MS` | `5000` | czas od komendy do pierwszego światła (komunikat na ekranie) |
| `HOLD_MIN_MS` / `HOLD_MAX_MS` | `200` / `3000` | losowa przerwa przed zgaszeniem |
| `AUTO_LIGHTS` | `0` | `1` = światła zapalają się same, gdy wszyscy stoją (albo 60 s po pierwszym aucie na polu); działa też bez admina. Przy `0` światła zapala tylko admin |
| `AUTO_DELAY_S` | `0` | dodatkowe czekanie, gdy wszyscy stoją (po nim „5s do świateł”) |
| `AUTO_TIMEOUT_S` | `60` | po tylu sekundach od pierwszego auta na polu światła ruszą i tak |
| `REPORT_REACTION` | `1` | czas reakcji na czacie (każdy widzi tylko swój) |
| `CHAT_PREFIX` | `FRSS>` | początek wpisów na czacie, przyda się później do logu |

## Panel admina

1. Zaloguj się jako admin: wpisz na czacie `/admin hasło_admina` (serwer odpowie „You are now Admin”) albo zaloguj się jako admin w nowej aplikacji czatu CSP.
2. Otwórz nową aplikację czatu CSP, kliknij ikonę dodatków online (żarówka) i wybierz **„FR Standing Start – admin”**.
3. Panel zostaje na ekranie. Masz w nim:
   - **Zapal światła**: działa w trakcie okrążenia formującego,
   - **Przerwij start (dodatkowe formujące)**: gasi światła, wszyscy jadą jeszcze jedno okrążenie, kary za przestrzelenie przepadają,
   - **Pomiń formujące (test)**: wszyscy są traktowani tak, jakby już zrobili formujące. Przydaje się do testów w pojedynkę. Można kliknąć już w trakcie odliczania gry przed startem,
   - **listę aut** z polem, stanem i przesunięciem w metrach oraz przyciskiem **Anuluj karę** (działa przed zgaszeniem świateł).

Po starcie w panelu admina pojawia się **lista czasów reakcji wszystkich kierowców** (od najszybszego; falstarty, start z alei i spóźnieni na końcu) i przycisk **„Kopiuj czasy reakcji (Discord)”** – lista trafia do schowka gotowa do wklejenia (Ctrl+V). Lista zostaje do następnego startu, także po zakończeniu wyścigu.

Komendy na czacie (działają tylko dla admina, nie są widoczne dla innych):

| Komenda | Działanie |
|---|---|
| `!frss swiatla` | zapal światła |
| `!frss przerwij` | przerwij start (dodatkowe formujące) |
| `!frss pomin` | pomiń formujące (test) |
| `!frss reakcje` | skopiuj listę czasów reakcji do schowka |

Każdy kierowca ma w tym samym menu okno **„FR Standing Start – ustawienia”**:
- zmiana języka PL/EN,
- „Zwykłe kolory pola” – bez świecenia, dla potrójnych ekranów i VR (włączane tam automatycznie),
- „Tryb komentatora” – stojąc w boksie (np. komentator robiący transmisję) widzisz światła startowe jak kierowcy na polach, zamiast światła wyjazdu z alei,
- przesuwanie napisów z odległością i osobno napisu z karą (drive-through, stop & go) – suwakami albo przeciągnięciem podglądu myszką – oraz ich wielkość; zapamiętywane na komputerze kierowcy.

Po karze drive-through kierowca widzi na ekranie, ile okrążeń zostało na jej odbycie; odbycie (przejazd przez aleję **bez zatrzymania**) jest potwierdzane na ekranie i na czacie; pitstop w boksie kary nie odbywa.

## Testy

### Testy automatyczne (bez gry)

```sh
./run_tests.sh
```

Testy sprawdzają:
- logikę: odległość od pola, światła, falstart, kary, ustawienia, teksty PL/EN,
- symulację wyścigu na atrapie API gry: czysty start, przestrzelenie, ostrzeżenie, falstart, anulowanie kary, przerwany start, start z alei, automat świateł, późne wczytanie.

### Test 1 – sam na serwerze

- [ ] Po wejściu na serwer w **Lua Debug** CSP jest nowy „Server Script: SCRIPT_…” z wpisami `FRSS …` (w każdej sesji), czyli skrypt się wczytał.
- [ ] Przed startem stan to `1`. Po starcie z gry faza zmienia się na `2` i pojawia się napis „OKRĄŻENIE FORMUJĄCE”.
- [ ] Jazda powyżej 80 km/h: gaz jest odcinany.
- [ ] Ok. 300 m przed polem pojawia się odliczanie, a na asfalcie widać pole.
- [ ] Zatrzymanie na polu daje „STOP – STOISZ NA POLU” i zielone pole.
- [ ] „Zapal światła” w panelu: 5 świateł, zgaszenie, czas reakcji na czacie.
- [ ] Drugi wyścig: celowe przestrzelenie o ponad 10 m daje drive-through po zgaszeniu świateł.
- [ ] Trzeci wyścig: ruszenie przy zapalonych światłach daje falstart i karę.
- [ ] Skrót do testów: „Pomiń formujące (test)” od razu po starcie z gry, potem „Zapal światła”.

Jeśli coś nie działa, przyślij plik `Dokumenty\Assetto Corsa\logs\custom_shaders_patch.log` (wpisy `[FRSS]`) i zrzut ekranu.

### Test 2 – z 2–3 osobami

- [ ] Światła gasną u wszystkich jednocześnie: porównujemy czasy reakcji na czacie albo nagrania.
- [ ] Każdy widzi swoje właściwe pole (P1, P2, …).
- [ ] Panel admina pokazuje stan wszystkich aut.
- [ ] Kierowca z wyższym pingiem nie dostaje fałszywego falstartu.
- [ ] Kierowca, który dołączył po starcie, ma komunikat „brak pola”.

### Test 3 – sytuacje graniczne

- [ ] Ktoś stoi w boksie w chwili startu, czyli start z alei.
- [ ] Ktoś obraca się na formującym.
- [ ] Ktoś się rozłącza w trakcie.
- [ ] „Przerwij start” przy zapalonych światłach.
- [ ] Liczba okrążeń w wynikach ACSM (czy trzeba +1).
- [ ] Wyścig na czas.

### Test 4 – próbny wyścig ligowy z pełną stawką

## Do sprawdzenia w pierwszych testach

Te rzeczy działają w testach na atrapie, ale ich zachowanie w grze trzeba potwierdzić:
- moment startu z gry (`timeToSessionStart` / `currentSessionTime`),
- dostarczanie komend admina do wszystkich aut,
- wysyłanie wpisów na czat ze skryptu online,
- działanie limitu prędkości przy `LIMIT_LOCK_CONTROLS_TIME = 1` w `[EXTRA_RULES]`.

---

## English summary

FR Standing Start is a CSP online script that adds a standing start after a formation lap. It records each car's grid slot at the game's race start (which begins the formation lap), enforces a speed limit, shows a distance countdown and a marked grid box on the tarmac, penalises overshooting the slot, runs synchronised start lights (admin button or automatic when everyone is stopped) and detects jump starts. Messages are available in English (default) and Polish (`LANGUAGE = PL`, drivers can switch locally). Configure it with the `[FR_STANDING_START]` section shown above.

## Licencja

© 2026 Maciej Szczepaniak. Wszelkie prawa zastrzeżone – patrz plik [LICENSE](LICENSE).

Każdy może za darmo używać skryptu na swoim serwerze (wczytując go z oficjalnego adresu na GitHubie). Bez pisemnej zgody autora nie wolno go przerabiać, publikować w innym miejscu, dołączać do innych modów ani sprzedawać. Wersje do 0.2.8 zostały wydane na licencji MIT i ta licencja ich dotyczy nadal.
