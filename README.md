# Clozure CL für Android arm64 (musl, statisch)

Dieses Repository enthält die Build-Rezeptur; die unveränderten CCL-Quellen werden im GitHub-Actions-Workflow direkt aus [Clozure/ccl](https://github.com/Clozure/ccl) ausgecheckt.

## Build

Der Workflow `.github/workflows/build-android-arm64-musl.yml` läuft auf einem nativen `ubuntu-24.04-arm`-Runner. Er lädt das offizielle Linux/ARM64-Bootstrap-Abbild, baut den CCL-Kernel mit `musl-gcc -static` und erzwingt eine maximale ELF-LOAD-Seitenausrichtung von 16 KiB.

Anschließend führt der Workflow zwei vollständige Selbst-Rebuilds aus:

1. Das offizielle ARM64-Bootstrap-CCL führt `(rebuild-ccl :full t)` aus.
2. Das dabei erzeugte statische musl-CCL führt denselben vollständigen Rebuild erneut selbst aus.

Der zweite Durchlauf ist der Selbsthosting-Nachweis. Danach prüft der Workflow die AArch64-Architektur, das Fehlen eines ELF-Interpreters und dynamischer Bibliotheksabhängigkeiten sowie die 16-KiB-Ausrichtung aller LOAD-Segmente. Abschließend wird ein kleiner Lisp-Quelltext mit dem erzeugten CCL kompiliert und ausgeführt.

## Ergebnis

Bei erfolgreichem Workflow wird das Archiv `ccl-android-arm64-musl.tar.gz` als GitHub-Actions-Artefakt veröffentlicht. Es enthält den CCL-Quellbaum, den Kernel `arm64cl`, das Heap-Image `arm64cl.image` sowie die ARM64-Interface-Datenbank.

## Android-Hinweis

CCL stellt hierfür seinen Linux/ARM64-Port bereit; es wird kein eigener Android-Kernelport behauptet. Der Kernel wird vollständig statisch gegen musl gelinkt und benötigt deshalb zur Laufzeit weder den Android-Linker noch eine nachzuladende libc. Der Workflow testet den Selbst-Rebuild auf einem nativen Linux/ARM64-GitHub-Runner. Ein abschließender Lauf auf einem realen Android-Gerät bleibt ein separater Laufzeittest; insbesondere Android-spezifische Einschränkungen bei Speicherabbildungen und Systemaufrufen kann der Linux-Runner nicht simulieren.
