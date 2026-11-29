# 1581 RAMBOard FirstBank

## Cel i stan projektu

- Rozszerzamy RAM Commodore 1581 z 8 KB do 16 KB: dodatkowe `$2000-$3FFF`.
- Celem patcha ROM jest mierzalna poprawa ogólnej wydajności operacji DOS, analogicznie do projektów 1541/1571/1551 w katalogu nadrzędnym. Wystarczy skuteczny cache katalogu; cache danych nie jest wymagany.
- Aktywny `rampatch.asm` zawiera eksperymentalny cache obu stron cylindra. Nie zawiera cache katalogu. Kopie `rampatch copy*.asm` to lokalne, niedokończone warianty; nie przywracaj ich automatycznie i nie odtwarzaj ich historii.
- Stock ROM już buforuje jedną stronę w `$0C00-$1FFF`. Odczyt obu stron przy każdym chybieniu może spowalniać pracę. Nie traktuj deklaracji przyspieszenia w istniejącym README jako wyników potwierdzonych testem.
- Następny kierunek: cache katalogu w dodatkowym RAM, bez wymuszania odczytu obu stron dla zwykłych danych. Ostateczny układ pamięci i liczbę sektorów ustal na podstawie kodu i pomiarów, nie dawnych propozycji.

## Źródła i budowanie

- `rampatch.asm` jest źródłem patcha; używaj KickAssemblera (`tools/KickAss.jar`) i istniejącego Makefile.
- `make` / `make all` buduje stock `1581-318045-02-patched.bin` z `rom/1581-rom.318045-02.bin`.
- `make jiffy` wymaga prywatnego `rom/JiffyDOS_1581.bin`; nie dodawaj ROM-ów JiffyDOS ani ich pochodnych do Gita.
- Obecna reguła `rampatch.prg` faktycznie emituje ROM przez `outBin`, a nie plik PRG. Nie używaj istnienia PRG jako dowodu poprawnego builda.
- `src/AAY1581.TXT` zawiera komentowany listing ROM i opis RAM; `DOS_1581/` zawiera źródła DOS, a `aay1581/` archiwa dokumentacji. Adresy hooków i konwencje wywołań weryfikuj w listingu i rzeczywistym ROM.
- Dokumenty `doc/` opisują także stare propozycje. Odróżniaj plan i analizę statyczną od wyników testów.

## Minimalne zmiany i Git

- Komunikuj się po polsku. Przed implementacją podaj założenia i krótki plan z kryterium weryfikacji. Istotne niejasności wyjaśnij przed zależnymi zmianami.
- Zmieniaj tylko to, co potrzebne. Zachowuj styl projektu; bez pobocznych refaktoryzacji i spekulacyjnych funkcji.
- Zacznij historię od zastanego aktywnego źródła, dokumentacji i plików potrzebnych do odtworzenia builda. Nie kasuj lokalnych kopii roboczych.
- `vice/`, `tools/`, stare warianty patcha, wygenerowane binaria i lokalne obrazy dyskietek pozostają poza Gitem. Zachowuj `vice-1581-ram-expansion.patch`, aby można było odtworzyć rozszerzenie emulatora.
- Przed dodaniem plików przejrzyj ich listę i diff; nie dodawaj zbiorczo nieprzejrzanego katalogu. Nie publikuj ani nie wysyłaj zmian bez polecenia użytkownika.
- Sąsiednie projekty oraz `/mnt/batibat/Maciejdev-wsl2/cursor/compunet-reborn-plus4` i `/mnt/batibat/Maciejdev/c128-z80-8mhz/z280-dot-gal-latch/z280-dotclock-cpld` służą za wzorce workflow; nie modyfikuj ich w ramach tego zadania.

## Weryfikacja w VICE

- Testuj w VICE z rzeczywistą emulacją 1581 i rozszerzeniem `$2000-$3FFF`; sama asemblacja nie dowodzi działania patcha.
- Lokalny emulator: `vice/vice/src/x64sc`, dane: `vice/vice/data`. Typ napędu ustawiaj jawnie: `-drive8type 1581`, RAM: `-drive8ram2000`, ROM: `-dos1581 <plik>`. Korzystaj z true drive emulation.
- Lokalna baza VICE przy inicjalizacji: `157e7449f59c871687838986c3979f5abccd2b68`; diff emulatora obejmował tylko dwa pliki z `vice-1581-ram-expansion.patch`.
- Stosuj monitor z limitami czasu, breakpointy/symbole, odczyty pamięci do asercji oraz logi i transkrypty. Testy zapisu wykonuj na kopiach obrazów.
- Porównuj stock i patch przy identycznym obrazie i konfiguracji. Mierz cykle/czas emulowany, a przy diagnozie także fizyczne odczyty i ruchy głowicy; czas procesu w warp nie jest miarą szybkości stacji.
- Przed poprawką odtwórz błąd. Po zmianie sprawdź: odczyt katalogu, ponowne LOAD/OPEN po odejściu głowicy od katalogu, SAVE i ponowny odczyt, SCRATCH, błędy odczytu oraz zmianę dyskietki. Sprawdź też inicjalizację/reset i partycje, zanim założysz stałą ścieżkę katalogu 40.
- Cache musi zachować spójność przy zapisach i zmianie nośnika. Hooki skanera jobów i zakończenia jobu muszą zachowywać wymagane rejestry, wskaźniki i stan kontrolera; uwzględnij asynchroniczne joby.
- W listingu `$CE39-$CE48` wykrywa zmianę nośnika i unieważnia stock cache, a `$8F46` kasuje flagę zmiany podczas inicjalizacji. Sam hook w `$8F46` nie jest dowodem poprawnej obsługi zmiany dyskietki.
- Zapisuj rzeczywiście wykonane testy i ograniczenia. Wynik emulatora odróżniaj od potwierdzenia na sprzęcie.

## Stan weryfikacji przy inicjalizacji (2026-11-29)

- Asemblacja zastanego patcha stock zakończyła się poprawnie w KickAssembler 5.25; wynik ma 32768 bajtów, nowy kod zajmuje `$C865-$C8FE`.
- Uruchomienie lokalnego VICE z GTK nie powiodło się: brak dostępu do ekranu `:0`. Próba `-console` zakończyła się SIGSEGV. Nie potwierdzono działania ROM ani wydajności.
