# Forever Items Finder

Addon do **World of Warcraft: Forever** (klient 1.60, `## Interface: 16001`), który przeszukuje
zbroje i bronie po nazwie i statystykach oraz dobiera najlepszy gear dla klasy, specu i poziomu.

Gra nie pozwala addonom łączyć się z internetem, dlatego baza przedmiotów jest pobierana
z Blizzard Game Data API skryptem w Pythonie i zapisywana jako tabela Lua w addonie.

> **Uwaga:** w repo jest teraz tylko **przykładowa baza (13 zmyślonych przedmiotów)**,
> żeby addon dało się uruchomić i przetestować. Prawdziwą bazę generujesz krokami poniżej.

## 1. Pobranie bazy przedmiotów

1. Załóż klienta API na <https://develop.battle.net/access/clients> (dowolna nazwa,
   redirect URL może być `http://localhost`). Skopiuj *Client ID* i *Client Secret*.
2. Uruchom (Python 3.10+, bez dodatkowych pakietów):

   ```bash
   export BLIZZARD_CLIENT_ID=...
   export BLIZZARD_CLIENT_SECRET=...
   python3 tools/fetch_items.py --region eu          # -> data/items.json
   python3 tools/build_lua.py                        # -> ForeverItemsFinder/Data/Items.lua
   ```

   Na Windowsie zamiast `export` użyj `set` (cmd) albo `$env:BLIZZARD_CLIENT_ID="..."` (PowerShell).

Skrypt zapisuje odpowiedzi w `.cache/`, więc przerwane pobieranie wznawia się od miejsca, w którym stanęło.
Opcje: `--limit 200` (szybki test), `--locale de_DE` (nazwy w innym języku), `--rate` (zapytania/s).

### Namespace WoW: Forever

Blizzard nie dokumentuje API dla Forever. Skrypt próbuje po kolei:
`--namespace` / zmienna `BLIZZARD_NAMESPACE`, potem `static-forever-eu`, potem wersjonowany namespace
(np. `static-1.60.1_70399-forever-eu`) znaleziony w linkach zwracanych przez API.
Jeśli to nie wystarczy, podaj dowolną postać z Forever: `--probe-character realm-slug/imie`
albo namespace wprost: `--namespace static-1.60.1_70399-forever-eu`.

Znany problem: gracze zgłaszają, że część przedmiotów z Forever zwraca 404 w API
([wątek na forum](https://us.forums.blizzard.com/en/blizzard/t/wow-forever-about-half-of-equipped-items-404-on-item-api/60802)).
Takich przedmiotów nie będzie w bazie, dopóki Blizzard tego nie poprawi. Skrypt wypisuje, ile ich było.

## 2. Instalacja addonu

Skopiuj folder `ForeverItemsFinder` do `Interface\AddOns` klienta WoW: Forever i włącz go na liście addonów.

## 3. Użycie

`/fif` otwiera okno (lub `/fif <zapytanie>` od razu szuka).

**Zakładka Search.** W polu wpisujesz słowa z nazwy i/lub filtry (najedź myszką na pole, żeby zobaczyć ściągę):

| Przykład | Znaczenie |
|---|---|
| `robe` | nazwa zawiera „robe” |
| `+shadow` | przedmiot daje shadow spell damage (liczy się też ogólne spell damage) |
| `shadow>=20 slot:head` | hełmy z co najmniej +20 do shadow damage |
| `sta>10 int>=15 q>=rare` | statystyki i jakość |
| `lvl<=40 type:mail` | wymagany poziom i typ zbroi |
| `class:mage slot:2h` | tylko to, co mag może założyć |
| `fx:proc` / `sort:crit` | tekst efektu / sortowanie |

Skróty statystyk: `str agi sta int spi sp dmg heal shadow fire frost arcane nature holy hit crit
spellhit spellcrit ap rap def dodge parry block mp5 hp5 armor dps fr nr sr ar`.
Przycisk **Add stat** dodaje filtr z listy. Opcja **Only items my character can use** filtruje po
klasie i poziomie postaci. Shift-klik wstawia link do czatu, Ctrl-klik pokazuje podgląd.

**Zakładka Best gear.** Wybierasz klasę, spec i poziom (albo **My character**), a addon pokazuje
3 najlepsze przedmioty na każdy slot, licząc wynik z wag statystyk. Uwzględnia wymagany poziom,
typy zbroi (np. plate dla wojownika/paladyna od 40, mail dla huntera/szamana od 40), dostępne bronie,
dual wield i przedmioty tylko dla jednej klasy. Wagi są w `ForeverItemsFinder/Classes.lua`,
to punkt startowy do dostrojenia.

## Struktura

```
ForeverItemsFinder/      addon (Lua 5.1)
  Core.lua               stałe: sloty, typy, aliasy
  Classes.lua            proficiencje klas i wagi statystyk per spec
  Search.lua             parser zapytań, filtrowanie, ocena gearu (bez API WoW, testowalne)
  UI.lua                 okno, zakładki, lista wyników
  Data/Items.lua         generowana baza przedmiotów
tools/
  fetch_items.py         pobieranie z Blizzard API (OAuth client credentials)
  normalize.py, stats.py zamiana odpowiedzi API na płaskie statystyki (też z opisów "Equip: ...")
  build_lua.py           data/items.json -> Data/Items.lua
tests/                   testy Pythona (w tym fałszywe API) i Lua
```

Testy: `python3 -m unittest discover -s tests`, `lua5.1 tests/test_addon.lua`, `lua5.1 tests/test_ui_smoke.lua`.
