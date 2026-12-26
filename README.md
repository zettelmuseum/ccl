# Clozure CL für Android arm64 (musl, statisch)

Dieses Repository enthält die Build-Rezeptur; die unveränderten CCL-Quellen werden im GitHub-Actions-Workflow direkt aus [Clozure/ccl](https://github.com/Clozure/ccl) ausgecheckt.

## Build

Der Workflow `.github/workflows/build-android-arm64-musl.yml` läuft auf einem nativen `ubuntu-24.04-arm`-Runner. Er lädt das offizielle Linux/ARM64-Bootstrap-Abbild und baut den Kernel mit `musl-gcc`. Die Linkeroptionen erzwingen ein vollständig statisches, nicht-PIE-Executable gegen musl (`ET_EXEC`) und eine maximale ELF-LOAD-Seitenausrichtung von 16 KiB. Static PIE führte bei CCL zu einem Absturz bereits in Musls `_start_c`; der nicht-PIE-Aufbau wird deshalb ausdrücklich bevorzugt. Ein Probeprogramm prüft nicht nur ELF-Typ, Architektur, Interpreterfreiheit, Abhängigkeiten und LOAD-Ausrichtung, sondern wird auch tatsächlich auf dem ARM64-Runner gestartet.

## Musl- und Static-Link-Anpassungen

Der Upstream-Code wird direkt aus `Clozure/ccl` ausgecheckt. Die musl-Kompatibilitätsänderungen aus [PR #528](https://github.com/Clozure/ccl/pull/528) sind Bestandteil dieses Upstream-Zweigs. PR #528 macht CCL jedoch nicht automatisch zu einem vollständig statisch linkbaren Programm: Der Linux-Kernelcode greift zusätzlich auf `_DYNAMIC` und `DT_DEBUG` zu, die bei einem statischen ELF ohne dynamischen Abschnitt nicht vorausgesetzt werden können.

Deshalb enthält dieses Repository `patches/ccl-static-no-dynamic.patch`. Nur beim statischen Build definiert der Compiler `CCL_STATIC_LINK`; in diesem Fall liefert die Kernelabfrage keinen Runtime-Linker-Eintrag. Die Lisp-Initialisierung behandelt eine fehlende Link-Map ebenfalls als gültigen Fall. Der Patch wird im Workflow auf den ausgecheckten Upstream-Quellbaum angewendet; der Upstream selbst wird nicht verändert.

Ein vollständig statisches musl-Programm hat außerdem keine dynamische Runtime-Link-Map, über die Musls `dlsym(RTLD_DEFAULT, ...)` die eingebundenen C-Funktionen finden könnte. Ein direktes ARM64-Probeprogramm bestätigt, dass dieser Aufruf selbst mit `--export-dynamic` `NULL` liefert. Deshalb wird `dlsym` für den statischen Kernel durch `lisp-kernel/linuxarm64/staticlib.c` ersetzt. Der Workflow ergänzt den ARM64-Kernel-Build um dieses Objekt. Nach dem Lisp-Rebuild lädt zunächst das offizielle dynamische ARM64-Bootstrap-Kernel das neu erzeugte `arm64-boot`-Image; darin ruft der Workflow CCLs vorhandene Funktion `generate-external-functions` auf und schreibt aus dem EEP-Register die `external-functions.h`-Tabelle. Der Ersatz-`dlsym` löst die benötigten Funktionsnamen in dieser Tabelle auf. Die Lisp-Variable `*statically-linked*` wird für diesen Build aktiviert, damit CCL keine Shared-Library-Zuordnung mittels `dladdr` erwartet.

Das ist bewusst ein statischer Funktionsbestand: `dlopen` liefert keinen Handle zurück, und dynamische `.so`-Bibliotheken können von dieser Build-Variante nicht nachgeladen werden. Die von CCL benötigten, beim Build erfassten externen Funktionen müssen beim Linken als statische Symbole vorhanden sein.

Der Build ist in getrennte Phasen aufgeteilt, damit ein Fehler beim Kaltstart des neu gebauten Kernels die eigentliche Kompilierdiagnose nicht verdeckt:

1. Das offizielle ARM64-Bootstrap-CCL kompiliert die Lisp-Systemmodule und erzeugt mit `(rebuild-ccl :clean t :kernel nil :reload nil)` das Boot-Image.
2. Das dynamische Bootstrap-Kernel lädt dieses Image und erzeugt daraus die statische EEP-Symboltabelle. Anschließend wird der statische ARM64-Kernel gelinkt.
3. GDB startet den neuen statischen Kernel mit dem erzeugten Boot-Image und prüft, ob es korrekt geladen werden kann.
4. Dieser neue statische musl-Kernel kompiliert anschließend selbst noch einmal das vollständige Lisp-System und baut mit der eigenen EEP-Symboltabelle seinen Kernel erneut.
5. Ein separater GDB-Lauf testet den Kaltstart dieses selbst gebauten Kernels mit seinem Boot-Image. Bei Erfolg wird ein eigenes Test-Heap-Image gespeichert und für den abschließenden Lisp-Compile/Load-Test verwendet.

Das ist der Selbsthosting-Nachweis: Der bereits neu gebaute statische CCL-Prozess kompiliert die CCL-Lisp-Quellen, erzeugt aus seinem EEP-Register eine neue Symboltabelle und baut den Kernel erneut. Die Reload-Tests sind absichtlich separat, weil `:full t` intern `:reload t` erzwingt und bei einem Kaltstartfehler sonst die eigentliche Build-Diagnose verborgen bleibt. Danach prüft der Workflow die AArch64-Architektur, `ET_EXEC`, das Fehlen eines ELF-Interpreters und dynamischer Bibliotheksabhängigkeiten sowie die 16-KiB-Ausrichtung aller LOAD-Segmente. Abschließend wird ein kleiner Lisp-Quelltext mit dem selbst gebauten CCL kompiliert und ausgeführt.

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
