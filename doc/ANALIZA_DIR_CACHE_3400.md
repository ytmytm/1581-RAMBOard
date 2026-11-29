# Analiza: cache pierwszych sektorow katalogu w RAM $3400-$3FFF

## Cel

Uzycie RAM $3400-$3FFF (3 KB) jako cache pierwszych blokow katalogu (track 40), zeby przy otwieraniu kolejnego pliku (LOAD, OPEN) glowica nie wracala na sciezke 40 – dane brane z cache.

## Zalozienia

- Rozszerzenie RAM do $3FFF (np. po modyfikacji full track cache: cache konczy sie na $33FF, wiec $3400-$3FFF jest wolne).
- ROM 1581 – w okolicy $DBC7-$DBFF sa patche, od $DC00 string (c)1987; od ok. $DD00 mozna uzyc wolnego miejsca w ROM (nawet do ~$DFFF, ok. 768 bajtow).

## Uklad cache w RAM $3400-$3FFF

Znaczniki przeniesione na koniec obszaru ($3F00-$3FFF), zeby maksymalnie wykorzystac miejsce na dane i miec 256 bajtow na znaczniki (bajt na slot zamiast bitow).

| Adres       | Zawartosc |
|-------------|-----------|
| $3400-$34FF | Blok 0 (header) |
| $3500-$35FF | Blok 1 |
| $3600-$36FF | Blok 2 |
| ...         | ... |
| $3E00-$3EFF | Blok 10 |
| **$3F00-$3F0A** | **Znaczniki: 11 bajtow – jeden na slot cache.** Bajt = 0: slot pusty; bajt != 0: w cache (np. $01 lub ID dyskietki do uniewaznienia przy zmianie). |
| $3F0B-$3FFF | Wolne (np. $3F0B/$3F0C = ID dyskietki przy Invalidate, reszta rezerwa) |

**Obliczenie liczby blokow:** Zakres danych od $3400 do $3EFF wlacznie. Dlugosc = $3EFF − $3400 + 1 = **$B00** = 2816 bajtow. Jeden blok = 256 B, wiec **2816 ÷ 256 = 11 blokow** (numery 0–10; adresy blokow: $3400, $3500, …, $3E00).

- **Dane:** $3400–$3EFF = **11 blokow** po 256 B = 2816 B (sektory katalogu 0–10).
- **Znaczniki:** $3F00-$3FFF = 256 B; uzywamy 11 bajtow ($3F00 = slot 0 … $3F0A = slot 10). Sprawdzenie: `LDA $3F00,X` (X = numer sektora 0–10) – zero = brak w cache, nie-zero = jest w cache.

Katalog 1581: track = $022B (40), pierwsze bloki 0, 1, 2 to header, potem wpisy. 11 blokow to maksimum przy tym ukladzie i wystarczy na poczatek katalogu (szukanie pliku, LOAD kolejnego pliku).

## Miejsca w ROM do zahaczania

### 1. Odczyt bloku – sprawdzenie cache (READ path)

**Wejscie:** zanim zlecony zostanie fizyczny odczyt bloku katalogu.

- **8FD6** – „1. Block lesen”. Na wejsciu mamy juz ustawione $4D (track), $4E (sector) oraz kanal/puffer (m.in. $50, $6C).
- **Propozycja:** na poczatku 8FD6 wstawic `JSR DirCache_Read`. Nowa procedura w ROM (np. od $DD00):
  - Jesli $4D != $022B (track katalogu) LUB $4E >= 11 → `JMP $8FD9` (oryginalny kod: JSR $8D7D …).
  - Odczyt znacznika: `LDX $4E`; `LDA $3F00,X` – jesli A = 0 (brak w cache) → `JMP $8FD9` (normalny odczyt).
  - Przy trafieniu: wywolac wybor bufora (np. JSR $8D7D), skopiowac 256 B z $3400 + $4E*256 do bufora kanalu, wyzerowac A, RTS.
- Po powrocie z DirCache_Read: jesli A=0, obcaller (np. 9B1C) nie powinien dalej zlecan odczytu – czyli po RTS z 8FD6 traktujemy blok jako „przeczytany”. Obecnie 8FD6 po swoim kodzie nie zwraca „czy z cache”; mozna:
  - Albo zmienic 8FD6 na: `JSR DirCache_Read` / `BNE normal` / `RTS` / `normal:` … reszta oryginalu (wtedy przy cache hit 8FD6 konczy sie wczesniej i nie wola 8FFE/controller).
  - Albo w DirCache_Read przy cache hit po skopiowaniu wykonać `JMP` do adresu tuż przed RTS w 9B0D (np. za 9B1C), z pominięciem 8FF2/8FFE – zaleznie od wybranej konwencji.

Dokladne wejscie: **8FD6** (pierwsze bajty: `20 7D 8D` JSR $8D7D). Zastepujemy je przez `20 xx DD` (JSR DirCache_Read). Oryginalny `JSR $8D7D` przenosimy na poczatek „normal” w nowej procedurze albo zostawiamy pod $8FD9.

### 2. Zapelnianie cache po odczycie z dysku

Odczyt bloku jest zlecany przez 8FFE (job $80) i czekanie na zakonczenie przez **94ED** (JSR $94F8 → controller). Po powrocie z 94ED bufor zawiera dane.

**Propozycja:** w **94ED** zaraz po `JSR $94F8` (i ewentualnym sprawdzeniu bledu) dodac wywolanie `JSR DirCache_Update`:
- Wejscie: $6C = numer bufora, w $0B+2*$6C / $0C+2*$6C sa track i sector ostatniego joba (ten wlasnie zakonczony).
- Jesli track = $022B i sector < 11: skopiowac 256 B z bufora (adres z $BB/$BC + 2*$6C) do $3400 + sector*256, ustawic znacznik: np. `LDA #$01`; `STA $3F00,X` (X = sector).
- Jesli nie – nic nie robic.

Daje to zapelnianie cache przy kazdym odczycie bloku katalogu (bez dodatkowego seeka).

### 3. Uniewaznienie cache przy zmianie dyskietki

Przy zmianie dyskietki ustawiane jest $25 (flag). Nalezy wyzerowac cache, zeby nie serwowac starych danych.

**Propozycja:** w **84AE** (test na Diskettenwechsel i init) po wykryciu zmiany / po inicjalizacji (gdzie ustawiane jest $25 lub czyszczona jest struktura) wywolac `JSR DirCache_Invalidate`: wyzerowac 11 bajtow $3F00-$3F0A (petla lub `STA $3F00,X` dla X=0..10). Opcjonalnie zapisac ID dyskietki w $3F0B/$3F0C i przy Update/Read porownywac – przy roznicy traktowac cache jako pusty.

Alternatywnie: w miejscu, gdzie ROM ustawia „diskettenwechsel” (np. przy ustawianiu $25), wstawic JSR DirCache_Invalidate – jedno, dobrze widoczne miejsce.

## Zapis do katalogu

Gdy zapisujemy do katalogu (np. nowy plik, SCRATCH), blok katalogu jest modyfikowany w buforze i zapisywany na dysk. Aby cache pozostal spójny:
- przy zapisie bloku katalogu (track 40, sector 0..10) zaktualizowac tez cache: po udanym zapisie (np. w sciezce 94E2 / „Block schreiben” po 94ED) skopiowac bufor do $3400+sector*256 i ustawic bajt w $3F00+sector (np. $01).

Prostsze: przy zapisie do track 40, sector < 11 – po 94ED (sukces) wywolac ta sama logike co w DirCache_Update (zapisz bufor do cache). Wtedy cache i dysk sa zsynchronizowane.

## Wolne miejsce w ROM

- **$DBC7–$DBFF:** istniejace patche (ok. 56 B).
- **$DC00:** RTS, potem string (c)1987… – nadpisanie stringa zwalnia miejsce.
- **$DD00–$DFFF:** ok. 768 B – wygodny obszar na nowe procedury.

Potrzeby szacunkowe:
- DirCache_Read: ~60–80 B (porownania, LDX $4E; LDA $3F00,X; JSR 8D7D, petla kopiowania 256 B).
- DirCache_Update: ~40–50 B (porownanie T&S, petla kopiowania, STA $3F00,X).
- DirCache_Invalidate: ~15–20 B (petla zerowania 11 bajtow $3F00–$3F0A).
- Ewentualna aktualizacja cache przy zapisie: ~30–40 B (wywolanie tej samej logiki co Update).

Lacznie ok. 150–200 B – mieszci sie w $DD00 z zapasem.

## Ocena trudnosci

- **Srednia.**  
  - Plusy: jeden jasny punkt wejscia przy odczycie (8FD6), jeden przy „job done” (94ED), jeden przy init/zmianie dysku (84AE); struktura cache prosta (11 blokow + 11 bajtow znacznikow w $3F00–$3F0A).  
  - Minusy: trzeba precyzyjnie zachowac konwencje wywolan (8FD6 jest w srodku roznych sciezek – 9B0D, 8FDC, itd.) i upewnic sie, ze przy cache hit nigdy nie zleca sie jobu odczytu i ze bufor jest ten sam co przy normalnym odczycie (stad JSR $8D7D przed kopiowaniem).  
- Najwiecej uwagi: zachowanie zgodnosci z asynchronicznym odczytem (gdzie 8FD6 czasem nie czeka na 94ED) – cache hit obslugujemy tylko gdy faktycznie nie wchodzimy w 8FFE; przy miss idziemy normalnie i pozniej 94ED + DirCache_Update uzupelniaja cache.

## Podsumowanie

- **RAM $3400–$3EFF:** 11 blokow katalogu po 256 B (sektory 0–10) – maksimum przy znacznikach na koncu.  
- **RAM $3F00–$3F0A:** 11 bajtow znacznikow (0 = pusty, nie-zero = w cache); $3F0B–$3FFF wolne (np. ID dyskietki).  
- **ROM od ~$DD00:** 3 procedury (Read / Update / Invalidate) + 3 male patche (8FD6, 94ED, 84AE lub miejsce ustawiania $25).  
Efekt: przy LOAD/OPEN kolejnego pliku, jesli wpis jest w pierwszych 11 blokach katalogu, odczyt nastapi z cache bez powrotu glowicy na track 40.
