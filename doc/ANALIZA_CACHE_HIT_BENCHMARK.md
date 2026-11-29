# Analiza: czy sektor z drugiej strony powoduje zbędny odczyt z dysku?

## Pytanie

Czy możliwe jest, że gdy żądany sektor w starym (stock) ROM był na drugiej stronie ścieżki, w nowym ROM nadal wykonujemy odczyt z dyskietki mimo że dane są już w cache — i czy to tłumaczy wolniejszy benchmark?

## Wniosek

**Nie** — z analizy kodu (rampatch.asm, MODYFIKACJE, AAY1581.TXT) nie wynika błąd, w którym sektor już będący w cache wymuszałby ponowny odczyt z dysku. Po wczytaniu obu stron do cache drugi przebieg kontrolera **zawsze** trafia w CF51 na cache hit i kopiuje z RAM.

Wolniejszy benchmark najpewniej wynika z **udokumentowanego kosztu** pierwszego dostępu do ścieżki: przy cache miss zawsze czytamy **obie** strony (~400 ms), zamiast jednej (~200 ms) jak w stock ROM.

---

## Przepływ kontrolera (skrót)

1. **C0C7–C0DE**: skanowanie jobów; wybór jobu z T&S w formacie logicznym.
2. **C0F5**: `JSR $FF3C` → **JTRANS_TS** ($CEDC): konwersja T&S, ustawienie `$96` (strona), `$9F,X` (pozycja w cache 0–39), `$01BC,Y` (ścieżka fizyczna).
3. **C0FC**: `JSR $CF51` (użycie cache).
   - **Cache HIT**: `CF51` → `JMP $CF64` → kopiowanie cache→bufor → `JMP $C399` (zakończenie jobu). **Bez odczytu z dysku.**
   - **Cache MISS**: `CF51` → `RTS` → C0FF → C0D4 (następny job). Ten sam job zostaje w kolejce.
4. **C104–C160**: po przejściu wszystkich testów (motor, seek, strona…) kontroler wywołuje **adres jobu** (`JMP ($0048)`). Dla READ_DV to **Dispatch** ($C87D) → wymuszenie strony 0 → **C900**.
5. **C900**: odczyt jednej strony do cache; na wyjściu (C9D3–C9D9) ustawiane są `$97`, `$95` (ścieżka w cache).
6. **C9DB** (patch): zamiast `JMP $CDE2` jest **JMP ReadExit** ($C887).
   - ReadExit: jeśli job logiczny i `$96=0` → ustawienie `$8C=$20`, `$96=1`, `JMP C900` (odczyt strony 1 do $2000–$33FF).
   - Po powrocie z drugiego C900: `$96=1` → ReadBothDone → `$8C=$0C`, `$97=$FF`, **JMP $CDE2**.
7. **CDE2**: „Ruecksprung von Jobroutine, den selben Job nochmal pruefen” → **JMP $C0C7** (ponowne skanowanie jobów).

W tym momencie cache zawiera **obie** strony; `$95` = ścieżka, `$97=$FF`.

8. W **następnym** przebiegu pętli ten sam job (ten sam sektor) jest znowu obsłużony:
   - JTRANS_TS znowu ustawia `$96` i `$9F,X` (np. 25|$80 dla sektora 25).
   - **CF51**: `$01BC,Y` (ścieżka joba) == `$95` (ścieżka w cache) → **HIT** (porównanie strony usunięte w patchu).
   - **JMP $CF64** → `$4B = ($9F,X & $7F) + $8C` = 25 + $0C = $25 → odczyt z $2500 (strona 1 w cache). **Żadnego odczytu z dysku.**

CF64 kończy się `JMP $C399` („Auftrag loeschen”), więc job jest poprawnie zakończony po skopiowaniu z cache.

---

## Gdzie NIE ma błędu

- **$95 / $97**: Ustawiane w C9D3–C9D9 przed wejściem w ReadExit; po ReadBothDone mamy `$95` = ścieżka, `$97=$FF`. Porównanie strony w CF51 jest wyłączone, więc `$97` nie decyduje o cache hit.
- **$9F,X**: Ustawiane w JTRANS_TS na początku obsługi **tego samego** jobu; przy drugim przebiegu (po CDE2) JTRANS_TS jest wywoływane ponownie i znowu ustawia prawidłowy offset 0–39 (dla strony 1: 20–39). CF64 liczy adres jako `($9F,X & $7F) + $8C`; przy `$8C=$0C` dostajemy $0C00–$1FFF dla strony 0 i $2000–$33FF dla strony 1.
- **Kolejność**: Najpierw zawsze JTRANS_TS, potem CF51. Przy cache miss wywoływane jest C900 (przez Dispatch), po wczytaniu obu stron wracamy do CDE2 → C0C7, ten sam job jest przetwarzany jeszcze raz i wtedy CF51 daje cache hit.

Nie ma więc ścieżki, w której sektor **już będący w cache** (po odczycie obu stron) powodowałby ponowny odczyt z dysku.

---

## Dlaczego benchmark może być wolniejszy

To oczekiwany **koszt** opisany w PLAN/MODYFIKACJE i README:

- **Pierwszy dostęp do ścieżki** przy cache miss: w nowym ROM czytamy **zawsze obie strony** (~400 ms), w stock ROM tylko **jedną** (~200 ms).
- Jeśli **pierwszy żądany sektor** na danej ścieżce jest na **stronie 1** (np. sektor 20):
  - stock: czyta tylko stronę 1 → ~200 ms,
  - patched: czyta stronę 0, potem stronę 1 → ~400 ms.
- Pliki z nieoptymalnym interleave’em lub zaczynające się od sektorów strony 1 na każdej ścieżce będą więc w benchmarku **ok. 200 ms wolniejsze** na każdą taką ścieżkę.

Czyli wolniejszy wynik przy ładowaniu pliku jest spodziewany, gdy benchmark „uderza” najpierw w sektory z drugiej strony; nie wynika to z błędnego uznawania cache hit za miss i zbędnego odczytu z dysku.

---

## Ewentualna weryfikacja w VICE

- Postawić breakpoint w **CF51**: przy drugim wejściu dla tego samego sektora (po CDE2) sprawdzić, że `$01BC,Y == $95` i że wykonuje się `JMP $CF64` (cache hit).
- Albo w **CF64**: upewnić się, że dla sektorów 20–39 `$4B` ma wartość $20–$33 (odczyt z $2000–$33FF), bez ponownego wchodzenia w C900.

---

*Analiza na podstawie rampatch.asm, doc/MODYFIKACJE_FULL_TRACK_CACHE.md, src/AAY1581.TXT (listing 1581).*
