# Gearscout Forever

Nazwa wyświetlana w grze i na CurseForge to **Gearscout Forever** (wcześniej Forever Items Finder). Folder addonu,
plik TOC i SavedVariables nadal nazywają się `ForeverItemsFinder`, żeby zapisane dane i ustawienia zostały.

Addon do **World of Warcraft: Forever** (klient 1.60, `## Interface: 16001`), który przeszukuje
wszystkie przedmioty w grze (gear po nazwie i statystykach, a także mikstury, torby, materiały, receptury,
przedmioty questowe, klucze i resztę) oraz dobiera najlepszy gear dla klasy, specu i poziomu.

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

### Pozostałe przedmioty (nie gear)

API zwraca tu tylko zbroje i bronie, więc reszta przedmiotów (mikstury, torby, materiały, receptury, przedmioty
questowe, klucze, amunicja, śmieci) pochodzi z tabeli `item_template` z CMaNGOS Classic-DB:

```bash
python3 tools/build_other_items.py --classicdb ../classic-db/Full_DB/ClassicDB_1_12_1_z2815.sql.gz
# -> ForeverItemsFinder/Data/OtherItems.lua
```

W grze addon ukrywa przedmioty z Classic-DB, których klient Forever nie zna, a nowe przedmioty z Forever
dopisuje sam (ItemCache.lua): każdy przedmiot, który zobaczysz w tooltipie albo w lootcie, a którego nie ma
w danych, jest czytany z klienta i zapamiętywany.

## 2. Instalacja addonu

Skopiuj folder `ForeverItemsFinder` do `Interface\AddOns` klienta WoW: Forever i włącz go na liście addonów.

## 3. Użycie

`/fif` otwiera okno (lub `/fif <zapytanie>` od razu szuka).

`/gearscout` działa tak samo jak `/fif`.

**Przycisk przy minimapie** (tarcza z lupą): lewy klik otwiera/zamyka okno, prawy klik otwiera opcje, przeciągnięcie
przesuwa go wokół minimapy. `/fif minimap` chowa/pokazuje przycisk, `/fif minimap reset` pokazuje go z powrotem w prawym górnym rogu minimapy, `/fif options` otwiera opcje
(Menu gry > Options > AddOns > Gearscout Forever: pokaż/zablokuj przycisk, źródła w tooltipach).
Wersja z CurseForge używa LibDBIcon (przycisk widać też w Titan Panel, ChocolateBar itp.);
w kopii z gita, bez folderu `Libs`, addon rysuje własny przycisk, który działa tak samo.

**Zakładka Search.** Okno ma pole wyszukiwania na górze, panel filtrów po lewej i tabelę wyników po prawej.
Okno można przesuwać (za pasek tytułu) i powiększać (uchwyt w prawym dolnym rogu); pozycja i rozmiar się zapisują.
`/fif resetpos` przywraca je na środek ekranu.

Filtry (wszystkie łączą się ze sobą i z tekstem w polu wyszukiwania):

- **Slot**, **Armor type**, **Weapon type**, **Quality**: listy wielokrotnego wyboru (np. Head + Shoulder, Cloth + Leather).
- **Required level** i **Item level**: zakres od–do.
- **Class and spec**: klasa ukrywa przedmioty, których nie może założyć; spec dodaje kolumnę *Score*
  (wagi z `Classes.lua`) i sortuje po niej. **Use my character** ustawia twoją klasę i poziom.
- **Stats**: **+ Add stat filter** dodaje wiersz „statystyka >= minimum” (puste minimum = dowolna wartość), do 6 wierszy.

Sortowanie: lista **Sort by** (najlepsze dopasowanie, score, item level, wymagany poziom, jakość, nazwa
albo dowolna statystyka), przycisk ze strzałką odwraca kolejność, można też klikać nagłówki kolumn.
**Clear** czyści tekst, **Reset (n)** zeruje wszystkie filtry i sortowanie (n = liczba aktywnych filtrów).

Wyniki: ikona z ramką w kolorze jakości, nazwa, slot i typ, wymagany poziom, item level i wartość
sortowanej statystyki lub score. Najechanie pokazuje tooltip gry, klik otwiera panel szczegółów obok okna
(statystyki, obrażenia broni, efekty, przyciski Link / Preview), Shift-klik wstawia link do czatu
(na każdej liście w addonie, a gdy czat jest zamknięty, sam go otwiera),
Ctrl-klik pokazuje podgląd, prawy klik otwiera menu. Listy rozwijane zamykają się po kliknięciu obok,
klawiszem Esc, po zmianie zakładki i po zamknięciu okna.

Tekstowa składnia nadal działa dla zaawansowanych (ściąga pod przyciskiem **?**):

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

**Zakładka Best gear.** Wybierasz klasę, spec i poziom (albo **My character**), a addon pokazuje
najlepsze przedmioty na każdy slot (liczba do wyboru w **Per slot**), licząc wynik z wag statystyk. Uwzględnia wymagany poziom,
typy zbroi (np. plate dla wojownika/paladyna od 40, mail dla huntera/szamana od 40), dostępne bronie,
dual wield i przedmioty tylko dla jednej klasy. Wagi są w `ForeverItemsFinder/Classes.lua`,
to punkt startowy do dostrojenia.

## 4. Skąd zdobyć przedmiot, mapa i śledzenie

* **Tooltip** każdego przedmiotu (wyniki, torby, czat) ma sekcję *Where to get it*: mob/boss z szansą na drop,
  instancja, vendor, quest (poziom, frakcja, czy to nagroda do wyboru), crafting (profesja, wymagany skill,
  składniki, skąd wziąć recepturę), skrzynia albo „world drop”.
* **Alt-klik** na linku przedmiotu (torba, czat) albo `/fif where <nazwa|link|id>` otwiera okno ze wszystkimi źródłami.
  Przycisk **Map** przy źródle otwiera mapę świata z pinezkami (mob: miejsca spawnu, instancja: wejście)
  i stawia waypoint (Blizzardowy pin na mapie + TomTom, jeśli jest zainstalowany).
* **Śledzenie jak quest:** przycisk *Track* w oknie źródeł albo `/fif track <nazwa|link|id>`. Śledzone przedmioty
  są w małej liście na ekranie (przesuwalnej), ich źródła mają stałe pinezki na mapie. Klik na pozycji: waypoint
  do najbliższego źródła, Alt-klik: wszystkie źródła, prawy klik: przestań śledzić. Addon ogłasza zdobycie przedmiotu.
  `/fif tracker` pokazuje listę z powrotem, `/fif untrack <...>` usuwa, `/fif tooltip` wyłącza linie w tooltipach.
* **Uczenie się w grze:** addon zapisuje (tylko lokalnie, w SavedVariables), co wypada z mobów i skrzyń
  (z liczoną szansą: ile razy wypadło na ile lootów), co sprzedają vendorzy i co dają questy na Forever.
  To jedyne pewne źródło dla nowych przedmiotów Forever. `/fif learned` pokazuje, ile już zebrał.

## 5. Recepty profesji

Zakładka **Recipes** (albo `/fif recipes`, `/fif recipes <nazwa>`) to baza 2494 receptur z WoW: Forever,
łącznie z tymi, które Forever dodał albo przerobił. Lista jest podzielona na profesje i kategorie
(np. Cloth armor, Potions, Enchant bracer, Parts). Filtry: nazwa receptury lub składnika, profesja, kategoria,
sposób nauki (trener, vendor, drop, quest, startowa, nieznana), zakres skilla, **Can learn now** (tylko to,
czego jeszcze nie znasz i na co pozwala twój skill) i **Hide known**.

Po kliknięciu receptury widać składniki (ile ich masz w torbach i banku, klik otwiera źródła składnika),
narzędzia i stanowisko (kowadło, kuźnia, ogień), wymagany skill, ile sztuk powstaje oraz **skąd ją wziąć**:
najbliżsi trenerzy twojej frakcji z ceną nauki, przedmiot-receptura z ceną u vendora i jego źródłami
(vendor, drop z szansą, quest), questy uczące receptury. Przycisk **Map** przy każdym źródle stawia pinezkę i waypoint,
**Show on map** pokazuje wszystkie naraz, **Track** śledzi przedmiot-recepturę jak quest.

Z włączonym addonem **ForeverForge Auction** przy każdym składniku jest cena, a pod listą **Total cost**, czyli koszt
materiałów na jedno wykonanie, oraz koszt samych brakujących sztuk, jeśli część już masz. Składniki, które vendor ma
zawsze (nici, fiolki, barwniki), liczą się po cenie vendora, jeśli jest niższa niż na AH. Ceny vendorów pochodzą
z Classic-DB i poprawiają się, gdy otworzysz vendora w grze. Składniki bez ceny są wymienione i nie wchodzą do sumy.

Addon czyta znane receptury i poziom profesji, gdy otworzysz okno profesji, a u trenera zapisuje, czego uczy,
za ile i od jakiego skilla. Zapamiętuje też przedmioty-receptury zobaczone u vendorów i w lootach. Dzięki temu
nowe receptury z Forever, których nie ma w żadnej otwartej bazie, z czasem dostają trenera albo źródło.

## 6. Materiały do craftingu

Zakładka **Materials** (albo `/fif mats`, `/fif mats <nazwa>`) zawiera wszystkie 588 składników używanych w recepturach,
podzielonych na kategorie (Herbs, Metal and stone, Leather, Cloth, Enchanting, Elemental, Cooking i inne).
Filtry: nazwa, kategoria, profesja, która go używa, oraz skąd go wziąć (Herbalism, Mining, Skinning, Fishing,
vendor, crafting, drop, quest).

Po kliknięciu materiału widać, gdzie go zdobyć: zioła i rudy z punktami na mapie na obu kontynentach, moby do oskórowania,
łowiska, vendorów, recepturę, którą się go robi, i moby, z których najczęściej wypada (z szansą). Niżej jest lista
receptur, które go używają (klik otwiera recepturę). Przycisk **Map** przy źródle stawia pinezki i waypoint,
**Track** śledzi materiał jak quest. W zakładce Recipes klik na składnik otwiera go w zakładce Materials.
`/fif where <nazwa>` też znajduje materiały, a ich tooltipy w grze mają sekcję *Where to get it*.

### Disenchant

Zakładka **Disenchant** (albo `/fif de`) pokazuje najtańsze przedmioty na AH, które po disenchancie dają wybrany
materiał, np. Nexus Crystal. Kolumna *Per material* to koszt jednej sztuki materiału, gdy przedmiot go da: za 40g i 1 do 2 sztuk pokazuje 20g - 40g.
Szary kolor oznacza, że szansa jest mniejsza niż 100%. Sortowanie używa średniego kosztu z uwzględnieniem szansy (jest w tooltipie).
*Profit* to średnia wartość wszystkich materiałów po 5% prowizji minus cena. Bez wybranego materiału lista jest
posortowana po zysku.

Kolumna *Craft* to koszt materiałów na skraftowanie przedmiotu, liczony tak samo jak w zakładce Recipes. Na liście są też
przedmioty, które można skraftować, a nikt ich nie sprzedaje. *Profit* i *Per material* biorą tańszą z dwóch opcji.
Filtr *Buy or craft* zostawia tylko aukcje, tylko craftowalne, tylko te, których nie ma na AH, albo tylko znane receptury.

Ceny pochodzą z addonu **ForeverForge Auction** (musi być włączony). Gearscout czyta jego bazę cen z pamięci w trakcie
gry i odświeża otwartą zakładkę po skanie lub wyszukiwaniu na AH, bez `/reload`. Niczego z niej nie zapisuje.
Shift+klik szuka przedmiotu w otwartym oknie AH ForeverForge. Szanse pochodzą z tabel z Classic-DB, a listę
przedmiotów, których nie da się rozbić, podaje ForeverForge.

### Skąd są dane o źródłach i czego nie da się wiarygodnie ustalić

| Dane | Źródło | Uwagi |
|---|---|---|
| Loot bossów wszystkich dungeonów i rajdów (także nowych z Forever i przedmiotów dodanych przez Forever), szanse, wejścia na mapie | [Dungeon Crawler Forever](https://github.com/perweum/dungeon-crawler-forever) (GPL-3.0; fakty z AtlasLoot Forever), `tools/import_loot.py` | Encounter Journal jest w Forever wyłączony regułą gry (`WRONG_GAME_TYPE`), a Web API i pliki DB2 go nie mają, więc `/fif journal` zawsze pokaże zera. |
| Szanse na drop zmierzone na Forever (moby, także w dungeonach) | [Forever Drop Tables](https://github.com/valcheffnet/DropTables) (CC BY-SA 4.0, „Forever Drop Tables contributors”) | Zastępują szanse z Classic-DB, gdy zebrano co najmniej 20 lootowanych ciał. W oknie źródeł widać, na ilu ciałach zmierzono. |
| Dropy z mobów i bossów + szansa, skrzynie, vendorzy, questy, crafting, spawny | [CMaNGOS Classic-DB](https://github.com/cmangos/classic-db) (GPL-3.0) | Dane vanilla 1.12. Przedmioty o tym samym ID, ale innej nazwie na Forever są pomijane. |
| Receptury profesji (2494, także nowe z Forever) | Blizzard Game Data API (`static-forever-eu`): `tools/fetch_sources.py` | Lista receptur i składniki według Forever. Skill, trenerzy z ceną, przedmioty-receptury, questy, narzędzia i stanowiska z Classic-DB, gdy receptura istniała w vanilli (1234 z 2494). Dla 1260 nowych receptur Forever addon uczy się trenerów i receptur w grze. |
| Przedmioty, których Web API nie podaje (większość nowego lootu z bossów Forever i część vanilla) | Klient gry: `ItemCache.lua` czyta je po zalogowaniu (`C_Item`, tooltip) i zapisuje w SavedVariables | Wyszukiwarka i `/item/{id}` API Forever zwracają tylko ok. 7300 przedmiotów. Lista ID do wczytania jest w `ns.ExtraItems`. `/fif items` pokazuje postęp, `/fif items rescan` sprawdza pominięte jeszcze raz. |
| Loot bossów z Twojej grupy | Zapis w grze (`Learn.lua`, historia lootu grupy) | Zastępuje wpis z bazy i pokazuje własną szansę (ile razy wypadło na ile zabić). |

Odświeżenie danych:

```bash
git clone --depth 1 https://github.com/cmangos/classic-db ../classic-db
git clone --depth 1 https://github.com/perweum/dungeon-crawler-forever ../dungeon-crawler-forever
git clone --depth 1 https://github.com/valcheffnet/DropTables ../DropTables
python3 tools/fetch_sources.py                             # -> data/sources_api.json
python3 tools/import_loot.py --dcf ../dungeon-crawler-forever --droptables ../DropTables
python3 tools/extra_item_ids.py --classicdb ../classic-db/Full_DB/ClassicDB_1_12_1_z2815.sql.gz \
    --loot data/loot_dcf.json --loot data/droptables.json  # -> data/extra_item_ids.txt
python3 tools/build_sources.py --classicdb ../classic-db/Full_DB/ClassicDB_1_12_1_z2815.sql.gz \
    --api data/sources_api.json --loot-dcf data/loot_dcf.json --droptables data/droptables.json \
    --extra-items data/extra_item_ids.txt \
    --recipes-out ForeverItemsFinder/Data/Recipes.lua      # -> Data/Sources.lua i Data/Recipes.lua
```

`Data/Sources.lua` zawiera dane pochodne z Classic-DB i Dungeon Crawler Forever (GPL-3.0) oraz
szanse z Forever Drop Tables (CC BY-SA 4.0). Szczegóły i wymagane podziękowania:
`ForeverItemsFinder/Data/LICENSE-data.txt`.

## Wydanie na CurseForge

Paczkę buduje [BigWigsMods packager](https://github.com/BigWigsMods/packager) (`.pkgmeta`,
`.github/workflows/release.yml`): bierze tylko folder `ForeverItemsFinder`, dociąga biblioteki do `Libs/`
(LibStub, CallbackHandler, LibDataBroker, LibDBIcon), wstawia wersję z taga w miejsce `@project-version@`
i wysyła zip na CurseForge oraz jako GitHub Release.

Jednorazowo: założyć projekt na CurseForge, wpisać jego ID w `## X-Curse-Project-ID` w obu plikach TOC
i dodać sekret repozytorium `CF_API_TOKEN` (token z <https://authors.curseforge.com/#/settings/api-tokens>).
Nowa wersja: dopisać zmiany do `CHANGELOG.md`, potem `git tag v1.0.1 && git push origin v1.0.1`.
Opis strony projektu jest w `CURSEFORGE.md`, logo (400×400 i 1024×1024) w `media/`, a ikona w grze to
`ForeverItemsFinder/Media/Icon.tga` (64×64). Wszystkie generuje `tools/icon/make_icon.py <folder>`.

Licencja: GPL-3.0-or-later (`LICENSE`). Dane z Forever Drop Tables są dodatkowo na CC BY-SA 4.0,
która pozwala dalej udostępniać adaptację na GPLv3.

## Struktura

```
ForeverItemsFinder/      addon (Lua 5.1)
  Core.lua               stałe: sloty, typy, aliasy
  Classes.lua            proficiencje klas i wagi statystyk per spec
  Search.lua             parser zapytań, filtrowanie, ocena gearu (bez API WoW, testowalne)
  Disenchant.lua         tabele disenchantu i odczyt cen z ForeverForge Auction w trakcie gry
  UIHooks.lua            punkty rozszerzeń UI dla innych modułów (przyciski w wierszach, menu, sekcje szczegółów)
  UI/Widgets.lua         listy rozwijane, przyciski, pola liczbowe, wspólne menu
  UI/ResultList.lua      tabela wyników (kolumny, ikony, tooltipy, przewijanie)
  UI/Detail.lua          panel szczegółów przedmiotu
  UI/SearchTab.lua       zakładka Search z panelem filtrów
  UI/BestTab.lua         zakładka Best gear
  UI/RecipesTab.lua      zakładka Recipes (lista, filtry, szczegóły receptury, mapa)
  UI/MaterialsTab.lua    zakładka Materials (składniki i skąd je wziąć)
  UI/DisenchantTab.lua   zakładka Disenchant (najtańsze aukcje na wybrany materiał)
  UI/Main.lua            okno główne, zakładki, zapis ustawień, /fif
  Sources.lua            źródła przedmiotu (dane + to, czego addon nauczył się w grze)
  MapPins.lua            pinezki na mapie świata, waypointy (Blizzard + TomTom)
  Tracker.lua            śledzenie przedmiotów jak questów
  Learn.lua              zapisywanie dropów, vendorów i nagród z questów na Forever
  Journal.lua            Encounter Journal klienta (w Forever wyłączony, zostaje na przyszłość)
  ItemCache.lua          przedmioty spoza Web API, czytane z klienta gry
  SourcesUI.lua          okno źródeł, tooltipy, Alt-klik, komendy /fif where|track, przyciski w wynikach
  Recipes.lua            receptury: kategorie, skąd się ich nauczyć, filtry, znane receptury i trenerzy z gry
  Data/Items.lua         generowana baza przedmiotów (gear)
  Data/OtherItems.lua    generowana baza pozostałych przedmiotów (Classic-DB)
  Data/Sources.lua       generowana baza źródeł
  Data/Recipes.lua       generowana baza receptur
tools/
  fetch_items.py         pobieranie z Blizzard API (OAuth client credentials)
  normalize.py, stats.py zamiana odpowiedzi API na płaskie statystyki (też z opisów "Equip: ...")
  build_lua.py           data/items.json -> Data/Items.lua
  build_other_items.py   Classic-DB -> Data/OtherItems.lua (wszystko poza gearem)
  fetch_sources.py       receptury (i Encounter Journal, pusty na Forever) z Blizzard API
  classicdb.py, build_sources.py  Classic-DB + API -> Data/Sources.lua
  recipes.py             łączenie receptur z API z Classic-DB (dla --recipes-out)
tests/                   testy Pythona (w tym fałszywe API) i Lua
```

Testy: `python3 -m unittest discover -s tests`, `lua5.1 tests/test_addon.lua`, `lua5.1 tests/test_ui_smoke.lua`, `lua5.1 tests/test_sources_addon.lua`, `lua5.1 tests/test_integration.lua`, `lua5.1 tests/test_recipes.lua`.

## Rozszerzenia UI

Inne moduły (np. źródła przedmiotów, śledzenie) podpinają się przez `ns.UI` z `UIHooks.lua`,
bez edycji plików UI:

```lua
ns.UI.AddRowButton{ key = "track", icon = "Interface\\Icons\\...", tooltip = "Track",
  onClick = function(id, item) end, isShown = function(id, item) return true end,
  isActive = function(id, item) return false end }
ns.UI.AddMenuAction{ key = "sources", text = "Where to get it", onClick = function(id, item) end }
ns.UI.AddDetailSection{ key = "sources", title = "Where to get it", order = 50,
  create = function(parent) return CreateFrame("Frame", nil, parent) end,
  update = function(frame, id, item) return 60 end } -- wysokość w pikselach, 0 ukrywa sekcję
ns.UI.Refresh() -- przerysowuje widoczne wiersze i panel szczegółów
```
Testy: `python3 -m unittest discover -s tests`, `lua5.1 tests/test_addon.lua`, `lua5.1 tests/test_ui_smoke.lua`, `lua5.1 tests/test_sources_addon.lua`.
