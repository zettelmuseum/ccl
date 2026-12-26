# Clozure CL für Android arm64 (musl, statisch)

Dieses Repository enthält die Build-Rezeptur; die unveränderten CCL-Quellen werden im GitHub-Actions-Workflow direkt aus [Clozure/ccl](https://github.com/Clozure/ccl) ausgecheckt.

## Build

Der Workflow `.github/workflows/build-android-arm64-musl.yml` läuft auf einem nativen `ubuntu-24.04-arm`-Runner. Er lädt das offizielle Linux/ARM64-Bootstrap-Abbild und baut den Kernel mit `musl-gcc`. Die Linkeroptionen erzwingen ein vollständig statisches, nicht-PIE-Executable gegen musl (`ET_EXEC`) und eine maximale ELF-LOAD-Seitenausrichtung von 16 KiB. Static PIE führte bei CCL zu einem Absturz bereits in Musls `_start_c`; der nicht-PIE-Aufbau wird deshalb ausdrücklich bevorzugt. Ein Probeprogramm prüft nicht nur ELF-Typ, Architektur, Interpreterfreiheit, Abhängigkeiten und LOAD-Ausrichtung, sondern wird auch tatsächlich auf dem ARM64-Runner gestartet.

## Musl- und Static-Link-Anpassungen

Der Upstream-Code wird direkt aus `Clozure/ccl` ausgecheckt. Die musl-Kompatibilitätsänderungen aus [PR #528](https://github.com/Clozure/ccl/pull/528) sind Bestandteil dieses Upstream-Zweigs. PR #528 macht CCL jedoch nicht automatisch zu einem vollständig statisch linkbaren Programm: Der Linux-Kernelcode greift zusätzlich auf `_DYNAMIC` und `DT_DEBUG` zu, die bei einem statischen ELF ohne dynamischen Abschnitt nicht vorausgesetzt werden können.

Deshalb enthält dieses Repository `patches/ccl-static-no-dynamic.patch`. Nur beim statischen Build definiert der Compiler `CCL_STATIC_LINK`; in diesem Fall liefert die Kernelabfrage keinen Runtime-Linker-Eintrag. Die Lisp-Initialisierung behandelt eine fehlende Link-Map ebenfalls als gültigen Fall. Der Patch wird im Workflow auf den ausgecheckten Upstream-Quellbaum angewendet; der Upstream selbst wird nicht verändert.

Ein vollständig statisches musl-Programm hat außerdem keine dynamische Runtime-Link-Map, über die Musls `dlsym(RTLD_DEFAULT, ...)` die eingebundenen C-Funktionen finden könnte. Ein direktes ARM64-Probeprogramm bestätigt, dass dieser Aufruf selbst mit `--export-dynamic` `NULL` liefert. Deshalb wird `dlsym` für den statischen Kernel durch `lisp-kernel/linuxarm64/staticlib.c` ersetzt. Der Workflow ergänzt den ARM64-Kernel-Build um dieses Objekt. Nach dem ersten Lisp-Rebuild lädt das offizielle dynamische ARM64-Bootstrap-Kernel das neu erzeugte `arm64-boot`-Image und führt einen kleinen, im Workflow definierten Lisp-Generator aus. Dieser exportiert die vorhandene CCL-EEP-Registry als `external-functions.h`. Für konfliktfreie C-Deklarationen erhalten die Einträge eindeutige C-Aliasnamen mit den originalen Linker-Symbolnamen als `__asm__`-Namen. Der Ersatz-`dlsym` löst die Funktionsnamen über diese Tabelle auf. Die drei glibc-spezifischen Allocator-Debugging-Symbole `mallinfo`, `mtrace` und `muntrace` werden ausgelassen, weil Upstream CCL sie für musl nicht als verfügbar einstuft. Die Lisp-Variable `*statically-linked*` wird für diesen Build aktiviert, damit CCL keine Shared-Library-Zuordnung mittels `dladdr` erwartet. Für Linux/Android ARM64 wird außerdem derselbe bereits vorhandene statische Relokationspfad wie unter Darwin aktiviert: Wenn die kanonische statische Adresse `0x40000000000` (4 TiB) vom Prozess nicht gemappt werden kann, reserviert CCL den statischen Bereich an einer vom Kernel gewählten Adresse und rebasiert beim Laden die gespeicherten statischen Referenzen. Der Workflow erzwingt diesen Fall mit `CCL_FORCE_STATIC_RELOC=1` in beiden GDB-Kaltstarttests, damit der Android-relevante Pfad nicht nur zufällig auf dem Linux-Runner ungetestet bleibt.

Das ist bewusst ein statischer Funktionsbestand: `dlopen` liefert keinen Handle zurück, und dynamische `.so`-Bibliotheken können von dieser Build-Variante nicht nachgeladen werden. Die von CCL benötigten, beim Build erfassten externen Funktionen müssen beim Linken als statische Symbole vorhanden sein.

Der Build ist in getrennte Phasen aufgeteilt, damit ein Fehler beim Kaltstart des neu gebauten Kernels die eigentliche Kompilierdiagnose nicht verdeckt:

1. Das offizielle ARM64-Bootstrap-CCL kompiliert die Lisp-Systemmodule und erzeugt mit `(rebuild-ccl :clean t :kernel nil :reload nil)` das erste Boot-Image.
2. Das dynamische Bootstrap-Kernel lädt dieses Image, exportiert die EEP-Registry in die statische Symboltabelle und linkt damit den statischen ARM64-Kernel.
3. GDB startet den ersten statischen Kernel mit dem erzeugten Boot-Image. Der vollständige Image-Start wird geprüft.
4. Der neue statische musl-Kernel kompiliert anschließend selbst erneut das vollständige Lisp-System, erzeugt eine aktualisierte EEP-Tabelle und baut seinen Kernel erneut.
5. Ein weiterer GDB-Lauf startet den selbst gebauten Kernel mit seinem neuen Boot-Image und speichert ein frisches Heap-Image.
6. Ein Lisp-Smoke-Test kompiliert eine Quelldatei mit dem selbst gebauten CCL, lädt das FASL und prüft das Ergebnis.

Der Selbsthosting-Nachweis ist damit mehr als ein einfacher Lisp-Compile-Test: Der neu gebaute statische CCL-Prozess kompiliert das CCL-Lisp-System erneut und baut seinen eigenen Kernel samt Boot-Image. Die Reload-Tests sind absichtlich separat, damit ein Kaltstartfehler die eigentliche Build-Diagnose nicht verdeckt. Danach prüft der Workflow AArch64, `ET_EXEC`, das Fehlen eines ELF-Interpreters und dynamischer Bibliotheksabhängigkeiten sowie die 16-KiB-Ausrichtung aller LOAD-Segmente.

## Workflow-Caches

Der Workflow verwendet getrennte GitHub-Actions-Caches für:

- heruntergeladene APT-Pakete (`.deb`),
- das offizielle ARM64-Bootstrap-Archiv (Cache-Schlüssel enthält das Upstream-Release-Tag),
- `ccache` für wiederverwendbare Compiler-Ergebnisse (bis zu 2 GiB; Compiler und Flags werden berücksichtigt).

Die Cache-Wiederherstellung und das explizite Speichern sind getrennte Schritte. Die Speicherschritte laufen mit `if: always()`, damit auch nach einem fehlgeschlagenen Diagnose- oder Buildschritt bereits heruntergeladene Pakete und Compiler-Ergebnisse gesichert werden. Die Cache-Trefferstatistik wird im Workflow-Log ausgegeben.

## Ergebnis

Bei erfolgreichem Workflow wird das Archiv `ccl-android-arm64-musl.tar.gz` als GitHub-Actions-Artefakt veröffentlicht. Es enthält den CCL-Quellbaum, den Kernel `arm64cl`, das Heap-Image `arm64cl.image` sowie die ARM64-Interface-Datenbank.

## Android-Hinweis

CCL stellt hierfür seinen Linux/ARM64-Port bereit; es wird kein eigener Android-Kernelport behauptet. Der Kernel wird vollständig statisch gegen musl gelinkt und benötigt deshalb zur Laufzeit weder den Android-Linker noch eine nachzuladende libc. Der Workflow testet den Selbst-Rebuild auf einem nativen Linux/ARM64-GitHub-Runner. Ein abschließender Lauf auf einem realen Android-Gerät bleibt ein separater Laufzeittest; insbesondere Android-spezifische Einschränkungen bei Speicherabbildungen und Systemaufrufen kann der Linux-Runner nicht simulieren.
