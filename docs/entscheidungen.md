# Entscheidungen

## 25.12.2026: Eigene Build-Konfiguration `AppStore`, Archivieren baut die Store-Fassung

Das geteilte Schema `ClaudeWatch` archiviert mit der Konfiguration `AppStore` (Sandbox,
Bundle-ID `de.linolaske.ClaudeWatch`, Team-Signatur). Grund: Die Berechtigungen galten
nur über `Scripts/archive-appstore.sh`; aus Xcode archiviert wäre die App ohne Sandbox
gewesen. Die DMG-Fassung bleibt `Release` ohne Sandbox; wer sie archiviert, muss
`-configuration Release` angeben.
