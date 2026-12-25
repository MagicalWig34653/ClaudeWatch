# Entscheidungen

## 24.12.2026: Die App richtet die Claude-Code-Hooks selbst ein (auf Knopfdruck)

Bisher galt „ClaudeWatch ändert Claude-Code-Einstellungen nie selbst“. Das DMG enthielt
aber weder das Hook-Skript noch die README, die App allein war also nicht zu verbinden
(HIG-Befund 1). Jetzt liegt das Skript in der App, und **Settings › Connect Claude Code**
installiert es und ergänzt `~/.claude/settings.json`: nur auf Klick, fremde Einstellungen
bleiben, Sicherungskopie daneben, eine ungültige Datei wird nicht angefasst. Die
sandboxed App-Store-Fassung zeigt stattdessen den Link zur Anleitung.

## 24.12.2026: Eigene Statusfarben statt Systemfarben

Die Systemfarben erreichen auf hellem Grund nur 2,2 bis 3,9 : 1. `StatusPalette` hält je
Status einen hellen und dunklen Wert mit mindestens 4,5 : 1; ein Test prüft das.

## 25.12.2026: Verbinden ist in der App umkehrbar (Abnahme f-e5b2a4ac)

**Disconnect Claude Code** entfernt nach Rückfrage nur die eigenen Hooks und das Skript.
Die Sicherungskopie behält den ersten Stand (vor ClaudeWatch) und wird nicht überschrieben.

## 25.12.2026: Grau und Statusfarben ausdrücklich setzen

SwiftUIs Sekundärgrau erreicht hell nur 3,9 : 1. Werte, Hinweistexte und Leerzustände
bekommen deshalb `secondaryText`; in ausgewählten Zeilen gilt die Auswahlfarbe.

## 25.12.2026: Eigene Build-Konfiguration `AppStore`, Archivieren baut die Store-Fassung

Das geteilte Schema `ClaudeWatch` archiviert mit der Konfiguration `AppStore` (Sandbox,
Bundle-ID `de.linolaske.ClaudeWatch`, Team-Signatur). Grund: Die Berechtigungen galten
nur über `Scripts/archive-appstore.sh`; aus Xcode archiviert wäre die App ohne Sandbox
gewesen. Die DMG-Fassung bleibt `Release` ohne Sandbox; wer sie archiviert, muss
`-configuration Release` angeben.
